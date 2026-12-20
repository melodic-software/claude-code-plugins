#!/usr/bin/env bash
# GENERATED from lib/check-retirements.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
set -uo pipefail

usage() {
  cat <<'EOF'
check-retirements.sh — detect and clean a plugin's retired conventions.

Evaluates every record of a retirements.yaml against a consumer repository and
prints one TSV row per leftover:

  id<TAB>kind<TAB>path<TAB>action<TAB>status<TAB>note

Usage:
  check-retirements.sh --manifest <path> [--root <repo>] [--plugin-data <dir>] [--home <dir>] [--drive-d <dir>]
  check-retirements.sh --manifest <path> --apply [--root <repo>] [--plugin-data <dir>] [--home <dir>] [--drive-d <dir>]
  check-retirements.sh --manifest <path> --clean <id> [--apply] [--i-migrated] [--root <repo>] [--plugin-data <dir>] [--home <dir>] [--drive-d <dir>]
  check-retirements.sh --help

  --manifest <path>    the plugin's retirements.yaml
  --root <repo>        consumer repository root; defaults to ${CLAUDE_PROJECT_DIR},
                       else the git toplevel, else the current directory
  --plugin-data <dir>  plugin data root for scope: plugin-data records; defaults to
                       ${CLAUDE_PLUGIN_DATA}
  --home <dir>         home root for scope: machine-ledger ~/ records; defaults to ${HOME}
  --drive-d <dir>      drive-D root for scope: machine-ledger D:\.work; defaults to /d or /mnt/d
  --clean <id>         clean exactly that record's artifact instead of detecting
  --apply              required to remove machine-scope records (with --clean <id>, or
                       alone to report-first and remove matching active machine-scope deletes)
  --i-migrated         required with --clean on a migrate record: states that the
                       successor prose was followed, so the artifact may go

Exit (detect): 0 no active leftover; 1 at least one active leftover; 2 usage,
               unreadable manifest, or an invalid record (the whole run fails).
Exit (clean):  0 cleaned; 1 nothing present to clean; 2 error.

At $HOME or outside a git work tree, repo-scope kind file records are skipped (stderr:
`<id>: skipped: root is not a repository`) and --clean refuses them.
EOF
}

die() {
  echo "ERROR: $*" >&2
  exit 2
}

