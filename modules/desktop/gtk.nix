{ ... }:
{
  flake.homeModules.gtk =
{ pkgs, ... }:
{
  gtk = {
    enable = true;

    # GTK3 only: for GTK4 home-manager would @import adw-gtk3's nonexistent gtk-4.0/gtk.css.
    gtk3.theme = {
      package = pkgs.adw-gtk3;
      name = "adw-gtk3-dark";
    };

    colorScheme = "dark";

    # pocod renders poco's colours to poco.css next to gtk.css, for the skin, theme and accent.
    gtk3.extraCss = ''
      @import url("poco.css");
    '';
    gtk4.extraCss = ''
      @import url("poco.css");
    '';
  };
}
  ;
}
