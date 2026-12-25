{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkOption types;
  fixed =
    type: default:
    mkOption {
      inherit type default;
      readOnly = true;
    };
in
{
  options.nice = {
    fixed = fixed types.raw fixed;

    user = {
      name = fixed types.str "jie";
      fullName = fixed types.str "jiezhuzzz";
      email = fixed types.str "jiezzz@duck.com";
      signingKey = fixed types.str "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPqAEvgo0iyCrzXC2i03sTHQIAgSbzwPp9U44fIOGXMu";
    };

    facts = {
      domain = fixed types.str "jiezhu.me";
      homelab = fixed types.str "nixmachine.taile3de9d.ts.net";
      uchicago = {
        vpn = fixed types.str "vpn.uchicago.edu";
        host = fixed types.str "linux.cs.uchicago.edu";
        port = fixed types.port 2222;
      };
    };
  };

  config._module.args.nice = config.nice;
}
