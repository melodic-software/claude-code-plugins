#!/usr/bin/env bash

_DISCARD_HERE="${BASH_SOURCE[0]%/*}"
[[ "$_DISCARD_HERE" == "${BASH_SOURCE[0]}" ]] && _DISCARD_HERE=.
# shellcheck source=command-folders.sh
declare -F folders::walk >/dev/null || source "$_DISCARD_HERE/command-folders.sh" || return 70

DISCARD_SECONDS=20
DISCARD_MAX_SECONDS=45
DISCARD_DEADLINE=""
DISCARD_DEADLINE_ABS=""
DISCARD_MAX_FOLDERS=16
DISCARD_MAX_PATHS=500
DISCARD_WHY=""
DISCARD_FRAME_TEXTS=()
DISCARD_FRAME_KEYS=()

is_tree_wide_pathspec() {
  local magic pattern
  case "$1" in
    "." | ":/") return 0 ;;
    ":("*")"*)
      magic="${1#:(}"
      pattern="${magic#*)}"
      magic="${magic%%)*}"
      [[ ",${magic}," == *",exclude,"* ]] && return 1
      [[ -z "$pattern" || "$pattern" =~ ^[./*?]+$ ]]
      ;;
    ":/"*)
      [[ "${1#:/}" =~ ^[./*?]+$ ]]
      ;;
    ":!"* | ":^"*) return 1 ;;
    ":"*)
      [[ "${1#:}" =~ ^:?[./*?]*$ ]]
      ;;
    *)
      [[ "$1" =~ ^[./*?]+$ ]]
      ;;
  esac
}

is_exclude_pathspec() {
  local magic
  case "$1" in
    ":!"* | ":^"*) return 0 ;;
    ":("*")"*)
      magic="${1#:(}"
      magic="${magic%%)*}"
      [[ ",${magic}," == *",exclude,"* ]]
      ;;
    *) return 1 ;;
  esac
}

discard::enter() {
  local key
  folders::key_to key "${@:2}"
  DISCARD_FRAME_TEXTS+=("$1")
  DISCARD_FRAME_KEYS+=("$key")
}

discard::leave() {
  unset 'DISCARD_FRAME_TEXTS[-1]' 'DISCARD_FRAME_KEYS[-1]'
}

discard::runs() {
  local start key i last=$((${#DISCARD_FRAME_TEXTS[@]} - 1))
  DISCARD_WALKS=()
  folders::start_to start "$1"
  shift
  for ((i = 0; i <= last; i++)); do
    if ((i > 0)); then
      start=$(printf '%s' "$FOLDERS_RUNS" | folders::jq -c --argjson start "$start" '
        def all_of(f): [.[] | f] | if any(.[]; . == null) then null else add // [] | unique end;
        def merge_lists: reduce .[] as $r ({}; reduce ($r.lists | keys_unsorted[]) as $k (.; .[$k] = (if has($k) and .[$k] != $r.lists[$k] then "other" else $r.lists[$k] end)));
        . as $runs | (if any($runs[]; .elsewhere) then null else all_of(.at) end) as $d
        | $start + {d: $d, gone: all_of(.gone), index: all_of(.index), ign_index: all_of(.ign_index), committed: all_of(.committed), wrote: all_of(.wrote), head: all_of(.head), moves: all_of(.moves), applied: all_of(.applied),
            env: all_of(.env), refs: any(.[]; .refs), new_ref: any(.[]; .new_ref), fetched: any(.[]; .fetched), lists: ($runs | merge_lists)}') || return 1
    fi
    ((SECONDS < DISCARD_DEADLINE)) || return 1
    folders::walk "${DISCARD_FRAME_TEXTS[i]}" "$start" || return 1
    DISCARD_WALKS+=("$FOLDERS_WALK")
    if ((i < last)); then key=${DISCARD_FRAME_KEYS[i + 1]}; else folders::key_to key "$@"; fi
    folders::runs_of "$key" || return 1
  done
}

discard::git_to() {
  local __dg_dest="$1" __dg_out="" __dg_left
  shift
  __dg_left=$((DISCARD_DEADLINE - SECONDS))
  ((__dg_left > 0)) || return 124
  IFS= read -r -d '' -t "$__dg_left" __dg_out < <(
    export LC_ALL=C GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0
    hook::git_untrusted --no-optional-locks -c core.quotePath=false ${DISCARD_NO_FILTERS[@]+"${DISCARD_NO_FILTERS[@]}"} "$@" 2>&1
    printf '\n%s\0' "$?"
  ) || return 124
  __dg_out=${__dg_out//$'\r'/}
  __dg_left=${__dg_out##*$'\n'}
  __dg_out=${__dg_out%$'\n'*}
  printf -v "$__dg_dest" '%s' "${__dg_out%$'\n'}"
  return "$__dg_left"
}

discard::git_z_to() {
  local -n __dgz_dest="$1"
  shift
  local __dgz_left=$((DISCARD_DEADLINE - SECONDS)) __dgz_rec __dgz_rc=124
  __dgz_dest=()
  ((__dgz_left > 0)) || return 124
  while :; do
    __dgz_left=$((DISCARD_DEADLINE - SECONDS))
    if ((__dgz_left <= 0)) || ! IFS= read -r -d '' -t "$__dgz_left" __dgz_rec; then
      __dgz_rc=124
      break
    fi
    if [[ "$__dgz_rec" == $'\x1f'* ]]; then
      __dgz_rc=${__dgz_rec#$'\x1f'}
      break
    fi
    __dgz_dest+=("$__dgz_rec")
  done < <(
    export LC_ALL=C GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0
    hook::git_untrusted --no-optional-locks -c core.quotePath=false ${DISCARD_NO_FILTERS[@]+"${DISCARD_NO_FILTERS[@]}"} "$@" 2>/dev/null
    printf '\x1f%s\0' "$?"
  )
  return "$__dgz_rc"
}

discard::in_temp() {
  [[ -n "${HOME:-}" && -n "$1" ]] && ! hook::under_temp_root "$HOME" && hook::under_temp_root "$1"
}

discard::repository() {
  local out rc=0
  DISCARD_NO_FILTERS=()
  DISCARD_TOP="" DISCARD_GIT_DIR="" DISCARD_IN_TEMP=0
  discard::git_to out -C "$1" rev-parse --path-format=absolute --show-toplevel --git-common-dir --absolute-git-dir || rc=$?
  if ((rc)); then
    [[ "$out" == *"not a git repository"* ]] && return 1
    return 2
  fi
  DISCARD_TOP=${out%%$'\n'*}
  out=${out#*$'\n'}
  DISCARD_GIT_DIR=${out#*$'\n'}
  out=${out%%$'\n'*}
  [[ -n "$DISCARD_TOP" && -n "$out" && "$DISCARD_GIT_DIR" == */* && "$DISCARD_GIT_DIR" != *$'\n'* ]] || return 2
  discard::in_temp "$DISCARD_TOP" && discard::in_temp "$out" && DISCARD_IN_TEMP=1
  return 0
}

