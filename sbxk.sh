_sbxk_port_taken() {
  bash -c 'exec 3<>"/dev/tcp/127.0.0.1/$1"' _ "$1" 2>/dev/null && return 0
  local sb
  for sb in $(sbx ls 2>/dev/null | awk 'NR > 1 { print $1 }'); do
    sbx port ls "$sb" 2>/dev/null | awk -v p="$1" 'NR > 1 && $2 == p { f = 1 } END { exit !f }' && return 0
  done
  return 1
}

_sbxk() {
  if [ $# -lt 2 ]; then
    printf 'sbxk create|plan|rm <sandbox> [env] [sbx env args]   envs:' >&2
    local e
    for e in "$SBX_KITS"/envs/*/; do printf ' %s' "$(basename "$e")" >&2; done
    printf '\n' >&2
    return 1
  fi
  local cmd="$1" name="$2" env=t3-tailnet decl want port
  shift 2
  case "${1:-}" in
    '' | -*) ;;
    *) env="$1"; shift ;;
  esac
  decl="$SBX_KITS/envs/$env/sbxenv.yaml"
  if { [ "$cmd" = create ] || [ "$cmd" = plan ]; } && grep -q '^  t3Port:' "$decl" 2>/dev/null; then
    want="$(printf '%s\n' "$*" | sed -n 's/.*t3Port=\([0-9]*\).*/\1/p')"
    if [ -n "$want" ]; then
      if _sbxk_port_taken "$want"; then
        printf 'sbxk: host port %s is taken (see: sbx ls)\n' "$want" >&2
        return 1
      fi
    else
      want="$(sed -n '/^  t3Port:/,/default:/ s/^ *default: *"\{0,1\}\([0-9]*\)"\{0,1\} *$/\1/p' "$decl")"
      port="$want"
      while _sbxk_port_taken "$port"; do
        port=$((port + 1))
        [ "$port" -lt $((want + 100)) ] || { printf 'sbxk: no free host port from %s\n' "$want" >&2; return 1; }
      done
      if [ "$port" != "$want" ]; then
        printf 'sbxk: host port %s is taken; T3 Code gets http://localhost:%s\n' "$want" "$port" >&2
        set -- "$@" --env-arg "t3Port=$port"
      fi
    fi
  fi
  sbx env "$cmd" --name "$name" "$SBX_KITS/envs/$env" "$@"
}
