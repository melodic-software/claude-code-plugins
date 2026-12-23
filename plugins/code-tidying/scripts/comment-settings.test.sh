#!/usr/bin/env bash
# test-scope: plugins/code-tidying/scripts/comment-settings.sh plugins/code-tidying/skills/remove-comments/scripts/settings.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG STANDARDS_DIR
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$HERE/comment-settings.sh"
ENTRY="$HERE/../skills/remove-comments/scripts/settings.sh"
TEAM="docs/conventions/code-tidying.yaml"
PERSONAL="docs/conventions/code-tidying.local.yaml"
POLICY="docs/conventions/comment-policy.yaml"
POLICY_PERSONAL="docs/conventions/comment-policy.local.yaml"
ORG="docs/conventions/comment-policy.org.yaml"
EVERY="$ORG, $POLICY, $POLICY_PERSONAL, $TEAM or $PERSONAL"
TEAM_ONLY="$ORG, $POLICY or $TEAM"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

fails=0
check() {
  if [[ "$3" == "$2" ]]; then
    printf 'ok   - %s\n' "$1"
  else
    printf 'FAIL - %s\n  want: %q\n  got:  %q\n' "$1" "$2" "$3" >&2
    fails=$((fails + 1))
  fi
}

repo_with() {
  local d
  d="$(mktemp -d "$TMP/repo.XXXXXX")" || exit 2
  git -C "$d" init -q
  mkdir -p "$d/docs/conventions"
  [[ "$1" != - ]] && printf '%s' "$1" >"$d/$TEAM"
  [[ "$2" != - ]] && printf '%s' "$2" >"$d/$PERSONAL"
  printf '%s\n' "$d"
}

TAB=$'\t'
lines_for() { bash "$SUT" "$1" 2>/dev/null | grep "^$2${TAB}"; }

repo="$(repo_with - -)" || exit 2
check 'no files leaves the posture unset' \
  "comment_posture${TAB}unset${TAB}no valid value in $EVERY" "$(lines_for "$repo" comment_posture)"
check 'every key gets a line' '8' "$(bash "$SUT" "$repo" | wc -l | tr -d ' ')"
check 'the skill-local entry point prints the same lines' "$(bash "$SUT" "$repo")" "$(bash "$ENTRY" "$repo")"
check 'an unset lint level names the team file only' \
  "comment_lint${TAB}unset${TAB}no valid value in $TEAM_ONLY" "$(lines_for "$repo" comment_lint)"
check 'an unset allow list prints nothing' '' "$(bash "$SUT" --list comment_lint_allow "$repo")"

for level in off report block; do
  repo="$(repo_with "comment_lint: $level"$'\n' -)" || exit 2
  check "the lint level $level is read" "comment_lint${TAB}${level}${TAB}$TEAM" "$(lines_for "$repo" comment_lint)"
done

repo="$(repo_with $'comment_lint: warn\n' -)" || exit 2
check 'a lint level outside off, report and block is invalid' \
  "comment_lint${TAB}invalid${TAB}$TEAM: warn"$'\n'"comment_lint${TAB}unset${TAB}no valid value in $TEAM_ONLY" \
  "$(lines_for "$repo" comment_lint)"

repo="$(repo_with $'comment_adr_dir: docs/decisions\n' $'comment_adr_dir: docs/mine\n')" || exit 2
check 'the ADR folder is read from the team file only' \
  "comment_adr_dir${TAB}docs/decisions${TAB}$TEAM" "$(lines_for "$repo" comment_adr_dir)"

for escape in /etc ../outside docs/../..; do
  repo="$(repo_with "comment_adr_dir: $escape"$'\n' -)" || exit 2
  check "the ADR folder $escape outside the repository is invalid" \
    "comment_adr_dir${TAB}invalid${TAB}$TEAM: $escape"$'\n'"comment_adr_dir${TAB}unset${TAB}no valid value in $TEAM_ONLY" \
    "$(lines_for "$repo" comment_adr_dir)"
done

repo="$(repo_with $'comment_lint: report\n' $'comment_lint: off\n')" || exit 2
check 'a personal override cannot change the lint level' \
  "comment_lint${TAB}report${TAB}$TEAM" "$(lines_for "$repo" comment_lint)"

repo="$(repo_with $'comment_lint_allow:\n  - "^test-scope:"\n  - \'^shellcheck \'\n' $'comment_lint_allow:\n  - "^personal"\n')" || exit 2
check 'the allow list is read from the team file, one item per line' \
  '^test-scope:'$'\n''^shellcheck ' "$(bash "$SUT" --list comment_lint_allow "$repo")"
check 'the allow list is no key line' '' "$(lines_for "$repo" comment_lint_allow)"

