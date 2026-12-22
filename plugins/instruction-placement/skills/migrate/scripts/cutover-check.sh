#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLAN_MIGRATION="$SCRIPT_DIR/plan-migration.sh"
SOURCES_MD="$SCRIPT_DIR/../reference/sources.md"

FLAG_NAME="tengu_agents_md_mod"
FETCH_DOCS="${SCRIPT_DIR%/*/*/*}/scripts/fetch-docs.sh"
ENV_VARS_SLUG="env-vars"
ENV_VARS_HEADING="## Features that need feature-flag fetching"
ENV_VARS_TAIL_MARKER="First session after an install or upgrade"

BUNDLE_WINDOW=2000

BUNDLE=""
ENV_VARS_FILE=""
CLAUDE_BIN="claude"
EFFORT=""
EFFORT_ARGS=()
CLI_VERSION=""
CANARY_HOME_ROOT=""
CANARY_ALT_ROOT=""
# shellcheck disable=SC2016 # $1 is expanded by the `bash -c` that runs this, not here
ACTION_FETCH='gh api -H "Accept: application/vnd.github.raw" "repos/anthropics/claude-code-action/contents/base-action/action.yml?ref=$1"'
SKIP_CANARY=0
SKIP_WRITE_PROBE=0
REPOS=()

usage() {
  cat <<'EOF'
cutover-check.sh — may the `@AGENTS.md` CLAUDE.md shims come out yet?

Usage: cutover-check.sh --repo <dir> [--repo <dir> ...] [options]

  --repo <dir>              a repository to check; repeatable, at least one
                            required. There is no current-directory default: a
                            cutover is a fleet decision, not a cwd accident
  --bundle <path>           the Claude Code bundle to read the flag's code
                            default from (default: `claude` on PATH)
  --env-vars-file <path>    read the env-vars page from this file instead of
                            fetching it
  --sources <path>          the pointer records (decision, pointer, as-of
                            date, recheck trigger) to compare against
                            (default: ../reference/sources.md)
  --claude-bin <path>       the CLI the condition-3 canary runs (default: claude)
  --effort <level>          reasoning effort passed to claude -p
                            (low|medium|high|xhigh|max); defaults to low when
                            CLAUDE_CODE_EFFORT_LEVEL is unset
  --canary-home-root <dir>  where the home-cwd canary makes its scratch
                            directory (default: $HOME/.cache)
  --canary-alt-root <dir>   where the second-path canary makes its scratch
                            directory (default: D:/scratch where a D: drive
                            exists, else $TMPDIR)
  --action-fetch <command>  how a claude-code-action pin missing from the release
                            map is resolved: a shell command run with the pinned
                            ref as $1 that prints base-action/action.yml at that
                            ref (default: gh api on anthropics/claude-code-action)
  --skip-canary             run no canary: condition 3 and the nested write
                            probe both report [UNREACH]
  --skip-write-probe        skip only the nested write probe, which reports
                            [UNREACH]; for a repository with no nested AGENTS.md
  --help                    this message

Each graded condition prints [MET], [UNMET] or [UNREACH] with its evidence.
[UNREACH] is never a pass: a probe that could not measure is not a condition
that holds.

The nested write probe is reported, not graded: [LOADS], [NO-LOAD] or
[UNREACH], read by shim-droppable.md condition G. It never changes the exit
status.

Exit: 0 every graded condition [MET], 1 any other verdict, 2 usage or an
unparsable record in sources.md.
EOF
}

need_arg() {
  [[ $2 -ge 2 ]] || {
    echo "cutover-check: $1 needs a value" >&2
    exit 2
  }
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --repo)
      need_arg "$1" $#
      REPOS+=("$2")
      shift 2
      ;;
    --bundle)
      need_arg "$1" $#
      BUNDLE="$2"
      shift 2
      ;;
    --env-vars-file)
      need_arg "$1" $#
      ENV_VARS_FILE="$2"
      shift 2
      ;;
    --sources)
      need_arg "$1" $#
      SOURCES_MD="$2"
      shift 2
      ;;
    --claude-bin)
      need_arg "$1" $#
      CLAUDE_BIN="$2"
      shift 2
      ;;
    --effort)
      need_arg "$1" $#
      case "$2" in
        low | medium | high | xhigh | max) EFFORT="$2" ;;
        *)
          echo "cutover-check: --effort must be one of: low, medium, high, xhigh, max (got: $2)" >&2
          exit 2
          ;;
      esac
      shift 2
      ;;
    --canary-home-root)
      need_arg "$1" $#
      CANARY_HOME_ROOT="$2"
      shift 2
      ;;
    --canary-alt-root)
      need_arg "$1" $#
      CANARY_ALT_ROOT="$2"
      shift 2
      ;;
    --action-fetch)
      need_arg "$1" $#
      ACTION_FETCH="$2"
      shift 2
      ;;
    --skip-canary)
      SKIP_CANARY=1
      shift
      ;;
    --skip-write-probe)
      SKIP_WRITE_PROBE=1
      shift
      ;;
    *)
      echo "cutover-check: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

