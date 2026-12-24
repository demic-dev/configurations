{ config, ... }:
{
  flake.nixosModules.liszt =
    { env, inputs, pkgs, ... }:
    {
      users.mutableUsers = false;
      users.users.michele.openssh.authorizedKeys.keys = [ env.userSettings.satie.ssh.michele.value ];
      services.openssh.authorizedKeysInHomedir = false;

      # For the agents on satie. Not the `agent` aspect, whose git config needs agenix.
      users.users.agent = {
        isNormalUser = true;
        uid = 1001;
        packages = [ pkgs.git ];
        openssh.authorizedKeys.keys = [ env.userSettings.satie.ssh.agent.value ];
      };

      # Where the NVIDIA runtime puts nvidia-smi.
      environment.extraInit = ''
        export PATH="$PATH:/usr/bin"
      '';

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

        home.stateVersion = "26.05";
      };
    };
}
