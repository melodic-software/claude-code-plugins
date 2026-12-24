#!/usr/bin/env bash
# test-scope: plugins/docs-naming/skills/audit-file-names/scripts/fixtures/tree/* plugins/docs-naming/skills/audit-file-names/scripts/inventory.sh plugins/docs-naming/skills/audit-file-names/scripts/emit-findings.sh
# test-scope: plugins/docs-naming/scripts/root-scopes.jq plugins/docs-naming/skills/audit-file-names/scripts/judge-file-names.awk plugins/docs-naming/skills/audit-file-names/scripts/file-name-candidates.jq
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_PLUGIN_OPTION_FILE_NAMES
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/apply-rename.sh"
AUDIT_DIR="$SCRIPT_DIR/../../audit-file-names/scripts"
INVENTORY="$AUDIT_DIR/inventory.sh"
SWEEP="$AUDIT_DIR/sweep.sh"
EMIT="$AUDIT_DIR/emit-findings.sh"
BUILD="$AUDIT_DIR/fixtures/build-fixture.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/docs-naming/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

stage() {
  w="$1/.audit"
  mkdir -p "$w"
  bash "$INVENTORY" --root "$1" >"$w/inv.tsv" 2>/dev/null
  awk -F'\t' '$1=="OFFENDER" {print $2 "\t" $3}' "$w/inv.tsv" >"$w/pairs.tsv"
  bash "$SWEEP" --root "$1" --pairs "$w/pairs.tsv" >"$w/sweep.tsv" 2>/dev/null
  bash "$EMIT" --root "$1" --inventory "$w/inv.tsv" --sweep "$w/sweep.tsv" \
    --out "$w/plan.md" >/dev/null 2>&1
  printf '%s' "$w/plan.md"
}

# BSD sed -i requires an extension argument, so in-place edits use a temp file.
# https://man.freebsd.org/cgi/man.cgi?query=sed&sektion=1
inplace() {
  f="$1"
  shift
  sed "$@" "$f" >"$f.tmp.$$" || return 1
  cat "$f.tmp.$$" >"$f"
  rm -f "$f.tmp.$$"
}

TEMPLATE="$TEST_TMPDIR/template"

template_staged() {
  [[ -d "$TEMPLATE/staged" ]] && return
  fixture_template clean
  cp -R "$TEMPLATE/clean" "$TEMPLATE/staged"
  stage "$TEMPLATE/staged" >/dev/null
}

template_mutated() {
  [[ -d "$TEMPLATE/mutated" ]] && return
  fixture_template clean
  m="$TEMPLATE/mutated"
  cp -R "$TEMPLATE/clean" "$m"
  printf '# Historical\n\nStatus: accepted\n\nThe record links [Alpha](../Alpha-One.md) and names Alpha-One.md in prose.\n' \
    >"$m/docs/adr/0002-two-forms.md"
  chmod +x "$m/docs/tool.py"
  inplace "$m/README.md" \
    '14s|.*|A bare stem with a hyphen, unambiguous and edited: Alpha-One, beside Alpha-One-notes.md.|'
  inplace "$m/docs/Gamma_Three.md" \
    '4s|.*|This record cites its own path, `docs/Gamma_Three.md`, from inside itself.|'
  git -C "$m" add -A >/dev/null
  git -C "$m" update-index --chmod=+x docs/tool.py
  git -C "$m" commit -qm "two forms on a historical line, an executable site, a hyphenated sibling, a self-citing offender" >/dev/null
  stage "$m" >/dev/null
}

new_staged() {
  template_staged
  d="$TEST_TMPDIR/fx-$CASES-$RANDOM"
  cp -R "$TEMPLATE/staged" "$d"
  printf '%s' "$d"
}

new_mutated() {
  template_mutated
  d="$TEST_TMPDIR/fx-$CASES-$RANDOM"
  cp -R "$TEMPLATE/mutated" "$d"
  printf '%s' "$d"
}

