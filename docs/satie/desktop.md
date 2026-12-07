# Desktop on satie

satie is an M1 MacBook on Asahi Linux with 8 GB of RAM, running niri with the poco shell. This page covers the session, the workspaces, memory, and the hardware workarounds.

## Session

The greeter is poco's: greetd runs `poco-greeter` in cage (`programs.poco.greeter` in `modules/desktop/poco.nix`), with the look the user's pocod copies to `/var/lib/poco/greeter`. Noctalia's greeter stays in `modules/desktop/noctalia-greeter.nix`, commented out in `modules/hosts/satie/default.nix`. After login, niri starts, and the poco shell with it: its strip, palette, notifications, control center, lock screen, idle, polkit dialog and Settings window. poco comes from its own flake (`inputs.poco`, [demic-dev/poco](https://github.com/demic-dev/poco)), whose README is its manual. Its aspect is `modules/desktop/poco.nix`: home-manager starts `pocod` and the shell as user services of the graphical session. `sudo` typed in fish is an alias for `pkexec --keep-cwd`, so poco's polkit dialog asks for the password and shows the full command; `command sudo` reaches the real one. `update` asks through the same dialog, since it runs nixos-rebuild with `--elevate run0` on a host with polkit. pkexec gives the command the PATH `/usr/sbin:/usr/bin:/sbin:/bin:/root/bin`, so a tmpfiles rule links `/root/bin` to `/run/current-system/sw/bin`. Noctalia's own home module stays in `modules/desktop/noctalia.nix`, commented out in `modules/hosts/satie/users.nix`.

The iPhone pairs through Tether, an iOS app and a daemon (`tetherd`): poco's Settings › Phone, the phone's notifications and messages, and the AirPods' battery per bud and listening mode. `modules/desktop/poco.nix` imports Tether's NixOS module from poco's own input (`inputs.poco.inputs.tether`) and gives it poco's `tether` package, which leaves out Tether's pairing dialog so that pairing shows in poco. The module turns on BlueZ's experimental interfaces and sets the adapter's class to hands-free (`tether-btclass@hci0`), which messages and notifications over Bluetooth need, and lets Avahi publish user services and opens TCP 5134 for the Wi-Fi link. home-manager's `programs.poco.phone.enable` runs `tetherd` as a user service. Over Bluetooth alone the phone sends notifications and messages; files and the clipboard go over Wi-Fi and need the Tether app running on the phone. Bluetooth gives the phone's battery only in 20 % steps, and Wi-Fi gives none.

niri's own config is `modules/desktop/niri/config.kdl`, linked into `~/.config/niri/`. It ends with `include optional=true "poco.kdl"`: pocod writes `~/.config/niri/poco.kdl` with poco's keys, its layer rules, the focus ring in the accent colour and the animations. niri reloads it when it changes. At the very first login it doesn't exist yet, so the include is optional, and niri loads it as soon as pocod writes it.

poco's settings are `modules/desktop/poco/config.toml`, linked as `~/.config/poco/config.toml` and writable: the Settings window writes there, and its Make permanent button commits that folder to this repo. pocod also writes the colours other apps read, from the skin and accent: `poco.css` for GTK (`modules/desktop/gtk.nix`) and Zen (`modules/desktop/zen.nix`), the `poco` theme for Ghostty (`modules/desktop/ghostty/default.nix`), `pocorc` for zathura (`modules/hosts/satie/users.nix`), and qt5ct and qt6ct colours for Qt apps (`modules/desktop/poco.nix`).

The system dialogs are poco's: open and save files, Open with, the camera, microphone and location prompts, the account and background requests, print and screen sharing (`programs.poco.portal` in `modules/desktop/poco.nix`). Screenshots, settings, notifications and secrets stay with GNOME's and GTK's portals and gnome-keyring. xdg-desktop-portal reads only the first config it finds, and the user's comes before the system's, so home-manager writes no portal config: one in `~/.config/xdg-desktop-portal/` would hide the system's.

At login, niri starts the Bitwarden desktop app and opens two terminals, both fullscreen: nvim on `~/notes` in the notes workspace, and a plain Ghostty in term. Nothing else starts on its own. Three seconds after the session starts, Espresso is switched on (`poco espresso.set mode=1` in `modules/desktop/niri/config.kdl`), so the screen does not blank or lock on idle until it is switched off in the control center. pocod does not remember the state across restarts.

Both terminals start two seconds after the session. Started together with it, Ghostty exits without an error. Their logs go to `$XDG_RUNTIME_DIR/ghostty-login.log`.

## Workspaces

niri's workspaces are dynamic by default and get renumbered as they empty. satie declares four named ones, which always exist, in this order:

| Key | Workspace | Opens there |
|---|---|---|
| Mod+1 | term | the login terminal |
| Mod+2 | notes | Ghostty with app-id `dev.michele.notes` (nvim on `~/notes`) |
| Mod+3 | browser | Zen (`zen-beta`) |
| Mod+4 | spotify | spotifast |

