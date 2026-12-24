# Shell reference

What to type on satie, bach or liszt to work with this configuration: the commands it installs, and short walkthroughs for the tasks done from a shell.
The same page is installed on every host as the man page `configurations(7)`, built from `docs/shell.md` by `modules/dev/fish.nix`.

## Commands

The aliases and functions come from `modules/dev/fish.nix`: `ls`, `ll` and `la` from its `fish` aspect, on every host, and `update`, `unlock-bach`, `agent-allow` and `share` from its `homelab` aspect, on bach and satie.
The scripts are in `scripts/`.

### update

```sh
update [-b host] [-d host] [-m mode] [nixos-rebuild arguments]
```

Builds and deploys a host with `nixos-rebuild`, from the flake at `configPath` in `env.nix`: `/home/michele/repos/nixos/` on satie, `/home/michele/nixos/` on bach.

| Flag | Default | Meaning |
|---|---|---|
| `-b`, `--build` | this host | host that builds |
| `-d`, `--deploy` | this host | host that switches |
| `-m`, `--mode` | `switch` | `nixos-rebuild` action: `boot`, `test`, `build` and the others |

Other arguments go to `nixos-rebuild` unchanged.
On a host with polkit, such as satie, `update` switches through `run0`, so the desktop's polkit dialog asks for the password; on a host without polkit it uses sudo.
When the target is another host, `update` asks for its sudo password here and passes it over ssh.
Remote builds and deploys use substitutes.

```sh
update                                # build here, switch this host
update -b bach                        # build on bach, switch this host
update -b bach -d bach -m boot        # build on bach, make it bach's next boot
update -m test --show-trace
```

### unlock-bach

```sh
unlock-bach
```

An alias for `ssh root@<bach's IP> -p 2222`: the ssh server in bach's initrd, which only accepts satie's michele key.
The session opens on the "Enter key for rpool" prompt.
After the passphrase it closes and boot continues.

### agent-allow

```sh
agent-allow [--no-more] [path]
```

Gives the agent user (`agent`) read and write access to `path` (default: the current directory) through ACLs for the `repos` group, including files created later.
Each parent up to the home folder gets traverse-only access, unless it already has a wider entry.
`--no-more` removes the access to `path` and leaves the parents alone.
It needs the `repos` group, which `modules/dev/agent.nix` creates on both hosts.

```sh
agent-allow ~/Nextcloud/notes
agent-allow --no-more ~/Nextcloud/notes
```

### share

```sh
share file
share -l | --list
share -d | --delete id
```

Publishes `file` on bach's public static files server at `/<id><ext>`, prints the URL, and copies it with `wl-copy` when that's on the `PATH`.
The id is 8 characters of `a-z0-9`, and `<ext>` is the file's last extension in lower case, for example `/k3x9q2ma.pdf`.
The original file name is not kept.
Anyone with the URL can download the file.
`--list` prints the id, size, date and URL of each file published this way.
`--delete` removes one, and accepts only an id.
It runs everything through `ssh bach`.

```sh
share ~/Documents/report.pdf
share --delete k3x9q2ma
```

### cleanup

```sh
cleanup
```

```
removed generations 457 458
kept generations 459 460
freed 19G, now 41G free (72% used)
2.1G	/home/michele/.cache
509M	/var/log/journal
59M	/var/lib/systemd/coredump
39M	/var/cache
```

Frees disk space in the Nix store.
It deletes every system generation except the last 2, so the boot menu keeps one to roll back to, and rewrites the boot menu to match.
Then it collects garbage.
It prints the generations it removed and kept, the space freed, and the free space left.
Last, it lists the size of the journal, `/var/cache`, the coredumps and each user's `~/.cache`, largest first, without deleting any of them.
On a terminal it names each step on stderr while it runs.
The output of the tools it calls shows only when one of them fails.
It runs itself through `sudo` when started as another user.
The dev shells of projects survive it: their direnv GC roots are left alone.
It works on both hosts, from `modules/base/cleanup.nix`, and also runs weekly as `cleanup.service` (see Housekeeping in `docs/deploy.md`).