id_for() {
  awk -v old="\`$2\`" '$1=="###" && $3==old {print $2; exit}' "$1"
}

accept() {
  inplace "$1" "/^### $2 /,/^### FN-/{s/^- \*\*Status:\*\* pending\$/- **Status:** accepted/}"
}

status_of() {
  awk -v id="$2" '
    $0 ~ "^### " id " " { inrec = 1; next }
    inrec && /^- \*\*Status:\*\* / { print $3; exit }
  ' "$1"
}

run() {
  bash "$SUT" "$@" 2>&1
}

case_single_accepted_rename() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Alpha-One.md)"
  accept "$plan" "$id"
  out="$(run --artifact "$plan" --id "$id" --root "$root")"
  rc=$?

  assert_eq "an accepted rename exits 0" "0" "$rc"
  assert_contains "the run names the pair it applied" "$out" "APPLIED	$id	docs/Alpha-One.md	docs/alpha-one.md"
  assert_eq "the record closes applied" "applied" "$(status_of "$plan" "$id")"
  assert_eq "the old path leaves the index" "0" \
    "$(git -C "$root" ls-files -- docs/Alpha-One.md | wc -l | tr -d ' ')"
  assert_eq "the new path enters the index" "1" \
    "$(git -C "$root" ls-files -- docs/alpha-one.md | wc -l | tr -d ' ')"

  readme="$(cat "$root/README.md")"
  assert_contains "a markdown link is repointed" "$readme" "[Alpha One](docs/alpha-one.md)"
  assert_contains "a forge URL is repointed" "$readme" "blob/main/docs/alpha-one.md"
  assert_contains "an unambiguous bare stem is rewritten" "$readme" "unambiguous and edited: alpha-one."
  assert_lacks "no current-tier site keeps the old basename" "$readme" "Alpha-One.md"

  assert_eq "a released file is byte-identical after an apply" "0" \
    "$(git -C "$root" diff --quiet -- CHANGELOG.md && echo 0 || echo 1)"
  assert_contains "the released entry keeps the old name" \
    "$(cat "$root/CHANGELOG.md")" "[Alpha One](docs/Alpha-One.md)"

  adr="$(cat "$root/docs/adr/0001-historical.md")"
  assert_contains "a historical markdown link is repointed" "$adr" "[Alpha One](../alpha-one.md)"
  assert_contains "historical narrative is left as written" "$adr" \
    "the team argued about BETA for two weeks"

  assert_eq "a pending sibling stays pending" "pending" \
    "$(status_of "$plan" "$(id_for "$plan" docs/Gamma_Three.md)")"
  assert_eq "an unaccepted offender keeps its path" "1" \
    "$(git -C "$root" ls-files -- docs/Gamma_Three.md | wc -l | tr -d ' ')"

  assert_contains "the run names the generated path it rebuilt" "$out" "REGENERATED	build/out.json"
  gen="$(cat "$root/build/out.json")"
  assert_contains "the regenerator rewrote the record from the tree" "$gen" '"generated_on": "regenerated"'
  assert_contains "the rebuilt record carries the new path" "$gen" "docs/alpha-one.md"
  assert_lacks "the rebuilt record drops the old path" "$gen" "docs/Alpha-One.md"
}

case_historical_backtick_path() {
  root2="$(new_staged)"
  plan2="$root2/.audit/plan.md"
  idb="$(id_for "$plan2" docs/BETA.md)"
  accept "$plan2" "$idb"
  run --artifact "$plan2" --id "$idb" --root "$root2" >/dev/null
  adr2="$(cat "$root2/docs/adr/0001-historical.md")"
  assert_contains "a historical backtick path is repointed" "$adr2" '`docs/beta.md`'
  assert_contains "and the narrative bare stem beside it is not" "$adr2" \
    "the team argued about BETA for two weeks"
}

