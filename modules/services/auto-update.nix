{ ... }:
let
  # Shows a command's output only if it fails.
  run = ''
    run() {
      local out
      out=$("$@" 2>&1) || { printf '%s\n' "$out" >&2; return 1; }
    }
  '';
in
{
  # satie updates the inputs at night to how they were a week ago, builds both hosts, copies bach's system
  # to bach and switches itself. bach switches to what satie copied.
  flake.nixosModules.auto-update-build =
    { config, pkgs, env, ... }:
    let
      key = env.userSettings.satie.ssh.auto-update.location;
      repo = env.userSettings.satie.configPath;
      user = env.userSettings.satie.user;
      state = "${env.userSettings.satie.home.path}.local/state/auto-update";
      remote = "${env.userSettings.bach.user}@bach";

      build = pkgs.writeShellApplication {
        name = "auto-update-build";
        runtimeInputs = [
          config.nix.package
          pkgs.git
          pkgs.git-agecrypt
          pkgs.openssh
          pkgs.coreutils
          pkgs.gnugrep
        ];
        text = run + ''
          export NIX_SSHOPTS="-i ${key} -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=30"
          mkdir -p ${state}/locks

          # A worktree of your checkout, so the job never touches the files you work on.
          work=${state}/nixos
          if [ ! -e "$work" ]; then
            run git -C ${repo} worktree prune
            run git -C ${repo} worktree add --detach "$work" main
          fi
          cd "$work"
          run git checkout --force --detach main
          # A failed run puts flake.lock back and drops the out-links of bach's system and satie's kernel, which
          # would otherwise keep them in satie's store, out of reach of the GC.
          trap 'git checkout --quiet -- flake.lock; rm -f ${state}/bach-system ${state}/satie-kernel*' EXIT

          toplevel() {
            nix eval --raw ".#nixosConfigurations.$1.config.system.build.toplevel.outPath"
          }

          # Stops if a host may run something deployed by hand and not committed, which switching would roll back.
          # A host passes if it runs what the last run gave it, if it switched before main's newest commit (main
          # supersedes that deploy), or if it runs what main builds. Store paths depend only on content, so a deploy
          # from a dirty tree matches the commit that follows it, as long as system.configurationRevision stays unset.
          # The mtime of /run/current-system is when the host switched to it.
          main_time=$(git log -1 --format=%ct main)
          check() {
            if [ "$2" = "$(cat "${state}/$1-last" 2>/dev/null)" ] || [ "$3" -lt "$main_time" ]; then
              return 0
            fi
            if [ "$2" != "$(toplevel "$1")" ]; then
              echo "$1 runs $2, deployed after main's newest commit and not built by main: commit it or deploy main" >&2
              return 1
            fi
          }
          # shellcheck disable=SC2086
          running_bach=$(ssh $NIX_SSHOPTS ${remote} readlink -f /run/current-system)
          # shellcheck disable=SC2086
          switched_bach=$(ssh $NIX_SSHOPTS ${remote} stat -c %Y /run/current-system)
          check bach "$running_bach" "$switched_bach"
          check satie "$(readlink -f /run/current-system)" "$(stat -c %Y /run/current-system)"

          # Every run saves today's newest inputs and builds the newest saved lock at least 7 days old, or the
          # oldest one until a week has passed. The week of delay is against supply-chain attacks: a bad commit in
          # any input has time to be caught.
          run nix flake update
          cp flake.lock "${state}/locks/$(date +%F).lock"
          cutoff="$(date -d '7 days ago' +%F).lock"
          locks=("${state}"/locks/*.lock)
          lock=''${locks[0]}
          for f in "''${locks[@]}"; do
            if [[ ! $(basename "$f") > "$cutoff" ]]; then lock=$f; fi
          done
          cp "$lock" flake.lock
          # Locks only inputs added to flake.nix since that day, and drops removed ones.
          run nix flake lock

          # The raw log format prints "building '<drv>'..." as each build starts, so the journal shows what's
          # building. The grep drops the paths fetched from the cache and the lists of paths: hundreds of lines.
          build() {
            nix build --log-format raw --out-link "${state}/$1" ".#nixosConfigurations.$2" 2>&1 \
              | { grep --line-buffered -v -e "^copying path '" -e '^  /nix/store/' || true; }
          }

          # bach's system goes to bach before satie's build starts, and its link goes with it: the GC that Nix
          # runs below min-free can then take it, and satie's disk never holds both new systems at once. On
          # 13 Dec 2026 the two together didn't fit. bach fetches what the cache has itself; only what was built
          # here crosses the network. Those paths are unsigned: without --no-check-sigs bach refuses them
          # ("lacks a signature by a trusted key"), and it honours the flag because michele is a trusted user
          # there (trusted-users in core.nix). bach only switches once for-bach changes, at the end.
          build bach-system bach.config.system.build.toplevel
          bach_system=$(readlink -f "${state}/bach-system")
          run nix copy --to "ssh-ng://${remote}" --substitute-on-destination --no-check-sigs "$bach_system"
          rm "${state}/bach-system"
          # satie's kernel isn't in the cache. Its build tree (debug info and BTF, in /tmp on the root disk) and
          # the rest of a new satie don't fit on the disk together: on 14 Dec 2026 they ran out of space. Built
          # alone first, its tree is gone before the rest is fetched. ^* builds and links every output, so the
          # GC can't take one and force a rebuild.
          build satie-kernel 'satie.config.boot.kernelPackages.kernel^*'
          build satie-system satie.config.system.build.toplevel
          rm "${state}"/satie-kernel*

          if ! git diff --quiet flake.lock; then
            run git commit -m "chore(flake): update inputs" flake.lock
          fi
          # The lock commit reaches your main only when your checkout is on main with no changes. HEAD here is the
          # worktree's: with -C ${repo} it would be your checkout's, and the lock commit would be left behind.
          run git branch --force auto-update HEAD
          if [ "$(git -C ${repo} branch --show-current)" = main ] && [ -z "$(git -C ${repo} status --porcelain)" ]; then
            run git -C ${repo} merge --ff-only auto-update
          elif ! git -C ${repo} merge-base --is-ancestor auto-update main; then
            echo "${repo} is not on a clean main: the lock commit waits on branch auto-update" >&2
          fi

          # bach switches as soon as this file changes (auto-update-apply below).
          # shellcheck disable=SC2086
          ssh $NIX_SSHOPTS ${remote} 'mkdir -p .local/state/auto-update && cat > .local/state/auto-update/for-bach' <<<"$bach_system"
          echo "$bach_system" > "${state}/bach-last"
          readlink -f "${state}/satie-system" > "${state}/satie-last"
        '';
      };

      switch = pkgs.writeShellApplication {
        name = "auto-update-switch";
        runtimeInputs = [ config.nix.package pkgs.coreutils config.systemd.package ];
        text = run + ''
          new=$(readlink -f "${state}/satie-system")
          if [ "$new" != "$(readlink -f /run/current-system)" ]; then
            run nix-env -p /nix/var/nix/profiles/system --set "$new"
            run "$new/bin/switch-to-configuration" switch
          fi
          systemctl start --no-block cleanup.service
        '';
      };
    in
    {
      age.secrets.auto-update-at-satie = {
        file = ../../secrets/auto-update-at-satie.age;
        path = key;
        owner = user;
        group = "users";
        mode = "600";
      };

      systemd.services.auto-update = {
        description = "Update the flake's inputs, build both hosts, copy bach's system and switch satie";
        startAt = "*-*-* 03:00:00";
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        # Only on the charger, and no catching up after a night asleep (no Persistent=), so it never runs
        # during the day.
        unitConfig.ConditionACPower = true;
        # The switch runs inside this unit: restarting it would kill the switch halfway.
        restartIfChanged = false;
        unitConfig.X-StopOnRemoval = false;
        serviceConfig = {
          Type = "oneshot";
          # Holds off poco's idle suspend. Closing the lid still suspends (LidSwitchIgnoreInhibited=yes,
          # logind.conf(5)). The build runs as michele: the worktree, the git-agecrypt key and the key for
          # bach are his.
          ExecStart = "${config.systemd.package}/bin/systemd-inhibit --what=sleep --who=auto-update --why='Building the next systems' ${pkgs.util-linux}/bin/runuser -u ${user} -- ${build}/bin/auto-update-build";
          ExecStartPost = "${switch}/bin/auto-update-switch";
        };
      };
    };

  # bach switches to the system satie copied into its store, as soon as satie writes its path.
  flake.nixosModules.auto-update-apply =
    { config, pkgs, env, ... }:
    let
      forBach = "${env.userSettings.bach.home.path}.local/state/auto-update/for-bach";

      apply = pkgs.writeShellApplication {
        name = "auto-update-apply";
        runtimeInputs = [ config.nix.package pkgs.coreutils config.systemd.package ];
        text = run + ''
          new=$(cat ${forBach})
          if [ "$new" = "$(readlink -f /run/current-system)" ]; then
            exit 0
          fi
          # satie names the path: switch only to a system built for bach.
          if [ "$(cat "$new/etc/hostname" 2>/dev/null)" != bach ]; then
            echo "$new is not a system for bach" >&2
            exit 1
          fi
          run nix-env -p /nix/var/nix/profiles/system --set "$new"
          run "$new/bin/switch-to-configuration" switch
          systemctl start --no-block cleanup.service
        '';
      };
    in
    {
      systemd.paths.auto-update = {
        wantedBy = [ "paths.target" ];
        pathConfig.PathChanged = forBach;
      };
      systemd.services.auto-update = {
        description = "Switch to the system satie built for bach";
        # The switch runs inside this unit: restarting it would kill the switch halfway.
        restartIfChanged = false;
        unitConfig.X-StopOnRemoval = false;
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${apply}/bin/auto-update-apply";
        };
      };
    };
}
