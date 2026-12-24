{ config, inputs, self, ... }:
let
  env = import ../../../env.nix { inherit (inputs.nixpkgs) lib; };
in
{
  flake.nixosConfigurations.liszt = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit inputs self env; };
    modules = with config.flake.nixosModules; [
      inputs.home-manager.nixosModules.home-manager

      # shared aspects. Not `core`: it configures Nix and sudo, and liszt has neither.
      impermanence
      michele
      ssh
      tailscale

      liszt
      ({ pkgs, ... }: {
        nixpkgs.hostPlatform = "x86_64-linux";
        nixpkgs.config.allowUnfree = true;

        networking.hostName = "liszt";

        programs.fish.enable = true;

        # The system is replaced by a new image, never rebuilt from inside.
        nix.enable = false;
        security.sudo.enable = false;

        environment.systemPackages = with pkgs; [
          btop
          fd
          jq
          ripgrep
          tmux
          ghostty.terminfo
        ];

        # No /persist here: this keeps the persistence lines of shared aspects inert.
        environment.persistence."/persist".enable = false;

        system.stateVersion = "26.11";
      })
    ];
  };
}