case_two_forms_on_one_line() {
  root3="$(new_mutated)"
  plan3="$root3/.audit/plan.md"
  id3="$(id_for "$plan3" docs/Alpha-One.md)"
  accept "$plan3" "$id3"
  run --artifact "$plan3" --id "$id3" --root "$root3" >/dev/null
  two="$(sed -n '5p' "$root3/docs/adr/0002-two-forms.md")"

  assert_contains "the recorded markdown link is repointed" "$two" "[Alpha](../alpha-one.md)"
  assert_contains "the unrecorded prose occurrence beside it is left as written" "$two" \
    "names Alpha-One.md in prose"
}

case_mode_bits_survive() {
  root="$(new_mutated)"

  probe="$TEST_TMPDIR/exec-probe-$RANDOM.py"
  cp "$root/docs/tool.py" "$probe"
  chmod +x "$probe" 2>/dev/null
  FS_CARRIES_EXEC_BIT=no
  [[ -x "$probe" ]] && FS_CARRIES_EXEC_BIT=yes
  rm -f "$probe"

  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/BETA.md)"
  accept "$plan" "$id"
  out="$(run --artifact "$plan" --id "$id" --root "$root")"

  assert_contains "the executable site was edited" "$(cat "$root/docs/tool.py")" 'DOC = "docs/beta.md"'
  assert_eq "the index keeps the executable bit" "100755" \
    "$(git -C "$root" ls-files -s -- docs/tool.py | awk '{print $1}')"
  if [[ "$FS_CARRIES_EXEC_BIT" == yes ]]; then
    assert_eq "and the file on disk keeps it too" "yes" \
      "$([[ -x "$root/docs/tool.py" ]] && echo yes || echo no)"
  else
    printf 'SKIP: worktree executable bit — this filesystem records none, so the index assertion above is the whole contract here\n'
  fi
}

case_mutually_citing_pair() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  a="$(id_for "$plan" docs/Alpha-One.md)"
  b="$(id_for "$plan" docs/BETA.md)"
  accept "$plan" "$a"
  accept "$plan" "$b"
  first="$(run --artifact "$plan" --id "$a" --root "$root")"
  second="$(run --artifact "$plan" --id "$b" --root "$root")"
  rc=$?

  assert_eq "the second of a mutually citing pair still applies" "0" "$rc"
  assert_contains "the second rename lands" "$second" "APPLIED	$b	docs/BETA.md	docs/beta.md"
  assert_eq "the second run reports no drift" "DRIFTED	0" \
    "$(printf '%s\n' "$second" | grep '^DRIFTED')"
  assert_contains "the first file, moved and then edited, cites the second's new path" \
    "$(cat "$root/docs/alpha-one.md")" '[Beta](beta.md)'
  assert_contains "the second file cites the first's new path" \
    "$(cat "$root/docs/beta.md")" '[Alpha One](alpha-one.md)'
  assert_lacks "the first run's output is not a no-op report" "$first" "EDITED	0"
}

case_drifted_site() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Gamma_Three.md)"
  accept "$plan" "$id"
  inplace "$root/README.md" '6s|.*|- backtick path: `docs/somewhere-else.md`|'
  out="$(run --artifact "$plan" --id "$id" --root "$root")"

  assert_contains "a drifted site is counted" "$out" "DRIFTED	1"
  assert_contains "the drifted site is named on stderr" "$out" \
    "site no longer carries the old name, skipped: README.md:6"
  assert_contains "the drifted line is left exactly as found" \
    "$(sed -n '6p' "$root/README.md")" 'docs/somewhere-else.md'
  assert_contains "the undrifted sites still applied" "$out" "APPLIED	$id"
}

