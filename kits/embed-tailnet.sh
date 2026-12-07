#!/usr/bin/env bash
set -euo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/tailscale" && pwd)"
kit="$dir/tailscale.yaml"
script="$dir/tailnet"
check=false
[ "${1:-}" = "--check" ] && check=true

if grep -q 'TAILNET_SCRIPT' "$script"; then
  printf 'embed-tailnet: %s must not contain the heredoc marker TAILNET_SCRIPT\n' "$script" >&2
  exit 1
fi

out="$(mktemp)"
trap 'rm -f "$out"' EXIT
awk -v script="$script" '
  /<<'"'"'TAILNET_SCRIPT'"'"'$/ {
    print
    match($0, /^ */)
    pad = substr($0, 1, RLENGTH)
    while ((getline line < script) > 0) {
      if (line == "") print ""
      else print pad line
    }
    close(script)
    skipping = 1
    next
  }
  skipping && /^ *TAILNET_SCRIPT$/ { skipping = 0 }
  !skipping { print }
' "$kit" > "$out"

if [ "$check" = true ]; then
  if ! cmp -s "$out" "$kit"; then
    printf 'embed-tailnet: %s is out of date; run kits/embed-tailnet.sh\n' "$kit" >&2
    exit 1
  fi
  exit 0
fi
cat "$out" > "$kit"
