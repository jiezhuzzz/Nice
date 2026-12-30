# Reachable over tailscale0 only: the tailnet is trusted, and without openFirewall
# port 445 stays closed on the LAN. Samba keeps its own password, set once by hand:
# `sudo smbpasswd -a jie`.
{
  den.aspects.homelab.samba.nixos =
    { config, ... }:
    let
      media = config.nice.media.root;
      photos = "/tank/photos";
    in
    {
      services.samba = {
        enable = true;
        nmbd.enable = false;
        winbindd.enable = false;
        settings = {
          # What macOS and iOS need to store their metadata.
          global = {
            "vfs objects" = "catia fruit streams_xattr";
            "fruit:metadata" = "stream";
          };
          media = {
            path = media;
            "read only" = "yes";
          };
          photos = {
            path = photos;
            "read only" = "no";
            "create mask" = "0664";
            "directory mask" = "0775";
          };
        };
      };

      # Setuid root, and only for mounting other machines' shares.
      security.wrappers."mount.cifs".enable = false;

      # Without this, a pool that fails to import leaves uploads on an empty
      # directory of the root pool.
      systemd.services.samba-smbd.unitConfig.AssertPathIsMountPoint = [
        media
        photos
      ];
    };
}
