#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG STANDARDS_DIR
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/resolve-convention-pattern.sh"
if SH="$(command -v dash)"; then
  echo "running the resolver under $SH"
else
  SH="sh"
  echo "note: dash is not on PATH, so the resolver runs under sh"
fi

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
CASE_NUM=0

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected: [$2], actual: [$3]"; fi
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected exit $2, got $3"; fi
}

CC_ERE='^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\(.+\))?!?: .+'

TEAM_YAML="docs/conventions/source-control.yaml"
WELL_KNOWN="docs/conventions/source-control/commit-convention.yml"

addfile() {
  local d="$1" path="$2" body="$3"
  mkdir -p "$d/$(dirname "$path")"
  printf '%s\n' "$body" >"$d/$path"
}
track() {
  git -C "$1" add -- "$2" 2>/dev/null || true
}
newrepo() {
  local d
  d="$(mktemp -d "$TEST_TMPDIR/repo.XXXXXX")" || exit 2
  git -C "$d" init -q 2>/dev/null || true
  if [[ -n "${1:-}" ]]; then
    addfile "$d" "$TEAM_YAML" "$1"
    track "$d" "$TEAM_YAML"
  fi
  printf '%s' "$d"
}
addyaml() {
  addfile "$1" "$TEAM_YAML" "$2"
  track "$1" "$TEAM_YAML"
}
addfolder() {
  addfile "$1" "$WELL_KNOWN" "$2"
  track "$1" "$WELL_KNOWN"
}
sp() { printf "subject_pattern: '%s'" "$1"; }
run() { "$SH" "$SCRIPT" "$1" "${2:-subject_pattern}"; }
layer() { "$SH" "$SCRIPT" --layer "$1" "${2:-subject_pattern}"; }
ERR="$TEST_TMPDIR/capture.err"
capture() {
  out="$("$1" "$2" "${3:-subject_pattern}" 2>"$ERR")"
  rc=$?
  STD="$rc|$out|$(<"$ERR")"
}
rejects() {
  run "$2" "${3:-subject_pattern}" >/dev/null 2>&1
  assert_exit "$1" 1 $?
}
rejects_pattern() {
  r="$(newrepo "$(sp "$2")")" || exit 2
  rejects "$1" "$r"
}
assert_err() {
  if grep -q "$2" "$ERR"; then pass "$1"; else fail "$1" "no match for [$2] in stderr: [$(<"$ERR")]"; fi
}

out="$("$SH" "$SCRIPT" --help)"
assert_exit "--help exits 0" 0 $?
assert_eq "--help prints usage, not the linter directive" "yes|no" \
  "$(grep -q '^Usage:' <<<"$out" && echo yes || echo no)|$(grep -q 'shellcheck' <<<"$out" && echo yes || echo no)"

r="$(newrepo 'subject_pattern: Conventional Commits')" || exit 2
assert_eq "CC keyword -> CC_ERE" "$CC_ERE" "$(run "$r")"
assert_eq "bash resolves it the same" "$CC_ERE" "$(bash "$SCRIPT" "$r" subject_pattern)"

r="$(newrepo $'# source-control configuration\n#\n# Read by the source-control Claude Code plugin and the guardrails gate.\n\nsubject_pattern: Conventional Commits')" || exit 2
assert_eq "comment header above the keys is inert" "$CC_ERE" "$(run "$r")"

r="$(newrepo "$(sp '^[A-Z]+-[0-9]+: .+')")" || exit 2
assert_eq "plain ERE unchanged" '^[A-Z]+-[0-9]+: .+' "$(run "$r")"

r="$(newrepo "$(sp '^(feat|fix): .+')")" || exit 2
assert_eq "ERE alternation unchanged" '^(feat|fix): .+' "$(run "$r")"

rejects_pattern "(?: non-capturing group -> exit 1" '^(?:feat|fix): .+'
rejects_pattern "\\d -> exit 1 (use [0-9])" '^[A-Z]+-\d+: .+'
rejects_pattern "\\w \\s -> exit 1" '^\w+\s: .+' # portability-ok: PCRE shorthand as fixture data

r="$(newrepo "$(sp '^(?=.{1,50}$)\w+: .+')")" || exit 2 # portability-ok: PCRE shorthand as fixture data
capture run "$r"
assert_exit "lookaround -> exit 1" 1 "$rc"
assert_eq "lookaround -> empty stdout" "" "$out"

rejects_pattern "\\b -> exit 1" '^\bfeat: .+' # portability-ok: PCRE word boundary as fixture data

rejects_pattern "backref -> exit 1" '^(\w+): \1' # portability-ok: PCRE shorthand as fixture data

rejects_pattern "\\D -> exit 1" '^\D+: .+'

rejects_pattern "\\A \\z -> exit 1" '\Afeat: .+\z'

rejects_pattern "\\t -> exit 1" '^\tJIRA-[0-9]+: .+'

rejects_pattern "escaped backslash -> exit 1" '^foo\\d: .+'

rejects_pattern "shorthand inside bracket -> exit 1" '^[\w-]+: .+' # portability-ok: PCRE shorthand as fixture data

r="$(newrepo "$(sp '^[: .+')")" || exit 2
capture run "$r"
assert_exit "uncompilable ERE -> exit 1" 1 "$rc"
assert_eq "uncompilable ERE -> empty stdout" "" "$out"

r="$(newrepo "")" || exit 2
capture run "$r"
assert_exit "no team file -> exit 1" 1 "$rc"
assert_eq "no team file -> empty (no CC fallback)" "" "$out"

r="$(newrepo 'trailer_policy: none')" || exit 2
rejects "key absent -> exit 1" "$r"

