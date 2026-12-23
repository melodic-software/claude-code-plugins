#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

ASSEMBLED_ACTIVE=0
resolve_assembled_mode() {
  local mode="${USE_ASSEMBLED_PLUGINS:-auto}"
  case "$mode" in
    1 | true | yes) ASSEMBLED_ACTIVE=1 ;;
    0 | false | no) ASSEMBLED_ACTIVE=0 ;;
    auto | "")
      if [[ -f "$REPO_ROOT/scripts/plugin-bundles.txt" ]]; then
        ASSEMBLED_ACTIVE=1
      else
        ASSEMBLED_ACTIVE=0
      fi
      ;;
    *)
      echo "error: invalid USE_ASSEMBLED_PLUGINS value: $mode (use 1, 0, or auto)" >&2
      exit 2
      ;;
  esac
}

extract_plugin_names() {
  local item rest name
  local -A seen=()
  for item in "$@"; do
    [[ "$item" == plugins/* ]] || continue
    rest="${item#plugins/}"
    name="${rest%%/*}"
    [[ -n "$name" && -d "$REPO_ROOT/plugins/$name" ]] || continue
    seen["$name"]=1
  done
  if ((${#seen[@]} > 0)); then
    printf '%s\n' "${!seen[@]}" | LC_ALL=C sort
  fi
}

usage() {
  echo "usage: ensure-assembled-plugins.sh (--should-use | --all | --from-suites FILE | --from-args [PATH ...] | --from-words STRING)" >&2
  exit 2
}

mode="${1:-}"
[[ -n "$mode" ]] || usage
shift
resolve_assembled_mode

case "$mode" in
  --should-use)
    ((ASSEMBLED_ACTIVE == 1))
    exit $?
    ;;
  --all)
    ((ASSEMBLED_ACTIVE == 1)) || exit 0
    exec bash "$SCRIPT_DIR/assemble-plugins.sh" --all --root "$REPO_ROOT"
    ;;
  --from-suites)
    suites_file="${1:-}"
    [[ -n "$suites_file" && -f "$suites_file" ]] || usage
    ((ASSEMBLED_ACTIVE == 1)) || exit 0
    mapfile -t items <"$suites_file"
    mapfile -t plugins < <(extract_plugin_names ${items[@]+"${items[@]}"})
    ((${#plugins[@]} > 0)) || exit 0
    args=()
    for p in "${plugins[@]}"; do
      args+=(--plugin "$p")
    done
    exec bash "$SCRIPT_DIR/assemble-plugins.sh" "${args[@]}" --root "$REPO_ROOT"
    ;;
  --from-args)
    ((ASSEMBLED_ACTIVE == 1)) || exit 0
    mapfile -t plugins < <(extract_plugin_names "$@")
    ((${#plugins[@]} > 0)) || exit 0
    args=()
    for p in "${plugins[@]}"; do
      args+=(--plugin "$p")
    done
    exec bash "$SCRIPT_DIR/assemble-plugins.sh" "${args[@]}" --root "$REPO_ROOT"
    ;;
  --from-words)
    ((ASSEMBLED_ACTIVE == 1)) || exit 0
    read -r -a words <<<"${1:-}"
    ((${#words[@]} > 0)) || exit 0
    mapfile -t plugins < <(extract_plugin_names "${words[@]}")
    ((${#plugins[@]} > 0)) || exit 0
    args=()
    for p in "${plugins[@]}"; do
      args+=(--plugin "$p")
    done
    exec bash "$SCRIPT_DIR/assemble-plugins.sh" "${args[@]}" --root "$REPO_ROOT"
    ;;
  *)
    usage
    ;;
esac