MANIFEST=""
ROOT_ARG=""
CLEAN_ID=""
I_MIGRATED=0
APPLY=0
PLUGIN_DATA_ARG=""
PLUGIN_DATA_SET=0
HOME_ARG=""
DRIVE_D_ARG=""
DRIVE_D_SET=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --manifest)
      [[ $# -ge 2 ]] || die "--manifest needs a path"
      MANIFEST="$2"
      shift 2
      ;;
    --root)
      [[ $# -ge 2 ]] || die "--root needs a path"
      ROOT_ARG="$2"
      shift 2
      ;;
    --plugin-data)
      [[ $# -ge 2 ]] || die "--plugin-data needs a path"
      PLUGIN_DATA_ARG="$2"
      PLUGIN_DATA_SET=1
      shift 2
      ;;
    --home)
      [[ $# -ge 2 ]] || die "--home needs a path"
      HOME_ARG="$2"
      shift 2
      ;;
    --drive-d)
      [[ $# -ge 2 ]] || die "--drive-d needs a path"
      DRIVE_D_ARG="$2"
      DRIVE_D_SET=1
      shift 2
      ;;
    --clean)
      [[ $# -ge 2 ]] || die "--clean needs a record id"
      CLEAN_ID="$2"
      shift 2
      ;;
    --apply)
      APPLY=1
      shift
      ;;
    --i-migrated)
      I_MIGRATED=1
      shift
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

[[ -n "$MANIFEST" ]] || die "--manifest is required (see --help)"
[[ -f "$MANIFEST" && -r "$MANIFEST" ]] || die "manifest is not a readable file: $MANIFEST"
[[ $I_MIGRATED -eq 0 || -n "$CLEAN_ID" ]] || die "--i-migrated only makes sense with --clean <id>"

if [[ -n "$ROOT_ARG" ]]; then
  ROOT="$ROOT_ARG"
elif [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
  ROOT="$CLAUDE_PROJECT_DIR"
else
  ROOT=$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')
  [[ -n "$ROOT" ]] || ROOT="$PWD"
fi
[[ -d "$ROOT" ]] || die "--root is not a directory: $ROOT"
ROOT="${ROOT%/}"

ROOT_IS_REPO=1
real_root_dir=$(CDPATH='' cd -- "$ROOT" 2>/dev/null && pwd -P)
real_home_dir=""
[[ -n "${HOME:-}" ]] && real_home_dir=$(CDPATH='' cd -- "$HOME" 2>/dev/null && pwd -P)
if [[ -n "$real_home_dir" && "$real_root_dir" == "$real_home_dir" ]]; then
  ROOT_IS_REPO=0
elif [[ ! -e "$ROOT/.git" ]] &&
  [[ "$(git -C "$ROOT" rev-parse --is-inside-work-tree 2>/dev/null | tr -d '\r')" != "true" ]]; then
  ROOT_IS_REPO=0
fi
NOT_REPO_REASON="skipped: root is not a repository"

if [[ $PLUGIN_DATA_SET -eq 1 ]]; then
  PLUGIN_DATA_DIR="$PLUGIN_DATA_ARG"
else
  PLUGIN_DATA_DIR="${CLAUDE_PLUGIN_DATA:-}"
fi
if [[ -n "$HOME_ARG" ]]; then
  MACHINE_HOME="$HOME_ARG"
else
  MACHINE_HOME="${HOME:-}"
fi
real_machine_home=""
if [[ -n "$MACHINE_HOME" && -d "$MACHINE_HOME" ]]; then
  real_machine_home=$(CDPATH='' cd -- "$MACHINE_HOME" 2>/dev/null && pwd -P)
fi
if [[ $DRIVE_D_SET -eq 1 ]]; then
  DRIVE_D_DIR="$DRIVE_D_ARG"
elif [[ -d /d ]]; then
  DRIVE_D_DIR="/d"
elif [[ -d /mnt/d ]]; then
  DRIVE_D_DIR="/mnt/d"
else
  DRIVE_D_DIR=""
fi

# Parallel indexed arrays: associative arrays need bash 4.0, and these scripts support 3.2:
# https://tiswww.case.edu/php/chet/bash/NEWS
REC_ID=()
REC_SCOPE=()
REC_KIND=()
REC_PATH=()
REC_MATCH=()
REC_HEADING=()
REC_CONTENT_MATCH=()
REC_ACTION=()
REC_SUCCESSOR=()
REC_NOTE=()
REC_STATUS=()
REC_COUNT=0
SEEN_IDS="
"

BACKSLASH=$(printf '%b' '\134')
TAB=$(printf '\t')
TILDE='~'
LEDGER_HOME_WORK="${TILDE}/.work/running-retros"
LEDGER_FLEET_WORK="${TILDE}/claude-fleet/.work/running-retros"
LEDGER_DRIVE_D="D:${BACKSLASH}.work"

ere_valid() {
  local rc=0
  grep -E -e "$1" </dev/null >/dev/null 2>&1 || rc=$?
  [[ $rc -ne 2 ]]
}

reset_record() {
  r_start=$1
  r_id="" r_retired="" r_plugin_version="" r_scope="" r_kind="" r_path="" r_match=""
  r_heading="" r_content_match="" r_action="" r_successor="" r_note="" r_status=""
  r_keys=" "
  r_nonempty=0
}

record_label() {
  if [[ -n "$r_id" ]]; then
    printf 'record %d (id: %s, line %d)' "$((REC_COUNT + 1))" "$r_id" "$r_start"
  else
    printf 'record %d (line %d)' "$((REC_COUNT + 1))" "$r_start"
  fi
}

bad_record() {
  echo "ERROR: $MANIFEST: $(record_label): $1" >&2
  exit 2
}

invalid() { bad_record "field '$1' $2"; }

strip_quotes() {
  local v="$1"
  case "$v" in
    \'*\')
      v="${v#\'}"
      v="${v%\'}"
      ;;
    \"*\")
      v="${v#\"}"
      v="${v%\"}"
      ;;
    *) ;;
  esac
  printf '%s' "$v"
}

finish_record() {
  [[ $r_nonempty -eq 1 ]] || return 0

  [[ -n "$r_id" ]] || invalid id "is required"
  grep -Eq '^[a-z0-9]([a-z0-9-]*[a-z0-9])?-r[0-9]{3,}$' <<<"$r_id" ||
    invalid id "must be <plugin>-rNNN: '$r_id'"
  case "$SEEN_IDS" in
    *"
$r_id
"*) invalid id "duplicates an earlier record's id: '$r_id'" ;;
    *) ;;
  esac
  SEEN_IDS="${SEEN_IDS}${r_id}
"

  [[ -n "$r_retired" ]] || invalid retired "is required"
  grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' <<<"$r_retired" ||
    invalid retired "must be YYYY-MM-DD: '$r_retired'"

  [[ -n "$r_plugin_version" ]] || invalid plugin_version "is required"
  grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$' <<<"$r_plugin_version" ||
    invalid plugin_version "must be semver: '$r_plugin_version'"

  case "$r_scope" in
    "" | repo) r_scope="repo" ;;
    plugin-data | machine-ledger) ;;
    *) invalid scope "must be repo, plugin-data or machine-ledger: '$r_scope'" ;;
  esac

  case "$r_kind" in
    file | dir | line | block) ;;
    "") invalid kind "is required" ;;
    *) invalid kind "must be file, dir, line or block: '$r_kind'" ;;
  esac

  [[ -n "$r_path" ]] || invalid path "is required"
  case "$r_scope" in
    repo)
      case "$r_path" in
        /*) invalid path "must be repo-relative, not absolute: '$r_path'" ;;
        [A-Za-z]:*) invalid path "must be repo-relative, not a drive path: '$r_path'" ;;
        '~'*) invalid path "must not start with ~: '$r_path'" ;;
        *"$BACKSLASH"*) invalid path "must use forward slashes: '$r_path'" ;;
        *"$TAB"*) invalid path "must not contain a tab: '$r_path'" ;;
        . | ./ | ./. | */. | */./ | *//*) invalid path "must name a file or directory inside the repo, not the repo itself: '$r_path'" ;;
        *) ;;
      esac
      grep -Eq '(^|/)\.\.(/|$)' <<<"$r_path" &&
        invalid path "must not contain a .. segment: '$r_path'"
      ;;
    plugin-data)
      [[ "$r_kind" == "file" || "$r_kind" == "dir" ]] ||
        invalid kind "must be file or dir for scope plugin-data: '$r_kind'"
      case "$r_path" in
        /* | [A-Za-z]:* | '~'* | *"$BACKSLASH"* | *"$TAB"* | . | ./ | ./. | */. | */./ | *//*)
          invalid path "must be a safe relative subpath under plugin data: '$r_path'"
          ;;
        *) ;;
      esac
      grep -Eq '(^|/)\.\.(/|$)' <<<"$r_path" &&
        invalid path "must not contain a .. segment: '$r_path'"
      case "$r_path" in
        verdicts | attempts | runs | marks | hook-failure-audit | hook-telemetry-sink.sh) ;;
        *) invalid path "is not in the declared plugin-data allowlist: '$r_path'" ;;
      esac
      ;;
    machine-ledger)
      [[ "$r_kind" == "dir" ]] ||
        invalid kind "must be dir for scope machine-ledger: '$r_kind'"
      case "$r_path" in
        "$LEDGER_HOME_WORK" | "$LEDGER_FLEET_WORK" | "$LEDGER_DRIVE_D") ;;
        *) invalid path "is not in the declared machine-ledger allowlist: '$r_path'" ;;
      esac
      ;;
    *) ;;
  esac

  if [[ "$r_kind" == "line" || "$r_kind" == "block" ]]; then
    [[ -n "$r_match" ]] || invalid match "is required for kind $r_kind"
    ere_valid "$r_match" || invalid match "is not a valid POSIX ERE: '$r_match'"
  elif [[ -n "$r_match" ]]; then
    invalid match "is only allowed for kind line or block (kind is $r_kind)"
  fi

  if [[ -n "$r_heading" ]]; then
    [[ "$r_kind" == "line" ]] || invalid heading "is only allowed for kind line (kind is $r_kind)"
    grep -Eq '^#{1,6}[[:space:]]+[^[:space:]]' <<<"$r_heading" ||
      invalid heading "must be an ATX heading (1-6 hashes, whitespace, title): '$r_heading'"
  fi

  if [[ -n "$r_content_match" ]]; then
    [[ "$r_kind" == "file" ]] || invalid content_match "is only allowed for kind file (kind is $r_kind)"
    ere_valid "$r_content_match" || invalid content_match "is not a valid POSIX ERE: '$r_content_match'"
  fi

  case "$r_action" in
    delete)
      [[ "$r_kind" != "line" ]] || invalid action "delete is not allowed for kind line (use remove-line)"
      [[ "$r_kind" != "block" ]] || invalid action "kind block takes only migrate (action is delete)"
      ;;
    remove-line)
      [[ "$r_kind" == "line" ]] || invalid action "remove-line requires kind line (kind is $r_kind)"
      ;;
    migrate)
      [[ -n "$r_successor" ]] || invalid successor "is required for action migrate"
      ;;
    "") invalid action "is required" ;;
    *) invalid action "must be delete, remove-line or migrate: '$r_action'" ;;
  esac

  [[ -n "$r_note" ]] || invalid note "is required"
  [[ "$r_note" != *"$TAB"* ]] || invalid note "must not contain a tab"

  case "$r_status" in
    "") r_status="active" ;;
    active | report-only) ;;
    *) invalid status "must be active or report-only: '$r_status'" ;;
  esac

  REC_ID[REC_COUNT]="$r_id"
  REC_SCOPE[REC_COUNT]="$r_scope"
  REC_KIND[REC_COUNT]="$r_kind"
  REC_PATH[REC_COUNT]="$r_path"
  REC_MATCH[REC_COUNT]="$r_match"
  REC_HEADING[REC_COUNT]="$r_heading"
  REC_CONTENT_MATCH[REC_COUNT]="$r_content_match"
  REC_ACTION[REC_COUNT]="$r_action"
  REC_SUCCESSOR[REC_COUNT]="$r_successor"
  REC_NOTE[REC_COUNT]="$r_note"
  REC_STATUS[REC_COUNT]="$r_status"
  REC_COUNT=$((REC_COUNT + 1))
}