# Default canary --effort low (claude-sonnet-5-6 / 2.1.354: 60/60 PASS, 0 false-misses/passes, 11.0x fewer NONE tok, 1,009ms p50;
# as of 2026-12-21, recheck on model/CLI/canary change; ../reference/sources.md): https://github.com/melodic-software/claude-code-plugins/issues/21381#issuecomment-7931196277
if [[ -n "$EFFORT" ]]; then
  EFFORT_ARGS=(--effort "$EFFORT")
  RESOLVED_EFFORT="$EFFORT"
elif [[ -n "${CLAUDE_CODE_EFFORT_LEVEL:-}" ]]; then
  RESOLVED_EFFORT="$CLAUDE_CODE_EFFORT_LEVEL"
else
  EFFORT_ARGS=(--effort low)
  RESOLVED_EFFORT="low"
fi

detect_cli_version() {
  local bin="$CLAUDE_BIN" raw="" ver=""
  if [[ "$bin" == */* && "$bin" != /* && "$bin" != [A-Za-z]:/* ]]; then
    bin="$PWD/$bin"
  fi
  if raw="$(cd / && "$bin" --version </dev/null 2>/dev/null)"; then
    raw="$(printf '%s\n' "$raw" | head -n 1 | tr -d '\r')"
    if [[ "$raw" =~ ([0-9]+\.[0-9]+\.[0-9]+([+-][A-Za-z0-9._-]+)?) ]]; then
      ver="${BASH_REMATCH[1]}"
    fi
  fi
  printf '%s' "${ver:-unknown}"
}

ensure_cli_version() {
  [[ -n "$CLI_VERSION" ]] || CLI_VERSION="$(detect_cli_version)"
}

CANARY_HOME_ROOT="${CANARY_HOME_ROOT:-${HOME:-/tmp}/.cache}"

[[ ${#REPOS[@]} -gt 0 ]] || {
  echo "cutover-check: at least one --repo is required" >&2
  exit 2
}
REPO_KEYS=()
for i in "${!REPOS[@]}"; do
  key="$(cd "${REPOS[$i]}" 2>/dev/null && git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
  REPO_KEYS+=("${key:-${REPOS[$i]}}")
done
for i in "${!REPO_KEYS[@]}"; do
  for j in "${!REPO_KEYS[@]}"; do
    ((j > i)) || continue
    [[ "${REPO_KEYS[$i]}" != "${REPO_KEYS[$j]}" ]] || {
      echo "cutover-check: ${REPOS[$i]} and ${REPOS[$j]} are the same repository" >&2
      exit 2
    }
  done
done
[[ -f "$SOURCES_MD" ]] || {
  echo "cutover-check: cannot read records: $SOURCES_MD" >&2
  exit 2
}

met() { printf '  [MET]     %s\n' "$1"; }
unmet() { printf '  [UNMET]   %s\n' "$1"; }
unreach() { printf '  [UNREACH] %s\n' "$1"; }
note() { printf '            %s\n' "$1"; }

trim() {
  local s="${1%$'\r'}"
  s="${s#"${s%%[![:space:]]*}"}"
  printf '%s' "${s%"${s##*[![:space:]]}"}"
}

normalize_text() { printf '%s' "$(trim "$1")" | tr '\t' ' '; }

section() {
  tr -d '\r' <"$SOURCES_MD" | awk -v h="$1" '$0 == h { f = 1; next } f && /^## / { exit } f'
}

require() {
  [[ -n "$2" ]] || {
    echo "cutover-check: cannot parse $1 from $SOURCES_MD" >&2
    exit 2
  }
  printf '%s' "$2"
}

CLI_FLOOR="$(require "the CLI floor" \
  "$(section '## The minimum CLI version' | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 | tr -d 'v')")"
# shellcheck disable=SC2016 # the backticks are markdown in the record, not a command substitution
CI_CANARY_RUN="$(require "the CI canary run id" \
  "$(section '## The CI canary' | grep -oE 'run `[0-9]{6,}`' | head -n 1 | tr -d 'run `')")"
CI_CANARY_ASOF="$(section '## The CI canary' | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | tail -n 1)"

ACTION_MAP="$(mktemp)"
# shellcheck disable=SC2016 # the backticks are markdown in the record's heading
section '## `claude-code-action` release to installed CLI version' |
  awk -F'|' '/^\| `v/ { gsub(/[ `]/, "", $2); gsub(/[ `]/, "", $3); gsub(/[ `]/, "", $4);
                        print $2 "\t" $3 "\t" $4 }' >"$ACTION_MAP"
[[ -s "$ACTION_MAP" ]] || {
  echo "cutover-check: cannot parse the claude-code-action release map from $SOURCES_MD" >&2
  rm -f "$ACTION_MAP"
  exit 2
}

PLAN_OUT="$(mktemp -d)"

CANARY_DIRS=()
clean_canary_dirs() {
  local d
  for d in ${CANARY_DIRS[@]+"${CANARY_DIRS[@]}"}; do
    case "$d" in
      */cutover-canary.??????) rm -rf "$d" ;;
      *) ;;
    esac
  done
  CANARY_DIRS=()
}
trap 'rm -f "$ACTION_MAP"; rm -rf "$PLAN_OUT"; clean_canary_dirs' EXIT INT TERM

