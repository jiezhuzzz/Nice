{
  den.aspects.nixps.camera.nixos = { config, ... }: {
    boot.extraModulePackages = [
      (config.boot.kernelPackages.callPackage (
        {
          stdenv,
          kernel,
          kernelModuleMakeFlags,
        }:
        stdenv.mkDerivation {
          pname = "nixps-camera-modules";
          inherit (kernel) version src;

          __structuredAttrs = true;
          strictDeps = true;

          unpackPhase = ''
            runHook preUnpack
            mkdir source
            tar -xf "$src" -C source --strip-components=1 --wildcards '*/drivers/media/i2c/ov08x40.c' '*/drivers/media/pci/intel/ipu-bridge.c'
            runHook postUnpack
          '';
          sourceRoot = "source";

          patches = [
            # HACK: Drop once upstream stops exposing the ov08x40 binned modes
            # behind the CVS (under discussion on linux-media as of 2026-12).
            ./ov08x40-no-cvs-binned-mode.patch
            # HACK: Drop once the kernel's ipu-bridge quirk table lists the XPS
            # 14 DA14260; as of 2026-12 mainline lists only its sibling, the
            # Dell Pro 14 Premium PA14260.
            ./ipu-bridge-da14260-upside-down.patch
          ];

          hardeningDisable = [
            "format"
            "pic"
          ];
          nativeBuildInputs = kernel.moduleBuildDependencies;
          makeFlags = kernelModuleMakeFlags;

          buildPhase = ''
            runHook preBuild
            echo 'obj-m := ov08x40.o' > drivers/media/i2c/Kbuild
            echo 'obj-m := ipu-bridge.o' > drivers/media/pci/intel/Kbuild
            for dir in drivers/media/i2c drivers/media/pci/intel; do
              make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build M="$PWD/$dir" "''${makeFlags[@]}" modules
            done
            runHook postBuild
          '';

          # depmod searches updates/ before the in-tree kernel/ directory.
          installPhase = ''
            runHook preInstall
            install -Dm444 -t "$out/lib/modules/${kernel.modDirVersion}/updates" drivers/media/i2c/ov08x40.ko drivers/media/pci/intel/ipu-bridge.ko
            runHook postInstall
          '';
        }
      ) { })
    ];
  };
}
