#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TEST_OUT_DIR=".dist/test-root"
LOCK_DIR="$REPO_ROOT/.dist/.assemble-lock"

# shellcheck source=lib/plugin-bundle-manifests.sh
. "$SCRIPT_DIR/lib/plugin-bundle-manifests.sh"

ASSEMBLED_ACTIVE=0
resolve_assembled_mode() {
  local mode="${USE_ASSEMBLED_PLUGINS:-auto}"
  case "$mode" in
    1 | true | yes) ASSEMBLED_ACTIVE=1 ;;
    0 | false | no) ASSEMBLED_ACTIVE=0 ;;
    auto | "")
      plugin_bundle_manifests::check_active "$REPO_ROOT"
      ASSEMBLED_ACTIVE=$PLUGIN_BUNDLE_MANIFESTS_ACTIVE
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

link_repo_root_siblings() {
  local real_root test_root path entry
  real_root="$(cd "$REPO_ROOT" && pwd -P)"
  test_root="$real_root/$TEST_OUT_DIR"
  mkdir -p "$test_root"
  for path in "$real_root"/* "$real_root"/.[!.]* "$real_root"/..?*; do
    [[ -e "$path" || -L "$path" ]] || continue
    entry="${path##*/}"
    case "$entry" in
      .git | .dist | plugins | .ruff_cache) continue ;;
      *) ;;
    esac
    if [[ -L "$test_root/$entry" ]]; then
      [[ "$(readlink "$test_root/$entry" 2>/dev/null || true)" == "$real_root/$entry" ]] && continue
      local tmp_link="$test_root/.link-${entry}.$$"
      rm -f "$tmp_link"
      if MSYS=winsymlinks:nativestrict ln -s "$real_root/$entry" "$tmp_link" 2>/dev/null && mv -Tf "$tmp_link" "$test_root/$entry" 2>/dev/null; then
        continue
      fi
      rm -f "$tmp_link" "$test_root/$entry"
    elif [[ -e "$test_root/$entry" ]]; then
      continue
    fi
    if ! MSYS=winsymlinks:nativestrict ln -s "$real_root/$entry" "$test_root/$entry" 2>/dev/null; then
      cp -R "$real_root/$entry" "$test_root/$entry"
    fi
  done
}

assemble_while_locked() {
  if [[ -n "${PLUGIN_TEST_ASSEMBLED_ROOT:-}" && -f "$REPO_ROOT/$TEST_OUT_DIR/.assembled-all" ]]; then
    return 0
  fi
  if [[ -f "$SCRIPT_DIR/prepare-shared-files.sh" ]]; then
    node "$SCRIPT_DIR/plugin-bundles/cli.ts" "$@" --out-dir "$TEST_OUT_DIR" --root "$REPO_ROOT"
  else
    bash "$SCRIPT_DIR/assemble-plugins.sh" "$@" --out-dir "$TEST_OUT_DIR" --root "$REPO_ROOT"
  fi
  link_repo_root_siblings
  if [[ "${1:-}" == "--all" ]]; then
    local tmp_marker="$REPO_ROOT/$TEST_OUT_DIR/.assembled-all.tmp.$$"
    printf '%s\n' "$$" >"$tmp_marker"
    mv -f "$tmp_marker" "$REPO_ROOT/$TEST_OUT_DIR/.assembled-all"
  fi
}

assemble_selected() {
  local real_root lock_file waited=0
  real_root="$(cd "$REPO_ROOT" && pwd -P)"
  mkdir -p "$real_root/.dist"
  if command -v flock >/dev/null 2>&1; then
    lock_file="$real_root/.dist/.assemble.lock"
    (
      flock -x 9
      assemble_while_locked "$@"
    ) 9>"$lock_file"
    return $?
  fi
  while ! mkdir "$LOCK_DIR" 2>/dev/null; do
    sleep 0.05
    waited=$((waited + 1))
    if ((waited >= 600)); then
      rm -rf "$LOCK_DIR"
      waited=0
    fi
  done
  trap 'rmdir "$LOCK_DIR" 2>/dev/null || true' EXIT
  assemble_while_locked "$@"
  rmdir "$LOCK_DIR" 2>/dev/null || true
  trap - EXIT
}

usage() {
  echo "usage: ensure-assembled-plugins.sh (--should-use | --print-root | --resolve PATH | --all | --from-suites FILE | --from-args [PATH ...] | --from-words STRING)" >&2
  exit 2
}

mode="${1:-}"
[[ -n "$mode" ]] || usage
shift
resolve_assembled_mode

if [[ "$mode" != --should-use && "$mode" != --print-root && -f "$SCRIPT_DIR/prepare-shared-files.sh" ]]; then
  sh "$SCRIPT_DIR/prepare-shared-files.sh"
fi
case "$mode" in
  --should-use)
    ((ASSEMBLED_ACTIVE == 1))
    exit $?
    ;;
  --print-root)
    printf '%s\n' "$TEST_OUT_DIR"
    exit 0
    ;;
  --resolve)
    target="${1:-}"
    [[ -n "$target" ]] || usage
    rel="$target"
    if [[ "$rel" == "$REPO_ROOT/"* ]]; then
      rel="${rel#"$REPO_ROOT/"}"
    fi
    if ((ASSEMBLED_ACTIVE == 1)) && [[ "$rel" == plugins/*/* ]]; then
      rest="${rel#plugins/}"
      plugin="${rest%%/*}"
      if [[ -n "$plugin" && -d "$REPO_ROOT/plugins/$plugin" ]]; then
        if [[ -z "${PLUGIN_TEST_ASSEMBLED_ROOT:-}" || ! -e "$REPO_ROOT/$TEST_OUT_DIR/$rel" ]]; then
          assemble_selected --plugin "$plugin" >/dev/null
        fi
        printf '%s/%s/%s\n' "$REPO_ROOT" "$TEST_OUT_DIR" "$rel"
        exit 0
      fi
    fi
    if [[ "$rel" == /* ]]; then
      printf '%s\n' "$target"
    else
      printf '%s/%s\n' "$REPO_ROOT" "$rel"
    fi
    exit 0
    ;;
  --all)
    ((ASSEMBLED_ACTIVE == 1)) || exit 0
    assemble_selected --all
    ;;
  --from-suites)
    suites_file="${1:-}"
    [[ -n "$suites_file" && -f "$suites_file" ]] || usage
    ((ASSEMBLED_ACTIVE == 1)) || exit 0
    mapfile -t items <"$suites_file"
    mapfile -t plugins < <(extract_plugin_names ${items[@]+"${items[@]}"})
    ((${#plugins[@]} > 0)) || exit 0
    assemble_selected --all
    ;;
  --from-args)
    ((ASSEMBLED_ACTIVE == 1)) || exit 0
    mapfile -t plugins < <(extract_plugin_names "$@")
    ((${#plugins[@]} > 0)) || exit 0
    assemble_selected --all
    ;;
  --from-words)
    ((ASSEMBLED_ACTIVE == 1)) || exit 0
    read -r -a words <<<"${1:-}"
    ((${#words[@]} > 0)) || exit 0
    mapfile -t plugins < <(extract_plugin_names "${words[@]}")
    ((${#plugins[@]} > 0)) || exit 0
    assemble_selected --all
    ;;
  *)
    usage
    ;;
esac
