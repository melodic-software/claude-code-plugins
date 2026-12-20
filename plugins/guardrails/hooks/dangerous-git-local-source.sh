# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # reads and sets the check_segment locals of block-dangerous-git.sh, which sources this file

_BDG_REMOTE_PROBE_CAP=32

# Matches positive value-taking long options for clone/fetch/pull, including unambiguous prefixes.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
transfer_value_long_match() {
  local subcmd="$1" x="$2"
  [[ "$x" == --?* && "$x" != *=* ]] || return 1
  case "$subcmd" in
    clone)
      abbrev_match "origin" "$x" 1 || abbrev_match "branch" "$x" 2 ||
        abbrev_match "upload-pack" "$x" 1 || abbrev_match "reference" "$x" 4 ||
        abbrev_match "reference-if-able" "$x" 10 || abbrev_match "separate-git-dir" "$x" 3 ||
        abbrev_match "depth" "$x" 2 || abbrev_match "shallow-since" "$x" 10 ||
        abbrev_match "shallow-exclude" "$x" 9 || abbrev_match "config" "$x" 2 ||
        abbrev_match "server-option" "$x" 3 || abbrev_match "jobs" "$x" 1 ||
        abbrev_match "filter" "$x" 1 || abbrev_match "template" "$x" 2 ||
        abbrev_match "bundle-uri" "$x" 2 || abbrev_match "ref-format" "$x" 4 ||
        abbrev_match "revision" "$x" 3
      ;;
    fetch)
      abbrev_match "depth" "$x" 3 || abbrev_match "deepen" "$x" 3 ||
        abbrev_match "shallow-since" "$x" 9 || abbrev_match "shallow-exclude" "$x" 9 ||
        abbrev_match "refmap" "$x" 4 || abbrev_match "server-option" "$x" 3 ||
        abbrev_match "upload-pack" "$x" 3 || abbrev_match "jobs" "$x" 1 ||
        abbrev_match "negotiation-tip" "$x" 9 || abbrev_match "filter" "$x" 2 ||
        abbrev_match "recurse-submodules-default" "$x" 19 || abbrev_match "submodule-prefix" "$x" 2
      ;;
    *)
      abbrev_match "depth" "$x" 3 || abbrev_match "deepen" "$x" 3 ||
        abbrev_match "shallow-since" "$x" 9 || abbrev_match "shallow-exclude" "$x" 9 ||
        abbrev_match "refmap" "$x" 4 || abbrev_match "server-option" "$x" 3 ||
        abbrev_match "upload-pack" "$x" 3 || abbrev_match "jobs" "$x" 1 ||
        abbrev_match "negotiation-tip" "$x" 9 || abbrev_match "filter" "$x" 2 ||
        abbrev_match "recurse-submodules-default" "$x" 19 || abbrev_match "submodule-prefix" "$x" 2 ||
        abbrev_match "strategy" "$x" 3 || abbrev_match "strategy-option" "$x" 9 ||
        abbrev_match "cleanup" "$x" 2
      ;;
  esac
}

