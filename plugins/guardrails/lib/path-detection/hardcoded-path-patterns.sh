# shellcheck shell=bash source-path=SCRIPTDIR/../../path-detection

hpp_patterns="${BASH_SOURCE[0]%/*}/machine-path-patterns.sh"
[[ -s "$hpp_patterns" || ! -d "${BASH_SOURCE[0]%/*}/../../path-detection" ]] ||
  hpp_patterns="${BASH_SOURCE[0]%/*}/../../path-detection/machine-path-patterns.sh"
if [[ ! -s "$hpp_patterns" ]]; then
  printf 'hardcoded-path-patterns: machine-path-patterns.sh is missing or empty in %s, so this check did not run. Fix: restore it from Git or run the sync that writes it; for an installed or fetched hook, repeat the install with --force (lefthook install --force for a folder in lefthook-remotes); for an installed plugin, uninstall that plugin and install it again. Not a fix: skipping the hook or writing the file by hand.\n' \
    "$(cd "${hpp_patterns%/*}" && pwd)" >&2
  return 1
fi
# shellcheck source=machine-path-patterns.sh
source "$hpp_patterns" || return 1

hpp::_root_name_to() {
  local __hpp_text=${2//\\//}
  __hpp_text=${__hpp_text%/}
  printf -v "$1" '%s' "${__hpp_text##*/}"
}

