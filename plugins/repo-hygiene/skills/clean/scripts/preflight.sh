#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/clean-common.sh
source "$SCRIPT_DIR/lib/clean-common.sh"
# clean-common.sh re-sources this; preflight reads CLEAN_FIND_EXCLUDE_GIT directly.
# shellcheck source=lib/cleanup-paths.sh
source "$SCRIPT_DIR/lib/cleanup-paths.sh"

RECENT_BUILD_MINUTES=10

usage() {
  cat <<'EOF'
preflight.sh — emit runtime-safety facts for the clean deletion tiers.

Usage:
  preflight.sh [ROOT...]
  preflight.sh --help

RECENT_BUILD scans each ROOT; with none, the invoking repository. RUNTIME_PROCS keeps only
processes under a ROOT (via /proc); RUNTIME_PROCS_UNATTRIBUTED counts the rest. Without
/proc, RUNTIME_PROCS and IDE_OPEN are machine-wide and marked (unscoped). The invoking process
chain is never listed.

Exit: always 0.
EOF
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  *) ;;
esac

if (($# > 0)); then
  ROOTS=("$@")
else
  REPO_ROOT="$(clean_repo_root)"
  ROOTS=("${REPO_ROOT:-$(pwd)}")
fi

RUNTIME_PROCS=""
UNATTRIBUTED="n/a (unscoped)"
RESOLVED_ROOTS=()
ESCAPED_ROOTS=()
for r in "${ROOTS[@]}"; do
  abs="$(cd "$r" 2>/dev/null && pwd -P)" || continue
  RESOLVED_ROOTS+=("${abs%/}")
  ESCAPED_ROOTS+=("$(printf '%s' "${abs%/}" | sed 's/[][\\.*^$+?(){}|/]/\\&/g')")
done

owner_root() {
  local text="$1" best="" i r
  for i in "${!RESOLVED_ROOTS[@]}"; do
    r="${RESOLVED_ROOTS[$i]}"
    ((${#r} > ${#best})) || continue
    [[ "$text" =~ (^|[^[:alnum:]_./-])${ESCAPED_ROOTS[$i]}(/|[^[:alnum:]_./-]|$) ]] && best="$r"
  done
  printf '%s' "$best"
}

if command -v pgrep >/dev/null 2>&1 && [[ -d /proc/$$ ]]; then
  skip=" $$ "
  p=$$
  while [[ "$p" =~ ^[0-9]+$ ]] && ((p > 1)); do
    skip+="$p "
    p="$(awk '{print $4}' "/proc/$p/stat" 2>/dev/null)"
  done
  scoped=""
  count=0
  unattributed=0
  while read -r pid _; do
    [[ "$pid" =~ ^[0-9]+$ && "$skip" != *" $pid "* ]] || continue
    cwd="$(readlink "/proc/$pid/cwd" 2>/dev/null)"
    cmd="$(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null)"
    cmd="${cmd% }"
    [[ -n "$cmd" ]] || continue
    root="$(owner_root "$cwd ")"
    abs_cmd=""
    read -ra toks <<<"$cmd"
    for tok in "${toks[@]}"; do
      [[ "$tok" != /* && "$tok" == */* && -n "$cwd" ]] && tok="$cwd/$tok"
      abs_cmd+="$tok "
    done
    cmd_root="$(owner_root "$abs_cmd")"
    ((${#cmd_root} > ${#root})) && root="$cmd_root"
    if [[ -n "$root" ]]; then
      count=$((count + 1))
      ((count > 5)) || scoped+="$pid $cmd [repo: $root]"$'\n'
    else
      unattributed=$((unattributed + 1))
    fi
  done < <(pgrep -af 'dotnet|aspire|node.*mcp-server' 2>/dev/null)
  RUNTIME_PROCS="${scoped%$'\n'}"
  UNATTRIBUTED="$unattributed match(es) outside the scanned repositories"
elif command -v pgrep >/dev/null 2>&1; then
  RUNTIME_PROCS="$(pgrep -af 'dotnet|aspire|node.*mcp-server' 2>/dev/null | head -5 || true)"
  [[ -z "$RUNTIME_PROCS" ]] || RUNTIME_PROCS+=" (unscoped)"
elif command -v tasklist >/dev/null 2>&1; then
  RUNTIME_PROCS="$(tasklist 2>/dev/null | grep -iE '^(dotnet|aspire|node|devenv|rider64?|fleet)\.exe' | head -5 || true)"
  [[ -z "$RUNTIME_PROCS" ]] || RUNTIME_PROCS+=" (unscoped)"
fi

RECENT_BUILD="$(find "${ROOTS[@]}" -path "${CLEAN_FIND_EXCLUDE_GIT%/*}" -prune -o \
  -name project.assets.json -mmin "-${RECENT_BUILD_MINUTES}" -print 2>/dev/null | head -3 | tr '\n' '; ')"

IDE_OPEN=""
if command -v tasklist >/dev/null 2>&1; then
  IDE_OPEN="$(tasklist 2>/dev/null | grep -iE '^(devenv|rider64?|fleet|webstorm|pycharm)\.exe' | head -5 || true)"
  [[ -z "$IDE_OPEN" ]] || IDE_OPEN+=" (unscoped)"
fi

printf 'RUNTIME_PROCS: %s\n' "${RUNTIME_PROCS:-empty}"
printf 'RECENT_BUILD: %s\n' "${RECENT_BUILD:-empty}"
printf 'IDE_OPEN: %s\n' "${IDE_OPEN:-empty}"
printf 'RUNTIME_PROCS_UNATTRIBUTED: %s\n' "$UNATTRIBUTED"
exit 0