discard::filters_off() {
  local names name rc=0
  discard::git_to names -C "$1" config --name-only --get-regexp '^(filter\..*\.(clean|process|required)|submodule\.recurse)$' || rc=$?
  ((rc == 1)) && return 0
  ((rc == 0)) || return 1
  while IFS= read -r name; do
    case "$name" in
      submodule.recurse) DISCARD_RECURSES=1 ;;
      filter.*.required)
        [[ "$name" != *=* ]] || return 1
        DISCARD_NO_FILTERS+=(-c "$name=false")
        ;;
      filter.*.*)
        [[ "$name" != *=* ]] || return 1
        DISCARD_NO_FILTERS+=(-c "$name=")
        ;;
      *) return 1 ;;
    esac
  done <<<"$names"
}

discard::read_reals() {
  local path parent rparent
  local -a reals=()
  while IFS= read -r path; do
    if [[ -d "$path" ]]; then
      reals+=("$path" "$(cd -P -- "$path" 2>/dev/null && pwd)")
    elif [[ -L "$path" ]]; then
      reals+=("$path" "$path/..")
    elif [[ "$path" == */?* ]]; then
      parent=${path%/*}
      if [[ -d "$parent" ]] && rparent=$(cd -P -- "$parent" 2>/dev/null && pwd); then
        reals+=("$path" "$rparent/${path##*/}")
      fi
    fi
  done < <(printf '%s' "$FOLDERS_RUNS" | folders::jq -r '[.[] | .index[], .ign_index[], .committed[], .wrote[], (.moves[].to // [] | .[]), .head[].at[], (.saved[].to // [] | .[])] | unique | .[]')
  DISCARD_REALS=$(folders::jq -nc '$ARGS.positional | [range(0; length; 2) as $i | {key: .[$i], value: .[$i + 1]} | select(.value != "")] | from_entries' --args ${reals[@]+"${reals[@]}"})
}

