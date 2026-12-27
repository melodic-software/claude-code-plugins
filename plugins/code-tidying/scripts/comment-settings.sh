#!/usr/bin/env bash
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$HERE"
[[ -f "$LIB/yaml-subset.awk" ]] || LIB="$HERE/../lib"
PARSER="$LIB/yaml-subset.awk"
KEYS=(comment_posture comment_keep_list comment_edit_scope encode_constraints_unattended class_c_max_lines apply_local_renames comment_lint doc_scope doc_max_lines)
TEAM_ONLY_KEYS=" comment_lint doc_scope doc_max_lines "
LIST_KEYS=" comment_lint_allow comment_lint_exclude comment_lint_keep_opening "
POLICY_KEYS=" comment_posture comment_keep_list class_c_max_lines comment_lint doc_scope doc_max_lines comment_lint_allow comment_lint_exclude comment_lint_keep_opening "
REQUIRED_KEYS=" comment_lint comment_posture "
TIGHTEN_KEYS="${REQUIRED_KEYS}doc_scope doc_max_lines "
LINT_KEYS="${TIGHTEN_KEYS}class_c_max_lines "
ORG_FILE=comment-policy.org.yaml
NAME_REPOSITORY="name the repository that holds the organization's comment policy as <owner>/<repo>"
SHIPPED_ORG="components/comment-policy/$ORG_FILE"
AUTOMATION_FILE=automation.json
OPT_IN_FILE=source-control.yaml
BYTE_ORDER_MARK=$'\xef\xbb\xbf'
OPT_IN_RE="^($BYTE_ORDER_MARK)?[\"']?standards_repository[\"']?[[:space:]]*:[[:space:]]*[\"']?([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)[\"']?([[:space:]]+#.*|[[:space:]]*)\$"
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
comment_lint, doc_scope, doc_max_lines, comment_lint_allow,
comment_lint_exclude and comment_lint_keep_opening) are read from <home>/comment-policy.yaml and its personal
override <home>/comment-policy.local.yaml. When a layer's comment-policy file does not
set a policy key, that layer's code-tidying file is read for it instead, and each
code-tidying file that sets a policy key is named on stderr with the keys to move.
comment_lint, doc_scope, doc_max_lines and the three lists are read from the team layer only;
code-tidying.local.yaml is named with any of them it sets as keys to delete.

<home>/comment-policy.org.yaml is the org baseline, below the team layer, written by
a sync and never edited in place; only policy keys are read from it. A list holds
the org items, then the team items, each item once. The team layer may tighten
comment_lint (off < report < block), comment_posture (explanatory < necessary < none),
doc_scope (all < public < none) and doc_max_lines (a lower number) from the org value,
never loosen it: a looser team value is named on stderr and the org value stands. For the other policy keys the team value wins.
A repository whose <home>/source-control.yaml sets
standards_repository: <owner>/<repo> takes that repository's
components/comment-policy/comment-policy.org.yaml as its org layer, named as <file> in the
output. Its own <home>/comment-policy.org.yaml is then not read, and one that differs is named
on stderr. A script run from a checkout of that standards repository reads the file beside it.
Any other case reads $STANDARDS_DIR (when its origin or declared standards repository matches,
or neither is set) or the checkout that lefthook keeps in the clone (<git common dir>/info/lefthook-remotes/<repo>-main) when its
origin is that repository. Nothing is fetched here: when no checkout of that repository is
found, the repository's own <home>/comment-policy.org.yaml is read; without one,
comment_lint and comment_posture get an invalid line that says why. A checkout of the named
standards repository (beside the script, in $STANDARDS_DIR, or in lefthook-remotes) that lacks
the file, gives no valid value for the two, or where git does not track the file or cannot read
the folder as a checkout, is an error (exit 3).
The other keys are read from <home>/code-tidying.yaml and
<home>/code-tidying.local.yaml.