Mod+5 to Mod+0 go to ordinary dynamic workspaces below them. Mod+Shift+number moves the focused column there.

The notes terminal is told apart from other Ghostty windows by its app-id, set with `--class`. Only terminals opened at login are fullscreen; later ones open normally (`at-startup=true` in the window rule).

Mod+S starts spotifast, a Spotify client, from nixpkgs.

## Keys

poco's keys come from `poco.kdl`: Mod+Space the palette, Mod+N and Mod+C the notifications and controls, Mod+B the strip, Mod+Period the player, Mod+Escape the session menu, Mod+L lock, Mod+D do not disturb, Mod+Z and Mod+Shift+Z undo and redo, Mod+Return, Mod+Shift+Return and Mod+BackSpace for the newest notification or screenshot, Print for the capture bar, Shift+Print and Mod+Shift+S for a region, Alt+Print for the focused window, Mod+Shift+R to start and stop a recording, Mod+Shift+P to pause it and Mod+Shift+C to copy its path, and the volume, brightness and media keys. The keys they took moved in `modules/desktop/niri/config.kdl`:

| Key | Now | Was on |
|---|---|---|
| Mod+T | Ghostty | Mod+Return |
| Mod+Shift+T | Ghostty in the focused column | Mod+Shift+Return |
| Mod+Q | close the window | Mod+C |
| Mod+Shift+V | float the window | Mod+V |
| Mod+Shift+Slash | niri's hotkey overlay | Mod+Period |

Ctrl+Print still takes a screenshot of the screen with niri, saved to `screenshot-path`, and Mod+Shift+W opens niri's selection and hands the shot to satty. Mod+Shift+P no longer narrows the column; Mod+Shift+N still widens it.

<details>
<summary>Why not a lighter compositor?</summary>

niri and Noctalia together used about 160 MB, around 6% of what a session uses. sway with waybar would save about 100 MB, which isn't worth a different way of working. A switch would be about behaviour (scrolling vs tiling, multiple monitors), not memory.

</details>

## Dictation

The microphone key on the function row (F5 without Fn, `XF86AudioMicMute`) starts dictation: a short sound, then recording. Recording stops after 1.5 seconds of silence, or on a second press of the key. A second sound marks the stop, and the whole clip is transcribed and typed at the cursor with `wtype`, followed by a space so the next dictation starts cleanly, and never by Enter. Mic mute is mod+mute, from poco.

Everything runs on satie, on the CPU. The model is Moonshine v2 Medium (Q8_0 GGUF, 296 MB) run with transcribe.cpp, built in the same file. It only loads while a clip is transcribed: a 10 second clip takes about 1.5 to 2 seconds and up to 640 MB of RAM. English only. The recording sits in `$XDG_RUNTIME_DIR` and is deleted afterwards.

Silence ends the recording when the level stays below 1% of full scale. A clip that never crosses that level is not transcribed, so pressing the key and saying nothing types nothing. A muted microphone, a missing one or a failed transcription shows a notification instead.

The pause length (`pauseSeconds`) and the model (`model`) are the two values at the top of `modules/desktop/dictation.nix`. The binding is in `modules/desktop/niri/config.kdl`. Recording and transcribing, without the typing, is `listen`, and the transcriber alone is `wav2text` (see `docs/shell.md`).

## Voice commands

Voice commands are switched off: they pick the wrong line or none too often, and a command starts two to three seconds after its sentence. The code stays in `modules/desktop/dictation.nix`, and the rest of this section describes it. To switch them on, add `voice` and `voice-pick` to `home.packages` there, add `xdg.configFile."voice/commands.tsv".source = ./voice-commands.tsv;` next to it, and bind the key in `modules/desktop/niri/config.kdl`:

```kdl
Mod+XF86AudioMicMute repeat=false { spawn "voice"; }
```

Mod + the microphone key runs `voice`, which listens until Mod + the microphone key is pressed again or nobody has spoken for 20 seconds. A sound marks the start and the end. Each sentence spoken in between runs one command from a list: "pause the music" or "go to the notes" runs the line of the list that matches best, and a sentence that matches none runs nothing. A sentence ends at a pause of 0.4 seconds, so several commands can follow each other in one breath each. A command starts two to three seconds after its sentence ends.

`sox` records the whole time and closes one clip per sentence, so nothing said while a command is being picked is lost. Each clip is transcribed like dictation, by `wav2text`.

The list is `modules/desktop/voice-commands.tsv`, installed as `~/.config/voice/commands.tsv`. Each line is a description, a tab, then a shell command. The line whose command is `false` stands for "none of these". The file holds at most 26 lines, because the model answers with one letter per line.

The line is picked by OneJev 1.6 0.8B (Q8_0 GGUF, 812 MB), a small model trained to answer a multiple-choice question with a single letter, run by llama.cpp's `llama-server`. `voice-pick` starts the server when the listening starts and stops it at the end; it holds up to 1.8 GB of memory in between. The model runs on the GPU through Vulkan, where a pick takes about one second against 1.5 on the CPU, so `modules/desktop/dictation.nix` builds llama.cpp with `vulkanSupport`. For each sentence `voice-pick` sends the transcript and the descriptions, and reads the probability the model gives to each letter. The model never writes a command: what runs is the text of the chosen line, started through `niri msg action spawn-sh`, the way a key bind starts it. Everything stays on satie.