discard::done_before() {
  local up="$1" tail="" real="" top="$DISCARD_TOP" out
  local -a temps=()
  if [[ -n "$top" ]] && real=$(cd -P -- "$1" 2>/dev/null && pwd) && [[ "$real" == "$top"/* ]]; then
    tail=${real#"$top"}
    [[ "$up" == *"$tail" ]] && up=${up%"$tail"}
  fi
  hook::_temp_root_candidates
  # shellcheck disable=SC2154 # false-positive: hook::_temp_root_candidates sets _HOOK_TEMP_CANDS
  temps=(${_HOOK_TEMP_CANDS[@]+"${_HOOK_TEMP_CANDS[@]}"})
  out=$(printf '%s' "$FOLDERS_RUNS" | folders::jq -r --arg dir "$1" --arg up "$up" --arg top "$top" --argjson real "$DISCARD_REALS" '
    def within($p): . == $p or startswith(if ($p | endswith("/")) then $p else $p + "/" end);
    def here: ($real[.] // .) as $e | $e == "*" or ($e | test("/\\.\\.(/|$)")) or any($dir, $up, $top | select(. != ""); . as $r | ($e | within($r)) or ($r | within($e)));
    def best_save($s): if all($s[]; any(.[]; . == "everything")) then "everything" elif all($s[]; any(.[]; IN("everything", "all"))) then "all" elif all($s[]; any(.[]; IN("everything", "all", "tracked"))) then "tracked" elif all($s[]; any(.[]; . == "abort")) then "abort" else "" end;
    def patch_ok: (.by != "patch") or (((.to // []) | length) > 0 and all(.to[]; ($real[.] // .) as $e | ($e | test("/\\.\\.(/|$)") | not) and all($dir, $up, $top | select(. != ""); . as $r | ($e | within($r)) | not)));
    map(select((.at // [$dir]) | index($dir))) as $runs
    | [$runs[].moves[] | select(.to == null or any(.to[]; here))] as $moves
    | [$moves[] | select(.by != "autostash")
        | select(.from == null or (.from == []) or any(.from[]; . as $f | any($ARGS.positional[]; . as $t | $f | within($t)) | not)) | .by] as $moved
    | [$runs[] | . as $run | [.saved[] | select(patch_ok and .at == $run.at and ((.at | length) == 1 or (.id != null and .id == $run.id))) | .k]] as $saved
    | [$runs[] | . as $run | [.saved[] | select(.by != "patch" and .at == $run.at and ((.at | length) == 1 or (.id != null and .id == $run.id))) | .k]] as $saved_nonpatch
    | [any($runs[]; .elsewhere or .at == null),
        best_save($saved),
        ($moved | (. - ["init"])[0] // .[0] // ""), any($moves[]; .by == "autostash"), (if any($runs[].ign_index[]; here) then 2 elif any($runs[].index[]; here) then 1 else 0 end), any($runs[]; .refs),
        all($runs[]; any(.fresh[]; . as $f | $dir | within($f))), all($runs[]; any(.repos[]; . as $f | $dir | within($f))),
        best_save($saved_nonpatch), any($runs[].committed[]; here), any($runs[].wrote[]; here),
        ([$moves[] | select(.by != "autostash") | .from // [] | .[]] | unique | length), ([$moves[] | select(.by != "autostash") | .from // [] | .[]] | unique | .[]),
        ([$runs[].head[] | select(any(.at[]; here)) | .t] | unique | .[]), ([$runs[].keys[]] | unique | "", .[])]
    | map(tostring | @sh) | join(" ")' --args ${temps[@]+"${temps[@]}"}) || return 1
  eval "DISCARD_BEFORE=($out)"
  ((${#DISCARD_BEFORE[@]} > 12))
}

discard::patch_safe() {
  local dir="$1" out name val rc=0
  [[ -z "${GIT_EXTERNAL_DIFF:-}" ]] || return 1
  discard::git_to out -C "$dir" config --name-only --get-regexp '^diff\.(relative|external|.*\.(textconv|command))$' || rc=$?
  ((rc == 1)) && return 0
  ((rc == 0)) || return 1
  while IFS= read -r name; do
    case "${name,,}" in
      diff.relative)
        discard::git_to val -C "$dir" config --bool --get diff.relative || return 1
        [[ "$val" == false ]] || return 1
        ;;
      *) return 1 ;;
    esac
  done <<<"$out"
}

discard::lost() {
  local name existing
  for name in "$@"; do
    name=${name:0:80}
    name=${name//[[:cntrl:]]/}
    for existing in ${DISCARD_LOST[@]+"${DISCARD_LOST[@]}"}; do
      [[ "$existing" == "$name" ]] && continue 2
    done
    ((${#DISCARD_LOST[@]} < 3)) && DISCARD_LOST+=("$name")
    DISCARD_LOST_COUNT=$((DISCARD_LOST_COUNT + 1))
  done
}

discard::fixed_target() {
  [[ "$1" == -* ]] && return 1
  ((DISCARD_COMMITTED)) && [[ "$1" == *[~^]* || "$1" == *'@{'* ]] && return 1
  if [[ "$1" == HEAD || "$1" == HEAD[~^@:]* || "$1" == @ || "$1" == @[~^:]* ]]; then
    ((${#DISCARD_HEADS[@]} == 0))
    return
  fi
  [[ "$1" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || { [[ "$1" != '?' ]] && ((! DISCARD_REFS_MOVE)); }
}

discard::resolve_tree_to() {
  local __drt_dest="$1" __drt_dir="$2" __drt_ref="$3" __drt_oid=""
  discard::fixed_target "$__drt_ref" || return 1
  discard::git_to __drt_oid -C "$__drt_dir" rev-parse --verify -q --end-of-options "${__drt_ref}^{tree}" || return 1
  [[ "$__drt_oid" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || return 1
  printf -v "$__drt_dest" '%s' "$__drt_oid"
}

discard::overwritten() {
  local dir="$1" target="$2" oid="" out p up line
  shift 2
  local -a ask=()
  local -A plain=()
  (($#)) || return 0
  if (($# > DISCARD_MAX_PATHS)) || ! discard::resolve_tree_to oid "$DISCARD_TOP" "$target"; then
    discard::lost "$@"
    return 0
  fi
  for p in "$@"; do
    p=${p%/}
    [[ "$p" == *[$'\n"\\']* ]] && {
      discard::lost "$p"
      continue
    }
    plain[$p]=1
    ask+=("$p")
    up=$p
    while [[ "$up" == */* ]]; do
      up=${up%/*}
      [[ -n "${plain[$up]+x}" ]] && break
      plain[$up]=0
      ask+=("$up")
    done
  done
  ((${#ask[@]})) || return 0
  if ! discard::git_to out -C "$DISCARD_TOP" --literal-pathspecs ls-tree --full-tree --end-of-options "$oid" -- "${ask[@]}"; then
    discard::lost "$@"
    return 0
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    p=${line#*$'\t'}
    [[ "${plain[$p]:-1}" == 0 && "$line" == *" tree "* ]] || discard::lost "$p"
  done <<<"$out"
}

discard::overwritten_ignored_dirs() {
  local dir="$1" target="$2" oid="" out p up line
  shift 2
  local -a lit=() parents=()
  local -A parent_seen=()
  (($#)) || return 0
  if (($# > DISCARD_MAX_PATHS)) || ! discard::resolve_tree_to oid "$DISCARD_TOP" "$target"; then
    discard::lost "$@"
    return 0
  fi
  for p in "$@"; do
    p=${p%/}
    [[ "$p" == *[$'\n"\\']* ]] && {
      discard::lost "$p"
      continue
    }
    lit+=(":(literal)$p")
    up=$p
    while [[ "$up" == */* ]]; do
      up=${up%/*}
      [[ -n "${parent_seen[$up]+x}" ]] && break
      parent_seen[$up]=1
      parents+=("$up")
    done
  done
  if ((${#parents[@]})); then
    if ! discard::git_to out -C "$DISCARD_TOP" --literal-pathspecs ls-tree --full-tree --end-of-options "$oid" -- "${parents[@]}"; then
      discard::lost "$@"
      return 0
    fi
    while IFS= read -r line; do
      [[ -n "$line" && "$line" != *" tree "* ]] && discard::lost "${line#*$'\t'}"
    done <<<"$out"
  fi
  ((${#lit[@]})) || return 0
  if ! discard::git_to out -C "$DISCARD_TOP" diff --cached --no-ext-diff --no-textconv --name-only --diff-filter=D --end-of-options "$oid" -- "${lit[@]}"; then
    discard::lost "$@"
    return 0
  fi
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    if [[ -e "$DISCARD_TOP/$p" || -L "$DISCARD_TOP/$p" ]]; then
      discard::lost "$p"
      continue
    fi
    up=$p
    while [[ "$up" == */* ]]; do
      up=${up%/*}
      if [[ -L "$DISCARD_TOP/$up" || -f "$DISCARD_TOP/$up" ]]; then
        discard::lost "$up"
        break
      fi
    done
  done <<<"$out"
}

discard::tracked_and_untracked() {
  local dir="$1" kind="$2" saved="$3" index_moves="$4" marks line x y path ls_dir t dp cp ctrim up ign_out unstaged_only=0 taken_out=0
  shift 4
  local -a DISCARD_HEADS=("$@")
  local -a specs=(${DISCARD_SPECS[@]+"${DISCARD_SPECS[@]}"}) entries=() untracked=() ignored_files=() ignored_dirs=() deleted_wt=() check_paths=() targets=()
  [[ "$kind" == unstaged ]] && ((! index_moves)) && unstaged_only=1
  ((index_moves)) && specs=()
  discard::git_z_to entries -C "$dir" status --porcelain -z --ignored=matching --untracked-files=all --ignore-submodules=all --no-renames -- ${specs[@]+"${specs[@]}"} || return 1
  for line in ${entries[@]+"${entries[@]}"}; do
    [[ -n "$line" ]] || continue
    x=${line:0:1} y=${line:1:1} path=${line:3}
    [[ "$y" == D && "$x" != U && "$x" != D ]] && deleted_wt+=("$path")
    case "$x$y" in
      '??')
        untracked+=("$path")
        continue
        ;;
      '!!')
        if [[ "$path" == */ ]]; then
          ignored_dirs+=("$path")
        else
          ignored_files+=("$path")
        fi
        continue
        ;;
      ' D') continue ;;
      'D ')
        taken_out=1
        continue
        ;;
      DD | AU | UD | UA | DU | AA | UU)
        [[ "$saved" == everything || "$saved" == all || "$saved" == tracked || "$saved" == abort ]] || discard::lost "$path"
        continue
        ;;
      *) ;;
    esac
    ((unstaged_only)) && [[ "$y" == ' ' || "$y" == D ]] && continue
    [[ "$saved" == everything || "$saved" == all || "$saved" == tracked || "$saved" == abort ]] || discard::lost "$path"
  done
  if [[ "$saved" != everything ]]; then
    if ((${#deleted_wt[@]})); then
      check_paths=(${ignored_files[@]+"${ignored_files[@]}"} ${ignored_dirs[@]+"${ignored_dirs[@]}"})
      [[ "$saved" != all ]] && check_paths+=(${untracked[@]+"${untracked[@]}"})
      for dp in "${deleted_wt[@]}"; do
        for cp in ${check_paths[@]+"${check_paths[@]}"}; do
          ctrim=${cp%/}
          if [[ "$dp" == "$ctrim" || "$ctrim" == "$dp"/* || "$dp" == "$ctrim"/* ]]; then
            discard::lost "$cp"
          fi
        done
        if ((${#specs[@]})); then
          up=$dp
          while [[ "$up" == */* ]]; do
            up=${up%/*}
            if [[ -L "$DISCARD_TOP/$up" || -f "$DISCARD_TOP/$up" ]]; then
              if [[ "$saved" != all ]] || { discard::git_to ign_out -C "$DISCARD_TOP" check-ignore -- "$up" && [[ -n "$ign_out" ]]; }; then
                discard::lost "$up"
              fi
              break
            fi
          done
        fi
      done
    fi
    if ((index_moves)) && [[ "$saved" != all ]]; then
      discard::lost ${untracked[@]+"${untracked[@]}"} ${ignored_files[@]+"${ignored_files[@]}"} ${ignored_dirs[@]+"${ignored_dirs[@]}"}
    elif ((index_moves > 1)); then
      discard::lost ${ignored_files[@]+"${ignored_files[@]}"} ${ignored_dirs[@]+"${ignored_dirs[@]}"}
    elif ((! unstaged_only)); then
      if [[ "$DISCARD_TARGET" == HEAD && ${#DISCARD_HEADS[@]} -gt 0 ]]; then
        targets=("${DISCARD_HEADS[@]}")
      elif ((taken_out)) || [[ "$DISCARD_TARGET" != HEAD ]]; then
        targets=("$DISCARD_TARGET")
      fi
      for t in ${targets[@]+"${targets[@]}"}; do
        if [[ "$saved" == all ]]; then
          discard::overwritten "$dir" "$t" ${ignored_files[@]+"${ignored_files[@]}"}
        else
          discard::overwritten "$dir" "$t" ${untracked[@]+"${untracked[@]}"} ${ignored_files[@]+"${ignored_files[@]}"}
        fi
        discard::overwritten_ignored_dirs "$dir" "$t" ${ignored_dirs[@]+"${ignored_dirs[@]}"}
      done
    fi
  fi
  ls_dir=$dir
  ((${#specs[@]} == 0)) && ls_dir=$DISCARD_TOP
  discard::git_to marks -C "$ls_dir" ls-files -s -v -- ${specs[@]+"${specs[@]}"} || return 1
  if ((DISCARD_RECURSES)) && [[ $'\n'"$marks" =~ $'\n'.' 160000 ' ]]; then
    discard::lost "the submodules"
  fi
  if [[ $'\n'"$marks" =~ $'\n'[a-zS]' ' ]]; then
    while IFS= read -r line; do
      [[ "$line" == [a-zS]' '* ]] && [[ -e "$ls_dir/${line#*$'\t'}" ]] && discard::lost "${line#*$'\t'}"
    done <<<"$marks"
  fi
  return 0
}

discard::ignore_rules_change() {
  local dir="$1" target out
  shift
  [[ "$DISCARD_TEXT_ALL" == *gitignore* || "$DISCARD_TEXT_ALL" == *info/exclude* || "${DISCARD_TEXT_ALL,,}" == *excludesfile* || "$DISCARD_TEXT_ALL" == *GIT_CONFIG_* ]] && return 0
  discard::git_to out -C "$dir" status --porcelain --untracked-files=all --ignore-submodules=all --no-renames -- ':(top,glob)**/.gitignore' || return 0
  [[ -n "$out" ]] && return 0
  for target in "$@"; do
    [[ "$target" == HEAD ]] && continue
    discard::fixed_target "$target" || return 0
    if discard::git_to out -C "$dir" rev-parse --verify -q --end-of-options "$target^{commit}" && [[ "$out" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]]; then
      discard::git_to out -C "$dir" diff --quiet --no-ext-diff --no-textconv --end-of-options HEAD "$out" -- ':(top,glob)**/.gitignore' || return 0
    elif [[ ! -e "$dir/$target" ]]; then
      return 0
    fi
  done
  return 1
}

discard::cleaned_nested_repos() {
  local dir="$1" include_ignored="$2" out1 out2 line
  shift 2
  local -a extra=()
  local -A base=()
  ((include_ignored)) && extra=(-x)
  discard::git_to out1 -C "$dir" -c clean.requireForce=false clean -n -d ${extra[@]+"${extra[@]}"} ${DISCARD_CLEAN_KEEP[@]+"${DISCARD_CLEAN_KEEP[@]}"} -- "$@" || return 1
  discard::git_to out2 -C "$dir" -c clean.requireForce=false clean -n -f -f -d ${extra[@]+"${extra[@]}"} ${DISCARD_CLEAN_KEEP[@]+"${DISCARD_CLEAN_KEEP[@]}"} -- "$@" || return 1
  while IFS= read -r line; do
    case "$line" in
      'Would remove '*) base["${line#Would remove }"]=1 ;;
      'Would skip repository '*) discard::lost "${line#Would skip repository }" ;;
      *) ;;
    esac
  done <<<"$out1"
  while IFS= read -r line; do
    case "$line" in
      'Would remove '*) [[ -n "${base[${line#Would remove }]+x}" ]] || discard::lost "${line#Would remove }" ;;
      'Would skip repository '*) discard::lost "${line#Would skip repository }" ;;
      *) ;;
    esac
  done <<<"$out2"
}

