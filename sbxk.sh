sbxk() {
  if [ $# -lt 2 ]; then
    printf 'sbxk create|plan|rm <sandbox> [env] [sbx env args]   envs:' >&2
    local e
    for e in "$SBX_KITS"/envs/*/; do printf ' %s' "$(basename "$e")" >&2; done
    printf '\n' >&2
    return 1
  fi
  local cmd="$1" name="$2" env=t3-tailnet
  shift 2
  case "${1:-}" in
    '' | -*) ;;
    *) env="$1"; shift ;;
  esac
  sbx env "$cmd" --name "$name" "$SBX_KITS/envs/$env" "$@"
}