r="$(newrepo "$(sp '^ABC-[0-9]+: .+')"$'\npr_title_pattern: "Same as `subject_pattern`."')" || exit 2
assert_eq "pr deferral -> subject" '^ABC-[0-9]+: .+' "$(run "$r" pr_title_pattern)"

r="$(newrepo "$(sp '^X: .+')"$'\npr_title_pattern: \047^PR: .+\047')" || exit 2
assert_eq "pr explicit value" '^PR: .+' "$(run "$r" pr_title_pattern)"

r="$(newrepo "")" || exit 2
addfile "$r" ".claude/source-control.md" $'## convention_source\nconventions.yml\n\n## subject_pattern\n^MD-[0-9]+: .+\n\n## pr_title_pattern\n^MDPR: .+'
addfile "$r" "conventions.yml" "$(sp '^POINTED-[0-9]+: .+')"
track "$r" ".claude/source-control.md"
track "$r" "conventions.yml"
capture run "$r"
assert_eq "markdown: a tracked H2 and pointer are not enforced -> exit 1, silent" "1||" "$STD"
rejects "markdown: a tracked pr_title_pattern H2 is not enforced" "$r" pr_title_pattern

r="$(newrepo "")" || exit 2
addfolder "$r" $'# team commit convention\n'"$(sp '^SW2-[0-9]+: .+')"
assert_eq "folder form: quoted YAML subject" '^SW2-[0-9]+: .+' "$(run "$r")"
assert_eq "folder form: --layer names the folder form" "$WELL_KNOWN" "$(layer "$r")"

r="$(newrepo "")" || exit 2
addfolder "$r" $'subject_pattern: "^DQ-[0-9]+: .+"'
assert_eq "folder form: double-quoted value" '^DQ-[0-9]+: .+' "$(run "$r")"

r="$(newrepo "")" || exit 2
addfolder "$r" $'subject_pattern: ^plain: .+'
assert_eq "folder form: unquoted value" '^plain: .+' "$(run "$r")"

r="$(newrepo "")" || exit 2
addfolder "$r" $'subject_pattern: Conventional Commits'
assert_eq "folder form: CC keyword -> CC_ERE" "$CC_ERE" "$(run "$r")"

r="$(newrepo "")" || exit 2
addfolder "$r" "$(sp '^N-[0-9]+: .+')"$'\npr_title_pattern: Same as `subject_pattern`.'
assert_eq "folder form: pr deferral -> subject" '^N-[0-9]+: .+' "$(run "$r" pr_title_pattern)"

r="$(newrepo "")" || exit 2
addfolder "$r" "$(sp '^Y-[0-9]+: .+')"
rejects "folder form: omitted key -> exit 1" "$r" pr_title_pattern

r="$(newrepo "")" || exit 2
addfolder "$r" $'dialect: posix-ere\n'"$(sp '^D-[0-9]+: .+')"
assert_eq "folder form: dialect posix-ere ok" '^D-[0-9]+: .+' "$(run "$r")"

r="$(newrepo "")" || exit 2
addfolder "$r" $'dialect: pcre\n'"$(sp '^\d+: .+')"
capture run "$r"
assert_exit "folder form: dialect pcre -> exit 1" 1 "$rc"
assert_eq "folder form: dialect pcre -> empty stdout" "" "$out"

r="$(newrepo "")" || exit 2
addfolder "$r" $'# convention SSOT\n\n# see CONTRIBUTING.md\n'"$(sp '^C-[0-9]+: .+')"
assert_eq "folder form: comments/blanks inert" '^C-[0-9]+: .+' "$(run "$r")"

r="$(newrepo "")" || exit 2
addfolder "$r" $'dialect: posix-ere\r\nsubject_pattern: \047^CR-[0-9]+: .+\047\r\npr_title_pattern: Same as `subject_pattern`.\r'
assert_eq "folder form: CRLF subject" '^CR-[0-9]+: .+' "$(run "$r")"
assert_eq "folder form: CRLF pr deferral -> subject" '^CR-[0-9]+: .+' "$(run "$r" pr_title_pattern)"
r="$(newrepo "")" || exit 2
addfolder "$r" $'subject_pattern: \047\047\r'
rejects "folder form: CRLF empty key -> exit 1" "$r"

r="$(newrepo "")" || exit 2
addfolder "$r" $'  subject_pattern: \047^indented: .+\047\nsubject_pattern: \047^first: .+\047\nsubject_pattern: \047^second: .+\047'
assert_eq "folder form: first key line wins, indented ignored" '^first: .+' "$(run "$r")"
r="$(newrepo "")" || exit 2
addfolder "$r" $'subject_pattern:\nsubject_pattern: \047^later: .+\047'
rejects "folder form: empty first key line fails closed despite a later value" "$r"

r="$(newrepo "")" || exit 2
mkdir -p "$r/$(dirname "$WELL_KNOWN")"
printf '%s' "subject_pattern: '^NONL: .+'" >"$r/$WELL_KNOWN"
track "$r" "$WELL_KNOWN"
assert_eq "folder form: final line without newline" '^NONL: .+' "$(run "$r")"

r="$(newrepo "")" || exit 2
addfolder "$r" "$(sp '^U-[0-9]+: .+')"
chmod 000 "$r/$WELL_KNOWN"
if [[ -r "$r/$WELL_KNOWN" ]]; then
  echo "SKIP: unreadable folder-form case (the file stays readable to this user)"
else
  err="$(run "$r" 2>&1 >/dev/null)"
  rc=$?
  assert_exit "folder form: unreadable file -> exit 1" 1 "$rc"
  assert_eq "folder form: unreadable file -> stderr diagnostic" "yes" \
    "$([[ "$err" == *"cannot read $WELL_KNOWN"* ]] && echo yes || echo no)"
