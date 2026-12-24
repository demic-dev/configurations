#!/usr/bin/env bash
# Runs the liszt image the way Vast.ai does, in a plain container, and checks what a session on it needs.
# usage: scripts/liszt-smoke.sh [image]
# DOCKER picks another client, such as podman.
set -uo pipefail

image=${1:-liszt:latest}
docker=${DOCKER:-docker}
box=liszt-smoke
failed=0
tmp=$(mktemp -d)
trap '$docker rm -f "$box" "$box-key" >/dev/null 2>&1; rm -rf "$tmp"' EXIT

check() {
  local name=$1
  shift
  if "$@" >"$tmp/out" 2>&1; then
    echo "ok    $name"
  else
    echo "FAIL  $name"
    tail -n 20 "$tmp/out" | sed 's/^/      /'
    failed=1
  fi
}
not() { ! "$@"; }
in_box() { $docker exec "$box" "$@"; }
# From inside, because sshd listens on loopback only. tailscaled connects from there too.
session_as() {
  local user=$1
  shift
  in_box ssh -i /root/smoke -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o BatchMode=yes \
    "$user@127.0.0.1" "$@"
}
session() { session_as michele "$@"; }
says() {
  local want=$1 got
  shift
  got=$("$@" | tr -d '\r') || true
  echo "want: $want"
  echo "got: $got"
  [[ $got == $want ]]
}
eventually() {
  for _ in $(seq 60); do
    if "$@"; then return 0; fi
    sleep 1
  done
  return 1
}

$docker rm -f "$box" "$box-key" >/dev/null 2>&1
$docker run -d --name "$box" -h liszt -e SMOKE="two words" -e LINES_2=$'a\nLD_PRELOAD=/nope' -e TERM=wrong -p 127.0.0.1:12222:22 -p 127.0.0.1:18080:8080 "$image" >/dev/null || exit 1

