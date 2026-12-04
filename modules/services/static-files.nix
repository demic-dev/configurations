{ ... }:
{
  flake.nixosModules.static-files =
{ pkgs, env, ... }:
let
  fqdn = env.cloudSettings.fqdn;
  domain = "${env.cloudSettings.services.static-files.subdomain}.${fqdn}";
  filesRoot = "/data/static-files";
  cvGithubUri = "demic-dev/cv";
in
{
  # Fetch the latest built resume from the cv repo and publish it.
  # Copied (not symlinked) into place so it stays subject to the same
  # disable_symlinks/try_files hardening as everything else being served.
  systemd.services.cv-resume = {
    description = "Fetch and publish resume PDF into static files";
    path = [ pkgs.nix pkgs.git ];
    startAt = "*:0/5";
    environment.HOME = "/var/lib/static-files";
    # GitHub sometimes resets the connection. Two retries 30 s apart, then the start limit fails
    # the unit and the failure mail goes out. The 2 min window stays clear of the 5 min timer.
    startLimitBurst = 3;
    startLimitIntervalSec = 120;
    serviceConfig = {
      Type = "oneshot";
      User = "static-files";
      Group = "static-files";
      StateDirectory = "static-files";
      Restart = "on-failure";
      RestartSec = 30;
      # The default mode passes through the failed state on each restart, which triggers OnFailure=.
      RestartMode = "direct";

      # Evaluates code from GitHub every 5 minutes; the build itself runs in the nix-daemon's sandbox.
      ProtectSystem = "strict";
      ReadWritePaths = [ filesRoot ];
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      NoNewPrivileges = true;
      CapabilityBoundingSet = "";
      ProtectProc = "invisible";
      ProtectClock = true;
      ProtectHostname = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectKernelLogs = true;
      ProtectControlGroups = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
      RestrictAddressFamilies = [ "AF_UNIX" "AF_INET" "AF_INET6" ];
      SystemCallArchitectures = "native";
      SystemCallFilter = [ "@system-service" "~@privileged" "~@resources" ];
      SystemCallErrorNumber = "EPERM";
      PrivateUsers = true;
      UMask = "0077";
      RemoveIPC = true;
      MemoryDenyWriteExecute = true;
    };
    script = ''
      set -e

      rev=$(git ls-remote https://github.com/${cvGithubUri} HEAD)
      rev=''${rev%%[[:space:]]*}
      if [ "$rev" = "$(cat "$STATE_DIRECTORY/rev" 2>/dev/null)" ] && [ -e ${filesRoot}/resume.pdf ]; then
        exit 0
      fi

      out=$(nix build github:${cvGithubUri}/$rev --no-link --print-out-paths --extra-experimental-features nix-command --extra-experimental-features flakes --no-write-lock-file)
      install -m 0640 "$out/resume.pdf" ${filesRoot}/resume.pdf
      echo "$rev" > "$STATE_DIRECTORY/rev"
    '';
  };

  # Nginx
  services.nginx.virtualHosts.${domain} = {
    serverName = domain;

    enableACME = false;
    useACMEHost = fqdn;
    forceSSL = true;

    extraConfig = ''
      allow all;
      ssl_verify_client on;
    '';

    root = filesRoot;

    # Dotfiles (.htaccess, .git, ...).
    locations."~ /\\." = {
      extraConfig = ''
        deny all;
        return 404;
      '';
    };

    locations."/" = {
      extraConfig = ''
        autoindex off;
        # Nothing outside ${filesRoot} can be reached even if a link is dropped into it.
        disable_symlinks on;
        # Only regular files, no fallbacks.
        try_files $uri =404;
      '';
    };
  };

  # Persistence
  environment.persistence."/persist".directories = [
    {
      directory = filesRoot;
      user = "static-files";
      group = "static-files";
      # Group-writable + setgid so files dropped in by group members
      # stay readable by nginx via the static-files group.
      mode = "2770";
    }
  ];

  # Dedicated owner for the content; nginx only gets group (read) access.
  users.users.static-files = {
    isSystemUser = true;
    group = "static-files";
    uid = 990;
  };
  users.groups.static-files = {
    gid = 990;
    members = [ env.userSettings.bach.user ];
  };

  users.users.nginx.extraGroups = [ "static-files" ];
}
  ;
}