fi
chmod 644 "$r/$WELL_KNOWN"

r="$(newrepo "")" || exit 2
addfolder "$r" $'subject_pattern: \047\047'
capture run "$r"
assert_exit "folder form: empty quoted key -> exit 1" 1 "$rc"
assert_eq "folder form: empty quoted key -> empty stdout" "" "$out"
r="$(newrepo "")" || exit 2
addfolder "$r" $'subject_pattern:'
rejects "folder form: bare empty key -> exit 1" "$r"

r="$(newrepo "")" || exit 2
addfile "$r" "$WELL_KNOWN" "$(sp '^untracked: .+')"
capture run "$r"
assert_eq "folder form: an untracked file -> exit 1, silent" "1||" "$STD"

outside="$TEST_TMPDIR/outside.yml"
printf '%s\n' "subject_pattern: '^outside: .+'" >"$outside"
r="$(newrepo "")" || exit 2
mkdir -p "$r/$(dirname "$WELL_KNOWN")"
ln -s "$outside" "$r/$WELL_KNOWN" 2>/dev/null
if [[ -L "$r/$WELL_KNOWN" ]]; then
  track "$r" "$WELL_KNOWN"
  rejects "folder form: symlinked file rejected" "$r"
  mkdir -p "$TEST_TMPDIR/outdir"
  printf '%s\n' "subject_pattern: '^outdir: .+'" >"$TEST_TMPDIR/outdir/commit-convention.yml"
  r="$(newrepo "")" || exit 2
  addfolder "$r" "$(sp '^indir: .+')"
  rm -rf "${r:?}/$(dirname "$WELL_KNOWN")"
  ln -s "$TEST_TMPDIR/outdir" "$r/$(dirname "$WELL_KNOWN")" 2>/dev/null
  if [[ -L "$r/$(dirname "$WELL_KNOWN")" ]]; then
    err="$(run "$r" 2>&1 >/dev/null)"
    rc=$?
    assert_exit "folder form: symlinked dir segment rejected" 1 "$rc"
    assert_eq "folder form: symlinked dir segment -> the escape diagnostic" yes \
      "$([[ "$err" == *"resolves outside the repository root"* ]] && echo yes || echo no)"
  fi
else
  echo "SKIP: symlink cases (ln -s unavailable on this filesystem)"
fi

r="$(newrepo "")" || exit 2
addfolder "$r" "$(sp '^old-folder: .+')"
addyaml "$r" $'pr_open_state: ready\n'"$(sp '^yaml-wins: .+')"
assert_eq "team yaml: wins over the folder form" '^yaml-wins: .+' "$(run "$r")"
assert_eq "team yaml: bash resolves it the same" '^yaml-wins: .+' "$(bash "$SCRIPT" "$r" subject_pattern)"
assert_eq "team yaml: --layer names the team yaml" "$TEAM_YAML" "$(layer "$r")"

r="$(newrepo "")" || exit 2
addfolder "$r" "$(sp '^folder: .+')"
addyaml "$r" $'pr_open_state: ready'
assert_eq "team yaml lacks the key: the folder form supplies it" '^folder: .+' "$(run "$r")"
assert_eq "team yaml lacks the key: --layer names the folder form" "$WELL_KNOWN" "$(layer "$r")"

r="$(newrepo "")" || exit 2
addfolder "$r" $'pr_title_pattern: \047^PR: .+\047'
addyaml "$r" $'pr_open_state: ready'
capture layer "$r"
assert_eq "team yaml and folder form lack the key: exit 1, no layer" "1|" "$rc|$out"

r="$(newrepo "")" || exit 2
addfolder "$r" "$(sp '^tracked-folder: .+')"
addfile "$r" "$TEAM_YAML" "$(sp '^untracked-yaml: .+')"
assert_eq "team yaml: an untracked file is ignored" '^tracked-folder: .+' "$(run "$r")"

r="$(newrepo $'subject_pattern: Conventional Commits\npr_title_pattern: "Same as `subject_pattern`."')" || exit 2
assert_eq "team yaml: CC keyword -> CC_ERE" "$CC_ERE" "$(run "$r")"
assert_eq "team yaml: pr deferral -> subject" "$CC_ERE" "$(run "$r" pr_title_pattern)"
assert_eq "team yaml: --layer for a deferral names the file holding pr_title_pattern" "$TEAM_YAML" \
  "$(layer "$r" pr_title_pattern)"

r="$(newrepo $'pr_title_pattern: "Same as `subject_pattern`."')" || exit 2
addfolder "$r" "$(sp '^FS-[0-9]+: .+')"
assert_eq "team yaml: a deferral reads the folder-form subject_pattern the yaml lacks" '^FS-[0-9]+: .+' \
  "$(run "$r" pr_title_pattern)"

r="$(newrepo "$(sp '^YS-[0-9]+: .+')")" || exit 2
addfolder "$r" $'pr_title_pattern: Same as `subject_pattern`.'
assert_eq "folder-form deferral: the effective subject_pattern comes from the yaml" '^YS-[0-9]+: .+' \
  "$(run "$r" pr_title_pattern)"

r="$(newrepo "$(sp '^Y-[0-9]+: .+')")" || exit 2
addfolder "$r" $'dialect: pcre\npr_title_pattern: \047^P: .+\047'
assert_eq "team yaml: a broken folder form does not disable a key the yaml carries" '^Y-[0-9]+: .+' "$(run "$r")"
rejects "team yaml lacks the key: the broken folder form still fails closed" "$r" pr_title_pattern