In automation.json at the repository root, a key under conventions.commentPolicy wins over
<home>/comment-policy.yaml, conventions.standardsRepository over standards_repository, and
conventions.home sets <home>.
standardsRepository is <owner>/<repo>, or none or false to name no organization policy: then
standards_repository is not read.
Nothing is read (exit 4) when that file is not a readable regular file with one JSON object, when
conventions.home cannot be resolved (not a valid existing repo-relative directory string or missing
JSON reader), when standardsRepository is anything else, or when a commentPolicy value is not one
line of text, a number, true or false (for a list, each entry). $COMMENT_SETTINGS_REPAIR may name
a second copy of that file: a setting that is refused in the first (including conventions.home) is
read from it, and no other one. A second copy that leaves a refused policy setting out repairs
nothing: the refusal stands; omitting conventions.home in the repair copy falls back to
docs/conventions. When the whole first file is refused, that goes for each setting that its text names.
Nothing is read (exit 4) either when the org or the team layer sets comment_lint to anything but
off, report or block, an empty value included, sets it twice, or names it anywhere but in a comment
line of a file that does not parse. $COMMENT_LEVEL_REPAIR may give the level to read in its place.

Usage: comment-settings.sh [<dir>]
       comment-settings.sh --lint [<dir>]
       comment-settings.sh --keep-list <value>
       comment-settings.sh --list comment_lint_allow|comment_lint_exclude|comment_lint_keep_opening [<dir>]
       comment-settings.sh --files

  <dir>        a directory inside the repository; default: the current directory.
  --lint       print the key lines, then the --list output of comment_lint_exclude,
               comment_lint_keep_opening and comment_lint_allow, each list line as
               <list key><TAB><item>: everything the comment lint reads, in one run.
               A file that does not parse is named once on stderr with the fix, and
               gets no invalid line. When that is an org or a team file and no
               file gives comment_lint a level, stderr says that the lint did not run.
  --keep-list  check one comment_keep_list value from another layer (userConfig)
               against the current directory's repository, printing its key line
               with the layer userConfig, or its invalid line.
  --list       print the org then the team layer's items for a list key, one per
               line, each once; a file that cannot be read or does not parse is
               named on stderr and adds nothing; nothing when the layers do not
               apply.
  --files      print the names, relative to <home>, of the files a policy key is
               read from, in read order, one per line, after source-control.yaml.

Prints one line per key, tab-separated, and exits 0:
  <key><TAB><value><TAB><file>        the file that supplied the value
  <key><TAB>unset<TAB><reason>        no layer sets a valid value
and, before a key's line, one line per layer that holds an invalid value:
  <key><TAB>invalid<TAB><file>: <what it holds>