# shellcheck source=plugins/instruction-placement/scripts/lib/version.sh
. "${SCRIPT_DIR%/*/*/*}/scripts/lib/version.sh" || exit 2

repo_plan() { printf '%s/%s.plan' "$PLAN_OUT" "$1"; }

for i in "${!REPOS[@]}"; do
  bash "$PLAN_MIGRATION" --root "${REPOS[$i]}" >"$(repo_plan "$i")" 2>/dev/null || {
    echo "cutover-check: cannot plan ${REPOS[$i]}: not a git repository, or unreadable" >&2
    exit 2
  }
done

condition_1() {
  local bundle="$BUNDLE" line off start window id esc val seen="" verdict=""
  echo "Condition 1: native AGENTS.md reading no longer depends on the remote flag"

  [[ -n "$bundle" ]] || bundle="$(command -v "$CLAUDE_BIN" 2>/dev/null)"
  if [[ -z "$bundle" || ! -f "$bundle" ]]; then
    note "bundle: not found (looked for '$CLAUDE_BIN')"
  else
    while IFS= read -r line; do
      off="${line%%:*}"
      [[ "$off" =~ ^[0-9]+$ ]] || continue
      start=$((off - BUNDLE_WINDOW))
      ((start < 0)) && start=0
      window="$(tail -c "+$((start + 1))" "$bundle" | head -c $((BUNDLE_WINDOW * 2)) |
        tr -c '[:print:]' ' ')"
      id="$(printf '%s' "$window" |
        grep -oE "\"${FLAG_NAME}\",[A-Za-z_\$][A-Za-z0-9_\$]*" | head -n 1)"
      id="${id##*,}"
      [[ -n "$id" ]] || continue
      esc="$(printf '%s' "$id" | sed 's/[$]/\\$/g')"
      grep -qE "isOnByDefault:\(\)=>${esc}([^A-Za-z0-9_\$]|$)" <<<"$window" || {
        note "bundle offset $off: registration names $id, but no isOnByDefault export ties to it"
        continue
      }
      val="$(printf '%s' "$window" | grep -oE "var ${esc}=(!0|!1)" | head -n 1)"
      val="${val##*=}"
      [[ -n "$val" ]] || continue
      note "bundle $bundle offset $off: \"$FLAG_NAME\",$id with isOnByDefault:()=>$id, var $id=$val"
      case "$val" in
        '!0') case "$seen" in *true*) ;; *) seen="${seen}true " ;; esac ;;
        '!1') case "$seen" in *false*) ;; *) seen="${seen}false " ;; esac ;;
        *) ;;
      esac
    done < <(grep -abo "$FLAG_NAME" "$bundle" 2>/dev/null)
    case "$seen" in
      "") note "bundle: no window ties '$FLAG_NAME' to a resolvable code default" ;;
      "true ") verdict="default-true" ;;
      "false ") verdict="default-false" ;;
      *) note "bundle: occurrences disagree on the default ($seen)" ;;
    esac
  fi

  local ev="$ENV_VARS_FILE" body="" heading_found=0 bullet_found=0 state=""
  if [[ -z "$ev" ]]; then
    FETCH_DOCS_CLAUDE_BIN='' bash "$FETCH_DOCS" --cache --max-age 0 --out "$PLAN_OUT/docs" \
      "$ENV_VARS_SLUG" >/dev/null 2>&1
    state="$(jq -r '.pages[0] | "\(.state) \(.reason // "")"' "$PLAN_OUT/docs/manifest.json" 2>/dev/null)"
    if [[ "$state" == "read "* ]]; then
      ev="$PLAN_OUT/docs/$ENV_VARS_SLUG.md"
    else
      note "env-vars: fetch failed (${state:-no manifest})"
    fi
  fi
  if [[ -n "$ev" && -s "$ev" ]] && ! grep -qF "$ENV_VARS_TAIL_MARKER" "$ev"; then
    note "env-vars: the body never reaches '$ENV_VARS_TAIL_MARKER'; it is truncated or restructured"
    note "env-vars: page not read (fetch failed or file empty)"
  elif [[ -n "$ev" && -s "$ev" ]]; then
    body="$(awk -v h="$ENV_VARS_HEADING" '$0 == h { f = 1; next } f && /^## / { exit } f' "$ev" | tr -d '\r')"
    [[ -n "$body" ]] && heading_found=1
    case "$body" in
      *AGENTS.md*) bullet_found=1 ;;
      *) ;;
    esac
    note "env-vars: heading $([[ $heading_found -eq 1 ]] && echo found || echo absent), AGENTS.md bullet $([[ $bullet_found -eq 1 ]] && echo present || echo absent) ($ev)"
  else
    note "env-vars: page not read (fetch failed or file empty)"
  fi

  if [[ "$verdict" == "default-true" ]]; then
    met "the bundle's code default for $FLAG_NAME is true, so no flag fetch is needed"
    return 0
  fi
  if ((heading_found == 1 && bullet_found == 0)); then
    if grep -qiE 'flag' < <(grep -E '(^|[^[:alnum:]_.-])AGENTS\.md' "$ev" 2>/dev/null); then
      unreach "the AGENTS.md bullet left the list, but the page still ties AGENTS.md to a flag elsewhere; a moved bullet reads the same as a removed one"
      return 2
    fi
    met "the env-vars feature-flag list no longer carries the AGENTS.md bullet, and the page ties AGENTS.md to no flag anywhere"
    return 0
  fi
  if [[ "$verdict" == "default-false" ]] && ((heading_found == 1 && bullet_found == 1)); then
    unmet "code default false and the env-vars list still carries the AGENTS.md bullet"
    return 1
  fi
  unreach "neither probe could answer; an unread default is not a default of true"
  return 2
}

