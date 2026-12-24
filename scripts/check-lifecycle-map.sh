#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2

MAP="$REPO_ROOT/docs/conventions/lifecycle-map/README.md"
MARKETPLACE="$REPO_ROOT/.claude-plugin/marketplace.json"
WORKFLOWS_DIR="$REPO_ROOT/.github/workflows"

usage() {
  printf 'usage: %s [--check] [--map FILE] [--marketplace FILE] [--workflows-dir DIR]\n' "${0##*/}" >&2
  exit 2
}

while (($# > 0)); do
  case "$1" in
    --check) shift ;;
    --map)
      (($# >= 2)) || usage
      MAP="$2"
      shift 2
      ;;
    --marketplace)
      (($# >= 2)) || usage
      MARKETPLACE="$2"
      shift 2
      ;;
    --workflows-dir)
      (($# >= 2)) || usage
      WORKFLOWS_DIR="$2"
      shift 2
      ;;
    *) usage ;;
  esac
done

if ! command -v jq >/dev/null 2>&1; then
  echo "check-lifecycle-map: jq is required but not installed" >&2
  exit 2
fi

if [[ ! -f "$MAP" || ! -r "$MAP" ]]; then
  echo "check-lifecycle-map: map file not found or unreadable: $MAP" >&2
  exit 2
fi
if [[ ! -f "$MARKETPLACE" || ! -r "$MARKETPLACE" ]]; then
  echo "check-lifecycle-map: marketplace file not found or unreadable: $MARKETPLACE" >&2
  exit 2
fi
if [[ ! -d "$WORKFLOWS_DIR" ]]; then
  echo "check-lifecycle-map: workflows directory not found: $WORKFLOWS_DIR" >&2
  exit 2
fi

if ! mp_plugins="$(jq -er '.plugins | if type == "array" then .[].name else error("plugins is not an array") end' "$MARKETPLACE" 2>/dev/null | tr -d '\r')"; then
  echo "check-lifecycle-map: failed to read plugin names from $MARKETPLACE" >&2
  exit 2
fi

disk_workflows=""
shopt -s nullglob
for wf in "$WORKFLOWS_DIR"/*.yml "$WORKFLOWS_DIR"/*.yaml; do
  [[ -f "$wf" ]] || continue
  disk_workflows+="${wf##*/}"$'\n'
done
shopt -u nullglob

parsed="$(
  awk -f "$SCRIPT_DIR/lib/lifecycle-map-rows.awk" "$MAP"
)" || {
  echo "check-lifecycle-map: failed to parse $MAP" >&2
  exit 2
}

TAB=$'\t'
parse_errors=""
declare -A wf_task_lines=()
declare -A wf_placed=()
declare -A wf_step_rows=()
declare -A wf_refs=()
declare -A plugin_lines=()
declare -A plugin_counts=()
declare -A mp_set=()
declare -A disk_wf_set=()

while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  mp_set["$p"]=1
done <<<"$mp_plugins"

while IFS= read -r w; do
  [[ -n "$w" ]] || continue
  disk_wf_set["$w"]=1
done <<<"$disk_workflows"

errors=0
report() {
  echo "$1" >&2
  errors=$((errors + 1))
}

while IFS="$TAB" read -r kind a b c; do
  [[ -n "$kind" ]] || continue
  case "$kind" in
    ERR)
      parse_errors+="$a"$'\n'
      ;;
    WF_TASK)
      wf_placed["$a"]=1
      wf_refs["$a"]="${wf_refs[$a]:-${b}}"
      if [[ -n "${wf_task_lines[$a]:-}" ]]; then
        report "DUPLICATE WORKFLOW: '$a' is listed in Task cells at lines ${wf_task_lines[$a]} and $b of $MAP"
      fi
      wf_task_lines["$a"]="${wf_task_lines[$a]:+${wf_task_lines[$a]}, }$b"
      ;;
    WF_STEP)
      wf_placed["$a"]=1
      wf_refs["$a"]="${wf_refs[$a]:-${b}}"
      key="${a}${TAB}${c}"
      if [[ -n "${wf_step_rows[$key]:-}" ]]; then
        report "DUPLICATE WORKFLOW ROW: '$a' task '$c' is listed at lines ${wf_step_rows[$key]} and $b of $MAP"
      else
        wf_step_rows["$key"]="$b"
      fi
      ;;
    WF_REF)
      wf_refs["$a"]="${wf_refs[$a]:-${b}}"
      ;;
    PLUGIN)
      plugin_counts["$a"]=$((${plugin_counts[$a]:-0} + 1))
      plugin_lines["$a"]="${plugin_lines[$a]:+${plugin_lines[$a]}, }line $b (On the map)"
      ;;
    PLUGIN_NOT_AUTO)
      plugin_counts["$a"]=$((${plugin_counts[$a]:-0} + 1))
      plugin_lines["$a"]="${plugin_lines[$a]:+${plugin_lines[$a]}, }line $b (Not an automated task)"
      ;;
    *) ;;
  esac