case_anchored_bare_stem() {
  root="$(new_mutated)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Alpha-One.md)"
  accept "$plan" "$id"
  run --artifact "$plan" --id "$id" --root "$root" >/dev/null
  line="$(sed -n '14p' "$root/README.md")"

  assert_contains "the anchored bare stem is rewritten" "$line" "unambiguous and edited: alpha-one,"
  assert_contains "a longer name carrying the stem is left alone" "$line" "Alpha-One-notes.md"
}

case_id_is_not_a_pattern() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  before="$(git -C "$root" status --porcelain)"
  out="$(run --artifact "$plan" --id 'FN-.*' --root "$root")"
  rc=$?

  assert_eq "an id carrying regex metacharacters is refused" "2" "$rc"
  assert_contains "the refusal names the shape it wanted" "$out" "must be a finding id of the form"
  assert_eq "and nothing was touched" "$before" "$(git -C "$root" status --porcelain)"
}

case_site_line_is_not_a_program() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Alpha-One.md)"
  accept "$plan" "$id"
  marker="$TEST_TMPDIR/marker-$RANDOM"
  inplace "$plan" "/^### $id /,/^### FN-/s@^\\(| .README.md. | \\)[0-9]* | md-link @\\11e touch $marker # | md-link @"
  assert_contains "the record now carries a sed command for a line number" "$(cat "$plan")" "| 1e touch $marker # |"
  before="$(git -C "$root" status --porcelain)"

  for mode in "" --dry-run; do
    out="$(run --artifact "$plan" --id "$id" --root "$root" ${mode:+"$mode"})"
    rc=$?
    assert_eq "a site whose line is not a number blocks the run${mode:+ under $mode}" "1" "$rc"
    assert_contains "the refusal names the file and the remedy" "$out" \
      "a site row for 'README.md' carries no valid line number; the fix is a re-audit"
    assert_eq "the recorded text was never run" "no" "$([[ -e "$marker" ]] && echo yes || echo no)"
    assert_eq "the tree is untouched" "$before" "$(git -C "$root" status --porcelain)"
    assert_eq "and so is the record" "accepted" "$(status_of "$plan" "$id")"
  done
}

case_missing_program() {
  mkdir -p "$TEST_TMPDIR/partial/skills/realign-file-names/scripts"
  ln -s "${SCRIPT_DIR%/*/*/*}/lib" "$TEST_TMPDIR/partial/"
  cp "$SUT" "$TEST_TMPDIR/partial/skills/realign-file-names/scripts/"
  out="$(bash "$TEST_TMPDIR/partial/skills/realign-file-names/scripts/apply-rename.sh" --help 2>&1)"
  assert_eq "a copy without its awk program refuses to run" "2" "$?"
  assert_contains "the refusal names the missing program" "$out" "/realign-file-names/scripts/replace-on-line.awk; reinstall"
}

case_self_citing_offender() {
  root="$(new_mutated)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Gamma_Three.md)"
  accept "$plan" "$id"
  out="$(run --artifact "$plan" --id "$id" --root "$root")"
  rc=$?

  assert_eq "a self-citing offender applies in one run" "0" "$rc"
  assert_eq "the record closes applied" "applied" "$(status_of "$plan" "$id")"
  assert_contains "its own citation is repointed at the new path" \
    "$(cat "$root/docs/gamma-three.md")" '`docs/gamma-three.md`'
}

case_generated_never_text_edited() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Alpha-One.md)"
  accept "$plan" "$id"
  inplace "$plan" 's#^\(| `build/out.json` .*\) regenerate |#\1 edit |#'
  assert_contains "the record now marks the generated site as an edit" \
    "$(grep 'build/out.json' "$plan")" "| edit |"
  run --artifact "$plan" --id "$id" --root "$root" >/dev/null
  assert_eq "the generated file is byte-identical after the apply" "0" \
    "$(git -C "$root" diff --quiet -- build/out.json && echo 0 || echo 1)"
  assert_contains "so its stale sample is still the old path, not a substitution" \
    "$(cat "$root/build/out.json")" "docs/Alpha-One.md"
}

