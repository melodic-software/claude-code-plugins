#!/usr/bin/env bash
set -uo pipefail

CAP=4
input=$(cat)
[[ "$input" == *--test* || "$input" == *ruff* || "$input" == *py*test* ]] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
cmd=$(jq -r '.tool_input.command // empty' <<<"$input" 2>/dev/null) || exit 0

block() {
  printf 'BLOCKED: %s\n' "$1" >&2
  exit 2
}
refuse() {
  block "$1. Run node suites with --test-concurrency=$CAP or lower, or scripts/node-test.mjs: this host is shared by many sessions."
}

word='(([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|env|exec|time|command|nice|do|then|else|elif|if|while|until|!|timeout([[:space:]]+-[^[:space:]]+)*[[:space:]]+[0-9.]+[smhd]?)[[:space:]]+)*'
lead="^[[:space:]]*${word}"
runner='((uvx|uv[[:space:]]+run|uv[[:space:]]+tool[[:space:]]+run|pipx[[:space:]]+run)[[:space:]]+(--?[^[:space:]]+[[:space:]]+)*)'
py_m='([^[:space:]]*/)?python[0-9.]*([[:space:]]+-[A-Za-z]+)*[[:space:]]+-m[[:space:]]+'
node_cmd="${lead}([^[:space:]]*/)?node[[:space:]]"
cap_arg='--test-concurrency[=[:space:]]+([0-9]+)'
bare_test='[[:space:]]--test([[:space:]]|$)'
file_arg='[^[:space:]]+\.[cm]?[jt]s([[:space:]]|$)'
ruff_cmd="${lead}(([^[:space:]]*/)?ruff|${runner}ruff([=@][^[:space:]]*)?|${runner}?${py_m}ruff)([[:space:]]|$)"
bare_pytest="${lead}(${runner}?(pytest|py\.test)|${runner}([^[:space:]]*/)?python[0-9.]*([[:space:]]+-[A-Za-z]+)*[[:space:]]+-m[[:space:]]+pytest|python[0-9.]*([[:space:]]+-[A-Za-z]+)*[[:space:]]+-m[[:space:]]+pytest)([[:space:]]|$)"

cd_cmd="${lead}(cd|pushd|popd)([[:space:]]|$)"
redirect='^[0-9]*(<<<|[<>]+&?|&>)$'
repo_loaded=0 moved=0
elsewhere=' A run on another repository passes when it names that repository by literal path, with no cd or shell expansion.'

# Sets REPLY to the physical path of directory $1, in Windows form under Git Bash.
canon() {
  REPLY=$(cd -- "$1" 2>/dev/null && { pwd -W 2>/dev/null || pwd -P; })
  [[ -n "$REPLY" ]]
}

# Sets REPLY to the deepest existing directory at or above path $1.
existing_dir() {
  local p=$1 up
  while [[ ! -d "$p" ]]; do
    up=${p%[/\\]*}
    [[ -z "$up" ]] && up=/
    [[ "$up" =~ ^[A-Za-z]:$ ]] && up+=/
    [[ "$up" == "$p" ]] && return 1
    p=$up
  done
  REPLY=$p
}

load_repo() {
  repo_loaded=1 repo_common='' repo_roots=()
  hook_cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null) || hook_cwd=''
  [[ -n "${CLAUDE_PROJECT_DIR:-}" ]] && canon "$CLAUDE_PROJECT_DIR" || return 0
  repo_roots=("$REPLY")
  repo_common=$(git -C "$CLAUDE_PROJECT_DIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || repo_common=''
  [[ -n "$repo_common" ]] || return 0
  local line
  while IFS= read -r line; do
    [[ "$line" == 'worktree '* ]] && repo_roots+=("${line#worktree }")
  done < <(git -C "$CLAUDE_PROJECT_DIR" worktree list --porcelain 2>/dev/null)
}