repo="$(repo_with $'comment_lint_exclude:\n  - "vendor/**"\n' $'comment_lint_exclude:\n  - "mine/**"\n')" || exit 2
check 'the exclude list is read from the team file only' 'vendor/**' "$(bash "$SUT" --list comment_lint_exclude "$repo")"
repo="$(repo_with $'comment_lint_keep_opening:\n  - "evals/*/scaffold.sh"\n' $'comment_lint_keep_opening:\n  - "**"\n')" || exit 2
check 'the keep-opening list is read from the team file only' 'evals/*/scaffold.sh' "$(bash "$SUT" --list comment_lint_keep_opening "$repo")"

repo="$(repo_with $'comment_lint_allow:\n  - a\ncomment_lint_allow:\n  - b\n' -)" || exit 2
check 'an allow list in a file that does not parse is empty' '' "$(bash "$SUT" --list comment_lint_allow "$repo" 2>/dev/null)"
bash "$SUT" --list comment_posture "$repo" >/dev/null 2>&1
check '--list with a key that is no list is a usage error' '2' "$?"
check '--help prints the usage' '1' "$(bash "$SUT" --help | grep -c '^Usage: comment-settings.sh')"

installed="$(mktemp -d "$TMP/installed.XXXXXX")" || exit 2
cp "$SUT" "$HERE/../lib/yaml-subset.awk" "$HERE/../lib/resolve-convention-home.sh" "$installed/"
repo="$(repo_with $'comment_lint: block\n' -)" || exit 2
check 'an installed copy finds its lib beside itself' \
  "comment_lint${TAB}block${TAB}$TEAM" "$(bash "$installed/comment-settings.sh" "$repo" | grep "^comment_lint${TAB}")"

repo="$(repo_with $'comment_posture: necessary\ncomment_edit_scope: files\n' -)" || exit 2
check 'the team posture is read' "comment_posture${TAB}necessary${TAB}$TEAM" "$(lines_for "$repo" comment_posture)"
check 'the team edit scope is read' "comment_edit_scope${TAB}files${TAB}$TEAM" "$(lines_for "$repo" comment_edit_scope)"

repo="$(repo_with $'comment_posture: necessary\n' $'comment_posture: explanatory\n')" || exit 2
check 'the personal override beats the team file' \
  "comment_posture${TAB}explanatory${TAB}$PERSONAL" "$(lines_for "$repo" comment_posture)"

repo="$(repo_with $'comment_posture: necessary\n' $'comment_posture: strip\n')" || exit 2
check 'an invalid personal override is named and the team value stands' \
  "comment_posture${TAB}invalid${TAB}$PERSONAL: strip"$'\n'"comment_posture${TAB}necessary${TAB}$TEAM" \
  "$(lines_for "$repo" comment_posture)"

for legacy in strict balanced conservative aggressive; do
  repo="$(repo_with "comment_posture: $legacy"$'\n' -)" || exit 2
  check "the old posture $legacy is passed on for SKILL.md to map" \
    "comment_posture${TAB}${legacy}${TAB}$TEAM" "$(lines_for "$repo" comment_posture)"
done

repo="$(repo_with $'class_c_max_lines: 41\n' -)" || exit 2
check 'a line budget above 40 is invalid' \
  "class_c_max_lines${TAB}invalid${TAB}$TEAM: 41"$'\n'"class_c_max_lines${TAB}unset${TAB}no valid value in $EVERY" \
  "$(lines_for "$repo" class_c_max_lines)"

repo="$(repo_with $'class_c_max_lines: 3\nencode_constraints_unattended: true\n' -)" || exit 2
check 'a line budget of 3 is read' "class_c_max_lines${TAB}3${TAB}$TEAM" "$(lines_for "$repo" class_c_max_lines)"
check 'the encode pre-approval is read' \
  "encode_constraints_unattended${TAB}true${TAB}$TEAM" "$(lines_for "$repo" encode_constraints_unattended)"

repo="$(repo_with $'comment_posture: none\ncomment_posture: necessary\n' -)" || exit 2
check 'a key set twice is invalid' \
  "comment_posture${TAB}invalid${TAB}$TEAM: set 2 times"$'\n'"comment_posture${TAB}unset${TAB}no valid value in $EVERY" \
  "$(lines_for "$repo" comment_posture)"

repo="$(repo_with $'comment_keep_list: default\n' -)" || exit 2
check 'the shipped keep list is selectable' \
  "comment_keep_list${TAB}default${TAB}$TEAM" "$(lines_for "$repo" comment_keep_list)"

repo="$(repo_with - $'comment_keep_list: docs/comment-keeps.md\n')" || exit 2
check 'a keep-list path naming no file is invalid' \
  "comment_keep_list${TAB}invalid${TAB}$PERSONAL: docs/comment-keeps.md"$'\n'"comment_keep_list${TAB}unset${TAB}no valid value in $EVERY" \
  "$(lines_for "$repo" comment_keep_list)"
