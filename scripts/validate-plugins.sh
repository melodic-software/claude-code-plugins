#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)" || exit 1
cd "${CHECK_DATA_ROOT:-$SCRIPT_DIR/..}" || exit 1
foreign=0
[[ "$(pwd -P)" == "$(cd "$SCRIPT_DIR/.." && pwd -P)" ]] || foreign=1

runs_checked_code() {
  ((foreign)) || return 0
  echo "SKIP $1 (runs code from the checked tree)"
  return 1
}

usage() {
  echo "usage: validate-plugins.sh [--only \"<plugin> ...\"]" >&2
  exit 2
}

limited=0
only=()
case "${1:-}" in
  '') ;;
  --only)
    [[ $# -eq 2 ]] || usage
    limited=1
    for name in $2; do
      if [[ ! "$name" =~ ^[A-Za-z0-9._-]+$ || ! -d "plugins/$name" ]]; then
        echo "error: '$name' is not a plugin under plugins/" >&2
        exit 2
      fi
      only+=("plugins/$name/")
    done
    ;;
  *) usage ;;
esac

if ! command -v node >/dev/null 2>&1; then
  echo "error: node not on PATH" >&2
  exit 2
fi
if ((foreign)) && [[ -n "${CHECK_SKIP_CONTRACTS-}" ]]; then
  echo "SKIP contract-validator ($CHECK_SKIP_CONTRACTS)"
else
  contracts=$(node "$SCRIPT_DIR/validate-plugin-contracts.mjs" 2>&1) || {
    printf '%s\n' "$contracts"
    exit 1
  }
  printf '%s\n' "$contracts"
  if grep -q '^warning: ' <<<"$contracts"; then
    echo "error: the plugin contract validator printed a warning; the tree must draw none" >&2
    exit 1
  fi
fi
bash "$SCRIPT_DIR/check-publisher-token-alignment.sh" || exit 1
MOD_POLICY="$SCRIPT_DIR/plugin-mod-gate/mod-policy.json"
mod_plugins="$(node "$SCRIPT_DIR/plugin-mod-gate/check-mod-declarations.mjs" plugins "$MOD_POLICY")" || exit 1
node "$SCRIPT_DIR/generate-marketplace.mjs" --check || exit 1
node "$SCRIPT_DIR/generate-catalog.mjs" --check || exit 1
if { cmp -s "$SCRIPT_DIR/cheatsheet-config.mjs" scripts/cheatsheet-config.mjs &&
  cmp -s "$SCRIPT_DIR/generate-cheatsheet.mjs" scripts/generate-cheatsheet.mjs; } ||
  runs_checked_code "cheatsheet drift"; then
  node "$SCRIPT_DIR/generate-cheatsheet.mjs" --check --root . || exit 1
fi

if ! command -v claude >/dev/null 2>&1; then
  echo "error: claude CLI not on PATH (npm install -g @anthropic-ai/claude-code)" >&2
  exit 2
fi

render_validate() {
  local dir="$1"
  shift
  local errfile json status rendered
  errfile="$(mktemp)"
  json="$(claude plugin validate --json "$@" "$dir" 2>"$errfile")"
  status=$?
  local rel_dir="$dir" name="" gate_rc=0
  if [[ -n "${ASSEMBLED_ROOT:-}" && "$rel_dir" == "$ASSEMBLED_ROOT/"* ]]; then
    rel_dir="${rel_dir#"$ASSEMBLED_ROOT/"}"
  fi
  if [[ "$rel_dir" == plugins/*/ ]]; then
    name="${rel_dir#plugins/}"
    name="${name%/}"
    printf '%s' "$json" | node "$SCRIPT_DIR/plugin-mod-gate/check-mod-capabilities.mjs" \
      "$name" "$dir" "$MOD_POLICY" || gate_rc=1
  fi
  if rendered="$(printf '%s' "$json" | node "$SCRIPT_DIR/plugin-validate-report.mjs")"; then
    printf '%s\n' "$rendered"
    if [[ -n "$name" ]]; then
      local exempt_rc=0
      printf '%s' "$json" | node "$SCRIPT_DIR/plugin-validate-exempt.mjs" "$name" \
        "$SCRIPT_DIR/plugin-validate-exemptions.json" || exempt_rc=$?
      case "$exempt_rc" in
        0) status=0 ;;
        1) status=1 ;;
        *) ;;
      esac
    fi
    if [[ "$status" -ne 0 ]]; then
      cat "$errfile" >&2
    fi
  else
    echo "claude plugin validate --json did not return a report for $dir; falling back to text" >&2
    cat "$errfile" >&2
    claude plugin validate "$@" "$dir"
    status=$?
  fi
  rm -f "$errfile"
  ((gate_rc == 0)) || return 1
  return "$status"
}

validate_one() {
  echo "=== validate ${1%/} ==="
  render_validate "$1" --strict
}

failed=0
buf="$(mktemp -d)" || exit 2
trap 'rm -rf "$buf"' EXIT
pids=()
spawn() {
  local n=${#pids[@]}
  "$@" >"$buf/$n.out" 2>"$buf/$n.err" &
  pids[n]=$!
}
collect() {
  wait "${pids[$1]}" || failed=1
  cat "$buf/$1.out"
  cat "$buf/$1.err" >&2
}

width="$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)"
[[ "$width" =~ ^[1-9][0-9]{0,8}$ ]] || width=1
budget="${CHECK_AFFECTED_JOBS:-$width}"
[[ "$budget" =~ ^[1-9][0-9]{0,8}$ ]] || budget=1
((width <= budget)) || width=$budget

ASSEMBLED_ROOT=""
if ((! foreign)) && [[ -f "$SCRIPT_DIR/ensure-assembled-plugins.sh" ]] &&
  bash "$SCRIPT_DIR/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
  unset PLUGIN_TEST_ASSEMBLED_ROOT
  bash "$SCRIPT_DIR/ensure-assembled-plugins.sh" --all >/dev/null || exit 2
  ASSEMBLED_ROOT="$(bash "$SCRIPT_DIR/ensure-assembled-plugins.sh" --print-root)"
  export PLUGIN_TEST_ASSEMBLED_ROOT="$PWD/$ASSEMBLED_ROOT"
else
  unset PLUGIN_TEST_ASSEMBLED_ROOT
fi

mods=""
if runs_checked_code "claude plugin test (mods)"; then
  if ((width == 1)); then
    mods=serial
  else
    mod_jobs="${MOD_TEST_JOBS:-2}"
    [[ "$mod_jobs" =~ ^[1-9][0-9]{0,8}$ ]] || mod_jobs=2
    ((mod_jobs < width)) || mod_jobs=$((width - 1))
    width=$((width - mod_jobs))
    mods=${#pids[@]}
    spawn env MOD_TEST_JOBS="$mod_jobs" bash "$SCRIPT_DIR/test-plugin-mods.sh"
  fi
fi

add_mods_that_shared_sources_can_change() {
  local name
  while IFS= read -r name; do
    [[ -z "$name" || " ${only[*]-} " == *" plugins/$name/ "* ]] || only+=("plugins/$name/")
  done <<<"$mod_plugins"
}

dirs=(plugins/*/)
if ((limited)); then
  ((foreign)) || add_mods_that_shared_sources_can_change
  dirs=(${only[@]+"${only[@]}"})
  echo "Per-plugin pass limited to ${#only[@]} plugin(s): ${only[*]:-none}"
fi
next=${#pids[@]}
for dir in ${dirs[@]+"${dirs[@]}"}; do
  [[ -d "$dir" ]] || continue
  target_dir="$dir"
  if [[ -n "$ASSEMBLED_ROOT" && -d "$ASSEMBLED_ROOT/$dir" ]]; then
    target_dir="$ASSEMBLED_ROOT/$dir"
  fi
  while ((${#pids[@]} - next >= width)); do
    collect $((next++))
  done
  spawn validate_one "$target_dir"
done
while ((next < ${#pids[@]})); do
  collect $((next++))
done

echo "=== validate --strict (catalog manifest) ==="
render_validate . --strict || failed=1

if [[ "$mods" == serial ]]; then
  MOD_TEST_JOBS=1 bash "$SCRIPT_DIR/test-plugin-mods.sh" || failed=1
elif [[ -n "$mods" ]]; then
  collect "$mods"
fi

if [[ $failed -ne 0 ]]; then
  echo "Plugin validation failed." >&2
  exit 1
fi
echo "All plugin manifests and the catalog validated."
