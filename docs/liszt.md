# liszt, a rented GPU

liszt is a container on a GPU machine rented from [Vast.ai](https://vast.ai) by the hour. This page covers the one-time setup, how to use it, how it's built, and what doesn't work.

The container joins the tailnet by itself. `ssh liszt` on satie opens michele's fish, and llama-server is already running with no model.

## Daily use

### Rent

1. On Vast.ai, pick the `liszt` template and rent an offer. It needs the GPU memory of the model plus its context, and disk for the image and the model.
2. Wait until the instance's log says `liszt: on the tailnet as liszt.<tailnet>.ts.net.` Most of the wait is the [download of the image](#startup-time). `liszt: can't join the tailnet` means a wrong or expired auth key: [make a new one](#tailscale). `liszt: no NVIDIA driver here` means a broken machine: destroy it and rent another.
3. On satie:

```sh
ssh liszt
```

There is no question about the host key, on any rental.

### Startup time

A machine that hasn't had the image before downloads about 1.3 GB and unpacks it. That takes around 20 seconds at 500 Mbps and 3 and a half minutes at 50 Mbps, plus the unpacking, which took 41 seconds on satie and depends on the machine's disk and CPU.

So the machine decides most of the wait. When picking an offer:

- Take a download speed of 500 Mbps or more. The offer shows it with a down arrow, and the model comes over the same line.
- Prefer an NVMe disk.
- Rent the same machine again when it's free. If it still has the image, there's little to download.

To have a model ready without logging in, set [`PULL_MODEL`](#vastai-template) in the template: the download starts at boot.

If the log hasn't moved for a few minutes, destroy the instance and rent another.

### Load a model

On liszt, with the name of a GGUF repo on Hugging Face:

```sh
pull-model ggml-org/gemma-3-4b-it-GGUF
```

It downloads the model, loads it on the GPU and prints the name requests have to use, here `ggml-org/gemma-3-4b-it-GGUF:Q4_K_M`. Without a quant after a colon it takes `Q4_K_M`. [Shell reference](shell.md#pull-model) has the details.

### Use the model

llama-server listens at `http://liszt:8080`, for michele's devices on the tailnet only. The page there is a chat. The API is the one OpenAI clients speak:

```sh
curl http://liszt:8080/v1/chat/completions --json '{
  "model": "ggml-org/gemma-3-4b-it-GGUF:Q4_K_M",
  "messages": [{ "role": "user", "content": "Hello" }]
}'
```

Several models can be on the disk. A request for one that isn't loaded loads it, and if the GPU has no room, the least recently used one leaves first.

### Let an agent use the GPU

The agents on satie reach `http://liszt:8080` like any program there: the tailnet policy goes by device, not by user.

For a shell, `ssh liszt` run by `agent` on satie opens one as `agent`, a user of its own with git, `pull-model` and `nvidia-smi`. It can't open michele's home and has no root.

### Look at what's happening

| Question | Command on liszt |
|---|---|
| Is the GPU there, how full is it? | `nvidia-smi`, or `btop` and then `5` |
| What did llama-server do? | `tail -f /var/log/llama-server/current` |
| What did Tailscale do? | `tail -f /var/log/tailscaled/current` |
| Restart llama-server | `pkill -x llama-server`; it's back in a second |

The log in the Vast.ai console has the start of the container, the login to the tailnet and llama-server.

### Copy files

```sh
rsync -P data.jsonl liszt:
```

`scp` and `sftp` don't work: the ssh settings all hosts share turn SFTP off (`modules/base/ssh.nix`).

### Stop paying

Destroy the instance in the Vast.ai console. Everything on it is gone. A stopped instance keeps its disk and still costs money for it. When started again it rejoins the tailnet with its models in place.

On a clean stop the node logs out and leaves the tailnet at once. When the machine kills the container without asking, the dead node keeps the name `liszt` until Tailscale drops it, [30 to 60 minutes](https://tailscale.com/kb/1111/ephemeral-nodes) later, and a new rental in that time is `liszt-1`. `ssh liszt` still finds the live one. For the web page and the API, either remove the dead node in the [admin console](https://login.tailscale.com/admin/machines) before renting, or forward the port and use `http://localhost:8080`:

```sh
ssh -L 8080:localhost:8080 liszt
```

## Setup, once

### Tailscale

1. Give the container a tag that nothing trusts. In the access policy (`secrets/sensitive/tailscale-policy.hujson.age`, pasted into the admin console, see [Network and exposure](bach/network.md#tailscale-policy)):

   ```jsonc
   "tagOwners": {
     "tag:liszt": ["autogroup:admin"],
   },
   ```

   Never use the tag as a source in a grant. Add a test, so the console refuses a policy that does:

   ```jsonc
   {"src": "tag:liszt", "deny": ["bach:22", "bach:443", "satie:22"]},
   ```

2. Under Settings, Keys, generate an auth key: reusable, ephemeral, pre-approved if the tailnet asks for device approval, with the tag `tag:liszt`. It expires after 90 days at most. When it does, make a new one and change it in the template.

### GitHub

A package that a workflow creates [takes the visibility of its repository](https://docs.github.com/en/packages/managing-github-packages-using-github-actions-workflows/publishing-and-installing-a-package-with-github-actions), and this one is public. So the package has to exist, private, before the first push to `main`:

1. Create a [classic token](https://github.com/settings/tokens) with `write:packages`, which expires after a day. Fine-grained tokens don't work with GHCR.
2. Create the package from the command line, with any small image. A package pushed that way starts private. The password is the token:

   ```sh
   nix shell nixpkgs#skopeo
   skopeo login ghcr.io -u demic-dev
   skopeo --insecure-policy copy docker://docker.io/library/hello-world docker://ghcr.io/demic-dev/liszt:first
   skopeo logout ghcr.io
   ```

3. Open the package's settings from the Packages tab of the GitHub profile and check that it says Private. Under "Manage Actions access", add the repository with the role Write.
4. Delete the token, and create another classic one with only `read:packages`. Vast.ai pulls the image with it.
5. Push to `main`. The workflow `liszt image` (`.github/workflows/liszt.yml`) builds the image, tests it and pushes it to `ghcr.io/demic-dev/liszt`. On any other branch it builds and tests without pushing.

The workflow fails when the package is public. A public package [can't be made private again](https://docs.github.com/en/packages/learn-github-packages/configuring-a-packages-access-control-and-visibility): delete it in its settings and start from step 1.

### satie

Deploy satie with `update`. That installs its ssh entry for `liszt` (`modules/hosts/liszt/client.nix`).

### Vast.ai template

| Field | Value |
|---|---|
| Image path and tag | `ghcr.io/demic-dev/liszt:latest` |
| Docker options | `-h liszt -e TS_AUTHKEY=<the auth key>` |
| Launch mode | docker ENTRYPOINT. The SSH and Jupyter modes replace the entrypoint, and nothing of liszt would start |
| Ports | none |
| Docker registry | server `ghcr.io`, your GitHub user, the `read:packages` token |
| Disk space | 20 GB plus the models |
| Extra filters | x86_64 only; CUDA version 13.0 or newer |
| Visibility | private: a public template publishes the auth key and the token |

Optional variables, each with another `-e`:

| Variable | Effect |
|---|---|
| `PULL_MODEL` | downloads and loads this model at boot, such as `ggml-org/gemma-3-4b-it-GGUF`. The instance's log says when it's ready |
| `HF_TOKEN` | downloads gated models. The rented host can read it, so use a read-only token |
| `EMAIL` | the address git commits with; without it git refuses to commit |
| `TZ` | the time zone, such as `Europe/Madrid`; UTC otherwise |

Every variable reaches ssh sessions, except `TS_AUTHKEY` and any whose value has more than one line.

## Trust

Whoever runs the rented machine is root on it. They can read the container's disk, memory and variables, and everything typed into it. The setup assumes that:

- The image has no secrets, and is built from a checkout where `secrets/sensitive/` is still encrypted.
- The auth key can be stolen. With it someone can add machines tagged `tag:liszt` to the tailnet, and the policy lets those reach nothing. Revoke it in the admin console if a rental looks wrong.
- Agent forwarding is off, so a session gives no access to michele's keys. Don't put a private key, a GitHub token or private data on liszt.
- Vast.ai sets `CONTAINER_API_KEY` in every container, a key that controls that one instance. Programs in a session can read it, like `HF_TOKEN` if you set that.
- Such a machine could also call itself `liszt`, and `ssh liszt` would open it: the ssh entry skips the host key check and trusts the tailnet. It would see what's typed there, like the owner of any rented machine.

sshd and llama-server listen on `127.0.0.1` inside the container. tailscaled passes connections from the tailnet on to them, so a port published on the rented host leads nowhere. sshd accepts two keys, both from satie: michele's for `michele` and the agent's for `agent`. The agent's has no passphrase.

<details>
<summary>Why not check the host key?</summary>

The image can't contain a host key, because everyone who can pull it could read it, and a key passed as a variable is readable by the rented host. A fresh key per rental means a warning on each one, which teaches to ignore warnings. Tailscale authenticates the node before ssh starts.

</details>

## How it's built

`nixosConfigurations.liszt` (`modules/hosts/liszt/`) is a normal NixOS configuration with the shared `michele`, `ssh`, `tailscale`, `fish`, `git` and `nvim` aspects. A Docker container has no systemd, so `image.nix` replaces only that part:

1. The entrypoint runs the activation script of the system, which creates `/etc` and the users.
2. It links the NVIDIA driver the host mounted into `/run/opengl-driver/lib`, where Nixpkgs programs look for it.
3. It copies michele's home-manager files into place, and the nvim config from the `nvim` flake input to `~/repos/nvim`.
4. [s6](https://skarnet.org/software/s6/) takes over as PID 1 and keeps sshd, tailscaled and llama-server running. The commands for sshd and llama-server come from the NixOS modules.

llama-server is `pkgs.llama-cpp` with CUDA, downloaded from `cache.nixos-cuda.org`. Without a model on its command line it's in [router mode](https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md#using-multiple-models): it downloads and loads models on request.

nvim's plugins are in the image, at the commits in the config's lock file, without their git history: `vim.pack.update()` doesn't work. The parsers for syntax highlighting are in the image too, so it has no compiler. The Claude Code plugin is left out.

### Change it

Edit the configuration, push to `main` and rent again. The workflow also runs when `flake.lock` or a shared aspect changes. If it stops at "Check that the CUDA llama.cpp is in the cache", nixpkgs is newer than what the CUDA cache has built: the previous image stays in place, so run the workflow again in a few days.

### Test it on satie

`.#liszt-image` is the real image on x86_64. On aarch64 it's the same configuration with llama.cpp on the CPU, which rootless podman can run:

```sh
nix shell nixpkgs#podman
$(nix build .#liszt-image --no-link --print-out-paths) | podman load
DOCKER=podman ./scripts/liszt-smoke.sh localhost/liszt:latest
```

The script starts the image as Vast.ai would, logs in over ssh, downloads a 19 MB model and asks it for a completion. The workflow runs the same script in Docker. Neither has a GPU.

## What doesn't work

- Machines with a Docker older than 23.0, from February 2023. The image is compressed with zstd, which they can't unpack. Rent another one.
- liszt can't open connections to the tailnet: Tailscale runs in userspace mode without `/dev/net/tun`, and the policy refuses them anyway.
- There is no `nix`, `sudo` or root login. To add a program, add it to the configuration. For Python packages on the GPU, rent another template.
- Commits work with `EMAIL` set, pushes don't: there is no key for GitHub.
- There is no compiler, and nvim has language servers for Python only. The full set satie has is 2.9 GiB.
- Machines with an ARM CPU or an AMD GPU. The image is x86_64 and CUDA.
- GPUs older than the Turing generation (RTX 20, GTX 16, T4), because CUDA 13 dropped them.
