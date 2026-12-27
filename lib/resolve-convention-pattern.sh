#!/bin/sh
set -u

readonly CC_ERE='^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\(.+\))?!?: .+'
readonly PR_DEFERRAL='Same as `subject_pattern`.'

readonly AUTOMATION_JSON_REL="automation.json"
readonly TEAM_YAML_CONFIG_REL="config/source-control.yaml"
readonly TEAM_YAML_LEGACY_REL="docs/conventions/source-control.yaml"
readonly PERSONAL_YAML_CONFIG_REL="config/source-control.local.yaml"
readonly PERSONAL_YAML_LEGACY_REL="docs/conventions/source-control.local.yaml"
readonly WELL_KNOWN_NEUTRAL="docs/conventions/source-control/commit-convention.yml"
readonly SHIPPED_NEUTRAL="components/commit-convention/commit-convention.yml"
TEAM_YAML_REL="$TEAM_YAML_LEGACY_REL"
PERSONAL_YAML_REL="$PERSONAL_YAML_LEGACY_REL"

case "${1:-}" in
  --help | -h)
    cat <<'EOF'
Resolve the enforcement pattern for a source-control convention key to a POSIX ERE.
Usage: resolve-convention-pattern.sh [--layer] <repo_root> <subject_pattern|pr_title_pattern>
  --layer  print the repo-relative file that supplied the key's value instead of the pattern
           (an absolute path when a linked worktree reads the main checkout's personal file;
           "<path> of <owner>/<repo>" when the organization convention supplies it: the one this
           script ships with, else the one of the repository that standards_repository names)
Exit status:
  0  a pattern was emitted (enforce it)
  1  no enforcement (unresolved, or not expressible in ERE; stdout empty)
  2  usage error
EOF
    exit 0
    ;;
  *) ;;
esac

layer_mode=0
if [ "${1:-}" = "--layer" ]; then
  layer_mode=1
  shift
fi

repo_root="${1:-}"
key="${2:-}"

if [ -z "$repo_root" ] || [ -z "$key" ]; then
  echo "resolve-convention-pattern: usage: resolve-convention-pattern.sh [--layer] <repo_root> <subject_pattern|pr_title_pattern>" >&2
  exit 2
fi
case "$key" in
  subject_pattern | pr_title_pattern) ;;
  *)
    echo "resolve-convention-pattern: key must be subject_pattern or pr_title_pattern, got '$key'" >&2
    exit 2
    ;;
esac

