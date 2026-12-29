{
  den.aspects.laptop.power.nixos = {
    services.logind.settings.Login = {
      HandleLidSwitch = "sleep";
      HandleLidSwitchDocked = "ignore";
      HandlePowerKey = "sleep";
      HandleSuspendKey = "sleep";
    };

    systemd.sleep.settings.Sleep = {
      HibernateDelaySec = "30min";
      HibernateOnACPower = false;
    };

    services.thermald.enable = true;

    # noctalia-shell's battery widget reads power state over UPower, not sysfs.
    services.upower = {
      enable = true;
      percentageCritical = 7;
      percentageAction = 5;
      criticalPowerAction = "Hibernate";
    };
    services.power-profiles-daemon.enable = true;
  };
}
