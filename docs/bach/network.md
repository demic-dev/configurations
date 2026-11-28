# Network and exposure

What on bach is reachable from where, and how that's enforced: DNS, nginx's default deny, Cloudflare's client certificates, and the Tailscale policy.

## Domains

bach serves two domains, both on Cloudflare DNS with wildcard records:

| Domain | Record | Resolves to |
|---|---|---|
| public | `*.<public>`, proxied | Cloudflare's IPs, which forward to bach |
| internal | `*.<internal>`, DNS only | bach's tailnet address |

Any new subdomain resolves without touching DNS. Certificates come from Let's Encrypt through a DNS-01 challenge with a Cloudflare token, one wildcard certificate per domain (`modules/services/acme.nix`). Vhosts use them with `useACMEHost`.

## Default deny

nginx denies every request that doesn't come from the tailnet or from bach itself. The rule sits once, at the `http` level, in `modules/services/nginx.nix`:

```nginx
allow 100.64.0.0/10;
allow fd7a:115c:a1e0::/48;
allow 127.0.0.1;
allow ::1;
deny all;
```

Every server and location block inherits it. A block that's public opts out with its own `allow all;`. In nginx, any `allow` or `deny` in a block replaces the inherited list completely, so one line is enough.

A new service is private unless its file says otherwise. A request for an unknown host name gets no answer at all: the catch-all vhost `_` closes the connection (`return 444`) and refuses the TLS handshake.

The `http` to `https` redirects keep working for everyone, because `return 301` runs in nginx's rewrite phase, before access checks.

<details>
<summary>Why not an allow list in each private vhost?</summary>

That's how it used to be, and it fails open: a vhost without the block is public. calibre-web and OnlyOffice ended up public that way. With the deny at the top, forgetting something keeps it private.

</details>

## What's public

| Vhost | Public part | File |
|---|---|---|
| Website and `www` | everything | `modules/services/hugo.nix` |
| Static files | regular files only: no listing, no dotfiles, no symlinks | `modules/services/static-files.nix` |
| Immich (public domain) | share links and the API routes they use | `modules/services/immich.nix` |
| Nextcloud (public domain) | share links and the routes their page uses | `modules/services/nextcloud.nix` |
| calibre-web (public domain) | `/opds` only | `modules/services/calibre.nix` |

Immich, Nextcloud and calibre-web each have a second vhost on the internal domain, with the full app.

Immich's public vhost answers `/` with 404 and proxies only `/share/`, `/s/`, `/_app/`, a few static files, and an API regex built from the shared-link routes in Immich's source. It accepts only GET, HEAD and POST. `server.externalDomain` stays the public domain, so links created in the app point there. The apps on phones use the internal domain.

Nextcloud's public vhost has the same subdomain as the internal one. It answers `/` with 404 and passes on only what a share page needs, for a single file, a folder, a password-protected share and a file drop: `/s/<token>` (the page, the password form, downloads), `/public.php/dav/files/<token>` and `/public.php/dav/uploads/<token>` (listing, downloads, file drop uploads), previews, the CSRF token, theming, and the public routes of the text editor and the PDF viewer. JS, CSS, images and fonts under `/core`, `/dist` and the shipped apps' asset folders come straight from Nextcloud's webroot, matched by file extension. Everything else is 404, including `/login`, `/remote.php`, `/ocs`, avatars and "Add to your Nextcloud". A URI with a `.` or `..` segment is refused too: nginx forwards the raw URI, and Nextcloud's router doesn't resolve them, so `/ocm/../s/<token>` would pass the check here and reach `/ocm/` there. The DAV routes accept the WebDAV methods uploads need; the rest only GET, HEAD, POST and PUT.

The vhost proxies to the internal one through `127.0.0.1`, with `X-Forwarded-Host` set to the public name. Nextcloud trusts that header only from `127.0.0.1` (`trusted_proxies`), so it builds the page's links with the public domain, which is in `trusted_domains`. The visitor's address comes from Cloudflare's `CF-Connecting-IP` header, trusted from any address in this vhost only, since nothing but Cloudflare gets past `ssl_verify_client`. Nextcloud receives it as `X-Forwarded-For` and throttles wrong share passwords per visitor, not for everyone at once.

Office files from a public link are download-only: the eurooffice app's scripts aren't served on the public domain, and the document server stays internal. Uploads go in 50 MiB chunks (`files.chunked_upload.max_size`), below the 100 MB Cloudflare accepts per request.

Nextcloud's "Copy link" button takes the host from the browser's address bar, so a link copied on the tailnet carries the internal domain. Replace it with the public domain before sending the link.

<details>
<summary>Why not make all of Nextcloud public?</summary>

It would put the login page, WebDAV and every app's API on the internet, for the sake of share links. The allow list keeps the public part to the share routes, and the clients keep using the tailnet.

</details>