hpp::prefilter() {
  HPP_GATE=grep HPP_GATE_ROOT=""
  local content="$1" project_root="${2:-}" hpp_lc_set=${LC_ALL+x} hpp_lc=${LC_ALL-} hpp_nc=0
  local hpp_non_ascii=$'[!\x01-\x7f]' hpp_non_ascii_nl=$'[!\x01-\x09\x0b-\x7f]'
  [[ -z "$project_root" ]] || hpp::_root_name_to HPP_GATE_ROOT "$project_root"
  local hpp_attr=r
  if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 404)); then
    case $- in
      *u*)
        set +u
        eval 'hpp_attr=${LC_ALL@a}'
        set -u
        ;;
      *) eval 'hpp_attr=${LC_ALL@a}' ;;
    esac
  fi
  if [[ $hpp_attr != *r* ]]; then
    LC_ALL=C
    case $content in
      *Users* | */home/* | *repos* | *Repos* | *projects* | *Projects* | *dev* | *Dev*) HPP_GATE=scan ;;
      *$hpp_non_ascii*) ;;
      *)
        case $HPP_GATE_ROOT in
          *$hpp_non_ascii_nl*) ;;
          "") HPP_GATE=clean ;;
          *)
            shopt -q nocasematch && hpp_nc=1
            shopt -s nocasematch
            HPP_GATE=clean
            [[ $content == *"$HPP_GATE_ROOT"* ]] && HPP_GATE=scan
            ((hpp_nc)) || shopt -u nocasematch
            ;;
        esac
        ;;
    esac
    { if [[ -n "$hpp_lc_set" ]]; then LC_ALL=$hpp_lc; else unset LC_ALL; fi; } 2>/dev/null
  fi
}

HPP_POSIX_BOUNDARY="(^|[[:space:]\"'\`(=:]|file://)"

HPP_UPPER=ABCDEFGHIJKLMNOPQRSTUVWXYZ
HPP_LOWER=abcdefghijklmnopqrstuvwxyz

hpp::_lowercase_to() {
  local __hpp_text=$2 __hpp_i
  [[ $__hpp_text == *[[:upper:]]* ]] && for ((__hpp_i = 0; __hpp_i < 26; __hpp_i++)); do
    __hpp_text=${__hpp_text//${HPP_UPPER:__hpp_i:1}/${HPP_LOWER:__hpp_i:1}}
  done
  printf -v "$1" '%s' "$__hpp_text"
}

hpp::_path_context() {
  local name
  HPP_CONTEXT=""
  hpp::_lowercase_to name "$1"
  case "$name" in
    *.ps1 | *.psm1 | *.psd1 | *.cmd | *.bat | *.reg | */scripts/windows/* | */tests/windows/* | *-windows.* | *-win32.*)
      HPP_CONTEXT+=w
      ;;
    *) ;;
  esac
  case "$name" in
    */scripts/macos/* | *-macos.* | *-osx.* | *-darwin.*) HPP_CONTEXT+=m ;;
    *) ;;
  esac
  case "$name" in
    */scripts/linux/* | *-linux.*) HPP_CONTEXT+=l ;;
    *) ;;
  esac
}

hpp::_root_candidates() {
  local root_fwd root_bslash root_escaped candidate
  root_fwd=${1//\\//}
  root_fwd=${root_fwd%/}
  root_bslash=${root_fwd//\//\\}
  root_escaped=${root_bslash//\\/\\\\}
  HPP_ROOT_CANDIDATES=()
  for candidate in "$root_fwd" "$root_bslash" "$root_escaped"; do
    [[ -z "$candidate" ]] || HPP_ROOT_CANDIDATES+=("$candidate")
  done
}

HPP_LINUX_EXEMPT=('/ho''me/runner' '/ho''me-runner' '/ho''me/node' '/ho''me-node' '/ho''me/vscode' '/ho''me-vscode')

hpp::_has_any_exempt() {
  local text="$1"
  shift
  while (($# > 1)); do
    [[ "$text" == *"$1"* ]] && return 0
    shift 2
  done
  return 1
}

hpp::_drop_exempt() {
  local cands="$1" regex="$2" keep any=0 exempt defused
  local -a sed_args=(-e 's|^[0-9]*:||')
  shift 2
  while (($# > 1)); do
    exempt="$1" defused="$2"
    shift 2
    [[ "$cands" == *"$exempt"* ]] || continue
    any=1
    sed_args+=(-e "s|${exempt}\([^A-Za-z0-9._-]\)|${defused}\1|g" -e "s|${exempt}\$|${defused}|")
  done
  if ((! any)); then
    printf '%s\n' "$cands" | head -3
    return 0
  fi
  keep=$(printf '%s\n' "$cands" |
    sed "${sed_args[@]}" |
    grep -nE "$regex" 2>/dev/null | cut -d: -f1 | head -3) || true
  printf '%s\n' "$cands" | awk -v keep="$keep" '
    BEGIN { n = split(keep, a, "\n"); for (i = 1; i <= n; i++) k[a[i]] = 1 }
    k[NR]' | head -3
}

hpp::scan_text() {
  local content="$1" project_root="${2:-}" file_path="${3:-}"
  local violations="" match cands re nl=$'\n'

  hpp::prefilter "$content" "$project_root"
  local hpp_gate=$HPP_GATE gate_root=$HPP_GATE_ROOT
  [[ $hpp_gate == clean ]] && return 0
  if [[ $hpp_gate == grep ]] && ! grep -qE -- 'Users|/home/|repos|Repos|projects|Projects|dev|Dev' < <(printf '%s' "$content") 2>/dev/null; then
    if [[ -z "$gate_root" ]] || ! grep -qFi -- "$gate_root" < <(printf '%s' "$content") 2>/dev/null; then
      return 0
    fi
  fi

  hpp::_path_context "${file_path//\\//}"

  if [[ $HPP_CONTEXT != *w* ]]; then
    match=$(printf '%s' "$content" | grep -nE "$HPP_WIN_USER_BODY" 2>/dev/null | head -3)
    [[ -n "$match" ]] && violations+="Windows user path detected:${nl}${match}${nl}${nl}"
  fi

  if [[ $HPP_CONTEXT != *m* ]]; then
    re="${HPP_POSIX_BOUNDARY}${HPP_MACOS_USER_BODY}"
    cands=$(printf '%s' "$content" | grep -nE "$re" 2>/dev/null | grep -vE '[A-Za-z]:[/\\]') || true
    if [[ -n "$cands" ]]; then
      match=$(hpp::_drop_exempt "$cands" "$re" '/Use''rs/Shared' '/Use''rs-Shared')
      [[ -n "$match" ]] && violations+="macOS user path detected:${nl}${match}${nl}${nl}"
    fi
  fi

  if [[ $HPP_CONTEXT != *l* ]]; then
    re="${HPP_POSIX_BOUNDARY}${HPP_LINUX_USER_BODY}"
    cands=$(printf '%s' "$content" | grep -nE "$re" 2>/dev/null) || true
    if [[ -n "$cands" ]]; then
      match=$(hpp::_drop_exempt "$cands" "$re" "${HPP_LINUX_EXEMPT[@]}")
      [[ -n "$match" ]] && violations+="Linux user path detected:${nl}${match}${nl}${nl}"
    fi
  fi

  if [[ $HPP_CONTEXT != *w* ]]; then
    match=$(printf '%s' "$content" | grep -nE "$HPP_WIN_REPO_BODY" 2>/dev/null | head -3)
    [[ -n "$match" ]] && violations+="Windows repo path detected:${nl}${match}${nl}${nl}"

    match=$(printf '%s' "$content" | grep -nE "$HPP_ESCAPED_WIN_REPO_BODY" 2>/dev/null | head -3)
    [[ -n "$match" ]] && violations+="Escaped Windows repo path detected:${nl}${match}${nl}${nl}"
  fi

  if [[ -n "$project_root" ]]; then
    local candidate
    hpp::_root_candidates "$project_root"
    for candidate in ${HPP_ROOT_CANDIDATES[@]+"${HPP_ROOT_CANDIDATES[@]}"}; do
      match=$(printf '%s' "$content" | grep -nFi -- "$candidate" 2>/dev/null | head -3)
      [[ -n "$match" ]] && violations+="Machine-specific repo path detected:${nl}${match}${nl}${nl}"
    done
  fi

  [[ -n "$violations" ]] || return 0
  printf '%s' "$violations"
  return 1
}

hpp::scan_files() {
  local project_root="$1" dir="$2" id norm re cands text label ex k all os
  local win_ex=" " mac_ex=" " lin_ex=" " nwin=0 nmac=0 nlin=0 nl=$'\n'
  local -a ids=() norms=() gids=() gtexts=() exempt_pairs=()
  if [[ ! -d "$dir" || ! -r "$dir" || ! -x "$dir" ]]; then
    printf 'hardcoded-path-patterns: cannot read the directory of files to judge: %s\n' "$dir" >&2
    return 2
  fi
  shift 2
  while (($# > 1)); do
    ids+=("$1")
    norms+=("${2//\\//}")
    shift 2
  done
  ((${#ids[@]})) || return 0
  all=${#ids[@]}
  for ((k = 0; k < all; k++)); do
    norm=${norms[k]}
    while [[ "$norm" == *"$nl" ]]; do norm=${norm%"$nl"}; done
    id=${ids[k]}
    hpp::_path_context "$norm"
    [[ $HPP_CONTEXT != *w* ]] || win_ex+="$id " nwin=$((nwin + 1))
    [[ $HPP_CONTEXT != *m* ]] || mac_ex+="$id " nmac=$((nmac + 1))
    [[ $HPP_CONTEXT != *l* ]] || lin_ex+="$id " nlin=$((nlin + 1))
  done

  {
    if ((nwin < all)); then
      printf '\001Windows user path detected\001%s\n' "$win_ex"
      (cd "$dir" && grep -rnE -e "$HPP_WIN_USER_BODY" .) 2>/dev/null
    fi
    for os in macos linux; do
      if [[ $os == macos ]]; then
        ((nmac < all)) || continue
        label="macOS user path detected" re="${HPP_POSIX_BOUNDARY}${HPP_MACOS_USER_BODY}" ex=$mac_ex
        exempt_pairs=('/Use''rs/Shared' '/Use''rs-Shared')
      else
        ((nlin < all)) || continue
        label="Linux user path detected" re="${HPP_POSIX_BOUNDARY}${HPP_LINUX_USER_BODY}" ex=$lin_ex
        exempt_pairs=("${HPP_LINUX_EXEMPT[@]}")
      fi
      printf '\001%s\001%s\n' "$label" "$ex"
      cands=$(cd "$dir" && grep -rnE -e "$re" . 2>/dev/null) || true
      [[ -n "$cands" ]] || continue
      if [[ $os == linux ]] && ! hpp::_has_any_exempt "$cands" "${exempt_pairs[@]}"; then
        printf '%s\n' "$cands"
        continue
      fi
      gids=() gtexts=()
      while IFS= read -r text; do
        [[ "$text" == ./[0-9]*:* ]] || continue
        id=${text#./}
        id=${id%%:*}
        [[ "$id" != *[!0-9]* ]] || continue
        if ((${#gids[@]} == 0)) || [[ "${gids[${#gids[@]} - 1]}" != "$id" ]]; then
          gids+=("$id")
          gtexts+=("")
        fi
        gtexts[${#gids[@]} - 1]+="${text#./"$id":}$nl"
      done <<<"$cands"
      for ((k = 0; k < ${#gids[@]}; k++)); do
        id=${gids[k]} text=${gtexts[k]%"$nl"}
        [[ "$ex" != *" $id "* ]] || continue
        if [[ $os == macos ]]; then
          text=$(printf '%s\n' "$text" | grep -vE '[A-Za-z]:[/\\]') || true
        fi
        [[ -n "$text" ]] || continue
        if hpp::_has_any_exempt "$text" "${exempt_pairs[@]}"; then
          text=$(hpp::_drop_exempt "$text" "$re" "${exempt_pairs[@]}")
        fi
        [[ -z "$text" ]] || printf './%s:%s\n' "$id" "${text//$nl/$nl./$id:}"
      done
    done
    if ((nwin < all)); then
      printf '\001Windows repo path detected\001%s\n' "$win_ex"
      (cd "$dir" && grep -rnE -e "$HPP_WIN_REPO_BODY" .) 2>/dev/null
      printf '\001Escaped Windows repo path detected\001%s\n' "$win_ex"
      (cd "$dir" && grep -rnE -e "$HPP_ESCAPED_WIN_REPO_BODY" .) 2>/dev/null
    fi
    if [[ -n "$project_root" ]]; then
      local candidate
      hpp::_root_candidates "$project_root"
      for candidate in ${HPP_ROOT_CANDIDATES[@]+"${HPP_ROOT_CANDIDATES[@]}"}; do
        printf '\001Machine-specific repo path detected\001 \n'
        (cd "$dir" && grep -rnFi -e "$candidate" .) 2>/dev/null
      done
    fi
    :
  } | LC_ALL=C awk '
    /^\001/ { label = substr($0, 2); x = index(label, "\001"); ex = substr(label, x + 1); label = substr(label, 1, x - 1); cat++; next }
    !/^\.\/[0-9]+:[0-9]+:/ { next }
    {
      s = substr($0, 3); id = substr(s, 1, index(s, ":") - 1); s = substr(s, length(id) + 2); n = substr(s, 1, index(s, ":") - 1)
      if (index(ex, " " id " ") || ++seen[cat, id] > 3) next
      found[id] = found[id] id "\t" n "\t" label "\n"
    }
    END { for (id in found) printf "%s", found[id] }'
}

# shellcheck disable=SC2034 # false-positive: the caller reads SCAN_ROOT
hpp::resolve_scan_root() {
  local root="$1" toplevel tl_norm="" home_norm=""
  SCAN_ROOT=""
  [[ -n "$root" ]] || return 0
  if (($# > 1)); then
    toplevel=$2
  else
    toplevel="$(hook::git_untrusted_exec -C "$root" rev-parse --show-toplevel 2>/dev/null)"
  fi
  [[ -n "$toplevel" ]] || return 0
  hook::normalize_path_to tl_norm "$toplevel"
  tl_norm="${tl_norm%/}"
  hook::normalize_path_to home_norm "${HOME:-${USERPROFILE:-}}"
  home_norm="${home_norm%/}"
  [[ -n "$home_norm" && ("$tl_norm" == "$home_norm" || "$home_norm" == "$tl_norm"/*) ]] || SCAN_ROOT="$root"
}
