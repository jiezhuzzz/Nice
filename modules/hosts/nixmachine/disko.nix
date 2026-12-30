{
  inputs,
  nice,
  ...
}:
{
  flake-file.inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.nixmachine.disko.nixos =
    { lib, ... }:
    let
      nvme0Id = "nvme-Samsung_SSD_9100_PRO_with_Heatsink_4TB_S7ZRNJ0Y700069V";
      nvme1Id = "nvme-Samsung_SSD_9100_PRO_with_Heatsink_4TB_S7ZRNJ0Y407276L";

      hddIds = {
        sdb = "ata-ST12000VN0008-2PH103_ZTN1C4RV";
        sdc = "ata-ST12000VN0008-2PH103_ZTN1CHSK";
        sdd = "ata-ST12000VN0008-2PH103_ZLW2JZGQ";
        sde = "ata-ST12000VN0008-2PH103_ZTN1DT63";
        sdf = "ata-ST12000VN0008-2PH103_ZL2P31JY";
        sdg = "ata-ST12000VN0008-3MH101_ZZ30HNRX";
        sdh = "ata-ST12000VN0008-2PH103_ZLW2JM3L";
        sdi = "ata-ST12000VN0008-3MH101_ZZ30E2PZ";
      };

      shared = group: {
        inherit group;
        user = "root";
        mode = "2775";
      };
      private = {
        user = nice.user.name;
        group = "users";
        mode = "0700";
      };
      dataMounts = {
        "/tank/media" = shared "media";
        "/tank/photos" = shared "media";
        # 0711 lets a service user reach its own subdirectory without listing the
        # rest.
        "/tank/backups" = {
          user = "root";
          group = "root";
          mode = "0711";
        };
        "/tank/research/datasets" = private;
        "/tank/research/outputs" = private;
        "/scratch/games" = shared "games";
        "/scratch/research" = private;
      };

      poolOptions = {
        ashift = "12";
        autotrim = "on";
      };
      rootFsOptions = {
        compression = "zstd";
        atime = "off";
        xattr = "sa";
        acltype = "posixacl";
        dnodesize = "auto";
        mountpoint = "none";
        canmount = "off";
      };

      mkHdd = id: {
        type = "disk";
        device = "/dev/disk/by-id/${id}";
        content = {
          type = "gpt";
          partitions.zfs = {
            size = "100%";
            content = {
              type = "zfs";
              pool = "tank";
            };
          };
        };
      };

      # Partition names matter: disko derives partlabels `disk-<diskname>-<partname>`
      # from them, and tank's special-vdev members reference those labels by literal
      # path below. The `fast` partition holds the scratch pool under the label the
      # disks already carry.
      mkNvme = id: espMount: {
        type = "disk";
        device = "/dev/disk/by-id/${id}";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              size = "2G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = espMount;
                # Either NVMe may be the dead one: without nofail its missing ESP
                # drops boot into emergency mode.
                mountOptions = [
                  "umask=0077"
                  "nofail"
                ];
              };
            };
            special = {
              size = "512G";
              content = {
                type = "zfs";
                pool = "tank";
              };
            };
            rpool = {
              size = "1024G";
              content = {
                type = "zfs";
                pool = "rpool";
              };
            };
            fast = {
              size = "100%";
              content = {
                type = "zfs";
                pool = "scratch";
              };
            };
          };
        };
      };
    in
    {
      imports = [ inputs.disko.nixosModules.disko ];

      disko.devices = {
        disk = {
          nvme0 = mkNvme nvme0Id "/boot";
          nvme1 = mkNvme nvme1Id "/boot/.fallback";
        }
        // lib.mapAttrs (_: mkHdd) hddIds;

        zpool = {
          rpool = {
            type = "zpool";
            mode = "mirror";
            options = poolOptions;
            rootFsOptions = rootFsOptions // {
              "com.sun:auto-snapshot" = "false";
            };
            datasets = {
              "root" = {
                type = "zfs_fs";
                mountpoint = "/";
                options.mountpoint = "legacy";
              };
              "nix" = {
                type = "zfs_fs";
                mountpoint = "/nix";
                options = {
                  mountpoint = "legacy";
                  atime = "off";
                  recordsize = "128K";
                };
              };
              "home" = {
                type = "zfs_fs";
                mountpoint = "/home";
                options.mountpoint = "legacy";
              };
              "var" = {
                type = "zfs_fs";
                mountpoint = "/var";
                options.mountpoint = "legacy";
              };
              "var/log" = {
                type = "zfs_fs";
                mountpoint = "/var/log";
                options = {
                  mountpoint = "legacy";
                  recordsize = "16K";
                  "com.sun:auto-snapshot" = "false";
                };
              };
              # Safety reserve so a 100%-full pool doesn't brick.
              "reserved" = {
                type = "zfs_fs";
                options = {
                  mountpoint = "none";
                  refreservation = "10G";
                };
              };
            };
          };

          # The special mirror is CRITICAL: lose both NVMes simultaneously and the
          # whole pool is gone.
          tank = {
            type = "zpool";
            mode.topology = {
              type = "topology";
              vdev = [
                {
                  mode = "raidz2";
                  members = lib.attrNames hddIds;
                }
              ];
              special = [
                {
                  mode = "mirror";
                  members = [
                    "/dev/disk/by-partlabel/disk-nvme0-special"
                    "/dev/disk/by-partlabel/disk-nvme1-special"
                  ];
                }
              ];
            };
            options = poolOptions;
            rootFsOptions = rootFsOptions // {
              mountpoint = "/tank";
            };
            # special_small_blocks must stay below recordsize, else ALL writes land
            # on the special vdev. Once special is full, overflow goes back to HDD
            # silently.
            datasets = {
              "media" = {
                type = "zfs_fs";
                mountpoint = "/tank/media";
                options = {
                  recordsize = "1M";
                  special_small_blocks = "0";
                };
              };
              "photos" = {
                type = "zfs_fs";
                mountpoint = "/tank/photos";
                options = {
                  recordsize = "1M";
                  special_small_blocks = "16K";
                };
              };
              "backups" = {
                type = "zfs_fs";
                mountpoint = "/tank/backups";
              };
              "research" = {
                type = "zfs_fs";
                options = {
                  canmount = "off";
                  recordsize = "1M";
                  special_small_blocks = "64K";
                };
              };
              "research/datasets" = {
                type = "zfs_fs";
                mountpoint = "/tank/research/datasets";
              };
              "research/outputs" = {
                type = "zfs_fs";
                mountpoint = "/tank/research/outputs";
              };
            };
          };

          # NO REDUNDANCY: losing either NVMe loses the entire pool. Keep canonical
          # copies of anything important on rpool, tank, or remote storage.
          scratch = {
            type = "zpool";
            mode = ""; # empty mode = stripe
            options = poolOptions;
            rootFsOptions = rootFsOptions // {
              compression = "lz4";
              mountpoint = "/scratch";
            };
            datasets = {
              "games" = {
                type = "zfs_fs";
                mountpoint = "/scratch/games";
                options.recordsize = "1M";
              };
              "research" = {
                type = "zfs_fs";
                mountpoint = "/scratch/research";
                options = {
                  recordsize = "128K";
                  quota = "3T";
                };
              };
            };
          };
        };
      };

      # Each project and benchmark is a dataset made with `zfs create`, which only
      # zfs-mount.service can mount. It must own the declared mounts too: systemd
      # mounting them from fstab races it at boot.
      fileSystems = lib.mapAttrs (_: _: { enable = false; }) dataMounts;
      boot.zfs.extraPools = [
        "tank"
        "scratch"
      ];
      systemd.tmpfiles.settings."10-data-mounts" = lib.mapAttrs (_: z: { inherit z; }) dataMounts;

      services.sanoid = {
        enable = true;
        templates.durable = {
          hourly = 24;
          daily = 30;
          monthly = 6;
          yearly = 0;
          autosnap = true;
          autoprune = true;
        };
        # Enough to undo a bad delete in data that can be downloaded again.
        templates.undo = {
          hourly = 0;
          daily = 7;
          monthly = 0;
          yearly = 0;
          autosnap = true;
          autoprune = true;
        };
        datasets = {
          "rpool/home".useTemplate = [ "durable" ];
          "rpool/var".useTemplate = [ "durable" ];
          "tank/research/outputs" = {
            useTemplate = [ "durable" ];
            recursive = true;
          };
          "tank/photos".useTemplate = [ "durable" ];
          "tank/media".useTemplate = [ "undo" ];
          "tank/backups".useTemplate = [ "durable" ];
        };
      };
    };
}