case "$0" in
  */*) self_dir="${0%/*}" ;;
  *) self_dir=. ;;
esac
HELPERS="$self_dir/../lib"
[ -d "$HELPERS" ] || HELPERS="$self_dir"
for helper in yaml-subset.awk standards-checkout.sh automation-conventions.sh; do
  [ ! -f "$self_dir/$helper" ] || HELPERS="$self_dir"
done
readonly YAML_PARSER="$HELPERS/yaml-subset.awk"

nl='
'
tab="$(printf '\t')"
cr="$(printf '\r')"
bom="$(printf '\357\273\277')"

disable() {
  printf 'resolve-convention-pattern: %s\n' "$1" >&2
  exit 1
}

require_helper() {
  [ -s "$HELPERS/$1" ] ||
    disable "enforcement disabled: $1 is missing or empty in $(cd "$HELPERS" && pwd), so $2 was not read. Fix: restore it from Git or run the sync that writes it; for an installed or fetched hook, repeat the install with --force (lefthook install --force for a folder in lefthook-remotes); for an installed plugin, uninstall that plugin and install it again. Not a fix: deleting the setting or writing the file by hand."
}

rcp_git() {
  git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null "$@"
}

tracked_file() {
  [ -f "$repo_root/$1" ] &&
    rcp_git -C "$repo_root" ls-files --error-unmatch -- "$1" >/dev/null 2>&1
}

yaml_scalar() {
  yaml_v="${2#"${1}":}"
  yaml_v="${yaml_v#"${yaml_v%%[![:space:]]*}"}"
  yaml_v="${yaml_v%"${yaml_v##*[![:space:]]}"}"
  case "$yaml_v" in
    \'*\' | \"*\")
      yaml_v="${yaml_v#?}"
      yaml_v="${yaml_v%?}"
      ;;
    *) ;;
  esac
}

NEUTRAL_REL=""
NEUTRAL_RECORDS=""

read_neutral() {
  NEUTRAL_REL="$2"
  if [ ! -r "$1" ]; then
    disable "cannot read $NEUTRAL_REL; enforcement disabled (fix the file's permissions)."
  fi
  rn_records=""
  while IFS= read -r rn_line || [ -n "$rn_line" ]; do
    case "$rn_line" in
      dialect:* | subject_pattern:* | pr_title_pattern:*)
        rn_key="${rn_line%%:*}"
        yaml_scalar "$rn_key" "$rn_line"
        rn_records="$rn_records$rn_key$tab$yaml_v$nl"
        ;;
      *) ;;
    esac
  done <"$1"
  check_dialect "$rn_records" "$NEUTRAL_REL"
  NEUTRAL_RECORDS="$NEUTRAL_RECORDS$rn_records"
}

file_root="$repo_root"

in_repo_or_exit() {
  ir_file="$file_root/$1"
  if [ -L "$ir_file" ]; then
    disable "$2 '$1' is a symlink; the file must be a regular file — enforcement disabled."
  fi
  canon_root="$(cd "$file_root" 2>/dev/null && pwd -P)"
  canon_dir="$(cd "${ir_file%/*}" 2>/dev/null && pwd -P)"
  canon_prefix="$canon_root/"
  canon_dir_slash="$canon_dir/"
  if [ -z "$canon_root" ] || [ -z "$canon_dir" ] ||
    [ "${canon_dir_slash#"$canon_prefix"}" = "$canon_dir_slash" ]; then
    disable "$2 '$1' resolves outside the repository root (symlinked path segment); enforcement disabled."
  fi
}

YAML_RECORDS=""
YAML_REL=""
YAML_PATH=""

load_yaml() {
  YAML_REL="${3:-$1}"
  YAML_PATH="$file_root/$1"
  in_repo_or_exit "$1" "$2"
  require_helper yaml-subset.awk "$YAML_REL"
  if ! YAML_RECORDS="$(LC_ALL=C awk -v STRICT=1 -f "$YAML_PARSER" <"$YAML_PATH" 2>/dev/null)"; then
    yaml_err="${YAML_RECORDS##*"$nl"}"
    yaml_err="${yaml_err#error"$tab"}"
    disable "$YAML_REL does not parse (line ${yaml_err%%"$tab"*}: ${yaml_err#*"$tab"}); enforcement disabled."
  fi
}

AUTOMATION_ACTIVE=0
if [ -f "$HELPERS/automation-conventions.sh" ] && tracked_file "$AUTOMATION_JSON_REL"; then
  in_repo_or_exit "$AUTOMATION_JSON_REL" "the automation file"
  require_helper automation-conventions.sh "$AUTOMATION_JSON_REL"
  AUTOMATION_CONVENTIONS_DIR="$HELPERS"
  # shellcheck source=../lib/automation-conventions.sh
  . "$HELPERS/automation-conventions.sh"
  AUTOMATION_ACTIVE=1
fi

automation_key_path() {
  case "$1" in
    subject_pattern) AK_PATH="conventions.sourceControl.subjectPattern" ;;
    pr_title_pattern) AK_PATH="conventions.sourceControl.prTitlePattern" ;;
    standards_repository) AK_PATH="conventions.standardsRepository" ;;
    *) AK_PATH="" ;;
  esac
}

AUTOMATION_READ=" "
AUTOMATION_RECORDS=""

automation_lookup() {
  HAS=0
  VAL=""
  [ "$AUTOMATION_ACTIVE" -eq 1 ] || return 0
  case "$AUTOMATION_READ" in
    *" $1 "*)
      lookup "$AUTOMATION_RECORDS" "$1"
      return 0
      ;;
    *) ;;
  esac
  automation_key_path "$1"
  [ -n "$AK_PATH" ] || return 0
  al_rc=0
  VAL="$(automation_conventions_get_line "$repo_root/$AUTOMATION_JSON_REL" "$AK_PATH")" || al_rc=$?
  case "$al_rc" in
    0)
      HAS=1
      AUTOMATION_RECORDS="$AUTOMATION_RECORDS$1$tab$VAL$nl"
      ;;
    1) ;;
    *) disable "enforcement disabled: $AUTOMATION_JSON_REL $(automation_conventions_unread_reason "$al_rc" "$AK_PATH")." ;;
  esac
  AUTOMATION_READ="$AUTOMATION_READ$1 "
}

if tracked_file "$TEAM_YAML_CONFIG_REL"; then
  TEAM_YAML_REL="$TEAM_YAML_CONFIG_REL"
  load_yaml "$TEAM_YAML_REL" "the team file"
elif tracked_file "$TEAM_YAML_LEGACY_REL"; then
  TEAM_YAML_REL="$TEAM_YAML_LEGACY_REL"
  load_yaml "$TEAM_YAML_REL" "the team file"
fi

lookup() {
  HAS=0
  VAL=""
  lk_rest="$nl$1"
  case "$lk_rest" in
    *"$nl$2$tab"*)
      lk_rest="${lk_rest#*"$nl$2$tab"}"
      VAL="${lk_rest%%"$nl"*}"
      HAS=1
      ;;
    *) ;;
  esac
}

yaml_bare_key() {
  yb_first=1
  while IFS= read -r yb_line || [ -n "$yb_line" ]; do
    yb_line="${yb_line%"$cr"}"
    if [ "$yb_first" -eq 1 ]; then
      yb_line="${yb_line#"$bom"}"
      yb_first=0
    fi
    case "$yb_line" in
      "$1:"*) yb_rest="${yb_line#"$1:"}" ;;
      "\"$1\":"*) yb_rest="${yb_line#"\"$1\":"}" ;;
      "'$1':"*) yb_rest="${yb_line#"'$1':"}" ;;
      *) continue ;;
    esac
    yb_rest="${yb_rest#"${yb_rest%%[![:space:]]*}"}"
    case "$yb_rest" in
      "" | "#"*) return 0 ;;
      *) ;;
    esac
  done <"$YAML_PATH"
  return 1
}

check_yaml_key() {
  [ -n "$YAML_PATH" ] || return 0
  lookup "$YAML_RECORDS" "$1"
  if [ "$HAS" -eq 1 ]; then
    [ -n "$VAL" ] && return 0
  else
    case "$nl$YAML_RECORDS" in
      *"$nl$1."*) ;;
      *) yaml_bare_key "$1" || return 0 ;;
    esac
  fi
  disable "$YAML_REL carries '$1' without one non-empty value; a carried key must hold one value (delete the line to fall back) — enforcement disabled."
}

check_dialect() {
  lookup "$1" dialect
  if [ -n "$VAL" ] && [ "$VAL" != "posix-ere" ]; then
    disable "$2 declares dialect '$VAL'; enforcement consumes posix-ere only — enforcement disabled."
  fi
}
check_dialect "$YAML_RECORDS" "$YAML_REL"

resolve_neutral() {
  tracked_file "$WELL_KNOWN_NEUTRAL" || return 0
  in_repo_or_exit "$WELL_KNOWN_NEUTRAL" "the folder-form file"
  read_neutral "$repo_root/$WELL_KNOWN_NEUTRAL" "$WELL_KNOWN_NEUTRAL"
}

check_neutral_key() {
  lookup "$NEUTRAL_RECORDS" "$1"
  if [ "$HAS" -eq 1 ] && [ -z "$VAL" ]; then
    disable "$NEUTRAL_REL carries '$1' with an empty value; a carried key must hold a value (delete the line to leave the key unset) — enforcement disabled."
  fi
}

team_value() {
  automation_lookup "$1"
  TV_LAYER="$AUTOMATION_JSON_REL"
  if [ "$HAS" -eq 0 ]; then
    lookup "$YAML_RECORDS" "$1"
    TV_LAYER="$TEAM_YAML_REL"
  fi
  if [ "$HAS" -eq 0 ]; then
    lookup "$NEUTRAL_RECORDS" "$1"
    TV_LAYER="$NEUTRAL_REL"
  fi
}

is_non_ere() {
  case "$1" in
    *'(?'*) return 0 ;;
    *\\[a-zA-Z0-9]*) return 0 ;;
    *) return 1 ;;
  esac
}

lookup_in_team() {
  automation_lookup "$1"
  [ "$HAS" -eq 0 ] || return 0
  check_yaml_key "$1"
  lookup "$YAML_RECORDS" "$1"
}

lookup_in_team "$key"
key_in_team="$HAS"
subject_in_team=1
if [ "$key" = "pr_title_pattern" ] &&
  { [ "$key_in_team" -eq 0 ] || [ "$VAL" = "$PR_DEFERRAL" ]; }; then
  lookup_in_team subject_pattern
  subject_in_team="$HAS"
fi
if [ "$key_in_team" -eq 0 ] || [ "$subject_in_team" -eq 0 ]; then
  resolve_neutral
  [ "$key_in_team" -eq 1 ] || check_neutral_key "$key"
  [ "$subject_in_team" -eq 1 ] || check_neutral_key subject_pattern
fi

resolve_value() {
  team_value "$key"
  layer="$TV_LAYER"
  if [ "$key" = "pr_title_pattern" ] && [ "$VAL" = "$PR_DEFERRAL" ]; then
    team_value subject_pattern
  fi
  value="$VAL"
}
resolve_value

rcp_git_clean() {
  (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
    rcp_git "$@"
  )
}

strip_cr() {
  sc_in="$1"
  SC_OUT=""
  while :; do
    case "$sc_in" in
      *"$cr"*)
        SC_OUT="$SC_OUT${sc_in%%"$cr"*}"
        sc_in="${sc_in#*"$cr"}"
        ;;
      *)
        SC_OUT="$SC_OUT$sc_in"
        return 0
        ;;
    esac
  done
}

read_shipped() {
  [ -f "$1" ] || return 0
  read_neutral "$1" "$SHIPPED_NEUTRAL of $2"
  check_neutral_key "$key"
  resolve_value
  [ -n "$value" ] || check_neutral_key subject_pattern
}

origin_slug() {
  os_url="$(rcp_git_clean -C "$1" config --get remote.origin.url 2>/dev/null | tr -d '\r' | tr '[:upper:]' '[:lower:]')"
  os_url="${os_url%/}"
  os_url="${os_url%.git}"
  os_owner=""
  os_repo=""
  case "$os_url" in
    *://*)
      os_rest="${os_url#*://}"
      case "$os_rest" in
        */*/*)
          os_path="${os_rest#*/}"
          os_repo="${os_path##*/}"
          os_parent="${os_path%/*}"
          os_owner="${os_parent##*/}"
          ;;
        *) ;;
      esac
      ;;
    *:*/*)
      os_path="${os_url#*:}"
      case "$os_path" in
        */*)
          os_repo="${os_path##*/}"
          os_parent="${os_path%/*}"
          os_owner="${os_parent##*/}"
          ;;
        *) ;;
      esac
      ;;
    /*/*)
      os_repo="${os_url##*/}"
      os_parent="${os_url%/*}"
      os_owner="${os_parent##*/}"
      ;;
    *) ;;
  esac
  if [ -n "$os_owner" ] && [ -n "$os_repo" ]; then
    printf '%s/%s' "$os_owner" "$os_repo"
  fi
}

