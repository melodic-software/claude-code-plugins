#!/usr/bin/env bash
# Exit: 0 supported; 1 unsupported; 2 not checked (nothing measured).
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY

PREFIX="untracked-cache-probe."
ROOT="${TMPDIR:-/tmp}"
ROOT_GIVEN=0
REPO_ARG="."
JSON=0
SCRATCH=""
FIELDS=()

usage() {
  cat <<'USAGE'
untracked-cache-probe.sh [--scratch-root <dir>] [--repo <dir>] [--json]

  --scratch-root <dir>   Where the scratch dir is created. Default: $TMPDIR, else /tmp; when
                         that is on another volume than the repository, the repository's git dir.
  --repo <dir>           The repository to probe. Default: the working directory.
  --json                 Print one JSON object of the result fields instead of key=value lines.

Exit: 0 supported; 1 unsupported; 2 not checked.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --scratch-root | --repo)
      [[ $# -ge 2 ]] || {
        usage >&2
        exit 2
      }
      if [[ "$1" == --repo ]]; then
        REPO_ARG="$2"
      else
        ROOT="$2"
        ROOT_GIVEN=1
      fi
      shift 2
      ;;
    --json)
      JSON=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
done

say() {
  if ((JSON)); then
    FIELDS+=("$1" "$2")
  else
    printf '%s=%s\n' "$1" "$2"
  fi
}

json_str() {
  local s
  s="$(printf '%s' "$1" | LC_ALL=C tr -d '\000-\010\013\014\016-\037')"
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\t'/\\t}
  s=${s//$'\n'/\\n}
  s=${s//$'\r'/\\r}
  printf '"%s"' "$s"
}

finish() {
  if ((JSON)); then
    local i sep=""
    printf '{'
    for ((i = 0; i < ${#FIELDS[@]}; i += 2)); do
      printf '%s"%s":%s' "$sep" "${FIELDS[i]}" "$(json_str "${FIELDS[i + 1]}")"
      sep=","
    done
    printf '}\n'
  fi
  exit "$1"
}

not_checked() {
  say result not-checked
  say reason_code "$1"
  say reason "$2"
  finish 2
}

# Removes only the dir this run created, by its explicit path under the root.
# shellcheck disable=SC2329  # invoked by the EXIT trap
cleanup() {
  if [[ -n "$SCRATCH" && -n "$ROOT" && "$SCRATCH" == "$ROOT/$PREFIX"* && -d "$SCRATCH" ]]; then
    rm -rf -- "$SCRATCH"
  fi
}
trap cleanup EXIT

volume_of() {
  df -P "$1" 2>/dev/null | awk 'NR == 2 { print $1 }'
}

while [[ "$ROOT" == */ && "$ROOT" != / ]]; do ROOT="${ROOT%/}"; done
if [[ -z "$ROOT" || "$ROOT" == / || "$ROOT" =~ ^(/[A-Za-z]|[A-Za-z]:[/\\]?)$ ]]; then
  not_checked no-data "scratch root '$ROOT' is empty, / or a drive root; this check applies only when its scratch root (\$TMPDIR, else /tmp) is a directory below a root"
fi
[[ -d "$ROOT" ]] || not_checked no-data "scratch root '$ROOT' is not a directory; this check applies only when its scratch root (\$TMPDIR, else /tmp) is an existing directory"

command -v git >/dev/null 2>&1 || not_checked no-data "git is not on PATH; this check applies only where git runs"
[[ -d "$REPO_ARG" ]] || not_checked no-data "--repo '$REPO_ARG' is not a directory; pass the repository's working tree"
REPO="$(git -C "$REPO_ARG" rev-parse --show-toplevel 2>/dev/null)" ||
  not_checked no-data "'$REPO_ARG' is not inside a git working tree; run /performance:go-faster from inside the repository's working tree, or pass it as --repo"

ROOT_PHYS="$(cd "$ROOT" && pwd -P)"
REPO_PHYS="$(cd "$REPO" && pwd -P)"
[[ "$ROOT_PHYS/" != "$REPO_PHYS/"* ]] ||
  not_checked no-data "scratch root '$ROOT' is inside the repository '$REPO'; this check applies only when its scratch root is outside the repository"

REPO_VOLUME="$(volume_of "$REPO")"
SCRATCH_VOLUME="$(volume_of "$ROOT")"
if ((!ROOT_GIVEN)) && [[ -n "$REPO_VOLUME" && -n "$SCRATCH_VOLUME" && "$REPO_VOLUME" != "$SCRATCH_VOLUME" ]] &&
  git_dir="$(git -C "$REPO" rev-parse --absolute-git-dir 2>/dev/null)" && git_dir="$(cd "$git_dir" && pwd -P)"; then
  ROOT="$git_dir"
  SCRATCH_VOLUME="$(volume_of "$ROOT")"
fi
say volume "${REPO_VOLUME:-unknown}"
say scratch_volume "${SCRATCH_VOLUME:-unknown}"
say scratch_root "$ROOT"
[[ -n "$REPO_VOLUME" && -n "$SCRATCH_VOLUME" ]] ||
  not_checked no-data "could not read the volume of '$REPO' or '$ROOT' with df; this check applies only where df reports both volumes"
[[ "$REPO_VOLUME" == "$SCRATCH_VOLUME" ]] ||
  not_checked no-data "scratch root is on $SCRATCH_VOLUME, the repository on $REPO_VOLUME; this check applies only when its scratch root is on the repository's volume"

if ! SCRATCH="$(mktemp -d "$ROOT/${PREFIX}XXXXXX" 2>&1)"; then
  error="$SCRATCH"
  SCRATCH=""
  not_checked refused-by-guard "could not create a scratch dir under '$ROOT': $error; this check applies only where a scratch dir can be created there; git update-index --test-untracked-cache tests it separately, outside go-faster"
fi

if ! init_out="$(cd "$SCRATCH" && git init -q . 2>&1)"; then
  not_checked no-data "git init in the scratch dir failed: $init_out; this check applies only where git can create a repository in its scratch root"
fi
# --test-untracked-cache tests only the working directory it runs in, so it runs in the scratch repository:
# https://git-scm.com/docs/git-update-index#Documentation/git-update-index.txt---test-untracked-cache
out="$(cd "$SCRATCH" && git update-index --test-untracked-cache 2>&1)"
rc=$?
say detail "$(tr '\n' ' ' <<<"$out" | sed 's/ *$//')"
case "$rc" in
  0)
    say result supported
    finish 0
    ;;
  1)
    say result unsupported
    finish 1
    ;;
  *) not_checked no-data "git update-index --test-untracked-cache exited $rc, which is neither supported (0) nor unsupported (1); this check applies only where git answers one of those" ;;
esac