r="$(newrepo $'subject_pattern: \047^unclosed: .+')" || exit 2
addfolder "$r" "$(sp '^stale: .+')"
capture run "$r"
assert_exit "team yaml: an unparsable file -> exit 1" 1 "$rc"
assert_eq "team yaml: an unparsable file -> empty stdout (no folder-form fallback)" "" "$out"
assert_err "team yaml: the parse diagnostic names the file" 'source-control.yaml does not parse (line 1'
r="$(newrepo "$(sp '^a: .+')"$'\n'"$(sp '^b: .+')")" || exit 2
rejects "team yaml: a duplicate key -> exit 1" "$r"

r="$(newrepo $'subject_pattern: \047\047')" || exit 2
addfolder "$r" "$(sp '^stale: .+')"
capture run "$r"
assert_exit "team yaml: empty quoted key -> exit 1" 1 "$rc"
assert_eq "team yaml: empty quoted key -> empty stdout (no folder-form fallback)" "" "$out"
r="$(newrepo $'pr_open_state: ready\nsubject_pattern:\n')" || exit 2
addfolder "$r" "$(sp '^stale: .+')"
rejects "team yaml: bare empty key -> exit 1" "$r"
r="$(newrepo $'pr_title_pattern: "Same as `subject_pattern`."\nsubject_pattern: \047\047')" || exit 2
addfolder "$r" "$(sp '^stale: .+')"
rejects "team yaml: an empty subject_pattern behind a deferral -> exit 1" "$r" pr_title_pattern
r="$(newrepo $'subject_pattern: [\047^a: .+\047, \047^b: .+\047]')" || exit 2
addfolder "$r" "$(sp '^stale: .+')"
capture run "$r"
assert_exit "team yaml: a list where one value belongs -> exit 1" 1 "$rc"
assert_eq "team yaml: a list where one value belongs -> empty stdout (no folder-form fallback)" "" "$out"
r="$(newrepo $'pr_open_state: ready\n"subject_pattern":')" || exit 2
addfolder "$r" "$(sp '^stale: .+')"
rejects "team yaml: a quoted bare key -> exit 1" "$r"

r="$(newrepo $'dialect: pcre\n'"$(sp '^D-[0-9]+: .+')")" || exit 2
capture run "$r"
assert_exit "team yaml: dialect pcre -> exit 1" 1 "$rc"
assert_eq "team yaml: dialect pcre -> empty stdout" "" "$out"
r="$(newrepo $'dialect: posix-ere\n'"$(sp '^D-[0-9]+: .+')")" || exit 2
assert_eq "team yaml: dialect posix-ere resolves" '^D-[0-9]+: .+' "$(run "$r")"

mkdir -p "$TEST_TMPDIR/lone"
cp "$SCRIPT" "$TEST_TMPDIR/lone/resolve-convention-pattern.sh"
r="$(newrepo "$(sp '^X-[0-9]+: .+')")" || exit 2
out="$("$SH" "$TEST_TMPDIR/lone/resolve-convention-pattern.sh" "$r" subject_pattern 2>"$TEST_TMPDIR/lone.err")"
rc=$?
assert_exit "team yaml: no parser beside the resolver -> exit 1" 1 "$rc"
assert_eq "team yaml: no parser beside the resolver -> a diagnostic, not silence" yes \
  "$(grep -q 'yaml-subset.awk' "$TEST_TMPDIR/lone.err" && echo yes || echo no)"

printf '%s\n' "subject_pattern: '^outside-yaml: .+'" >"$TEST_TMPDIR/outside-team.yaml"
r="$(newrepo "")" || exit 2
mkdir -p "$r/docs/conventions"
ln -s "$TEST_TMPDIR/outside-team.yaml" "$r/$TEAM_YAML" 2>/dev/null
if [[ -L "$r/$TEAM_YAML" ]]; then
  track "$r" "$TEAM_YAML"
  capture run "$r"
  assert_exit "team yaml: a symlinked file -> exit 1" 1 "$rc"
  assert_eq "team yaml: a symlinked file -> empty stdout" "" "$out"
else
  echo "SKIP: symlinked team yaml (ln -s unavailable on this filesystem)"
fi

PERSONAL="docs/conventions/source-control.local.yaml"
addpersonal() {
  local d="$1" how="${3:-gitignore}"
  git -C "$d" config core.excludesFile "$TEST_TMPDIR/no-global-excludes"
  addfile "$d" "$PERSONAL" "$2"
  case "$how" in
    gitignore) printf '%s\n' 'docs/conventions/**/*.local.*' >>"$d/.gitignore" ;;
    exclude)
      mkdir -p "$d/.git/info"
      printf '%s\n' "/$PERSONAL" >>"$d/.git/info/exclude"
      ;;
    *) ;;
  esac
}
P_BODY="$(sp '^PERSONAL-[0-9]+: .+')"

r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
assert_eq "personal: used when the team sets none" '^PERSONAL-[0-9]+: .+' "$(run "$r")"
assert_eq "personal: bash resolves it the same" '^PERSONAL-[0-9]+: .+' "$(bash "$SCRIPT" "$r" subject_pattern)"
assert_eq "personal: --layer names the personal file" "$PERSONAL" "$(layer "$r")"
r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY" exclude
assert_eq "personal: an entry in .git/info/exclude counts as ignored" '^PERSONAL-[0-9]+: .+' "$(run "$r")"
r="$(newrepo 'pr_open_state: ready')" || exit 2
addpersonal "$r" "$P_BODY"
assert_eq "personal: used when the team yaml carries other keys only" '^PERSONAL-[0-9]+: .+' "$(run "$r")"
r="$(newrepo "")" || exit 2
addpersonal "$r" $'subject_pattern: Conventional Commits'
assert_eq "personal: the CC keyword expands" "$CC_ERE" "$(run "$r")"

