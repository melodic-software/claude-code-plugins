# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # reads and sets the check_segment locals of block-dangerous-git.sh, which sources this file

# Local clone/fetch/pull source checks for block-dangerous-git.sh: refuse a transfer served from a shallow or partial local repository.

# Separate-word value options, exact spellings only: an abbreviation is read as a flag.
_BDG_CLONE_VALUE_LONGS=" origin branch upload-pack reference reference-if-able separate-git-dir depth shallow-since shallow-exclude config server-option jobs filter template bundle-uri ref-format revision "
_BDG_FETCH_VALUE_LONGS=" depth deepen shallow-since shallow-exclude refmap server-option upload-pack jobs negotiation-tip filter recurse-submodules-default submodule-prefix "
_BDG_PULL_VALUE_LONGS="$_BDG_FETCH_VALUE_LONGS""strategy strategy-option "

# Reads $w, $sub_idx and $nseg from the calling check_segment frame.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
transfer_operands_scan() {
  local longs shorts k x i c
  case "$1" in
    clone) longs="$_BDG_CLONE_VALUE_LONGS" shorts=obucj ;;
    fetch) longs="$_BDG_FETCH_VALUE_LONGS" shorts=oj ;;
    *) longs="$_BDG_PULL_VALUE_LONGS" shorts=ojsX ;;
  esac
  transfer_operands=()
  transfer_all=0
  transfer_multiple=0
  for ((k = sub_idx + 1; k < nseg; k++)); do
    x="${w[k]}"
    case "$x" in
      --)
        transfer_operands+=("${w[@]:k+1}")
        break
        ;;
      --all) transfer_all=1 ;;
      --no-all) transfer_all=0 ;;
      --multiple) transfer_multiple=1 ;;
      --*=*) ;;
      --?*) [[ "$longs" == *" ${x#--} "* ]] && ((k++)) ;;
      -?*)
        for ((i = 1; i < ${#x}; i++)); do
          c="${x:i:1}"
          if [[ "$shorts" == *"$c"* ]]; then
            ((i == ${#x} - 1)) && ((k++))
            break
          fi
        done
        ;;
      *) transfer_operands+=("$x") ;;
    esac
  done
}

# Sets _lsp_path to the filesystem path a git source names, or returns 1 for a remote URL.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
local_source_path() {
  local src="$1" head
  _lsp_path=""
  [[ -n "$src" ]] || return 1
  if [[ "$src" =~ ^[A-Za-z0-9._~-]+:: || "$src" == \\\\* || "$src" == //* ]]; then
    return 1
  fi
  if [[ "$src" == file://* ]]; then
    _lsp_path="${src#file://}"
  elif [[ "$src" =~ ^[A-Za-z][A-Za-z0-9+.-]*:// ]]; then
    return 1
  elif [[ "$src" == *:* && ! "$src" =~ ^[A-Za-z]:[\\/] ]]; then
    head="${src%%:*}"
    [[ "$head" == */* ]] || return 1
    _lsp_path="$src"
  else
    _lsp_path="$src"
  fi
  [[ -n "$_lsp_path" ]] || return 1
  if [[ -n "${HOME:-}" ]]; then
    case "$_lsp_path" in
      "~") _lsp_path="$HOME" ;;
      \~/*) _lsp_path="$HOME/${_lsp_path#\~/}" ;;
      *) ;;
    esac
  fi
  return 0
}

# Sets _lss_kind to shallow, partial or "shallow and partial" for a local source repository.
# Reads $git_locating_opts from the calling check_segment frame.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
local_source_state() {
  local path="$1" out line key val shallow=0 partial=0 j src_common self_common
  local -a cdirs=()
  _lss_kind=""
  for ((j = 0; j + 1 < ${#git_locating_opts[@]}; j++)); do
    if [[ "${git_locating_opts[j]}" == -C ]]; then
      cdirs+=(-C "${git_locating_opts[j + 1]}")
      ((j++))
    fi
  done
  src_common="$(hook::git_untrusted "${cdirs[@]}" -C "$path" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 1
  src_common="${src_common//$'\r'/}"
  [[ -n "$src_common" ]] || return 1
  # A fetch or pull from the invoking repository's own object store transfers nothing; a clone
  # always fills a new object store, so it is never exempt.
  if [[ "$sub" != clone ]]; then
    self_common="$(hook::git_untrusted "${git_locating_opts[@]}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || self_common=""
    [[ "${self_common//$'\r'/}" == "$src_common" ]] && return 1
  fi
  out="$(hook::git_untrusted "${cdirs[@]}" -C "$path" rev-parse --is-shallow-repository 2>/dev/null)" || out=""
  [[ "${out//$'\r'/}" == true ]] && shallow=1
  out="$(hook::git_untrusted "${cdirs[@]}" -C "$path" config --local --get-regexp \
    '^(extensions\.partialclone|remote\..*\.promisor)$' 2>/dev/null)" || out=""
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -n "$line" ]] || continue
    key="${line%% *}"
    if [[ "$line" == *" "* ]]; then val="${line#* }"; else val=""; fi
    if [[ "$key" == extensions.partialclone ]]; then
      [[ -n "$val" ]] && partial=1
    else
      case "${val,,}" in
        "" | true | yes | on | 1) partial=1 ;;
        *) ;;
      esac
    fi
  done <<<"$out"
  if ((shallow && partial)); then
    _lss_kind="shallow and partial"
  elif ((shallow)); then
    _lss_kind="shallow"
  elif ((partial)); then
    _lss_kind="partial"
  fi
  [[ -n "$_lss_kind" ]]
}

# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
check_transfer_source() {
  local src="$1"
  local_source_path "$src" || return 0
  local_source_state "$_lsp_path" || return 0
  block "local-partial-source" \
    "BLOCKED: git $sub reads from $src, a local $_lss_kind clone. A clone or fetch served from a shallow or partial local clone nests on-demand fetches that can run for hours and exhaust the host's memory." \
    "Clone or fetch from the forge URL (https:// or ssh://) instead"
}

# Prints the URL git would fetch from for a remote name or a repository word; "" names the default remote.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
remote_url_of() {
  local out
  out="$(hook::git_untrusted "${git_locating_opts[@]}" ls-remote --get-url ${1:+-- "$1"} 2>/dev/null)" || out="${1:-}"
  printf '%s' "${out//$'\r'/}"
}