A comment-policy.yaml or comment-policy.local.yaml that does not parse and names no comment
policy key gets no such line: stderr names it once, with the fix.
A layer that does not apply (no git working tree, a root that is $HOME or an
ancestor of it, a broken pointer) prints every key as unset with that reason. The
caller resolves userConfig and the defaults. Exit 2 on a usage error, 3 when a checkout of the
named standards repository applies and gives no valid comment_lint and comment_posture,
4 when automation.json, a setting in it or a comment_lint level cannot be read, as described above.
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
    doc_scope:all | doc_scope:public | doc_scope:none) return 0 ;;
    class_c_max_lines:* | doc_max_lines:*) [[ "$2" =~ ^[0-9]+$ ]] && (($2 >= 1 && $2 <= 40)) ;;
    comment_keep_list:default) return 0 ;;
    comment_keep_list:/* | comment_keep_list:..) return 1 ;;
    comment_keep_list:../* | comment_keep_list:*/.. | comment_keep_list:*/../*) return 1 ;;
    comment_keep_list:*) [[ -f "$root/$2" && ! -L "$root/$2" ]] && inside_root "$root/$2" ;;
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

refuse() {
  printf 'comment-settings: %s: %s, so no comment setting was read. Fix: %s. Not a fix: deleting %s, removing the setting, or turning the comment lint off.\n' \
    "$1" "$2" "$3" "$1" >&2
  exit 4
}
refuse_automation() { refuse "$AUTOMATION_FILE" "$1" "$2"; }

resolve_repaired_home() {
  local repair="${COMMENT_SETTINGS_REPAIR:-}" val="" rc=0
  [[ -n "$repair" && -f "$repair" && ! -L "$repair" && -r "$repair" && -f "$LIB/automation-conventions.sh" ]] || return 1
  AUTOMATION_CONVENTIONS_DIR="$LIB"
  # shellcheck source=../lib/automation-conventions.sh
  . "$LIB/automation-conventions.sh"
  val="$(automation_conventions_get_line "$repair" conventions.home)" || rc=$?
  case "$rc" in
    1)
      conventions=docs/conventions
      return 0
      ;;
    0)
      val="${val%/}"
      if [[ -n "$val" && "$val" =~ ^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$ && "/$val/" != */../* && "/$val/" != */./* ]] &&
        [[ -d "$root/$val" && ! -L "$root/$val" ]] && inside_root "$root/$val"; then
        conventions="$val"
        return 0
      fi
      return 1
      ;;
    *) return 1 ;;
  esac
}

RESOLVER="$HERE/resolve-convention-home.sh"
[[ -f "$RESOLVER" ]] || RESOLVER="$LIB/resolve-convention-home.sh"
resolver_err_file="$(mktemp)"
conventions="$("$BASH" "$RESOLVER" --root "$root" 2>"$resolver_err_file")"
resolver_rc=$?
resolver_err="$(cat "$resolver_err_file" 2>/dev/null || true)"
rm -f "$resolver_err_file"
case "$resolver_rc" in
  0) ;;
  1 | 4) conventions=docs/conventions ;;
  3)
    if [[ "$resolver_err" == *automation.json* ]]; then
      resolve_repaired_home ||
        refuse_automation "conventions.home could not be resolved (${resolver_err#FAIL: })" "set conventions.home to an existing repo-relative directory string (or omit it) and ensure jq, node, or python3 is installed"
    else
      unset_all "the convention-home pointer is broken"
    fi
    ;;
  *) unset_all "the convention home does not apply" ;;
esac
TEAM="$conventions/$TEAM_FILE"
PERSONAL="$conventions/$PERSONAL_FILE"
POLICY="$conventions/$POLICY_FILE"
POLICY_PERSONAL="$conventions/$POLICY_PERSONAL_FILE"
ORG="$conventions/$ORG_FILE"
ORG_PATH="$root/$ORG"
OPT_IN="$conventions/$OPT_IN_FILE"
OPT_IN_SRC="$OPT_IN"
ORG_MISSING=""
ORG_NAMED_IN=""
ORG_REQUIRED=""
UNREAD_ORG=""

unknown_level() {
  local held="empty, a list or a map"
  [[ -z "$2" ]] || held="'$2'"
  level_problem="$1 is $held, not off, report or block"
  level_fix="write the level that was meant as one of the three"
}

AUTOMATION_COPIES=()
AUTOMATION_HAS_POLICY=0
AUTOMATION_UNREADABLE=""
UNREADABLE_PROBLEM="it is not a regular file that can be read"
UNREADABLE_FIX="replace it with a regular, readable file that holds one JSON object"
find_automation() {
  local path="$root/$AUTOMATION_FILE"
  [[ -f "$LIB/automation-conventions.sh" ]] && [[ -e "$path" || -L "$path" ]] || return 0
  AUTOMATION_COPIES=("$path")
  if [[ ! -f "$path" || -L "$path" || ! -r "$path" ]]; then
    [[ -n "${COMMENT_SETTINGS_REPAIR:-}" ]] || refuse_automation "$UNREADABLE_PROBLEM" "$UNREADABLE_FIX"
    AUTOMATION_UNREADABLE="$path"
    AUTOMATION_HAS_POLICY=1
  fi
  [[ -z "${COMMENT_SETTINGS_REPAIR:-}" ]] || AUTOMATION_COPIES+=("$COMMENT_SETTINGS_REPAIR")
  AUTOMATION_CONVENTIONS_DIR="$LIB"
  # shellcheck source=../lib/automation-conventions.sh
  . "$LIB/automation-conventions.sh"
  ! grep -q '"commentPolicy"' "${AUTOMATION_COPIES[@]}" 2>/dev/null || AUTOMATION_HAS_POLICY=1
}
find_automation

read_automation() {
  auto_rc=0
  auto_problem=""
  if [[ "$2" == "$AUTOMATION_UNREADABLE" ]]; then
    auto_rc=2
    auto_value=""
    auto_problem="$UNREADABLE_PROBLEM"
    auto_fix="$UNREADABLE_FIX"
    return 0
  fi
  auto_value="$("automation_conventions_$1" "$2" "$3")" || auto_rc=$?
  case "$1:$auto_rc" in
    *:0 | *:1 | *:3) ;;
    *:2)
      auto_problem="the file is not one valid JSON object"
      auto_fix="correct the JSON so that the file holds exactly one object"
      ;;
    get_line:4)
      auto_problem="$3 is not one non-empty line of text, a number, true or false"
      auto_fix="give it one such value, without line breaks, tabs or other control characters"
      ;;
    list_lines:4)
      auto_problem="$3 is not a list in which each entry is one line of text, a number, true or false"
      auto_fix="make it such a list, without line breaks, tabs or other control characters in an entry"
      ;;
    *:5)
      auto_problem="${3%.*} is not a JSON object"
      auto_fix="make it an object that holds each of its settings by name"
      ;;
    *)
      auto_problem="$3 was not read, because automation-conventions.sh beside comment-settings.sh ended with status $auto_rc"
      auto_fix="copy comment-settings.sh and every automation-conventions file from one commit of the standards repository"
      ;;
  esac
}

refused_file_names() {
  local text
  { text="$(<"${AUTOMATION_COPIES[0]}")"; } 2>/dev/null || text='"standardsRepository" "commentPolicy" "lint"'
  if [[ "$1" == conventions.commentPolicy.* ]]; then
    [[ "$text" == *'"commentPolicy"'* ]] || return 1
    text="${text#*'"commentPolicy"'}"
  fi
  [[ "$text" == *"\"${1##*.}\""* ]]
}

refused_rc=""
keep_refusal() {
  local left_out="" rc=0
  if [[ -n "$auto_problem" ]]; then
    refused_problem="$auto_problem"
    refused_fix="$auto_fix"
    refused_rc=$auto_rc
    return 0
  fi
  ((auto_rc == 1)) || return 1
  case "$refused_rc:$2" in
    :*) ;;
    2:* | 5:*)
      ! refused_file_names "$2" || left_out="$2"
      if [[ "$refused_rc:$2" != 2:conventions.standardsRepository ]]; then
        automation_conventions_get_line "$1" "${2%.*}" >/dev/null || rc=$?
        ((rc != 1)) || left_out="${2%.*}"
      fi
      ;;
    *) left_out="$2" ;;
  esac
  [[ -n "$left_out" ]] || return 1
  auto_problem="$refused_problem, and the copy that repairs it leaves out $left_out"
  auto_fix="$refused_fix, and set $left_out there"
}

for cached in "${!AUTO_CACHE_@}"; do unset "$cached"; done
cache_automation() {
  printf -v "AUTO_CACHE_RC_$1" '%s' "$2"
  printf -v "AUTO_CACHE_VAL_$1" '%s' "$3"
}

auto_policy_path() {
  case "$1" in
    comment_posture) auto_path="conventions.commentPolicy.posture" ;;
    comment_lint) auto_path="conventions.commentPolicy.lint" ;;
    comment_keep_list) auto_path="conventions.commentPolicy.keepList" ;;
    class_c_max_lines) auto_path="conventions.commentPolicy.classCMaxLines" ;;
    doc_scope) auto_path="conventions.commentPolicy.docScope" ;;
    doc_max_lines) auto_path="conventions.commentPolicy.docMaxLines" ;;
    comment_lint_allow) auto_path="conventions.commentPolicy.allow" ;;
    comment_lint_exclude) auto_path="conventions.commentPolicy.exclude" ;;
    comment_lint_keep_opening) auto_path="conventions.commentPolicy.keepOpening" ;;
    *) auto_path="" ;;
  esac
}

auto_query_key() {
  local key="$1" copy reader=get_line cached_rc="AUTO_CACHE_RC_$1"
  if [[ -n "${!cached_rc:-}" ]]; then
    return "${!cached_rc}"
  fi
  auto_policy_path "$key"
  if ((AUTOMATION_HAS_POLICY == 0)) || [[ -z "$auto_path" ]]; then
    cache_automation "$key" 1 ""
    return 1
  fi
  [[ "$LIST_KEYS" != *" $key "* ]] || reader=list_lines
  refused_rc=""
  for copy in "${AUTOMATION_COPIES[@]}"; do
    read_automation "$reader" "$copy" "$auto_path"
    if [[ "$key:$auto_rc" == comment_lint:0 ]] && ! valid comment_lint "$auto_value"; then
      unknown_level "$auto_path" "$auto_value"
      auto_problem="$level_problem"
      auto_fix="$level_fix"
    fi
    keep_refusal "$copy" "$auto_path" || break
  done
  [[ -z "$auto_problem" ]] || refuse_automation "$auto_problem" "$auto_fix"
  ((auto_rc != 3)) || auto_value="$(automation_conventions_unread_reason "$auto_rc")"
  cache_automation "$key" "$auto_rc" "$auto_value"
  return "$auto_rc"
}

auto_sets_key() {
  local rc=0
  auto_query_key "$1" || rc=$?
  ((rc != 1))
}

SKIP_RE='^[[:space:]]*(#|$)|^(---|\.\.\.)'
INDENT_RE='^( *)'
KEY_RE="[\"']?([A-Za-z0-9_-]+)[\"']?[[:space:]]*:"
FILE_NAMES=()
FILE_STATE=()
FILE_ROOT_KEY_LINES=()
FILE_UNPARSED_WORDS=()
FILE_RECORDS=()
FILE_PARSE_PROBLEM=()
FILE_PARSE_FIX=()

read_automation_repository() {
  local copy
  refused_rc=""
  for copy in "${AUTOMATION_COPIES[@]}"; do
    read_automation get_line "$copy" conventions.standardsRepository
    case "$auto_rc:$auto_value" in
      0:[Nn][Oo][Nn][Ee] | 0:[Ff][Aa][Ll][Ss][Ee]) auto_value="" ;;
      0:*)
        [[ "$auto_value" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] ||
          auto_problem="conventions.standardsRepository is '$auto_value', not <owner>/<repo>"
        auto_fix="$NAME_REPOSITORY"
        ;;
      4:*) auto_fix="$NAME_REPOSITORY" ;;
      *) ;;
    esac
    keep_refusal "$copy" conventions.standardsRepository || return 0
  done
  refuse_automation "$auto_problem" "$auto_fix"
}

resolve_named_org() {
  local line repo="" repo_lower="" dir auto_rc=1 find_rc=0
  if ((${#AUTOMATION_COPIES[@]})); then
    read_automation_repository
    repo="$auto_value"
    [[ -z "$repo" ]] || OPT_IN_SRC="$AUTOMATION_FILE"
  fi
  if ((auto_rc != 0)) && [[ -f "$root/$OPT_IN" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      [[ "$line" =~ $OPT_IN_RE ]] || continue
      repo="${BASH_REMATCH[2]}"
      break
    done <"$root/$OPT_IN"
  fi
  if [[ -z "$repo" ]]; then
    if ((auto_rc == 3)) && [[ ! -f "$ORG_PATH" ]] && grep -q '"standardsRepository"' "$root/$AUTOMATION_FILE"; then
      ORG_NAMED_IN="$AUTOMATION_FILE"
      ORG_MISSING="$(automation_conventions_unread_reason "$auto_rc")"
    fi
    return 0
  fi
  repo_lower="$(printf '%s' "$repo" | tr '[:upper:]' '[:lower:]')"
  # shellcheck source=../lib/standards-checkout.sh
  source "$LIB/standards-checkout.sh" || exit 3
  if [[ "$HERE" == */components/lefthook/comment-lint ]]; then
    STANDARDS_REPOSITORY="$repo_lower"
    STANDARDS_PROBLEM=""
    STANDARDS_CHECKOUT="${HERE%/*/*/*}"
    sc_name="$repo_lower"
    if is_standards_checkout; then
      ORG_REQUIRED=1
      repo="$repo_lower"
      dir="$STANDARDS_CHECKOUT"
      if [[ -f "$dir/$SHIPPED_ORG" ]] && ! require_tracked_in_checkout "$SHIPPED_ORG"; then
        ORG_MISSING="not read: $STANDARDS_PROBLEM"
      fi
    fi
  fi
  if [[ -z "$ORG_REQUIRED" ]]; then
    find_standards_checkout "$root" "$repo" "$SHIPPED_ORG" || find_rc=$?
    ((find_rc != 1)) || [[ ! -f "$ORG_PATH" ]] || return 0
    repo="$STANDARDS_REPOSITORY"
    dir="$STANDARDS_CHECKOUT"
    ORG_MISSING="${STANDARDS_PROBLEM:+not read: $STANDARDS_PROBLEM}"
    [[ (-n "${STANDARDS_DIR:-}" && "$dir" == "$STANDARDS_DIR") || -d "$dir" ]] && ORG_REQUIRED=1
  fi
  if [[ -z "$list_key" && -f "$ORG_PATH" ]] &&
    ! cmp -s <(tr -d '\r' <"$ORG_PATH") <(tr -d '\r' <"$dir/$SHIPPED_ORG" 2>/dev/null); then
    UNREAD_ORG="$ORG is not read, since $OPT_IN_SRC takes the organization policy from $repo"
  fi
  ORG="$repo:$SHIPPED_ORG"
  ORG_PATH=""
  [[ -n "$ORG_MISSING" ]] || ORG_PATH="$dir/$SHIPPED_ORG"
}
resolve_named_org
for key in $POLICY_KEYS; do auto_query_key "$key" || true; done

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
  FILE_UNPARSED_WORDS[slot]=""
  FILE_RECORDS[slot]=""
  [[ -f "$path" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    if ((first)); then
      line="${line#"$BYTE_ORDER_MARK"}"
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
    explain_unparsed "${records##*$'\n'}" "$path"
    FILE_UNPARSED_WORDS[slot]="$(unparsed_words "$path")"
  fi
}

unparsed_words() {
  local -x LC_ALL=C
  if [[ -r "$1" ]]; then
    printf ' %s ' "$(tr -d '\0' <"$1" | grep -av '^[^[:alnum:]]*#' | tr -cs 'A-Za-z0-9_-' ' ')"
  else
    printf '%s' "$POLICY_KEYS"
  fi
}

may_hide_key() { [[ "${FILE_UNPARSED_WORDS[slot]}" == *" $1 "* ]]; }

explain_unparsed() {
  local error="${1#error$'\t'}"
  if [[ ! -r "$2" ]]; then
    FILE_PARSE_PROBLEM[slot]="cannot be read by this user"
    FILE_PARSE_FIX[slot]="give this user read access to it"
    return 0
  fi
  if [[ "$error" == "$1" ]]; then
    FILE_PARSE_PROBLEM[slot]="could not be parsed, because awk did not run yaml-subset.awk"
    FILE_PARSE_FIX[slot]="install awk, and copy comment-settings.sh and yaml-subset.awk from one commit of the standards repository"
    return 0
  fi
  FILE_PARSE_PROBLEM[slot]="does not parse at line ${error%%$'\t'*}: ${error#*$'\t'}"
  FILE_PARSE_FIX[slot]="correct line ${error%%$'\t'*}, and write the file in UTF-8 without a byte order mark and in block style, with each key once, each value on one line, a value that holds \\ or ': ' in single quotes, and no {...}, anchor, tag or ---, and keep the values that were meant"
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
  if [[ "$1" == "$POLICY" ]] && auto_sets_key "$2"; then
    layer="$AUTOMATION_FILE"
  elif sets_key "$1" "$2" || may_hide_key "$2"; then
    layer="$1"
  elif [[ "$1" == "$POLICY" ]]; then
    layer="$TEAM"
  else
    layer="$PERSONAL"
  fi
}

report_unread() {
  local problem="$2"
  if [[ "$problem" == "$REPORTED_PROBLEM" ]]; then
    problem="$3"
  else
    REPORTED_PROBLEM="$problem"
  fi
  printf 'comment-settings: %s: %s\n' "$1" "$problem" >&2
}

UNPARSED_FILES=$'\n'
is_reported_unparsed() { [[ "$UNPARSED_FILES" == *$'\n'"$1"$'\n'* ]]; }
report_unparsed() {
  ! is_reported_unparsed "$1" || return 0
  UNPARSED_FILES+="$1"$'\n'
  printf 'comment-settings: none of the settings in %s were read: it %s. Fix: %s. Not a fix: deleting the file or its entries\n' \
    "$1" "${FILE_PARSE_PROBLEM[slot]}" "${FILE_PARSE_FIX[slot]}" >&2
}

REPORTED_PROBLEM=""
list_items() {
  local file rec path seen=$'\n' auto_rc=0 cached="AUTO_CACHE_VAL_$1"
  local -a values
  layer_for "$POLICY" "$1"
  for file in "$ORG" "$layer"; do
    values=()
    if [[ "$file" == "$AUTOMATION_FILE" ]]; then
      auto_rc=0
      auto_query_key "$1" || auto_rc=$?
      if ((auto_rc > 1)); then
        report_unread "$1 read as empty" "$AUTOMATION_FILE ${!cached}" "$AUTOMATION_FILE ${!cached%%, because *}"
        continue
      fi
      while IFS= read -r rec; do
        rec="${rec%/}"
        [[ -z "$rec" ]] || values+=("$rec")
      done <<<"${!cached}"
    else
      load "$file"
      case "${FILE_STATE[slot]}" in
        absent)
          [[ -n "$ORG_MISSING" && "$file" == "$ORG" && "$1" == comment_lint_allow ]] || continue
          if [[ -n "$ORG_NAMED_IN" ]]; then
            report_unread "the organization's comment_lint_allow, comment_lint_exclude and comment_lint_keep_opening entries do not apply" \
              "$AUTOMATION_FILE $ORG_MISSING" "$AUTOMATION_FILE ${ORG_MISSING%%, because *}"
          else
            printf 'comment-settings: %s %s; its comment_lint_allow, comment_lint_exclude and comment_lint_keep_opening entries do not apply\n' "$ORG" "$ORG_MISSING" >&2
          fi
          continue
          ;;
        unparsed)
          if [[ -n "$lint" ]]; then
            report_unparsed "$file"
            continue
          fi
          report_unread "$1 read as empty" \
            "$file ${FILE_PARSE_PROBLEM[slot]}. Fix: ${FILE_PARSE_FIX[slot]}. Not a fix: deleting the file or its entries" \
            "$file ${FILE_PARSE_PROBLEM[slot]%% at line *}"
          continue
          ;;
        *) ;;
      esac
      while IFS= read -r rec; do
        path="${rec%%$'\t'*}"
        [[ "$path" == "$1".* && "${path#"$1".}" =~ ^[0-9]+$ ]] || continue
        rec="${rec#*$'\t'}"
        rec="${rec%/}"
        [[ -z "$rec" ]] || values+=("$rec")
      done <<<"${FILE_RECORDS[slot]}"
    fi
    for rec in ${values[@]+"${values[@]}"}; do
      [[ "$seen" == *$'\n'"$rec"$'\n'* ]] && continue
      seen+="$rec"$'\n'
      printf '%s%s\n' "$2" "$rec"
    done
  done
}

