#!/usr/bin/env bash
# Exit: 0 supported; 1 unsupported; 2 not checked (nothing measured).
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY

PREFIX="untracked-cache-probe."
ROOT=""
EXPLICIT_ROOT=0
REPO_ARG=""
JSON_OUT=0
SCRATCH=""
REPO_VOLUME=""
SCRATCH_VOLUME=""
VOLUMES_EMITTED=0

usage() {
  cat <<'USAGE'
untracked-cache-probe.sh [--repo <dir>] [--scratch-root <dir>] [--json]

  --repo <dir>           Repository working tree to probe. Default: current directory.
  --scratch-root <dir>   Where the scratch dir is created (disables automatic fallback).
                         Default: $TMPDIR or /tmp, falling back to
                         ${XDG_CACHE_HOME:-$HOME/.cache}/performance-probe when on the
                         same volume, else the repository's parent directory.
  --json                 Emit result as a JSON object instead of key=value lines.

Exit: 0 supported; 1 unsupported; 2 not checked.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --scratch-root)
      [[ $# -ge 2 ]] || {
        usage >&2
        exit 2
      }
      ROOT="$2"
      EXPLICIT_ROOT=1
      shift 2
      ;;
    --repo)
      [[ $# -ge 2 ]] || {
        usage >&2
        exit 2
      }
      REPO_ARG="$2"
      shift 2
      ;;
    --json)
      JSON_OUT=1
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

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

emit_volumes() {
  VOLUMES_EMITTED=1
  if ((JSON_OUT == 0)); then
    printf 'volume=%s\nscratch_volume=%s\n' "${REPO_VOLUME:-unknown}" "${SCRATCH_VOLUME:-unknown}"
  fi
}

not_checked() {
  local code="$1" reason="$2"
  if ((JSON_OUT)); then
    if ((VOLUMES_EMITTED)); then
      printf '{"result":"not-checked","reason_code":"%s","reason":"%s","volume":"%s","scratch_volume":"%s"}\n' \
        "$(json_escape "$code")" \
        "$(json_escape "$reason")" \
        "$(json_escape "${REPO_VOLUME:-unknown}")" \
        "$(json_escape "${SCRATCH_VOLUME:-unknown}")"
    else
      printf '{"result":"not-checked","reason_code":"%s","reason":"%s"}\n' \
        "$(json_escape "$code")" \
        "$(json_escape "$reason")"
    fi
  else
    printf 'result=not-checked\nreason_code=%s\nreason=%s\n' "$code" "$reason"
  fi
  exit 2
}

