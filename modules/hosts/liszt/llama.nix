{ ... }:
{
  flake.nixosModules.liszt =
    { config, pkgs, ... }:
    {
      # Without a model it's a router, which downloads and loads models on request. image.nix runs it.
      services.llama-cpp = {
        enable = true;
        # aarch64 is only the image tested on satie, on the CPU.
        package = pkgs.llama-cpp.override { cudaSupport = pkgs.stdenv.hostPlatform.isx86_64; };
        settings = {
          host = "127.0.0.1";
          port = 8080;
          # A model takes the largest context that fits, so the one before has to leave the GPU first.
          models-memory-margin = 1024;
          # The web UI by name and through `ssh -L`. By default any page open in satie's browser could call the API.
          cors-origins = "http://liszt:8080,http://localhost:8080";
        };
      };

      environment.systemPackages = [
        (pkgs.writeShellApplication {
          name = "pull-model";
          runtimeInputs = with pkgs; [ coreutils curl gawk gnugrep gnused jq ];
          runtimeEnv.LLAMA_URL = "http://127.0.0.1:${toString config.services.llama-cpp.settings.port}";
          text = builtins.readFile ./pull-model.sh;
        })
      ];
    };
}