printf -- '- a comment naming the vendor limit it works within\n' >"$repo/docs/comment-keeps.md"
check 'a keep-list path naming a repository file is read' \
  "comment_keep_list${TAB}docs/comment-keeps.md${TAB}$PERSONAL" "$(lines_for "$repo" comment_keep_list)"

for escape in /etc/passwd ../outside.md docs/../../outside.md; do
  repo="$(repo_with "comment_keep_list: $escape"$'\n' -)" || exit 2
  printf 'x\n' >"$repo/../outside.md"
  check "the keep-list path $escape outside the repository is invalid" \
    "comment_keep_list${TAB}invalid${TAB}$TEAM: $escape"$'\n'"comment_keep_list${TAB}unset${TAB}no valid value in $EVERY" \
    "$(lines_for "$repo" comment_keep_list)"
done

repo="$(repo_with $'comment_keep_list: docs/keeps.md\n' -)" || exit 2
printf 'x\n' >"$TMP/outside.md"
ln -s "$TMP/outside.md" "$repo/docs/keeps.md"
check 'a keep-list path that is a symlink is invalid' \
  "comment_keep_list${TAB}invalid${TAB}$TEAM: docs/keeps.md"$'\n'"comment_keep_list${TAB}unset${TAB}no valid value in $EVERY" \
  "$(lines_for "$repo" comment_keep_list)"

repo="$(repo_with $'comment_keep_list: linked/keeps.md\n' -)" || exit 2
mkdir -p "$TMP/outside-dir"
printf 'x\n' >"$TMP/outside-dir/keeps.md"
ln -s "$TMP/outside-dir" "$repo/linked"
check 'a keep-list path through a symlinked directory is invalid' \
  "comment_keep_list${TAB}invalid${TAB}$TEAM: linked/keeps.md"$'\n'"comment_keep_list${TAB}unset${TAB}no valid value in $EVERY" \
  "$(lines_for "$repo" comment_keep_list)"

keep_list_in() { (cd "$1" && bash "$SUT" --keep-list "$2" 2>/dev/null); }
repo="$(repo_with - -)" || exit 2
printf -- '- a unit annotation\n' >"$repo/docs/comment-keeps.md"
check 'a userConfig keep-list path naming a repository file is read' \
  "comment_keep_list${TAB}docs/comment-keeps.md${TAB}userConfig" "$(keep_list_in "$repo/docs" docs/comment-keeps.md)"
check 'a userConfig keep-list path outside the repository is invalid' \
  "comment_keep_list${TAB}invalid${TAB}userConfig: ../outside.md" "$(keep_list_in "$repo" ../outside.md)"
ln -s "$TMP/outside.md" "$repo/docs/linked.md"
check 'a userConfig keep-list path that is a symlink is invalid' \
  "comment_keep_list${TAB}invalid${TAB}userConfig: docs/linked.md" "$(keep_list_in "$repo" docs/linked.md)"
outside="$(mktemp -d "$TMP/plain.XXXXXX")" || exit 2
check 'a userConfig keep-list check outside a git working tree is invalid' \
  "comment_keep_list${TAB}invalid${TAB}userConfig: docs/comment-keeps.md (not in a git working tree)" \
  "$(keep_list_in "$outside" docs/comment-keeps.md)"
bash "$SUT" --keep-list >/dev/null 2>&1
check '--keep-list without a value is a usage error' '2' "$?"

policy_repo() {
  local d
  d="$(repo_with "$1" "$2")" || exit 2
  [[ "$3" != - ]] && printf '%s' "$3" >"$d/$POLICY"
  [[ "$4" != - ]] && printf '%s' "$4" >"$d/$POLICY_PERSONAL"
  printf '%s\n' "$d"
}

stderr_for() { { bash "$SUT" "$@" >/dev/null; } 2>&1; }

repo="$(policy_repo - - $'comment_posture: none\ncomment_lint: block\ncomment_lint_allow:\n  - "^new"\nclass_c_max_lines: 5\ncomment_keep_list: default\n' $'comment_posture: explanatory\n')" || exit 2
check 'comment-policy.yaml alone supplies the lint level' \
  "comment_lint${TAB}block${TAB}$POLICY" "$(lines_for "$repo" comment_lint)"
check 'comment-policy.yaml alone supplies the allow list' '^new' "$(bash "$SUT" --list comment_lint_allow "$repo")"
check 'comment-policy.yaml alone supplies the line budget' \
  "class_c_max_lines${TAB}5${TAB}$POLICY" "$(lines_for "$repo" class_c_max_lines)"
