{ inputs, self, ... }:
{
  # On x86_64 the real image. On aarch64 the same one with llama.cpp on the CPU, to test on satie.
  perSystem =
    { lib, system, ... }:
    {
      packages.liszt-image =
        (self.nixosConfigurations.liszt.extendModules {
          modules = [ { nixpkgs.hostPlatform = lib.mkForce system; } ];
        }).config.system.build.image;
    };

  # What stands in for the kernel, stage 1 and systemd: a Docker image whose entrypoint activates the
  # NixOS configuration and then hands PID 1 to s6, which keeps the services running.
  flake.nixosModules.liszt =
    { config, lib, pkgs, ... }:
    let
      units = config.systemd.services;

      # s6 starts `run` again whenever it exits.
      services = pkgs.linkFarm "liszt-services" {
        "sshd/run" = pkgs.writeShellScript "sshd-run" ''
          (${units.sshd-keygen.script}) >/dev/null
          exec ${units.sshd.serviceConfig.ExecStart} -e
        '';

        "tailscaled/run" = pkgs.writeShellScript "tailscaled-run" ''
          mkdir -p /run/tailscale
          exec tailscaled --tun=${config.services.tailscale.interfaceName} --statedir=/var/lib/tailscale 2>&1
        '';
        # Only in a file: it writes a lot, and would bury the rest of the container's log.
        "tailscaled/log/run" = pkgs.writeShellScript "tailscaled-log" ''
          mkdir -p /var/log/tailscaled
          exec s6-log -b n3 s1000000 /var/log/tailscaled
        '';

        # A loop, because the tailnet drops an ephemeral node that was away for a while, and it has to join again.
        "tailscale-up/run" = pkgs.writeShellScript "tailscale-up-run" ''
          if [ ! -e /run/liszt/authkey ]; then
            echo "liszt: TS_AUTHKEY is not set, so tailscaled stays logged out"
            exec sleep infinity
          fi
          while sleep 2; do
            if [ "$(tailscale status --json --peers=false | jq -r .BackendState)" != Running ]; then
              if tailscale up --auth-key=file:/run/liszt/authkey --hostname=liszt --operator=michele --accept-dns=false --timeout=60s; then
                echo "liszt: on the tailnet as $(tailscale status --json --peers=false | jq -r .Self.DNSName)"
              else
                echo "liszt: can't join the tailnet. If the auth key expired, put a new one in the Vast.ai template and rent again"
                sleep 30
              fi
            fi
          done
        '';

        "llama-server/run" = pkgs.writeShellScript "llama-server-run" ''
          cd /home/michele
          export HOME=/home/michele
          exec s6-setuidgid michele ${units.llama-cpp.serviceConfig.ExecStart} 2>&1
        '';
        # On stdout for the container's log, and in a file for a shell on liszt.
        "llama-server/log/run" = pkgs.writeShellScript "llama-server-log" ''
          mkdir -p /var/log/llama-server
          exec s6-log -b 1 n3 s1000000 /var/log/llama-server
        '';

        # Starts the download while nobody has logged in yet.
        "pull-model/run" = pkgs.writeShellScript "pull-model-run" ''
          if [ -n "$PULL_MODEL" ]; then
            until curl -fsS -o /dev/null http://127.0.0.1:8080/health 2>/dev/null; do sleep 1; done
            echo "liszt: downloading $PULL_MODEL"
            if name=$(s6-setuidgid michele pull-model "$PULL_MODEL"); then
              echo "liszt: $name is ready"
            else
              echo "liszt: could not load $PULL_MODEL"
            fi
          fi
          exec sleep infinity
        '';
      };

      # At the commits in the config's lock file, and in the image, because a clone can take minutes on a rented host.
      nvimPlugins = pkgs.linkFarm "liszt-nvim-plugins" (
        lib.mapAttrs (_: plugin: fetchGit { url = plugin.src; inherit (plugin) rev; shallow = true; }) (
          removeAttrs (lib.importJSON "${inputs.nvim}/nvim-pack-lock.json").plugins [ "claudecode.nvim" ]
        )
      );

      # Compiled here, so that the image needs no compiler.
      nvimParsers = pkgs.symlinkJoin {
        name = "liszt-nvim-parsers";
        paths = map (language: pkgs.vimPlugins.nvim-treesitter.grammarPlugins.${language}) [
          "bash" "css" "go" "gomod" "html" "javascript" "json" "lua" "markdown" "markdown_inline" "nix" "python"
          "svelte" "tsx" "typescript" "typst" "vue" "yaml"
        ];
      };

      # What s6 runs when the container is stopped. Logging out frees the name `liszt` for the next rental at once.
      stop = pkgs.writeShellScript "liszt-stop" ''
        s6-svc -d -wD -T 2000 /run/service/tailscale-up
        timeout 5 tailscale logout
        exec s6-svscanctl -t /run/service
      '';

      init = pkgs.writeShellScript "liszt-init" ''
        ${config.system.build.toplevel}/activate

        # Only root reads the key, and no other process gets it in its environment.
        mkdir -p -m 700 /run/liszt
        if [ -n "$TS_AUTHKEY" ]; then
          (umask 077; printf %s "$TS_AUTHKEY" > /run/liszt/authkey)
        fi
        unset TS_AUTHKEY

        # The NVIDIA runtime mounts the host's driver into a directory that depends on its version. Nixpkgs
        # builds look for it in /run/opengl-driver/lib, by soname. Its symlinks may be missing.
        mkdir -p /run/opengl-driver/lib
        find /usr /lib64 \( -path '*/lib32/*' -o -path '*/i386-linux-gnu/*' \) -o \
          \( -name 'libcuda*.so.*' -o -name 'libnvidia-*.so.*' \) -print \
          | while read -r lib; do
              file=''${lib##*/}
              ln -sf "$lib" "/run/opengl-driver/lib/$file"
              ln -sf "$lib" "/run/opengl-driver/lib/''${file%%.so.*}.so.1"
            done
        if [ -e /run/opengl-driver/lib/libcuda.so.1 ]; then
          echo "liszt: NVIDIA driver $(readlink /run/opengl-driver/lib/libcuda.so.1)"
        else
          echo "liszt: no NVIDIA driver here, llama-server runs on the CPU"
        fi

        # As michele: what home-manager's activation would link, which needs Nix.
        s6-setuidgid michele cp -r --no-dereference --remove-destination --no-preserve=mode ${config.home-manager.users.michele.home-files}/. /home/michele/
        if [ ! -e /home/michele/repos/nvim ]; then
          s6-setuidgid michele mkdir -p /home/michele/repos
          s6-setuidgid michele cp -r --no-preserve=mode ${inputs.nvim} /home/michele/repos/nvim
          # The Claude Code plugin: no agents here.
          rm -r /home/michele/repos/nvim/lua/plugins/ai
          sed -i '/"claudecode.nvim": {/,/},/d' /home/michele/repos/nvim/nvim-pack-lock.json
          s6-setuidgid michele mkdir -p /home/michele/.local/share/nvim/site/pack/core
          s6-setuidgid michele cp -rL --no-preserve=mode ${nvimPlugins} /home/michele/.local/share/nvim/site/pack/core/opt
          # nvim-treesitter takes a language with its queries here for installed.
          s6-setuidgid michele cp -rL --no-preserve=mode ${nvimParsers}/parser /home/michele/.local/share/nvim/site/
          s6-setuidgid michele ln -s pack/core/opt/nvim-treesitter/runtime/queries /home/michele/.local/share/nvim/site/queries
        fi

        # sshd gives every session this file: what the container was started with, minus what each session has its
        # own value for. A value with a newline would be read as several variables, so those are left out.
        for user in agent michele; do
          s6-setuidgid $user mkdir -p -m 700 /home/$user/.ssh
          env -0 -u HOME -u LOGNAME -u PATH -u PWD -u SHELL -u SHLVL -u TERM -u USER -u _ \
            | sed -z '/\n/d' | tr '\0' '\n' > /home/$user/.ssh/environment
        done

        rm -rf /run/service
        cp -rL ${services} /run/service
        mkdir /run/service/.s6-svscan
        ln -s ${stop} /run/service/.s6-svscan/SIGTERM
        exec s6-svscan /run/service
      '';
    in
    {
      boot.isContainer = true;
      # Docker owns the mounts, and these three files.
      system.activationScripts.specialfs = lib.mkForce "";
      environment.etc.hosts.enable = false;
      environment.etc.hostname.enable = false;
      networking.useHostResolvConf = false;
      networking.resolvconf.enable = false;

      networking.useDHCP = false;
      networking.firewall.enable = false;

      services.tailscale.interfaceName = "userspace-networking";
      # In userspace mode tailscaled hands connections from the tailnet to loopback, so nothing else has
      # to be reachable: a port published on the rented host leads nowhere.
      services.openssh.listenAddresses = [ { addr = "127.0.0.1"; port = 22; } ];
      services.openssh.settings = {
        PermitUserEnvironment = true;
        # PAM's account check runs a setuid helper, and the image has no setuid programs.
        UsePAM = false;
        # Every connection comes from 127.0.0.1, so one client's failed logins would lock out all of them.
        PerSourcePenalties = "no";
      };
      # Without PAM, sshd refuses an account whose password is the default "!".
      users.users.michele.hashedPassword = "*";
      users.users.agent.hashedPassword = "*";

      environment.systemPackages = [ pkgs.s6 ];
      # NixOS installs these everywhere, and they need systemd or a machine of their own.
      environment.extraSetup = ''
        for package in bcache-tools dhcpcd dosfstools kexec-tools systemd; do
          find $out/bin -lname "*-$package-*" -delete
        done
        rm -f $out/bin/{*fdisk,fsck*,mkfs*,mkswap,mount,swap*,umount}
      '';

      system.build.image = pkgs.dockerTools.streamLayeredImage {
        name = "liszt";
        tag = "latest";
        extraCommands = ''
          mkdir -p -m 1777 tmp
          # sshd confines the part of itself that talks to the network to /var/empty.
          mkdir -p etc lib64 usr/bin root run var/empty var/log
          # nvidia-smi comes from the host and expects the loader here.
          ln -s ${pkgs.stdenv.cc.bintools.dynamicLinker} lib64/
          ln -s ${config.system.build.toplevel} run/current-system
          ln -s /run var/run
        '';
        config = {
          Entrypoint = [ init ];
          Env = [
            "PATH=/run/current-system/sw/bin"
            "LD_LIBRARY_PATH=/run/opengl-driver/lib"
            # The default leaves out CUDA for images that don't say they need it.
            "NVIDIA_DRIVER_CAPABILITIES=compute,utility"
          ];
          Labels."org.opencontainers.image.source" = "https://github.com/demic-dev/configurations";
        };
      };
    };
}