calibre-web's public vhost proxies only `/opds`, the catalogue KOReader reads. OPDS uses HTTP basic auth, which makes it the only public login on bach. It's used only by dedicated calibre-web users with download permission and nothing else, so a leaked password exposes the books, not an admin account.

calibre-web doesn't throttle wrong OPDS passwords, so nginx does: `/opds` takes 1 request per second per visitor, with a burst of 60 for a page of covers, and answers 429 beyond that (`limit_req` in `modules/services/calibre.nix`). The visitor is the `CF-Connecting-IP` header, which only Cloudflare can set here, since nothing else passes `ssl_verify_client`. Keying on the connecting address would throttle a whole Cloudflare edge.

## Sandboxing

Each service behind a public vhost, and each unit that builds what they serve, runs in a systemd sandbox, so a bug in it reaches less of the system. `systemd-analyze security <unit>` scores a unit from 0 (locked down) to 10.

| Unit | Sandbox from | Score |
|---|---|---|
| `nginx.service` | the nixpkgs module | 1.7 |
| `calibre-web.service` | the nixpkgs module | 1.3 |
| `immich-server.service` | the nixpkgs module and `modules/services/immich.nix` | 1.1 |
| `phpfpm-nextcloud.service` | `modules/services/nextcloud.nix` | 2.6 |
| the website's build unit, named after the domain | `modules/services/hugo.nix` | 1.1 |
| `cv-resume.service` | `modules/services/static-files.nix` | 1.1 |

The nixpkgs Immich module leaves the file system writable to the `immich` user; `modules/services/immich.nix` makes it read-only except the media folder, and limits system calls to `@system-service`. V8's JIT needs writable executable memory, so `MemoryDenyWriteExecute` stays off.

The nixpkgs php-fpm module sandboxes its pools lightly (7.9), and Nextcloud's share links make this pool public, so `modules/services/nextcloud.nix` adds the rest: the file system is read-only except `/data/nextcloud`, system calls are limited to systemd's `@system-service` set, and the kernel tunables, modules, logs and clock are off limits. The php-fpm master still runs as root, because it starts the workers as `nextcloud`; its capabilities are cut to the five it uses. The workers themselves run as `nextcloud` with no capabilities. PHP's PCRE JIT needs writable executable memory, so `MemoryDenyWriteExecute` stays off.

The website and the CV are rebuilt every 5 minutes from their GitHub repositories. The build runs in the nix-daemon's sandbox, but evaluating the flake happens in the unit, so the unit runs as its own user (`website`, `static-files`) with no capabilities, and can write only its state folder: `/var/lib/website`, which holds the out-link nginx serves (`/var/lib/website/site`), and for the CV `/data/static-files`. `accept-flake-config` stays off, so a repository's `nixConfig` can't change Nix's settings.

## Shared files

The fish function `share` (`modules/dev/fish.nix`) publishes a file through the static files vhost at `/<id><ext>`, lists what it published (`--list`), and deletes an entry by id (`--delete`). The id is 8 characters of `a-z0-9` (about 41 bits) read from `/dev/urandom`. The URL is the only access control: anyone who has it can download the file. The commands are in [Shell reference](../shell.md).

`<ext>` is the source file's last extension in lower case, kept only if it is 1 to 10 characters of `a-z0-9`, so `report.tar.gz` becomes `<id>.gz`. It gives the browser the content type, so PDFs and images open inline; a share without one is served as `application/octet-stream` and downloads. The original file name is not kept.

The content goes over `ssh bach` on stdin, and since michele's shell on bach is fish, the file is written with fish's `>?` redirection, which fails instead of overwriting an existing file. It lands flat in `/data/static-files/` with mode 0640 and the `static-files` group that nginx reads through. `--list` and `--delete` only see regular files at the top level whose name is an id plus an optional extension, so `resume.pdf` (published by the `cv-resume` service in `modules/services/static-files.nix`) and anything else there are out of their reach.

## Cloudflare only

Public vhosts accept only requests that come through Cloudflare. They carry `ssl_verify_client on;`, and nginx checks the client certificate against Cloudflare's origin-pull CA (`modules/services/cloudflare-origin-pull-ca.pem`). This is Cloudflare's Authenticated Origin Pulls, enabled in the dashboard, with SSL mode set to Full (strict). In Flexible mode Cloudflare talks plain HTTP to bach, and the certificate check never happens.

Without it, anyone could connect to bach's IP with any Host header and skip Cloudflare's WAF, rate limits and DDoS protection.

The certificate is shared by every Cloudflare customer. It proves a request came through Cloudflare, not through this zone, so it stops direct scanners but not someone with their own Cloudflare account pointed at bach.

> [!WARNING]
> Cloudflare's origin-pull CA expires on 1 November 2029. Replace `modules/services/cloudflare-origin-pull-ca.pem` with the new one from https://developers.cloudflare.com/ssl/static/authenticated_origin_pull_ca.pem before then, or every public site starts answering 400.