lineno=0
reset_record 1
while IFS= read -r line || [[ -n "$line" ]]; do
  lineno=$((lineno + 1))
  line="${line%$'\r'}"
  if [[ "$line" == --- ]]; then
    finish_record
    reset_record $((lineno + 1))
    continue
  fi
  case "${line#"${line%%[![:space:]]*}"}" in
    "" | \#*) continue ;;
    *) ;;
  esac
  [[ "$line" =~ ^([a-z_]+):[[:space:]]*(.*)$ ]] ||
    bad_record "line $lineno is not 'key: value': $line"
  key="${BASH_REMATCH[1]}"
  value="${BASH_REMATCH[2]}"
  value="${value%"${value##*[![:space:]]}"}"
  value="$(strip_quotes "$value")"
  r_nonempty=1
  [[ "$r_keys" != *" $key "* ]] || invalid "$key" "is set twice (line $lineno)"
  r_keys="${r_keys}${key} "
  case "$key" in
    id) r_id="$value" ;;
    retired) r_retired="$value" ;;
    plugin_version) r_plugin_version="$value" ;;
    scope) r_scope="$value" ;;
    kind) r_kind="$value" ;;
    path) r_path="$value" ;;
    match) r_match="$value" ;;
    heading) r_heading="$value" ;;
    content_match) r_content_match="$value" ;;
    action) r_action="$value" ;;
    successor) r_successor="$value" ;;
    note) r_note="$value" ;;
    status) r_status="$value" ;;
    *) invalid "$key" "is not part of the schema (line $lineno)" ;;
  esac