r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
addyaml "$r" "$(sp '^TEAM-[0-9]+: .+')"
assert_eq "personal: the team yaml pattern wins over the personal one" '^TEAM-[0-9]+: .+' "$(run "$r")"
assert_eq "personal: --layer names the team yaml when both exist" "$TEAM_YAML" "$(layer "$r")"
r="$(newrepo "")" || exit 2
addfolder "$r" "$(sp '^FOLDER-[0-9]+: .+')"
addpersonal "$r" "$P_BODY"
assert_eq "personal: a folder-form team pattern wins over the personal one" '^FOLDER-[0-9]+: .+' "$(run "$r")"
r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
addyaml "$r" "$(sp '^(?:feat|fix): .+')"
capture run "$r"
assert_exit "personal: a non-ERE team pattern -> exit 1, the personal one not used" 1 "$rc"
assert_eq "personal: a non-ERE team pattern -> empty stdout" "" "$out"
r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
addyaml "$r" $'subject_pattern: \047\047'
capture run "$r"
assert_exit "personal: an empty team key -> exit 1, the personal one not used" 1 "$rc"
assert_eq "personal: an empty team key -> empty stdout" "" "$out"
r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
addfolder "$r" $'subject_pattern: \047\047'
capture run "$r"
assert_eq "personal: an empty folder-form key -> exit 1, the personal one not used" "1|" "$rc|$out"

r="$(newrepo "")" || exit 2
capture run "$r"
assert_exit "personal: neither team nor personal -> exit 1" 1 "$rc"
assert_eq "personal: neither team nor personal -> empty stdout and stderr" "|" "$out|$(<"$ERR")"
r="$(newrepo "")" || exit 2
addpersonal "$r" $'pr_open_state: ready'
capture run "$r"
assert_eq "personal: a personal file with no subject_pattern -> exit 1, silent" "1||" "$STD"

r="$(newrepo "")" || exit 2
addpersonal "$r" "$(sp '^P-[0-9]+: .+')"$'\npr_title_pattern: \047^P-[0-9]+: .+\047'
rejects "personal: pr_title_pattern is not read from the personal file" "$r" pr_title_pattern
addyaml "$r" $'pr_title_pattern: "Same as `subject_pattern`."'
rejects "personal: a team deferral does not reach the personal subject_pattern" "$r" pr_title_pattern

r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY" none
capture run "$r"
assert_exit "personal: not ignored -> exit 1" 1 "$rc"
assert_eq "personal: not ignored -> empty stdout" "" "$out"
assert_err "personal: not ignored -> the diagnostic says why" 'source-control.local.yaml is not ignored by git'
r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
git -C "$r" add -f -- "$PERSONAL"
capture run "$r"
assert_exit "personal: a tracked personal file -> exit 1 though .gitignore matches it" 1 "$rc"
assert_eq "personal: a tracked personal file -> empty stdout" "" "$out"

r="$(newrepo "")" || exit 2
addpersonal "$r" $'subject_pattern: \047^unclosed: .+'
capture run "$r"
assert_exit "personal: an unparsable file -> exit 1" 1 "$rc"
assert_err "personal: the parse diagnostic names the personal file" 'source-control.local.yaml does not parse'
r="$(newrepo "")" || exit 2
addpersonal "$r" $'subject_pattern: \047\047'
capture run "$r"
assert_exit "personal: an empty key -> exit 1" 1 "$rc"
assert_err "personal: the empty-key diagnostic names the personal file" "source-control.local.yaml carries 'subject_pattern'"
r="$(newrepo "")" || exit 2
addpersonal "$r" $'subject_pattern: [\047^a: .+\047, \047^b: .+\047]'
capture run "$r"
assert_eq "personal: a list where one value belongs -> exit 1, empty stdout" "1|" "$rc|$out"
r="$(newrepo "")" || exit 2
addpersonal "$r" $'dialect: pcre\n'"$(sp '^P-[0-9]+: .+')"
rejects "personal: dialect pcre -> exit 1" "$r"
r="$(newrepo "")" || exit 2
addpersonal "$r" "$(sp '^(?:feat|fix): .+')"
rejects "personal: a non-ERE personal pattern -> exit 1" "$r"
printf '%s\n' "subject_pattern: '^outside-personal: .+'" >"$TEST_TMPDIR/outside-personal.yaml"
r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
rm -f "$r/$PERSONAL"
ln -s "$TEST_TMPDIR/outside-personal.yaml" "$r/$PERSONAL" 2>/dev/null
if [[ -L "$r/$PERSONAL" ]]; then
  capture run "$r"
  assert_exit "personal: a symlinked file -> exit 1" 1 "$rc"
  assert_eq "personal: a symlinked file -> empty stdout" "" "$out"
  assert_err "personal: a symlinked file -> the symlink diagnostic" "the personal file '$PERSONAL' is a symlink"
else
  echo "SKIP: symlinked personal file (ln -s unavailable on this filesystem)"
fi

