_:
{
  # Relies on the agent aspect for the user and its home.
  flake.nixosModules.pi =
    { pkgs, ... }:
    let
      wrapper = pkgs.writeShellScriptBin "pi" ''
        exec /run/wrappers/bin/sudo -H -u agent --preserve-env=TERM,COLORTERM \
          ${pkgs.pi-coding-agent}/bin/pi "$@"
      '';
    in
    {
      environment.systemPackages = [ wrapper ];

      home-manager.users.agent =
        { config, ... }:
        {
          programs.pi-coding-agent = {
            enable = true;
            settings.skills = [ "~/.claude/skills" ];
          };

          # Out of store while the wording is tuned: an edit is live in the next session without a rebuild.
          home.file.".pi/agent/AGENTS.md".source =
            config.lib.file.mkOutOfStoreSymlink "/home/michele/repos/nixos/modules/dev/agent/AGENTS.md";
        };

      # SSH_AUTH_SOCK is deliberately not preserved: it would hand the agent the Bitwarden agent.
      security.sudo.extraRules = [
        {
          users = [ "michele" ];
          runAs = "agent";
          commands = [
            {
              command = "${pkgs.pi-coding-agent}/bin/pi";
              options = [ "NOPASSWD" "SETENV" ];
            }
          ];
        }
      ];
    };
}
