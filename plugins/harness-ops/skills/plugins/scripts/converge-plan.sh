#!/usr/bin/env bash
# Exit codes:
#   0  plan emitted (an empty plan is success)
#   1  a marketplace run could not be resolved (fleet-state.sh exit 1, or an error
#      block in the report)
#   2  usage error, jq missing, or an unusable report

set -uo pipefail

unset GIT_DIR GIT_WORK_TREE

script_src="${BASH_SOURCE[0]}"
case "$script_src" in
  */*) script_src_dir="${script_src%/*}" ;;
  *) script_src_dir="." ;;
esac

JQ_CAPTURE="$script_src_dir/jq-capture.sh"
if [[ -f "$JQ_CAPTURE" ]]; then
  # shellcheck source=jq-capture.sh
  builtin source "$JQ_CAPTURE"
else
  echo "ERROR: jq-capture.sh not found at $JQ_CAPTURE" >&2
  exit 2
fi

usage() {
  local text
  IFS= read -r -d '' text <<'EOF' || true
converge-plan.sh: read-only converge plan, one row per lagging (projectPath, id), as JSON.

Usage:
  converge-plan.sh [--marketplace <name>]
  converge-plan.sh --from <report.json> [--marketplace <name>]

Runs fleet-state.sh unless --from names a saved single-marketplace report.
Classes: actionable, worktree, blocked-absent, blocked-home, blocked-catalog.

Exit: 0 plan emitted; 1 marketplace could not be resolved; 2 usage error, jq
missing, or an unusable report.

The output shape is in context/script-contracts.md, and the rules behind a row are in
context/converge-rules.md.
EOF
  printf '%s\n' "$text"
}

TARGET=""
FROM_REPORT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --marketplace)
      TARGET="${2:-}"
      if [[ -z "$TARGET" ]]; then
        echo "ERROR: --marketplace requires a name" >&2
        exit 2
      fi
      shift 2
      ;;
    --from)
      FROM_REPORT="${2:-}"
      if [[ -z "$FROM_REPORT" ]]; then
        echo "ERROR: --from requires a report path" >&2
        exit 2
      fi
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1 (see --help)" >&2
      exit 2
      ;;
  esac
done

if ! command -v jq >/dev/null 2>&1; then
  echo "ERROR: jq required (install with: winget install jqlang.jq | apt install jq | brew install jq)" >&2
  exit 2
fi

report=""
if [[ -n "$FROM_REPORT" ]]; then
  if [[ ! -f "$FROM_REPORT" ]]; then
    echo "ERROR: --from report not found: $FROM_REPORT" >&2
    exit 2
  fi
  report=$(<"$FROM_REPORT")
else
  fs_args=()
  [[ -n "$TARGET" ]] && fs_args+=(--marketplace "$TARGET")
  fs_rc=0
  report=$("$script_src_dir/fleet-state.sh" ${fs_args[@]+"${fs_args[@]}"}) || fs_rc=$?
  if ((fs_rc != 0)); then
    echo "ERROR: fleet-state.sh failed (exit $fs_rc)" >&2
    exit $((fs_rc == 1 ? 1 : 2))
  fi
fi

shape=""
# shellcheck disable=SC2016  # a jq program: every $var is a jq variable
if ! jq_to shape -r '
      if type != "object" then "err:not a JSON object"
      elif has("marketplaces") then "err:this is an --all envelope, not a single-marketplace report"
      elif (.marketplace | type) != "object" then "err:missing field .marketplace"
      elif (.marketplace.error // null) != null then "fail:" + (.marketplace.error | tostring)
      elif (.marketplace.name | type) != "string" then "err:missing or wrong-typed field .marketplace.name"
      elif (.divergences | type) != "array" then "err:missing or wrong-typed field .divergences (expected an array)"
      elif (.catalog_versions | type) != "object" then "err:missing or wrong-typed field .catalog_versions (expected an object)"
      else "ok:" + .marketplace.name end' <<<"$report" 2>/dev/null; then
  shape="err:not valid JSON"
fi
case "$shape" in
  ok:*) ;;
  fail:*)
    echo "ERROR: marketplace could not be resolved: ${shape#fail:}" >&2
    exit 1
    ;;
  *)
    echo "ERROR: not a usable fleet-state report: ${shape#err:}" >&2
    exit 2
    ;;
esac
if [[ -n "$TARGET" && "$TARGET" != "${shape#ok:}" ]]; then
  echo "ERROR: report is for marketplace '${shape#ok:}', not '$TARGET'" >&2
  exit 2
fi

# shellcheck disable=SC2016  # a jq program: every $var is a jq variable
ROWS_PROGRAM='
  def shq: ([39] | implode) as $q | $q + gsub($q; $q + "\\" + $q + $q) + $q;
  def lagging:
    .divergences[]? | select(.versionsMatch == false) | . as $d
    | ($d.highest | version_triple) as $hi
    | select($hi != null)
    | $d.scopes[]
    | select((.version | version_triple) as $t | $t != null and $t < $hi)
    | {id: $d.id, scope, version, highest: $d.highest, class,
       projectPath: (.projectPath // null),
       worktree: (.linkedWorktree == true),
       entry: (.projectEnabledEntry // null),
       userHolds: $d.userHolds,
       siblingWorktree: any($d.scopes[]; .linkedWorktree == true)}
    | . + {needsCheck: (.scope == "project" and .userHolds and .class != "blocked-home" and .class != "blocked-absent")};
'

paths_needed=""
# shellcheck disable=SC2016  # a jq program: every $var is a jq variable
if ! jq_to paths_needed -r -L "$script_src_dir" 'include "version"; '"$ROWS_PROGRAM"'
  [lagging | select(.needsCheck) | .projectPath] | unique | .[]' <<<"$report"; then
  echo "ERROR: could not plan the report" >&2
  exit 2
fi

committed_body=""
path_json=""
while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  state='"unknown"'
  ls_rc=0
  git -C "${p//\\//}" ls-files --error-unmatch .claude/settings.json >/dev/null 2>&1 || ls_rc=$?
  if ((ls_rc == 1)); then
    state='"untracked"'
  elif ((ls_rc == 0)); then
    state='"tracked"'
  fi
  LC_ALL=C json_string_to path_json "$p"
  [[ -z "$committed_body" ]] || committed_body+=","
  committed_body+="$path_json:$state"
done <<<"$paths_needed"
committed="{$committed_body}"

# shellcheck disable=SC2016  # a jq program: every $var is a jq variable
PLAN_PROGRAM="$ROWS_PROGRAM"'
  def classify:
    . as $r
    | (if $r.scope == "project" and $r.needsCheck
       then (($committed[$r.projectPath] // "unknown") as $t
             | if $t == "untracked" then false
               elif $t == "tracked" then ($r.entry != "absent")
               else true end)
       else false end) as $committed_enable
    | ($committed_enable and $r.needsCheck and $committed[$r.projectPath] == "tracked") as $restorable
    | (if $r.worktree then (if $r.userHolds then "uninstall" else "none" end)
       elif $r.scope == "user" then "update"
       elif $r.userHolds and ($r.scope == "local" or ($committed_enable | not)) then "uninstall"
       elif $restorable and $r.siblingWorktree then "uninstall"
       else "update" end) as $strategy
    | (if $r.class == "blocked-catalog" and $strategy != "update" then "actionable" else $r.class end) as $class
    | ($r.scope == "user" or ($r.projectPath | type) != "string") as $bare
    | (if $bare then "" else "(cd " + ($r.projectPath | shq) + " && " end) as $pre
    | (if $bare then "" else ")" end) as $post
    | (($r.worktree and $r.scope == "project") or $restorable) as $restore
    | ($restorable and ($r.worktree | not)) as $restored_main
    | (if $restored_main then "removes a committed enabledPlugins entry only when .claude/settings.json has uncommitted edits"
       else "removes a committed enabledPlugins entry" end) as $entry_warning
    | def cmd($s):
        if $s == "uninstall" then $pre + (if $restore then "dirty=$(git status --porcelain -- .claude/settings.json) && " else "" end)
          + "claude plugin uninstall " + $r.id + " -s " + $r.scope + " --keep-data"
          + (if $restore then " && { [ -n \"$dirty\" ] || git restore --source=HEAD -- .claude/settings.json 2>/dev/null || true; }" else "" end) + $post
        elif $s == "update" then $pre + "claude plugin update " + $r.id + " -s " + $r.scope + $post
        else null end;
      cmd($strategy) as $cmd
    | (if $class != "actionable" then null
       elif $strategy == "update" and $committed_enable
       then {strategy: "uninstall", command: cmd("uninstall"), warning: $entry_warning}
       elif $strategy == "uninstall" and $r.class != "blocked-catalog"
       then {strategy: "update", command: cmd("update"),
             warning: (if $r.siblingWorktree then "a linked worktree holds a record of this id, and update can land on it instead" else null end)}
       else null end) as $alt
    | {id: $r.id, scope: $r.scope, version: $r.version, highest: $r.highest,
       class: $class, strategy: $strategy,
       command: (if $class == "actionable" or ($class == "worktree" and $strategy == "uninstall") then $cmd else null end),
       default: ($class == "actionable" or ($class == "worktree" and ($committed_enable | not) and $strategy == "uninstall")),
       warning: (if $strategy == "uninstall" and $committed_enable and $r.scope == "project"
                 then $entry_warning else null end),
       alternative: $alt,
       why: (if $class == "blocked-home" then "projectPath is a user home directory; its .claude/settings.json is user settings"
             elif $class == "blocked-absent" then "projectPath is not present on this machine; the cd cannot run"
             elif $class == "worktree" and $strategy == "none" then "linked worktree: update is not offered, and no uninstall would bring it current"
             elif $class == "worktree" then "linked worktree: update is not offered; uninstall clears the record"
             elif $class == "blocked-catalog" then "the catalog reads below the highest installed version; update would roll back"
             elif $restored_main and $strategy == "uninstall" then "a linked worktree holds a record of this id, so update can land on it; user scope holds the highest version, and a clean tracked .claude/settings.json is restored after the uninstall"
             elif $strategy == "uninstall" then "user scope holds the highest version and the id is not enabled in tracked project settings"
             elif $r.scope == "user" or ($r.userHolds | not) then "a project or local scope holds the highest version"
             else "the tracked project settings enable the id, and uninstall would remove it" end),
       projectPath: $r.projectPath};
  [lagging | classify] as $rows
  | {marketplace: .marketplace.name,
     counts: ({rows: ($rows | length),
               paths: ([$rows[] | select(.projectPath != null) | .projectPath] | unique | length)}
              + ([$rows[] | .class] | group_by(.) | map({key: .[0], value: length}) | from_entries
                 | {actionable: (.actionable // 0), worktree: (.worktree // 0),
                    "blocked-absent": (.["blocked-absent"] // 0),
                    "blocked-home": (.["blocked-home"] // 0),
                    "blocked-catalog": (.["blocked-catalog"] // 0)})),
     groups: ($rows | sort_by([.projectPath // "", .id, .scope]) | group_by(.projectPath)
              | map({projectPath: .[0].projectPath, rows: map(del(.projectPath))}
                    | . + {question_calls: ([.rows | to_entries[] | select(.value.command != null) | .key]
                                            | question_calls)}))}'

plan=""
if ! jq_to plan -c -L "$script_src_dir" --argjson committed "$committed" \
  'include "question-groups"; include "version"; '"$PLAN_PROGRAM" <<<"$report"; then
  echo "ERROR: could not plan the report" >&2
  exit 2
fi
printf '%s\n' "$plan"