done <"$MANIFEST"
finish_record

content_hits() {
  awk '{ sub(/\r$/, ""); print }' "$1" | grep -E -e "$2" >/dev/null
}

section_body_nrs() {
  awk -v heading="$2" '
    function rtrim(s) {
      sub(/[ \t]+$/, "", s)
      return s
    }
    function atx_level(s,   n) {
      n = 0
      while (substr(s, n + 1, 1) == "#") n++
      if (n >= 1 && n <= 6 && substr(s, n + 1, 1) ~ /[ \t]/) return n
      return 0
    }
    {
      sub(/\r$/, "")
      trimmed = rtrim($0)
      if (in_section) {
        lvl = atx_level(trimmed)
        if (lvl > 0 && lvl <= start_level) in_section = 0
      }
      if (in_section == 0 && trimmed == heading) {
        in_section = 1
        start_level = atx_level(trimmed)
        if (start_level == 0) start_level = 6
        next
      }
      if (in_section) print NR
    }
  ' "$1"
}

matching_line_nrs() {
  local file="$1" ere="$2" heading="${3:-}" all scoped n
  all=$(awk '{ sub(/\r$/, ""); print }' "$file" | grep -E -n -e "$ere" | cut -d: -f1 | tr '\n' ' ')
  if [[ -z "$heading" ]]; then
    printf '%s' "$all"
    return
  fi
  scoped=$(section_body_nrs "$file" "$heading" | tr '\n' ' ')
  for n in $all; do
    case " $scoped " in
      *" $n "*) printf '%s ' "$n" ;;
      *) ;;
    esac
  done
}

block_line_nrs() {
  awk -v starts=" $2" '
    { sub(/\r$/, "") }
    index(starts, " " NR " ") > 0 { match($0, /^[ \t]*/); indent = RLENGTH; inside = 1; printf "%d ", NR; next }
    inside && $0 ~ /^[ \t]*$/ { printf "%d ", NR; next }
    inside {
      match($0, /^[ \t]*/)
      if (RLENGTH > indent || (RLENGTH == indent && substr($0, indent + 1) ~ /^-([ \t]|$)/)) { printf "%d ", NR; next }
      inside = 0
    }
  ' "$1"
}