check 'comment-policy.yaml alone supplies the keep list' \
  "comment_keep_list${TAB}default${TAB}$POLICY" "$(lines_for "$repo" comment_keep_list)"
check 'comment-policy.local.yaml supplies the personal posture' \
  "comment_posture${TAB}explanatory${TAB}$POLICY_PERSONAL" "$(lines_for "$repo" comment_posture)"
check 'comment-policy files alone print no warning' '' "$(stderr_for "$repo")"

repo="$(policy_repo $'comment_posture: necessary\ncomment_lint_allow:\n  - "^old"\nclass_c_max_lines: 3\n' $'comment_posture: none\n' $'comment_lint: block\n' -)" || exit 2
check 'a key comment-policy.yaml sets is read from it beside a fallback key' \
  "comment_lint${TAB}block${TAB}$POLICY" "$(lines_for "$repo" comment_lint)"
check 'a line budget comment-policy.yaml lacks falls back to code-tidying.yaml' \
  "class_c_max_lines${TAB}3${TAB}$TEAM" "$(lines_for "$repo" class_c_max_lines)"
check 'an allow list comment-policy.yaml lacks falls back to code-tidying.yaml' '^old' "$(bash "$SUT" --list comment_lint_allow "$repo")"
check 'a personal posture comment-policy.local.yaml lacks falls back to code-tidying.local.yaml' \
  "comment_posture${TAB}none${TAB}$PERSONAL" "$(lines_for "$repo" comment_posture)"

repo="$(policy_repo - - $'# lead\n\n  comment_lint: block\n  comment_lint_allow:\n    - "^new"\n' -)" || exit 2
check 'an indented root mapping in comment-policy.yaml is read' \
  "comment_lint${TAB}block${TAB}$POLICY" "$(lines_for "$repo" comment_lint)"
check 'an indented root list in comment-policy.yaml is read' '^new' "$(bash "$SUT" --list comment_lint_allow "$repo")"

repo="$(policy_repo $'comment_lint: report\n' - $'nested:\n  comment_lint: block\n' -)" || exit 2
check 'a nested key in comment-policy.yaml is not a root key' \
  "comment_lint${TAB}report${TAB}$TEAM" "$(lines_for "$repo" comment_lint)"

repo="$(policy_repo $'comment_posture: necessary\n' - $'comment_lint: report\n' -)" || exit 2
check 'the team posture falls back to code-tidying.yaml' \
  "comment_posture${TAB}necessary${TAB}$TEAM" "$(lines_for "$repo" comment_posture)"

repo="$(policy_repo $'comment_posture: explanatory\ncomment_lint: report\ncomment_lint_allow:\n  - "^old"\nclass_c_max_lines: 3\n' $'comment_posture: necessary\n' $'comment_posture: none\ncomment_lint: block\ncomment_lint_allow:\n  - "^new"\nclass_c_max_lines: 9\n' $'comment_posture: auto\n')" || exit 2
check 'comment-policy.local.yaml beats code-tidying.local.yaml' \
  "comment_posture${TAB}auto${TAB}$POLICY_PERSONAL" "$(lines_for "$repo" comment_posture)"
check 'comment-policy.yaml beats code-tidying.yaml for the lint level' \
  "comment_lint${TAB}block${TAB}$POLICY" "$(lines_for "$repo" comment_lint)"
check 'comment-policy.yaml beats code-tidying.yaml for the allow list' '^new' "$(bash "$SUT" --list comment_lint_allow "$repo")"
check 'comment-policy.yaml beats code-tidying.yaml for the line budget' \
  "class_c_max_lines${TAB}9${TAB}$POLICY" "$(lines_for "$repo" class_c_max_lines)"

repo="$(policy_repo - $'comment_posture: explanatory\n' $'comment_posture: necessary\n' -)" || exit 2
check 'a personal posture in code-tidying.local.yaml beats a team posture in comment-policy.yaml' \
  "comment_posture${TAB}explanatory${TAB}$PERSONAL" "$(lines_for "$repo" comment_posture)"

repo="$(policy_repo $'comment_posture: necessary\n' - $'comment_posture: strip\n' -)" || exit 2
check 'an invalid comment-policy.yaml value is named and does not fall back' \
  "comment_posture${TAB}invalid${TAB}$POLICY: strip"$'\n'"comment_posture${TAB}unset${TAB}no valid value in $EVERY" \
  "$(lines_for "$repo" comment_posture)"

repo="$(policy_repo - $'comment_lint: off\ncomment_adr_dir: docs/mine\ncomment_lint_allow:\n  - "^personal"\n' $'comment_lint: report\n' $'comment_lint: off\ncomment_adr_dir: docs/mine\ncomment_lint_allow:\n  - "^personal"\n')" || exit 2
check 'comment-policy.local.yaml cannot change the lint level' \
  "comment_lint${TAB}report${TAB}$POLICY" "$(lines_for "$repo" comment_lint)"
