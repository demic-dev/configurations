{ ... }:
{
  flake.homeModules.xdg =
{ config, ... }:
{
  # Default apps live in a file of this repo that ~/.config/mimeapps.list links to, so poco's
  # Settings can change them and Make permanent commits the change.
  xdg.configFile."mimeapps.list".source =
    config.lib.file.mkOutOfStoreSymlink "/home/michele/nixos/modules/desktop/mimeapps.list";
}
  ;
}