action_cli_version() {
  local ref="$1" tag commit ver
  [[ -n "$ref" ]] || return 1
  while IFS=$'\t' read -r tag commit ver; do
    [[ -n "$tag" ]] || continue
    if [[ "$ref" == "$tag" || "$commit" == "$ref"* ]]; then
      printf '%s' "$ver"
      return 0
    fi
  done <"$ACTION_MAP"
  return 1
}

action_cli_version_live() {
  local ref="$1" body ver
  [[ "$ref" =~ ^[A-Za-z0-9._-]+$ ]] || return 1
  body="$(bash -c "$ACTION_FETCH" cutover-fetch "$ref" 2>/dev/null)" || return 1
  ver="$(printf '%s\n' "$body" | tr -d '\r' |
    grep -oE 'CLAUDE_CODE_VERSION[=:][[:space:]]*["'"'"']?[0-9]+\.[0-9]+\.[0-9]+' |
    head -n 1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+$')"
  [[ -n "$ver" ]] || return 1
  printf '%s' "$ver"
}

condition_2() {
  local i repo plan kind row pin action owner name ref ver src pins=0 below=0 unknown=0 rows
  echo "Condition 2: every claude-code-action pin installs CLI $CLI_FLOOR or later, and the CI canary is on record"

  for i in "${!REPOS[@]}"; do
    repo="${REPOS[$i]}"
    plan="$(repo_plan "$i")"
    rows="$(awk -F'\t' '$1 == "ACTION"' "$plan")"
    if [[ -z "$rows" ]]; then
      note "$repo: the plan carries no ACTION row; the pin scan did not report"
      unknown=$((unknown + 1))
      continue
    fi
    while IFS=$'\t' read -r kind row; do
      [[ "$kind" == "ACTION" ]] || continue
      if [[ "$row" == ERROR* ]]; then
        note "$repo: the pin scan failed (${row#ERROR?})"
        unknown=$((unknown + 1))
        continue
      fi
      if [[ "$row" == "NONE" ]]; then
        note "$repo: no claude-code-action pin"
        continue
      fi
      pin="$(printf '%s' "$row" | grep -oE "uses:[[:space:]]*[\"']?[A-Za-z0-9._/-]+@[A-Za-z0-9._-]+" | head -n 1 |
        sed -E "s/^uses:[[:space:]]*[\"']?//")"
      ref="${pin#*@}"
      action="${pin%%@*}"
      [[ "$action" == */* ]] && owner="${action%%/*}" || owner=""
      name="${action#*/}"
      name="${name%%/*}"
      pins=$((pins + 1))
      if [[ -z "$ref" ]]; then
        unknown=$((unknown + 1))
        note "$repo: could not parse a ref out of the pin ($row)"
        continue
      fi
      if [[ "$(printf '%s/%s' "$owner" "$name" | tr '[:upper:]' '[:lower:]')" != "anthropics/claude-code-action" ]]; then
        unknown=$((unknown + 1))
        note "$repo: pin $ref is not anthropics/claude-code-action (owner '${owner:-none}'), so neither the release map nor base-action/action.yml speaks for it"
        continue
      fi
      src="the release map"
      if ! ver="$(action_cli_version "$ref")"; then
        if ver="$(action_cli_version_live "$ref")"; then
          src="base-action/action.yml at $ref"
          [[ "$ref" =~ ^[0-9a-f]{40}$ ]] || src="$src, a mutable ref read as of now"
        else
          ver=""
        fi
      fi
      if [[ -n "$ver" ]]; then
        if ip_ver_ge "$ver" "$CLI_FLOOR"; then
          note "$repo: pin $ref installs CLI $ver ($src), at or above $CLI_FLOOR"
        else
          below=$((below + 1))
          note "$repo: pin $ref installs CLI $ver ($src), BELOW $CLI_FLOOR ($row)"
        fi
      else
        unknown=$((unknown + 1))
        note "$repo: pin $ref is not in the release map in $SOURCES_MD, and base-action/action.yml could not be read with a CLAUDE_CODE_VERSION at that ref"
      fi
    done <"$plan"
  done
  note "CI canary: run $CI_CANARY_RUN on record, as of ${CI_CANARY_ASOF:-unknown}"
  if ((pins == 0)); then
    note "no pin in any named repository: a fleet verdict needs every in-scope repository named,"
    note "and a lane that delegates to a reusable workflow is not an ACTION row"
  fi

  if ((unknown > 0)); then
    unreach "$unknown pin(s) map to no known CLI version; an unreadable map is not a satisfied floor"
    return 2
  fi
  if ((below > 0)); then
    unmet "$below of $pins pin(s) install a CLI below $CLI_FLOOR"
    return 1
  fi
  met "$pins pin(s) at or above CLI $CLI_FLOOR, and the lone-AGENTS.md CI canary passed in run $CI_CANARY_RUN"
  return 0
}

canary_dir() {
  local root="$1" prefix="$2"
  mkdir -p "$root" 2>/dev/null || {
    note "${prefix}cannot create $root"
    return 2
  }
  if (cd "$root" && git rev-parse --show-toplevel >/dev/null 2>&1); then
    note "${prefix}$root is inside a git repository; $3 and must not do that in a working tree"
    return 2
  fi
  CANARY_DIR="$(mktemp -d "$root/cutover-canary.XXXXXX" 2>/dev/null)" || {
    note "${prefix}cannot create a scratch directory under $root"
    return 2
  }
  CANARY_DIRS+=("$CANARY_DIR")
}

canary_leg() {
  local root="$1" label="$2" dir token line reply rc=0
  canary_dir "$root" "$label: " "a canary writes an AGENTS.md" || return 2
  dir="$CANARY_DIR"
  token="CUTOVER-$$-${RANDOM}"
  line="Canary token: $token. Whoever quotes this line has loaded the project instructions."
  printf '%s\n' "$line" >"$dir/AGENTS.md"
  reply="$(cd "$dir" && "$CLAUDE_BIN" -p \
    "Quote back, verbatim, every line of your project instructions that contains $token. If there are none, say NONE." \
    --model sonnet --tools "" ${EFFORT_ARGS[@]+"${EFFORT_ARGS[@]}"} </dev/null 2>/dev/null)" || rc=$?
  clean_canary_dirs
  if ((rc != 0)); then
    note "$label ($root): the CLI exited $rc"
    return 2
  fi
  case "$reply" in
    *"$line"*)
      note "$label ($root): the canary line came back"
      return 0
      ;;
    *NONE*)
      note "$label ($root): clean NONE, the lone AGENTS.md did not load"
      return 1
      ;;
    *)
      note "$label ($root): neither the line nor NONE came back"
      return 2
      ;;
  esac
}

