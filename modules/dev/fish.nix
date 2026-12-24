{ inputs, ... }:
let
  env = import ../../env.nix { inherit (inputs.nixpkgs) lib; };
in
{
  flake.homeModules.fish =
    { config, pkgs, lib, osConfig, ... }:
    let
      commandsSection = lib.head (lib.splitString "\n## " (lib.elemAt (lib.splitString "\n## Commands\n" (builtins.readFile ../../docs/shell.md)) 1));
      commands = lib.filter (h: builtins.match "[a-z-]+" h != null) (map (lib.removePrefix "### ") (lib.filter (lib.hasPrefix "### ") (lib.splitString "\n" commandsSection)));
      nixpkgsDate = with inputs.nixpkgs; "${builtins.substring 0 4 lastModifiedDate}-${builtins.substring 4 2 lastModifiedDate}-${builtins.substring 6 2 lastModifiedDate}";
    in
    {
      programs.fish = {
        enable = true;

        shellAliases = {
          ls = "ls --color=auto";
          ll = "ls -alF --color=auto";
          la = "ls -A --color=auto";
        };

        functions = {
          fish_greeting = ''
            set -q IN_NIX_SHELL; and return
            set -l lines (begin
              echo "nixpkgs   ${inputs.nixpkgs.shortRev} (${nixpkgsDate})"
              set -l gen (readlink /nix/var/nix/profiles/system 2>/dev/null | string match -rg 'system-(\d+)-link')
              and set -l built (stat -c %Y /nix/var/nix/profiles/system 2>/dev/null)
              and echo "rebuilt   generation $gen, "(date -d @$built '+%F %R')
              echo "packages  ${toString (lib.length osConfig.environment.systemPackages + lib.length config.home.packages)}"
              set -l up (${pkgs.procps}/bin/uptime ${if osConfig.boot.isContainer then "-cp" else "-p"} 2>/dev/null | string replace 'up ' "")
              and echo "uptime    $up"
              ${if osConfig.boot.zfs.enabled then ''
                zpool list -H -o name,health,capacity 2>/dev/null | while read -l name health cap
                  echo "pool      $name $health, $cap full"
                end
              '' else ''
                set -l disk (df -h --output=used,size,pcent / 2>/dev/null)[2]
                and echo "disk      / "(string trim -- $disk | string replace -r '(\S+)\s+(\S+)\s+(\S+)' '$1 of $2 ($3)')
              ''}
              ${if osConfig.boot.isContainer then "" else ''
                set -l failed (systemctl list-units --failed --plain --no-legend 2>/dev/null; systemctl --user list-units --failed --plain --no-legend 2>/dev/null)
                set -q failed[1]; and echo "failed    "(string split -f1 ' ' -- $failed | string join ', ')
                set -l changed
                for f in kernel initrd kernel-modules
                  test (path resolve /run/booted-system/$f) = (path resolve /run/current-system/$f); or set -a changed $f
                end
                set -q changed[1]; and echo "reboot    pending, "(string join ', ' $changed)" changed"
              ''}
              set -l installed
              for c in ${lib.concatStringsSep " " commands}
                type -q $c; and set -a installed $c
              end
              # Wrapped at 66 columns, which with the 14-column logo keeps the greeting within 80: a line the terminal wraps breaks the logo.
              set -l row "commands "
              for word in (string join ', ' -- $installed | string split ' ') '(man configurations)'
                if test (string length -- "$row $word") -gt 66
                  echo $row
                  set row "         "
                end
                set row "$row $word"
              end
              echo $row
            end)
            set -l logo '  \\\\  \\\\ //' ' ==\\\\__\\\\/ //' '   //   \\\\//' '==//     //==' ' //\\\\___//' '// /\\\\  \\\\==' '  // \\\\  \\\\'
            for i in (seq (math max (count $logo), (count $lines)))
              set_color blue; printf '%-14s' $logo[$i]; set_color normal
              echo $lines[$i]
            end
          '';
        };

        plugins = [
          { name = "bass"; src = pkgs.fishPlugins.bass.src; }
          { name = "bobthefish"; src = pkgs.fishPlugins.bobthefish.src; }
        ];

        # bobthefish tuning, then `motd`. Order 2000 puts this after direnv's hook (mkAfter, 1500), so `motd` runs after direnv's export on each prompt: direnv sets variables in no fixed order, so a handler on one of them can see the others stale.
        interactiveShellInit = lib.mkOrder 2000 ''
          set -g theme_display_date no
          set -g theme_display_screen yes
          set -g theme_display_cmd_duration yes

          # fish reads its completion directories from XDG_DATA_DIRS only at startup: pick up a dev shell's as direnv loads it.
          function __direnv_completions --on-variable XDG_DATA_DIRS
            for dir in (string split : -- $XDG_DATA_DIRS)/fish/vendor_completions.d
              test -d $dir; and not contains -- $dir $fish_complete_path; and set -g fish_complete_path $dir $fish_complete_path
            end
          end

          function motd --on-event fish_prompt
            test "$MOTD$MOTD_LOGO" = "$__motd_shown"; and return
            set -g __motd_shown "$MOTD$MOTD_LOGO"
            test -n "$MOTD"; or return
            # Without direnv (`nix develop`), the nearest flake.nix above is the flake `nix develop` found the same way.
            set -l root $PWD
            if set -q DIRENV_DIR
              set root (string sub -s 2 -- $DIRENV_DIR)
            else
              set -l dir $PWD
              while test $dir != /
                if test -e $dir/flake.nix
                  set root $dir
                  break
                end
                set dir (path dirname $dir)
              end
            end
            set -l lines (path basename $root) (string trim -r -- $MOTD | string split \n)
            set -l logo ' \\' '  \\' '  /\\' ' /  \\'
            set -q MOTD_LOGO; and set logo (string trim -r -- $MOTD_LOGO | string split \n)
            set -l width (math 2 + (string length -- $logo | sort -n)[-1])
            for i in (seq (math max (count $logo), (count $lines)))
              set_color blue; printf "%-$width"s $logo[$i]; set_color normal
              echo $lines[$i]
            end
          end
        '';
      };

      programs.nix-your-shell.enable = true;

      home.packages = [ inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.configurations-man ];
    };

  # Commands that act on bach and satie: they need this checkout, their ssh keys or the repos group.
  flake.homeModules.homelab =
    { osConfig, ... }:
    let
      # The host this home config is deployed on. env.nix drives networking.hostName, so looking the name back up in userSettings gives us that host's configPath for free.
      host = osConfig.networking.hostName;
      inherit (env.userSettings.${host}) configPath;
    in
    {
      programs.fish = {
        # Unlock bach's ZFS pool from its initrd SSH (see hosts/bach/zfs.nix)
        shellAliases.unlock-bach = "ssh root@${env.userSettings.bach.network.ip.v4} -p 2222";

        functions = {
          # `update [--build host] [--deploy host] [--mode switch|boot|test|…] [nixos-rebuild args]`; defaults: this host, switch.
          update = ''
            argparse -i 'b/build=' 'd/deploy=' 'm/mode=' -- $argv
            or return 1
            set -l deploy ${host}
            set -q _flag_deploy; and set deploy $_flag_deploy
            set -l mode switch
            set -q _flag_mode; and set mode $_flag_mode

            set -l args $mode --flake ${configPath}#$deploy
            if set -q _flag_build; and test $_flag_build != ${host}
              set -a args --build-host $_flag_build
            end
            if test $deploy = ${host}
              # run0 asks through polkit, so on a desktop poco's dialog takes the password; without polkit it can't ask at all.
              set -a args ${if osConfig.security.polkit.enable then "--elevate run0" else "--sudo"}
            else
              # sudo on the target has no terminal to prompt on, so the password is asked here and piped over ssh.
              set -a args --target-host $deploy --ask-sudo-password
            end
            contains -- --build-host $args; or contains -- --target-host $args; and set -a args --use-substitutes

            nixos-rebuild $args $argv
          '';

          # Give the agents (repos group) rw access to a folder (default: cwd), including files created later: `agent-allow [--no-more] [path]`
          agent-allow = ''
            argparse no-more -- $argv
            or return 1
            set -l dir (realpath (string length -q -- $argv[1]; and echo $argv[1]; or echo .))
            or return 1
            if set -q _flag_no_more
              setfacl -R -x g:repos,d:g:repos $dir
              and echo "agents can no longer access $dir"
            else
              setfacl -R -m g:repos:rwX,d:g:repos:rwX $dir
              and echo "agents can now access $dir"
              # Traverse-only on the parents (never downgrading an existing entry), so agents reach $dir without listing them.
              set -l p (dirname $dir)
              while string match -q "$HOME/*" $p
                getfacl -cp $p | string match -q 'group:repos:*'
                or setfacl -m g:repos:x $p
                set p (dirname $p)
              end
            end
          '';

          # Publish a file on bach's static files under a random id: `share <file>`, `share --list`, `share --delete <id>`
          share = ''
            argparse l/list 'd/delete=' -- $argv
            or return 1
            set -l root /data/static-files
            set -l url https://${env.cloudSettings.services.static-files.subdomain}.${env.cloudSettings.fqdn}
            if set -q _flag_list
              ssh bach "find $root -maxdepth 1 -type f -regextype posix-extended -regex '$root/[a-z0-9]{8}(\.[a-z0-9]{1,10})?' -printf '%TY-%Tm-%Td\t%s\t%f\n'" | sort | while read -l -d \t date size name
                printf '%s\t%s\t%s\t%s\n' (string sub -l 8 -- $name) (numfmt --to=iec $size) $date $url/$name
              end | column -t -s \t
            else if set -q _flag_delete
              if not string match -qr '^[a-z0-9]{8}$' -- $_flag_delete
                echo "share: not an id: $_flag_delete" >&2
                return 1
              end
              ssh bach "find $root -maxdepth 1 -type f -regextype posix-extended -regex '$root/$_flag_delete(\.[a-z0-9]{1,10})?' -print -delete | string length -q"
            else
              if test (count $argv) -ne 1; or not test -f $argv[1]
                echo "usage: share <file> | --list | --delete <id>" >&2
                return 1
              end
              set -l ext (path extension -- $argv[1] | string lower)
              string match -qr '^\.[a-z0-9]{1,10}$' -- $ext; or set ext ""
              set -l id (tr -dc a-z0-9 </dev/urandom | head -c8)
              # The remote shell is fish: umask 027 leaves the file readable by nginx's group, >? never overwrites.
              ssh bach "umask 027; cat >?$root/$id$ext" <$argv[1]
              or return 1
              set -l link $url/$id$ext
              echo $link
              command -q wl-copy; and wl-copy $link
            end
          '';
        };
      };
    };

  # configurations(7), from the same file as the docs page. The fixed date, as in nixpkgs' own man pages, keeps the page dependent on its source only.
  perSystem =
    { pkgs, ... }:
    {
      packages.configurations-man = pkgs.runCommand "configurations-man" { nativeBuildInputs = [ pkgs.lowdown ]; } ''
        mkdir -p $out/share/man/man7
        { printf '# NAME\n\nconfigurations - shell reference for this NixOS configuration\n\n# DESCRIPTION\n'; tail -n +2 ${../../docs/shell.md}; } \
          | lowdown -s -tmdoc --roff-manpage --parse-no-metadata -M title=configurations -M section=7 -M shiftheadinglevelby=-1 -M date=1980-01-01 \
            -o $out/share/man/man7/configurations.7
      '';
    };
}
