#!/usr/bin/env bash
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$HERE"
[[ -f "$LIB/yaml-subset.awk" ]] || LIB="$HERE/../lib"
PARSER="$LIB/yaml-subset.awk"
KEYS=(comment_posture comment_keep_list comment_edit_scope encode_constraints_unattended class_c_max_lines apply_local_renames comment_lint comment_adr_dir)
TEAM_ONLY_KEYS=" comment_lint comment_adr_dir "
LIST_KEYS=" comment_lint_allow comment_lint_exclude comment_lint_keep_opening "
POLICY_KEYS=" comment_posture comment_keep_list class_c_max_lines comment_lint comment_adr_dir comment_lint_allow comment_lint_exclude comment_lint_keep_opening "
TIGHTEN_KEYS=" comment_lint comment_posture "
ORG_FILE=comment-policy.org.yaml
SHIPPED_ORG="components/comment-policy/$ORG_FILE"
OPT_IN_FILE=source-control.yaml
OPT_IN_RE="^("$'\xef\xbb\xbf'")?[\"']?standards_repository[\"']?[[:space:]]*:[[:space:]]*[\"']?([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)[\"']?([[:space:]]+#.*|[[:space:]]*)\$"
POLICY_FILE=comment-policy.yaml
POLICY_PERSONAL_FILE=comment-policy.local.yaml
TEAM_FILE=code-tidying.yaml
PERSONAL_FILE=code-tidying.local.yaml

help() {
  cat <<'EOF'
Read the code-tidying comment settings from the repository's file layers: the org
baseline, the team file and the personal override, the personal override winning key
by key. <home> is the bound convention home (reference/config.md), docs/conventions
when none is bound or it was declined.

The comment policy keys (comment_posture, comment_keep_list, class_c_max_lines,
comment_lint, comment_adr_dir, comment_lint_allow, comment_lint_exclude and
comment_lint_keep_opening) are read from <home>/comment-policy.yaml and its personal
override <home>/comment-policy.local.yaml. When a layer's comment-policy file does not
set a policy key, that layer's code-tidying file is read for it instead, and each
code-tidying file that sets a policy key is named on stderr with the keys to move.
comment_lint, comment_adr_dir and the three lists are read from the team layer only;
code-tidying.local.yaml is named with any of them it sets as keys to delete.

<home>/comment-policy.org.yaml is the org baseline, below the team layer, written by
a sync and never edited in place; only policy keys are read from it. A list holds
the org items, then the team items, each item once. The team layer may tighten
comment_lint (off < report < block) and comment_posture (explanatory < necessary <
none) from the org value, never loosen it: a looser team value is named on stderr
and the org value stands. For the other policy keys the team value wins.

A repository without <home>/comment-policy.org.yaml whose <home>/source-control.yaml sets
standards_repository: <owner>/<repo> takes the org baseline from a checkout of that repository,
components/comment-policy/comment-policy.org.yaml in $STANDARDS_DIR, else in the checkout
lefthook keeps in the clone (<git common dir>/info/lefthook-remotes/<repo>-main). It is
never fetched here: with no checkout, comment_lint and comment_posture get an invalid line
that says so.

The other keys are read from <home>/code-tidying.yaml and
<home>/code-tidying.local.yaml.

Usage: comment-settings.sh [<dir>]
       comment-settings.sh --lint [<dir>]
       comment-settings.sh --keep-list <value>
       comment-settings.sh --list comment_lint_allow|comment_lint_exclude|comment_lint_keep_opening [<dir>]
       comment-settings.sh --files

  <dir>        a directory inside the repository; default: the current directory.
  --lint       print the key lines, then the --list output of comment_lint_exclude,
               comment_lint_keep_opening and comment_lint_allow, each list line as
               <list key><TAB><item>: everything the comment lint reads, in one run.
  --keep-list  check one comment_keep_list value from another layer (userConfig)
               against the current directory's repository, printing its key line
               with the layer userConfig, or its invalid line.
  --list       print the org then the team layer's items for a list key, one per
               line, each once; a file that does not parse is named on stderr and
               adds nothing; nothing when the layers do not apply.
  --files      print the names, relative to <home>, of the files a policy key is
               read from, in read order, one per line, after source-control.yaml.

Prints one line per key, tab-separated, and exits 0:
  <key><TAB><value><TAB><file>        the file that supplied the value
  <key><TAB>unset<TAB><reason>        no layer sets a valid value
and, before a key's line, one line per layer that holds an invalid value:
  <key><TAB>invalid<TAB><file>: <what it holds>
A layer that does not apply (no git working tree, a root that is $HOME or an
ancestor of it, a broken pointer) prints every key as unset with that reason. The
caller resolves userConfig and the defaults. Exit 2 on a usage error.
EOF
}