case_missing_old_path() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Gamma_Three.md)"
  accept "$plan" "$id"
  git -C "$root" rm -q docs/Gamma_Three.md
  out="$(run --artifact "$plan" --id "$id" --root "$root")"
  rc=$?

  assert_eq "an untracked old path blocks the run" "1" "$rc"
  assert_contains "the refusal names the remedy" "$out" "the fix is a re-audit, not a guess"
  assert_eq "an accepted record whose file moved is recorded blocked" "blocked" \
    "$(status_of "$plan" "$id")"
  assert_eq "and the sibling records are untouched" "pending" \
    "$(status_of "$plan" "$(id_for "$plan" docs/Alpha-One.md)")"
}

case_missing_old_path_pending() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Gamma_Three.md)"
  git -C "$root" rm -q docs/Gamma_Three.md
  run --artifact "$plan" --id "$id" --root "$root" >/dev/null
  assert_eq "a pending record whose file moved stays pending" "pending" "$(status_of "$plan" "$id")"
}

case_unresolvable_regenerator() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Alpha-One.md)"
  accept "$plan" "$id"
  inplace "$root/docs/conventions/docs-naming.yaml" 's|bash tools/gen.sh .|bash tools/does-not-exist.sh .|'
  out="$(run --artifact "$plan" --id "$id" --root "$root")"
  rc=$?

  assert_eq "an unresolvable regenerator blocks the run" "1" "$rc"
  assert_contains "the refusal names the command it could not resolve" "$out" "does-not-exist.sh"
  assert_eq "nothing moved" "1" \
    "$(git -C "$root" ls-files -- docs/Alpha-One.md | wc -l | tr -d ' ')"
  assert_eq "the record is untouched" "accepted" "$(status_of "$plan" "$id")"
}

case_interrupted_apply_resumes() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Gamma_Three.md)"
  accept "$plan" "$id"
  inplace "$plan" "/^### $id /,/^### FN-/{s/^- \*\*Status:\*\* accepted\$/- **Status:** applying/}"
  git -C "$root" mv docs/Gamma_Three.md docs/gamma-three.md
  out="$(run --artifact "$plan" --id "$id" --root "$root")"
  rc=$?

  assert_eq "a half-finished apply resumes rather than blocking" "0" "$rc"
  assert_contains "the resume is announced" "$out" "resuming an interrupted apply of $id"
  assert_eq "the resumed record closes applied" "applied" "$(status_of "$plan" "$id")"
  assert_contains "the edits the dead run never made are made now" \
    "$(cat "$root/docs/README.md")" "[Gamma Three](gamma-three.md)"
  assert_eq "a resumed run reports no drift" "DRIFTED	0" \
    "$(printf '%s\n' "$out" | grep '^DRIFTED')"

  before="$(git -C "$root" status --porcelain)"
  plan_before="$(cat "$plan")"
  out="$(run --artifact "$plan" --id "$id" --root "$root")"
  rc=$?
  assert_eq "re-running an applied record exits 1" "1" "$rc"
  assert_contains "the refusal says why" "$out" "is already applied"
  assert_eq "the second run is a no-op on the tree" "$before" "$(git -C "$root" status --porcelain)"
  assert_eq "and a no-op on the plan" "$plan_before" "$(cat "$plan")"
}

case_dry_run() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Alpha-One.md)"
  accept "$plan" "$id"
  before="$(git -C "$root" status --porcelain)"
  out="$(run --artifact "$plan" --id "$id" --root "$root" --dry-run)"
  rc=$?

  assert_eq "a dry run exits 0" "0" "$rc"
  assert_contains "a dry run names the pair" "$out" "DRY-RUN	$id	docs/Alpha-One.md	docs/alpha-one.md"
  assert_contains "a dry run lists the edits it would make" "$out" "WOULD-EDIT	README.md"
  assert_contains "a dry run prints the per-tier form table" "$out" "WOULD-TIER	current	rewrites: "
  assert_contains "and says what a frozen tier would only list" "$out" \
    "WOULD-TIER	released	rewrites: (none)	lists: md-link"
  assert_contains "a dry run names the record it would rebuild" "$out" "WOULD-REGENERATE	build/out.json"
  assert_eq "a dry run leaves the tree exactly as it was" "$before" "$(git -C "$root" status --porcelain)"
  assert_eq "a dry run leaves the record alone" "accepted" "$(status_of "$plan" "$id")"
}

