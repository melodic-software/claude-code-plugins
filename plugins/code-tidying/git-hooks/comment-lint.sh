#!/bin/sh
# shellcheck shell=bash
case "$0" in
  */*) here="${0%/*}" ;;
  *) here=. ;;
esac
# shellcheck disable=SC2292 # still POSIX sh: no [[ ]]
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
doc_scope (all, the default, public or none) and doc_max_lines (default: no limit) say
which doc comments pass and with how many lines of text at most. What each language keeps:
https://github.com/melodic-software/standards/blob/main/components/comment-policy/README.md#doc-comments
comment_posture and class_c_max_lines (the most lines a linked comment paragraph may
run, default 2) come from the team file and the personal override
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
zsh, node or python3 shebang), except one whose first 10 lines hold a comment or docstring line
matching a generated-marker.ere line (sync-managed, @generated, or a whole-file
"do not edit" notice; in a .tmpl file only one in a {{/* */}} comment counts; each skip is
named on stderr), through the pygments lexer for
the file's name or shebang (NAME_LEXERS and OWN_LEXERS in comment-census.py hold the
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
EOF
  exit 0
fi

here="$(cd "$here" && pwd)"
asset() {
  if [[ -f "$here/$1" ]]; then
    printf '%s' "$here/$1"
  else
    printf '%s' "$here/../$2/$1"
  fi
}
judge="$(asset comment-lint.py git-hooks)"
settings="$(asset comment-settings.sh scripts)"
extensions="$(asset code-extensions.txt scripts)"
shebang="$(asset code-shebang.ere scripts)"
marker="$(asset generated-marker.ere scripts)"

checks_init pre-commit "$@" || exit 0

setting() {
  awk -F '\t' -v k="$1" '$1 == k && $2 != "invalid" { print $2; exit }' "$CHECKS_TMP/settings"
}
checks_bash_run "$settings" --lint . |
  awk -F '\t' -v d="$CHECKS_TMP" '
    BEGIN { printf "" > (d "/settings")
            n = split("comment_lint_allow comment_lint_exclude comment_lint_keep_opening", lists, " ")
            for (i = 1; i <= n; i++) { list[lists[i]]; printf "" > (d "/" lists[i]) } }
    $1 in list { print substr($0, length($1) + 2) > (d "/" $1); next }
    { print > (d "/settings") }'
rc=$?
if ((rc != 0)); then
  checks_tool_failed comment-settings.sh "$rc" 'reading the comment policy'
  exit 2
fi
level="$(setting comment_lint)"
case "$level" in
  report | block) ;;
  *)
    awk -F '\t' '$1 == "comment_lint" && $2 == "invalid" { print "code-tidying: comment_lint " $3 "; the comment lint did not run" }' \
      "$CHECKS_TMP/settings" >&2
    exit 0
    ;;
esac
case "$(setting comment_posture)" in
  none) posture=none ;;
  explanatory | strict | balanced | conservative) exit 0 ;;
  *) posture=necessary ;;
esac

checks_require_tool python3 "python 3 from https://www.python.org/downloads/ or the system package manager, then python3 -m pip install pygments"

exts=" $(tr -d '\r' <"$extensions" | tr '[:upper:]' '[:lower:]' | tr '\n' ' ') "
texts="$CHECKS_TMP/text"
mkdir -p "$texts"
: >"$CHECKS_TMP/paths"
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
generated() {
  case "$1" in
    *.[tT][mM][pP][lL]) grep -qiE -f "$marker" < <(head -n 10 "$1" | template_comments) ;;
    *) grep -qiE -f "$marker" < <(head -n 10 "$1") ;;
  esac
}
code_ext() {
  local rc=1
  shopt -s nocasematch
  [[ "$1" == *.* && "$exts" == *" ${1##*.} "* ]] && rc=0
  shopt -u nocasematch
  return "$rc"
}
script() {
  [[ "${1##*/}" != *.* ]] && grep -qE -f "$shebang" < <(head -n 1 "$texts/$1")
}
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
  printf '^%s$' "$out"
}
excludes=()
exclude_res=()
while IFS= read -r g; do
  excludes+=("$g")
  exclude_res+=("$(glob_ere "$g")")