usage() {
  echo "comment-settings: usage: comment-settings.sh [<dir>] | --lint [<dir>] | --keep-list <value> | --list comment_lint_allow|comment_lint_exclude|comment_lint_keep_opening [<dir>] | --files" >&2
  exit 2
}
keep_list=""
list_key=""
lint=""
case "${1:-}" in
  -h | --help)
    help
    exit 0
    ;;
  --lint)
    lint=1
    shift
    ;;
  --keep-list)
    (($# == 2)) && [[ -n "$2" ]] || usage
    keep_list="$2"
    set --
    ;;
  --list)
    (($# == 2 || $# == 3)) && [[ "$LIST_KEYS" == *" $2 "* ]] || usage
    list_key="$2"
    shift 2
    ;;
  --files)
    (($# == 1)) || usage
    printf '%s\n' "$OPT_IN_FILE" "$ORG_FILE" "$POLICY_FILE" "$TEAM_FILE" "$POLICY_PERSONAL_FILE" "$PERSONAL_FILE"
    exit 0
    ;;
  *) ;;
esac
(($# > 1)) || [[ "${1:-}" == -* ]] && usage
dir="${1:-.}"

valid() {
  case "$1:$2" in
    comment_posture:auto | comment_posture:none | comment_posture:necessary | comment_posture:explanatory) return 0 ;;
    comment_posture:strict | comment_posture:balanced | comment_posture:conservative | comment_posture:aggressive) return 0 ;;
    comment_edit_scope:diff | comment_edit_scope:files) return 0 ;;
    comment_lint:off | comment_lint:report | comment_lint:block) return 0 ;;
    encode_constraints_unattended:true | encode_constraints_unattended:false) return 0 ;;
    apply_local_renames:true | apply_local_renames:false) return 0 ;;
    class_c_max_lines:*) [[ "$2" =~ ^[0-9]+$ ]] && (($2 >= 1 && $2 <= 40)) ;;
    comment_keep_list:default) return 0 ;;
    comment_keep_list:/* | comment_keep_list:..) return 1 ;;
    comment_keep_list:../* | comment_keep_list:*/.. | comment_keep_list:*/../*) return 1 ;;
    comment_keep_list:*) [[ -f "$root/$2" && ! -L "$root/$2" ]] && inside_root "$root/$2" ;;
    comment_adr_dir:/* | comment_adr_dir:.. | comment_adr_dir:../* | comment_adr_dir:*/.. | comment_adr_dir:*/../*) return 1 ;;
    comment_adr_dir:*) [[ ! -e "$root/$2" ]] || inside_root "$root/$2/." ;;
    *) return 1 ;;
  esac
}

inside_root() {
  local parent real_root
  parent="$(cd "$(dirname "$1")" 2>/dev/null && pwd -P)" || return 1
  real_root="$(cd "$root" && pwd -P)" || return 1
  [[ "$parent" == "$real_root" || "$parent" == "$real_root/"* ]]
}

unset_all() {
  local key
  [[ -n "$list_key" ]] && exit 0
  if [[ -n "$keep_list" ]]; then
    printf 'comment_keep_list\tinvalid\tuserConfig: %s (%s)\n' "$keep_list" "$1"
    exit 0
  fi
  for key in "${KEYS[@]}"; do printf '%s\tunset\t%s\n' "$key" "$1"; done
  exit 0
}

if ! root="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || [[ -z "$root" ]]; then
  unset_all "not in a git working tree"
fi
home="$(cd "$HOME" 2>/dev/null && pwd -P)" || home="$HOME"
if [[ "$home" == "$root" || "$home" == "${root%/}/"* ]]; then
  unset_all "repository root is \$HOME or an ancestor of it"
fi

if [[ -n "$keep_list" ]]; then
  if valid comment_keep_list "$keep_list"; then
    printf 'comment_keep_list\t%s\tuserConfig\n' "$keep_list"
  else
    printf 'comment_keep_list\tinvalid\tuserConfig: %s\n' "$keep_list"
  fi
  exit 0
fi

conventions="$("$BASH" "$LIB/resolve-convention-home.sh" --root "$root" 2>/dev/null)"
case $? in
  0) ;;
  1 | 4) conventions=docs/conventions ;;
  3) unset_all "the convention-home pointer is broken" ;;
  *) unset_all "the convention home does not apply" ;;
esac
TEAM="$conventions/$TEAM_FILE"
PERSONAL="$conventions/$PERSONAL_FILE"
POLICY="$conventions/$POLICY_FILE"
POLICY_PERSONAL="$conventions/$POLICY_PERSONAL_FILE"
ORG="$conventions/$ORG_FILE"

SKIP_RE='^[[:space:]]*(#|$)|^(---|\.\.\.)'
INDENT_RE='^( *)'
KEY_RE="[\"']?([A-Za-z0-9_-]+)[\"']?[[:space:]]*:"
FILE_NAMES=()
FILE_STATE=()
FILE_ROOT_KEY_LINES=()
FILE_RECORDS=()
ORG_PATH="$root/$ORG"
ORG_MISSING=""
read_standards() {
  local line repo="" dir
  [[ ! -f "$ORG_PATH" && -f "$root/$conventions/$OPT_IN_FILE" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" =~ $OPT_IN_RE ]] || continue
    repo="${BASH_REMATCH[2]}"
    break
  done <"$root/$conventions/$OPT_IN_FILE"
  [[ -n "$repo" ]] || return 0
  dir="${STANDARDS_DIR:-}"
  if [[ -z "$dir" ]]; then
    dir="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"
    dir="${dir%$'\r'}/info/lefthook-remotes/${repo#*/}-main"
  fi
  ORG="$repo:$SHIPPED_ORG"
  ORG_PATH="$dir/$SHIPPED_ORG"
  [[ -d "$dir" ]] ||
    ORG_MISSING="not read, since this clone has no checkout of $repo; run \`lefthook install\`, which fetches it, or set STANDARDS_DIR to a checkout"
}
read_standards

