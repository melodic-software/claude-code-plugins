#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

INVOCATION_CWD="$PWD"

cr_reply() {
  REPLY="$1"
  while [[ "$REPLY" == *$'\n' ]]; do REPLY="${REPLY%$'\n'}"; done
}

cr_anchor_path() {
  case "$1" in
    /* | ?:[\\/]*) cr_reply "$1" ;;
    *) cr_reply "$INVOCATION_CWD/$1" ;;
  esac
}

PATHS_FILE=""
EXCLUDE_FILE=""
ADDED_SINCE=""
REPO_DIR=""
AS_JSON=0
TARGETS=()

usage() {
  cat <<'EOF'
detect.sh -- emit comment-residue findings for /code-tidying:remove-comments audit.

Usage:
  detect.sh [--repo <dir>] [--json] <file>...
  detect.sh [--repo <dir>] [--json] --paths-file <file>
  detect.sh [--repo <dir>] [--json] [--exclude-from <file>] [<file>...]
  detect.sh [--repo <dir>] [--json] --added-since <base> [<file>...]
  detect.sh --help

Audits code files only (markdown is /audit-noise's territory and is skipped).
When no paths are given, audits the uncommitted code files of the repository
it runs in (from git status).

--repo <dir> runs git and target discovery inside <dir> (exits 2 if <dir> is
not a directory). Relative paths resolve against the original working directory
(or <dir> when absent there).

--json emits one JSON object containing findings, per-file counts, totals, and
notes instead of the default text format.

--exclude-from <file> skips targets matching a root-relative glob, one per line
(blank lines and lines starting with '#' are ignored) and reports how many.

--added-since <base> reports only comments on lines the branch adds against
the merge base of <base> and HEAD (added-lines.sh). With no paths it audits the
files that gained lines; with paths, only those of them that gained lines.

A file whose first 10 lines hold a comment or docstring line matching a line of the plugin's
scripts/generated-marker.ere (sync-managed, @generated, or a whole-file "do not edit"
notice) gets a "Note: upstream" line before its summary. Exit: 0 on audit, 2 on
unknown arguments, a missing --paths-file or --exclude-from file, a non-directory
--repo, or a base added-lines.sh refuses.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --paths-file | --exclude-from | --added-since | --repo)
      if [[ $# -lt 2 ]]; then
        echo "detect.sh: $1 requires a value" >&2
        exit 2
      fi
      case "$1" in
        --paths-file) PATHS_FILE="$2" ;;
        --exclude-from) EXCLUDE_FILE="$2" ;;
        --added-since) ADDED_SINCE="$2" ;;
        *) REPO_DIR="$2" ;;
      esac
      shift 2
      ;;
    --json)
      AS_JSON=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      TARGETS+=("$@")
      break
      ;;
    -*)
      echo "detect.sh: unknown arg '$1'" >&2
      exit 2
      ;;
    *)
      TARGETS+=("$1")
      shift
      ;;
  esac
done

if [[ -n "$REPO_DIR" ]]; then
  cr_anchor_path "$REPO_DIR"
  REPO_DIR="$REPLY"
  if [[ ! -d "$REPO_DIR" ]]; then
    echo "detect.sh: --repo is not a directory: $REPO_DIR" >&2
    exit 2
  fi
fi

cr_resolve_arg_path() {
  cr_anchor_path "$1"
  if [[ -n "$REPO_DIR" && ! -e "$REPLY" && -e "$REPO_DIR/$1" ]]; then
    cr_reply "$REPO_DIR/$1"
  fi
}

if [[ ${#TARGETS[@]} -gt 0 ]]; then
  for i in "${!TARGETS[@]}"; do
    cr_resolve_arg_path "${TARGETS[i]}"
    TARGETS[i]="$REPLY"
  done
fi
if [[ -n "$PATHS_FILE" ]]; then
  cr_resolve_arg_path "$PATHS_FILE"
  PATHS_FILE="$REPLY"
  if [[ ! -r "$PATHS_FILE" || -d "$PATHS_FILE" ]]; then
    echo "detect.sh: --paths-file file not found: $PATHS_FILE" >&2
    exit 2
  fi
fi
if [[ -n "$EXCLUDE_FILE" ]]; then
  cr_resolve_arg_path "$EXCLUDE_FILE"
  EXCLUDE_FILE="$REPLY"
  if [[ ! -f "$EXCLUDE_FILE" ]]; then
    echo "detect.sh: --exclude-from file not found: $EXCLUDE_FILE" >&2
    exit 2
  fi
fi

if [[ -n "$REPO_DIR" ]]; then
  cd "$REPO_DIR" || exit 2
fi

repo_root="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
if [[ -n "$repo_root" ]]; then
  cd "$repo_root" 2>/dev/null || true
fi

added_rows=""
if [[ -n "$ADDED_SINCE" ]]; then
  if [[ -z "$repo_root" ]]; then
    echo "detect.sh: --added-since needs a git repository" >&2
    exit 2
  fi
  added_rows="$("$SCRIPT_DIR/added-lines.sh" "$ADDED_SINCE")" || exit 2
  declare -A ADDED_FILES=()
  while IFS=$'\t' read -r a_start a_count a_path; do
    [[ -z "$a_path" ]] && continue
    if [[ ! "$a_start" =~ ^[0-9]+$ || ! "$a_count" =~ ^[0-9]+$ ]]; then
      echo "detect.sh: added-lines.sh printed a row that is not digits, tab, digits, tab, path" >&2
      exit 2
    fi
    ADDED_FILES["$a_path"]=1
  done <<<"$added_rows"
  if [[ ${#TARGETS[@]} -eq 0 && -z "$PATHS_FILE" ]]; then
    for a_path in "${!ADDED_FILES[@]}"; do TARGETS+=("$a_path"); done
  fi
fi

if [[ ${#TARGETS[@]} -eq 0 ]]; then
  if [[ -n "$PATHS_FILE" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line//$'\r'/}"
      [[ -z "$line" ]] && continue
      cr_resolve_arg_path "$line"
      TARGETS+=("$REPLY")
    done <"$PATHS_FILE"
  elif [[ -n "$repo_root" && -z "$ADDED_SINCE" ]]; then
    while IFS= read -r -d '' record; do
      [[ -z "$record" ]] && continue
      case "${record:0:2}" in
        [RC]? | ?[RC]) IFS= read -r -d '' _ || true ;;
        *) ;;
      esac
      local_path="${record:3}"
      [[ -n "$local_path" ]] && TARGETS+=("$local_path")
    done < <(git status --porcelain -z 2>/dev/null)
  fi
fi

HAVE_CYGPATH=0
command -v cygpath >/dev/null 2>&1 && HAVE_CYGPATH=1

cr_to_fs_path() {
  if [[ -z "$1" ]]; then
    return 0
  fi
  if [[ "$HAVE_CYGPATH" -eq 1 ]]; then
    cygpath -m "$1" 2>/dev/null || printf '%s' "$1"
  else
    printf '%s' "$1"
  fi
}

cr_python() {
  if command -v python3 >/dev/null 2>&1 && python3 -c '' >/dev/null 2>&1; then
    printf '%s' python3
  elif command -v python >/dev/null 2>&1 && python -c '' >/dev/null 2>&1; then
    printf '%s' python
  else
    echo "detect.sh: python3 or python is required" >&2
    return 2
  fi
}

PY="$(cr_python)" || exit 2

py_args=(
  "$(cr_to_fs_path "$SCRIPT_DIR/detect-comments.py")"
  --paired-targets
  --repo-root "$repo_root"
  --repo-root-fs "$(cr_to_fs_path "$repo_root")"
  --invocation-cwd "$INVOCATION_CWD"
  --invocation-cwd-fs "$(cr_to_fs_path "$INVOCATION_CWD")"
)
if [[ "$AS_JSON" -eq 1 ]]; then
  py_args+=(--json)
fi
if [[ -n "$EXCLUDE_FILE" ]]; then
  py_args+=(--exclude-from "$(cr_to_fs_path "$EXCLUDE_FILE")")
fi
if [[ -n "$ADDED_SINCE" ]]; then
  py_args+=(--has-added-rows --empty-note "no code file gained lines since the base")
else
  py_args+=(--empty-note "no code targets — pass code file paths or edit some tracked code files")
fi

{
  if [[ -n "$ADDED_SINCE" ]]; then
    printf '%s\0' "$added_rows"
  fi
  for target in ${TARGETS[@]+"${TARGETS[@]}"}; do
    if ((HAVE_CYGPATH)); then
      printf '%s\0%s\0' "$target" "$(cr_to_fs_path "$target")"
    else
      cr_reply "$target"
      printf '%s\0%s\0' "$target" "$REPLY"
    fi
  done
} | PYTHONUTF8=1 "$PY" "${py_args[@]}"
