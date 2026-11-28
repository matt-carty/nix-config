# flint: secrets and dockerproxy lockdown for the arr docker-compose stack.
# The compose stack itself is run by `docker compose`, not managed by Nix;
# this module only supplies what it needs from the host.
{pkgs, ...}: let
  homepageHost = "10.89.24.24"; # razorback.skippy.crty.io (Homepage)
  # Published ports are DNATed and go through FORWARD, so match the original
  # destination port via conntrack. DOCKER-USER is the chain Docker leaves alone.
  proxyRule = "-p tcp -m conntrack --ctorigdstport 2375 --ctdir ORIGINAL ! -s ${homepageHost} -j DROP";
in {
  # Decrypted to /run/secrets/<name>; the compose file bind-mounts these.
  # Compose ignores uid/gid/mode on file-backed secrets, so ownership is set here.
  sops.secrets.pia_openvpn_user = {}; # gluetun runs as root -> default 0400 root
  sops.secrets.pia_openvpn_password = {};
  sops.secrets.flint_cloudflared_tunnel_token = {
    uid = 65532; # cloudflared image runs as distroless "nonroot"
  };

  # networking.firewall is disabled on flint, so firewall.extraCommands would
  # never run. Insert the rule from a unit tied to docker's lifecycle instead.
  systemd.services.dockerproxy-allowlist = {
    description = "Restrict docker-socket-proxy (tcp/2375) to Homepage on razorback";
    after = ["docker.service"];
    requires = ["docker.service"];
    partOf = ["docker.service"];
    wantedBy = ["docker.service"];
    path = [pkgs.iptables];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      iptables -N DOCKER-USER 2>/dev/null || true
      iptables -D DOCKER-USER ${proxyRule} 2>/dev/null || true
      iptables -I DOCKER-USER ${proxyRule}
    '';
    preStop = ''
      iptables -D DOCKER-USER ${proxyRule} 2>/dev/null || true
    '';
  };
}