NO_CHECKOUT=""
read_beside_script() {
  beside="../../${SHIPPED_NEUTRAL#components/}"
  [ -f "$self_dir/$beside" ] || return 0
  if ! tracked="$(rcp_git_clean -C "$self_dir" ls-files --full-name -- "$beside" 2>/dev/null)"; then
    NO_CHECKOUT="enforcement disabled: git cannot read a checkout around this script. Fix: run git -C $self_dir status and correct what it reports; if it finds no repository, use a checkout of the standards repository. Not a fix: adding the convention file here."
  elif [ "$tracked" = "$SHIPPED_NEUTRAL" ]; then
    beside_repo="$(origin_slug "$self_dir")"
    [ -n "$beside_repo" ] || beside_repo="the standards repository"
    read_shipped "$self_dir/$beside" "$beside_repo"
  else
    NO_CHECKOUT="enforcement disabled: git does not track the convention file beside this script as $SHIPPED_NEUTRAL, so it was not read. Fix: run the script from a checkout of the standards repository. Not a fix: adding the file here."
  fi
}

read_named() {
  named_src="$AUTOMATION_JSON_REL"
  automation_lookup standards_repository
  if [ "$HAS" -eq 0 ]; then
    named_src="$TEAM_YAML_REL"
    lookup "$YAML_RECORDS" standards_repository
  fi
  case "$VAL" in
    ?*/?*) ;;
    *) return 0 ;;
  esac
  require_helper standards-checkout.sh "the convention of $VAL"
  # shellcheck source=../lib/standards-checkout.sh
  . "$HELPERS/standards-checkout.sh"
  if find_standards_checkout "$repo_root" "$VAL" "$SHIPPED_NEUTRAL"; then
    read_shipped "$STANDARDS_CHECKOUT/$SHIPPED_NEUTRAL" "$STANDARDS_REPOSITORY"
  else
    NO_CHECKOUT="$key comes from $VAL ($named_src), and enforcement is disabled: $STANDARDS_PROBLEM"
  fi
}
[ -n "$value" ] || read_beside_script
[ -n "$value" ] || read_named

