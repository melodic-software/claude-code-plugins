#!/bin/sh
# shellcheck shell=bash
case "$0" in
  */*) here="${0%/*}" ;;
  *) here=. ;;
esac
# shellcheck disable=SC2292 # outside-limit: POSIX sh reads this line before bash runs it, so no [[ ]]
for lib in "$here/check-lib.sh" "$here/../lib/check-lib.sh" "$here/../lib/git-hooks/check-lib.sh"; do
  [ ! -f "$lib" ] || break
done
# shellcheck source=../lib/check-lib.sh
. "$lib" || exit 1
set -uo pipefail

if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then
  cat <<'EOF'
code-tidying comment-lint: fail a comment a change adds outside the comment posture, or
one it leaves in place without the link or directive that let it pass (not in a merge).

  comment-lint.sh               the staged changes (git runs it as pre-commit)
  comment-lint.sh --worktree    the uncommitted changes against HEAD, untracked files included

Reads the team file <home>/comment-policy.yaml: comment_lint (off, the default, report or
block), comment_lint_allow (extended regular expressions a comment may match),
comment_lint_exclude (path globs of files the lint skips, each skip named on stderr:
* and ? stay within one path segment, ** spans segments), comment_lint_keep_opening
(path globs, same syntax, of files whose opening comment block passes: the contiguous
comment lines after an optional shebang and any blank or set - lines).
doc_scope (all, the default, public or none) and doc_max_lines (1 to 40, default: no limit) say
which doc comments pass and with how many lines of text at most. What each language keeps:
https://github.com/melodic-software/standards/blob/main/components/comment-policy/README.md#doc-comments
comment_posture and class_c_max_lines (the most lines a linked comment paragraph may
run, 1 to 40, default 2) come from the team file and the personal override
<home>/comment-policy.local.yaml; a userConfig value never reaches a git hook.
A key a comment-policy file does not set is read from the same layer's
code-tidying.yaml or code-tidying.local.yaml, named on stderr as a key to move.
The org baseline <home>/comment-policy.org.yaml sits below the team file: its lists
join the team's, and the team file may tighten its comment_lint, comment_posture,
doc_scope and doc_max_lines, never loosen them (a looser team value is named on stderr).
Where <home>/source-control.yaml sets standards_repository, the baseline of that repository is
read instead of that file, from where comment-settings.sh --help says. The one shipped beside
this lint must be readable; with no checkout of another and no such file, stderr says so and only
the repository's own files apply.
explanatory (and strict, balanced, conservative) runs nothing; auto and aggressive
read as necessary.

Judges the files whose extension code-extensions.txt lists (in any letter case), and
extensionless files whose first line is a code-shebang.ere line (an sh, bash, dash,
zsh, node or python3 shebang, or a # shellcheck shell= directive for sh, bash or dash),
except one whose first 10 lines hold a comment or docstring line
matching a generated-marker.ere line (sync-managed, @generated, or a whole-file
"do not edit" notice; in a .tmpl file only one in a {{/* */}} comment counts; each skip is
named on stderr), through the pygments lexer for
the file's name or first line (NAME_LEXERS and OWN_LEXERS in comment-census.py hold the
lexers that pygments does not choose by itself), or POSIX and
Bash token rules for a shell script. When that rule admits the file a .tmpl file renders to,
the template is read as that file: chezmoi source prefixes mapped, {{ }} actions blanked, and
its first non-blank line, and the first line of each block branch that can open the render,
read as a first line. A template comment over more than one line is judged whatever the
template renders to. A TODO passes only when it names its issue, as in TODO(#12),
or a program prints the text that holds it; a comment that only mentions the word writes to-do. Findings print as
<path>:<line>: <message> on stderr, then what is not a fix; block exits 1,
report exits 0. A tool failure exits 2 under both: a file the comment reader fails on is named
on stderr while the other files are still judged.
A missing python3, or a python3 that cannot import pygments, follows
checks.skipmissing (tool names python3 and pygments).
Set STANDARDS_COMMENT_LINT_MAX_LINES (default 5000; 0 = unlimited) to cap how many added
lines across non-excluded candidate files are judged locally; larger changes emit a
diagnostic and defer to CI.
EOF
  exit 0
fi

DEFAULT_MAX_LINES=5000
max_lines="${STANDARDS_COMMENT_LINT_MAX_LINES:-$DEFAULT_MAX_LINES}"
case "$max_lines" in
  '' | *[!0-9]*)
    printf 'code-tidying: STANDARDS_COMMENT_LINT_MAX_LINES=%s is not a non-negative integer; using default %s\n' \
      "$max_lines" "$DEFAULT_MAX_LINES" >&2
    max_lines="$DEFAULT_MAX_LINES"
    ;;
  *) max_lines=$((10#$max_lines)) ;;
esac

case "$here" in
  [\\/]* | [A-Za-z]:[\\/]*) ;;
  *) here="$PWD/$here" ;;
