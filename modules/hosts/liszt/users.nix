{ config, ... }:
{
  flake.nixosModules.liszt =
    { env, inputs, ... }:
    {
      users.mutableUsers = false;
      users.users.michele.openssh.authorizedKeys.keys = [ env.userSettings.satie.ssh.michele.value ];
      services.openssh.authorizedKeysInHomedir = false;

      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
      home-manager.extraSpecialArgs = { inherit inputs; };
      home-manager.users.michele = { lib, pkgs, ... }: {
        home.username = "michele";
        home.homeDirectory = "/home/michele";

        imports = with config.flake.homeModules; [ git fish nvim ];

        # The part of nvim-tools worth its size in an image that is downloaded on every rental.
        home.packages = with pkgs; [
          basedpyright
          gcc
          lazygit
          ruff
          tree-sitter
        ];

        # It wraps `nix`, which isn't here.
        programs.nix-your-shell.enable = lib.mkForce false;

        home.sessionVariables.EDITOR = "nvim";
        # Where the NVIDIA runtime puts nvidia-smi.
        home.sessionPath = [ "/usr/bin" ];

        home.stateVersion = "26.05";
      };
    };
}
