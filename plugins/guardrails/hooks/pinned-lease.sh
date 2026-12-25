# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: TOOL_NAME, DISCARD_SECONDS, FOLDERS_RUNS and FOLDERS_WALK are set by the files that block-dangerous-git.sh sources

lease::folder_to() {
  local __lf_dir __lf_strict=0 __lf_q
  if [[ "$1" == --strict ]]; then
    __lf_strict=1
    shift
  fi
  [[ "$TOOL_NAME" == Bash ]] || return 1
  : "${DISCARD_DEADLINE:=$((SECONDS + DISCARD_SECONDS))}"
  discard::runs "${HOOK_CWD:-${CLAUDE_PROJECT_DIR:-.}}" "${@:2}" || return 1
  __lf_q='if any(.[]; .elsewhere or .fetched) then empty else [.[].at] | unique | if length == 1 and .[0] != null and (.[0] | length) == 1 then .[0][0] else empty end end'
  ((__lf_strict)) && __lf_q='if any(.[]; .elsewhere or .fetched or .refs or .new_ref or (.head != []) or (.committed != [])) then empty else [.[].at] | unique | if length == 1 and .[0] != null and (.[0] | length) == 1 then .[0][0] else empty end end'
  __lf_dir=$(printf '%s' "$FOLDERS_RUNS" | folders::jq -r "$__lf_q") || return 1
  [[ -n "$__lf_dir" && -d "$__lf_dir" ]] || return 1
  printf -v "$1" '%s' "$__lf_dir"
}

lease::is_one_commit() {
  local sha
  [[ "$2" =~ ^[0-9a-fA-F]{7,64}$ ]] || return 1
  discard::git_to sha -C "$1" rev-parse --verify -q "$2^{commit}" && [[ "$sha" == "${2,,}"* ]] || return 1
  ! discard::git_to sha -C "$1" rev-parse --verify -q --symbolic-full-name "$2" || [[ -z "$sha" ]]
}

lease::is_seen_commit() {
  local dir="$1" sha out word name=""
  shift
  [[ "${1##*/}" == git && "${2-}" == rev-parse ]] || return 1
  for word in "${@:3}"; do
    case "$word" in
      --verify | -q | --quiet) ;;
      -* | '') return 1 ;;
      *)
        [[ -z "$name" ]] || return 1
        name=$word
        ;;
    esac
  done
  [[ -n "$name" ]] && discard::git_to sha -C "$dir" rev-parse --verify -q --end-of-options "$name^{commit}" || return 1
  discard::git_to out -C "$dir" merge-base --is-ancestor "$sha" HEAD && return 0
  discard::git_to out -C "$dir" rev-list -g --max-count=1000 HEAD && [[ $'\n'"$out"$'\n' == *$'\n'"$sha"$'\n'* ]]
}

lease::pins_a_commit() {
  local word="$1" expect="$2" dir value kept inline='^\$\((git rev-parse[] A-Za-z0-9._/@{}"-]*)\)$'
  local -a words=()
  shift 2
  if [[ "$expect" != *'$'* ]]; then
    lease::folder_to --strict dir "$@" || return 1
    lease::is_one_commit "$dir" "$expect"
    return
  fi
  lease::folder_to dir "$@" || return 1
  if [[ "$expect" =~ ^\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?$ ]]; then
    kept=${BASH_REMATCH[1]}
    if discard::known_word_to value "$word"; then
      value=${value#*=}
      value=${value#*:}
      [[ -n "$value" ]] || return 1
      lease_expect_is_immutable "$value" && return 0
      lease::folder_to --strict dir "$@" && lease::is_one_commit "$dir" "$value"
      return
    fi
    kept=$(printf '%s' "$FOLDERS_WALK" | folders::jq -r --arg name "$kept" '.commits[$name] // empty | @sh') && [[ -n "$kept" ]] || return 1
    eval "words=($kept)"
  elif [[ "$expect" =~ $inline ]]; then
    kept=${BASH_REMATCH[1]//\"/}
    read -ra words <<<"$kept"
  else
    return 1
  fi
  lease::folder_to --strict value "${words[@]}" && [[ "$value" == "$dir" ]] && lease::is_seen_commit "$dir" "${words[@]}"
}