esac
asset() {
  found="$here/$1"
  [[ -f "$found" ]] || found="$here/../$2/$1"
}
asset comment-lint.py git-hooks
judge="$found"
warm_judge="${judge%/*}/comment-lint-warm.py"
warm_start="${warm_judge%.py}.sh"
asset comment-settings.sh scripts
settings="$found"
asset code-extensions.txt scripts
extensions="$found"
asset code-shebang.ere scripts
shebang="$found"
asset generated-marker.ere scripts
marker="$found"

checks_init pre-commit "$@" || exit 0

start_step() {
  local name="$1"
  shift
  {
    "$@"
    printf '%s\n' "$?" >"$CHECKS_TMP/$name.status"
  } &
  step=$!
}
finish_step() {
  wait "$2" 2>/dev/null
  rc=$?
  [[ ! -s "$CHECKS_TMP/$1.status" ]] || IFS= read -r rc <"$CHECKS_TMP/$1.status"
}

read_policy() { checks_bash_run "$settings" --lint . >"$CHECKS_TMP/settings"; }
start_step settings read_policy
settings_run=$step

exts=" "
while IFS= read -r ext || [[ -n "$ext" ]]; do
  exts+="${ext%$'\r'} "
done <"$extensions"
code_ext() {
  local rc=1
  shopt -s nocasematch
  [[ "$1" == *.* && "$exts" == *" ${1##*.} "* ]] && rc=0
  shopt -u nocasematch
  return "$rc"
}

reads_blobs_together=""
# read -N needs bash 4.1: https://tiswww.case.edu/php/chet/bash/NEWS
if [[ "$CHECKS_MODE" == pre-commit ]] && ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 401)); then
  reads_blobs_together=1
