#!/bin/sh
# shellcheck shell=bash

# shellcheck disable=SC2034 # read by resolve-tool.sh
RT_PLUGIN=powershell-format
# shellcheck disable=SC2034 # read by resolve-tool.sh
RT_IDS=powershell
PSF_SETTINGS=PSScriptAnalyzerSettings.psd1
PSF_INSTALL='see https://learn.microsoft.com/powershell/scripting/install/installing-powershell'
PSF_INSTALL_MOD='pwsh -Command Install-Module PSScriptAnalyzer -Scope CurrentUser'
PSF_ANCHORS=() PSF_ANCHOR_ARGS=()
case "${BASH_SOURCE[0]}" in
  */*) PSF_HERE="${BASH_SOURCE[0]%/*}" ;;
  *) PSF_HERE=. ;;
esac

rt_wants() {
  case "$1" in
    .githooks/* | *$'\n'*) return 1 ;;
    *.ps1 | *.psm1 | *.psd1) return 0 ;;
    *) return 1 ;;
  esac
}

psf__walk() {
  local dir="$1"
  while :; do
    if [[ -f "$dir/$PSF_SETTINGS" ]]; then
      PSF_DIR="$dir"
      return 0
    fi
    [[ "$dir" == "$2" || "$dir" != */* ]] && return 1
    dir="${dir%/*}"
    [[ -n "$dir" ]] || return 1
  done
}

psf__detail() {
  local rel="${1#"$2"}"
  rel="${rel#/}"
  RT_DETAIL="config ${rel:+$rel/}$PSF_SETTINGS; binary pwsh on PATH"
}

# shellcheck disable=SC2034 # RT_* are read by resolve-tool.sh and the entries
rt_adapter() {
  local f="$2"
  [[ "$f" == /* || "$f" == [A-Za-z]:[\\/]* ]] || f="$3/$f"
  f="${f%/*}"
  psf__walk "$f" "$3" || return 1
  RT_ADAPTER=psscriptanalyzer RT_TOOL=pwsh RT_BIN=pwsh RT_DIR="$PSF_DIR" RT_INSTALL="$PSF_INSTALL"
  RT_CONFIGS="$PSF_SETTINGS"
  psf__detail "$PSF_DIR" "$3"
  # shellcheck disable=SC2016 # the command text sh -c expands, with RT_BIN, PSF_PS1 and the files
  RT_SCRIPT='"$RT_BIN" -NoProfile -NonInteractive -File "$PSF_PS1" '"$1"' "$@"'
}

# shellcheck disable=SC2034 # RT_* are read by resolve-tool.sh
rt_adapter_in_repo() {
  local f dir="$2"
  if [[ ! -f "$2/$PSF_SETTINGS" ]]; then
    f="$(git -C "$2" ls-files -- ":(glob)**/$PSF_SETTINGS" 2>/dev/null | head -1)"
    if [[ -z "$f" ]]; then
      RT_DETAIL="no $PSF_SETTINGS"
      return 1
    fi
    dir="$2/${f%/*}"
  fi
  RT_ADAPTER=psscriptanalyzer RT_TOOL=pwsh RT_BIN=pwsh
  psf__detail "$dir" "$2"
}

psf__has_cygpath() {
  case "${OSTYPE:-}" in
    msys* | cygwin* | win32) command -v cygpath >/dev/null 2>&1 ;;
    *) return 1 ;;
  esac
}