### pull-model

```sh
pull-model <user>/<repo>[:quant]
```

Downloads a GGUF model from Hugging Face through the llama-server on liszt and loads it, then prints the name to use in requests.
Without a quant, llama-server takes `Q4_K_M`, or the first file of the repo when there is none.
The printed name can differ from the argument, because the server names a model after the quant in its file name.
On a terminal it shows the progress of the download.
The download runs in the server: Ctrl-C leaves it running, and the same command picks it up again.
A model already downloaded is only loaded.
It exits non-zero when the repo doesn't exist, or when the download or the loading fails; `/var/log/llama-server/current` says why.
It works on liszt only, from `modules/hosts/liszt/pull-model.sh` (see `docs/liszt.md`).

```sh
pull-model ggml-org/gemma-3-4b-it-GGUF
ssh liszt pull-model unsloth/Qwen3-8B-GGUF:Q8_0
```

### wav2text

```sh
wav2text file.wav
```

Prints the English speech in `file.wav` as one line of text, using the dictation model (Moonshine v2 Medium).
The file must be a 16 kHz mono WAV, at most 81.9 seconds long.
Silence prints an empty line.
It exits non-zero when the file can't be read.
It works on satie only, from `modules/desktop/dictation.nix`, which also binds dictation to the microphone key (see `docs/satie/desktop.md`).

```sh
wav2text clip.wav >> notes.txt
```

### listen

```sh
listen [seconds]
```

Records from the microphone and prints the English transcript as one line: dictation without the typing.
It plays a sound, records until `seconds` of silence (1.5 by default), plays a second sound and transcribes the clip with `wav2text`.
Run while another `listen` is recording, it stops that recording and prints nothing, which is what a second press of the microphone key does.
It prints nothing when nobody spoke.
A muted or missing microphone shows a notification, and it exits non-zero.
It works on satie only, from `modules/desktop/dictation.nix`, where `dictate` is built on it (see `docs/satie/desktop.md`).

```sh
listen >> notes.txt
```

### voice-pick

```sh
voice-pick [commands.tsv]
voice-pick --test tests.tsv [commands.tsv]
```

Reads transcripts on stdin, one sentence per line, until the end of the input.
For each it prints `heard`, a tab and the sentence, then `run`, a tab and the shell command of the line the sentence matches in `commands.tsv`, by default `~/.config/voice/commands.tsv`.
Each line of that file is a description, a tab and a command.
When the line whose command is `false` gets a probability above 0.15, or is the best line, it prints no `run` line.
It exits 2 when the file has more than 26 lines.
With `--test`, it reads `tests.tsv` instead of stdin: a phrase, a tab and the command that phrase should run, or `false` for none.
It then prints each phrase that was refused or that ran another command, with the probability of the `false` line, the probability and the command of its best line, and the totals.
It is not installed while voice commands are switched off (see `docs/satie/desktop.md`).
It works on satie only, from `modules/desktop/dictation.nix`.

```sh
echo "pause the music" | voice-pick
voice-pick --test modules/desktop/voice-tests.tsv modules/desktop/voice-commands.tsv
```

### ls, ll, la

| Alias | Runs |
|---|---|
| `ls` | `ls --color=auto` |
| `ll` | `ls -alF --color=auto` |
| `la` | `ls -A --color=auto` |

### scripts/add-sensitive.fish

```sh
./scripts/add-sensitive.fish
```

Adds a git-agecrypt value.
It asks for a name, the plain value (end it with Ctrl-D) and the recipients' public keys (an empty line ends the list), registers `secrets/sensitive/<name>.age` in `git-agecrypt.toml` with `git-agecrypt config add`, and stages the file.
The clean filter encrypts it on commit.
It works from anywhere inside the repository.

