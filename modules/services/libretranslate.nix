{ ... }:
{
  flake.nixosModules.libretranslate =
{ env, ... }:
let
  fqdn = env.cloudSettings.internal;
  domain = "${env.cloudSettings.services.libretranslate.subdomain}.${fqdn}";
in
{
  services.libretranslate = {
    enable = true;
    inherit domain;
    configureNginx = true;

    # The models are downloaded again if lost, so they go to /var/cache, off the tmpfs root and out of backups.
    dataDir = "/var/cache/libretranslate";

    # Only these pairs are downloaded and loaded into RAM. Models are fetched only while fewer than two are
    # installed (check_and_install_models in libretranslate/init.py): adding a language later needs
    # updateModels for one start.
    extraArgs.load-only = "en,it,es,fr,da";
  };

  # Measured after the first deploy with these five languages: 1.4 GiB anon. If it grows past the cap,
  # it gets OOM-killed instead of Immich or Nextcloud. zram is RAM too, hence MemorySwapMax.
  # The nixpkgs module sets no Restart=.
  systemd.services.libretranslate.serviceConfig = {
    MemoryMax = "2G";
    MemorySwapMax = "256M";
    Restart = "on-failure";
  };

  # Nginx: the upstream module defines the vhost and its locations.
  services.nginx.virtualHosts.${domain} = {
    enableACME = false;
    useACMEHost = fqdn;
    forceSSL = true;
  };

  # The ids bach assigned on the first deploy, which own /var/cache/libretranslate.
  users.users.libretranslate.uid = 996;
  users.groups.libretranslate.gid = 992;
}
  ;
}
