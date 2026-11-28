{ ... }:
{
  flake.nixosModules.calibre =
{ env, ... }:
let
  fqdn = env.cloudSettings.fqdn;
  domain = "${env.cloudSettings.services.calibre.subdomain}.${fqdn}";

  internalFqdn = env.cloudSettings.internal;
  internalDomain = "${env.cloudSettings.services.calibre.subdomain}.${internalFqdn}";

  port = env.cloudSettings.services.calibre.port;
  calibreLibrary = "/data/nextcloud/data/micheledecillis/files/calibre";
in
{
  services.calibre-web = {
    enable = true;
    listen.port = port;
    # The library lives in Nextcloud's data dir, where the nextcloud group
    # only reads: uploads need the owner. Writes stay confined to the library
    # by the unit's ReadWritePaths.
    user = "nextcloud";
    group = "nextcloud";

    options = {
      # Using NextCloud library!
      calibreLibrary = calibreLibrary;
      enableBookUploading = true;
    };
  };

  # Nginx
  # calibre-web doesn't throttle wrong OPDS passwords: limiter.check() is commented out in
  # verify_password (cps/usermanagement.py, 0.6.27). Keyed on the visitor, not on Cloudflare's edge:
  # only Cloudflare passes ssl_verify_client, and it sets CF-Connecting-IP itself.
  services.nginx.appendHttpConfig = ''
    limit_req_zone $http_cf_connecting_ip zone=opds:1m rate=1r/s;
  '';

  # Only the OPDS feed is public, for KOReader on the Kindle.
  services.nginx.virtualHosts.${domain} = {
    serverName = domain;

    enableACME = false;
    useACMEHost = fqdn;
    forceSSL = true;

    extraConfig = ''
      allow all;
      ssl_verify_client on;
    '';

    locations."/".return = "404";
    locations."/opds" = {
      recommendedProxySettings = true;
      proxyPass = "http://[::1]:${toString port}";
      # The burst is a guess at a KOReader page of covers; raise it if browsing gets 429s.
      extraConfig = ''
        limit_req zone=opds burst=60 nodelay;
        limit_req_status 429;
      '';
    };
  };

  services.nginx.virtualHosts.${internalDomain} = {
    serverName = internalDomain;

    enableACME = false;
    useACMEHost = internalFqdn;
    forceSSL = true;

    locations."/" = {
      recommendedProxySettings = true;
      proxyPass = "http://[::1]:${toString port}";

      proxyWebsockets = true;
      extraConfig = ''
        client_max_body_size 50000M;
        proxy_read_timeout   600s;
        proxy_send_timeout   600s;
        send_timeout         600s;
      '';
    };
  };

  # Persistence
  environment.persistence."/persist".directories = [
    {
      directory = "/var/lib/calibre-web";
      user = "nextcloud";
      group = "nextcloud";
    }
    # calibreLibrary already persisted under /data/nextcloud
  ];
}
  ;
}
