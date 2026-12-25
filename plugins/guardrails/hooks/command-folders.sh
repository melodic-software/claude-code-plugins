# shellcheck shell=bash

FOLDERS_DIR="${BASH_SOURCE[0]%/*}"
[[ "$FOLDERS_DIR" == "${BASH_SOURCE[0]}" ]] && FOLDERS_DIR=.
[[ "$FOLDERS_DIR" == /* || "$FOLDERS_DIR" =~ ^[A-Za-z]: ]] || FOLDERS_DIR="$PWD/$FOLDERS_DIR"
FOLDERS_MAX_VALUES=24
FOLDERS_MAX_ROUNDS=6
FOLDERS_SECONDS=8
declare -A FOLDERS_VALUE_CACHE=() FOLDERS_WALK_CACHE=()

folders::jq() { MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq "$@" 2>/dev/null; }

folders::left_to() {
  local __fl_cap="$2" __fl_left
  if [[ -n "${DISCARD_DEADLINE:-}" ]]; then
    __fl_left=$((DISCARD_DEADLINE - SECONDS))
    ((__fl_left > 0)) || return 1
    ((__fl_left < __fl_cap)) && __fl_cap=$__fl_left
  fi
  printf -v "$1" '%s' "$__fl_cap"
}

folders::start_to() {
  printf -v "$1" '%s' "$(folders::jq -nc '$ARGS.positional as $d | {d: $d, old: null, id: 0, saved: [], added: [], made: [], fresh: [], repos: [], gone: [],
    index: [], ign_index: [], committed: [], wrote: [], head: [], moves: [], applied: [], env: [], refs: false, new_ref: false, fetched: false, lists: {}}' --args "$2")"
}

folders::text_to() {
  printf -v "$1" '%s' "$2"
  [[ -n "${HOOK_BPS_ZSH_AS:-}" && "$2" == "${HOOK_BPS_ZSH_FOR:-}" ]] && printf -v "$1" '%s' "$HOOK_BPS_ZSH_AS"
  return 0
}

# shellcheck disable=SC2154 # false-positive: hook::bash_binding sets the HOOK_BIND names
folders::values() {
  local word="$1" key="$1"$'\x1f'"$2" v left
  FOLDERS_VALUES=()
  if [[ -z "${FOLDERS_VALUE_CACHE[$key]+x}" ]]; then
    folders::left_to left "${HOOK_BPS_TIMEOUT:-5}" || return 1
    FOLDERS_VALUE_CACHE[$key]=""
    ((${#FOLDERS_VALUE_CACHE[@]} <= FOLDERS_MAX_VALUES)) && HOOK_BPS_TIMEOUT=$left hook::bash_binding "$word" "$2" &&
      [[ "$HOOK_BIND_KIND" == literal || "$HOOK_BIND_KIND" == for || "$HOOK_BIND_KIND" == mktemp ]] &&
      for v in "${HOOK_BIND_VALUES[@]}" ${HOOK_BIND_IF_FAILED[@]+"${HOOK_BIND_IF_FAILED[@]}"}; do
        [[ "$v" == '$HOME'* ]] && v="${HOME:-}${v#\$HOME}"
        FOLDERS_VALUE_CACHE[$key]+="$v"$'\x1f'
      done
  fi
  [[ -n "${FOLDERS_VALUE_CACHE[$key]}" ]] || return 1
  IFS= read -r -d '' v <<<"${FOLDERS_VALUE_CACHE[$key]}"
  v=${v%$'\n'}
  while [[ "$v" == *$'\x1f'* ]]; do
    FOLDERS_VALUES+=("${v%%$'\x1f'*}")
    v=${v#*$'\x1f'}
  done
}

folders::state_to() {
  local __fs_up="$2"
  while [[ "$__fs_up" == */?* && ! -e "$__fs_up" ]]; do __fs_up=${__fs_up%/*}; done
  if [[ -d "$2" && -x "$2" ]]; then
    printf -v "$1" here
  elif [[ ! -e "$2" && ! -L "$2" && -d "${__fs_up:-/}" && -w "${__fs_up:-/}" ]]; then
    printf -v "$1" can
  else
    printf -v "$1" no
  fi
}

folders::walk() {
  local text key="$1"$'\x1f'"$2" tree out values='{}' folders='{}' cdpath=false round item state left
  local -a asked=() found=()
  if [[ -n "${FOLDERS_WALK_CACHE[$key]+x}" ]]; then
    FOLDERS_WALK=${FOLDERS_WALK_CACHE[$key]}
    [[ -n "$FOLDERS_WALK" ]]
    return
  fi
  FOLDERS_WALK=""
  FOLDERS_WALK_CACHE[$key]=""
  folders::text_to text "$1"
  hook::_bps_find_shfmt || return 1
  folders::left_to left "${HOOK_BPS_TIMEOUT:-5}" || return 1
  tree=$(hook::_bps_json bash "$text" "$left") && [[ -n "$tree" ]] || return 1
  [[ -n "${CDPATH:-}" || "$text" == *CDPATH* ]] && cdpath=true
  for ((round = 0; round < FOLDERS_MAX_ROUNDS; round++)); do
    folders::left_to left "$FOLDERS_SECONDS" || return 1
    IFS= read -r -d '' -t "$left" out < <(
      export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
      exec jq -j --argjson start "$2" --argjson values "$values" --argjson folders "$folders" --arg home "${HOME:-}" \
        --argjson cdpath "$cdpath" -f "$FOLDERS_DIR/command-folders.jq" <<<"$tree" 2>/dev/null
    ) || {
      kill "$!" 2>/dev/null
      return 1
    }
    [[ -n "$out" ]] || return 1
    asked=() found=()
    while IFS= read -r -d '' item; do asked+=("$item"); done < <(printf '%s' "$out" | folders::jq -j '(.values[] | "v" + ., "\u0000"), (.folders[] | "f" + ., "\u0000")')
    if ((${#asked[@]} == 0)); then
      FOLDERS_WALK=$out
      FOLDERS_WALK_CACHE[$key]=$out
      return 0
    fi
    for item in "${asked[@]}"; do
      if [[ "$item" == v* ]]; then
        folders::left_to left "${HOOK_BPS_TIMEOUT:-5}" || return 1
        folders::values "${item#v}" "$text"
        found+=("$item" "${#FOLDERS_VALUES[@]}" ${FOLDERS_VALUES[@]+"${FOLDERS_VALUES[@]/#/=}"})
      else
        folders::state_to state "${item#f}"
        found+=("$item" 1 "=$state")
      fi
    done
    out=$(folders::jq -nc --argjson values "$values" --argjson folders "$folders" '
      {i: 0, values: $values, folders: $folders} | $ARGS.positional as $a
      | until(.i >= ($a | length); .i as $i | ($a[$i + 1] | tonumber) as $n | ($a[$i + 2:$i + 2 + $n] | map(.[1:])) as $v | $a[$i][1:] as $k
          | (if $a[$i] | startswith("v") then .values[$k] = (if $n == 0 then null else $v end) else .folders[$k] = $v[0] end) | .i += 2 + $n)
      | .values, .folders' --args "${found[@]}") || return 1
    values=${out%%$'\n'*}
    folders=${out#*$'\n'}
  done
  return 1
}

folders::key_to() {
  local __fk_w __fk_k="" __fk_cut='[$`<>(]*'
  local -n __fk_out="$1"
  shift
  # shellcheck disable=SC2295 # false-positive: __fk_cut is meant to be a pattern
  for __fk_w in "$@"; do __fk_k+="${__fk_w%%$__fk_cut}"$'\x1f'; done
  __fk_out=$__fk_k
}

folders::runs_of() {
  FOLDERS_RUNS=$(printf '%s' "$FOLDERS_WALK" | folders::jq -c --arg k "$1" '
    if .blind or any(.unread[]; . == $k) then empty else [.events[] | select(.k == $k)] | select(length > 0) end') && [[ -n "$FOLDERS_RUNS" ]]
}