case_detached_head() {
  root="$(new_staged)"
  git -C "$root" checkout -q --detach
  rm -f "$root/.audit/plan.md"
  stage "$root" >/dev/null
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Alpha-One.md)"
  out="$(run --artifact "$plan" --id "$id" --root "$root" --dry-run)"
  rc=$?
  assert_contains "a plan staged on a detached head names it" "$(cat "$plan")" \
    "branch: detached-$(git -C "$root" rev-parse --short HEAD)"
  assert_eq "and the realign accepts that plan" "0" "$rc"
}

case_regenerate_only() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  for p in docs/Alpha-One.md docs/BETA.md docs/Gamma_Three.md; do
    i="$(id_for "$plan" "$p")"
    accept "$plan" "$i"
    run --artifact "$plan" --id "$i" --root "$root" >/dev/null
  done
  stale="$(cat "$root/build/out.json")"
  out="$(run --regenerate-only --root "$root")"
  rc=$?

  assert_eq "--regenerate-only exits 0 with no artifact" "0" "$rc"
  assert_contains "it names what it rebuilt" "$out" "REGENERATED	build/out.json"
  assert_contains "the last rename of a run leaves the record stale" "$stale" "docs/Gamma_Three.md"
  assert_lacks "the closing pass clears it" "$(cat "$root/build/out.json")" "docs/Gamma_Three.md"
  assert_contains "the closing pass records the final name" \
    "$(cat "$root/build/out.json")" "docs/gamma-three.md"
}

case_plan_from_another_branch() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/BETA.md)"
  accept "$plan" "$id"
  git -C "$root" checkout -q -b some-other-branch
  out="$(run --artifact "$plan" --id "$id" --root "$root")"
  rc=$?

  assert_eq "a plan from another branch blocks" "1" "$rc"
  assert_contains "the refusal names both branches" "$out" "and this checkout is on 'some-other-branch'"

  git -C "$root" checkout -q -
  out="$(run --artifact "$plan" --id FN-deadbeef --root "$root")"
  rc=$?
  assert_eq "an unknown id blocks" "1" "$rc"
  assert_contains "the refusal names the id" "$out" "carries no finding 'FN-deadbeef'"
}

case_pending_record_applies() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Gamma_Three.md)"
  out="$(run --artifact "$plan" --id "$id" --root "$root")"
  assert_eq "a pending record applies when the caller asks" "applied" "$(status_of "$plan" "$id")"
}

case_root_outside_cwd() {
  root="$(new_staged)"
  plan="$root/.audit/plan.md"
  id="$(id_for "$plan" docs/Gamma_Three.md)"
  accept "$plan" "$id"
  other="$TEST_TMPDIR/elsewhere-$RANDOM"
  mkdir -p "$other"
  out="$(cd "$other" && bash "$SUT" --artifact "$plan" --id "$id" --root "$root" 2>&1)"
  rc=$?

  assert_eq "--root applies against a checkout the cwd is outside of" "0" "$rc"
  assert_eq "the rename landed in the named root" "1" \
    "$(git -C "$root" ls-files -- docs/gamma-three.md | wc -l | tr -d ' ')"
}