repair_level() {
  [[ "$1" == comment_lint ]] || return 0
  if valid comment_lint "${COMMENT_LEVEL_REPAIR:-}"; then
    val="$COMMENT_LEVEL_REPAIR"
    bad=""
    level_problem=""
  else
    level_problem="$2"
    level_fix="$3"
  fi
}

read_layer() {
  local records value auto_rc=0 cached="AUTO_CACHE_VAL_$2"
  val=""
  bad=""
  level_problem=""
  unparsed=""
  bad_file="$1"
  if [[ "$1" == "$AUTOMATION_FILE" ]]; then
    auto_query_key "$2" || auto_rc=$?
    if ((auto_rc > 1)); then
      bad="${!cached}"
      return 0
    fi
    ((auto_rc == 0)) || return 0
    value="${!cached}"
    value="${value%/}"
    [[ -z "$value" ]] && return 0
    if valid "$2" "$value"; then
      val="$value"
    else
      bad="$value"
    fi
    return 0
  fi
  if [[ -n "$ORG_MISSING" && "$1" == "$ORG" && "$REQUIRED_KEYS" == *" $2 "* ]]; then
    bad="$ORG_MISSING"
    bad_file="${ORG_NAMED_IN:-$1}"
    return 0
  fi
  load "$1"
  [[ "${FILE_STATE[slot]}" != absent ]] || return 0
  [[ "${FILE_STATE[slot]}" != unparsed ]] || unparsed=1
  key_count "$slot" "$2"
  if ((count > 1)); then
    bad="set $count times"
    repair_level "$2" "comment_lint is set $count times" "keep one comment_lint line, with the level that was meant"
    return 0
  fi
  if [[ "${FILE_STATE[slot]}" == unparsed ]]; then
    bad="${FILE_PARSE_PROBLEM[slot]}"
    if ((count > 0)); then
      repair_level "$2" "the file sets comment_lint but $bad" "${FILE_PARSE_FIX[slot]}"
    elif may_hide_key "$2"; then
      repair_level "$2" "the file names comment_lint but $bad" "${FILE_PARSE_FIX[slot]}"
    fi
    return 0
  fi
  records=$'\n'"${FILE_RECORDS[slot]}"
  value="${records#*$'\n'"$2"$'\t'}"
  [[ "$value" != "$records" ]] || value=""
  value="${value%%$'\n'*}"
  value="${value%/}"
  if valid "$2" "$value"; then
    val="$value"
    return 0
  fi
  bad="$value"
  [[ "$2" == comment_lint && "$count" == 1 ]] || return 0
  unknown_level "$2" "$value"
  repair_level "$2" "$level_problem" "$level_fix"
}

