{ ... }:
{
  flake.nixosModules.immich =
{ config, pkgs, env, ... }:
let
  fqdn = env.cloudSettings.fqdn;
  domain = "${env.cloudSettings.services.immich.subdomain}.${fqdn}";

  internalFqdn = env.cloudSettings.internal;
  internalDomain = "${env.cloudSettings.services.immich.subdomain}.${internalFqdn}";

  port = env.cloudSettings.services.immich.port;

  mountPoint = "/var/tmp/immich-borgbase";

  immichPath = "/data/immich";

  proxyLocation = maxBodySize: {
    recommendedProxySettings = true;
    proxyPass = "http://127.0.0.1:${toString port}";
    proxyWebsockets = true;
    extraConfig = ''
      proxy_request_buffering off;
      client_body_buffer_size 1024k;
      client_max_body_size ${maxBodySize};
      proxy_read_timeout 600s;
      proxy_send_timeout 600s;
      send_timeout 600s;
    '';
  };
in
{
  services.immich = {
    enable = true;
    package = pkgs.immich;

    port = port;
    host = "127.0.0.1";

    mediaLocation = "/persist${immichPath}";

    database = {
      enable = true;

      createDB = true;
      user = "immich";
      name = "immich";
      host = "/run/postgresql";
    };

    # The module's default: its unix socket only, no TCP port for every local user.
    redis.enable = true;

    settings = {
      server.externalDomain = "https://${domain}";
      backup.database.enabled = true;

      # The module hands _secret files to the unit with LoadCredential, which systemd reads as
      # root, so the immich user needs no access to the token.
      notifications.smtp = {
        enabled = true;
        from = "homelab@${fqdn}";
        transport = {
          host = "smtp.protonmail.ch";
          port = 587;
          username = "homelab@${fqdn}";
          password._secret = config.age.secrets.homelab_smtp_token.path;
        };
      };
    };

  };

  # Postgres
  services.postgresql = {
    ensureDatabases = [ "immich" ];
    ensureUsers = [
      {
        name = "immich";
        ensureDBOwnership = true;
      }
    ];
  };

  # Shouldn't be necessary anymore since it's under /persist/data
  environment.persistence."/persist".directories = [
    {
      directory = immichPath;
      user = "immich";
      group = "immich";
    }
  ];

  # Nginx
  # Public: share links only; the apps use the internal domain.
  services.nginx.virtualHosts.${domain} = {
    serverName = domain;

    enableACME = false;
    useACMEHost = fqdn;
    forceSSL = true;

    # Share pages only read, plus POST for password unlock, downloads and "allow upload" shares.
    extraConfig = ''
      allow all;
      ssl_verify_client on;
      if ($request_method !~ ^(GET|HEAD|POST)$) { return 405; }
    '';

    locations = {
      "/".return = "404";

      "/share/" = proxyLocation "5m";
      "/s/" = proxyLocation "5m";
      "/_app/" = proxyLocation "5m";
      # favicons, custom.css, manifest.json, timeline skeletons
      "~ ^/[\\w.-]+\\.(ico|png|css|json)$" = proxyLocation "5m";

      # Upstream's shared-link routes (Authenticated({ sharedLink: true }) in server/src/controllers, checked
      # against 3.4.2) plus the public config the web app loads: server/* and, since 3.2, public/config.
      # No {n} quantifiers: nixpkgs' config formatter splits them into blocks.
      "~ ^/api/(shared-links/(me|login)|albums/[0-9a-f-]+(/map-markers)?|assets(/[0-9a-f-]+(/(original|thumbnail|video/playback|video/stream/.+))?)?|timeline/buckets?|download/(info|archive)|search/metadata|server/(config|features|media-types|version|ping)|public/config)$" = proxyLocation "100m";
    };
  };

  services.nginx.virtualHosts.${internalDomain} = {
    serverName = internalDomain;

    enableACME = false;
    useACMEHost = internalFqdn;
    forceSSL = true;

    locations."/" = proxyLocation "100000m";
  };

  services.borgbackup.jobs."immich" = {
    # immich media lives on the rpool/safe/persist/data dataset (mounted at /persist/data),
    # so snapshot that dataset directly. immichPath is "/data/immich", i.e. "immich" within it.
    paths = [ "${mountPoint}/immich" ];

    repo = env.cloudSettings.services.immich.borg-repository;
    preHook = ''
      ${pkgs.zfs}/bin/zfs destroy rpool/safe/persist/data@immich || true
      ${pkgs.zfs}/bin/zfs snapshot rpool/safe/persist/data@immich
      ${pkgs.coreutils}/bin/mkdir -p ${mountPoint}

      # Same as ./backup.nix
      ${pkgs.zfs}/bin/mount.zfs -o ro rpool/safe/persist/data@immich ${mountPoint}
    '';
    postHook = ''
      /run/wrappers/bin/umount ${mountPoint} || /run/wrappers/bin/umount -l ${mountPoint} || true
      ${pkgs.zfs}/bin/zfs destroy rpool/safe/persist/data@immich || true
    '';
    encryption = {
      mode = "repokey-blake2";
      passCommand = "cat /run/agenix/immich-backup_passphrase";
    };

    environment.BORG_RSH = "ssh -i ${env.userSettings.bach.ssh.root.location} -o IdentitiesOnly=yes";
    environment.BORG_CACHE_DIR = "/var/cache/borg";
    compression = "auto,lzma";
    startAt = "*-*-* 02:00:00";

    user = "root";
    group = "root";
  };

  # The module's ProtectSystem=strict only lets borg write ~/.cache/borg; 0700 because the files cache lists every backed-up path.
  systemd.services.borgbackup-job-immich.serviceConfig = {
    CacheDirectory = "borg";
    CacheDirectoryMode = "0700";
  };

  # The share links reach this unit. The module's sandbox leaves the file system writable to the immich user.
  systemd.services.immich-server.serviceConfig = {
    ProtectSystem = "strict";
    # Uploads, thumbnails, encoded videos and the database dumps; /var/lib/immich and /run/immich are the
    # module's StateDirectory and RuntimeDirectory, writable anyway.
    ReadWritePaths = [ config.services.immich.mediaLocation ];
    ProtectProc = "invisible";
    LockPersonality = true;
    SystemCallArchitectures = "native";
    # Nothing in the server's JS sets priorities or rlimits (checked in 3.4.2's dist/).
    SystemCallFilter = [ "@system-service" "~@privileged" "~@resources" ];
    SystemCallErrorNumber = "EPERM";
    RemoveIPC = true;
    # No MemoryDenyWriteExecute: V8's JIT maps writable executable memory.
  };

  # Agenix
  age.secrets = {
    immich-backup_passphrase = {
      file = ../../secrets/immich-backup_passphrase.age;
    };
  };

  users.users.immich.uid = 15015;
  users.groups.immich.gid = 15015;

  users.users.redis-immich.uid = 995;
  users.groups.redis-immich.gid = 995;
}
  ;
}
