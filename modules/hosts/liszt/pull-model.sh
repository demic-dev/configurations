# Usage: pull-model <user>/<repo>[:quant]
# Downloads a GGUF model from Hugging Face through llama-server and loads it.
# LLAMA_URL is set by llama.nix.

if [ $# -ne 1 ] || [[ $1 != ?*/?* ]]; then
  echo "usage: pull-model <user>/<repo>[:quant]" >&2
  exit 2
fi
model=$1
repo=${model%%:*}
log=/var/log/llama-server/current

die() {
  echo "pull-model: $1" >&2
  exit 1
}
api() {
  curl -sS --max-time 60 "$@" || die "llama-server doesn't answer, see $log"
}
post() {
  local reply
  reply=$(jq -n --arg model "$2" '{$model}' | api --json @- "$LLAMA_URL$1")
  jq -e .success <<<"$reply" >/dev/null || die "$(jq -r '.error.message // .' <<<"$reply")"
}
# Name and status of the repo's models, one per line. Hugging Face ignores case, and so does -hf.
list() {
  api "$LLAMA_URL/models?reload=1" |
    jq -r --arg repo "$repo" '.data[]
      | select(.id | split(":")[0] | ascii_downcase == ($repo | ascii_downcase))
      | "\(.id) \(.status.value)"'
}
status_of() {
  list | awk -v id="$1" 'tolower($1) == tolower(id) { print $2 }'
}
usable() {
  list | awk '$2 != "downloading" && $2 != "incomplete" { print $1 }' | sort
}

before=$(usable)
name=$(grep -ixF -- "$model" <<<"$before" || true)

if [ -z "$name" ]; then
  # One line per event of this download: `progress <percent> <done> <total>`, `finished` or `failed`.
  # The stream never ends by itself, and left running it would keep an ssh session open.
  exec 4< <(exec curl -sSN "$LLAMA_URL/models/sse")
  stream=$!
  trap 'kill "$stream"' EXIT
  exec 3< <(sed -un 's/^data: //p' <&4 | jq --unbuffered -r --arg model "$model" '
    select(.model == $model)
    | if .event == "download_progress" then
        [.data.progress[]] | (map(.done) | add) as $done | (map(.total) | add) as $total
        | select($total > 0) | "progress \($done * 100 / $total | floor) \($done) \($total)"
      elif .event == "download_finished" then "finished"
      elif .event == "download_failed" then "failed"
      else empty end')
  if [ "$(status_of "$model")" != downloading ]; then
    post /models "$model"
  fi
  # The download runs in the server, so an interrupted pull-model picks it up again when rerun.
  while true; do
    if read -r -t 5 event percent got total <&3; then
      case $event in
        progress)
          if [ -t 2 ]; then
            printf '\r%3d%%  %s of %s ' "$percent" "$(numfmt --to=iec "$got")" "$(numfmt --to=iec "$total")" >&2
          fi
          ;;
        finished) break ;;
        failed) die "the download failed, see $log" ;;
      esac
    elif [ "$(status_of "$model")" != downloading ]; then
      break
    fi
  done
  if [ -t 2 ]; then echo >&2; fi

  # The server names a model after the quant it found in the file name, so `repo` and `repo:some-file`
  # both turn into something like `repo:Q4_K_M`: the name to load is the one that is new.
  after=$(usable)
  name=$(comm -13 <(echo "$before") <(echo "$after"))
  if [ -z "$name" ]; then name=$after; fi
  case $(grep -c . <<<"$name") in
    0) die "the download failed, see $log" ;;
    1) ;;
    *) die "several models match, name one: $(paste -sd' ' <<<"$name")" ;;
  esac
fi

status=$(status_of "$name")
if [ "$status" = unloaded ]; then
  post /models/load "$name"
  status=loading
fi
while [ "$status" = loading ]; do
  sleep 1
  status=$(status_of "$name")
done
case $status in
  loaded | sleeping) echo "$name" ;;
  *) die "$name was downloaded but doesn't load, see $log" ;;
esac