case_linked_worktree() {
  root="$(new_fixture)"
  wt="$TEST_TMPDIR/wt-$RANDOM"
  git -C "$root" worktree add -q -b side "$wt" >/dev/null 2>&1
  plan="$(stage "$wt")"
  id="$(id_for "$plan" docs/Gamma_Three.md)"
  accept "$plan" "$id"
  out="$(run --artifact "$plan" --id "$id" --root "$wt")"
  rc=$?

  assert_eq "the .git file of a linked worktree is not a directory" "yes" \
    "$([[ -f "$wt/.git" ]] && echo yes || echo no)"
  assert_eq "a linked worktree applies" "0" "$rc"
  assert_eq "the rename landed in the worktree" "1" \
    "$(git -C "$wt" ls-files -- docs/gamma-three.md | wc -l | tr -d ' ')"
  assert_eq "and the main checkout is untouched" "1" \
    "$(git -C "$root" ls-files -- docs/Gamma_Three.md | wc -l | tr -d ' ')"
  git -C "$root" worktree remove --force "$wt" >/dev/null 2>&1
}

CASE_GROUPS=(
  "2 single_accepted_rename"
  "3 historical_backtick_path"
  "1 two_forms_on_one_line"
  "1 mode_bits_survive"
  "2 mutually_citing_pair"
  "2 drifted_site"
  "1 anchored_bare_stem"
  "2 id_is_not_a_pattern"
  "1 site_line_is_not_a_program"
  "1 missing_program"
  "1 self_citing_offender"
  "2 generated_never_text_edited"
  "2 missing_old_path"
  "5 missing_old_path_pending"
  "5 unresolvable_regenerator"
  "5 interrupted_apply_resumes"
  "4 dry_run"
  "3 regenerate_only"
  "5 detached_head"
  "4 plan_from_another_branch"
  "4 pending_record_applies"
  "4 root_outside_cwd"
  "4 linked_worktree"
)
SHARD_COUNT=5

SHARD="${SUITE_SHARD:-}"
unset SUITE_SHARD
case "$SHARD" in
  "" | [1-"$SHARD_COUNT"]/"$SHARD_COUNT") SHARD="${SHARD%/*}" ;;
  *)
    printf 'SUITE_SHARD must be I/%d with 1 <= I <= %d, or unset to run every group; got %s\n' "$SHARD_COUNT" "$SHARD_COUNT" "$SHARD" >&2
    exit 2
    ;;
esac

listed=" "
for entry in "${CASE_GROUPS[@]}"; do
  s="${entry%% *}"
  g="${entry#* }"
  if [[ "$s" -lt 1 || "$s" -gt "$SHARD_COUNT" ]]; then
    printf 'group %s has shard %s, outside 1..%d\n' "$g" "$s" "$SHARD_COUNT" >&2
    exit 2
  fi
  if [[ "$listed" == *" $g "* ]]; then
    printf 'group %s is listed twice\n' "$g" >&2
    exit 2
  fi
  if ! declare -F "case_$g" >/dev/null; then
    printf 'group %s is listed but no case_%s is defined\n' "$g" "$g" >&2
    exit 2
  fi
  listed+="$g "
done
for f in $(compgen -A function case_); do
  if [[ "$listed" != *" ${f#case_} "* ]]; then
    printf '%s is defined but not in CASE_GROUPS, so no shard runs it\n' "$f" >&2
    exit 2
  fi
done

groups_run=0
for entry in "${CASE_GROUPS[@]}"; do
  [[ -z "$SHARD" || "$SHARD" == "${entry%% *}" ]] || continue
  "case_${entry#* }"
  groups_run=$((groups_run + 1))
done

if [[ -n "$SHARD" ]]; then
  printf '\nshard %s of %d: %d of %d group(s)\n' "$SHARD" "$SHARD_COUNT" "$groups_run" "${#CASE_GROUPS[@]}"
fi
printf '\n%d case(s), %d failure(s)\n' "$CASES" "$FAILED"
[[ "$FAILED" -eq 0 ]] || exit 1
