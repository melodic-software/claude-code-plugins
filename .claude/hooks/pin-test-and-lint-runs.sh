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
runner='((uvx|uv[[:space:]]+run|uv[[:space:]]+tool[[:space:]]+run|pipx[[:space:]]+run)[[:space:]]+(--?[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?[[:space:]]+)*)'
py_m='([^[:space:]]*/)?python[0-9.]*([[:space:]]+-[A-Za-z]+)*[[:space:]]+-m[[:space:]]+'
node_cmd="${lead}([^[:space:]]*/)?node[[:space:]]"
cap_arg='--test-concurrency[=[:space:]]+([0-9]+)'
bare_test='[[:space:]]--test([[:space:]]|$)'
file_arg='[^[:space:]]+\.[cm]?[jt]s([[:space:]]|$)'
ruff_cmd="${lead}(([^[:space:]]*/)?ruff|${runner}ruff([=@][^[:space:]]*)?|${runner}?${py_m}ruff)([[:space:]]|$)"
bare_pytest="${lead}(${runner}?(pytest|py\.test)|${runner}([^[:space:]]*/)?python[0-9.]*([[:space:]]+-[A-Za-z]+)*[[:space:]]+-m[[:space:]]+pytest|python[0-9.]*([[:space:]]+-[A-Za-z]+)*[[:space:]]+-m[[:space:]]+pytest)([[:space:]]|$)"

cd_cmd="${lead}(builtin[[:space:]]+)?(cd|pushd|popd)([[:space:]]|$)"
assign_open="${lead}[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*\$"
redirect='^[0-9]*(<<<|[<>]+&?|&>)$'
marker=.claude/hooks/pin-test-and-lint-runs.sh
# Options that take no value; the word after any other option may be its value, which
# can still reach this repository but never names the run's target.
ruff_flags='--fix --unsafe-fixes --show-fixes --diff --watch --fix-only --ignore-noqa --preview
  --statistics --add-noqa --add-ignore --show-files --show-settings --help --respect-gitignore
  --force-exclude --no-cache --exit-zero --exit-non-zero-on-fix --exit-non-zero-on-format --check
  --verbose --quiet --silent --isolated'
pytest_flags='--markers --exitfirst --strict-config --strict-markers --strict --fixtures --funcargs
  --fixtures-per-test --pdb --trace --runxfail --lf --last-failed --ff --failed-first --nf
  --new-first --cache-clear --sw --stepwise --sw-skip --stepwise-skip --sw-reset --stepwise-reset
  --verbose --quiet --disable-warnings --disable-pytest-warnings --showlocals --xfail-tb
  --full-trace --collect-only --co --pyargs --noconftest --keep-duplicates --collect-in-virtualenv
  --continue-on-collection-errors --doctest-modules --doctest-ignore-import-errors
  --doctest-continue-on-failure --version --help --disable-plugin-autoload --trace-config
  --setup-only --setup-show --setup-plan --force-short-summary --looponfail'
