{
  lib,
  python3,
  qt6,
  stdenv,
}:
let
  # nixpkgs' binary cache often lacks qtwebengine for macOS, and building it
  # means compiling Chromium. WebKit ships with the system there.
  useQt = !stdenv.hostPlatform.isDarwin;
in
python3.pkgs.buildPythonApplication {
  pname = "anyconnect-login";
  version = "0.1.0";
  pyproject = false;
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.fileFilter (file: file.hasExt "py") ./.;
  };
  nativeBuildInputs = lib.optional useQt qt6.wrapQtAppsHook;
  buildInputs = lib.optional useQt qt6.qtbase;
  dependencies = [
    (if useQt then python3.pkgs.pyqt6-webengine else python3.pkgs.pyobjc-framework-WebKit)
  ];
  nativeCheckInputs = [ python3.pkgs.pytestCheckHook ];
  installPhase = ''
    runHook preInstall
    install -Dm755 anyconnect_login.py $out/bin/anyconnect-login
    runHook postInstall
  '';
  dontWrapQtApps = true;
  preFixup = lib.optionalString useQt ''
    makeWrapperArgs+=("''${qtWrapperArgs[@]}")
  '';
  meta = {
    description = "Sign in to a Cisco AnyConnect gateway through its SSO page and print the session cookie";
    mainProgram = "anyconnect-login";
    platforms = lib.platforms.darwin ++ lib.platforms.linux;
  };
}
