#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
name="${1:-kits-smoke}"
port="${2:-3797}"
env_dir=envs/t3-tailnet
env_args=(--name "$name" --env-arg "t3Port=$port")

step() { printf '==> %s\n' "$*"; }
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

cleanup() {
  sbx inspect "$name" >/dev/null 2>&1 || return 0
  sbx stop "$name" >/dev/null 2>&1 || true
  sbx env rm --force --no-input "${env_args[@]}" "$env_dir" >/dev/null 2>&1 || sbx rm -f "$name" >/dev/null 2>&1 || true
}
command -v sbx >/dev/null 2>&1 || fail 'sbx is not installed'
sbx inspect "$name" >/dev/null 2>&1 && fail "a sandbox named $name already exists"
trap cleanup EXIT

step "sbx env create makes $name from $env_dir"
sbx env create --force --no-input "${env_args[@]}" "$env_dir" >/dev/null || fail 'sbx env create failed'

wait_t3() {
  for _ in {1..60}; do
    [ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/")" = 200 ] && return 0
    sleep 1
  done
  return 1
}

step 'T3 Code answers on the host'
wait_t3 || fail "T3 Code did not answer on http://127.0.0.1:$port"

step 'tailnet prints a login link'
login_out="$(sbx exec "$name" tailnet </dev/null 2>&1)" || true
grep -q 'https://login.tailscale.com/' <<< "$login_out" || fail "tailnet printed no login link: $login_out"

step 'T3 Code mints a local pairing link'
pairing="$(sbx exec "$name" t3 auth pairing create --base-dir /home/agent/.t3code --base-url "http://localhost:$port" --ttl 15m </dev/null 2>&1)" || fail "pairing failed: $pairing"
grep -q "http://localhost:$port/pair" <<< "$pairing" || fail "no pairing link: $pairing"

step 'tailnet status says the node needs a login'
case "$(sbx exec "$name" tailnet status </dev/null)" in
  needs-login*) ;;
  *) fail 'tailnet status is not needs-login' ;;
esac

step 'without reach the node is inbound-only: userspace, no proxy, tailnet addresses denied'
flags="$(sbx exec "$name" pgrep -a tailscaled </dev/null)" || fail "tailscaled is not running"
case "$flags" in *--tun=userspace-networking*) ;; *) fail "tailscaled is not in userspace mode: $flags" ;; esac
case "$flags" in *--socks5-server*) fail "tailscaled serves a proxy without reach: $flags" ;; esac
code="$(sbx exec "$name" curl -s -o /dev/null -m 8 -w '%{http_code}' http://100.101.102.103/ </dev/null || true)"
[ "$code" = 403 ] || fail "a tailnet address was not denied (HTTP $code)"

step 'tailnet helper matches the source'
sbx exec "$name" cat /usr/local/bin/tailnet | cmp -s - kits/tailscale/tailnet || fail 'embedded tailnet differs'

step 'tailscaled runs and waits for a login'
status=''
for _ in {1..40}; do
  status="$(sbx exec "$name" tailnet status 2>/dev/null || true)"
  case "$status" in needs-login* | running*) break ;; esac
  sleep 0.5
done
case "$status" in needs-login* | running*) printf '    %s\n' "$status" ;; *) fail "tailnet status: $status" ;; esac

wait_tailscaled() {
  for _ in {1..40}; do
    sbx exec "$name" pgrep -x tailscaled >/dev/null 2>&1 && return 0
    sleep 0.5
  done
  return 1
}

step 'tailscaled is restarted when it dies'
sbx exec "$name" sudo pkill -x tailscaled
sleep 1
wait_tailscaled || fail 'tailscaled was not restarted'

step 'stop and start bring T3 Code and tailscaled back, once each'
sbx stop "$name" >/dev/null
sbx exec "$name" true >/dev/null
wait_t3 || fail 'T3 Code did not come back after a restart'
wait_tailscaled || fail 'tailscaled did not come back after a restart'
[ "$(sbx exec "$name" pgrep -c -x tailscaled)" = 1 ] || fail 'more than one tailscaled'
[ "$(sbx exec "$name" pgrep -c -f '^t3 serve')" = 1 ] || fail 'more than one t3 serve'

step 'tailnet prints a login link right after a restart, and exits when its client is killed'
out_file="$(mktemp)"
fifo="$(mktemp -u)"
mkfifo "$fifo"
sbx exec -i "$name" tailnet <"$fifo" >"$out_file" 2>&1 &
client=$!
exec 3>"$fifo"
rm -f "$fifo"
for _ in {1..80}; do
  grep -q 'https://login.tailscale.com/' "$out_file" && break
  sleep 0.5
done
kill "$client" 2>/dev/null || true
wait "$client" 2>/dev/null || true
exec 3>&-
out="$(cat "$out_file")"
rm -f "$out_file"
grep -q 'https://login.tailscale.com/' <<< "$out" || fail "no login link from tailnet: $out"
sleep 5
[ "$(sbx exec "$name" pgrep -c -f 'bash /usr/local/bin/tailnet$' || true)" = 0 ] || fail 'tailnet kept running after its client was killed'
sbx exec "$name" pgrep -f 'tailscale.* up ' >/dev/null || fail 'the pending login stopped with its client'

step 'tailnet logout waits for tailscaled on a cold start'
sbx stop "$name" >/dev/null
sbx exec "$name" tailnet logout || fail 'tailnet logout failed on a cold start'

step 'sbx env rm runs the logout hook and removes the sandbox'
sbx stop "$name" >/dev/null
removal="$(sbx env rm --force --no-input "${env_args[@]}" "$env_dir" 2>&1)" || fail "sbx env rm failed: $removal"
grep -q 'Leave the tailnet' <<< "$removal" || fail 'preRemove hook did not run'
sbx inspect "$name" >/dev/null 2>&1 && fail 'sandbox still exists'

printf 'ok\n'