COMMON_DIR=""
if [[ -f "$ROOT/.git" ]]; then
  COMMON_DIR=$(git -C "$ROOT" rev-parse --git-common-dir 2>/dev/null | tr -d '\r')
  case "$COMMON_DIR" in
    "" | /* | [A-Za-z]:*) ;;
    *) COMMON_DIR="$ROOT/$COMMON_DIR" ;;
  esac
  COMMON_DIR="${COMMON_DIR%/}"
fi

target_base() {
  if [[ -n "$COMMON_DIR" && "$1" == .git/* ]]; then
    printf '%s' "$COMMON_DIR"
  else
    printf '%s' "$ROOT"
  fi
}
target_of() {
  if [[ -n "$COMMON_DIR" && "$1" == .git/* ]]; then
    printf '%s/%s' "$COMMON_DIR" "${1#.git/}"
  else
    printf '%s/%s' "$ROOT" "$1"
  fi
}

is_machine_scope() {
  [[ "$1" == "plugin-data" || "$1" == "machine-ledger" ]]
}

is_bare_drive_root() {
  case "$1" in
    / | /[A-Za-z] | /mnt/[A-Za-z] | [A-Za-z]: | [A-Za-z]:/) return 0 ;;
    *) return 1 ;;
  esac
}

is_git_checkout() {
  local dir="$1" real_dir top common
  [[ -d "$dir" ]] || return 1
  [[ -e "$dir/.git" ]] && return 0
  real_dir=$(CDPATH='' cd -- "$dir" 2>/dev/null && pwd -P) || return 1
  if command -v git >/dev/null 2>&1; then
    top=$(env -u GIT_DIR -u GIT_WORK_TREE git -C "$real_dir" rev-parse --show-toplevel 2>/dev/null | tr -d '\r') || top=""
    if [[ -n "$top" ]]; then
      top=$(CDPATH='' cd -- "$top" 2>/dev/null && pwd -P) || top=""
      [[ "$top" == "$real_dir" ]] && return 0
    fi
    common=$(env -u GIT_DIR -u GIT_WORK_TREE git -C "$real_dir" rev-parse --git-common-dir 2>/dev/null | tr -d '\r') || common=""
    if [[ -n "$common" ]]; then
      case "$common" in
        /* | [A-Za-z]:*) ;;
        *) common="$real_dir/$common" ;;
      esac
      if [[ "$common" == */.git ]]; then
        common=$(CDPATH='' cd -- "${common%/.git}" 2>/dev/null && pwd -P) || common=""
        [[ "$common" == "$real_dir" ]] && return 0
      fi
    fi
  fi
  return 1
}

R_BASE=""
R_TARGET=""
R_SKIP_REASON=""
R_CONT_ERR=""

