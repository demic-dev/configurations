{ config, ... }:
let
  inherit (config.flake) homeModules;
in
{
  flake.nixosModules.niri = {
    programs.niri.enable = true;
  };

  flake.homeModules.niri =
    { config, pkgs, ... }:
    {
      imports = [ homeModules.screenshot-niri ];

      home.packages = with pkgs; [
        wl-clipboard
        xwayland-satellite
      ];

      # niri has no hyprcursor support, so the vendored macOS theme cannot follow us here.
      home.pointerCursor = {
        enable = true;
        package = pkgs.adwaita-icon-theme;
        name = "Adwaita";
        size = 24;
        gtk.enable = true;
      };

      # pocod edits this file from Settings and Make permanent commits it, like ~/.config/poco.
      xdg.configFile."niri/config.kdl".source =
        config.lib.file.mkOutOfStoreSymlink "/home/michele/nixos/modules/desktop/niri/config.kdl";
    };
}