load() {
  local i line indent="" first=1 keys="" records path="$root/$1"
  [[ "$1" != "$ORG" ]] || path="$ORG_PATH"
  for i in "${!FILE_NAMES[@]}"; do
    if [[ "${FILE_NAMES[i]}" == "$1" ]]; then
      slot=$i
      return 0
    fi
  done
  slot=${#FILE_NAMES[@]}
  FILE_NAMES[slot]="$1"
  FILE_STATE[slot]=absent
  FILE_ROOT_KEY_LINES[slot]=""
  FILE_RECORDS[slot]=""
  [[ -f "$path" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    if ((first)); then
      [[ "$line" =~ $SKIP_RE ]] && continue
      [[ "$line" =~ $INDENT_RE ]] && indent="${BASH_REMATCH[1]}"
      first=0
    fi
    [[ "$line" =~ ^$indent$KEY_RE ]] && keys+="<${BASH_REMATCH[1]}>"
  done <"$path"
  FILE_ROOT_KEY_LINES[slot]="$keys"
  if records="$(LC_ALL=C awk -f "$PARSER" "$path" 2>/dev/null)"; then
    FILE_STATE[slot]=parsed
    FILE_RECORDS[slot]="$records"
  else
    FILE_STATE[slot]=unparsed
  fi
}

key_count() {
  local all="${FILE_ROOT_KEY_LINES[$1]}" rest
  rest="${all//"<$2>"/}"
  count=$(((${#all} - ${#rest}) / (${#2} + 2)))
}

sets_key() {
  load "$1"
  [[ "${FILE_STATE[slot]}" != absent ]] || return 1
  key_count "$slot" "$2"
  ((count > 0))
}

layer_for() {
  if sets_key "$1" "$2"; then
    layer="$1"
  elif [[ "$1" == "$POLICY" ]]; then
    layer="$TEAM"
  else
    layer="$PERSONAL"
  fi
}

list_items() {
  local file rec path seen=$'\n'
  local -a values
  layer_for "$POLICY" "$1"
  for file in "$ORG" "$layer"; do
    load "$file"
    case "${FILE_STATE[slot]}" in
      absent)
        [[ -z "$ORG_MISSING" || "$file" != "$ORG" || "$1" != comment_lint_allow ]] ||
          printf 'comment-settings: %s %s; its comment_lint_allow, comment_lint_exclude and comment_lint_keep_opening entries do not apply\n' "$ORG" "$ORG_MISSING" >&2
        continue
        ;;
      unparsed)
        printf 'comment-settings: %s does not parse; %s read as empty\n' "$file" "$1" >&2
        continue
        ;;
      *) ;;
    esac
    values=()
    while IFS= read -r rec; do
      path="${rec%%$'\t'*}"
      [[ "$path" == "$1".* && "${path#"$1".}" =~ ^[0-9]+$ ]] || continue
      rec="${rec#*$'\t'}"
      rec="${rec%/}"
      [[ -z "$rec" ]] || values+=("$rec")
    done <<<"${FILE_RECORDS[slot]}"
    ((${#values[@]})) || values=("")
    for rec in "${values[@]}"; do
      [[ "$seen" == *$'\n'"$rec"$'\n'* ]] && continue
      seen+="$rec"$'\n'
      printf '%s%s\n' "$2" "$rec"
    done
  done
}

if [[ -n "$list_key" ]]; then
  list_items "$list_key" ""
  exit 0
fi

warn_moved() {
  local key keys="" dead=""
  for key in $POLICY_KEYS; do
    sets_key "$1" "$key" || continue
    if [[ "$1" == "$PERSONAL" && "$TEAM_ONLY_KEYS$LIST_KEYS" == *" $key "* ]]; then
      dead+="${dead:+, }$key"
    else
      keys+="${keys:+, }$key"
    fi
  done
  [[ -z "$keys" ]] || printf 'comment-settings: %s sets %s; move them to %s\n' "$1" "$keys" "$2" >&2
  [[ -z "$dead" ]] || printf 'comment-settings: %s sets %s, read from the team layer only; delete them\n' "$1" "$dead" >&2
}
warn_moved "$TEAM" "$POLICY"
warn_moved "$PERSONAL" "$POLICY_PERSONAL"

read_layer() {
  local records value
  val=""
  bad=""
  if [[ -n "$ORG_MISSING" && "$1" == "$ORG" && "$TIGHTEN_KEYS" == *" $2 "* ]]; then
    bad="$ORG_MISSING"
    return 0
  fi
  load "$1"
  [[ "${FILE_STATE[slot]}" != absent ]] || return 0
  key_count "$slot" "$2"
  if ((count > 1)); then
    bad="set $count times"
    return 0
  fi
  if [[ "${FILE_STATE[slot]}" == unparsed ]]; then
    bad="does not parse"
    return 0
  fi
  records=$'\n'"${FILE_RECORDS[slot]}"
  value="${records#*$'\n'"$2"$'\t'}"
  [[ "$value" == "$records" ]] && return 0
  value="${value%%$'\n'*}"
  value="${value%/}"
  [[ -z "$value" ]] && return 0
  if valid "$2" "$value"; then
    val="$value"
  else
    bad="$value"
  fi
}

rank() {
  case "$1" in
    off | explanatory | strict | balanced | conservative) return 0 ;;
    report | auto | necessary | aggressive) return 1 ;;
    *) return 2 ;;
  esac
}

looser() {
  local a
  rank "$1"
  a=$?
  rank "$2"
  ((a < $?))
}

for key in "${KEYS[@]}"; do
  winner=""
  from=""
  layers=("$TEAM" "$PERSONAL")
  where="$TEAM or $PERSONAL"
  if [[ "$POLICY_KEYS" == *" $key "* ]]; then
    layer_for "$POLICY" "$key"
    team_layer="$layer"
    layer_for "$POLICY_PERSONAL" "$key"
    layers=("$ORG" "$team_layer" "$layer")
    where="$ORG, $POLICY, $POLICY_PERSONAL, $TEAM or $PERSONAL"
  fi
  if [[ "$TEAM_ONLY_KEYS" == *" $key "* ]]; then
    layers=("${layers[@]:0:2}")
    where="$ORG, $POLICY or $TEAM"
  fi
  for i in "${!layers[@]}"; do
    layer="${layers[i]}"
    read_layer "$layer" "$key"
    if [[ -n "$bad" ]]; then
      printf '%s\tinvalid\t%s: %s\n' "$key" "$layer" "$bad"
    elif [[ -n "$val" ]]; then
      if ((i == 1)) && [[ "$from" == "$ORG" && "$TIGHTEN_KEYS" == *" $key "* ]] && looser "$val" "$winner"; then
        printf 'comment-settings: %s sets %s: %s, looser than %s in %s; %s stands\n' \
          "$layer" "$key" "$val" "$winner" "$ORG" "$winner" >&2
        continue
      fi
      winner="$val"
      from="$layer"
    fi
  done
  if [[ -n "$winner" ]]; then
    printf '%s\t%s\t%s\n' "$key" "$winner" "$from"
  else
    printf '%s\tunset\tno valid value in %s\n' "$key" "$where"
  fi
done

if [[ -n "$lint" ]]; then
  for key in comment_lint_exclude comment_lint_keep_opening comment_lint_allow; do
    list_items "$key" "$key"$'\t'
  done
fi