llama_up() { in_box curl -fsS http://127.0.0.1:8080/health; }
sshd_up() { in_box sh -c 'exec 3<>/dev/tcp/127.0.0.1/22'; }
check "sshd starts" eventually sshd_up
check "llama-server starts" eventually llama_up

# Access
in_box ssh-keygen -q -t ed25519 -N "" -f /root/smoke
check "satie's key is the only one accepted" says "ssh-ed25519 * michele@satie" in_box cat /etc/ssh/authorized_keys.d/michele
check "the agent's key is the only one accepted for agent" says "ssh-ed25519 * agent@satie" in_box cat /etc/ssh/authorized_keys.d/agent
check "another key is refused" not session true
check "another key is refused for agent" not session_as agent true
allow_key() { $docker exec "$box" sh -c 'for u in agent michele; do cat /root/smoke.pub >> /etc/ssh/authorized_keys.d/$u; done'; }
allow_key
check "a published port 22 leads nowhere" not timeout 5 ssh-keyscan -p 12222 127.0.0.1
check "a published port 8080 leads nowhere" not curl -fsS --max-time 5 http://127.0.0.1:18080/health

# Session
check "ssh logs in as michele" says michele session id -un
check "the shell is fish" says "*/fish" session 'echo $SHELL; status fish-path | string match -q "*fish*"'
check "PATH has the system and the user's programs" says "*/etc/profiles/per-user/michele/bin*/run/current-system/sw/bin*" session 'echo $PATH'
check "variables given with -e reach the session" says "two words" session 'echo $SMOKE'
check "a variable with two lines doesn't become two" says "" session 'echo $LD_PRELOAD'
check "TERM is the client's" says xterm-ghostty $docker exec -e TERM=xterm-ghostty -t "$box" ssh -tt -i /root/smoke -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR michele@127.0.0.1 'echo $TERM'
check "HOME is michele's" says /home/michele session 'echo $HOME'
check "the usual commands are there" session 'type -q nvim git rg fd jq tmux btop curl rsync tailscale pull-model ll'
check "commands of bach and satie are not" session 'for c in update share agent-allow unlock-bach git-agecrypt nix claude systemctl reboot mkfs mount; type -q $c; and echo $c; and exit 1; end; true'
check "the greeting names pull-model" says "*commands *pull-model*" $docker exec -t "$box" ssh -tt -i /root/smoke -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR michele@127.0.0.1 'fish_greeting'
check "the greeting has no errors" says "" session 'fish_greeting 2>&1 >/dev/null'
check "ssh logs in as agent" says agent session_as agent id -un
check "agent gets the variables, the programs and the PATH of nvidia-smi" says "two words */git */pull-model *:/usr/bin" \
  session_as agent 'echo $SMOKE $(type -p git) $(type -p pull-model) $PATH'
check "agent can't read michele's files" says refused session_as agent 'ls /home/michele >/dev/null 2>&1 || echo refused'
check "git has the shared config" says demic-dev session git config user.name
check "nvim opens with its plugins and no errors" says "" session 'nvim --headless +qa 2>&1 | string match -r "Error.*|.*failed:.*"'
# The parsers come from nixpkgs and their queries from the plugin at the commit in the config's lock file.
check "nvim's parsers fit their queries" says "18 parsers" session 'nvim --headless "+lua local n = 0; for _, f in ipairs(vim.api.nvim_get_runtime_file([[parser/*.so]], true)) do if f:find([[/home/michele]], 1, true) then local l = vim.fn.fnamemodify(f, [[:t:r]]); local ok, e = pcall(vim.treesitter.query.get, l, [[highlights]]); if ok and e then n = n + 1 else print(l, e) end end end; io.write(n .. [[ parsers]])" +qa 2>&1'

# Tailscale
state() { in_box tailscale status --json --peers=false | in_box_jq .BackendState; }
in_box_jq() { $docker exec -i "$box" jq -r "$@"; }
check "tailscaled is up and waits for a key" says NeedsLogin state

# Models
check "a repo that doesn't exist is an error" not session pull-model nobody/nothing-here
check "pull-model downloads a model and loads it" says "ggml-org/tiny-llamas:Q4_0" session pull-model ggml-org/tiny-llamas:stories15M
check "pull-model again is instant" says "ggml-org/tiny-llamas:Q4_0" session pull-model ggml-org/tiny-llamas:Q4_0
origin() { in_box curl -s -o /dev/null -w '%{http_code}' -H "Origin: $1" http://127.0.0.1:8080/v1/models; }
check "agent can use the model too" says "ggml-org/tiny-llamas:Q4_0" session_as agent pull-model ggml-org/tiny-llamas:stories15M
check "the web UI at http://liszt:8080 may call the API" says 200 origin http://liszt:8080
check "another site in the browser may not" says 403 origin http://example.com
chat() {
  in_box curl -fsS --json '{"model":"ggml-org/tiny-llamas:Q4_0","max_tokens":16,"messages":[{"role":"user","content":"Once upon a time"}]}' \
    http://127.0.0.1:8080/v1/chat/completions | in_box_jq '.choices[0].message.content'
}
check "a chat completion answers" says "?*" chat

# Stop and start, as Vast.ai does with a stopped instance
check "it stops cleanly" $docker stop -t 20 "$box"
check "it exits with 0" says 0 $docker inspect -f '{{.State.ExitCode}}' "$box"
$docker start "$box" >/dev/null
check "it starts again" eventually llama_up
check "a restart puts back satie's key alone" says "ssh-ed25519 * michele@satie" in_box cat /etc/ssh/authorized_keys.d/michele
allow_key
check "the model is still there" says "ggml-org/tiny-llamas:Q4_0" session pull-model ggml-org/tiny-llamas:Q4_0

# The key, with one that isn't valid: only where it's kept matters here. And an empty file mounted where the NVIDIA
# runtime mounts the driver, to see that it's found.
touch "$tmp/libcuda"
$docker run -d --name "$box-key" -h liszt -e TS_AUTHKEY=tskey-auth-smoke \
  -e PULL_MODEL=ggml-org/tiny-llamas:stories15M \
  -v "$tmp/libcuda:/usr/lib/x86_64-linux-gnu/libcuda.so.580.132.01:ro" "$image" >/dev/null
key_kept() { $docker exec "$box-key" test -s /run/liszt/authkey; }
# exec would hand it the container's variables, key included.
key_seen() { $docker exec -e TS_AUTHKEY= "$box-key" sh -c 'grep -ls tskey-auth-smoke /proc/[0-9]*/environ /home/michele/.ssh/environment'; }
check "the key is readable by root only" eventually key_kept
check "the key's mode is 600" says "600 root" $docker exec "$box-key" stat -c '%a %U' /run/liszt/authkey
sleep 5
check "no process and no session gets the key" not key_seen

check "the driver of the host is found" says /usr/lib/x86_64-linux-gnu/libcuda.so.580.132.01 \
  $docker exec "$box-key" readlink /run/opengl-driver/lib/libcuda.so.1

pulled() { $docker logs "$box-key" 2>&1 | grep "liszt: ggml-org/tiny-llamas:Q4_0 is ready"; }
check "PULL_MODEL loads a model at boot" eventually pulled

exit $failed