resolve_record_target() {
  local i="$1" scope path real_pd real_mh real_dd rel ledger_parent
  scope="${REC_SCOPE[$i]}"
  path="${REC_PATH[$i]}"
  R_BASE=""
  R_TARGET=""
  R_SKIP_REASON=""
  R_CONT_ERR=""

  if [[ "$scope" == "repo" ]]; then
    R_BASE=$(target_base "$path")
    R_TARGET=$(target_of "$path")
    return 0
  fi

  if [[ "$scope" == "plugin-data" ]]; then
    if [[ -z "$PLUGIN_DATA_DIR" || ! -d "$PLUGIN_DATA_DIR" ]]; then
      R_SKIP_REASON="skipped: plugin data directory is unset or absent"
      return 1
    fi
    real_pd=$(CDPATH='' cd -- "$PLUGIN_DATA_DIR" 2>/dev/null && pwd -P) || {
      R_CONT_ERR="cannot resolve plugin-data root: $PLUGIN_DATA_DIR"
      return 2
    }
    if is_bare_drive_root "$real_pd" || { [[ -n "$real_machine_home" ]] && [[ "$real_pd" == "$real_machine_home" ]]; }; then
      R_CONT_ERR="refusing plugin-data root '$PLUGIN_DATA_DIR' — resolves to forbidden root ($real_pd)"
      return 2
    fi
    R_BASE="$real_pd"
    R_TARGET="$real_pd/$path"
    return 0
  fi

  if [[ "$scope" == "machine-ledger" ]]; then
    case "$path" in
      "$LEDGER_HOME_WORK" | "$LEDGER_FLEET_WORK")
        if [[ -z "$MACHINE_HOME" || ! -d "$MACHINE_HOME" ]]; then
          R_SKIP_REASON="skipped: home directory is unset or absent"
          return 1
        fi
        real_mh=$(CDPATH='' cd -- "$MACHINE_HOME" 2>/dev/null && pwd -P) || {
          R_CONT_ERR="cannot resolve home root: $MACHINE_HOME"
          return 2
        }
        if is_bare_drive_root "$real_mh"; then
          R_CONT_ERR="refusing home root '$MACHINE_HOME' — resolves to forbidden root ($real_mh)"
          return 2
        fi
        rel="${path#\~/}"
        if [[ "$path" == "$LEDGER_FLEET_WORK" ]]; then
          ledger_parent="$real_mh/claude-fleet"
        else
          ledger_parent="$real_mh"
        fi
        if is_git_checkout "$ledger_parent"; then
          R_SKIP_REASON="skipped: parent directory is a Git checkout (live repository ledger)"
          return 1
        fi
        R_BASE="$real_mh"
        R_TARGET="$real_mh/$rel"
        return 0
        ;;
      "$LEDGER_DRIVE_D")
        if [[ -z "$DRIVE_D_DIR" || ! -d "$DRIVE_D_DIR" ]]; then
          R_SKIP_REASON="skipped: drive D is not mounted"
          return 1
        fi
        real_dd=$(CDPATH='' cd -- "$DRIVE_D_DIR" 2>/dev/null && pwd -P) || {
          R_CONT_ERR="cannot resolve drive-D root: $DRIVE_D_DIR"
          return 2
        }
        if [[ "$real_dd" == "/" ]] || { [[ -n "$real_machine_home" ]] && [[ "$real_dd" == "$real_machine_home" ]]; }; then
          R_CONT_ERR="refusing drive-D root '$DRIVE_D_DIR' — resolves to forbidden root ($real_dd)"
          return 2
        fi
        if is_git_checkout "$real_dd"; then
          R_SKIP_REASON="skipped: parent directory is a Git checkout (live repository ledger)"
          return 1
        fi
        R_BASE="$real_dd"
        R_TARGET="$real_dd/.work"
        return 0
        ;;
      *)
        R_CONT_ERR="undeclared machine-ledger path: $path"
        return 2
        ;;
    esac
  fi

  R_CONT_ERR="unknown scope: $scope"
  return 2
}

present_at() {
  local i="$1" target="$2" nrs
  case "${REC_KIND[$i]}" in
    file)
      [[ -f "$target" ]] || return 1
      [[ -z "${REC_CONTENT_MATCH[$i]}" ]] && return 0
      content_hits "$target" "${REC_CONTENT_MATCH[$i]}"
      ;;
    dir)
      [[ -d "$target" ]]
      ;;
    line | block)
      [[ -f "$target" ]] || return 1
      nrs=$(matching_line_nrs "$target" "${REC_MATCH[$i]}" "${REC_HEADING[$i]}")
      [[ -n "${nrs// /}" ]]
      ;;
    *) return 1 ;;
  esac
}

emit_row() {
  local i="$1"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
    "${REC_ID[$i]}" "${REC_KIND[$i]}" "${REC_PATH[$i]}" \
    "${REC_ACTION[$i]}" "${REC_STATUS[$i]}" "${REC_NOTE[$i]}"
}