check 'no personal file supplies the ADR folder' \
  "comment_adr_dir${TAB}unset${TAB}no valid value in $TEAM_ONLY" "$(lines_for "$repo" comment_adr_dir)"
check 'no personal file supplies the allow list' '' "$(bash "$SUT" --list comment_lint_allow "$repo")"

repo="$(policy_repo $'comment_edit_scope: files\n' $'comment_edit_scope: diff\n' $'comment_edit_scope: diff\n' $'comment_edit_scope: files\n')" || exit 2
check 'the edit scope is read from code-tidying files only' \
  "comment_edit_scope${TAB}diff${TAB}$PERSONAL" "$(lines_for "$repo" comment_edit_scope)"
repo="$(policy_repo $'comment_edit_scope: files\n' - $'comment_edit_scope: diff\n' -)" || exit 2
check 'the edit scope in comment-policy.yaml is not read' \
  "comment_edit_scope${TAB}files${TAB}$TEAM" "$(lines_for "$repo" comment_edit_scope)"

repo="$(policy_repo $'comment_posture: necessary\ncomment_lint: block\ncomment_edit_scope: files\n' $'class_c_max_lines: 4\ncomment_edit_scope: diff\n' $'comment_lint: block\n' -)" || exit 2
check 'each code-tidying file that sets a policy key is named on stderr, read or shadowed' \
  "comment-settings: $TEAM sets comment_posture, comment_lint; move them to $POLICY"$'\n'"comment-settings: $PERSONAL sets class_c_max_lines; move them to $POLICY_PERSONAL" \
  "$(stderr_for "$repo")"