newworktree() {
  local main="$1" wt
  wt="$(mktemp -d "$TEST_TMPDIR/wt.XXXXXX")" || exit 2
  rmdir "$wt"
  git -C "$main" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init 2>/dev/null || true
  git -C "$main" worktree add -q "$wt" 2>/dev/null || true
  printf '%s' "$wt"
}
wt_made() { [[ -f "$1/.git" ]] && echo yes || echo no; }
r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
wt="$(newworktree "$r")" || exit 2
assert_eq "worktree: the fixture worktree was created" yes "$(wt_made "$wt")"
assert_eq "worktree: the main checkout's personal file is used" '^PERSONAL-[0-9]+: .+' "$(run "$wt")"
assert_eq "worktree: --layer names the main checkout's personal file" "$(cd "$r" && pwd -P)/$PERSONAL" "$(layer "$wt")"
addfile "$wt" "$PERSONAL" "$(sp '^WORKTREE-[0-9]+: .+')"
mkdir -p "$r/.git/info"
printf '%s\n' "/$PERSONAL" >>"$r/.git/info/exclude"
assert_eq "worktree: its own personal file wins over the main checkout's" '^WORKTREE-[0-9]+: .+' "$(run "$wt")"
assert_eq "worktree: --layer names its own personal file" "$PERSONAL" "$(layer "$wt")"
r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY" none
wt="$(newworktree "$r")" || exit 2
assert_eq "worktree: the not-ignored fixture worktree was created" yes "$(wt_made "$wt")"
capture run "$wt"
assert_eq "worktree: a main-checkout personal file git does not ignore -> exit 1, empty stdout" "1|" "$rc|$out"
assert_err "worktree: the not-ignored diagnostic names the main checkout's file" "$(cd "$r" && pwd -P)/$PERSONAL is not ignored by git"
r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
git -C "$r" add -f -- "$PERSONAL"
wt="$(newworktree "$r")" || exit 2
assert_eq "worktree: the tracked fixture worktree was created" yes "$(wt_made "$wt")"
rm -f "$wt/$PERSONAL"
capture run "$wt"
assert_eq "worktree: a tracked main-checkout personal file -> exit 1, empty stdout" "1|" "$rc|$out"
assert_err "worktree: the tracked diagnostic is the not-ignored one" 'source-control.local.yaml is not ignored by git'
r="$(newrepo "")" || exit 2
git -C "$r" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init 2>/dev/null
b="$(mktemp -d "$TEST_TMPDIR/bare.XXXXXX")" || exit 2
git clone -q --bare "$r" "$b/.git" 2>/dev/null
addpersonal "$b" "$P_BODY" exclude
git -C "$b/.git" worktree add -q "$b/wt" 2>/dev/null
assert_eq "worktree: the bare-clone fixture worktree was created" yes "$(wt_made "$b/wt")"
capture run "$b/wt"
assert_eq "worktree: a bare common dir has no main checkout to read -> exit 1, silent" "1||" "$STD"
GIT_WORK_TREE="$b/wt" capture run "$b/wt"
assert_eq "worktree: an exported GIT_WORK_TREE does not hide a bare common dir -> exit 1, silent" "1||" "$STD"

r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY" exclude
wt="$(newworktree "$r")" || exit 2
assert_eq "worktree: the dangling-symlink fixture worktree was created" yes "$(wt_made "$wt")"
mkdir -p "$wt/$(dirname "$PERSONAL")"
ln -s "$TEST_TMPDIR/no-such-personal.yaml" "$wt/$PERSONAL" 2>/dev/null
if [[ -L "$wt/$PERSONAL" ]]; then
  capture run "$wt"
  assert_eq "worktree: its own dangling symlink is not replaced by the main checkout's file -> exit 1, empty stdout" "1|" "$rc|$out"
  assert_err "worktree: its own dangling symlink -> the symlink diagnostic" "the personal file '$PERSONAL' is a symlink"
else
  echo "SKIP: dangling personal symlink in a worktree (ln -s unavailable on this filesystem)"
fi

gd="$(mktemp -d "$TEST_TMPDIR/gitdir.XXXXXX")" || exit 2
m="$(mktemp -d "$TEST_TMPDIR/main.XXXXXX")" || exit 2
git init -q "$gd" 2>/dev/null
git --git-dir="$gd/.git" config extensions.worktreeConfig true
git --git-dir="$gd/.git" config --worktree core.worktree "$m"
printf 'gitdir: %s\n' "$gd/.git" >"$m/.git"
addpersonal "$m" "$P_BODY" none
addfile "$gd" "$PERSONAL" "$(sp '^DECOY-[0-9]+: .+')"
mkdir -p "$gd/.git/info"
printf '%s\n' "/$PERSONAL" >>"$gd/.git/info/exclude"
wt="$(newworktree "$m")" || exit 2
assert_eq "worktree: the core.worktree fixture worktree was created" yes "$(wt_made "$wt")"
assert_eq "worktree: core.worktree names the main checkout, not the common dir's parent" \
  '^PERSONAL-[0-9]+: .+' "$(run "$wt" 2>/dev/null)"
rm -f "$m/.git"
capture run "$wt"
assert_eq "worktree: a core.worktree main checkout with no .git entry is still read" \
  "0|^PERSONAL-[0-9]+: .+|" "$STD"

crlf_bin="$(mktemp -d "$TEST_TMPDIR/crlf-bin.XXXXXX")" || exit 2
real_git="$(command -v git)"
cat >"$crlf_bin/git" <<EOF
#!/usr/bin/env bash
case "\$*" in
  *"rev-parse --path-format=absolute --git-dir --git-common-dir"*|*"--is-bare-repository"*|*"config --get core.worktree"*)
    "$real_git" "\$@" | sed \$'s/\$/\\r/'
    exit \${PIPESTATUS[0]}
    ;;
  *)
    exec "$real_git" "\$@"
    ;;
esac
EOF
chmod +x "$crlf_bin/git"
PATH="$crlf_bin:$PATH" capture run "$wt"
assert_eq "worktree: CRLF git output in main_checkout (with core.worktree) is stripped" \
  "0|^PERSONAL-[0-9]+: .+|" "$STD"
