{ ... }:
{
  flake.nixosModules.poco-notes =
{ config, inputs, env, ... }:
let
  domain = "${env.cloudSettings.services.nextcloud.subdomain}.${env.cloudSettings.internal}";
in
{
  imports = [ inputs.poco-notes.nixosModules.hosting ];

  services.poco = {
    enable = true;
    url = "https://${domain}/remote.php/dav/files/micheledecillis/notes/";
    user = "micheledecillis";
    passwordFile = config.age.secrets.poco_app_pass.path;
    eventsDir = "/data/nextcloud/data/micheledecillis/files/notes/_events";
  };

  # Agenix
  age.secrets.poco_app_pass.file = ../../secrets/poco_app_pass.age;

  # Persistence: the whole of /var/lib/private, since systemd refuses a dynamic user's
  # state under it unless it is 0700, and impermanence creates parents 0755.
  environment.persistence."/persist".directories = [
    {
      directory = "/var/lib/private";
      mode = "0700";
    }
  ];
}
  ;
}
