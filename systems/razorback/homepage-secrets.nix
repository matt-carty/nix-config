# razorback: widget API keys for Homepage, so they don't live in docker labels.
# Labels on other hosts use {{HOMEPAGE_FILE_<NAME>}} placeholders; Homepage
# substitutes them from the files these secrets decrypt to (mounted into the
# Homepage container as compose file secrets).
{lib, ...}: let
  # Homepage runs as root unless PUID is set on its container. If you set
  # PUID, put that number here so the container can read the files.
  homepageUid = 1000;
  keys = [
    "homepage_sonarr_key"
    "homepage_radarr_key"
    "homepage_lidarr_key"
    "homepage_prowlarr_key"
    "homepage_bazarr_key"
    "homepage_jellyfin_key"
    "homepage_qbittorrent_password"
  ];
in {
  sops.secrets = lib.genAttrs keys (_: {
    uid = homepageUid;
    mode = "0400";
  });
}
