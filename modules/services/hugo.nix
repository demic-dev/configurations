{ ... }:
{
  flake.nixosModules.hugo =
{ pkgs, env, ... }:
let
  fqdn = env.cloudSettings.fqdn;
  # An out-link in the unit's StateDirectory, which the website user owns.
  webRoot = "/var/lib/website/site";
  githubUri = "demic-dev/website";
  filesRoot = "/data/static-files";

  # Download cv with my name already on it for smoother organization
  staticFilesLocations = {
    "= /resume" = {
      alias = "${filesRoot}/resume.pdf";
      extraConfig = ''
        add_header Content-Disposition 'inline; filename="michele-de-cillis-cv.pdf"';
      '';
    };
  };
in
{
  systemd.services.${fqdn} = {
    enable = true;
    description = ''
      https://${fqdn} source
    '';
    path = [ pkgs.nix pkgs.git ];
    environment.HOME = "/var/lib/website";
    serviceConfig = {
      Type = "oneshot";
      User = "website";
      Group = "website";
      StateDirectory = "website";

      # Evaluates code from GitHub every 5 minutes; the build itself runs in the nix-daemon's sandbox.
      ProtectSystem = "strict";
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
    startAt = "*:0/5";
    script = ''
      set -e

      rev=$(git ls-remote https://github.com/${githubUri} HEAD)
      rev=''${rev%%[[:space:]]*}
      if [ "$rev" = "$(cat "$STATE_DIRECTORY/rev" 2>/dev/null)" ] && [ -e ${webRoot} ]; then
        exit 0
      fi

      nix build github:${githubUri}/$rev --out-link ${webRoot} --extra-experimental-features nix-command --extra-experimental-features flakes --no-write-lock-file
      echo "$rev" > "$STATE_DIRECTORY/rev"
    '';
  };

  users.users.website = {
    isSystemUser = true;
    group = "website";
    uid = 991;
  };
  users.groups.website.gid = 991;

  # Nginx
  services.nginx.virtualHosts = {
    ${fqdn} = {
      serverName = fqdn;

      useACMEHost = fqdn;
      forceSSL = true;

      extraConfig = ''
        allow all;
        ssl_verify_client on;
      '';

      root = webRoot;

      locations = staticFilesLocations;
    };
    "www.${fqdn}" = {
      serverName = "www.${fqdn}";

      enableACME = false;
      useACMEHost = fqdn;
      forceSSL = true;

      extraConfig = ''
        allow all;
        ssl_verify_client on;
      '';

      root = webRoot;

      locations = staticFilesLocations;
    };
  };
}
  ;
}