r_crlf="$(newrepo "")" || exit 2
addpersonal "$r_crlf" "$P_BODY"
wt_crlf="$(newworktree "$r_crlf")" || exit 2
PATH="$crlf_bin:$PATH" capture run "$wt_crlf"
assert_eq "worktree: CRLF git output in main_checkout (default .git parent) is stripped" \
  "0|^PERSONAL-[0-9]+: .+|" "$STD"

r="$(newrepo "")" || exit 2
addpersonal "$r" "$P_BODY"
sep="$(mktemp -d "$TEST_TMPDIR/sep.XXXXXX")" || exit 2
mv "$r/.git" "$sep/repo.git"
assert_eq "personal: a repository reached only through GIT_DIR and GIT_WORK_TREE is still read" \
  '^PERSONAL-[0-9]+: .+' "$(GIT_DIR="$sep/repo.git" GIT_WORK_TREE="$r" run "$r" 2>/dev/null)"

STD_KEY="standards_repository: acme/rules"
SHIPPED=components/commit-convention/commit-convention.yml
SHIPPED_BODY="dialect: posix-ere"$'\n'"$(sp '^STD-[0-9]+: .+')"$'\npr_title_pattern: Same as `subject_pattern`.'
checkout_of() {
  local d="$1/.git/info/lefthook-remotes/${2##*/}-main"
  git init -q "$d"
  git -C "$d" config remote.origin.url "https://github.com/$2.git"
}
ship() {
  addfile "$1" "$SHIPPED" "$2"
  track "$1" "$SHIPPED"
}
standards() {
  checkout_of "$1" acme/rules
  ship "$1/.git/info/lefthook-remotes/rules-main" "${2:-$SHIPPED_BODY}"
}

r="$(newrepo "$STD_KEY")" || exit 2
standards "$r"
capture run "$r"
assert_eq "standards: the named repository's checkout supplies the subject" "0|^STD-[0-9]+: .+|" "$STD"
capture run "$r" pr_title_pattern
assert_eq "standards: it supplies the PR title too" "0|^STD-[0-9]+: .+|" "$STD"
capture layer "$r"
assert_eq "standards: --layer names the file and its repository" "0|$SHIPPED of acme/rules|" "$STD"
wt="$(newworktree "$r")" || exit 2
capture run "$wt"
assert_eq "standards: a linked worktree reads the clone's one checkout" "0|^STD-[0-9]+: .+|" "$STD"

addfolder "$r" "$(sp '^OWN: .+')"
capture run "$r"
assert_eq "standards: a tracked folder-form file wins" "0|^OWN: .+|" "$STD"
r="$(newrepo "$STD_KEY"$'\n'"$(sp '^TEAM: .+')")" || exit 2
standards "$r"
capture run "$r"
assert_eq "standards: a subject in the team YAML wins" "0|^TEAM: .+|" "$STD"
capture run "$r" pr_title_pattern
assert_eq "standards: its PR-title deferral takes the team YAML's subject" "0|^TEAM: .+|" "$STD"
r="$(newrepo "$STD_KEY")" || exit 2
standards "$r"
addpersonal "$r" "$P_BODY"
capture run "$r"
assert_eq "standards: it wins over the personal file" "0|^STD-[0-9]+: .+|" "$STD"

for body in "" "trailer_policy: none" "standards_repository: none"; do
  r="$(newrepo "$body")" || exit 2
  standards "$r"
  capture run "$r"
  assert_eq "standards: a repository that names none (${body:-no team file}) reads nothing and says nothing" "1||" "$STD"
done
r="$(newrepo "$STD_KEY")" || exit 2
standards "$r"
git -C "$r" rm -q --cached "$TEAM_YAML"
capture run "$r"
assert_eq "standards: an untracked team file does not opt the repository in" "1||" "$STD"

r="$(newrepo "$STD_KEY")" || exit 2
for key in subject_pattern pr_title_pattern; do
  capture run "$r" "$key"
  assert_eq "standards: no checkout -> no enforcement of $key, and the diagnostic names the repository and the fix" "1||yes" \
    "$rc|$out|$(grep -q 'comes from acme/rules.*no checkout.*lefthook install.*Not a fix' "$ERR" && echo yes)"
done
assert_eq "standards: the whole diagnostic sits in the 1000 bytes a caller shows" yes \
  "$(cmp -s "$ERR" <(head -c 1000 "$ERR") && echo yes)"
addpersonal "$r" "$P_BODY"
capture run "$r"
assert_eq "standards: no checkout -> the personal file still applies, with no diagnostic" "0|^PERSONAL-[0-9]+: .+|" "$STD"

r="$(newrepo "$STD_KEY")" || exit 2
checkout_of "$r" acme/rules
capture run "$r"
assert_eq "standards: a checkout without the file is reported" "1||yes" \
  "$rc|$out|$(grep -q "the checkout of acme/rules holds no $SHIPPED" "$ERR" && echo yes)"
standards "$r"
checkout_of "$r" other/rules
capture run "$r"
assert_eq "standards: a checkout of another repository with the same folder name is not read" "1||yes" \
  "$rc|$out|$(grep -q 'holds another repository' "$ERR" && echo yes)"