if [[ -n "$ORG_REQUIRED" ]]; then
  for key in $REQUIRED_KEYS; do
    read_layer "$ORG" "$key"
    if [[ -z "$val" ]]; then
      if [[ -z "$ORG_MISSING" ]]; then
        printf -v bad '%s is missing, unreadable, does not parse or sets no valid %s. Fix: check out components/comment-policy of %s again. Not a fix: removing standards_repository, or adding a local %s.' \
          "$ORG_PATH" "$key" "${ORG%%:*}" "$ORG_FILE"
      fi
      printf 'comment-settings: %s takes the comment policy from %s, so no setting was read: %s\n' "$OPT_IN_SRC" "$ORG" "$bad" >&2
      exit 3
    fi
  done
fi
[[ -z "$UNREAD_ORG" ]] ||
  printf "comment-settings: %s. Fix: move this repository's own entries to %s and delete %s\n" \
    "$UNREAD_ORG" "$POLICY" "${UNREAD_ORG%% *}" >&2

layer_for "$POLICY" comment_lint
for file in "$ORG" "$layer"; do
  read_layer "$file" comment_lint
  [[ -z "$level_problem" ]] || refuse "$file" "$level_problem" "$level_fix"
done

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

rank() {
  case "$1" in
    off | explanatory | strict | balanced | conservative | all) return 0 ;;
    report | auto | necessary | aggressive | public) return 1 ;;
    *) return 2 ;;
  esac
}