Once a sentence is transcribed, `voice` shows the transcript as a transient notification, which poco shows as a toast and keeps out of the history.

Nothing runs when the model gives the "none of these" line a probability above 0.15, or when that line is the best one. The probability of the best line is not what decides: two lines that fit about equally ("go to the terminal" against "the first terminal") split it between them, while a sentence that is no command always puts weight on "none of these". The limit (`voiceNoneMax`), the pause (`voicePauseSeconds`), the silence that ends the listening (`voiceIdleSeconds`) and the model (`voiceModel`) are at the top of `modules/desktop/dictation.nix`.

### Add a command

Add a line to `modules/desktop/voice-commands.tsv`. The description is all the model sees, so write it with the words that would be spoken, and separate synonyms with commas. Try a phrase against the edited file without deploying:

```sh
echo "skip this one" | voice-pick modules/desktop/voice-commands.tsv
```

`modules/desktop/voice-tests.tsv` holds spoken phrases with the command each one should run, or `false` for a sentence that should run nothing. Add a few phrases for the new line, then run them all:

```sh
voice-pick --test modules/desktop/voice-tests.tsv modules/desktop/voice-commands.tsv
```

It prints the phrases that were refused or that ran another command, each with the probability of the "none of these" line, then the probability and the command of its best line, and the totals at the end. Deploy once the new phrases pass and no sentence marked `false` runs anything.

## Memory

8 GB is tight with a browser, Electron apps and a couple of Claude Code sessions. Swap is zram first, plus a 10 GB swapfile at `/var/lib/swapfile` as a slower fallback (`modules/hosts/satie/hardware.nix`). zram is a compressed swap device in RAM: idle pages typically compress to a third or a quarter of their size, and the kernel uses it before the swapfile because of its higher priority.

The Asahi kernel uses 16 KB pages instead of 4 KB, so the same program uses a bit more memory here than on an x86 laptop.

Zen unloads tabs when memory runs low (`browser.tabs.unloadOnLowMemory` in `modules/desktop/zen.nix`). Zen's own `zen.tab-unloader.*` settings have done nothing since Zen 1.23.

`free`'s "used" also counts GPU buffers, since the GPU shares system RAM, and kernel caches. The number to watch is "available".

## Bitwarden

The Bitwarden desktop app needs three workarounds, all in `modules/desktop/desktop.nix` and the satie host file:

- It's installed through home-manager, so its polkit action lands where the system polkit daemon doesn't look. A small package copies the action into the system profile.
- Its biometric setup writes a policy file to `/usr/share/polkit-1/actions`, which is read-only on NixOS. A tmpfiles rule places that file in advance, so the app skips the write.
- A polkit rule approves its unlock for the active local session, so it opens unlocked without a prompt.

With "Require master password on app restart" unticked in its settings, the app stores its unlock key in gnome-keyring, which PAM starts and unlocks with the login password (`security.pam.services.greetd.enableGnomeKeyring` in `modules/desktop/desktop.nix`). After login, the polkit rule and that key unlock the app without the master password. This needs Bitwarden 2026.10.2 or later.

Zen's Bitwarden extension talks to the app through native messaging: Zen runs the app's `desktop_proxy`, found through `~/.mozilla/native-messaging-hosts/com.8bit.bitwarden.json`. The app writes that manifest itself at every start, before it opens the socket the proxy connects to, so the file must stay writable: a read-only manifest from Nix makes the write fail and the app never listens. The connection needs "Allow browser integration" on in the app's settings and "Unlock with biometrics" on in the extension's.

## Hardware workarounds

All in `modules/hosts/satie/hardware.nix` unless noted.

- After resume, the speakers come back in an error state, and PipeWire never retries them. A resume hook restarts the user's PipeWire and WirePlumber.
- `speakersafetyd`, which keeps the speaker amplifiers unmuted, panics when the speaker codec is not ready yet. It is retried every 5 seconds without a limit (`modules/hosts/satie/hardware.nix`). With systemd's default limit it gave up after 10 seconds and the speakers stayed silent until a reboot.
- Bluetooth headphones reconnect in the headset profile, with no output. WirePlumber is set to prefer AAC and to force A2DP (`modules/desktop/desktop.nix`).
- The Wi-Fi driver runs with roaming and two firmware features off (`brcmfmac.roamoff=1`, `brcmfmac.feature_disable=0x82000`).
- logind ignores the power key (`modules/desktop/desktop.nix`).

## Local search

hister indexes visited pages for full-text search on port 4433 (`modules/services/hister.nix`). Its semantic search gets embeddings from llama-cpp on `localhost:8080` (`modules/services/llama-cpp.nix`). Both are commented out in satie's lists for now (`modules/hosts/satie/users.nix`, `modules/hosts/satie/default.nix`).
