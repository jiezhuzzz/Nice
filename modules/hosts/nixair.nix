{ den, ... }: {
  den.aspects.nixair = {
    includes = [ den.aspects.darwin-workstation ];
    darwin.system.defaults.NSGlobalDomain._HIHideMenuBar = false;
  };
}
