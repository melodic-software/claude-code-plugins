#!/bin/sh
# GENERATED from lib/git-hooks/resolve-tool.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

RT_PLUGIN="${RT_PLUGIN:-}"
RT_IDS="${RT_IDS:-}"
RT_ROOT=""
# Chunks stay under the 32,767-character Windows command line:
# https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw
RT__ARGMAX=24000

rt__here="${BASH_SOURCE[0]%/*}"
if [[ ! -f "$rt__here/ecosystem-org-record.sh" ]]; then
  if [[ -f "$rt__here/../../reference/ecosystem-org-record.sh" ]]; then
    rt__here="$rt__here/../../reference"
  else
    rt__abs="$(cd "$rt__here" 2>/dev/null && pwd)"
    rt__found=""
    case "$rt__abs" in
      */.git | */.git/*) ;;
      */lib/git-hooks)
        rt__parent=""
        rt__prefix="${rt__abs%/lib/git-hooks}"
        if [[ "$rt__prefix" == */plugins/* ]]; then
          rt__tail="${rt__prefix##*/plugins/}"
          [[ "$rt__tail" != */* ]] && rt__parent="${rt__prefix%/plugins/*}"
        else
          rt__parent="$rt__prefix"
        fi
        if [[ -n "$rt__parent" && -f "$rt__parent/lib/git-hooks/resolve-tool.sh" &&
          (-f "$rt__parent/scripts/plugin-bundles.txt" || -d "$rt__parent/scripts/plugin-bundles.d" || "$rt__abs" == "$rt__parent/lib/git-hooks") &&
          -f "$rt__parent/docs/contracts/ecosystem-resolution/ecosystem-org-record.sh" ]]; then
          rt__found="$rt__parent/docs/contracts/ecosystem-resolution"
        fi
        unset rt__parent rt__prefix rt__tail
        ;;
      *) ;;
    esac
    if [[ -n "$rt__found" ]]; then
      rt__here="$rt__found"
    else
      printf 'resolve-tool.sh: missing ecosystem-org-record.sh beside %s; reinstall or reassemble the plugin\n' "$rt__here" >&2
      exit 1
    fi
    unset rt__abs rt__found
  fi
fi
# shellcheck source=docs/contracts/ecosystem-resolution/ecosystem-org-record.sh
. "$rt__here/ecosystem-org-record.sh" || exit 1

rt__reset() {
  RT_SOURCE=none RT_SCRIPT="" RT_DIR="" RT_TOOL="" RT_BIN="" RT_INSTALL=""
  RT_ADAPTER="" RT_CONFIGS="" RT_DETAIL=""
}
rt__reset

rt_git() {
  if declare -F hook::git_untrusted >/dev/null; then hook::git_untrusted "$@"; else git "$@"; fi
}

rt_resolve() {
  rt__reset
  RT_ROOT="$3"
  if declare -F rt_adapter >/dev/null && rt_adapter "$2" "$1" "$3"; then
    RT_SOURCE="adapter:$RT_ADAPTER"
  fi
  return 0
}

rt_group() {
  local concern="$1" root="$2" f key i found
  shift 2
  RT_GN=0
  RT_G_KEY=() RT_G_SCRIPT=() RT_G_DIR=() RT_G_TOOL=() RT_G_BIN=()
  RT_G_INSTALL=() RT_G_CONFIGS=() RT_G_SOURCE=() RT_G_FILES=()
  for f in "$@"; do
    rt_resolve "$f" "$concern" "$root"
    [[ "$RT_SOURCE" == adapter:* ]] || continue
    key="$RT_SOURCE|$RT_DIR|$RT_BIN|$RT_SCRIPT"
    found=""
    for i in "${!RT_G_KEY[@]}"; do
      [[ "${RT_G_KEY[i]}" == "$key" ]] && found="$i" && break
    done
    if [[ -z "$found" ]]; then
      found=$RT_GN
      RT_GN=$((RT_GN + 1))
      RT_G_KEY[found]="$key" RT_G_SOURCE[found]="$RT_SOURCE" RT_G_SCRIPT[found]="$RT_SCRIPT"
      RT_G_DIR[found]="$RT_DIR" RT_G_TOOL[found]="$RT_TOOL" RT_G_BIN[found]="$RT_BIN"
      RT_G_INSTALL[found]="$RT_INSTALL" RT_G_CONFIGS[found]="$RT_CONFIGS"
      RT_G_FILES[found]=""
    fi
    RT_G_FILES[found]+="$f"$'\x1f'
  done
}

rt_use() {
  local f rest
  RT_SOURCE="${RT_G_SOURCE[$1]}" RT_SCRIPT="${RT_G_SCRIPT[$1]}" RT_DIR="${RT_G_DIR[$1]}"
  RT_TOOL="${RT_G_TOOL[$1]}" RT_BIN="${RT_G_BIN[$1]}" RT_INSTALL="${RT_G_INSTALL[$1]}"
  RT_CONFIGS="${RT_G_CONFIGS[$1]}"
  RT_FILES=()
  rest="${RT_G_FILES[$1]}"
  while [[ -n "$rest" ]]; do
    f="${rest%%$'\x1f'*}"
    rest="${rest#*$'\x1f'}"
    RT_FILES+=("$f")
  done
}

rt__arg() {
  local abs="$1"
  [[ "$abs" == /* || "$abs" == [A-Za-z]:[\\/]* ]] || abs="$PWD/$abs"
  [[ "$abs" == "$RT_DIR/"* ]] && abs="${abs#"$RT_DIR/"}"
  [[ "$abs" == -* ]] && abs="./$abs"
  RT__A="$abs"
}

rt_run() {
  local f a size=0 status=0 rc chunk=()
  local args=()
  for f in "$@"; do
    rt__arg "$f"
    args+=("$RT__A")
  done
  for a in "${args[@]}" ""; do
    if [[ -z "$a" ]] || ((size + ${#a} + 1 > RT__ARGMAX && ${#chunk[@]})); then
      if ((${#chunk[@]})); then
        (cd "$RT_DIR" && RT_BIN="$RT_BIN" sh -c "$RT_SCRIPT" sh "${chunk[@]}")
        rc=$?
        ((rc > status)) && status=$rc
      fi
      chunk=() size=0
    fi
    [[ -n "$a" ]] && chunk+=("$a") && size=$((size + ${#a} + 1))
  done
  return "$status"
}

rt__finding() {
  local line="${1%$'\r'}" drive="" path rel
  RT__F=""
  if [[ "$line" =~ ^[A-Za-z]:[\\/] ]]; then
    drive="${line:0:2}" line="${line:2}"
  fi
  [[ "$line" =~ ^([^:]+):([0-9]+)(:[0-9]+)?:[[:space:]]?(.*)$ ]] || return 0
  path="$drive${BASH_REMATCH[1]}"
  path="${path//\\//}"
  path="${path#./}"
  if [[ "$path" == /* || "$path" == [A-Za-z]:/* ]]; then
    rel="${path#"$RT_ROOT/"}"
  elif [[ "$RT_DIR" == "$RT_ROOT" || -z "$RT_DIR" ]]; then
    rel="$path"
  else
    rel="${RT_DIR#"$RT_ROOT/"}/$path"
  fi
  RT__F="$rel:${BASH_REMATCH[2]}: ${BASH_REMATCH[4]}"
}

rt_normalize() {
  local line found=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    rt__finding "$line"
    [[ -n "$RT__F" ]] && found=1 && printf '%s\n' "$RT__F"
  done <"$1"
  if (($2 != 0 && ! found)); then
    printf '%s: %s exited %s and reported no <path>:<line> finding, so the change was not checked:\n' \
      "${RT_PLUGIN:-lint}" "${RT_TOOL:-the linter}" "$2" >&2
    cat "$1" >&2
    return 3
  fi
  return 0
}

rt_lint() {
  local out status tmp="${CHECKS_TMP:-}" own=""
  if [[ -z "$tmp" ]]; then
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/rt.XXXXXX")" || return 3
    own=1
  fi
  out="$tmp/rt-lint.$$"
  rt_run "$@" >"$out" 2>&1
  rt_normalize "$out" "$?"
  status=$?
  rm -f "$out"
  [[ -n "$own" ]] && rm -rf "$tmp"
  return "$status"
}

rt_convention_value() {
  convention_value "$3" 2>/dev/null <"$1/docs/conventions/$2"
}

rt_standards_file() {
  if [[ "${RT__STD_FOR:-}" != "$1|$2" ]]; then
    RT__STD_FOR="$1|$2" RT__STD_FILE=""
    if ! read_work_tree_org_name "$1"; then
      printf '%s: %s in %s was not read, so this check lacks the organization configuration: %s.\n' \
        "${RT_PLUGIN:-lint}" "$ORG_NAMED_IN" "$(printf '%q' "$1")" "$(org_unread_name_cause)" >&2
    elif RT__STD_DIR="$(standards_checkout "$ORG_REPOSITORY")"; then
      rt__read_standards_file "$RT__STD_DIR" "$2" "$ORG_REPOSITORY"
    fi
  fi
  RT_STANDARDS_FILE="$RT__STD_FILE"
  [[ -n "$RT_STANDARDS_FILE" ]]
}

rt__blob() {
  RT__BLOB_ID=""
  RT__BLOB="$(org_git "$1" cat-file --batch <<<"$2")"
  [[ "${RT__BLOB%%$'\n'*}" =~ ^([0-9a-f]+)\ blob\ [0-9]+ ]] || return 1
  RT__BLOB_ID="${BASH_REMATCH[1]}"
  if [[ "$RT__BLOB" == *$'\n'* ]]; then RT__BLOB="${RT__BLOB#*$'\n'}"; else RT__BLOB=""; fi
}

rt__read_standards_file() {
  local ref=refs/remotes/origin/HEAD branch="" ORG_CLONE="$1" ORG_FILE="" RT__BLOB RT__BLOB_ID=""
  if [[ -e "$1/.git" ]] && ! rt__blob "$1" "$ref:$2"; then
    ref="$(org_default_branch "$1")"
    branch="$(org_git "$1" rev-parse --verify --quiet "$ref^{commit}")"
    [[ -z "$branch" ]] || rt__blob "$1" "$ref:$2"
  fi
  if [[ -n "$RT__BLOB_ID" ]]; then
    if export_org_file "$RT__BLOB_ID" "${2##*/}" "$RT__BLOB"; then
      RT__STD_FILE="$ORG_FILE"
      return
    fi
    rt__standards_note "$1" "$2" "$ref" "no copy of it can be written, neither in the git folder of that clone nor in $(printf '%q' "$(org_temp_exports)"). Fix: make one of the two writable for this process"
  elif [[ -z "$branch" && -e "$1/.git" ]] && ! org_git "$1" rev-parse --git-dir >/dev/null; then
    rt__standards_note "$1" "$2" "$ref" "Git cannot read that clone. Fix: clear the error that git -C $(printf '%q' "$1") status prints"
  elif [[ ! -f "$1/$2" && -z "$branch" ]]; then
    return 0
  elif [[ -z "$branch" && -n "${STANDARDS_DIR:-}" ]]; then
    RT__STD_FILE="$1/$2"
  elif [[ -z "$branch" ]]; then
    rt__standards_note "$1" "$2" "$ref" "that folder has no such branch. Fix: move the folder away, then run ghq get $3"
  elif [[ -n "$(org_git "$1" ls-tree "$ref" -- "$2" || echo unreadable)" ]]; then
    rt__standards_note "$1" "$2" "$ref" "this partial clone lacks it. Fix: git -C $(printf '%q' "$1") grep -c '' ${ref#refs/remotes/} -- $2, which downloads it"
  elif [[ -f "$1/$2" ]]; then
    rt__standards_note "$1" "$2" "$ref" "that clone has it only as a checked-out file. Fix: merge it in the standards repository, then in that clone run $ORG_FETCH"
  fi
}

rt__standards_note() {
  printf '%s: %s at %s of %s was not read, so this check lacks the organization configuration: %s. An edited or copied file there is not a fix: only that branch is read.\n' \
    "${RT_PLUGIN:-lint}" "$2" "${3#refs/remotes/}" "$(printf '%q' "$1")" "$4" >&2
}

rt_found() {
  if [[ "$1" == */* ]]; then
    [[ -x "$1" ]]
  else
    command -v "$1" >/dev/null 2>&1
  fi
}

rt_require() {
  rt_found "$RT_BIN" && return 0
  if checks_skip_listed "$RT_TOOL"; then
    printf 'SKIPPED: %s (missing)\n' "$RT_TOOL" >&2
    return 1
  fi
  if checks_is_agent; then
    printf 'FAIL: %s missing. Install: %s\n' "$RT_TOOL" "$RT_INSTALL" >&2
    printf 'To skip only while %s is missing: git -c checks.skipmissing=%s %s ...\n' "$RT_TOOL" "$RT_TOOL" "$(checks_git_verb)" >&2
    return 2
  fi
  printf 'NOTICE: %s missing, so this check did not run. Install: %s\n' "$RT_TOOL" "$RT_INSTALL" >&2
  return 1
}

rt__record_note() {
  local id
  RT__NOTE=""
  for id in $RT_IDS; do
    { [[ -f "$1/automation.json" ]] && command -v jq >/dev/null 2>&1 &&
      jq -e --arg id "$id" '(.conventions.ecosystems // {}) | (type == "object") and has($id)' "$1/automation.json" >/dev/null 2>&1; } ||
      [[ -f "$1/docs/conventions/ecosystems/$id.yaml" || -f "$1/docs/conventions/ecosystems/$id.local.yaml" ||
        -f "$1/.claude/ecosystems/$id.yaml" || -f "$1/.claude/ecosystems/$id.local.yaml" ||
        -f "${HOME:-}/.claude/ecosystems/$id.yaml" ]] ||
      { find_org_records "$1" && list_org_records "$1" "$id"; } >/dev/null 2>&1 || continue
    RT__NOTE+="${RT__NOTE:+; }the $id record is not run by hooks; /toolchain:lint and /toolchain:check run it"
  done
}

rt_print() {
  local concern="$1" root="$2" f found tool detail
  rt__record_note "$root"
  if (($# > 2)); then
    shift 2
    for f in "$@"; do
      rt_resolve "$f" "$concern" "$root"
      found=n/a tool=""
      if [[ "$RT_SOURCE" == adapter:* ]]; then
        tool="$RT_TOOL" found=no
        rt_found "$RT_BIN" && found=yes
      fi
      detail="$RT_DETAIL"
      [[ -n "$RT__NOTE" ]] && detail="${detail:+$detail; }$RT__NOTE"
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$RT_PLUGIN" "$concern" "$RT_SOURCE" "$tool" "$found" "$detail"
    done
    return 0
  fi
  rt__reset
  RT_ROOT="$root"
  local source=none
  if declare -F rt_adapter_in_repo >/dev/null && rt_adapter_in_repo "$concern" "$root"; then
    source="adapter:$RT_ADAPTER" tool="$RT_TOOL" found=no
    rt_found "$RT_BIN" && found=yes
  else
    tool="" found=n/a
  fi
  detail="$RT_DETAIL"
  [[ -n "$RT__NOTE" ]] && detail="${detail:+$detail; }$RT__NOTE"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$RT_PLUGIN" "$concern" "$source" "$tool" "$found" "$detail"
}