looser() {
  local a
  if [[ "$1" =~ ^[0-9]+$ ]]; then
    (($1 > $2))
    return
  fi
  rank "$1"
  a=$?
  rank "$2"
  ((a < $?))
}

for key in "${KEYS[@]}"; do
  winner=""
  from=""
  problem=""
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
    if [[ -n "$bad" && -n "$lint" && -n "$unparsed" ]]; then
      [[ "$LINT_KEYS" != *" $key "* ]] || report_unparsed "$layer"
      continue
    fi
    if [[ -n "$bad" ]]; then
      [[ -z "$unparsed" ]] || UNPARSED_FILES+="$layer"$'\n'
      [[ "$bad_file: $bad" == "$problem" ]] || printf '%s\tinvalid\t%s: %s\n' "$key" "$bad_file" "$bad"
      problem="$bad_file: $bad"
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
  [[ "$key" != comment_lint ]] || level="$winner"
  if [[ -n "$winner" ]]; then
    printf '%s\t%s\t%s\n' "$key" "$winner" "$from"
  else
    printf '%s\tunset\tno valid value in %s\n' "$key" "$where"
  fi
done

for file in "$POLICY" "$POLICY_PERSONAL"; do
  load "$file"
  [[ "${FILE_STATE[slot]}" != unparsed ]] || report_unparsed "$file"
done

if [[ -n "$lint" ]]; then
  for key in comment_lint_exclude comment_lint_keep_opening comment_lint_allow; do
    list_items "$key" "$key"$'\t'
  done
  if [[ -z "$level" ]] && { is_reported_unparsed "$ORG" || is_reported_unparsed "$POLICY" || is_reported_unparsed "$TEAM"; }; then
    echo 'comment-settings: no other file gives comment_lint a level, so the comment lint did not run' >&2
  fi
fi