assert_machine_containment() {
  local kind="$1" path="$2" base="$3" target="$4" cur real_target real_parent
  [[ ! -L "$target" ]] || die "refusing to remove $path — target is a symlink"
  cur=$(dirname -- "$target")
  while [[ "$cur" != "$base" && "$cur" != "/" && "$cur" != "." ]]; do
    [[ ! -L "$cur" ]] || die "refusing to remove $path — parent directory is a symlink ($cur)"
    cur=$(dirname -- "$cur")
  done
  case "$kind" in
    dir)
      real_target=$(CDPATH='' cd -- "$target" 2>/dev/null && pwd -P) || die "cannot resolve $path"
      [[ "$real_target" != "$base" && "$real_target" != "/" ]] ||
        die "refusing to remove $path — resolves to root ($real_target)"
      [[ -z "$real_machine_home" || "$real_target" != "$real_machine_home" ]] ||
        die "refusing to remove $path — resolves to home root ($real_target)"
      case "$real_target" in
        "$base"/*) ;;
        *) die "refusing to remove $path — resolves outside allowed root ($real_target)" ;;
      esac
      ;;
    file)
      real_parent=$(CDPATH='' cd -- "$(dirname -- "$target")" 2>/dev/null && pwd -P) || die "cannot resolve $path"
      case "$real_parent" in
        "$base" | "$base"/*) ;;
        *) die "refusing to remove $path — resolves outside allowed root ($real_parent)" ;;
      esac
      ;;
    *) die "refusing to remove $path — unsupported machine-scope kind '$kind'" ;;
  esac
}

locked_hint="re-run after closing the file (on Windows a locked file makes the remove fail; nothing was changed)"

remove_machine_record() {
  local idx="$1" id kind path base target
  id="${REC_ID[$idx]}"
  kind="${REC_KIND[$idx]}"
  path="${REC_PATH[$idx]}"
  base="$R_BASE"
  target="$R_TARGET"

  assert_machine_containment "$kind" "$path" "$base" "$target"
  case "$kind" in
    file)
      rm -f "$target" || die "could not remove $path — $locked_hint"
      echo "check-retirements: $id: removed $path." >&2
      ;;
    dir)
      rm -rf "$target" || die "could not remove directory $path — $locked_hint"
      echo "check-retirements: $id: removed directory $path." >&2
      ;;
    *) die "unreachable machine-scope kind: $kind" ;;
  esac
}

if [[ -z "$CLEAN_ID" ]]; then
  active_hits=0
  report_only_hits=0
  skipped=0
  apply_indices=()
  i=0
  while [[ $i -lt $REC_COUNT ]]; do
    scope="${REC_SCOPE[$i]}"
    if [[ "$scope" == "repo" && $ROOT_IS_REPO -eq 0 && "${REC_KIND[$i]}" == "file" ]]; then
      echo "check-retirements: ${REC_ID[$i]}: $NOT_REPO_REASON" >&2
      skipped=$((skipped + 1))
    else
      res_rc=0
      resolve_record_target "$i" || res_rc=$?
      if [[ $res_rc -eq 2 ]]; then
        die "${REC_ID[$i]}: $R_CONT_ERR"
      elif [[ $res_rc -eq 1 ]]; then
        echo "check-retirements: ${REC_ID[$i]}: $R_SKIP_REASON" >&2
        skipped=$((skipped + 1))
      elif present_at "$i" "$R_TARGET"; then
        emit_row "$i"
        if [[ "${REC_STATUS[$i]}" == "active" ]]; then
          active_hits=$((active_hits + 1))
          if is_machine_scope "$scope" && [[ "${REC_ACTION[$i]}" == "delete" ]]; then
            apply_indices+=("$i")
          fi
        else
          report_only_hits=$((report_only_hits + 1))
        fi
      fi
    fi
    i=$((i + 1))
  done

  if [[ $APPLY -eq 1 ]]; then
    if [[ ${#apply_indices[@]} -eq 0 ]]; then
      echo "check-retirements: $MANIFEST: no active machine-scope delete leftover present to apply." >&2
      exit 1
    fi
    for idx in "${apply_indices[@]}"; do
      res_rc=0
      resolve_record_target "$idx" || res_rc=$?
      [[ $res_rc -eq 0 ]] || die "${REC_ID[$idx]}: ${R_CONT_ERR:-$R_SKIP_REASON}"
      remove_machine_record "$idx"
    done
    exit 0
  fi

  skipped_note=""
  [[ $skipped -eq 0 ]] || skipped_note=", $skipped skipped"
  echo "check-retirements: $MANIFEST: $REC_COUNT record(s) evaluated against $ROOT — $active_hits active leftover(s), $report_only_hits report-only${skipped_note}." >&2
  [[ $active_hits -eq 0 ]] && exit 0
  exit 1
fi

idx=-1
i=0
while [[ $i -lt $REC_COUNT ]]; do
  if [[ "${REC_ID[$i]}" == "$CLEAN_ID" ]]; then
    idx=$i
    break
  fi
  i=$((i + 1))
done
[[ $idx -ge 0 ]] || die "$MANIFEST has no record with id '$CLEAN_ID'"

scope="${REC_SCOPE[$idx]}"
kind="${REC_KIND[$idx]}"
path="${REC_PATH[$idx]}"
action="${REC_ACTION[$idx]}"

if is_machine_scope "$scope"; then
  [[ $APPLY -eq 1 ]] ||
    die "$CLEAN_ID: machine-scope record '$path' requires --apply after reviewing the report"
  if [[ "$action" == "migrate" && $I_MIGRATED -eq 0 ]]; then
    echo "ERROR: $CLEAN_ID is a migrate record: its content must be carried over before the artifact goes." >&2
    echo "  successor: ${REC_SUCCESSOR[$idx]}" >&2
    echo "  Re-run with --i-migrated once that is done." >&2
    exit 2
  fi
  res_rc=0
  resolve_record_target "$idx" || res_rc=$?
  [[ $res_rc -eq 0 ]] || die "$CLEAN_ID: ${R_CONT_ERR:-$R_SKIP_REASON}"
  if ! present_at "$idx" "$R_TARGET"; then
    echo "check-retirements: $CLEAN_ID: nothing present at $path to clean." >&2
    exit 1
  fi
  emit_row "$idx"
  remove_machine_record "$idx"
  exit 0
fi

target=$(target_of "$path")
base=$(target_base "$path")

[[ $ROOT_IS_REPO -eq 1 || "$kind" != "file" ]] ||
  die "$CLEAN_ID: refusing to clean $path — $NOT_REPO_REASON ($ROOT); there it can be a live user-global file"

if [[ "$action" == "migrate" && $I_MIGRATED -eq 0 ]]; then
  echo "ERROR: $CLEAN_ID is a migrate record: its content must be carried over before the artifact goes." >&2
  echo "  successor: ${REC_SUCCESSOR[$idx]}" >&2
  echo "  Re-run with --i-migrated once that is done." >&2
  exit 2
fi

assert_target_inside_root() {
  local real_root real_parent
  real_root=$(cd "$base" 2>/dev/null && pwd -P) || die "cannot resolve root: $base"
  real_parent=$(cd "$(dirname -- "$target")" 2>/dev/null && pwd -P) || die "cannot resolve $path"
  case "$real_parent" in
    "$real_root" | "$real_root"/*) ;;
    *) die "refusing to remove $path — it resolves outside the repository root ($real_parent)" ;;
  esac
}

if ! present_at "$idx" "$target"; then
  if [[ "$kind" == "file" && -f "$target" && -n "${REC_CONTENT_MATCH[$idx]}" ]]; then
    echo "check-retirements: $CLEAN_ID: $path exists but its content no longer matches the record — the path is in use by something else; nothing to clean." >&2
  else
    echo "check-retirements: $CLEAN_ID: nothing present at $path to clean." >&2
  fi
  exit 1
fi

case "$kind" in
  file)
    assert_target_inside_root
    rm -f "$target" || die "could not remove $path — $locked_hint"
    echo "check-retirements: $CLEAN_ID: removed $path." >&2
    exit 0
    ;;
  dir)
    real_root=$(cd "$base" 2>/dev/null && pwd -P) || die "cannot resolve root: $base"
    real_target=$(cd "$target" 2>/dev/null && pwd -P) || die "cannot resolve $path"
    [[ "$real_target" != "$real_root" ]] || die "refusing to remove $path — it resolves to the repository root"
    case "$real_target" in
      "$real_root"/*) ;;
      *) die "refusing to remove $path — it resolves outside the repository root ($real_target)" ;;
    esac
    rm -rf "$target" || die "could not remove directory $path — $locked_hint"
    echo "check-retirements: $CLEAN_ID: removed directory $path." >&2
    exit 0
    ;;
  line | block)
    assert_target_inside_root
    match="${REC_MATCH[$idx]}"
    matched_lines=$(matching_line_nrs "$target" "$match" "${REC_HEADING[$idx]}")
    [[ -n "$matched_lines" ]] || {
      echo "check-retirements: $CLEAN_ID: no line of $path matches; nothing to clean." >&2
      exit 1
    }
    [[ "$kind" == "line" ]] || matched_lines=$(block_line_nrs "$target" "$matched_lines")
    ends_with_newline=1
    [[ -z "$(tail -c 1 "$target")" ]] || ends_with_newline=0
    dir=$(dirname "$target")
    tmp=$(mktemp "$dir/.check-retirements.XXXXXX") || die "could not create a temp file beside $path"
    cp -p "$target" "$tmp" 2>/dev/null || true
    if ! awk -v skip=" $matched_lines" -v nl="$ends_with_newline" '
    { if (index(skip, " " NR " ") > 0) next; kept[++k] = $0; at[k] = NR }
    END {
      for (i = 1; i <= k; i++) {
        printf "%s", kept[i]
        # Every line but the original last one had a newline after it; the
        # last one had it only if the file did.
        if (at[i] < NR || nl) printf "\n"
      }
    }' "$target" >"$tmp"; then
      rm -f "$tmp"
      die "could not rewrite $path — $locked_hint"
    fi
    if ! mv -f "$tmp" "$target"; then
      rm -f "$tmp"
      die "could not replace $path with the rewritten file — $locked_hint"
    fi
    removed=$(printf '%s' "$matched_lines" | wc -w | tr -d ' ')
    if [[ "$kind" == "block" ]] && ! grep -q '[^[:space:]]' "$target"; then
      rm -f "$target" || die "could not remove $path, left with no content — $locked_hint"
      echo "check-retirements: $CLEAN_ID: removed $removed line(s) from $path, then the file, which held nothing else." >&2
      exit 0
    fi
    echo "check-retirements: $CLEAN_ID: removed $removed line(s) from $path." >&2
    exit 0
    ;;
  *) die "unreachable kind: $kind" ;;
esac
