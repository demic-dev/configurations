{ ... }:
{
  # A rented host downloads the whole image every time, so what NixOS installs everywhere and a container has no use
  # for stays out of it.
  flake.nixosModules.liszt =
    { lib, pkgs, ... }:
    {
      documentation.doc.enable = false;
      documentation.info.enable = false;
      documentation.nixos.enable = false;
      environment.defaultPackages = [ pkgs.rsync ];
      programs.nano.enable = false;
      services.logrotate.enable = false;
      xdg.autostart.enable = false;
      xdg.icons.enable = false;
      xdg.mime.enable = false;
      xdg.sounds.enable = false;

      # Without Perl and Python.
      home-manager.users.michele.programs.git.package = lib.mkForce pkgs.gitMinimal;
      users.users.agent.packages = [ pkgs.gitMinimal ];
    };
}
