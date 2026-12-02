{ ... }:
{
  # pkexec runs the command with PATH=/usr/sbin:/usr/bin:/sbin:/bin:/root/bin, which holds almost
  # nothing on NixOS: /root/bin brings the system's commands.
  flake.nixosModules.poco = {
    systemd.tmpfiles.rules = [ "L /root/bin - - - - /run/current-system/sw/bin" ];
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
