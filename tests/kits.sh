#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
fail=0

step() { printf '==> %s\n' "$*"; }

step 'tailnet helper is embedded in the tailscale kit'
kits/embed-tailnet.sh --check || fail=1

scripts=(kits/tailscale/tailnet kits/embed-tailnet.sh tests/*.sh)

step 'shell syntax'
for f in "${scripts[@]}"; do
  bash -n "$f" || fail=1
done

shellcheck="${SHELLCHECK:-shellcheck}"
if command -v "$shellcheck" >/dev/null 2>&1; then
  step 'shellcheck'
  "$shellcheck" "${scripts[@]}" || fail=1
  "$shellcheck" -s bash sbxk.sh || fail=1
else
  step 'shellcheck skipped: not installed (or set SHELLCHECK=/path/to/shellcheck)'
fi

if command -v sbx >/dev/null 2>&1; then
  step 'sbx kit validate'
  for kit in kits/*/; do
    sbx kit validate "./${kit%/}" >/dev/null || { printf 'invalid kit: %s\n' "$kit" >&2; fail=1; }
  done
  step 'sbx kit validate rejects bad tailscale arguments'
  for arg in 'tags=' 'tags=nope' 'tags=tag:a;id' 'tags=tag:-x' 'tags=tag:1' 'servePort=65536' 'hostname=-x' 'hostname=x-' 'reach=a;b' 'reach=-x'; do
    if sbx kit validate ./kits/tailscale --kit-arg "$arg" >/dev/null 2>&1; then
      printf 'accepted bad argument: %s\n' "$arg" >&2
      fail=1
    fi
  done
  step 'sbx env plan'
  for env in envs/*/; do
    sbx env plan "$env" >/dev/null || { printf 'invalid environment: %s\n' "$env" >&2; fail=1; }
  done
else
  step 'sbx checks skipped: sbx not installed'
fi

step 'pinned checksums match what the publishers list'
if command -v jq >/dev/null 2>&1 && curl -fsS -o /dev/null --max-time 5 https://pkgs.tailscale.com/ 2>/dev/null; then
  kit_default() { awk -v a="$2:" '$1 == a { getline; gsub(/"/, "", $2); print $2; exit }' "kits/$1/$1.yaml"; }
  t3v="$(kit_default t3code version)"
  t3_digests="$(curl -fsSL "https://api.github.com/repos/pingdotgg/t3code/releases/tags/v$t3v" | jq -r '.assets[] | "\(.name) \(.digest)"')"
  for pair in arm64:sha256Arm64 x64:sha256X64; do
    want="$(awk -v n="t3-$t3v-linux-${pair%%:*}.tar.gz" '$1 == n { sub(/^sha256:/, "", $2); print $2 }' <<<"$t3_digests")"
    [ "$(kit_default t3code "${pair#*:}")" = "$want" ] || { printf 't3code %s does not match the release digest %s\n' "${pair#*:}" "$want" >&2; fail=1; }
  done
  tsv="$(kit_default tailscale version)"
  for pair in arm64:sha256Arm64 amd64:sha256Amd64; do
    want="$(curl -fsSL "https://pkgs.tailscale.com/stable/tailscale_${tsv}_${pair%%:*}.tgz.sha256" | tr -d '[:space:]')"
    [ "$(kit_default tailscale "${pair#*:}")" = "$want" ] || { printf 'tailscale %s does not match the published checksum %s\n' "${pair#*:}" "$want" >&2; fail=1; }
  done
else
  printf '    skipped: offline or no jq\n'
fi

[ "$fail" -eq 0 ] && printf 'ok\n'
exit "$fail"
