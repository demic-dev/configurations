{ ... }:
{
  flake.homeModules.nvim =
    { config, pkgs, ... }:
    {
      home.packages = [ pkgs.neovim ];

      # Out of store: vim.pack writes its lock file next to the config, which a store symlink
      # would make read-only.
      xdg.configFile."nvim".source =
        config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/repos/nvim";
    };

  # Every language server and tool the config can use: 2.9 GiB with their dependencies.
  flake.homeModules.nvim-tools =
    { pkgs, inputs, ... }:
    {
      # lowPrio: this ships git, gcc and nodejs, which other modules also install.
      home.packages = [ (pkgs.lib.lowPrio inputs.nvim.packages.${pkgs.stdenv.hostPlatform.system}.default) ];
    };
}