discard::cleaned() {
  local dir="$1" saved="$2" index_moves="$3" out line rules_change=0
  shift 3
  local -a flags=(-n) specs=(${DISCARD_SPECS[@]+"${DISCARD_SPECS[@]}"}) DISCARD_CLEAN_KEEP=(${DISCARD_CLEAN_KEEP[@]+"${DISCARD_CLEAN_KEEP[@]}"})
  if ((DISCARD_SPEC_UNKNOWN)); then
    DISCARD_WHY="a pathspec on git clean cannot be read."
    return 1
  fi
  if [[ "$saved" != everything ]] && ((DISCARD_CLEAN_KEEP_UNKNOWN)); then
    DISCARD_WHY="an exclude pattern on git clean cannot be read."
    return 1
  fi
  ((DISCARD_CLEAN_DIRS)) && flags+=(-d)
  ((DISCARD_CLEAN_FORCE > 1)) && flags+=(-f -f)
  { ((DISCARD_CLEAN_NEG_KEEP)) || discard::ignore_rules_change "$dir" "$@"; } && rules_change=1
  DISCARD_RULES_CHANGE=$rules_change
  ((rules_change && (DISCARD_CLEAN_IGNORED == 2 || DISCARD_CLEAN_NEG_KEEP))) && DISCARD_CLEAN_KEEP=()
  if [[ "$saved" == everything ]]; then
    if ((DISCARD_CLEAN_FORCE > 1)); then
      discard::cleaned_nested_repos "$dir" $((rules_change || DISCARD_CLEAN_IGNORED != 0)) ${specs[@]+"${specs[@]}"} || return 1
    fi
    return 0
  fi
  if [[ "$saved" == all ]]; then
    ((! rules_change && DISCARD_CLEAN_IGNORED == 0 && DISCARD_CLEAN_FORCE <= 1)) && return 0
    if ((rules_change)); then
      flags+=(-x)
    elif ((DISCARD_CLEAN_IGNORED != 0)); then
      flags+=(-X)
    else
      discard::cleaned_nested_repos "$dir" 0 ${specs[@]+"${specs[@]}"} || return 1
      return 0
    fi
  elif ((rules_change || DISCARD_CLEAN_IGNORED == 1)); then
    flags+=(-x)
  elif ((DISCARD_CLEAN_IGNORED == 2)); then
    flags+=(-X)
  fi
  if ((index_moves)) && [[ "$saved" != all ]]; then
    local -a st_entries=()
    discard::git_z_to st_entries -C "$dir" status --porcelain -z --untracked-files=no --ignore-submodules=all --no-renames -- || return 1
    for line in ${st_entries[@]+"${st_entries[@]}"}; do
      [[ -n "$line" && "${line:0:2}" != ' D' && "${line:0:2}" != 'D ' ]] && discard::lost "${line:3}"
    done
  fi
  discard::git_to out -C "$dir" -c clean.requireForce=false clean "${flags[@]}" ${DISCARD_CLEAN_KEEP[@]+"${DISCARD_CLEAN_KEEP[@]}"} -- ${specs[@]+"${specs[@]}"} || return 1
  while IFS= read -r line; do
    case "$line" in
      'Would remove '*) discard::lost "${line#Would remove }" ;;
      'Would skip repository '*) ((DISCARD_CLEAN_FORCE > 1)) && discard::lost "${line#Would skip repository }" ;;
      '') ;;
      *) return 1 ;;
    esac
  done <<<"$out"
  if ((DISCARD_CLEAN_FORCE > 1)) && { [[ "$saved" == all ]] || ((DISCARD_CLEAN_IGNORED == 2 && ! rules_change)); }; then
    discard::cleaned_nested_repos "$dir" 1 ${specs[@]+"${specs[@]}"} || return 1
  fi
  return 0
}

