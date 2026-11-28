{ ... }:
{
  flake.nixosModules.nextcloud =
{ self, config, lib, pkgs, env, ... }:
let
  internal = env.cloudSettings.internal;
  domain = "${env.cloudSettings.services.nextcloud.subdomain}.${internal}";
  maxUploadSize = env.cloudSettings.services.nextcloud.maxUploadSize;
  client_max_body_size = env.cloudSettings.services.nextcloud.client_max_body_size;

  officeDomain = "${env.cloudSettings.services.onlyoffice.subdomain}.${internal}";
  officePort = env.cloudSettings.services.onlyoffice.port;

  fqdn = env.cloudSettings.fqdn;
  publicDomain = "${env.cloudSettings.services.nextcloud.subdomain}.${fqdn}";

  # Through the internal vhost: the public Host on 127.0.0.1 would land on the catch-all.
  publicLocation = methods: {
    proxyPass = "https://127.0.0.1";
    recommendedProxySettings = false;
    extraConfig = ''
      limit_except ${methods} { deny all; }
      proxy_ssl_server_name on;
      proxy_ssl_name ${domain};
      proxy_set_header Host ${domain};
      proxy_set_header X-Forwarded-Host $host;
      proxy_set_header X-Forwarded-For $remote_addr;
      proxy_request_buffering off;
      client_max_body_size ${client_max_body_size};
      proxy_read_timeout 600s;
      proxy_send_timeout 600s;
      send_timeout 600s;
    '';
  };
in
{
  services.nextcloud = {
    enable = true;
    package = pkgs.nextcloud35;

    hostName = domain;
    https = true;

    database.createLocally = true;
    maxUploadSize = maxUploadSize;

    datadir = "/data/nextcloud";
    home = "/data/nextcloud";

    extraAppsEnable = true;
    extraApps =  {
      inherit (config.services.nextcloud.package.packages.apps)
      calendar
      contacts
      ;
      eurooffice = pkgs.fetchNextcloudApp {
        url = "https://github.com/nextcloud-releases/eurooffice/releases/download/v11.0.6/eurooffice-v11.0.6.tar.gz";
        hash = "sha256-EqDLQWlL354pqZ1WkGnRXMcRv1QpDviuJNS2aM7quf0=";
        license = "agpl3Only";
      };
    };

    config = {
      dbtype = "pgsql";
      dbhost = "/run/postgresql";
      dbuser = "nextcloud";
      dbname = "nextcloud";
    };

    settings = {
      overwriteprotocol = "https";
      # occ and cron build absolute URLs from this; the installer left http://localhost.
      "overwrite.cli.url" = "https://${domain}";
      default_phone_region = "IT";

      # The public vhost proxies from 127.0.0.1 with the public host and the visitor's IP.
      trusted_domains = [ publicDomain ];
      trusted_proxies = [ "127.0.0.1" ];
      forwarded_for_headers = [ "HTTP_X_FORWARDED_FOR" ];
      # Cloudflare refuses bodies over 100 MB; the default chunk is 100 MiB.
      "files.chunked_upload.max_size" = 50 * 1024 * 1024;

      # Through msmtp from ./health.nix. Proton only accepts its own address as the sender.
      mail_smtpmode = "sendmail";
      mail_sendmailmode = "pipe";
      mail_from_address = "homelab";
      mail_domain = fqdn;

      maintenance_window_start = 1;

      eurooffice = {
        DocumentServerUrl = "https://${officeDomain}/";
      };
    };

    secretFile = config.age.secrets.onlyoffice_nextcloud_jwt.path;

    configureRedis = true;
    caching.redis = true;

    phpOptions = {
      "opcache.interned_strings_buffer" = "16";
    };
  };

  # OnlyOffice DocumentServer, the backend the eurooffice app talks to.
  # Creates its own postgres db/user, rabbitmq and nginx vhost.
  services.onlyoffice = {
    enable = true;

    hostname = officeDomain;
    port = officePort;

    jwtSecretFile = config.age.secrets.onlyoffice_jwt_secret.path;
    securityNonceFile = config.age.secrets.onlyoffice_nginx_nonce.path;

    # DocumentServer downloads files from Nextcloud, which resolves to this host.
    allowLocalConnections = true;
  };

  # OnlyOffice logs into RabbitMQ as guest:guest, which RabbitMQ accepts from loopback, and
  # RabbitMQ has no unix socket: so only OnlyOffice's processes may connect to it.
  networking.firewall.extraCommands = ''
    iptables -w -A OUTPUT -o lo -p tcp --dport 5672 -m owner ! --uid-owner onlyoffice -j REJECT
  '';
  networking.firewall.extraStopCommands = ''
    iptables -w -D OUTPUT -o lo -p tcp --dport 5672 -m owner ! --uid-owner onlyoffice -j REJECT 2>/dev/null || true
  '';

  # Postgres
  services.postgresql = {
    ensureDatabases = [ "nextcloud" ];
    ensureUsers = [
      {
        name = "nextcloud";
        ensureDBOwnership = true;
      }
    ];
  };

  services.postgresqlBackup = {
    enable = true;
    location = "/home/.backups/postgres/nextcloud";
    databases = [ "nextcloud" ];
    startAt = "*-*-* 03:15:00";
  };

  # Agenix
  age.secrets = {
    # Declared in ./health.nix. msmtp's passwordeval runs as the caller, here nextcloud;
    # root (the health alerts) reads it anyway. Not the nextcloud group: nginx is in it.
    homelab_smtp_token.owner = "nextcloud";

    nextcloud_root_pass = {
      file = ../../secrets/nextcloud_root_pass.age;
      owner = "nextcloud";
      group = "nextcloud";
    };

    onlyoffice_jwt_secret = {
      file = ../../secrets/onlyoffice_jwt_secret.age;
      owner = "onlyoffice";
      group = "onlyoffice";
      mode = "0440";
    };

    onlyoffice_nextcloud_jwt = {
      file = ../../secrets/onlyoffice_nextcloud_jwt.age;
      owner = "nextcloud";
      group = "nextcloud";
      mode = "0440";
    };

    onlyoffice_nginx_nonce = {
      file = ../../secrets/onlyoffice_nginx_nonce.age;
      owner = "onlyoffice";
      group = "onlyoffice";
      mode = "0440";
    };
  };

  # Persistence
  environment.persistence."/persist".directories = [
    {
      directory = "/data/nextcloud";
      user = "nextcloud";
      group = "nextcloud";
    }
    {
      directory = "/var/lib/onlyoffice";
      user = "onlyoffice";
      group = "onlyoffice";
    }
    {
      directory = "/var/lib/rabbitmq";
      user = "rabbitmq";
      group = "rabbitmq";
    }
  ];

  systemd = {
    services."nextcloud-setup" = {
      requires = [ "postgresql.service" ];
      after = [ "postgresql.service" ];
    };

    # Nextcloud looks for sendmail in PATH and falls back to /usr/sbin/sendmail
    # (lib/private/Mail/Mailer.php). php-fpm's PATH has /run/wrappers/bin, the cron unit's doesn't,
    # so mail from background jobs (activity, notifications) would fail.
    services."nextcloud-cron".path = [ "/run/wrappers" ];

    # The share links make this the one public PHP on bach; upstream sandboxes it lightly (7.9 EXPOSED in
    # systemd-analyze security, 28 Nov 2026). The master stays root: it switches the workers to nextcloud,
    # so User= and PrivateUsers= are out.
    services."phpfpm-nextcloud".serviceConfig = {
      # The phpfpm module sets "full".
      ProtectSystem = lib.mkForce "strict";
      # The module adds AF_NETLINK for postfix's setuid sendmail; mail here goes through msmtp.
      RestrictAddressFamilies = lib.mkForce [ "AF_UNIX" "AF_INET" "AF_INET6" ];
      ReadWritePaths = [ config.services.nextcloud.datadir ];
      # setuid/setgid for the workers, chown for the socket and the credentials copy in the module's
      # preStart, dac_override to delete that copy (a 0700 nextcloud directory) on restart, kill for the workers.
      CapabilityBoundingSet = [ "CAP_SETUID" "CAP_SETGID" "CAP_CHOWN" "CAP_DAC_OVERRIDE" "CAP_KILL" ];
      # msmtp's sendmail wrapper isn't setuid (programs.msmtp), so mail still works.
      NoNewPrivileges = true;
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
      SystemCallArchitectures = "native";
      SystemCallFilter = [ "@system-service" ];
      SystemCallErrorNumber = "EPERM";
      # No MemoryDenyWriteExecute: PHP's PCRE JIT (pcre.jit, on by default) maps writable executable memory.
    };
  };

  # Nginx
  services.nginx.virtualHosts.${domain} = {
    serverName = domain;

    enableACME = false;
    useACMEHost = internal;
    forceSSL = true;
  };

  # Public: share links only; office files stay download-only, the document server is internal.
  services.nginx.virtualHosts.${publicDomain} = {
    serverName = publicDomain;

    enableACME = false;
    useACMEHost = fqdn;
    forceSSL = true;

    root = config.services.nginx.virtualHosts.${domain}.root;

    # Only Cloudflare passes ssl_verify_client, and it sets CF-Connecting-IP itself.
    extraConfig = ''
      allow all;
      ssl_verify_client on;
      set_real_ip_from 0.0.0.0/0;
      set_real_ip_from ::/0;
      real_ip_header CF-Connecting-IP;

      # proxy_pass forwards the raw URI and Nextcloud's router doesn't resolve dot segments,
      # so /ocm/../s/x would pass as /s/x here and reach /ocm/{ocmPath} there.
      if ($request_uri ~* "(/|%2f)(\.|%2e)(\.|%2e)?(/|%2f|\?|$)") { return 404; }
    '';

    locations = {
      "/".return = "404";

      # Share page, password form, downloads, previews, and the text, PDF and theming routes it calls.
      # No {n} quantifiers: nixpkgs' config formatter splits them into blocks.
      "~ ^/(index\\.php/)?(s/[\\w-]+(/.*)?|csrftoken|core/mimeicon|apps/files_sharing/publicpreview/[\\w-]+|apps/files_pdfviewer/|apps/text/(public/.+|image|media|mediaPreview|attachments)|apps/theming/(theme|img|image|icon|favicon)(/.*)?)$" = publicLocation "GET POST PUT";
      # Listing, downloads and file drop uploads.
      "~ ^/public\\.php/dav/(files|uploads)/[\\w-]+(/.*)?$" = publicLocation "GET PUT PROPFIND MKCOL MOVE COPY DELETE";

      # Frontend assets straight from the webroot, so a route that only ends in .js never reaches PHP.
      # After the proxied regexes: theming generates some of its images.
      "~ ^/(core/(css|js|img|fonts|l10n)|dist|apps/[\\w-]+/(js|css|img|fonts|l10n))/.+\\.(css|js|mjs|map|json|svg|png|jpe?g|gif|webp|ico|ttf|otf|woff2?|bcmap|ftl|pfb|icc|wasm)$" = {
        priority = 1100;
        extraConfig = ''
          limit_except GET { deny all; }
          try_files $uri =404;
        '';
      };
    };
  };

  # Locations come from the upstream onlyoffice module; only TLS is added here.
  services.nginx.virtualHosts.${officeDomain} = {
    serverName = officeDomain;

    enableACME = false;
    useACMEHost = internal;
    forceSSL = true;
  };

  users.users.nextcloud.uid = 999;
  users.groups.nextcloud.gid = 999;

  # rabbitmq is not pinned here; upstream already fixes it at 85.
  users.users.onlyoffice.uid = 987;
  users.groups.onlyoffice.gid = 987;

  users.users.redis-nextcloud.group = "redis-nextcloud";
  users.groups.redis-nextcloud = {};

  users.users.redis-nextcloud.uid = 994;
  users.groups.redis-nextcloud.gid = 994;
}
  ;
}