# Reads $w, $sub_idx and $nseg from the calling check_segment frame.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
transfer_operands_scan() {
  local subcmd="$1" shorts k x i c
  case "$subcmd" in
    clone) shorts=obucj ;;
    fetch) shorts=oj ;;
    *) shorts=ojsX ;;
  esac
  transfer_operands=()
  transfer_all=-1
  transfer_multiple=0
  for ((k = sub_idx + 1; k < nseg; k++)); do
    x="${w[k]}"
    case "$x" in
      --)
        transfer_operands+=("${w[@]:k+1}")
        break
        ;;
      --*=*) ;;
      --?*)
        if [[ "$subcmd" == fetch ]] && abbrev_match "all" "$x" 2; then
          transfer_all=1
        elif [[ "$subcmd" == fetch ]] && abbrev_match "no-all" "$x" 5; then
          transfer_all=0
        elif [[ "$subcmd" == fetch ]] && abbrev_match "multiple" "$x" 1; then
          transfer_multiple=1
        elif [[ "$subcmd" == fetch ]] && abbrev_match "no-multiple" "$x" 4; then
          transfer_multiple=0
        elif [[ "$x" == --all ]]; then
          transfer_all=1
        elif [[ "$x" == --no-all ]]; then
          transfer_all=0
        elif [[ "$x" == --multiple ]]; then
          transfer_multiple=1
        elif transfer_value_long_match "$subcmd" "$x"; then
          ((k++))
        fi
        ;;
      -?*)
        for ((i = 1; i < ${#x}; i++)); do
          c="${x:i:1}"
          if [[ "$subcmd" == fetch && "$c" == m ]]; then
            transfer_multiple=1
          elif [[ "$shorts" == *"$c"* ]]; then
            ((i == ${#x} - 1)) && ((k++))
            break
          fi
        done
        ;;
      *) transfer_operands+=("$x") ;;
    esac
  done
}

# Single-pass percent decoder for file:// paths (leaves %00 and invalid % escapes literal).
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
percent_decode_file_path() {
  local s="$1" i=0 len=${#1} hex ch
  _pdp_out=""
  while ((i < len)); do
    if [[ "${s:i:1}" == "%" ]] && ((i + 2 < len)); then
      hex="${s:i+1:2}"
      if [[ "$hex" =~ ^[0-9A-Fa-f]{2}$ && "$hex" != 00 ]]; then
        printf -v ch '%b' "\\x$hex"
        _pdp_out+="$ch"
        ((i += 3))
        continue
      fi
    fi
    _pdp_out+="${s:i:1}"
    ((i++))
  done
}

# Sets _lsp_path to the filesystem path a git source names, or returns 1 for a remote URL.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
local_source_path() {
  local src="$1" head raw
  _lsp_path=""
  [[ -n "$src" ]] || return 1
  if [[ "$src" =~ ^[A-Za-z0-9._~-]+:: || "$src" == \\\\* || "$src" == //* ]]; then
    return 1
  fi
  if [[ "$src" == file://* ]]; then
    raw="${src#file://}"
    if [[ "${raw,,}" == localhost/* ]]; then
      raw="/${raw#*/}"
    fi
    percent_decode_file_path "$raw"
    _lsp_path="$_pdp_out"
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

# Reads $git_locating_opts and $sub from the calling check_segment frame.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
local_source_state() {
  local path="$1" out line key val shallow=0 partial=0 j src_common self_common base=""
  local -a cdirs=()
  _lss_kind=""
  if [[ "$sub" != clone && "$path" != /* && ! "$path" =~ ^[A-Za-z]:[\\/] ]]; then
    base="$(hook::git_untrusted "${git_locating_opts[@]}" rev-parse --path-format=absolute --show-toplevel 2>/dev/null)" ||
      base="$(hook::git_untrusted "${git_locating_opts[@]}" rev-parse --path-format=absolute --git-dir 2>/dev/null)" ||
      base=""
    base="${base//$'\r'/}"
  fi
  if [[ -n "$base" ]]; then
    cdirs=(-C "$base")
  else
    for ((j = 0; j + 1 < ${#git_locating_opts[@]}; j++)); do
      if [[ "${git_locating_opts[j]}" == -C ]]; then
        cdirs+=(-C "${git_locating_opts[j + 1]}")
        ((j++))
      fi
    done
  fi
  src_common="$(hook::git_untrusted "${cdirs[@]}" -C "$path" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 1
  src_common="${src_common//$'\r'/}"
  [[ -n "$src_common" ]] || return 1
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
  _cts_hit=0
  local_source_path "$src" || return 0
  local_source_state "$_lsp_path" || return 0
  _cts_hit=1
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

# Sets _rg_members to the remote names in remotes.<name>, or empty when no group exists.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
remote_group_members() {
  local out line tok
  local -a parts=()
  _rg_members=()
  [[ -n "$1" ]] || return 0
  out="$(hook::git_untrusted "${git_locating_opts[@]}" config --get-all -- "remotes.$1" 2>/dev/null)" || return 0
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -n "$line" ]] || continue
    IFS=$' \t' read -r -a parts <<<"$line"
    for tok in ${parts[@]+"${parts[@]}"}; do
      [[ -n "$tok" ]] && _rg_members+=("$tok")
    done
  done <<<"$out"
}

# Returns 0 when fetch.all is configured true in the target repository.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
fetch_all_configured() {
  local out
  out="$(hook::git_untrusted "${git_locating_opts[@]}" config --bool --get fetch.all 2>/dev/null)" || return 1
  [[ "${out//$'\r'/}" == true ]]
}

# Probes fetch/pull remote targets, expanding fetch.all and remotes.<group> up to $_BDG_REMOTE_PROBE_CAP.
# shellcheck disable=SC2329  # reached via the hook::bash_parse_segments callback chain
check_fetch_sources() {
  local -a targets=()
  local x m seen=$'\x1f' probed=0 hit=0 use_all=0
  if ((transfer_all == 1)); then
    use_all=1
  elif ((transfer_all == -1 && ${#transfer_operands[@]} == 0)) && fetch_all_configured; then
    use_all=1
  fi
  if ((use_all)); then
    while IFS= read -r x; do
      x="${x%$'\r'}"
      [[ -n "$x" ]] && targets+=("$x")
    done < <(hook::git_untrusted "${git_locating_opts[@]}" remote 2>/dev/null)
  elif ((transfer_multiple && ${#transfer_operands[@]})); then
    for x in ${transfer_operands[@]+"${transfer_operands[@]}"}; do
      if [[ "$sub" == fetch ]]; then
        remote_group_members "$x"
        if ((${#_rg_members[@]})); then
          for m in "${_rg_members[@]}"; do targets+=("$m"); done
          ((${#_rg_members[@]} == 1)) && [[ "${_rg_members[0]}" != "$x" ]] && targets+=("$x")
          continue
        fi
      fi
      targets+=("$x")
    done
  else
    x="${transfer_operands[0]:-}"
    if [[ "$sub" == fetch && -n "$x" ]]; then
      remote_group_members "$x"
      if ((${#_rg_members[@]})); then
        for m in "${_rg_members[@]}"; do targets+=("$m"); done
        ((${#_rg_members[@]} == 1)) && [[ "${_rg_members[0]}" != "$x" ]] && targets+=("$x")
      else
        targets+=("$x")
      fi
    else
      targets+=("$x")
    fi
  fi

  for x in ${targets[@]+"${targets[@]}"}; do
    if [[ -n "$x" ]]; then
      [[ "$seen" == *$'\x1f'"$x"$'\x1f'* ]] && continue
      seen+="$x"$'\x1f'
    fi
    if ((probed >= _BDG_REMOTE_PROBE_CAP)); then
      if ((! hit)); then
        block "local-partial-source" \
          "BLOCKED: git $sub spans over $_BDG_REMOTE_PROBE_CAP remotes, too many to probe for local shallow or partial clones." \
          "Fetch one remote by name instead"
      fi
      break
    fi
    ((probed++))
    check_transfer_source "$(remote_url_of "$x")"
    ((_cts_hit)) && hit=1
  done
}