emit_outcome() {
  local status="$1" detail="$2"
  if ((JSON_OUT)); then
    printf '{"result":"%s","volume":"%s","scratch_volume":"%s","detail":"%s"}\n' \
      "$(json_escape "$status")" \
      "$(json_escape "${REPO_VOLUME:-unknown}")" \
      "$(json_escape "${SCRATCH_VOLUME:-unknown}")" \
      "$(json_escape "$detail")"
  else
    printf 'detail=%s\nresult=%s\n' "$detail" "$status"
  fi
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

strip_trailing_slashes() {
  local p="$1"
  while [[ "$p" == */ && "$p" != / ]]; do p="${p%/}"; done
  printf '%s' "$p"
}

is_root_path() {
  local p="$1"
  [[ -z "$p" || "$p" == / || "$p" =~ ^(/[A-Za-z]|[A-Za-z]:[/\\]?)$ ]]
}

nearest_existing_dir() {
  local p="$1" prev=""
  while [[ -n "$p" && ! -d "$p" ]]; do
    prev="$p"
    p="$(dirname "$p")"
    [[ "$p" != "$prev" ]] || break
  done
  [[ -d "$p" ]] && printf '%s' "$p"
}

normalize_path() {
  local raw="$1" is_abs=0 seg="" out=""
  [[ "$raw" == /* ]] && is_abs=1
  local -a parts=() stack=()
  local IFS='/'
  read -r -a parts <<<"$raw"
  for seg in "${parts[@]}"; do
    case "$seg" in
      '' | '.') continue ;;
      '..')
        if ((${#stack[@]} > 0)); then
          unset 'stack[${#stack[@]}-1]'
        elif ((is_abs == 0)); then
          stack+=('..')
        fi
        ;;
      *) stack+=("$seg") ;;
    esac
  done
  for seg in "${stack[@]}"; do
    out="${out:+$out/}$seg"
  done
  if ((is_abs)); then
    printf '/%s' "$out"
  else
    printf '%s' "${out:-.}"
  fi
}

resolve_existing_prefix() {
  local suffix="" cur="$1" prev="" base="" cur_phys=""
  while [[ -n "$cur" && ! -d "$cur" ]]; do
    base="$(basename "$cur")"
    suffix="/$base$suffix"
    prev="$cur"
    cur="$(dirname "$cur")"
    [[ "$cur" != "$prev" ]] || break
  done
  [[ -d "$cur" ]] || return 1
  cur_phys="$(cd "$cur" && pwd -P)" || return 1
  if [[ "$cur_phys" == / ]]; then
    printf '%s' "${suffix:-/}"
  else
    printf '%s%s' "$cur_phys" "$suffix"
  fi
}

resolve_phys_path() {
  local combined normalized
  combined="$(resolve_existing_prefix "$1")" || return 1
  normalized="$(normalize_path "$combined")"
  if [[ "$normalized" == "$combined" ]]; then
    printf '%s' "$normalized"
  else
    resolve_existing_prefix "$normalized"
  fi
}

is_inside_repo() {
  local dir_phys="$1" repo_phys="$2"
  [[ "$dir_phys/" == "$repo_phys/"* ]]
}

try_auto_candidate() {
  local cand="$1" allow_mkdir="$2"
  cand="$(strip_trailing_slashes "$cand")"
  is_root_path "$cand" && return 1

  local cand_phys
  cand_phys="$(resolve_phys_path "$cand")" || return 1
  cand_phys="$(strip_trailing_slashes "$cand_phys")"
  is_root_path "$cand_phys" && return 1
  is_inside_repo "$cand_phys" "$REPO_PHYS" && return 1

  local probe_dir="$cand_phys"
  if [[ ! -d "$cand_phys" ]]; then
    ((allow_mkdir)) || return 1
    probe_dir="$(nearest_existing_dir "$cand_phys")" || return 1
    [[ -n "$probe_dir" ]] || return 1
  fi

  local cand_vol
  cand_vol="$(volume_of "$probe_dir")"
  [[ -n "$cand_vol" && "$cand_vol" == "$REPO_VOLUME" ]] || return 1

  if [[ ! -d "$cand_phys" ]]; then
    mkdir -p "$cand_phys" 2>/dev/null || return 1
  fi
  [[ -d "$cand_phys" && -w "$cand_phys" ]] || return 1

  local created_phys
  created_phys="$(cd "$cand_phys" 2>/dev/null && pwd -P)" || return 1
  is_inside_repo "$created_phys" "$REPO_PHYS" && return 1
  cand_vol="$(volume_of "$created_phys")"
  [[ -n "$cand_vol" && "$cand_vol" == "$REPO_VOLUME" ]] || return 1

  ROOT="$created_phys"
  SCRATCH_VOLUME="$cand_vol"
  return 0
}

if ((EXPLICIT_ROOT)); then
  ROOT="$(strip_trailing_slashes "$ROOT")"
  if is_root_path "$ROOT"; then
    not_checked no-data "scratch root '$ROOT' is empty, / or a drive root; this check applies only when its scratch root (\$TMPDIR, else /tmp) is a directory below a root"
  fi
  [[ -d "$ROOT" ]] || not_checked no-data "scratch root '$ROOT' is not a directory; this check applies only when its scratch root (\$TMPDIR, else /tmp) is an existing directory"
fi

command -v git >/dev/null 2>&1 || not_checked no-data "git is not on PATH; this check applies only where git runs"
if [[ -n "$REPO_ARG" ]]; then
  [[ -d "$REPO_ARG" ]] || not_checked no-data "repository path '$REPO_ARG' is not a directory"
  REPO="$(git -C "$REPO_ARG" rev-parse --show-toplevel 2>/dev/null)" ||
    not_checked no-data "not inside a git working tree; run /performance:go-faster from inside the repository's working tree"
else
  REPO="$(git rev-parse --show-toplevel 2>/dev/null)" ||
    not_checked no-data "not inside a git working tree; run /performance:go-faster from inside the repository's working tree"
fi

REPO_PHYS="$(cd "$REPO" && pwd -P)"
REPO_VOLUME="$(volume_of "$REPO")"

if ((EXPLICIT_ROOT)); then
  ROOT_PHYS="$(cd "$ROOT" && pwd -P)"
  if is_inside_repo "$ROOT_PHYS" "$REPO_PHYS"; then
    not_checked no-data "scratch root '$ROOT' is inside the repository '$REPO'; this check applies only when its scratch root is outside the repository"
  fi
  SCRATCH_VOLUME="$(volume_of "$ROOT")"
  emit_volumes
  [[ -n "$REPO_VOLUME" && -n "$SCRATCH_VOLUME" ]] ||
    not_checked no-data "could not read the volume of '$REPO' or '$ROOT' with df; this check applies only where df reports both volumes"
  [[ "$REPO_VOLUME" == "$SCRATCH_VOLUME" ]] ||
    not_checked no-data "scratch root is on $SCRATCH_VOLUME, the repository on $REPO_VOLUME; this check applies only when its scratch root is on the repository's volume"
else
  PRIMARY_ROOT="$(strip_trailing_slashes "${TMPDIR:-/tmp}")"
  if [[ -z "$REPO_VOLUME" ]]; then
    SCRATCH_VOLUME=""
    [[ -d "$PRIMARY_ROOT" ]] && SCRATCH_VOLUME="$(volume_of "$PRIMARY_ROOT")"
    emit_volumes
    not_checked no-data "could not read the volume of '$REPO' or '$PRIMARY_ROOT' with df; this check applies only where df reports both volumes"
  fi

  CACHE_BASE="${XDG_CACHE_HOME:-${HOME:+$HOME/.cache}}"
  CACHE_CANDIDATE="${CACHE_BASE:+$CACHE_BASE/performance-probe}"
  PARENT_CANDIDATE="$(dirname "$REPO_PHYS")"

  if try_auto_candidate "$PRIMARY_ROOT" 0; then
    :
  elif [[ -n "$CACHE_CANDIDATE" ]] && try_auto_candidate "$CACHE_CANDIDATE" 1; then
    :
  elif try_auto_candidate "$PARENT_CANDIDATE" 0; then
    :
  else
    SCRATCH_VOLUME=""
    [[ -d "$PRIMARY_ROOT" ]] && SCRATCH_VOLUME="$(volume_of "$PRIMARY_ROOT")"
    emit_volumes
    not_checked no-data "no same-volume scratch root found outside '$REPO' (repo volume: $REPO_VOLUME, default scratch volume: ${SCRATCH_VOLUME:-unknown})"
  fi
  emit_volumes
fi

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
detail="$(tr '\n' ' ' <<<"$out" | sed 's/ *$//')"
case "$rc" in
  0)
    emit_outcome supported "$detail"
    exit 0
    ;;
  1)
    emit_outcome unsupported "$detail"
    exit 1
    ;;
  *) not_checked no-data "git update-index --test-untracked-cache exited $rc, which is neither supported (0) nor unsupported (1); this check applies only where git answers one of those" ;;
esac