done <<<"$parsed"

if [[ -n "$parse_errors" ]]; then
  echo "check-lifecycle-map: $MAP is missing required structure:" >&2
  while IFS= read -r msg; do
    [[ -n "$msg" ]] || continue
    echo "  $msg" >&2
  done <<<"$parse_errors"
  exit 2
fi

unplaced=()
while IFS= read -r w; do
  [[ -n "$w" && -z "${wf_placed[$w]:-}" ]] && unplaced+=("$w")
done < <(printf '%s' "$disk_workflows" | LC_ALL=C sort)

absent=()
while IFS= read -r w; do
  [[ -n "$w" && -z "${disk_wf_set[$w]:-}" ]] && absent+=("$w")
done < <(printf '%s\n' "${!wf_refs[@]}" | LC_ALL=C sort)

declare -A synced_set=()
if ((${#unplaced[@]} + ${#absent[@]} > 0)); then
  if ! synced_paths="$(bash "$SCRIPT_DIR/list-standards-synced-paths.sh")"; then
    echo "check-lifecycle-map: cannot tell whether the standards sync delivers these workflows: ${unplaced[*]} ${absent[*]}" >&2
    exit 2
  fi
  while IFS= read -r path; do
    [[ "$path" == .github/workflows/* ]] && synced_set["${path##*/}"]=1
  done <<<"$synced_paths"
fi

synced_hint="If the standards sync delivers it, the standards checkout is out of date: update it, or set STANDARDS_DIR to a current one"
for w in "${unplaced[@]}"; do
  if [[ -n "${synced_set[$w]:-}" ]]; then
    echo "::notice::UNPLACED SYNCED WORKFLOW: the standards sync delivers '$w' and no task row of $MAP places it. Add a row to the table of the stage it runs in, with \`$w\` in the Task cell"
    continue
  fi
  report "MISSING WORKFLOW: '$w' exists in $WORKFLOWS_DIR but is not placed in any task row of $MAP. Add a row to the table of the stage it runs in, with \`$w\` in the Task cell; naming it in another row's 'own run after' does not place it. $synced_hint"
done

for w in "${absent[@]}"; do
  if [[ -n "${synced_set[$w]:-}" ]]; then
    echo "::notice::ROW AHEAD OF ITS WORKFLOW: $MAP line ${wf_refs[$w]} names '$w', which the standards sync has yet to deliver. Merge the open standards sync pull request"
    continue
  fi
  report "STALE WORKFLOW: '$w' is referenced in $MAP (line ${wf_refs[$w]}) but does not exist in $WORKFLOWS_DIR. Delete each row and reference that names it, or correct the name if the file was renamed. $synced_hint"
done

while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  cnt="${plugin_counts[$p]:-0}"
  if ((cnt == 0)); then
    report "MISSING PLUGIN: '$p' is in $MARKETPLACE but is not listed under ## Plugins in $MAP"
  elif ((cnt > 1)); then
    report "DUPLICATE PLUGIN: '$p' is listed $cnt times under ## Plugins in $MAP (${plugin_lines[$p]})"
  fi
done < <(printf '%s\n' "$mp_plugins" | LC_ALL=C sort -u)

for p in $(printf '%s\n' "${!plugin_counts[@]}" | LC_ALL=C sort); do
  [[ -n "$p" ]] || continue
  if [[ -z "${mp_set[$p]:-}" ]]; then
    report "STALE PLUGIN: '$p' is listed under ## Plugins in $MAP (${plugin_lines[$p]}) but is not in $MARKETPLACE"
  fi
done

if ((errors > 0)); then
  echo "check-lifecycle-map: $errors parity defect(s) in $MAP" >&2
  exit 1
fi

wf_count="$(printf '%s' "$disk_workflows" | grep -c . || true)"
mp_count="$(printf '%s\n' "$mp_plugins" | LC_ALL=C sort -u | grep -c . || true)"
echo "check-lifecycle-map: $MAP places $((wf_count - ${#unplaced[@]})) of $wf_count workflow(s) and all $mp_count plugin(s)"
exit 0
