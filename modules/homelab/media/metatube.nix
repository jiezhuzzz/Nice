# Not packaged in nixpkgs, hence the OCI container.
{
  den.aspects.homelab.media.metatube.nixos = {
    virtualisation.oci-containers = {
      backend = "podman";
      containers.metatube = {
        image = "ghcr.io/metatube-community/metatube-server@sha256:3717db70cb73036a872fe634e48fab2e4e6270c8665a05de197c85d7c854a1e3";
        ports = [ "127.0.0.1:8080:8080" ];
        volumes = [ "/var/lib/metatube:/config" ];
        cmd = [
          "-bind"
          "0.0.0.0" # inside the netns; the host only publishes to 127.0.0.1
          "-port"
          "8080"
          "-dsn"
          "/config/metatube.db"
          "-db-auto-migrate"
        ];
        capabilities.ALL = false;
        extraOptions = [
          "--read-only"
          "--security-opt=no-new-privileges"
        ];
      };
    };

    # The bind-mount source must exist before Podman resolves it.
    systemd.services.podman-metatube.serviceConfig = {
      StateDirectory = "metatube";
      StateDirectoryMode = "0750";
    };
  };
}