### scripts/rekey.fish

```sh
./scripts/rekey.fish [public key file]
```

Re-encrypts the agenix secrets whose recipients in `secrets/secrets.nix` include the given ssh public key (default `~/.ssh/id_ed25519.pub`), each to its full recipient set.
The others are skipped, since a plain `agenix --rekey` fails on them.
It works from any directory.

### scripts/liszt-smoke.sh

```sh
[DOCKER=podman] ./scripts/liszt-smoke.sh [image]
```

Starts liszt's image (default `liszt:latest`) in a container without privileges and checks it: ssh logins, the environment, Tailscale, a model download and a chat completion.
It prints `ok` or `FAIL` for each check, and exits non-zero when one failed.
It removes its containers at the end.
See `docs/liszt.md`.

## Greeting

Every new interactive fish shell, on every host, prints a few lines about the host next to a small NixOS logo, through `fish_greeting` in `modules/dev/fish.nix`.
A shell inside `nix develop` or `nix-shell`, where `IN_NIX_SHELL` is set, prints none.
Everything known at build time is written into the function by Nix; the rest is read when the shell starts and takes about 15 ms.

| Line | Shows | Printed |
|---|---|---|
| `nixpkgs` | the commit of the flake's `nixpkgs` input and its date | always |
| `rebuilt` | the generation `/nix/var/nix/profiles/system` points to, and when it was created | always, except on liszt |
| `packages` | the number of entries in `environment.systemPackages` plus the user's `home.packages`, counted at build time | always |
| `uptime` | the output of `uptime -p`, for the container on liszt | always |
| `disk` | used space, size and use of `/` (satie, liszt) | always |
| `pool` | health and capacity of each ZFS pool (bach, where `/` is a tmpfs) | always |
| `failed` | the failed system and user units | when there are some |
| `reboot` | which of `kernel`, `initrd` and `kernel-modules` differ between `/run/booted-system` and `/run/current-system` | when one differs |
| `commands` | the headings under "Commands" on this page that name a single command (not `ls, ll, la` or the scripts), read at build time, and installed on the host, wrapped so the greeting stays within 80 columns | always |

A check that fails prints nothing for its line.

## Dev shell MOTD

A project's dev shell can list its commands each time direnv or `nix develop` loads it.
The project sets `MOTD` on `mkShell`, and optionally `MOTD_LOGO`, a few lines of ASCII art:

```nix
pkgs.mkShell {
  packages = [ pkgs.typst build ];
  MOTD = ''
    build   compile every PDF into uploads/
  '';
  MOTD_LOGO = ''
     ___
    |   \
    |    |
    |____|
  '';
}
```

`mkShell` attributes become environment variables, which direnv exports into fish, with `use flake` and `use nix` alike.
On satie, direnv prints one line as it loads, such as `── direnv: loading ~/repos/nixos/.envrc`, and its errors: `log_format` and `log_filter` in `modules/hosts/satie/users.nix` drop the rest, the list of exported variables included.
The fish function `motd` in `modules/dev/fish.nix` runs at each prompt and, when `MOTD` or `MOTD_LOGO` has changed, prints the art, and beside it the project's name, then the value of `MOTD`.
The name is that of the directory holding the `.envrc`, or without direnv, of the nearest directory above holding a `flake.nix`, or else of the current directory.
Without `MOTD_LOGO` the art is a small λ.
That happens on every `cd` into the project, on a move from one project straight into another, and in every new terminal opened inside it.
Leaving a project, or loading one without `MOTD`, prints nothing.
`nix develop`, `nix shell` and `nix-shell` start fish with this configuration instead of bash, through `programs.nix-your-shell` in `modules/dev/fish.nix`, so the new shell prints the `MOTD` at its first prompt.
With a path, as in `nix develop ~/repos/foo`, the name comes from the directory the command ran in, since the shell does not record where the flake is.