fi
texts="$CHECKS_TMP/text"
paths=()
blobs=()
written=()
regular_blob() {
  local fields="$1"
  blob="${fields#* }"
  blob="${blob%% *}"
  [[ "$fields" == 100* && "$2" != *$'\n' ]]
}
staged_blob() {
  local fields path
  blob=""
  while IFS= read -r -d '' fields <&5 && IFS= read -r -d '' path <&5; do
    [[ "${fields##* }" != [RC]* ]] || IFS= read -r -d '' path <&5 || break
    [[ "$path" == "$1" ]] || continue
    fields="${fields#* }"
    regular_blob "${fields%% *} ${fields#* * }" "$path"
    return
  done
  return 0
}
list_code_files() {
  local f blob=""
  : >"$CHECKS_TMP/names"
  checks_files >"$CHECKS_TMP/candidates"
  while IFS= read -r -d '' f; do
    if [[ -n "$reads_blobs_together" ]]; then
      staged_blob "$f" || continue
    fi
    code_ext "${f##*/}" || [[ "${f##*/}" != *.* ]] || continue
    paths+=("$f")
    blobs+=("$blob")
  done <"$CHECKS_TMP/candidates" 5<"$CHECKS_TMP/names"
}
make_text_folders() {
  local f dir made=""
  local -a dirs=("$texts")
  for f in ${paths[@]+"${paths[@]}"}; do
    [[ "$f" == */* ]] || continue
    dir="$texts/${f%/*}"
    [[ "$dir" == "$made" || -d "$dir" ]] || dirs+=("$dir")
    made="$dir"
  done
  mkdir -p "${dirs[@]}"
}
write_texts_together() {
  local LC_ALL=C i=0 size text batch="$CHECKS_TMP/blobs"
  printf '%s\n' "${blobs[@]}" >"$batch.ids"
  git cat-file --batch='%(objectsize)' <"$batch.ids" 2>/dev/null | tr '\0' '\001' >"$batch"
  while ((i < ${#paths[@]})) && IFS= read -r size; do
    if [[ "$size" =~ ^[0-9]+$ ]]; then
      if ! IFS= read -r -N "$size" text || ! IFS= read -r -N 1 _; then break; fi
      if [[ "$text" != *$'\001'* ]]; then
        printf '%s' "$text" >"$texts/${paths[i]}" && written[i]=text
      fi
    fi
    i=$((i + 1))
  done <"$batch"
}
write_text_alone() {
  if [[ -n "${blobs[$1]}" ]]; then
    git cat-file blob "${blobs[$1]}" 2>/dev/null
  else
    checks_file_text "${paths[$1]}"
  fi >"$texts/${paths[$1]}" && written[$1]=bytes && return 0
  rm -f "$texts/${paths[$1]}"
  written[$1]=""
}
write_texts() {
  local i
  written=()
  ((${#paths[@]})) || return 0
  make_text_folders
  [[ -z "$reads_blobs_together" ]] || write_texts_together
  for i in "${!paths[@]}"; do
    [[ -n "${written[i]:-}" ]] || write_text_alone "$i"
  done
}

OPENING_LINES=10
generated=()
IFS= read -r shebang_ere <"$shebang"
script() {
  local line
  if [[ "${written[$1]}" == bytes ]]; then
    grep -qE -f "$shebang" < <(head -n 1 "$texts/${paths[$1]}")
    return
  fi
  IFS= read -r line <"$texts/${paths[$1]}"
  [[ "$line" =~ $shebang_ere ]]
}
template_comments() {
  awk '{
    rest = $0
    text = ""
    while (rest != "") {
      if (!inside) {
        if (!match(rest, /[{][{]-?[ \t]*\/[*]/)) break
        rest = substr(rest, RSTART + RLENGTH)
        inside = 1
      }
      close_at = index(rest, "*/")
      text = text " " (close_at ? substr(rest, 1, close_at - 1) : rest)
      rest = close_at ? substr(rest, close_at + 2) : ""
      inside = !close_at
    }
    if (text != "") print "#" text
  }'
}
marked_generated() {
  if [[ "$1" == *.[tT][mM][pP][lL] ]]; then
    grep -qiE -f "$marker" < <(head -n "$OPENING_LINES" "$texts/$1" | template_comments)
  else
    grep -qiE -f "$marker" < <(head -n "$OPENING_LINES" "$texts/$1")
  fi
}
find_generated() {
  local i n line opening openings=""
  local -a slots=()
  for i in "${!paths[@]}"; do
    [[ -n "${written[i]}" ]] || continue
    if ! code_ext "${paths[i]##*/}" && ! script "$i"; then
      written[i]=""
      continue
    fi
    if [[ "${written[i]}" == bytes ]]; then
      ! marked_generated "${paths[i]}" || generated[i]=1
      continue
    fi
    opening=""
    for ((n = 0; n < OPENING_LINES; n++)); do
      line=""
      IFS= read -r line
      opening+="$line"$'\n'
    done <"$texts/${paths[i]}"
    if [[ "${paths[i]}" == *.[tT][mM][pP][lL] ]]; then
      [[ "$opening" != *'{{'*'/*'* ]] || ! marked_generated "${paths[i]}" || generated[i]=1
      continue
    fi
    slots+=("$i")
    openings+="$opening"
  done
  ((${#slots[@]})) || return 0
  printf '%s' "$openings" >"$CHECKS_TMP/openings"
  grep -aniE -f "$marker" "$CHECKS_TMP/openings" >"$CHECKS_TMP/marked"
  while IFS=: read -r n _; do
    i="${slots[$(((n - 1) / OPENING_LINES))]}"
    generated[i]=1
  done <"$CHECKS_TMP/marked"
}

warm_run=""
start_judge() {
  [[ -n "$reads_blobs_together" && -f "$warm_start" && -f "$warm_judge" ]] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  # shellcheck source=/dev/null
  . "$warm_start" && start_warm_judge "$warm_judge" "$CHECKS_TMP"
}
run_judge() {
  if [[ -n "$warm_run" ]]; then
    ask_warm_judge "$@"
  else
    (cd "$CHECKS_TMP" && python3 "$judge" "$@" <paths >findings 2>judge.err)
  fi
}

ranges_follow_diff=""
[[ -z "$reads_blobs_together" || -n "${CHECKS_MERGE_HEADS:-}" ]] || ranges_follow_diff=1
list_change() {
  checks_diff -U0 --text --diff-filter=ACMR --src-prefix=a/ --dst-prefix=b/ --inter-hunk-context=0 >"$CHECKS_TMP/diff" 2>/dev/null || return
  [[ -z "$ranges_follow_diff" ]] || checks_ranges_of_diff --skip-reindent <"$CHECKS_TMP/diff" >"$CHECKS_TMP/ranges"
}

candidate_added_lines=0
numstat_paths=()
numstat_added=()
count_candidate_added_lines() {
  local f rec added rest path candidate_set=$'\n' seen_set=$'\n' n
  candidate_added_lines=0
  numstat_paths=()
  numstat_added=()
  ((max_lines > 0 && ${#paths[@]} > 0)) || return 0
  for f in "${paths[@]}"; do
    candidate_set+="$f"$'\n'
  done
  if checks_diff --numstat -z --diff-filter=ACMR >"$CHECKS_TMP/numstat" 2>/dev/null; then
    while IFS= read -r -d '' rec; do
      added="${rec%%$'\t'*}"
      rest="${rec#*$'\t'}"
      rest="${rest#*$'\t'}"
      if [[ -z "$rest" ]]; then
        IFS= read -r -d '' _ || break
        IFS= read -r -d '' path || break
      else
        path="$rest"
      fi
      [[ "$candidate_set" == *$'\n'"$path"$'\n'* ]] || continue
      seen_set+="$path"$'\n'
      [[ "$added" =~ ^[0-9]+$ ]] || continue
      candidate_added_lines=$((candidate_added_lines + added))
      numstat_paths+=("$path")
      numstat_added+=("$added")
    done <"$CHECKS_TMP/numstat"
  fi
  if [[ "$CHECKS_MODE" == worktree ]]; then
    for f in "${paths[@]}"; do
      [[ "$seen_set" != *$'\n'"$f"$'\n'* && -f "$f" && ! -L "$f" ]] || continue
      n=$(awk 'END { print NR + 0 }' <"$f" 2>/dev/null || printf '0')
      [[ "$n" =~ ^[0-9]+$ ]] || continue
      candidate_added_lines=$((candidate_added_lines + n))
      numstat_paths+=("$f")
      numstat_added+=("$n")
    done
  fi
}

prepare_candidate_work() {
  start_judge
  start_step change list_change
  change_run=$step
  write_texts
  find_generated
  finish_step change "$change_run"
  change_rc=$rc
}

change_rc=0
work_prepared=""
list_code_files
count_candidate_added_lines
if ((${#paths[@]})) && ((max_lines == 0 || candidate_added_lines <= max_lines)); then
  prepare_candidate_work
  work_prepared=1
fi

finish_step settings "$settings_run"
if ((rc != 0)); then
  checks_tool_failed comment-settings.sh "$rc" 'reading the comment policy'
  exit 2
fi
policy=$'\n'
invalid_lint=""
invalid_others=""
excludes=()
keep_openings=()
: >"$CHECKS_TMP/comment_lint_allow"
while IFS= read -r line; do
  key="${line%%$'\t'*}"
  value="${line#*$'\t'}"
  case "$key:$value" in
    comment_lint_allow:*) printf '%s\n' "$value" >>"$CHECKS_TMP/comment_lint_allow" ;;
    comment_lint_exclude:*) excludes+=("$value") ;;
    comment_lint_keep_opening:*) keep_openings+=("$value") ;;
    comment_lint:invalid$'\t'*) invalid_lint+="code-tidying: comment_lint ${value#*$'\t'}; the comment lint did not run"$'\n' ;;
    comment_posture:invalid$'\t'*': not read: '*) ;;
    comment_posture:invalid$'\t'* | doc_scope:invalid$'\t'* | doc_max_lines:invalid$'\t'* | class_c_max_lines:invalid$'\t'*)
      invalid_others+="code-tidying: the comment lint ignored an invalid $key in ${value#*$'\t'}. Fix: correct that file so that it gives $key one valid value; comment-lint.sh --help names them. Not a fix: deleting the setting, which puts the default in its place."$'\n'
      ;;
    *:invalid$'\t'*) ;;
    *) policy+="$line"$'\n' ;;
  esac
done <"$CHECKS_TMP/settings"
setting() {
  value="${policy#*$'\n'"$1"$'\t'}"
  [[ "$value" != "$policy" ]] || value=""
  value="${value%%[$'\t\n']*}"
}
setting comment_lint
level="$value"
case "$level" in
  report | block) ;;
  *)
    printf '%s' "$invalid_lint" >&2
    exit 0
    ;;
