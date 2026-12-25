{ nice, ... }: {
  den.aspects.homelab.media.storage.nixos =
    {
      config,
      lib,
      ...
    }:
    {
      # Must match the mountpoint of the tank/media dataset in
      # modules/hosts/nixmachine/disko.nix.
      options.nice.media.root = nice.fixed lib.types.str "/tank/media";

      config.users.groups.media = { };

      # Without this, a pool that fails to import leaves the services running on an
      # empty directory of the root pool.
      config.systemd.services = lib.genAttrs [ "jellyfin" "transmission" "media-filer" ] (_: {
        unitConfig.AssertPathIsMountPoint = config.nice.media.root;
      });
    };
}
