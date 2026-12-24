{ ... }:
{
  # `ssh liszt` on the machine that rents it.
  flake.homeModules.liszt-client =
    { config, pkgs, ... }:
    {
      programs.ssh.settings.liszt = {
        User = config.home.username;
        IdentityFile = "~/.ssh/id_ed25519";
        AddKeysToAgent = "yes";

        # Every rental makes its own host key: the image can't carry one, and the rented host could read one passed
        # at runtime. Tailscale has already authenticated the node.
        StrictHostKeyChecking = "no";
        UserKnownHostsFile = "/dev/null";
        LogLevel = "ERROR";

        # The node online now, whatever its name: a rental that was killed keeps `liszt` until the tailnet drops it,
        # and the next one is `liszt-1`.
        ProxyCommand = toString (
          pkgs.writeShellScript "liszt-proxy" ''
            ip=$(${pkgs.tailscale}/bin/tailscale status --json | ${pkgs.jq}/bin/jq -r '
              [.Peer[]? | select(.Online and .HostName == "liszt" and (.Tags // [] | index("tag:liszt")))]
              | sort_by(.Created) | last | .TailscaleIPs[0] // empty')
            if [ -z "$ip" ]; then
              echo "liszt is not on the tailnet" >&2
              exit 1
            fi
            exec ${pkgs.netcat}/bin/nc "$ip" 22
          ''
        );
      };
    };
}