other="$(newrepo "")" || exit 2
git -C "$other" remote add origin "https://github.com/other-org/standards.git"
ship "$other" "$(sp '^ENV: .+')"
standards "$r"
STANDARDS_DIR="$other" capture run "$r"
assert_eq "standards: STANDARDS_DIR pointing to another origin does not stand in for acme/rules" "0|^STD-[0-9]+: .+|" "$STD"
acme_std="$(newrepo "")" || exit 2
git -C "$acme_std" remote add origin "https://github.com/acme-corp/standards.git"
ship "$acme_std" "$(sp '^ACME-[0-9]+: .+')"
r="$(newrepo "standards_repository: acme-corp/standards")" || exit 2
STANDARDS_DIR="$acme_std" capture run "$r"
assert_eq "standards: STANDARDS_DIR is honored for any configured standards_repository (acme-corp/standards)" "0|^ACME-[0-9]+: .+|" "$STD"
git -C "$acme_std" rm -q --cached "$SHIPPED"
STANDARDS_DIR="$acme_std" capture run "$r"
assert_eq "standards: a file that git does not track in STANDARDS_DIR is reported with its fix" "1||yes" \
  "$rc|$out|$(grep -q "git does not track $SHIPPED there. Fix: delete that file.*Not a fix" "$ERR" && echo yes)"
STANDARDS_DIR="$TEST_TMPDIR/absent" capture run "$r"
assert_eq "standards: a STANDARDS_DIR without the file is reported" "1||yes" \
  "$rc|$out|$(grep -q "STANDARDS_DIR holds no $SHIPPED" "$ERR" && echo yes)"
for body in "$(printf 'dialect: pcre\n%s' "$(sp '^X: .+')")" "subject_pattern: ''" "$(sp '^(?:x): .+')"; do
  r="$(newrepo "$STD_KEY")" || exit 2
  standards "$r" "$body"
  capture run "$r"
  assert_eq "standards: a shipped file that cannot be enforced ($(head -n 1 <<<"$body")) disables enforcement with a diagnostic" "1||yes" \
    "$rc|$out|$(grep -q 'enforcement disabled' "$ERR" && echo yes)"
done
r="$(newrepo "$STD_KEY")" || exit 2
addfolder "$r" $'dialect: posix-ere\npr_title_pattern: \'^T: .+\''
standards "$r" "$(printf 'dialect: pcre\n%s' "$(sp '^X: .+')")"
capture run "$r"
assert_eq "standards: the shipped file's dialect is checked though a folder-form file declares its own" "1||yes" \
  "$rc|$out|$(grep -q "of acme/rules declares dialect 'pcre'" "$ERR" && echo yes)"
r="$(newrepo "$STD_KEY")" || exit 2
standards "$r" "subject_pattern: ''"$'\npr_title_pattern: Same as `subject_pattern`.'
capture run "$r" pr_title_pattern
assert_eq "standards: a PR title that defers to an empty shipped subject is reported" "1||yes" \
  "$rc|$out|$(grep -q "of acme/rules carries 'subject_pattern' with an empty value" "$ERR" && echo yes)"

r="$(newrepo "")" || exit 2
mkdir -p "$r/config"
printf "subject_pattern: '^CFG: .+'\n" >"$r/config/source-control.yaml"
git -C "$r" add config/source-control.yaml && git -C "$r" commit -qm "cfg"
capture run "$r"
assert_eq "config/source-control.yaml alone resolves" "0|^CFG: .+" "$rc|$out"
capture layer "$r"
assert_eq "config/source-control.yaml alone names config/" "0|config/source-control.yaml" "$rc|$out"

mkdir -p "$r/docs/conventions"
printf "subject_pattern: '^LEG: .+'\n" >"$r/docs/conventions/source-control.yaml"
git -C "$r" add docs/conventions/source-control.yaml && git -C "$r" commit -qm "leg"
capture run "$r"
assert_eq "both tracked: config/ wins over docs/conventions/" "0|^CFG: .+" "$rc|$out"

r="$(newrepo "")" || exit 2
mkdir -p "$r/config" "$r/docs/conventions"
printf "subject_pattern: '^UNTRACKED: .+'\n" >"$r/config/source-control.yaml"
printf "subject_pattern: '^LEG: .+'\n" >"$r/docs/conventions/source-control.yaml"
git -C "$r" add docs/conventions/source-control.yaml && git -C "$r" commit -qm "leg"
capture run "$r"
assert_eq "untracked config/ does not shadow tracked docs/conventions/" "0|^LEG: .+" "$rc|$out"

r="$(newrepo "")" || exit 2
mkdir -p "$r/config"
printf 'config/**/*.local.*\n' >"$r/.gitignore"
git -C "$r" add .gitignore && git -C "$r" commit -qm "gi"
printf "subject_pattern: '^LOCAL: .+'\n" >"$r/config/source-control.local.yaml"
capture run "$r"
assert_eq "ignored config/source-control.local.yaml resolves" "0|^LOCAL: .+" "$rc|$out"

wt="$TEST_TMPDIR/wt-cfg-local"
git -C "$r" worktree add -q -b wt-cfg-local "$wt"
capture run "$wt"
assert_eq "linked worktree reads main checkout's config/source-control.local.yaml" "0|^LOCAL: .+" "$rc|$out"
git -C "$r" worktree remove --force "$wt"

r="$(newrepo "")" || exit 2
capture layer "$r"
assert_exit "--layer, no tracked pattern -> exit 1" 1 "$rc"
assert_eq "--layer, no tracked pattern -> empty stdout" "" "$out"

"$SH" "$SCRIPT" >/dev/null 2>&1
assert_exit "no args -> exit 2" 2 $?
"$SH" "$SCRIPT" --layer >/dev/null 2>&1
assert_exit "--layer with no args -> exit 2" 2 $?
"$SH" "$SCRIPT" "$TEST_TMPDIR" bogus_key >/dev/null 2>&1
assert_exit "invalid key -> exit 2" 2 $?

echo ""
echo "ran $CASE_NUM cases, $FAILED failed"
[[ "$FAILED" -eq 0 ]]