A dev shell's fish completions work the same way: a package in the shell ships `share/fish/vendor_completions.d/<command>.fish`, and the dev shell puts that `share` directory on `XDG_DATA_DIRS`.
fish reads its completion directories from `XDG_DATA_DIRS` only at startup, so the fish function `__direnv_completions` in `modules/dev/fish.nix` adds the new ones each time direnv changes that variable.
They stay on the list after leaving the project, until the terminal closes.

This repository has its own dev shell in `shell.nix`, loaded by `.envrc` with `use nix`, which `flake.nix` also exposes as `devShells.default`.
Its `MOTD` lists the scripts in `scripts/`, and its `MOTD_LOGO` is a snowflake.
Run `direnv allow` once in the checkout to enable it.

## Walkthroughs

Each one is a handful of commands.
The page named at the end has the reasoning.

### Deploy a host

On satie, from the repository:

```sh
nix flake check              # evaluate both hosts
update -b bach               # satie, built on bach
update -b bach -d bach       # bach
```

What bach can't build within its memory cap, build on satie with plain `update`.
See `docs/deploy.md`.

### Unlock bach after a reboot

```sh
unlock-bach
```

Type the pool's passphrase.
If the prompt never appears, the pool import failed: debug from the VPS provider's VNC console.
See `docs/bach/disk.md`, and `docs/RECOVERY.md` when bach doesn't come back.

### Add or edit a secret

agenix, for values services read at runtime.
A new one also needs an entry with its recipients in `secrets/secrets.nix` and an `age.secrets.<name>.file` line in the module that reads it.

```sh
cd secrets
agenix -e example.age        # create or edit
cd ..
./scripts/rekey.fish         # after changing recipients in secrets/secrets.nix
```

git-agecrypt, for values read at evaluation (domains, IPs).
In satie's checkout the files are plain text, and the clean filter encrypts them on commit.

```sh
./scripts/add-sensitive.fish             # new value
$EDITOR secrets/sensitive/fqdn.age       # existing value
git add secrets/sensitive/fqdn.age
```

See `docs/secrets.md`.

### Give the agent access to a folder

```sh
agent-allow ~/Nextcloud/notes
agent-allow --no-more ~/Nextcloud/notes
```

See `docs/satie/agent.md`.

### Publish a file

```sh
share ~/Documents/report.pdf             # prints the URL and copies it
share --list
share --delete <id>
```

See `docs/bach/network.md`.

### Prove a refactor is a no-op

On satie, before and after the change, with new files `git add`ed:

```sh
nix eval --raw .#nixosConfigurations.bach.config.system.build.toplevel.drvPath; echo
nix eval --raw .#nixosConfigurations.satie.config.system.build.toplevel.drvPath; echo
```

The paths must be identical.
A docs edit changes bach's path, since the docs site is part of it, and an edit to this page changes both, so keep docs out of refactor commits.
See `docs/flake.md`.

### Preview the docs

From the repository, on satie:

```sh
nix run nixpkgs#mdbook -- serve docs
```

Then open `http://localhost:3000`.
A page is only rendered if `docs/SUMMARY.md` lists it.
To read this page as the man page:

```sh
man -l (nix build --no-link --print-out-paths .#configurations-man)/share/man/man7/configurations.7
```

### Debug eduroam

```sh
journalctl -f -u iwd -u NetworkManager   # in one terminal
nmcli connection up eduroam              # in another
```

To change the identity or password, run `agenix -e eduroam.age` from `secrets/`.
See `docs/satie/eduroam.md`.

## See also

The rest of the docs, in `docs/` and on the tailnet: `docs/deploy.md`, `docs/secrets.md`, `docs/flake.md`, `docs/bach/disk.md`, `docs/bach/network.md`, `docs/satie/agent.md`, `docs/satie/eduroam.md`, `docs/liszt.md`.
For lost hosts and keys, `docs/RECOVERY.md`.