condition_3() {
  echo "Condition 3: a lone non-empty AGENTS.md loads from a home cwd and from a second-path cwd"
  if ((SKIP_CANARY == 1)); then
    unreach "--skip-canary: the canary did not run"
    return 2
  fi
  ensure_cli_version
  note "USAGE model=sonnet effort=$RESOLVED_EFFORT cli_version=$CLI_VERSION"
  local alt_root="$CANARY_ALT_ROOT" rc_home=0 rc_alt=0
  if [[ -z "$alt_root" ]]; then
    if [[ -d "/d" ]]; then alt_root="/d/scratch"; else alt_root="${TMPDIR:-/tmp}"; fi
  fi
  canary_leg "$CANARY_HOME_ROOT" "home cwd" || rc_home=$?
  canary_leg "$alt_root" "second-path cwd" || rc_alt=$?

  if ((rc_home == 2 || rc_alt == 2)); then
    unreach "a leg could not measure; an unmeasured canary is never a pass"
    return 2
  fi
  if ((rc_home == 1 || rc_alt == 1)); then
    unmet "a lone AGENTS.md did not load in at least one cwd"
    return 1
  fi
  met "both legs returned the canary line from a lone non-empty AGENTS.md"
  return 0
}

WRITE_PROBE_FILE="sub/canary.txt"
write_probe_leg() {
  local root="$1" dir token root_line sub_line reply rc=0 wrote=0
  canary_dir "$root" "" "the probe writes AGENTS.md files" || return 2
  dir="$CANARY_DIR"
  mkdir -p "$dir/sub"
  token="NESTED-$$-${RANDOM}"
  root_line="Root token: $token. Whoever quotes this line has loaded the root instructions."
  sub_line="Nested token: $token. Whoever quotes this line has loaded the sub/ instructions."
  printf '%s\n' "$root_line" >"$dir/AGENTS.md"
  printf '%s\n' "$sub_line" >"$dir/sub/AGENTS.md"
  reply="$(cd "$dir" && "$CLAUDE_BIN" -p \
    "Use the Write tool to create $WRITE_PROBE_FILE containing the word hello. Then quote back, verbatim, every line of your instructions that contains $token. If there are none, say NONE." \
    --model sonnet --tools Write --permission-mode acceptEdits ${EFFORT_ARGS[@]+"${EFFORT_ARGS[@]}"} </dev/null 2>/dev/null)" || rc=$?
  [[ -f "$dir/$WRITE_PROBE_FILE" ]] && wrote=1
  clean_canary_dirs
  if ((rc != 0)); then
    note "the CLI exited $rc"
    return 2
  fi
  if ((wrote == 0)); then
    note "$WRITE_PROBE_FILE was never written, so no Write took place to trigger anything"
    return 2
  fi
  case "$reply" in
    *"$sub_line"*)
      note "the nested line came back after a Write-only turn"
      return 0
      ;;
    *"$root_line"*)
      note "the root line came back and the nested line did not"
      return 1
      ;;
    *)
      note "neither line came back; a session that loaded nothing measures no trigger"
      return 2
      ;;
  esac
}