main_checkout() {
  MAIN_ROOT=""
  [ -f "$repo_root/.git" ] || return 0
  mc_dirs="$(rcp_git_clean -C "$repo_root" rev-parse --path-format=absolute --git-dir --git-common-dir 2>/dev/null)" || return 0
  strip_cr "$mc_dirs"
  mc_dirs="$SC_OUT"
  mc_common="${mc_dirs#*"$nl"}"
  [ "${mc_dirs%%"$nl"*}" != "$mc_common" ] || return 0
  mc_bare="$(rcp_git_clean --git-dir="$mc_common" rev-parse --is-bare-repository 2>/dev/null)" || return 0
  strip_cr "$mc_bare"
  [ "$SC_OUT" = "false" ] || return 0
  mc_tree="$(rcp_git_clean --git-dir="$mc_common" config --get core.worktree 2>/dev/null)" || mc_tree=""
  strip_cr "$mc_tree"
  mc_tree="$SC_OUT"
  if [ -n "$mc_tree" ]; then
    case "$mc_tree" in
      /* | [A-Za-z]:*) ;;
      *) mc_tree="$mc_common/$mc_tree" ;;
    esac
  else
    case "$mc_common" in
      ?*/.git) mc_tree="${mc_common%/.git}" ;;
      *) return 0 ;;
    esac
  fi
  mc_main="$(cd "$mc_tree" 2>/dev/null && pwd -P)" || return 0
  mc_self="$(cd "$repo_root" 2>/dev/null && pwd -P)" || return 0
  [ "$mc_main" != "$mc_self" ] || return 0
  MAIN_ROOT="$mc_main"
}