check 'the warning leaves the key lines unchanged' '8' "$(bash "$SUT" "$repo" 2>/dev/null | wc -l | tr -d ' ')"
check 'a list read prints no warning' '' "$(stderr_for --list comment_lint_allow "$repo")"
repo="$(policy_repo $'comment_edit_scope: files\n' - $'comment_lint: block\n' -)" || exit 2
check 'a code-tidying file with no policy key prints no warning' '' "$(stderr_for "$repo")"
repo="$(policy_repo - $'comment_lint: off\ncomment_lint_exclude:\n  - "vendor/**"\nclass_c_max_lines: 4\n' $'comment_lint: report\n' -)" || exit 2
check 'a team-only key in code-tidying.local.yaml is named to delete, not to move' \
  "comment-settings: $PERSONAL sets class_c_max_lines; move them to $POLICY_PERSONAL"$'\n'"comment-settings: $PERSONAL sets comment_lint, comment_lint_exclude, read from the team layer only; delete them" \
  "$(stderr_for "$repo")"
check 'the lint level a personal file sets is not read' \
  "comment_lint${TAB}report${TAB}$POLICY" "$(lines_for "$repo" comment_lint)"

check '--files names the opt-in file and the policy layer files in read order' \
  $'source-control.yaml\ncomment-policy.org.yaml\ncomment-policy.yaml\ncode-tidying.yaml\ncomment-policy.local.yaml\ncode-tidying.local.yaml' "$(bash "$SUT" --files)"
bash "$SUT" --files "$repo" >/dev/null 2>&1
check '--files with a directory is a usage error' '2' "$?"

org_repo() {
  local d
  d="$(policy_repo "$2" - "$3" -)" || exit 2
  [[ "$1" != - ]] && printf '%s' "$1" >"$d/$ORG"
  printf '%s\n' "$d"
}

repo="$(org_repo $'comment_posture: necessary\ncomment_lint: block\ncomment_lint_allow:\n  - "^org"\nclass_c_max_lines: 6\n' - -)" || exit 2
check 'the org file alone supplies the lint level' "comment_lint${TAB}block${TAB}$ORG" "$(lines_for "$repo" comment_lint)"
check 'the org file alone supplies the posture' "comment_posture${TAB}necessary${TAB}$ORG" "$(lines_for "$repo" comment_posture)"
check 'the org file alone supplies the line budget' "class_c_max_lines${TAB}6${TAB}$ORG" "$(lines_for "$repo" class_c_max_lines)"
check 'the org file alone supplies the allow list' '^org' "$(bash "$SUT" --list comment_lint_allow "$repo")"
check 'the org file alone prints no warning' '' "$(stderr_for "$repo")"

repo="$(org_repo $'comment_lint_allow:\n  - "^org"\n  - "^both"\ncomment_lint_exclude:\n  - "vendor/**"\n' - $'comment_lint_allow:\n  - "^both"\n  - "^team"\n')" || exit 2
check 'an allow list is the org items, then the team items, each once' \
  '^org'$'\n''^both'$'\n''^team' "$(bash "$SUT" --list comment_lint_allow "$repo")"
check 'an org list the team file lacks is read' 'vendor/**' "$(bash "$SUT" --list comment_lint_exclude "$repo")"
repo="$(org_repo $'comment_lint_allow:\n  - "^org"\n' $'comment_lint_allow:\n  - "^legacy"\n' -)" || exit 2
check 'the list union takes a team list from the code-tidying.yaml fallback' \
  '^org'$'\n''^legacy' "$(bash "$SUT" --list comment_lint_allow "$repo" 2>/dev/null)"
repo="$(org_repo $'comment_lint_allow:\n  - a\ncomment_lint_allow:\n  - b\n' - $'comment_lint_allow:\n  - "^team"\n')" || exit 2
check 'an org file that does not parse adds no list items' '^team' "$(bash "$SUT" --list comment_lint_allow "$repo" 2>/dev/null)"
check 'an org file that does not parse is named' \
  "comment-settings: $ORG does not parse; comment_lint_allow read as empty" "$(stderr_for --list comment_lint_allow "$repo")"

repo="$(org_repo $'comment_posture: explanatory\ncomment_lint: report\nclass_c_max_lines: 6\ncomment_adr_dir: docs/org\n' - $'comment_posture: none\ncomment_lint: block\nclass_c_max_lines: 2\ncomment_adr_dir: docs/team\n')" || exit 2
check 'a team file may tighten the org lint level' "comment_lint${TAB}block${TAB}$POLICY" "$(lines_for "$repo" comment_lint)"
check 'a team file may tighten the org posture' "comment_posture${TAB}none${TAB}$POLICY" "$(lines_for "$repo" comment_posture)"
check 'a team line budget beats the org one' "class_c_max_lines${TAB}2${TAB}$POLICY" "$(lines_for "$repo" class_c_max_lines)"
check 'a team ADR folder beats the org one' "comment_adr_dir${TAB}docs/team${TAB}$POLICY" "$(lines_for "$repo" comment_adr_dir)"
check 'a tightening team file prints no warning' '' "$(stderr_for "$repo")"

repo="$(org_repo $'comment_posture: necessary\ncomment_lint: block\n' - $'comment_posture: explanatory\ncomment_lint: off\n')" || exit 2
check 'a looser team lint level leaves the org value' "comment_lint${TAB}block${TAB}$ORG" "$(lines_for "$repo" comment_lint)"
check 'a looser team posture leaves the org value' "comment_posture${TAB}necessary${TAB}$ORG" "$(lines_for "$repo" comment_posture)"
check 'each looser team value is named on stderr' \
  "comment-settings: $POLICY sets comment_posture: explanatory, looser than necessary in $ORG; necessary stands"$'\n'"comment-settings: $POLICY sets comment_lint: off, looser than block in $ORG; block stands" \
  "$(stderr_for "$repo")"
repo="$(org_repo $'comment_lint: block\n' $'comment_lint: report\n' -)" || exit 2
check 'a looser lint level in the code-tidying.yaml fallback leaves the org value' \
  "comment_lint${TAB}block${TAB}$ORG" "$(lines_for "$repo" comment_lint)"
repo="$(org_repo $'comment_posture: none\n' - $'comment_posture: aggressive\n')" || exit 2
check 'a deprecated posture is ranked by the posture it reads as' \
  "comment_posture${TAB}none${TAB}$ORG" "$(lines_for "$repo" comment_posture)"
repo="$(org_repo $'comment_posture: necessary\n' - $'comment_posture: auto\n')" || exit 2
check 'a team posture as strict as the org one is read' "comment_posture${TAB}auto${TAB}$POLICY" "$(lines_for "$repo" comment_posture)"

repo="$(org_repo $'comment_posture: none\ncomment_lint: block\n' $'comment_lint: off\n' -)" || exit 2
printf 'comment_posture: explanatory\ncomment_lint: off\n' >"$repo/$POLICY_PERSONAL"
check 'a personal posture still beats the org posture' \
  "comment_posture${TAB}explanatory${TAB}$POLICY_PERSONAL" "$(lines_for "$repo" comment_posture)"
check 'no personal file changes the org lint level' "comment_lint${TAB}block${TAB}$ORG" "$(lines_for "$repo" comment_lint)"

repo="$(org_repo $'comment_lint: loud\n' - $'comment_lint: report\n')" || exit 2
check 'an invalid org value is named and the team value is read' \
  "comment_lint${TAB}invalid${TAB}$ORG: loud"$'\n'"comment_lint${TAB}report${TAB}$POLICY" "$(lines_for "$repo" comment_lint)"
repo="$(org_repo $'comment_edit_scope: diff\n' $'comment_edit_scope: files\n' -)" || exit 2
check 'the org file supplies no remover key' "comment_edit_scope${TAB}files${TAB}$TEAM" "$(lines_for "$repo" comment_edit_scope)"

repo="$(org_repo $'comment_lint_allow:\n  - "^org"\ncomment_lint_exclude:\n  - "org/**"\ncomment_lint_keep_opening:\n  - "o.sh"\n' - $'comment_lint: block\ncomment_lint_allow:\n  - "^team"\ncomment_lint_exclude:\n  - "vendor/**"\n')" || exit 2
check '--lint prints the key lines, then the exclude, keep-opening and allow items, each list line named by its key' \
  "$(bash "$SUT" "$repo")"$'\n'"comment_lint_exclude${TAB}org/**"$'\n'"comment_lint_exclude${TAB}vendor/**"$'\n'"comment_lint_keep_opening${TAB}o.sh"$'\n'"comment_lint_allow${TAB}^org"$'\n'"comment_lint_allow${TAB}^team" \
  "$(bash "$SUT" --lint "$repo")"
check '--lint reads the lint level from the team file' "comment_lint${TAB}block${TAB}$POLICY" "$(bash "$SUT" --lint "$repo" | grep "^comment_lint${TAB}")"
repo="$(org_repo $'comment_lint_allow:\n  - a\ncomment_lint_allow:\n  - b\n' $'comment_lint: report\n' $'comment_lint_allow:\n  - "^team"\n')" || exit 2
check '--lint names an org file that does not parse once per list, after the moved-key warning' \
  "comment-settings: $TEAM sets comment_lint; move them to $POLICY"$'\n'"comment-settings: $ORG does not parse; comment_lint_exclude read as empty"$'\n'"comment-settings: $ORG does not parse; comment_lint_keep_opening read as empty"$'\n'"comment-settings: $ORG does not parse; comment_lint_allow read as empty" \
  "$(stderr_for --lint "$repo")"
check '--lint outside a git working tree prints the unset key lines and no list line' \
  "$(bash "$SUT" "$outside")" "$(bash "$SUT" --lint "$outside")"

SHIPPED="components/comment-policy/comment-policy.org.yaml"
OPT_IN="docs/conventions/source-control.yaml"
STD="acme/rules:$SHIPPED"
ship() {
  mkdir -p "$1/${SHIPPED%/*}"
  printf '%s' "$2" >"$1/$SHIPPED"
}
opted_repo() {
  local d
  d="$(repo_with - -)" || exit 2
  printf '%s\n' "${1:-standards_repository: acme/rules}" >"$d/$OPT_IN"
  printf '%s\n' "$d"
}
SHIPPED_BODY=$'comment_posture: necessary\ncomment_lint: block\ncomment_lint_allow:\n  - "^std"\n'
CHECKOUT=.git/info/lefthook-remotes/rules-main
NONE="comment_lint${TAB}unset${TAB}no valid value in $TEAM_ONLY"

for line in 'standards_repository: acme/rules' "standards_repository: 'acme/rules'  # why" $'\xef\xbb\xbf"standards_repository" : "acme/rules"\r'; do
  repo="$(opted_repo "$line")" || exit 2
  ship "$repo/$CHECKOUT" "$SHIPPED_BODY"
  check "the checkout of the named repository supplies the org layer: $(printf '%q' "$line")" \
    "comment_lint${TAB}block${TAB}$STD" "$(lines_for "$repo" comment_lint)"
done
check 'the checkout supplies the posture' "comment_posture${TAB}necessary${TAB}$STD" "$(lines_for "$repo" comment_posture)"
check 'the checkout supplies the allow list' '^std' "$(bash "$SUT" --list comment_lint_allow "$repo")"
check 'a read of the checkout says nothing on stderr' '' "$(stderr_for --lint "$repo")"
printf 'comment_lint: off\ncomment_lint_allow:\n  - "^team"\n' >"$repo/$POLICY"
check 'a team file cannot loosen the checkout level' "comment_lint${TAB}block${TAB}$STD" "$(lines_for "$repo" comment_lint)"
check 'the checkout and team allow lists join' $'^std\n^team' "$(bash "$SUT" --list comment_lint_allow "$repo" 2>/dev/null)"
printf 'comment_lint: report\n' >"$repo/$ORG"
check 'an org file in the repository wins over the checkout' "comment_lint${TAB}report${TAB}$ORG" "$(lines_for "$repo" comment_lint)"

repo="$(opted_repo)" || exit 2
ship "$repo/$CHECKOUT" "$SHIPPED_BODY"
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m base
git -C "$repo" worktree add -q "$repo-wt"
mkdir -p "$repo-wt/docs/conventions"
cp "$repo/$OPT_IN" "$repo-wt/$OPT_IN"
check 'a linked worktree reads the checkout of its clone' "comment_lint${TAB}block${TAB}$STD" "$(lines_for "$repo-wt" comment_lint)"
ship "$TMP/std-env" $'comment_lint: report\n'
check 'STANDARDS_DIR wins over the lefthook checkout' "comment_lint${TAB}report${TAB}$STD" \
  "$(STANDARDS_DIR="$TMP/std-env" lines_for "$repo" comment_lint)"

for line in '# standards_repository: acme/rules' 'standards_repository: none' ' standards_repository: acme/rules' 'x: 1'; do
  repo="$(opted_repo "$line")" || exit 2
  ship "$repo/$CHECKOUT" "$SHIPPED_BODY"
  check "a repository that names no standards repository keeps its result: $line" "$NONE" "$(lines_for "$repo" comment_lint)"
done

repo="$(opted_repo)" || exit 2
for key in comment_lint comment_posture; do
  got="$(lines_for "$repo" "$key")"
  check "with no checkout $key is reported as invalid, then unset" \
    "$key${TAB}invalid${TAB}$STD: |$key${TAB}unset${TAB}no valid value in $STD, " \
    "$(head -n 1 <<<"$got" | cut -c "1-$((${#key} + ${#STD} + 11))")|$(tail -n 1 <<<"$got" | cut -c "1-$((${#key} + ${#STD} + 27))")"
  check "with no checkout the $key line gives the fix" '1' "$(grep -c 'lefthook install.*STANDARDS_DIR' <<<"$got")"
done
check 'with no checkout the settings still exit 0' '0' "$(
  bash "$SUT" "$repo" >/dev/null 2>&1
  echo $?
)"
check 'with no checkout the missing lists are named on stderr once' '1' \
  "$(stderr_for --lint "$repo" | grep -c "$STD.*its comment_lint_allow, comment_lint_exclude and comment_lint_keep_opening entries do not apply")"
printf 'comment_lint: report\n' >"$repo/$POLICY"
check 'with no checkout the team level still applies' "comment_lint${TAB}report${TAB}$POLICY" "$(lines_for "$repo" comment_lint | tail -n 1)"
rm -f "$repo/$POLICY"
mkdir -p "$repo/$CHECKOUT"
check 'a checkout that ships no comment policy leaves the level unset' \
  "comment_lint${TAB}unset${TAB}no valid value in $STD, $POLICY or $TEAM" "$(lines_for "$repo" comment_lint)"

bound_repo() {
  local d
  d="$(mktemp -d "$TMP/bound.XXXXXX")" || exit 2
  git -C "$d" init -q
  mkdir -p "$d/config/team"
  printf '<!-- BEGIN GENERATED: convention-home -->\n%s\n<!-- END GENERATED: convention-home -->\n' "$1" >"$d/AGENTS.md"
  printf 'comment_posture: necessary\ncomment_edit_scope: files\n' >"$d/config/team/code-tidying.yaml"
  printf 'comment_edit_scope: diff\n' >"$d/config/team/code-tidying.local.yaml"
  printf '%s\n' "$d"
}

repo="$(bound_repo "Team conventions live in \`config/team\`.")" || exit 2
check 'a bound home supplies the team layer' \
  "comment_posture${TAB}necessary${TAB}config/team/code-tidying.yaml" "$(lines_for "$repo" comment_posture)"
check 'a bound home supplies the personal override' \
  "comment_edit_scope${TAB}diff${TAB}config/team/code-tidying.local.yaml" "$(lines_for "$repo" comment_edit_scope)"

repo="$(bound_repo "Team conventions live in \`config/missing\`.")" || exit 2
check 'a broken pointer leaves the layers out' \
  "comment_posture${TAB}unset${TAB}the convention-home pointer is broken" "$(lines_for "$repo" comment_posture)"

repo="$(repo_with $'comment_posture: necessary\n' -)" || exit 2
printf '<!-- BEGIN GENERATED: convention-home -->\ndeclined\n<!-- END GENERATED: convention-home -->\n' >"$repo/AGENTS.md"
check 'a declined home reads docs/conventions' \
  "comment_posture${TAB}necessary${TAB}$TEAM" "$(lines_for "$repo" comment_posture)"

outside="$(mktemp -d "$TMP/plain.XXXXXX")" || exit 2
check 'outside a git working tree the layers do not apply' \
  "comment_posture${TAB}unset${TAB}not in a git working tree" "$(lines_for "$outside" comment_posture)"

if ((fails > 0)); then
  printf '%d check(s) failed\n' "$fails" >&2
  exit 1
fi
echo "all checks passed"