esac
printf '%s' "$invalid_others" >&2
setting comment_posture
case "$value" in
  none) posture=none ;;
  explanatory | strict | balanced | conservative) exit 0 ;;
  *) posture=necessary ;;
esac

checks_require_tool python3 "python 3 from https://www.python.org/downloads/ or the system package manager, then python3 -m pip install pygments"

glob_ere() {
  local g="$1" out="" c i
  for ((i = 0; i < ${#g}; i++)); do
    c="${g:i:1}"
    if [[ "${g:i:3}" == '**/' ]]; then
      out+='(.*/)?'
      i=$((i + 2))
    elif [[ "${g:i:2}" == '**' ]]; then
      out+='.*'
      i=$((i + 1))
    elif [[ "$c" == '*' ]]; then
      out+='[^/]*'
    elif [[ "$c" == '?' ]]; then
      out+='[^/]'
    elif [[ "$c" == [[:alnum:]/_-] ]]; then
      out+="$c"
    elif [[ "$c" == [\\^] ]]; then
      out+="\\$c"
    else
      out+="[$c]"
    fi
  done
  ere="^$out\$"
}
exclude_res=()
for g in ${excludes[@]+"${excludes[@]}"}; do
  glob_ere "$g"
  exclude_res+=("$ere")
done
excluded_by() {
  local i
  glob=""
  for i in "${!exclude_res[@]}"; do
    [[ "$1" =~ ${exclude_res[i]} ]] && glob="${excludes[i]}" && return 0
  done
  return 1
}
keep_res=()
for g in ${keep_openings[@]+"${keep_openings[@]}"}; do
  glob_ere "$g"
  keep_res+=("$ere")
done
keeps_opening() {
  local re
  for re in ${keep_res[@]+"${keep_res[@]}"}; do
    [[ "$1" =~ $re ]] && return 0
  done
  return 1
}
if ((max_lines > 0 && candidate_added_lines > max_lines)); then
  effective_added_lines=0
  effective_files=0
  for i in "${!numstat_paths[@]}"; do
    f="${numstat_paths[i]}"
    if excluded_by "$f"; then
      continue
    fi
    effective_added_lines=$((effective_added_lines + numstat_added[i]))
    effective_files=$((effective_files + 1))
  done
  if ((effective_added_lines > max_lines)); then
    printf 'code-tidying: comment lint deferred to CI (%s added line(s) across %s candidate file(s) exceeds STANDARDS_COMMENT_LINT_MAX_LINES=%s; set STANDARDS_COMMENT_LINT_MAX_LINES=0 to run locally)\n' \
      "$effective_added_lines" "$effective_files" "$max_lines" >&2
    exit 0
  fi
fi
if ((${#paths[@]})) && [[ -z "$work_prepared" ]]; then
  prepare_candidate_work
  work_prepared=1
fi
: >"$CHECKS_TMP/keep-opening"
: >"$CHECKS_TMP/paths"
judges_bytes=""
for i in "${!paths[@]}"; do
  f="${paths[i]}"
  [[ -n "${written[i]}" ]] || continue
  if excluded_by "$f"; then
    printf 'code-tidying: comment lint skipped %s (comment_lint_exclude: %s)\n' "$f" "$glob" >&2
    continue
  fi
  if [[ -n "${generated[i]:-}" ]]; then
    printf 'code-tidying: comment lint skipped %s (a generated or sync-managed marker in its first %s lines)\n' "$f" "$OPENING_LINES" >&2
    continue
  fi
  printf '%s\0' "$f" >>"$CHECKS_TMP/paths"
  ! keeps_opening "$f" || printf '%s\0' "$f" >>"$CHECKS_TMP/keep-opening"
  [[ "${written[i]}" != bytes ]] || judges_bytes=1
done
[[ -s "$CHECKS_TMP/paths" ]] || exit 0

docs=()
setting doc_scope
[[ -z "$value" || "$value" == unset ]] || docs+=(--doc-scope "$value")
setting doc_max_lines
[[ "$value" =~ ^[0-9]+$ ]] && docs+=(--doc-max-lines "$value")

repository_files() {
  local l
  if [[ "$CHECKS_MODE" == pre-push ]]; then
    while read -r _ l; do
      git ls-tree -r -z --name-only "$l" -- "$@" 2>/dev/null
    done <"$CHECKS_TMP/push-ranges"
  elif [[ "$CHECKS_MODE" == worktree ]]; then
    git ls-files -co --exclude-standard -z -- "$@"
  else
    git ls-files -z -- "$@"
  fi
}
context_files() {
  if [[ -n "$reads_blobs_together" ]]; then
    git ls-files -s -z -- "$@"
  else
    repository_files "$@"
  fi
}
context_folders=$'\n/\n'
reads_doc_context=""
start_doc_context() {
  local f folder
  local -a configs=() modules=() packages=()
  while IFS= read -r -d '' f; do
    case "${f%.tmpl}" in
      *.js | *.jsx | *.mjs | *.cjs) configs=(':(glob)**/tsconfig*.json' ':(glob)**/jsconfig*.json') ;;
      *.ps1 | *.psm1) modules=(':(glob)**/*.psm1' ':(glob)**/*.psd1') ;;
      *.go) packages=(':(glob)**/*.go') ;;
      *) continue ;;
    esac
    folder="/$f"
    while folder="${folder%/*}" && [[ -n "$folder" && "$context_folders" != *$'\n'"$folder/"$'\n'* ]]; do
      context_folders+="$folder/"$'\n'
    done
  done <"$CHECKS_TMP/paths"
  set -- ${configs[@]+"${configs[@]}"} ${modules[@]+"${modules[@]}"} ${packages[@]+"${packages[@]}"}
  (($#)) || return 0
  reads_doc_context=1
  exec 3< <(context_files "$@")
}
((${#docs[@]} == 0)) || start_doc_context

budget=()
setting class_c_max_lines
[[ "$value" =~ ^[0-9]+$ ]] && budget=(--class-c-max-lines "$value")

next_context_file() {
  local entry
  blob=""
  while IFS= read -r -d '' entry; do
    f="$entry"
    if [[ -n "$reads_blobs_together" ]]; then
      f="${entry#*$'\t'}"
      regular_blob "${entry%%$'\t'*}" "$f" || continue
    fi
    [[ ! -e "$texts/$f" ]] || continue
    return 0
  done
  return 1
}
queue_text() {
  paths+=("$f")
  blobs+=("$blob")
}
EXTENDS_ERE='"extends"[[:space:]]*:[[:space:]]*("[^"]*"|\[[^]]*\])'
RELATIVE_ERE='"(\.\.?/[^"]*)"'
extended_configs() {
  local text list
  bases=()
  ! IFS= read -r -d '' text <"$texts/$1" || return 0
  text="${text//[$'\r\n']/}"
  while [[ "$text" =~ $EXTENDS_ERE ]]; do
    list="${BASH_REMATCH[0]}"
    text="${text#*"$list"}"
    while [[ "$list" =~ $RELATIVE_ERE ]]; do
      bases+=("${BASH_REMATCH[1]}")
      list="${list#*"${BASH_REMATCH[0]}"}"
    done
  done
}
queue_extended_configs() {
  local base folder=.
  extended_configs "$1"
  [[ "$1" != */* ]] || folder="${1%/*}"
  for base in ${bases[@]+"${bases[@]}"}; do
    while next_context_file; do
      case "$f" in
        *"/${base##*/}" | *"/${base##*/}.json" | "${base##*/}" | "${base##*/}.json") queue_text ;;
        *) ;;
      esac
    done < <(context_files ":(literal)$folder/$base" ":(literal)$folder/$base.json" 2>/dev/null)
  done
}
write_doc_context() {
  local f i blob config folder
  local -a configs=()
  paths=()
  blobs=()
  while next_context_file; do
    folder="/$f"
    folder="${folder%/*}/"
    [[ "$context_folders" != *$'\n'"$folder"$'\n'* || "$f" == *_test.go ]] || queue_text
  done <&3
  while ((${#paths[@]})); do
    write_texts
    configs=()
    for i in "${!paths[@]}"; do
      [[ -z "${written[i]}" || "${paths[i]}" == *.go || "${paths[i]}" == *.ps[dm]1 ]] || configs+=("${paths[i]}")
    done
    paths=()
    blobs=()
    for config in ${configs[@]+"${configs[@]}"}; do
      queue_extended_configs "$config"
    done
  done
}
[[ -z "$reads_doc_context" ]] || write_doc_context

if ((change_rc != 0)); then
  checks_tool_failed git "$change_rc" 'listing the changed lines'
  exit 2
fi
[[ -n "$ranges_follow_diff" && -z "$judges_bytes" ]] || checks_changed_lines --skip-reindent || exit 2
DOC_FINDING_ERE=':[0-9]+: doc comment'
TODO_FINDING_ERE=':[0-9]+: TODO without an issue'
orphans=()
[[ -n "${CHECKS_MERGE_HEADS:-}" ]] || orphans=(--orphans)
run_judge ${orphans[@]+"${orphans[@]}"} --posture "$posture" --root text ${budget[@]+"${budget[@]}"} ${docs[@]+"${docs[@]}"} --ranges ranges --diff diff --allow comment_lint_allow --keep-opening keep-opening
rc=$?
((rc != 3)) || checks_missing_tool pygments "python3 -m pip install pygments"
[[ ! -s "$CHECKS_TMP/judge.err" ]] || cat "$CHECKS_TMP/judge.err" >&2
if ((rc != 0 && rc != 5)); then
  checks_tool_failed comment-lint.py "$rc" 'judging the added comments'
  exit 2
fi
if [[ -s "$CHECKS_TMP/findings" ]]; then
  IFS= read -r -d '' findings <"$CHECKS_TMP/findings"
  printf '%s' "$findings" >&2
  unrelated=""
  [[ "$posture" == none ]] || unrelated=" to a source that does not force this code"
  others=""
  todos=""
  doc_comments=""
  while IFS= read -r line; do
    if [[ "$line" =~ $TODO_FINDING_ERE ]]; then todos=1; else others=1; fi
    [[ ! "$line" =~ $DOC_FINDING_ERE ]] || doc_comments=1
  done <"$CHECKS_TMP/findings"
  if [[ -n "$others" ]]; then
    printf 'Not a fix: a link%s, a reworded comment, or a comment_lint_allow or comment_lint_exclude entry.\n' "$unrelated" >&2
  fi
  if [[ -n "$todos" ]]; then
    printf 'Not a fix for a TODO: a name, a date, a link or a directive in the comment, other words for work that is still open, the number of an issue that does not hold it, or a comment_lint_allow or comment_lint_exclude entry.\n' >&2
  fi
  if [[ -n "$doc_comments" ]]; then
    printf 'Not a fix for a doc comment: making the code public or exported, an ordinary comment in its place, longer lines, general text in a parameter, result, error or example part, or a higher doc_max_lines.\n' >&2
  fi
fi
if ((rc == 5)); then
  checks_tool_failed comment-lint.py "$rc" 'reading the files named above'
  exit 2
fi
[[ "$level" == report || ! -s "$CHECKS_TMP/findings" ]] || exit 1