discard::list_is_plain() {
  local dir="$1" list="" how line
  ((DISCARD_LIST_NUL == 0)) && [[ -n "$DISCARD_LIST" && "$DISCARD_LIST" != - ]] && discard::known_word_to list "$DISCARD_LIST_WORD" || return 1
  [[ "$DISCARD_LIST_WORD" == --* ]] && list=${list#*=}
  [[ -n "$list" ]] || return 1
  [[ "$list" == /* || "$list" =~ ^[A-Za-z]:[/\\] ]] || list="$dir/$list"
  how=$(printf '%s\n' "$FOLDERS_RUNS" ${DISCARD_WALKS[@]+"${DISCARD_WALKS[@]}"} | folders::jq -rs --arg list "$list" --arg word "$DISCARD_LIST" '
    ($word | gsub("\\$(?<n>[A-Za-z_][A-Za-z0-9_]*)"; "${" + .n + "}")) as $word
    | if ($list | sub(".*/"; "")) as $name | any(.[1:][].writers[]; any(splits("[/=:,]"); . == $name) or contains($word)) then "other"
      else [.[0][].lists | .[$list] // (if has("*") then "other" else "file" end)] | unique | if length == 1 then .[0] else "other" end end') || return 1
  [[ "$how" == names ]] && return 0
  [[ "$how" == file && -f "$list" && -s "$list" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line=${line%$'\r'}
    [[ -n "$line" && "$line" != [:\"]* && "$line" != *[*?[\\]* && "/$line/" != */./* && "/$line/" != */../* && "$line" != */ && ! -d "$dir/$line" ]] || return 1
  done <"$list"
}

discard::judge() {
  local dir="$1" kind="$2" rc=0 missing=0 saved n i up rev_out
  local -a heads=() DISCARD_HEADS=() DISCARD_SPECS=(${DISCARD_SPECS[@]+"${DISCARD_SPECS[@]}"})
  local DISCARD_REFS_MOVE=0 DISCARD_COMMITTED=0 DISCARD_RULES_CHANGE=0 DISCARD_TARGET="${DISCARD_TARGET:-HEAD}"
  [[ -d "$dir" ]] || missing=1
  if ((missing)); then DISCARD_TOP=""; else discard::repository "$dir" || rc=$?; fi
  DISCARD_WHY="git did not say in time what it would lose in $dir."
  ((rc < 2)) && discard::done_before "$dir" || return 1
  if [[ "${DISCARD_BEFORE[0]}" == true ]]; then
    DISCARD_WHY="the folder it works in is not known."
    return 1
  fi
  if [[ "${DISCARD_BEFORE[2]}" == init ]]; then
    if ((! missing)) && [[ "${DISCARD_BEFORE[6]}" != true ]] && ! discard::in_temp "$(cd -P -- "$dir" 2>/dev/null && pwd)"; then
      DISCARD_WHY="the same command makes a new repository in $dir, which holds none of its files."
      return 1
    fi
  elif [[ -n "${DISCARD_BEFORE[2]}" ]]; then
    DISCARD_WHY="the same command puts files into $dir first (${DISCARD_BEFORE[2]}), and git may not hold them."
    return 1
  fi
  n=${DISCARD_BEFORE[11]}
  for ((i = 12; i < 12 + n; i++)); do
    [[ -f "${DISCARD_BEFORE[i]}/.git" ]] || continue
    DISCARD_WHY="the same command moves the worktree ${DISCARD_BEFORE[i]} first."
    return 1
  done
  for (( ; i < ${#DISCARD_BEFORE[@]}; i++)); do
    [[ -n "${DISCARD_BEFORE[i]}" ]] || break
    if [[ "${DISCARD_BEFORE[i]}" == -* ]]; then heads+=('?'); else heads+=("${DISCARD_BEFORE[i]}"); fi
  done
  for (( ; i < ${#DISCARD_BEFORE[@]}; i++)); do
    [[ "${DISCARD_BEFORE[i],,}" == core.* || "${DISCARD_BEFORE[i],,}" == submodule.* ]] && [[ "${DISCARD_BEFORE[i],,}" != core.hookspath=* ]] || continue
    DISCARD_WHY="git is given the setting ${DISCARD_BEFORE[i]%%=*}."
    return 1
  done
  [[ "${DISCARD_BEFORE[5]}" == true ]] && DISCARD_REFS_MOVE=1
  [[ "${DISCARD_BEFORE[9]}" == true ]] && DISCARD_COMMITTED=1
  if ((missing)) || [[ "${DISCARD_BEFORE[6]}" == true ]]; then
    [[ "${DISCARD_BEFORE[7]}" == true ]] && return 0
    up=$dir
    while [[ "$up" == */?* && ! -d "$up" ]]; do up=${up%/*}; done
    [[ "${DISCARD_BEFORE[6]}" == true && "$up" == "$dir" ]] && up=${up%/*}
    up=${up:-/}
    rc=0
    discard::repository "$up" || rc=$?
    ((rc == 1)) && return 0
    ((rc == 0)) || return 1
    dir=$up
    local -a DISCARD_SPECS=()
  elif ((rc == 1)); then
    discard::in_temp "$(cd -P -- "$dir" 2>/dev/null && pwd)" && return 0
    DISCARD_WHY="$dir is not in a git repository when this is checked."
    return 1
  fi
  ((DISCARD_IN_TEMP)) && return 0
  saved=${DISCARD_BEFORE[1]}
  if [[ "$saved" != "${DISCARD_BEFORE[8]}" ]] && ! discard::patch_safe "$dir"; then
    saved=${DISCARD_BEFORE[8]}
  fi
  if [[ "${DISCARD_BEFORE[3]}" == true && (-e "$DISCARD_GIT_DIR/MERGE_AUTOSTASH" || -e "$DISCARD_GIT_DIR/rebase-merge/autostash" || -e "$DISCARD_GIT_DIR/rebase-apply/autostash") ]]; then
    DISCARD_WHY="ending the merge or rebase brings autostashed changes back into $dir first."
    return 1
  fi
  [[ "$saved" == abort ]] && [[ ! -d "$DISCARD_GIT_DIR/rebase-merge" ]] && { [[ ! -d "$DISCARD_GIT_DIR/rebase-apply" || -e "$DISCARD_GIT_DIR/rebase-apply/applying" ]]; } && saved=""
  [[ "$saved" == everything && "$kind" == clean && "$DISCARD_CLEAN_FORCE" -le 1 ]] && return 0
  discard::filters_off "$dir" || return 1
  if [[ "$kind" != clean && -n "$DISCARD_MAYBE_TREE" ]]; then
    if discard::fixed_target "$DISCARD_MAYBE_TREE" &&
      discard::git_to rev_out -C "$dir" rev-parse --verify -q --end-of-options "${DISCARD_MAYBE_TREE}^{tree}" && [[ -n "$rev_out" ]]; then
      DISCARD_TARGET=$DISCARD_MAYBE_TREE
      kind=all
      ((${#DISCARD_SPECS[@]})) && DISCARD_SPECS=("${DISCARD_SPECS[@]:1}")
    elif [[ "$DISCARD_MAYBE_TREE" == '?' ]] || ! discard::fixed_target "$DISCARD_MAYBE_TREE" ||
      { [[ ! -e "$dir/$DISCARD_MAYBE_TREE" && ! -L "$dir/$DISCARD_MAYBE_TREE" ]] &&
        ! discard::git_to rev_out -C "$dir" ls-files --error-unmatch -- "$DISCARD_MAYBE_TREE"; }; then
      DISCARD_TARGET='?'
      kind=all
      DISCARD_SPECS=()
    fi
  fi
  DISCARD_LOST=() DISCARD_LOST_COUNT=0
  n=${DISCARD_BEFORE[4]}
  if [[ "$kind" == clean ]]; then
    discard::cleaned "$dir" "$saved" "$n" ${heads[@]+"${heads[@]}"} || return 1
  else
    discard::tracked_and_untracked "$dir" "$kind" "$saved" "$n" ${heads[@]+"${heads[@]}"} || return 1
  fi
  local wrote_saved=0
  if [[ "$saved" == everything ]]; then
    [[ "$kind" != clean || "$DISCARD_CLEAN_FORCE" -le 1 ]] && wrote_saved=1
  elif [[ "$saved" == all ]]; then
    if [[ "$kind" == clean ]]; then
      ((! DISCARD_CLEAN_IGNORED && ! DISCARD_CLEAN_NEG_KEEP && ! DISCARD_CLEAN_KEEP_UNKNOWN && ! DISCARD_RULES_CHANGE && DISCARD_CLEAN_FORCE <= 1 && ! DISCARD_REFS_MOVE && ${#heads[@]} == 0)) && wrote_saved=1
    elif [[ "$DISCARD_TARGET" == HEAD && "$DISCARD_REFS_MOVE" == 0 && ${#heads[@]} -eq 0 ]]; then
      wrote_saved=1
    fi
  fi
  if ((! DISCARD_LOST_COUNT)); then
    if [[ "${DISCARD_BEFORE[10]}" == true ]] && ((! wrote_saved)); then
      DISCARD_WHY="the same command writes files in $dir first, and git may not hold them."
      return 1
    fi
    return 0
  fi
  { [[ "${DISCARD_BEFORE[10]}" != true ]] || ((wrote_saved)); } && [[ -n "$DISCARD_LIST" && ${#DISCARD_SPECS[@]} -eq 0 ]] && discard::list_is_plain "$dir" && return 0
  printf -v DISCARD_WHY '%s, ' "${DISCARD_LOST[@]}"
  DISCARD_WHY=${DISCARD_WHY%, }
  ((DISCARD_LOST_COUNT > ${#DISCARD_LOST[@]})) && DISCARD_WHY+=" and $((DISCARD_LOST_COUNT - ${#DISCARD_LOST[@]})) more"
  DISCARD_WHY="git holds no copy of these in $dir: $DISCARD_WHY."
  return 1
}

discard::known_word_to() {
  printf -v "$1" '%s' "$2"
  [[ "$2" == *['$`']* ]] || return 0
  [[ "$2" != *['`(']* ]] && folders::values "$2" "${DISCARD_FRAME_TEXTS[-1]}" && ((${#FOLDERS_VALUES[@]} == 1)) || return 1
  printf -v "$1" '%s' "${FOLDERS_VALUES[0]}"
}

discard::read_specs() {
  local word
  DISCARD_SPECS=()
  for word in "$@"; do
    [[ "$word" == *'{'* || "$word" == '~'* ]] && {
      DISCARD_SPECS=()
      return 1
    }
    discard::known_word_to word "$word" || {
      DISCARD_SPECS=()
      return 1
    }
    DISCARD_SPECS+=("$word")
  done
}

discard::read_clean() {
  local word rest i
  local -a specs=()
  DISCARD_TARGET=HEAD DISCARD_FROM_TREE=0 DISCARD_RECURSES=0 DISCARD_LIST="" DISCARD_SPEC_UNKNOWN=0 DISCARD_MAYBE_TREE=""
  DISCARD_CLEAN_DIRS=0 DISCARD_CLEAN_IGNORED=0 DISCARD_CLEAN_FORCE=0 DISCARD_CLEAN_KEEP=() DISCARD_CLEAN_KEEP_UNKNOWN=0 DISCARD_CLEAN_NEG_KEEP=0
  while (($#)); do
    word=$1
    shift
    case "$word" in
      --)
        specs+=("$@")
        break
        ;;
      --f*)
        [[ "$word" == *['$`{']* ]] && DISCARD_SPEC_UNKNOWN=1
        DISCARD_CLEAN_FORCE=$((DISCARD_CLEAN_FORCE + 1))
        ;;
      --e*=*)
        word=${word#*=}
        if [[ -n "$word" && "$word" != *'{'* && "$word" != '~'* ]] && discard::known_word_to word "$word"; then
          [[ "$word" == '!'* ]] && DISCARD_CLEAN_NEG_KEEP=1
          DISCARD_CLEAN_KEEP+=("--exclude=$word")
        else
          DISCARD_CLEAN_KEEP_UNKNOWN=1
        fi
        ;;
      --e*)
        [[ "$word" == *['$`{']* ]] && DISCARD_SPEC_UNKNOWN=1
        word=${1-}
        (($#)) && shift
        if [[ -n "$word" && "$word" != *'{'* && "$word" != '~'* ]] && discard::known_word_to word "$word"; then
          [[ "$word" == '!'* ]] && DISCARD_CLEAN_NEG_KEEP=1
          DISCARD_CLEAN_KEEP+=("--exclude=$word")
        else
          DISCARD_CLEAN_KEEP_UNKNOWN=1
        fi
        ;;
      --quiet | --dry-run | --interactive) ;;
      --*) DISCARD_SPEC_UNKNOWN=1 ;;
      -*)
        if [[ "$word" == *['$`{']* ]]; then
          DISCARD_SPEC_UNKNOWN=1
          continue
        fi
        rest=${word#-}
        for ((i = 0; i < ${#rest}; i++)); do
          case "${rest:i:1}" in
            d) DISCARD_CLEAN_DIRS=1 ;;
            x) DISCARD_CLEAN_IGNORED=1 ;;
            X) DISCARD_CLEAN_IGNORED=2 ;;
            f) DISCARD_CLEAN_FORCE=$((DISCARD_CLEAN_FORCE + 1)) ;;
            q | n | i) ;;
            e)
              word=${rest:i+1}
              if [[ -z "$word" ]]; then
                word=${1-}
                (($#)) && shift
              fi
              if [[ -n "$word" && "$word" != *'{'* && "$word" != '~'* ]] && discard::known_word_to word "$word"; then
                [[ "$word" == '!'* ]] && DISCARD_CLEAN_NEG_KEEP=1
                DISCARD_CLEAN_KEEP+=("--exclude=$word")
              else
                DISCARD_CLEAN_KEEP_UNKNOWN=1
              fi
              break
              ;;
            *) DISCARD_SPEC_UNKNOWN=1 ;;
          esac
        done
        ;;
      *)
        if [[ "$word" == *['$`{']* ]]; then
          if ! discard::known_word_to word "$word" || [[ "$word" == -* ]]; then
            DISCARD_SPEC_UNKNOWN=1
            continue
          fi
        fi
        specs+=("$word")
        ;;
    esac
  done
  discard::read_specs ${specs[@]+"${specs[@]}"} || DISCARD_SPEC_UNKNOWN=1
}

discard::is_opt() {
  local full="$1" word="$2" min="$3" p=${2#--}
  [[ "$word" == --* && ${#p} -ge $min && "$full" == "$p"* ]]
}

discard::read_target() {
  local sub="$1" word after=0 dashes=0 unread=0
  shift
  local -a before=() specs=()
  DISCARD_TARGET=HEAD DISCARD_FROM_TREE=0 DISCARD_RECURSES=0 DISCARD_LIST="" DISCARD_LIST_NUL=0 DISCARD_MAYBE_TREE=""
  while (($#)); do
    word=$1
    shift
    if ((after)); then
      specs+=("$word")
      continue
    fi
    case "$sub:$word" in
      *:--) after=1 dashes=1 ;;
      restore:-s | restore:--so*=* | restore:--so* | restore:-s?*)
        case "$word" in
          --*=*) word=${word#*=} ;;
          -s?*) word=${word#-s} ;;
          *)
            word=${1-}
            (($#)) && shift
            ;;
        esac
        DISCARD_TARGET=$word DISCARD_FROM_TREE=1
        ;;
      *:--recurse*) DISCARD_RECURSES=1 ;;
      *:--pathspec-fr*=*) DISCARD_LIST=${word#*=} DISCARD_LIST_WORD=$word ;;
      *:--pathspec-fr*)
        DISCARD_LIST=${1:-?} DISCARD_LIST_WORD=${1:-?}
        (($#)) && shift
        ;;
      *:--pathspec-file-nul) DISCARD_LIST_NUL=1 ;;
      restore:-[A-Za-z]*s)
        DISCARD_TARGET=${1:-?} DISCARD_FROM_TREE=1
        (($#)) && shift
        ;;
      restore:-[A-Za-z]*s?*)
        DISCARD_TARGET=${word#*s} DISCARD_FROM_TREE=1
        ;;
      checkout:-[A-Za-z]*[bB] | switch:-[A-Za-z]*[cC])
        DISCARD_FROM_TREE=1
        (($#)) && shift
        ;;
      *:--no-pathspec-fr*) DISCARD_LIST="" DISCARD_LIST_WORD="" DISCARD_LIST_NUL=0 ;;
      *:--no-pathspec-file-nul) DISCARD_LIST_NUL=0 ;;
      *:--hard | *:--force | *:--quiet | *:--discard-changes | *:--staged | *:--worktree | *:--detach | *:--ours | *:--theirs | *:--merge | *:--progress | *:--no-* | *:--*=*) ;;
      checkout:--conflict | restore:--conflict | switch:--conflict | checkout:--orphan | switch:--orphan | switch:--create | switch:--force-create) (($#)) && shift ;;
      *:--*)
        if { [[ "$sub" == checkout || "$sub" == restore ]] && discard::is_opt conflict "$word" 1; } ||
          { [[ "$sub" == checkout || "$sub" == switch ]] && discard::is_opt orphan "$word" 2; } ||
          { [[ "$sub" == switch ]] && { discard::is_opt conflict "$word" 2 || discard::is_opt create "$word" 2 || discard::is_opt force-create "$word" 7; }; }; then
          (($#)) && shift
        else
          unread=1
        fi
        ;;
      checkout:-b | checkout:-B | switch:-c | switch:-C) (($#)) && shift ;;
      *:-?*) ;;
      *) before+=("$word") ;;
    esac
  done
  case "$sub" in
    reset | switch) ((${#before[@]})) && DISCARD_TARGET=${before[0]} ;;
    restore) specs=(${before[@]+"${before[@]}"} ${specs[@]+"${specs[@]}"}) ;;
    *)
      if ((${#before[@]})); then
        if ((dashes)); then
          DISCARD_TARGET=${before[0]} DISCARD_FROM_TREE=1
          before=("${before[@]:1}")
        elif [[ "${before[0]}" != :* && "${before[0]}" != . ]]; then
          if discard::known_word_to DISCARD_MAYBE_TREE "${before[0]}"; then
            [[ "$DISCARD_MAYBE_TREE" == -* ]] && DISCARD_MAYBE_TREE='?'
          else
            DISCARD_MAYBE_TREE='?'
          fi
        fi
      fi
      specs=(${before[@]+"${before[@]}"} ${specs[@]+"${specs[@]}"})
      ;;
  esac
  discard::known_word_to DISCARD_TARGET "$DISCARD_TARGET" || DISCARD_TARGET='?'
  [[ "$DISCARD_TARGET" == -* ]] && DISCARD_TARGET='?'
  if ((unread)); then
    DISCARD_TARGET='?' DISCARD_FROM_TREE=1 DISCARD_MAYBE_TREE="" specs=()
  fi
  discard::read_specs ${specs[@]+"${specs[@]}"}
}

discard::or_refuse() {
  local posture="${_GAB_POSTURE:-}" rc=0
  _GAB_POSTURE=closed
  "$@" || rc=1
  _GAB_POSTURE=$posture
  return "$rc"
}

discard::loses_nothing() { discard::or_refuse discard::decide "$@"; }

discard::decide() {
  local kind="$1" sub="$2" n="$3" dirs dir IFS=$' \t\n'
  shift 3
  local -a seg=("${@:1:n}") args=("${@:n+1}")
  : "${DISCARD_DEADLINE_ABS:=$((SECONDS + DISCARD_MAX_SECONDS))}"
  local DISCARD_DEADLINE="${DISCARD_DEADLINE:-$((SECONDS + DISCARD_SECONDS))}"
  ((DISCARD_DEADLINE > DISCARD_DEADLINE_ABS)) && DISCARD_DEADLINE=$DISCARD_DEADLINE_ABS
  DISCARD_WHY="the folder it works in is not known."
  printf -v DISCARD_TEXT_ALL '%s\n' "${DISCARD_FRAME_TEXTS[@]}"
  [[ -d "${HOOK_CWD:-${CLAUDE_PROJECT_DIR:-.}}" ]] || return 1
  discard::runs "${HOOK_CWD:-${CLAUDE_PROJECT_DIR:-.}}" "${seg[@]}" || return 1
  if [[ "$sub" == clean ]]; then discard::read_clean ${args[@]+"${args[@]}"}; else discard::read_target "$sub" ${args[@]+"${args[@]}"}; fi
  ((DISCARD_FROM_TREE)) && kind=all
  dirs=$(printf '%s' "$FOLDERS_RUNS" | folders::jq -r 'if any(.[]; .elsewhere or .at == null) then empty else [.[].at[]] | unique | .[] end') && [[ -n "$dirs" ]] || return 1
  discard::read_reals || return 1
  n=0
  while IFS= read -r dir; do
    ((++n <= DISCARD_MAX_FOLDERS)) && discard::judge "$dir" "$kind" || return 1
  done <<<"$dirs"
  DISCARD_WHY=""
}

discard::answer_json() {
  local input frame lib
  for lib in hook-json hook-path hook-git hook-shell-words hook-bash-parse; do
    # shellcheck source=/dev/null
    source "$_DISCARD_HERE/$lib.sh" || return 70
  done
  input=$(cat) || return 70
  local -a frames=() words=() ask=()
  eval "$(printf '%s' "$input" | folders::jq -r '"HOOK_CWD=\(.cwd | @sh); frames=(\(.frames | map(tojson) | @sh)); ask=(\([.kind, .sub] + [.words | length | tostring] + .words + .args | @sh))"')"
  ((${#frames[@]} && ${#ask[@]} > 2)) || return 70
  for frame in "${frames[@]}"; do
    eval "words=($(printf '%s' "$frame" | folders::jq -r '@sh'))"
    discard::enter "${words[@]}"
  done
  discard::loses_nothing "${ask[@]}" && return 0
  printf '%s' "${DISCARD_WHY^}"
  return 1
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -uo pipefail
  discard::answer_json
  exit
fi
