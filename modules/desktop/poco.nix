{ ... }:
{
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

      # The palette opens terminal apps, and Make permanent its diff, through xdg-terminal-exec.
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
