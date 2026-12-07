{ ... }:
{
  flake.nixosModules.poco =
    { config, env, inputs, pkgs, ... }:
    {
      imports = [
        inputs.poco.nixosModules.default
        inputs.poco.inputs.tether.nixosModules.default
      ];

      programs.poco.greeter = {
        enable = true;
        user = env.userSettings.${config.networking.hostName}.user;
      };

      # poco's portal backend in the system profile, where xdg-desktop-portal looks for backends.
      # The user's niri-portals.conf (modules/desktop/xdg.nix) decides which interfaces it serves.
      # Not programs.poco.portal.enable: its Access mapping conflicts with programs.niri's.
      xdg.portal.extraPortals = [ inputs.poco.packages.${pkgs.stdenv.hostPlatform.system}.pocod ];

      # pkexec runs the command with PATH=/usr/sbin:/usr/bin:/sbin:/bin:/root/bin, which holds almost
      # nothing on NixOS: /root/bin brings the system's commands.
      systemd.tmpfiles.rules = [ "L /root/bin - - - - /run/current-system/sw/bin" ];

      # The iPhone in Settings › Phone, through Tether: BlueZ's experimental mode and the
      # adapter's hands-free class for messages and notifications, Avahi publishing and TCP 5134
      # for Wi-Fi. poco's package leaves out Tether's own pairing dialog, so pairing shows in
      # poco; Tether's default package would bring the dialog back.
      programs.tether = {
        enable = true;
        package = inputs.poco.packages.${pkgs.stdenv.hostPlatform.system}.tether;
        bluetooth.enable = true;
        wifi.enable = true;
        wifi.openFirewall = true;
      };
    };

  flake.homeModules.poco =
    { inputs, pkgs, ... }:
    {
      imports = [ inputs.poco.homeModules.default ];

      # pocod and the shell as user services; ~/.config/poco is this checkout's folder, so changes made
      # in Settings land in git and Make permanent commits them.
      programs.poco = {
        enable = true;
        settings = "/home/michele/nixos/modules/desktop/poco";
        # tetherd as a user service, for the phone and the AirPods extras.
        phone.enable = true;
      };

      # sudo goes through polkit, so poco's admin dialog asks for the password and shows the command.
      programs.fish.shellAliases.sudo = "pkexec --keep-cwd";

      # The palette opens terminal apps through xdg-terminal-exec.
      home.packages = [ pkgs.xdg-terminal-exec ];
      xdg.configFile."xdg-terminals.list".text = ''
        com.mitchellh.ghostty.desktop
      '';

      # Qt apps take pocod's palette through qt5ct and qt6ct.
      qt = {
        enable = true;
        platformTheme.name = "qtct";
      };
      xdg.configFile."qt5ct/qt5ct.conf".text = ''
        [Appearance]
        color_scheme_path=/home/michele/.config/qt5ct/colors/poco.conf
        custom_palette=true
      '';
      xdg.configFile."qt6ct/qt6ct.conf".text = ''
        [Appearance]
        color_scheme_path=/home/michele/.config/qt6ct/colors/poco.conf
        custom_palette=true
      '';
    };
}