When turning this on from scratch, enable it in Cloudflare first and deploy nginx second. In the other order, every public site is down in between.

<details>
<summary>Why not firewall 80 and 443 to Cloudflare's IP ranges?</summary>

It works, but the ranges change, and the list would have to be kept up to date by hand. The certificate check needs nothing until 2029.

</details>

<details>
<summary>Why not a Cloudflare Tunnel?</summary>

cloudflared hands every request to nginx from `127.0.0.1`, which the allow list trusts. The default deny would stop protecting anything on the public domain.

</details>

<details>
<summary>Why not fail2ban?</summary>

Behind Cloudflare, nginx and the apps see Cloudflare's addresses, so a ban hits a Cloudflare edge and everyone behind it, or nothing. Every login except OPDS and Nextcloud's share passwords is behind the tailnet anyway, and Nextcloud throttles share passwords itself, per visitor.

</details>

## Open ports

| Port | What |
|---|---|
| TCP 80, 443 | nginx |
| TCP 22 | OpenSSH, on `tailscale0` only |
| TCP 2222 | ssh in the initrd, only while bach waits for the disk passphrase (see [Disk and boot](disk.md)) |
| UDP 41641 | Tailscale direct connections; without it, traffic falls back to the slower DERP relays |

The services themselves listen on loopback.

## SSH

OpenSSH runs on port 22 with the settings every host shares (`modules/base/ssh.nix`): keys only, no root login, no agent forwarding, no SFTP, and the host key at `/etc/ssh/ssh_host_ed25519_key`, persisted in `/persist`. sshd listens on every address, but the firewall opens port 22 on `tailscale0` only (`networking.firewall.interfaces.tailscale0` in `modules/hosts/bach/network.nix`), so it can't be reached from the internet. `AllowUsers` admits `michele` and `agent`:

| User | Key | File |
|---|---|---|
| `michele` | `michele@satie` | `modules/hosts/bach/users.nix` |
| `agent` | `agent@satie` | `modules/hosts/bach/users.nix` |

Two checks happen in turn. The Tailscale policy decides which devices reach port 22 at all: michele's, not `group:family`. Then sshd checks the key, which tells michele and `agent` apart even though both come from satie. [Agent user](../satie/agent.md#the-agent-on-bach) covers what `agent` can do on bach.

Tailscale SSH is off: `modules/services/tailnet-server.nix` runs `tailscale set --ssh=false`. With it on, tailscaled answers port 22 on the tailnet address itself and OpenSSH never sees the connection. `tailscale set` only changes the flags it is given, and the setting persists in `/var/lib/tailscale`, so the flag has to say `false` explicitly.

satie pins bach's host key for every user in `programs.ssh.knownHosts` (`modules/hosts/satie/users.nix`), so the first connection asks nothing.

If sshd won't start or Tailscale is down, the ways in are in [Disaster recovery](../RECOVERY.md#ways-into-bach).

<details>
<summary>Why not Tailscale SSH?</summary>

It never checks a client key: it trusts the tailnet identity of the source machine, so every user on satie, `agent` included, is michele to it. It can't be set to check keys or to use another port ([Tailscale SSH](https://tailscale.com/kb/1193/tailscale-ssh)).

</details>

## Tailscale policy

The tailnet's access policy is kept in `secrets/sensitive/tailscale-policy.hujson.age`, encrypted with git-agecrypt because it contains people's logins and the tailnet's addresses. Nothing reads it automatically: after editing, paste the plain file into the Tailscale admin console, which validates it and runs its tests.

michele's devices reach everything. Other people are members of `group:family`, which reaches `bach:443` and nothing else: not satie, not michele's phone, no SSH. The policy's tests make the console refuse a change that breaks these rules. After the tailnet, each service decides what they see through its own accounts.

Through nginx, family members also reach the login pages of the internal services they have no accounts on. The policy can't narrow that down, since everything shares port 443.

To add or remove a person, use the `tailnet-person` skill (`.claude/skills/tailnet-person/SKILL.md`).

<details>
<summary>Why not Tailscale's GitOps action?</summary>

It needs the policy file in plain text in the repository. For a file that changes this rarely, pasting it by hand is less work than making that safe.

</details>

## Check what's exposed

From a machine off the tailnet:

```sh
nmap -Pn -p- <bach's public IP>     # 80 and 443 only, plus 2222 while unlocking
curl -k --resolve <internal name>:443:<bach's public IP> https://<internal name>/    # 403
curl --resolve <public name>:443:<bach's public IP> https://<public name>/           # 400: no Cloudflare client certificate
```

The second test matters most: the Host header is free, so every internal name has to refuse a request that arrives at the public IP.

From a phone on mobile data with Tailscale off: the website works, an Immich share link opens and plays videos, the Immich public domain's `/` gives 404, a Nextcloud share link opens (with the domain swapped) while `/`, `/login` and `/remote.php/dav` on the same host give 404, and calibre's `/opds` asks for credentials.