done <"$CHECKS_TMP/comment_lint_exclude"
excluded_by() {
  local i
  glob=""
  for i in "${!exclude_res[@]}"; do
    [[ "$1" =~ ${exclude_res[i]} ]] && glob="${excludes[i]}" && return 0
  done
  return 1
}
keep_res=()
while IFS= read -r g; do
  keep_res+=("$(glob_ere "$g")")
done <"$CHECKS_TMP/comment_lint_keep_opening"
keeps_opening() {
  local re
  for re in ${keep_res[@]+"${keep_res[@]}"}; do
    [[ "$1" =~ $re ]] && return 0
  done
  return 1
}
: >"$CHECKS_TMP/keep-opening"
made=""
while IFS= read -r -d '' f; do
  code_ext "${f##*/}" || [[ "${f##*/}" != *.* ]] || continue
  dir="$texts/${f%/*}"
  [[ "$f" == */* ]] || dir="$texts"
  [[ "$dir" == "$made" ]] || mkdir -p "$dir"
  made="$dir"
  checks_file_text "$f" >"$texts/$f" || continue
  code_ext "${f##*/}" || script "$f" || continue
  if excluded_by "$f"; then
    printf 'code-tidying: comment lint skipped %s (comment_lint_exclude: %s)\n' "$f" "$glob" >&2
    continue
  fi
  if generated "$texts/$f"; then
    printf 'code-tidying: comment lint skipped %s (a generated or sync-managed marker in its first 10 lines)\n' "$f" >&2
    continue
  fi
  printf '%s\0' "$f" >>"$CHECKS_TMP/paths"
  keeps_opening "$f" && printf '%s\0' "$f" >>"$CHECKS_TMP/keep-opening"
done < <(checks_files)
[[ -s "$CHECKS_TMP/paths" ]] || exit 0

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

budget=()
max_lines="$(setting class_c_max_lines)"
[[ "$max_lines" =~ ^[0-9]+$ ]] && budget=(--class-c-max-lines "$max_lines")

docs=()
doc_scope="$(setting doc_scope)"
[[ -z "$doc_scope" || "$doc_scope" == unset ]] || docs+=(--doc-scope "$doc_scope")
doc_max_lines="$(setting doc_max_lines)"
[[ "$doc_max_lines" =~ ^[0-9]+$ ]] && docs+=(--doc-max-lines "$doc_max_lines")

write_context_file() {
  [[ ! -e "$texts/$1" ]] || return 1
  [[ "$1" != */* ]] || mkdir -p "$texts/${1%/*}"
  checks_file_text "$1" >"$texts/$1" && return 0
  rm -f "$texts/$1"
  return 1
}
extended_configs() {
  tr -d '\r\n' <"$texts/$1" |
    grep -oE '"extends"[[:space:]]*:[[:space:]]*("[^"]*"|\[[^]]*\])' |
    grep -oE '"\.\.?/[^"]*"' | tr -d '"'
}
write_configs() {
  local config folder base found
  while (($#)); do
    config="$1"
    shift
    write_context_file "$config" || continue
    folder=.
    [[ "$config" != */* ]] || folder="${config%/*}"
    while IFS= read -r base; do
      while IFS= read -r -d '' found; do
        case "$found" in
          *"/${base##*/}" | *"/${base##*/}.json" | "${base##*/}" | "${base##*/}.json") set -- "$@" "$found" ;;
          *) ;;
        esac
      done < <(repository_files ":(literal)$folder/$base" ":(literal)$folder/$base.json" 2>/dev/null)
    done < <(extended_configs "$config")
  done
}
write_doc_context() {
  local f folder folders=$'\n/\n'
  local -a configs=() modules=() packages=()
  while IFS= read -r -d '' f; do
    case "${f%.tmpl}" in
      *.js | *.jsx | *.mjs | *.cjs) configs=(':(glob)**/tsconfig*.json' ':(glob)**/jsconfig*.json') ;;
      *.ps1 | *.psm1) modules=(':(glob)**/*.psm1' ':(glob)**/*.psd1') ;;
      *.go) packages=(':(glob)**/*.go') ;;
      *) continue ;;
    esac
    folder="/$f"
    while folder="${folder%/*}" && [[ -n "$folder" && "$folders" != *$'\n'"$folder/"$'\n'* ]]; do
      folders+="$folder/"$'\n'
    done
  done <"$CHECKS_TMP/paths"
  set -- ${configs[@]+"${configs[@]}"} ${modules[@]+"${modules[@]}"} ${packages[@]+"${packages[@]}"}
  (($#)) || return 0
  while IFS= read -r -d '' f; do
    folder="/$f"
    folder="${folder%/*}/"
    [[ "$folders" == *$'\n'"$folder"$'\n'* ]] || continue
    case "$f" in
      *.json) write_configs "$f" ;;
      *_test.go) ;;
      *) write_context_file "$f" ;;
    esac
  done < <(repository_files "$@")
}
((${#docs[@]} == 0)) || write_doc_context

checks_changed_lines --skip-reindent || exit 2
checks_diff -U0 --text --diff-filter=ACMR --src-prefix=a/ --dst-prefix=b/ --inter-hunk-context=0 >"$CHECKS_TMP/diff" 2>/dev/null || {
  checks_tool_failed git "$?" 'listing the changed lines'
  exit 2
}
orphans=()
[[ -n "$(checks_merge_heads)" ]] || orphans=(--orphans)
python3 "$judge" ${orphans[@]+"${orphans[@]}"} --posture "$posture" --root "$texts" ${budget[@]+"${budget[@]}"} ${docs[@]+"${docs[@]}"} --ranges "$CHECKS_TMP/ranges" --diff "$CHECKS_TMP/diff" --allow "$CHECKS_TMP/comment_lint_allow" --keep-opening "$CHECKS_TMP/keep-opening" \
  <"$CHECKS_TMP/paths" >"$CHECKS_TMP/findings" 2>"$CHECKS_TMP/judge.err"
rc=$?
((rc != 3)) || checks_missing_tool pygments "python3 -m pip install pygments"
cat "$CHECKS_TMP/judge.err" >&2
if ((rc != 0 && rc != 5)); then
  checks_tool_failed comment-lint.py "$rc" 'judging the added comments'
  exit 2
fi
if [[ -s "$CHECKS_TMP/findings" ]]; then
  cat "$CHECKS_TMP/findings" >&2
  unrelated=""
  [[ "$posture" == none ]] || unrelated=" to a source that does not force this code"
  if grep -qvE '^[^:]*:[0-9]+: TODO without an issue' "$CHECKS_TMP/findings"; then
    printf 'Not a fix: a link%s, a reworded comment, an ignore marker, or a comment_lint_allow or comment_lint_exclude entry.\n' "$unrelated" >&2
  fi
  if grep -qE '^[^:]*:[0-9]+: TODO without an issue' "$CHECKS_TMP/findings"; then
    printf 'Not a fix for a TODO: a name, a date, a link, a directive or an ignore marker in the comment, other words for work that is still open, the number of an issue that does not hold it, or a comment_lint_allow or comment_lint_exclude entry.\n' >&2
  fi
  if grep -qE '^[^:]*:[0-9]+: doc comment' "$CHECKS_TMP/findings"; then
    printf 'Not a fix for a doc comment: making the code public or exported, an ordinary comment in its place, longer lines, general text in a parameter, result, error or example part, or a higher doc_max_lines.\n' >&2
  fi
fi
if ((rc == 5)); then
  checks_tool_failed comment-lint.py "$rc" 'reading the files named above'
  exit 2
fi
[[ "$level" == report || ! -s "$CHECKS_TMP/findings" ]] || exit 1