nl=$'\n' tab=$'\t' us=$'\x1f'
repo_loaded=0 moved=0 memo=''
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
# holds one beneath it for a recursive run to reach. A checkout is a worktree of the
# project's repository or any clone that carries this hook.
dir_in_repo() {
  local key="$nl$2$1$tab" c root hit=1
  if [[ "$memo" == *"$key"* ]]; then
    c=${memo#*"$key"}
    return "${c:0:1}"
  fi
  shopt -s nocasematch
  if c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir --show-toplevel 2>/dev/null) &&
    { [[ -n "$repo_common" && "${c%%"$nl"*}" == "$repo_common" ]] || [[ -f "${c#*"$nl"}/$marker" ]]; }; then
    hit=0
  elif ! canon "$1"; then
    hit=0
  else
    REPLY=${REPLY%"${REPLY##*[!/]}"}
    for root in "${repo_roots[@]}"; do
      [[ "$REPLY/" == "$root"/* || ("$2" == 1 && "$root/" == "$REPLY"/*) ]] && hit=0 && break
    done
  fi
  shopt -u nocasematch
  memo+=$key$hit
  return "$hit"
}

# Sets REPLY to the directory uv runs in when segment head $1 passes --directory, or to
# empty when that directory is not a literal, existing path.
uv_directory() {
  REPLY=''
  [[ "${1#*--directory}" != *--directory* && "$1" =~ --directory[=[:space:]]+([^[:space:]]+) ]] || return 0
  local d=${BASH_REMATCH[1]//$us/ }
  [[ "$d" == *[\$\`~]* ]] && return 0
  case "$d" in
    /* | [A-Za-z]:[/\\]*) ;;
    *)
      [[ -n "$2" ]] || return 0
      d=$2/$d
      ;;
  esac
  [[ -d "$d" ]] && REPLY=$d
  return 0
}

# Succeeds when the $3 (ruff or pytest) run in segment $1, whose arguments start at
# offset $2, may operate on this repository: any argument or the working directory it
# falls back to.
aims_here() {
  ((repo_loaded)) || load_repo
  ((${#repo_roots[@]})) || return 0
  local head=${1:0:$2} cwd=$hook_cwd tok p named=0 skip=0 sub=0 pend=0 isval flags=$pytest_flags letters=xsvqlVhdf
  [[ "$head" == *PYTEST_ADDOPTS=* ]] && return 0
  [[ "$3" == ruff ]] && sub=1 flags=$ruff_flags letters=wnevqsh
  [[ "$cwd" == /* || "$cwd" == [A-Za-z]:[/\\]* ]] && [[ -d "$cwd" ]] || cwd=''
  ((moved)) && cwd=''
  if [[ "$head" == *--directory* ]]; then
    uv_directory "$head" "$cwd"
    cwd=$REPLY
  fi
  set -f
  for tok in ${1:$2}; do
    ((skip)) && skip=0 && continue
    tok=${tok//$us/ }
    [[ "$tok" == *[\$\`]* || "$tok" == @* ]] && set +f && return 0
    isval=$pend pend=0
    case "$tok" in
      [0-9]'>'* | [0-9]'<'* | '>'* | '<'* | '&>'*)
        [[ "$tok" =~ $redirect ]] && skip=1
        continue
        ;;
      --) continue ;;
      --*=*[*?[]*) continue ;;
      --*=*) tok=${tok#*=} isval=1 ;;
      --*)
        [[ " $flags " == *[[:space:]]"$tok"[[:space:]]* || "$tok" == --no-* ]] || pend=1
        continue
        ;;
      -*)
        [[ "${tok:1}" =~ [^$letters] ]] && pend=1
        continue
        ;;
    esac
    if ((sub && ! isval)); then
      sub=0
      case "$tok" in check | format | rule | config | linter | clean | server | analyze | version | help) continue ;; esac
    fi
    tok=${tok%%::*}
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
      [[ "$tok" == *[*?[\{]* && "$tok" == *..* ]] && set +f && return 0
      { ! existing_dir "$p" || dir_in_repo "$REPLY" 1; } && set +f && return 0
    else
      continue
    fi
    ((isval)) || named=1
  done
  set +f
  ((named)) && return 1
  [[ -n "$cwd" ]] || return 0
  dir_in_repo "$cwd" 1
}

check_invocation() {
  [[ "$1" =~ $ruff_cmd ]] && aims_here "$1" "${#BASH_REMATCH[0]}" ruff &&
    block "ruff outside scripts/run-ruff.sh can disagree with the CI pin. Run bash scripts/run-ruff.sh <ruff args> (it passes arguments through and resolves the pinned version).$elsewhere"
  [[ "$1" =~ $bare_pytest ]] && aims_here "$1" "${#BASH_REMATCH[0]}" pytest &&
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
qt='["'"'"']?'
anywhere="(^|[${nl};&|(\`])[[:space:]]*${word}${qt}([^[:space:]]*/)?(node|ruff|pytest|py\.test|uvx|uv|pipx|python[0-9.]*)${qt}([[:space:]]|$)"
[[ "$cmd" =~ $anywhere ]] || exit 0

text_sep=$'[;&|()`\n]'
open="\$$nl"

# Appends quoted text $1, keeping its blanks inside one word.
quoted() {
  local t=${1//$text_sep/_}
  segments+=${t//[[:blank:]]/$us}
}

# Opens a substitution; one inside a leading assignment, which the command still follows,
# is pushed as $2 instead of $1.
sub_open() {
  if [[ "${segments##*"$nl"}" =~ $assign_open ]]; then stack+=$2; else stack+=$1; fi
  segments+=$open
}

# Closes the innermost substitution, leaving a placeholder assignment where the
# command still follows it and an opaque word otherwise.
sub_close() {
  local top=${stack: -1}
  stack=${stack%?}
  if [[ "$top" == [bc] ]]; then segments+="$nl"'_=_'; else segments+="$nl"'_ '; fi
}

segments='' stack='' heredocs=() i=0 len=${#cmd}
while ((i < len)); do
  c=${cmd:i:1} top=${stack: -1}
  if [[ "$top" == D ]]; then
    case "$c" in
      \\)
        n=${cmd:i+1:1}
        [[ "$n" == [\$\`\"\\$nl] ]] || segments+=\\
        [[ "$n" == "$nl" ]] || quoted "$n"
        ((i += 2))
        continue
        ;;
      '"') stack=${stack%?} ;;
      '`') sub_open B b ;;
      '$')
        if [[ "${cmd:i+1:1}" == '(' ]]; then
          sub_open C c
          ((++i))
        else
          segments+=$c
        fi
        ;;
      *) quoted "$c" ;;
    esac
    ((i++))
    continue
  fi
  case "$c" in
    \\)
      n=${cmd:i+1:1}
      [[ "$n" == "$nl" ]] || quoted "$n"
      ((i += 2))
      continue
      ;;
    "'")
      q=${cmd:i+1} q=${q%%\'*}
      quoted "$q"
      ((i += ${#q} + 2))
      continue
      ;;
    '"') stack+=D ;;
    '`') if [[ "$top" == [Bb] ]]; then sub_close; else sub_open B b; fi ;;
    '$')
      if [[ "${cmd:i+1:1}" == '(' ]]; then
        sub_open C c
        ((++i))
      else
        segments+=$c
      fi
      ;;
    '(') stack+=C segments+=$open ;;
    ')') if [[ "$top" == [Cc] ]]; then sub_close; else segments+="$nl"'_ '; fi ;;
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