psf__anchor() {
  local d out line
  local -a dirs=() args=()
  PSF_ANCHORS=() PSF_ANCHOR_ARGS=()
  psf__has_cygpath || return 0
  for d in "$@"; do
    [[ -n "$d" && "$d" != *$'\n'* ]] && dirs+=("$d")
  done
  ((${#dirs[@]})) || return 0
  out="$(cygpath -m -- "${dirs[@]}" 2>/dev/null)" || return 0
  while IFS= read -r line; do
    args+=("$line")
  done <<<"$out"
  ((${#args[@]} == ${#dirs[@]})) || return 0
  PSF_ANCHORS=("${dirs[@]}") PSF_ANCHOR_ARGS=("${args[@]}")
}

psf__to_pwsh() {
  local i a
  PSF__P="$1"
  psf__has_cygpath || return 0
  for i in "${!PSF_ANCHORS[@]}"; do
    a="${PSF_ANCHORS[i]}"
    if [[ "$1" == "$a" ]]; then
      PSF__P="${PSF_ANCHOR_ARGS[i]}"
      return 0
    fi
    if [[ "$1" == "$a"/* ]]; then
      PSF__P="${PSF_ANCHOR_ARGS[i]%/}/${1#"$a"/}"
      return 0
    fi
  done
  PSF__P="$(cygpath -m "$1" 2>/dev/null)" || PSF__P="$1"
}

psf_init() {
  local common
  PSF_ROOT="$1"
  PSF_STATE=""
  common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  [[ -z "$common" ]] || PSF_STATE="$common/powershell-format"
  if [[ "$PSF_STATE" == [A-Za-z]:\\* ]] && command -v cygpath >/dev/null 2>&1; then
    PSF_STATE="$(cygpath -u "$PSF_STATE" 2>/dev/null || printf '%s' "$PSF_STATE")"
  fi
  [[ "$PSF_HERE" == /* || "$PSF_HERE" == [A-Za-z]:[\\/]* ]] || PSF_HERE="$PWD/$PSF_HERE"
  psf__anchor "$PSF_STATE" "$1" "$PSF_HERE" "${CHECKS_TMP:-}"
  PSF_STATE_ARG=""
  if [[ -n "$PSF_STATE" ]]; then
    psf__to_pwsh "$PSF_STATE"
    PSF_STATE_ARG="$PSF__P"
  fi
  psf__to_pwsh "$1"
  PSF_ROOT_ARG="$PSF__P"
  psf__to_pwsh "$PSF_HERE/psscriptanalyzer.ps1"
  PSF_PS1_ARG="$PSF__P"
  psf__path_without_9p
}

psf__path_without_9p() {
  local mnt type m d parts=() mounts=() keep=() tab="${PSF_MOUNTS:-/proc/self/mounts}"
  PSF_PATH="$PATH" PSF_BIN="${RT_BIN:-pwsh}"
  [[ -r "$tab" ]] || return 0
  while read -r _ mnt type _; do
    [[ "$type" == 9p ]] && mounts+=("$mnt")
  done <"$tab"
  ((${#mounts[@]})) || return 0
  IFS=: read -ra parts <<<"$PATH"
  for d in "${parts[@]}"; do
    for m in "${mounts[@]}"; do
      [[ "$d" == "$m" || "$d" == "$m"/* ]] && continue 2
    done
    keep+=("$d")
  done
  PSF_BIN="$(command -v "$PSF_BIN" 2>/dev/null || printf "%s" "$PSF_BIN")"
  PSF_PATH="$(
    IFS=:
    printf '%s' "${keep[*]}"
  )"
}

psf_settings_rel() {
  local rel="${RT_DIR#"$PSF_ROOT"}"
  rel="${rel#/}"
  printf '%s' "${rel:+$rel/}$PSF_SETTINGS"
}

psf_run() {
  local dir="$RT_DIR" rc ranges="" go="" settings
  RT_DIR="$1"
  shift
  if [[ -n "${PSF_RANGES:-}" ]]; then
    psf__to_pwsh "$PSF_RANGES"
    ranges="$PSF__P"
  fi
  if [[ -n "${PSF_GO:-}" ]]; then
    psf__to_pwsh "$PSF_GO"
    go="$PSF__P"
  fi
  psf__to_pwsh "$dir/$PSF_SETTINGS"
  settings="$PSF__P"
  PATH="$PSF_PATH" RT_BIN="$PSF_BIN" PSF_PS1="$PSF_PS1_ARG" PSSA_RANGES="$ranges" PSSA_GO="$go" \
    PSSA_SETTINGS="$settings" PSSA_REPO_ROOT="$PSF_ROOT_ARG" PSSA_STATE_BASE="$PSF_STATE_ARG" rt_run "$@"
  rc=$?
  RT_DIR="$dir"
  return "$rc"
}

psf_module_missing() {
  if checks_skip_listed PSScriptAnalyzer; then
    printf 'SKIPPED: PSScriptAnalyzer (missing)\n' >&2
    return 1
  fi
  if checks_is_agent; then
    printf 'FAIL: PSScriptAnalyzer missing. Install: %s\n' "$PSF_INSTALL_MOD" >&2
    printf 'To skip only while PSScriptAnalyzer is missing: git -c checks.skipmissing=PSScriptAnalyzer %s ...\n' "$(checks_git_verb)" >&2
    return 2
  fi
  printf 'NOTICE: PSScriptAnalyzer missing, so this check did not run. Install: %s\n' "$PSF_INSTALL_MOD" >&2
  return 1
}

psf_trust_notice() {
  local line verdict="" marker="" msg settings
  settings="$(psf_settings_rel)"
  while IFS= read -r line; do
    line="${line%$'\r'}"
    case "$line" in
      "PSSA_TRUST GATE "*)
        verdict=GATE
        marker="${line#PSSA_TRUST GATE }"
        ;;
      "PSSA_TRUST NOSTORE") verdict=NOSTORE ;;
      "PSSA_TRUST UNVERIFIABLE") verdict=UNVERIFIABLE ;;
      "PSSA_TRUST UNPINNABLE") verdict=UNPINNABLE ;;
      *) ;;
    esac
  done <"$1"
  msg="powershell-format trust gate: $2 skipped for files under $settings;"
  case "$verdict" in
    GATE)
      msg="$msg it loads repository rule modules and is not approved. Approval is the user's."
      if ! checks_is_agent && [[ -n "$PSF_STATE" && -n "$marker" ]]; then
        msg="$msg Review that file and every rule module it references, then run: mkdir -p '${PSF_STATE%/}/trust-approvals/$marker' (any change to them revokes the approval)."
      fi
      ;;
    UNVERIFIABLE) msg="$msg it cannot be verified free of repository rule modules, so $2 stays off." ;;
    UNPINNABLE) msg="$msg a rule module it references loads code no approval can pin, so $2 stays off." ;;
    *) msg="$msg it loads repository rule modules and there is no approval store, so $2 stays off." ;;
  esac
  printf '%s\n' "$msg" >&2
}

psf_stuck_rules() {
  sed -n -e 's/\r$//' -e '/^NOTICE: /p' "$1" >&2
}

psf_broken() {
  printf 'powershell-format: %s failed under %s:\n' "$2" "$(psf_settings_rel)" >&2
  sed -e 's/^PSSA_ERROR //' -e 's/\r$//' "$1" >&2
}