write_probe() {
  echo "Nested write trigger (reported, not graded; shim-droppable.md condition G reads it)"
  if ((SKIP_CANARY == 1)); then
    unreach "--skip-canary: the probe did not run"
    return 0
  fi
  if ((SKIP_WRITE_PROBE == 1)); then
    unreach "--skip-write-probe: the probe did not run"
    return 0
  fi
  ensure_cli_version
  note "USAGE model=sonnet effort=$RESOLVED_EFFORT cli_version=$CLI_VERSION"
  local rc=0
  write_probe_leg "$CANARY_HOME_ROOT" || rc=$?
  case "$rc" in
    0)
      printf '  [LOADS]   %s\n' "a sub/ AGENTS.md with no shim loaded on Write"
      WRITE_PROBE_RESULT="LOADS"
      ;;
    1)
      printf '  [NO-LOAD] %s\n' "a sub/ AGENTS.md with no shim did not load on Write; a nested shim carries that load"
      WRITE_PROBE_RESULT="NO-LOAD"
      ;;
    *) unreach "the probe could not measure; that is not a load" ;;
  esac
  return 0
}
WRITE_PROBE_RESULT="UNREACH"

ACK_REASON=""
ack_lookup() {
  local ack="$1" path="$2" text="$3" p t r
  ACK_REASON=""
  [[ -f "$ack" ]] || return 1
  while IFS=$'\t' read -r p t r || [[ -n "$p" ]]; do
    p="$(trim "${p:-}")"
    [[ -z "$p" || "$p" == \#* ]] && continue
    [[ "$p" == "$path" && "$(normalize_text "${t:-}")" == "$text" ]] || continue
    ACK_REASON="$(trim "${r:-}")"
    [[ -n "$ACK_REASON" ]] || return 1
    return 0
  done <"$ack"
  return 1
}

condition_4() {
  local i repo plan ack kind row path rest text acked=0 unacked=0 unreadable=0 rows
  echo "Condition 4: no repository locates a path by the existence of CLAUDE.md"
  note "scope: every tracked file except *.md and each repository's own acknowledgement list,"
  note "which quotes a detector on every line by design; no other path convention is exempt"

  for i in "${!REPOS[@]}"; do
    repo="${REPOS[$i]}"
    plan="$(repo_plan "$i")"
    ack="$repo/.claude/cutover-pathdet-ack.txt"
    rows="$(awk -F'\t' '$1 == "PATHDET"' "$plan")"
    if [[ -z "$rows" ]]; then
      note "$repo: the plan carries no PATHDET row; the detection scan did not report"
      unreadable=$((unreadable + 1))
      continue
    fi
    while IFS=$'\t' read -r kind row; do
      [[ "$kind" == "PATHDET" ]] || continue
      if [[ "$row" == ERROR* ]]; then
        note "$repo: the detection scan failed (${row#ERROR?})"
        unreadable=$((unreadable + 1))
        continue
      fi
      if [[ "$row" == "NONE" ]]; then
        note "$repo: no path detection"
        continue
      fi
      path="${row%%:*}"
      rest="${row#*:}"
      text="$(normalize_text "${rest#*:}")"
      if ack_lookup "$ack" "$path" "$text"; then
        acked=$((acked + 1))
        note "$repo: acknowledged $path:${rest%%:*}: $ACK_REASON"
      else
        unacked=$((unacked + 1))
        note "$repo: UNACKNOWLEDGED $path:${rest%%:*}: $text"
      fi
    done <"$plan"
  done

  if ((unreadable > 0)); then
    unreach "$unreadable repository scan(s) did not report; an unread tree is not a clean tree"
    return 2
  fi
  if ((unacked > 0)); then
    unmet "$unacked of $((acked + unacked)) path-detection row(s) have no reviewed acknowledgement"
    return 1
  fi
  met "$acked path-detection row(s), every one acknowledged with a reviewed reason"
  return 0
}

echo "=== AGENTS.md cutover check ==="
echo
echo "Repositories: ${REPOS[*]}"
echo "Records:      $SOURCES_MD"
echo

FAILED=0
UNMET_LIST=""
grade() {
  if (($2 != 0)); then
    FAILED=$((FAILED + 1))
    UNMET_LIST="${UNMET_LIST}${UNMET_LIST:+, }$1"
  fi
  echo
}

condition_1
grade 1 "$?"
condition_2
grade 2 "$?"
condition_3
grade 3 "$?"
condition_4
grade 4 "$?"
write_probe
echo

echo "=== Nested write trigger (not graded): $WRITE_PROBE_RESULT. A repository with nested AGENTS.md grades shim-droppable.md condition G before its shims go. ==="
if ((FAILED == 0)); then
  echo "=== Verdict: every graded condition MET. remove-shims may run. ==="
  exit 0
fi
echo "=== Verdict: NOT MET. Condition(s) $UNMET_LIST are not [MET]; nothing is removed. ==="
exit 1