# Succeeds when directory $1 lies in a checkout of this repository, or, when $2 is 1,
# holds one beneath it for a recursive run to reach.
dir_in_repo() {
  local d=$1 c root hit=1
  shopt -s nocasematch
  if [[ -n "$repo_common" ]] && c=$(git -C "$d" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) &&
    [[ "$c" == "$repo_common" ]]; then
    hit=0
  elif ! canon "$d"; then
    hit=0
  else
    for root in "${repo_roots[@]}"; do
      [[ "$REPLY/" == "$root"/* || ("$2" == 1 && "$root/" == "$REPLY"/*) ]] && hit=0 && break
    done
  fi
  shopt -u nocasematch
  return "$hit"
}

# Succeeds when ruff or pytest in segment $1, whose arguments start at offset $2, may
# operate on this repository: any argument or the working directory it falls back to.
aims_here() {
  ((repo_loaded)) || load_repo
  ((${#repo_roots[@]})) || return 0
  local cwd=$hook_cwd tok p named=0 skip=0
  [[ "$cwd" == /* || "$cwd" == [A-Za-z]:[/\\]* ]] && [[ -d "$cwd" ]] || cwd=''
  [[ "$moved" == 1 || "${1:0:$2}" == *--directory* ]] && cwd=''
  set -f
  for tok in ${1:$2}; do
    ((skip)) && skip=0 && continue
    [[ "$tok" == *[\$\`]* ]] && set +f && return 0
    case "$tok" in
      [0-9]'>'* | [0-9]'<'* | '>'* | '<'* | '&>'*)
        [[ "$tok" =~ $redirect ]] && skip=1
        continue
        ;;
      --*=*[*?[]*) continue ;;
      --*=*) tok=${tok#*=} ;;
      -*) continue ;;
    esac
    case "$tok" in
      \~ | \~[/\\]*)
        [[ -n "${HOME:-}" ]] || { set +f && return 0; }
        p=$HOME${tok:1}
        ;;
      \~*) set +f && return 0 ;;
      /* | [A-Za-z]:[/\\]* | \\\\*) p=$tok ;;
      *)
        [[ -n "$cwd" ]] || { set +f && return 0; }
        p=$cwd/$tok
        ;;
    esac
    if [[ -f "$p" ]]; then
      existing_dir "${p%[/\\]*}" && dir_in_repo "$REPLY" 0 && set +f && return 0
    elif [[ -d "$p" ]]; then
      dir_in_repo "$p" 1 && set +f && return 0
    elif [[ "$tok" == *[/\\*?[\{]* ]]; then
      { ! existing_dir "$p" || dir_in_repo "$REPLY" 1; } && set +f && return 0
    else
      continue
    fi
    named=1
  done
  set +f
  ((named)) && return 1
  [[ -n "$cwd" ]] || return 0
  dir_in_repo "$cwd" 1
}

check_invocation() {
  [[ "$1" =~ $ruff_cmd ]] && aims_here "$1" "${#BASH_REMATCH[0]}" &&
    block "ruff outside scripts/run-ruff.sh can disagree with the CI pin. Run bash scripts/run-ruff.sh <ruff args> (it passes arguments through and resolves the pinned version).$elsewhere"
  [[ "$1" =~ $bare_pytest ]] && aims_here "$1" "${#BASH_REMATCH[0]}" &&
    block "a bare pytest misses the repository venv. Run bash scripts/run-test-file.sh <path/to/test_*.py>, or name the interpreter (.work/venv/bin/python -m pytest ...).$elsewhere"
  [[ "$1" =~ $node_cmd ]] || return 0
  if [[ "$1" =~ $cap_arg ]]; then
    local n=$((10#${BASH_REMATCH[1]}))
    ((n == 0)) && refuse "--test-concurrency=0 runs one test process per core"
    ((n > CAP)) && refuse "--test-concurrency=$n is above the cap of $CAP"
    return 0
  fi
  [[ "$1" =~ $bare_test ]] && ! [[ "$1" =~ $file_arg ]] &&
    refuse "node --test with no test file and no --test-concurrency runs every discovered file, one process per core"
  return 0
}

LC_ALL=C
nl=$'\n'
qt='["'"'"']?'
anywhere="(^|[${nl};&|(\`])[[:space:]]*${word}${qt}([^[:space:]]*/)?(node|ruff|pytest|py\.test|uvx|uv|pipx|python[0-9.]*)${qt}([[:space:]]|$)"
[[ "$cmd" =~ $anywhere ]] || exit 0

text_sep=$'[;&|()`\n]'
open="\$$nl"
segments='' stack='' heredocs=() i=0 len=${#cmd}
while ((i < len)); do
  c=${cmd:i:1} top=${stack: -1}
  if [[ "$top" == D ]]; then
    case "$c" in
      \\) n=${cmd:i+1:1} && segments+=${n//$text_sep/_} && ((i += 2)) && continue ;;
      '"') stack=${stack%?} ;;
      '`') stack+=B segments+=$open ;;
      '$') [[ "${cmd:i+1:1}" == '(' ]] && stack+=C segments+=$open && ((++i)) || segments+=$c ;;
      *) segments+=${c//$text_sep/_} ;;
    esac
    ((i++))
    continue
  fi
  case "$c" in
    \\) n=${cmd:i+1:1} && segments+=${n//$text_sep/_} && ((i += 2)) && continue ;;
    "'")
      q=${cmd:i+1} q=${q%%\'*}
      segments+=${q//$text_sep/_}
      ((i += ${#q} + 2))
      continue
      ;;
    '"') stack+=D ;;
    '`') [[ "$top" == B ]] && stack=${stack%?} segments+="$nl"'_ ' || stack+=B segments+=$open ;;
    '$') [[ "${cmd:i+1:1}" == '(' ]] && stack+=C segments+=$open && ((++i)) || segments+=$c ;;
    '(') stack+=C segments+=$open ;;
    ')')
      [[ "$top" == C ]] && stack=${stack%?}
      segments+="$nl"'_ '
      ;;
    ';' | '&' | '|') segments+=$nl ;;
    '#')
      if ((i == 0)) || [[ "${cmd:i-1:1}" == [[:space:]\;\&\|\(] ]]; then
        rest=${cmd:i} rest=${rest%%"$nl"*}
        ((i += ${#rest}))
        continue
      fi
      segments+=$c
      ;;
    '<')
      if [[ "${cmd:i:3}" == '<<<' ]]; then
        segments+='<<<'
        ((i += 3))
        continue
      elif [[ "${cmd:i:2}" != '<<' ]]; then
        segments+=$c
      else
        rest=${cmd:i+2} rest=${rest#-} rest=${rest#"${rest%%[! $'\t']*}"}
        word=${rest%%[$' \t\n;&|()<>']*}
        i=$((len - ${#rest} + ${#word}))
        word=${word//[\'\"\\]/}
        heredocs+=("$word") segments+=' '
        continue
      fi
      ;;
    "$nl")
      segments+=$nl
      for delim in "${heredocs[@]}"; do
        while ((i < len)); do
          line=${cmd:i+1} line=${line%%"$nl"*} start=$((i + 1))
          ((i += ${#line} + 1))
          body=${line#"${line%%[! $'\t']*}"}
          [[ "$body" == "$delim" ]] && break
          if [[ "$body" == "$delim)"* ]]; then
            i=$((start + ${#line} - ${#body} + ${#delim} - 1))
            break
          fi
        done
      done
      heredocs=()
      ;;
    *) segments+=$c ;;
  esac
  ((i++))
done

while IFS= read -r segment; do
  [[ "$segment" =~ $cd_cmd ]] && moved=1
  check_invocation "$segment"
done <<<"$segments"
exit 0