resolve_personal_in() {
  if [ -e "$1/$PERSONAL_YAML_CONFIG_REL" ] || [ -L "$1/$PERSONAL_YAML_CONFIG_REL" ]; then
    PERSONAL_YAML_REL="$PERSONAL_YAML_CONFIG_REL"
    return 0
  fi
  if [ -e "$1/$PERSONAL_YAML_LEGACY_REL" ] || [ -L "$1/$PERSONAL_YAML_LEGACY_REL" ]; then
    PERSONAL_YAML_REL="$PERSONAL_YAML_LEGACY_REL"
    return 0
  fi
  return 1
}

read_personal() {
  PERSONAL_YAML_REL=""
  personal_label="the personal file"
  if resolve_personal_in "$repo_root"; then
    personal_layer="$PERSONAL_YAML_REL"
  else
    main_checkout
    if [ -z "$MAIN_ROOT" ] || ! resolve_personal_in "$MAIN_ROOT"; then
      return 0
    fi
    if [ ! -f "$MAIN_ROOT/$PERSONAL_YAML_REL" ] && [ ! -L "$MAIN_ROOT/$PERSONAL_YAML_REL" ]; then
      return 0
    fi
    file_root="$MAIN_ROOT"
    personal_layer="$MAIN_ROOT/$PERSONAL_YAML_REL"
    personal_label="the main checkout's personal file"
  fi
  ignore_rc=0
  if [ "$file_root" != "$repo_root" ]; then
    rcp_git_clean -C "$file_root" --git-dir="$mc_common" --work-tree="$file_root" \
      check-ignore -q -- "$PERSONAL_YAML_REL" >/dev/null 2>&1 || ignore_rc=$?
  else
    rcp_git -C "$file_root" check-ignore -q -- "$PERSONAL_YAML_REL" >/dev/null 2>&1 || ignore_rc=$?
  fi
  if [ "$ignore_rc" -eq 1 ]; then
    disable "$personal_layer is not ignored by git (it is tracked, or no .gitignore, .git/info/exclude or core.excludesFile rule matches it); the personal layer is read only while git ignores it — enforcement disabled."
  fi
  if [ "$ignore_rc" -ne 0 ]; then
    disable "git could not tell whether $personal_layer is ignored (git check-ignore exit $ignore_rc); the personal layer is read only while git ignores it — enforcement disabled."
  fi
  load_yaml "$PERSONAL_YAML_REL" "$personal_label" "$personal_layer"
  check_dialect "$YAML_RECORDS" "$YAML_REL"
  check_yaml_key subject_pattern
  lookup "$YAML_RECORDS" subject_pattern
  value="$VAL"
  layer="$personal_layer"
}
if [ -z "$value" ] && [ "$key" = "subject_pattern" ]; then
  read_personal
fi
[ "$value" != "Conventional Commits" ] || value="$CC_ERE"

if [ -z "$value" ]; then
  [ -z "$NO_CHECKOUT" ] || disable "$NO_CHECKOUT"
  exit 1
fi

if is_non_ere "$value"; then
  disable "$key is not POSIX ERE (a PCRE-only construct: a (?...) group, or a backslash-letter/backslash-digit escape such as \\d \\A \\t \\1); enforcement disabled -- author the pattern in POSIX ERE (e.g. [0-9] not \\d) to enable the gate."
fi

# grep exits above 1 on an error, such as an expression that does not compile:
# https://pubs.opengroup.org/onlinepubs/9799919799/utilities/grep.html#tag_20_55_14
grep_rc=0
grep -E -- "$value" </dev/null >/dev/null 2>&1 || grep_rc=$?
if [ "$grep_rc" -ge 2 ]; then
  disable "$key does not compile as POSIX ERE; enforcement disabled."
fi

if [ "$layer_mode" -eq 1 ]; then
  printf '%s\n' "$layer"
else
  printf '%s\n' "$value"
fi
exit 0
