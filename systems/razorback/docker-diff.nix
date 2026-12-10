# Detects filesystem drift inside running containers that CPU-based
# monitoring (Beszel) can't see -- a quiet backdoor or implant that never
# spikes CPU leaves no trace there, but `docker diff` catches any write to
# a container's writable layer regardless of how quiet it stays. This is
# what would have caught the Plausible/linuxsys dropper on day one instead
# of 9 days later: it wrote a new file to /var/tmp, which shows up
# immediately as an "A" (added) entry in `docker diff`, before it ever
# executed or touched CPU.
#
# The first time a container is seen, its current diff is recorded as the
# accepted baseline without alerting -- otherwise every container with
# days of legitimate non-volume-mounted writes (temp files, caches) would
# fire once on rollout. Only diff lines appearing after that baseline
# trigger a Telegram alert.
#
# Known blind spot: a container recreated for a legitimate reason (image
# bump, secret rotation) gets a fresh silent baseline on its next run -- a
# compromise landing in that exact window would blend into the new
# baseline instead of alerting. Beszel's CPU alerting is the backstop for
# anything that also burns CPU; this is for the quieter cases.
{
  config,
  pkgs,
  ...
}: let
  stateDir = "/var/lib/docker-diff";

  checker = pkgs.writers.writePython3Bin "docker-diff-check" {} ''
    import json
    import os
    import pathlib
    import re
    import subprocess
    import urllib.request

    STATE_DIR = pathlib.Path("${stateDir}")

    # Known-benign churn, per container: paths that may appear as EMPTY
    # DIRECTORIES only. A diff entry is ignored when its path matches,
    # nothing below it appears in the diff (docker diff lists every added
    # file, so a dropped payload inside shows up and still alerts), and it
    # is verified to be a real directory -- not a file or symlink wearing
    # the expected name. Keep patterns narrow: a blanket /tmp or /var/tmp
    # ignore would hide exactly the dropper this check exists to catch.
    EMPTY_DIRS = {
        # Paperless-ngx scratch dirs (PAPERLESS_SCRATCH_DIR), one
        # tempfile.mkdtemp(prefix="paperless-") per consumed document.
        # Normally removed within seconds; leftovers from failed jobs are
        # empty dirs. Anything left inside one alerts.
        "paperless-webserver-1": [
            re.compile(r"^/tmp/paperless/paperless-[a-z0-9_]{8}$"),
        ],
    }


    def docker(*args):
        return subprocess.run(
            ["docker", *args], capture_output=True, text=True, check=True
        ).stdout


    def upper_dir(name):
        # The container's writable layer as seen from the host, so the
        # type check doesn't trust anything running inside the container.
        # Missing with the containerd image store; callers fall back.
        try:
            out = docker(
                "inspect", "-f", "{{.GraphDriver.Data.UpperDir}}", name
            ).strip()
        except subprocess.CalledProcessError:
            return None
        if out and out != "<no value>" and os.path.isdir(out):
            return pathlib.Path(out)
        return None


    def is_real_dir(name, upper, path):
        if upper is not None:
            target = upper / path.lstrip("/")
            return target.is_dir() and not target.is_symlink()
        # Fallback: ask the container. stat doesn't follow symlinks, so a
        # symlink reports "symbolic link". Any error fails closed (alert).
        try:
            kind = docker("exec", name, "stat", "-c", "%F", path).strip()
        except subprocess.CalledProcessError:
            return False
        return kind == "directory"


    def filter_ignored(name, lines):
        patterns = EMPTY_DIRS.get(name)
        if not patterns:
            return lines
        paths = {line.split(" ", 1)[-1] for line in lines}
        upper = upper_dir(name)
        keep = set()
        for line in lines:
            path = line.split(" ", 1)[-1]
            if (
                any(p.match(path) for p in patterns)
                and not any(o.startswith(path + "/") for o in paths)
                and is_real_dir(name, upper, path)
            ):
                continue
            keep.add(line)
        return keep


    def running_containers():
        output = docker("ps", "--format", "{{.Names}}")
        return [name for name in output.splitlines() if name]


    def notify(text):
        token = os.environ["TELEGRAM_BOT_TOKEN"]
        chat_id = os.environ["TELEGRAM_CHAT_ID"]
        url = f"https://api.telegram.org/bot{token}/sendMessage"
        data = json.dumps({"chat_id": chat_id, "text": text}).encode()
        req = urllib.request.Request(
            url, data=data, headers={"Content-Type": "application/json"}
        )
        urllib.request.urlopen(req, timeout=10).close()


    def main():
        STATE_DIR.mkdir(parents=True, exist_ok=True)
        alerts = []

        for name in running_containers():
            diff = docker("diff", name).strip()
            lines = filter_ignored(
                name, {line for line in diff.splitlines() if line}
            )
            state_file = STATE_DIR / f"{name}.known"

            if not state_file.exists():
                # First time we've seen this container (fresh deploy, or
                # fresh install of this checker) -- record current state
                # as the accepted baseline rather than alerting on it.
                state_file.write_text("\n".join(sorted(lines)))
                continue

            known = {line for line in state_file.read_text().splitlines() if line}
            new = lines - known
            if new:
                alerts.append((name, sorted(new)))
                state_file.write_text("\n".join(sorted(known | new)))

        if alerts:
            parts = ["⚠️ docker diff: unexpected filesystem change(s) detected"]
            for name, new in alerts:
                parts.append(f"\n{name}:")
                for line in new[:20]:
                    parts.append(f"  {line}")
                if len(new) > 20:
                    parts.append(f"  ... and {len(new) - 20} more")
            notify("\n".join(parts))


    if __name__ == "__main__":
        main()
  '';
in {
  systemd.services.docker-diff-check = {
    description = "Alert on unexpected filesystem changes inside running containers";
    path = [pkgs.docker];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${checker}/bin/docker-diff-check";
      EnvironmentFile = [config.sops.secrets.gatus_env.path];
      StateDirectory = "docker-diff";
      User = "root"; # needs the docker socket
    };
  };

  systemd.timers.docker-diff-check = {
    description = "Run docker-diff-check every 15 minutes";
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "2m";
      OnUnitActiveSec = "15m";
      Persistent = true;
    };
  };
}
