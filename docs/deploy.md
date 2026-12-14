# Build and deploy

How to evaluate, build and switch either host, and where builds run.

## Evaluate

Evaluate on satie. git-agecrypt decrypts `secrets/sensitive/` only in satie's checkout and in bach's `~/nixos`, which [automatic updates](#automatic-updates) use. `env.nix` reads those files at evaluation time. Anywhere else, bach's IP, domains and email come out as ciphertext, and bach evaluates into a broken system.

```sh
nix flake check
```

New files have to be `git add`ed before the flake sees them.

## Deploy

`update` is a fish function on every host (`modules/dev/fish.nix`). It wraps `nixos-rebuild`, and its defaults are: deploy to this host, build here, mode `switch`.

```sh
update                                # build here, switch this host
update -b bach                        # build on bach, switch this host
update -b bach -d bach                # build on bach, switch bach
update -d bach -m boot                # build here, make it bach's next boot
update -b bach -m test --show-trace   # other flags go to nixos-rebuild
```

When the target is another host, `update` asks for that host's sudo password locally and passes it over ssh, since sudo on the target has no terminal to prompt on. It logs in with michele's key, whose passphrase is asked once per run: nixos-rebuild shares one ssh connection for the whole run, and the `bach` entry in michele's ssh config (`modules/hosts/satie/users.nix`) adds the key to the ssh agent, so later runs don't ask. Remote builds and deploys use substitutes, so the remote side downloads from the caches instead of copying everything from here.

The usual way to deploy either host is to build on bach: `update -b bach` on satie, `update -b bach -d bach` for bach.

## Builds on bach

bach builds for both hosts, alongside its services. To keep builds from pushing the services out of memory, the nix-daemon runs with batch CPU scheduling and idle IO priority, and its cgroup is capped at 3 GiB of RAM plus 512 MiB of swap (`modules/hosts/bach/default.nix`). [Memory](bach/memory.md) explains the numbers.

A build that needs more than that fails instead of slowing bach down. spotifast's test phase (now skipped) was OOM-killed on bach, and calibre's duckdb dependency fails to build on bach (calibre is commented out in `modules/hosts/satie/users.nix`). Build those on satie: run plain `update` there.

satie's kernel and U-Boot (from nixos-apple-silicon, which follows our nixpkgs) aren't in cache.nixos.org, so bach compiles them whenever nixpkgs moves.

## Automatic updates

satie builds both hosts at night and switches itself. bach switches to the system satie built for it as soon as satie hands it over. Neither host reboots. Both halves are in `modules/services/auto-update.nix`, and each is a unit named `auto-update.service`.

The inputs are a week old on purpose: a malicious commit in any input has a week to be caught before it reaches either host. Each run saves a fresh `flake.lock` in `~/.local/state/auto-update/locks/` on satie and builds the newest saved lock at least 7 days old. Until one is that old, it builds the oldest it has. A night satie skips saves no lock. A `nix flake update` by hand skips the delay, and the next run puts the inputs back to the week-old lock.

### On satie

The unit starts every day at 03:00, only if satie is awake and on the charger (`ConditionACPower=true`). A night satie slept or ran on battery is skipped, not caught up during the day. It holds a sleep inhibitor, so poco's idle suspend waits for it; closing the lid still suspends.

The build runs as michele in a worktree of the checkout, `~/.local/state/auto-update/nixos`, detached at `main`, so it never touches the files you're working on:

1. Checks that switching won't roll back something you deployed by hand and haven't committed. A host passes if it runs what the last run gave it, if it switched before `main`'s newest commit (the time of `/run/current-system`), or if it runs what `main` builds. Otherwise it stops.
2. Takes the week-old lock and builds bach. The journal gets a line `building '/nix/store/…drv'...` as each derivation starts building, so `journalctl -fu auto-update` shows what it's on.
3. Copies bach's system into bach's store with `nix copy --substitute-on-destination --no-check-sigs`: bach fetches what cache.nixos.org has itself, and only what satie built crosses the network. What satie built is unsigned; bach accepts it because michele is in `trusted-users` there (`modules/base/core.nix`). It logs in as michele with the `auto-update-at-satie` key, which bach accepts with `restrict` (no terminal, no forwarding). bach doesn't switch yet.
4. Builds satie's kernel on its own, then the rest of satie. The kernel isn't in the cache, and its build tree doesn't fit on the disk next to the rest of a new system.
5. Commits `flake.lock` as `chore(flake): update inputs` if it changed, on the branch `auto-update` of the checkout. When the checkout is on `main` with no changes, `main` fast-forwards to it; otherwise the commit waits on the branch and the journal says so. It never pushes: push the lock commits to GitHub as usual.
6. Writes the path of bach's new system to `~/.local/state/auto-update/for-bach` on bach.
7. As root, switches satie to the new system, then starts `cleanup.service`.

So a deploy followed by a commit, of that change or of anything else, passes. What stops the job is a deploy newer than `main`'s newest commit that `main` doesn't build: an experiment you deployed and haven't committed yet. An experiment deployed before your latest commit is rolled back; the change is still in your working tree, and the previous generation in the boot menu. The comparison with `main`'s build uses store paths, so a deploy from a dirty tree matches the commit that follows it, as long as `system.configurationRevision` stays unset. Something committed on `main` but never deployed is switched to by the next run.

A failure shows in the greeting's `failed` line; satie sends no mail.

### On bach

A path unit watches `~/.local/state/auto-update/for-bach`. When satie writes it, `auto-update.service` starts as root: if the path is a system for bach (its `etc/hostname` says `bach`) and not the one running, it switches to it, then starts `cleanup.service`. bach doesn't evaluate or build anything. A failure mails through `OnFailure=` (see [Health checks](bach/health.md)).

bach's clone `~/nixos` isn't updated by the job. Deploy bach from satie.

A new kernel on bach waits for a reboot by hand, since the pool needs `unlock-bach`. The shell greeting shows it on its `reboot` line (`modules/dev/fish.nix`).

### What gets built

satie fetches from cache.nixos.org what Hydra has built and builds the rest itself. On aarch64-linux Hydra can take days to build a commit, and a week usually covers that. What the cache still lacks is built on satie, whatever it is. A package that doesn't fit in satie's 8 GB, such as Chromium or Electron, makes the run fail; the hosts keep their systems, and the next night tries again with the next lock.

### Disk

Each run fetches the nixpkgs source of the lock it builds, about 500 MB. bach's system and what it takes to build it pass through satie's store. None of that is kept: the out-link of bach's system is removed after the copy, before satie's build starts, so Nix's own garbage collection can take bach's system while satie builds. A failed run removes the out-link too. The `cleanup` after each switch keeps 2 system generations and collects garbage, on both hosts.

A run needs room for satie's new system next to the 2 generations it keeps: after a large nixpkgs jump, nearly all of satie's closure (about 25 GiB) is new. Nix's collection during the build can't free paths a generation, a dev shell or another GC root still uses, so when that space is missing the build stops with `No space left on device`.

## After a reboot of bach

bach's disk is encrypted, and boot stops until the passphrase arrives over ssh. From satie:

```sh
unlock-bach
```

[Disk and boot](bach/disk.md) has the details.

## Housekeeping

On every host, the store is optimised daily at 04:00 (`modules/base/core.nix`).
Once a week, and after every automatic update, `cleanup.service` runs `cleanup` (`modules/base/cleanup.nix`, described in [Shell reference](shell.md)): it keeps the last 2 system generations and collects garbage.
Both timers are persistent: a run missed while the host was off or asleep happens once, soon after it wakes up.
During a build, Nix also collects garbage on its own when less than 10 GiB is free, until 30 GiB is free (`min-free` and `max-free` in `modules/base/core.nix`).
That only removes paths no generation uses.

Both hosts empty `/tmp` at boot (`boot.tmp.cleanOnBoot`), so GC roots left there by builds and agent sessions disappear with it.
