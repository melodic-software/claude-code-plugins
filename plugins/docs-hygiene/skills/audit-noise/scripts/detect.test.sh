#!/usr/bin/env bash
# test-scope: plugins/docs-hygiene/skills/audit-noise/SKILL.md
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DETECT="$SCRIPT_DIR/detect.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
CASE_NUM=0
SKIPPED=0

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "exit $2" "exit $3"; fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "contains: $3" "$2" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "absent: $3" "present" ;;
    *) pass "$1" ;;
  esac
}
skip_case() {
  SKIPPED=$((SKIPPED + 1))
  printf 'SKIP: %s\n' "$1" >&2
}
fail_discriminating_skip() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'DISCRIMINATING SKIP: [%d] %s\n' "$CASE_NUM" "$1" >&2
}
count_negations() {
  printf '%s\n' "$1" | grep -c '^Finding shape: negation'
}
init_fixture_repo() {
  mkdir -p "$1"
  git -C "$1" init -q
  git -C "$1" config user.email fixture@example.invalid
  git -C "$1" config user.name fixture
}

ALL_SHAPES="$TEST_TMPDIR/all-shapes.md"
cat >"$ALL_SHAPES" <<'EOF'
# Fixture: every shape

The plan lives at .work/foo-slice/PLAN.md for this effort.

## Why this file exists

Empirically observed 2026-01-01 during the rollout.

The following five skills consume this rule.

- `/skill-a` — does one thing
- `/skill-b` — does another

Path-scoped to `src/**` so it loads there.
EOF

CLEAN="$TEST_TMPDIR/clean.md"
cat >"$CLEAN" <<'EOF'
# Clean fixture

Plain prose with no noise shapes. The schema uses .work/<slug>/PLAN.md as a
slot-variable example, which is not a ghost ref. Session handoffs sit in
.work/handoffs/, review reports in .work/reviews/<branch-slug>/, and
running-retro ledgers in .work/running-retros/.

## Cross-references

Was renamed to something — exempt section, never flagged.
EOF

OPTOUT="$TEST_TMPDIR/legit-optouts.md"
cat >"$OPTOUT" <<'EOF'
# Opt-out fixture

<!-- markdown-discipline-ignore -->
Empirically observed during the bar-rollout window.

<!-- markdown-discipline-ignore-line -->
We pivoted from the 2026-05-01 incident layout.

<!-- markdown-discipline-ignore -->
First line of a wrapped paragraph with no noise,
was renamed to something on its second line —
paragraph scope must cover every line to the blank.

<!-- markdown-discipline-ignore -->
Marked paragraph followed directly by a heading.
## Heading closes the marker scope
We pivoted from the heading-scope layout.

Path-scoped to `docs/**` per the loader.
EOF

help_exit=0
bash "$DETECT" --help >/dev/null 2>&1 || help_exit=$?
assert_exit "--help exits 0" 0 "$help_exit"

unknown_exit=0
bash "$DETECT" --bogus >/dev/null 2>&1 || unknown_exit=$?
assert_exit "unknown flag exits 2" 2 "$unknown_exit"

out="$(bash "$DETECT" "$ALL_SHAPES")"
assert_contains "ghost-ref finding" "$out" "Finding shape: ghost-ref"
assert_contains "citation finding" "$out" "Finding shape: citation"
assert_contains "enum-list finding" "$out" "Finding shape: enum-list"
assert_contains "scope-meta finding" "$out" "Finding shape: scope-meta"
assert_contains "preamble finding" "$out" "Finding shape: preamble"
assert_contains "preamble tier 2" "$out" "Finding tier: 2"
assert_contains "file summary" "$out" "Summary file: $ALL_SHAPES"

clean_out="$(bash "$DETECT" "$CLEAN")"
assert_contains "clean summary present" "$clean_out" "Summary total:"
assert_not_contains "slot-variable not a ghost ref" "$clean_out" "Finding shape: ghost-ref"
assert_not_contains "exempt section suppressed" "$clean_out" "Finding shape: citation"

opt_out="$(bash "$DETECT" "$OPTOUT")"
assert_not_contains "opt-out citation suppressed" "$opt_out" "bar-rollout"
assert_not_contains "opt-out line suppressed" "$opt_out" "2026-05-01 incident"
assert_not_contains "opt-out paragraph scope covers wrapped lines" "$opt_out" "was renamed to something on its second"
assert_contains "heading ends marker scope even without a blank" "$opt_out" "heading-scope layout"
assert_contains "scope-meta still detected" "$opt_out" "Finding shape: scope-meta"

BT_FIXTURE="$TEST_TMPDIR/bt.md"
cat >"$BT_FIXTURE" <<'EOF'
- `/skill-z` — backtick-wrapped slash command
EOF
bt_out="$(bash "$DETECT" "$BT_FIXTURE")"
assert_contains "backtick enum-list detected" "$bt_out" "Finding shape: enum-list"

CL_FIXTURE="$TEST_TMPDIR/CHANGELOG.md"
cat >"$CL_FIXTURE" <<'EOF'
# Changelog

Was renamed to something. Empirically observed. `.work/some-slice/PLAN.md` cited.
EOF
cl_out="$(bash "$DETECT" "$CL_FIXTURE")"
assert_not_contains "CHANGELOG.md emits no findings" "$cl_out" "Finding shape:"
assert_not_contains "CHANGELOG.md not counted as audited" "$cl_out" "Summary file: $CL_FIXTURE"

DIR_FIXTURE="$TEST_TMPDIR/dir-target/nested"
mkdir -p "$DIR_FIXTURE"
cp "$ALL_SHAPES" "$DIR_FIXTURE/inner.md"
dir_out="$(bash "$DETECT" "$TEST_TMPDIR/dir-target")"
assert_contains "directory target audits nested .md" "$dir_out" "Summary file: $DIR_FIXTURE/inner.md"
assert_contains "directory target finds shapes" "$dir_out" "Finding shape: ghost-ref"

PATHS="$TEST_TMPDIR/paths.txt"
printf '%s\n' "$CLEAN" >"$PATHS"
pf_out="$(bash "$DETECT" --paths-file "$PATHS")"
assert_contains "paths-file target audited" "$pf_out" "Summary file: $CLEAN"

TAXONOMY="$TEST_TMPDIR/taxonomy.md"
cat >"$TAXONOMY" <<'EOF'
# Taxonomy fixture

The worked example lives at .work/net-hardening/PLAN.md on the branch.
EOF
tax_out="$(bash "$DETECT" "$TAXONOMY")"
assert_contains "concrete memory-slice path is a ghost ref" "$tax_out" "Finding shape: ghost-ref"

NOTES="$TEST_TMPDIR/notes.md"
cat >"$NOTES" <<'EOF'
# Notes fixture

Older drafts sit under .claude/notes/net-hardening/ for this rule.
EOF
notes_out="$(bash "$DETECT" "$NOTES")"
assert_contains "retired .claude/notes/ citation flags" "$notes_out" "Finding shape: ghost-ref"

MIGRATE="$TEST_TMPDIR/migrate.md"
cat >"$MIGRATE" <<'EOF'
# Migration fixture

Move .claude/notes/<slug>/ content into .work/<slug>/ before the sunset.
EOF
mig_out="$(bash "$DETECT" "$MIGRATE")"
assert_contains ".claude/notes/ flags even beside convention placeholders" "$mig_out" "Finding shape: ghost-ref"

HANDOFFS="$TEST_TMPDIR/retired-handoffs.md"
cat >"$HANDOFFS" <<'EOF'
# Retired handoffs fixture

Prior save-points sit under .claude/handoffs/<timestamp>-handoff-<topic>.md.
EOF
handoffs_out="$(bash "$DETECT" "$HANDOFFS")"
assert_contains "retired .claude/handoffs/ citation flags" "$handoffs_out" "Finding shape: ghost-ref"

REVIEW="$TEST_TMPDIR/retired-review.md"
cat >"$REVIEW" <<'EOF'
# Retired review fixture

Prior findings sit under .claude/review/<branch-slug>/self.md.
EOF
review_out="$(bash "$DETECT" "$REVIEW")"
assert_contains "retired .claude/review/ citation flags" "$review_out" "Finding shape: ghost-ref"

MIXED="$TEST_TMPDIR/mixed-line.md"
cat >"$MIXED" <<'EOF'
# Mixed-line fixture

See .work/auth-fix/PLAN.md and the ledgers under .work/running-retros/ for detail.
EOF
mixed_out="$(bash "$DETECT" "$MIXED")"
assert_contains "a bare-root token does not exempt a concrete slice on the same line" "$mixed_out" "Finding shape: ghost-ref"

DEEP="$TEST_TMPDIR/deep-review.md"
cat >"$DEEP" <<'EOF'
# Deep-review fixture

Review report kept at .work/reviews/pr-123-auth/20260101T000000Z-self.md for posterity.
EOF
deep_out="$(bash "$DETECT" "$DEEP")"
assert_contains "concrete child under .work/reviews/ is a ghost ref" "$deep_out" "Finding shape: ghost-ref"

DIGIT="$TEST_TMPDIR/digit-slug.md"
cat >"$DIGIT" <<'EOF'
# Digit-slug fixture

Plan lives at .work/2026-migration/PLAN.md today.
EOF
digit_out="$(bash "$DETECT" "$DIGIT")"
assert_contains "digit-leading slug is a ghost ref" "$digit_out" "Finding shape: ghost-ref"

UNDERSCORE="$TEST_TMPDIR/underscore-child.md"
cat >"$UNDERSCORE" <<'EOF'
# Underscore-child fixture

Report kept at .work/reviews/_hotfix/20260101T000000Z-self.md for posterity.
EOF
underscore_out="$(bash "$DETECT" "$UNDERSCORE")"
assert_contains "underscore-leading child under a concern root is a ghost ref" "$underscore_out" "Finding shape: ghost-ref"

BARE_ROOT="$TEST_TMPDIR/bare-root.md"
cat >"$BARE_ROOT" <<'EOF'
# Bare-root fixture

.work/reviews/ is self-ignoring
.work/running-retros/ holds session ledgers
The ledgers live in .work/running-retros/.
EOF
bare_out="$(bash "$DETECT" "$BARE_ROOT")"
assert_not_contains "bare concern root is not a ghost ref" "$bare_out" "Finding shape: ghost-ref"
assert_not_contains "bare concern root with terminal period stays exempt" "$bare_out" "Finding shape: ghost-ref"

RUNNING_RETRO_CHILD="$TEST_TMPDIR/running-retro-child.md"
cat >"$RUNNING_RETRO_CHILD" <<'EOF'
# Running-retro child fixture

Ledger kept at .work/running-retros/20260101T000000Z-running-retro-auth.md for posterity.
EOF
rr_out="$(bash "$DETECT" "$RUNNING_RETRO_CHILD")"
assert_contains "concrete child under .work/running-retros/ is a ghost ref" "$rr_out" "Finding shape: ghost-ref"

LANES_EXPORTS_BARE="$TEST_TMPDIR/lanes-exports-bare.md"
cat >"$LANES_EXPORTS_BARE" <<'EOF'
# Lanes and exports bare-root fixture

Lane state lives in .work/lanes/ and snapshots in .work/exports/.
EOF
lanes_out="$(bash "$DETECT" "$LANES_EXPORTS_BARE")"
assert_not_contains "bare .work/lanes/ and .work/exports/ roots stay exempt" "$lanes_out" "Finding shape: ghost-ref"

LANES_CHILD="$TEST_TMPDIR/lanes-child.md"
cat >"$LANES_CHILD" <<'EOF'
# Lanes child fixture

Config kept at .work/lanes/lanes.json for the loop.
EOF
lanes_child_out="$(bash "$DETECT" "$LANES_CHILD")"
assert_contains "concrete child under .work/lanes/ is a ghost ref" "$lanes_child_out" "Finding shape: ghost-ref"

DH_BARE="$TEST_TMPDIR/docs-hygiene-bare.md"
cat >"$DH_BARE" <<'EOF'
# docs-hygiene bare-root fixture

The file-name rename plan lives under .work/docs-hygiene/ and is never committed.
EOF
dh_out="$(bash "$DETECT" "$DH_BARE")"
assert_not_contains "bare .work/docs-hygiene/ root stays exempt" "$dh_out" "Finding shape: ghost-ref"

DH_CHILD="$TEST_TMPDIR/docs-hygiene-child.md"
cat >"$DH_CHILD" <<'EOF'
# docs-hygiene child fixture

The plan is at .work/docs-hygiene/some-branch/file-names.md right now.
EOF
dh_child_out="$(bash "$DETECT" "$DH_CHILD")"
assert_contains "concrete child under .work/docs-hygiene/ is a ghost ref" "$dh_child_out" "Finding shape: ghost-ref"

OVERENG_BARE="$TEST_TMPDIR/overengineering-bare.md"
cat >"$OVERENG_BARE" <<'EOF'
# Overengineering bare-root fixture

Findings live under .work/overengineering/ on the auditing branch.
EOF
oe_bare_out="$(bash "$DETECT" "$OVERENG_BARE")"
assert_not_contains "bare .work/overengineering/ is not a ghost ref" "$oe_bare_out" "Finding shape: ghost-ref"

OVERENG_CHILD="$TEST_TMPDIR/overengineering-child.md"
cat >"$OVERENG_CHILD" <<'EOF'
# Overengineering child fixture

See .work/overengineering/feat-x/findings.md for the audit ledger.
EOF
oe_child_out="$(bash "$DETECT" "$OVERENG_CHILD")"
assert_contains "concrete child under .work/overengineering/ is a ghost ref" "$oe_child_out" "Finding shape: ghost-ref"

ENFORCEABILITY_BARE="$TEST_TMPDIR/enforceability-bare.md"
cat >"$ENFORCEABILITY_BARE" <<'EOF'
# Enforceability bare-root fixture

Proposal stubs live under .work/enforceability/ on the reviewing branch.
EOF
enf_bare_out="$(bash "$DETECT" "$ENFORCEABILITY_BARE")"
assert_not_contains "bare .work/enforceability/ is not a ghost ref" "$enf_bare_out" "Finding shape: ghost-ref"

ENFORCEABILITY_CHILD="$TEST_TMPDIR/enforceability-child.md"
cat >"$ENFORCEABILITY_CHILD" <<'EOF'
# Enforceability child fixture

See .work/enforceability/feat-x/01-syntax-pattern-rule-src.md for the proposed rung.
EOF
enf_child_out="$(bash "$DETECT" "$ENFORCEABILITY_CHILD")"
assert_contains "concrete child under .work/enforceability/ is a ghost ref" "$enf_child_out" "Finding shape: ghost-ref"

PLACEHOLDER="$TEST_TMPDIR/placeholder.md"
cat >"$PLACEHOLDER" <<'EOF'
# Placeholder fixture

.work/<slug>/PLAN.md
EOF
ph_out="$(bash "$DETECT" "$PLACEHOLDER")"
assert_not_contains "slot-variable placeholder is not a ghost ref" "$ph_out" "Finding shape: ghost-ref"

FM_FIXTURE="$TEST_TMPDIR/frontmatter.md"
cat >"$FM_FIXTURE" <<'EOF'
---
name: noisy
description: Empirically observed Path-scoped to src/** loads on Read of X
---

# Body

Body prose with no noise shapes.
EOF
fm_out="$(bash "$DETECT" "$FM_FIXTURE")"
assert_not_contains "frontmatter citation not flagged" "$fm_out" "Finding shape: citation"
assert_not_contains "frontmatter scope-meta not flagged" "$fm_out" "Finding shape: scope-meta"

PROSE_MARKER="$TEST_TMPDIR/prose-marker.md"
cat >"$PROSE_MARKER" <<'EOF'
# Prose marker fixture

Hard rules mention markdown-discipline-ignore as a substring; that must not
suppress the next paragraph.

Empirically observed after a prose mention of the marker name.
EOF
prose_out="$(bash "$DETECT" "$PROSE_MARKER")"
assert_contains "prose marker mention does not suppress citation" "$prose_out" "Finding shape: citation"

FENCE_FIXTURE="$TEST_TMPDIR/fence.md"
cat >"$FENCE_FIXTURE" <<'EOF'
# Fence fixture

```text
Empirically observed inside a fence.
Path-scoped to `src/**` in the example.
.work/foo-slice/PLAN.md
```

After the fence Empirically observed in real prose.
EOF
fence_out="$(bash "$DETECT" "$FENCE_FIXTURE")"
assert_not_contains "fenced citation not flagged" "$fence_out" "inside a fence"
assert_not_contains "fenced ghost-ref not flagged" "$fence_out" "foo-slice"
assert_contains "post-fence citation still flagged" "$fence_out" "real prose"

NESTED_FENCE="$TEST_TMPDIR/nested-fence.md"
cat >"$NESTED_FENCE" <<'EOF'
# Nested fence fixture

````markdown
An example suppression record:

```yaml
reason: "Conflicts with org policy; exception requested, tracked in #482."
```

Empirically observed inside the outer fence after the inner close.
.work/foo-slice/PLAN.md
````

After the outer fence Empirically observed in real prose.
EOF
nested_out="$(bash "$DETECT" "$NESTED_FENCE")"
assert_not_contains "content after an inner fence close stays exempt" \
  "$nested_out" "inside the outer fence"
assert_not_contains "inner-fence ticket residue is not scanned" "$nested_out" "tracked in #482"
assert_not_contains "nested-fence ghost-ref is not scanned" "$nested_out" "foo-slice"
assert_contains "prose after the true outer close still flags" "$nested_out" "real prose"

TILDE_FENCE="$TEST_TMPDIR/tilde-fence.md"
cat >"$TILDE_FENCE" <<'EOF'
# Tilde fence fixture

~~~text
Empirically observed inside a tilde fence.
~~~

After the tilde fence Empirically observed in real prose.
EOF
tilde_out="$(bash "$DETECT" "$TILDE_FENCE")"
assert_not_contains "ordinary tilde fence body stays exempt" "$tilde_out" "inside a tilde fence"
assert_contains "prose after a tilde fence still flags" "$tilde_out" "real prose"

FENCE_AFTER_PROSE="$TEST_TMPDIR/fence-after-prose.md"
cat >"$FENCE_AFTER_PROSE" <<'EOF'
<!-- marker:v1 -->
```json
{ "schema_version": "1.0" }
```
EOF
fence_after_prose_out="$(bash "$DETECT" "$FENCE_AFTER_PROSE" 2>&1)"
fence_after_prose_exit=$?
assert_exit "fence opening after prose does not abort" 0 "$fence_after_prose_exit"
assert_contains "fence opening after prose still summarizes" \
  "$fence_after_prose_out" "Summary file: $FENCE_AFTER_PROSE"
assert_not_contains "fence delimiter capture survives the negation flush" \
  "$fence_after_prose_out" "BASH_REMATCH"

HEADING_AFTER_PROSE="$TEST_TMPDIR/heading-after-prose.md"
cat >"$HEADING_AFTER_PROSE" <<'EOF'
<!-- markdownlint-disable MD056 -->
<!-- Annotation rows are single-cell paragraph asides within tables; padding
     them with empty pipes would obscure the prose. -->
# Taxonomy

Some trailing prose.
EOF
heading_after_prose_out="$(bash "$DETECT" "$HEADING_AFTER_PROSE" 2>&1)"
heading_after_prose_exit=$?
assert_exit "heading opening after prose does not abort" 0 "$heading_after_prose_exit"
assert_contains "heading opening after prose still summarizes" \
  "$heading_after_prose_out" "Summary file: $HEADING_AFTER_PROSE"
assert_not_contains "heading text capture survives the negation flush" \
  "$heading_after_prose_out" "BASH_REMATCH"

INLINE_FIXTURE="$TEST_TMPDIR/inline-code.md"
cat >"$INLINE_FIXTURE" <<'EOF'
# Inline fixture

Use `Empirically observed` as the shape name in the table.
See `.work/real-slice/PLAN.md` for the live path.
EOF
inline_out="$(bash "$DETECT" "$INLINE_FIXTURE")"
assert_not_contains "inline-code citation example not flagged" "$inline_out" "Finding shape: citation"
assert_contains "backticked live path still ghost-ref" "$inline_out" "Finding shape: ghost-ref"

SECTION_LEAK="$TEST_TMPDIR/section-leak.md"
cat >"$SECTION_LEAK" <<'EOF'
# Section leak fixture

## Sources

Was renamed to something in Sources.

# 2026-05-15 amendment

Was renamed to something after an H1 closed Sources.

### Sources

Was renamed to something under H3 Sources.
EOF
leak_out="$(bash "$DETECT" "$SECTION_LEAK")"
assert_contains "H1 closes Sources exemption and an amendment heading exempts nothing" "$leak_out" "after an H1 closed Sources"
assert_not_contains "H3 Sources is exempt" "$leak_out" "under H3 Sources"
assert_not_contains "H2 Sources body stays exempt" "$leak_out" "in Sources"

RESIDUE="$TEST_TMPDIR/prose-residue.md"
cat >"$RESIDUE" <<'EOF'
# Prose residue fixture

As you asked, this section documents the retry policy.
Per our discussion, the timeout is 30s.
Task 2 replaces the old buffering approach described below.
In this PR we switch the default to streaming.
See PR #45 for the rationale behind the ordering constraint.
Tracked in JIRA-123.
EOF
res_out="$(bash "$DETECT" "$RESIDUE")"
assert_contains "plan-reference detected" "$res_out" "Finding shape: plan-reference"
assert_contains "conversational-antecedent detected" "$res_out" "Finding shape: conversational-antecedent"
assert_contains "ticket-pr-residue detected" "$res_out" "Finding shape: ticket-pr-residue"
assert_contains "plan-reference is tier 1" "$res_out" $'Finding tier: 1\nFinding shape: plan-reference'
assert_contains "conversational-antecedent is tier 1" "$res_out" $'Finding tier: 1\nFinding shape: conversational-antecedent'
assert_contains "ticket-pr-residue is tier 2" "$res_out" $'Finding tier: 2\nFinding shape: ticket-pr-residue'
assert_contains "project-key tracker reference detected" "$res_out" "JIRA-123"
assert_contains "prose residue file summary" "$res_out" "| T1=4 T2=2 T3=0"

CARVEOUT="$TEST_TMPDIR/tracked-work.md"
cat >"$CARVEOUT" <<'EOF'
# Tracked-work fixture

- [ ] Cap the retry budget, see issue 42 for the acceptance test
- [x] Land the streaming default, see issue 43 for the acceptance test
TODO(#123): see issue 44 for the acceptance test.
Bare provenance instead: see issue 45 for the rationale.
EOF
carve_out="$(bash "$DETECT" "$CARVEOUT")"
assert_not_contains "unchecked task-list item is not ticket residue" "$carve_out" "issue 42"
assert_not_contains "checked task-list item is not ticket residue" "$carve_out" "issue 43"
assert_not_contains "tracked-work marker is not ticket residue" "$carve_out" "issue 44"
assert_contains "the same phrasing without a carve-out still flags" "$carve_out" "issue 45"

RES_EXEMPT="$TEST_TMPDIR/residue-exempt.md"
cat >"$RES_EXEMPT" <<'EOF'
# Residue exemption fixture

## Sources

See PR #45 for the rationale behind the ordering constraint.
As you asked, this footer records the provenance.

# Body resumes

As you asked, this line sits outside the exempt section.
EOF
res_ex_out="$(bash "$DETECT" "$RES_EXEMPT")"
assert_not_contains "Sources footer suppresses ticket residue" "$res_ex_out" "ordering constraint"
assert_not_contains "Sources footer suppresses conversational antecedent" "$res_ex_out" "footer records"
assert_contains "residue after the exempt section still flags" "$res_ex_out" "outside the exempt section"

RES_NEG="$TEST_TMPDIR/prose-negatives.md"
cat >"$RES_NEG" <<'EOF'
# Prose negatives fixture

As we discussed above, the resolver reads the team-tracked file only.
Scope the review to the files changed in this PR before reading further.
Budget deliberation by reversibility tier, per the planning chapter.
The template records what was planned and what was done instead.
The shape definition quotes `As you asked` as its own example.
EOF
res_neg_out="$(bash "$DETECT" "$RES_NEG")"
assert_not_contains "anaphoric cross-reference is not a conversational antecedent" \
  "$res_neg_out" "Finding shape: conversational-antecedent"
assert_not_contains "live 'in this PR' referent is not a plan reference" \
  "$res_neg_out" "Finding shape: plan-reference"
assert_contains "prose negatives file is clean" "$res_neg_out" "| T1=0 T2=0 T3=0"

ANTE_POS="$TEST_TMPDIR/antecedent-positive.md"
cat >"$ANTE_POS" <<'EOF'
# Antecedent positives fixture

As requested, retry the shard sweep three times.
As we discussed in yesterday's meeting, cap the retry budget.
As we decided in favor of streaming, the buffer is gone.
The change was requested by the operator, so the default flipped.
Fields come back as requested by the client.
EOF
ante_pos_out="$(bash "$DETECT" "$ANTE_POS")"
assert_contains "actor-less 'As requested,' flags" "$ante_pos_out" "retry the shard sweep three times"
assert_contains "'in' ahead of a conversation flags" "$ante_pos_out" "cap the retry budget"
assert_contains "'in favor of' is not a document locator" "$ante_pos_out" "the buffer is gone"
assert_not_contains "'was requested' is not the passive antecedent" "$ante_pos_out" "the default flipped"
assert_not_contains "'as requested by' attribution is not the passive antecedent" \
  "$ante_pos_out" "come back as requested"
assert_contains "antecedent positives count" "$ante_pos_out" "| T1=3 T2=0 T3=0"

ANTE_NEG="$TEST_TMPDIR/antecedent-negative.md"
cat >"$ANTE_NEG" <<'EOF'
# Antecedent exemptions fixture

As we discussed above, the resolver reads the team-tracked file only.
As we agreed Above, follower case does not decide the match.
As we decided in §3, the resolver reads the team-tracked file only.
As we decided in the ADR, the resolver reads the team-tracked file only.
As we decided in the previous section, the resolver reads it.
EOF
ante_neg_out="$(bash "$DETECT" "$ANTE_NEG")"
assert_not_contains "document locators keep the antecedent unflagged" \
  "$ante_neg_out" "Finding shape: conversational-antecedent"
assert_contains "antecedent exemptions file is clean" "$ante_neg_out" "| T1=0 T2=0 T3=0"

ANTE_PREP="$TEST_TMPDIR/antecedent-prepositions.md"
cat >"$ANTE_PREP" <<'EOF'
# Antecedent preposition fixture

As we agreed on Tuesday, the cap is 30s.
As we decided at the standup, retry three times.
As we agreed under time pressure, this is temporary.
As we decided on the ADR's recommendation, the resolver reads the team file.
The default is based on the measured timeout.
Retry count depends on the shard width.
Persist the snapshot on disk after the write.
On the other hand, keep the current default.
As we discussed above, the resolver reads the team-tracked file only.
EOF
ante_prep_out="$(bash "$DETECT" "$ANTE_PREP")"
assert_contains "'on Tuesday' is conversational residue" "$ante_prep_out" "the cap is 30s"
assert_contains "'at the standup' is conversational residue" "$ante_prep_out" "retry three times"
assert_contains "'under time pressure' is conversational residue" "$ante_prep_out" "this is temporary"
assert_not_contains "'on the ADR' is a document locator" "$ante_prep_out" "the resolver reads the team file"
assert_not_contains "anaphoric 'above' is still a blanket exemption" \
  "$ante_prep_out" "the resolver reads the team-tracked file only"
assert_not_contains "'based on' is not an antecedent" "$ante_prep_out" "measured timeout"
assert_not_contains "'depends on' is not an antecedent" "$ante_prep_out" "shard width"
assert_not_contains "'on disk' is not an antecedent" "$ante_prep_out" "after the write"
assert_not_contains "'on the other hand' is not an antecedent" "$ante_prep_out" "current default"
assert_contains "three new preposition residues and nothing else" "$ante_prep_out" "| T1=3 T2=0 T3=0"

ANTE_TICK="$TEST_TMPDIR/antecedent-inline-locator.md"
cat >"$ANTE_TICK" <<'EOF'
# Inline-code locator fixture

As we discussed on `docs/design.md`, retain the fallback.
As we decided at `§3`, keep the resolver.
As we agreed under `the ADR`, ship the narrower form.
EOF
ante_tick_out="$(bash "$DETECT" "$ANTE_TICK")"
assert_not_contains "an inline-code locator after on/at/under stays exempt" \
  "$ante_tick_out" "Finding shape: conversational-antecedent"
assert_contains "inline-code locator file is clean" "$ante_tick_out" "| T1=0 T2=0 T3=0"

CONTRACT_POS="$TEST_TMPDIR/contracted-positive.md"
cat >"$CONTRACT_POS" <<'EOF'
# Contracted actors fixture

In this PR we've already switched the default to streaming.
In this PR we’ve already switched the default to streaming.
In this commit I'm switching the default to streaming.
In this commit I’d already switched the default to streaming.
In this PR we’ll switch the default to streaming.
As we've discussed, the timeout is 30s.
As we’ve discussed, the timeout is 30s.
As we'd agreed, the timeout is 30s.
As you’d requested, the timeout is 30s.
EOF
contract_pos_out="$(bash "$DETECT" "$CONTRACT_POS")"
assert_contains "straight-apostrophe plan-reference flags" "$contract_pos_out" "Finding shape: plan-reference"
assert_contains "curly-apostrophe plan-reference flags" "$contract_pos_out" "Finding line: 4"
assert_contains "contracted 'I'm' plan-reference flags" "$contract_pos_out" "Finding line: 5"
assert_contains "curly 'I’d' plan-reference flags" "$contract_pos_out" "Finding line: 6"
assert_contains "curly 'we’ll' plan-reference flags" "$contract_pos_out" "Finding line: 7"
assert_contains "contracted antecedent flags" "$contract_pos_out" "Finding shape: conversational-antecedent"
assert_contains "curly-apostrophe antecedent flags" "$contract_pos_out" "Finding line: 9"
assert_contains "'we'd agreed' antecedent flags" "$contract_pos_out" "Finding line: 10"
assert_contains "curly 'you’d requested' antecedent flags" "$contract_pos_out" "Finding line: 11"
assert_contains "every contracted actor line flags" "$contract_pos_out" "| T1=9 T2=0 T3=0"

CONTRACT_FOLLOWER="$TEST_TMPDIR/contracted-follower.md"
cat >"$CONTRACT_FOLLOWER" <<'EOF'
# Contracted follower fixture

As we've discussed above, the resolver reads the team-tracked file only.
As we’ve decided in §3, the resolver reads the team-tracked file only.
As we'd agreed in the ADR, the resolver reads the team-tracked file only.
EOF
contract_fol_out="$(bash "$DETECT" "$CONTRACT_FOLLOWER")"
assert_not_contains "anaphoric follower still stands a contracted antecedent down" \
  "$contract_fol_out" "Finding shape: conversational-antecedent"
assert_contains "contracted follower file is clean" "$contract_fol_out" "| T1=0 T2=0 T3=0"

CONTRACT_NEG="$TEST_TMPDIR/contracted-negative.md"
cat >"$CONTRACT_NEG" <<'EOF'
# Contracted negatives fixture

Do it as you're asked to, then record the result.
Do it as you’re asked to, then record the result.
Scope the review to the files we've changed in this PR before reading further.
The weave is the same as we'd expect from the sibling detector.
EOF
contract_neg_out="$(bash "$DETECT" "$CONTRACT_NEG")"
assert_not_contains "\"as you're asked\" passive is not an antecedent" \
  "$contract_neg_out" "Finding shape: conversational-antecedent"
assert_not_contains "contracted actor after a live 'in this PR' referent is not a plan reference" \
  "$contract_neg_out" "Finding shape: plan-reference"
assert_contains "contracted negatives file is clean" "$contract_neg_out" "| T1=0 T2=0 T3=0"

CHUNK_A="$TEST_TMPDIR/chunk-a.md"
CHUNK_B="$TEST_TMPDIR/chunk-b.md"
CHUNK_C="$TEST_TMPDIR/chunk-c.md"
printf '# a\n\nEmpirically observed in chunk-a.\n' >"$CHUNK_A"
printf '# b\n\nEmpirically observed in chunk-b.\n' >"$CHUNK_B"
printf '# c\n\nEmpirically observed in chunk-c.\n' >"$CHUNK_C"
chunk_out="$(bash "$DETECT" --offset 1 --limit 1 "$CHUNK_A" "$CHUNK_B" "$CHUNK_C")"
assert_contains "chunk selects middle file only" "$chunk_out" "Summary file: $CHUNK_B"
assert_not_contains "chunk skips earlier file" "$chunk_out" "Summary file: $CHUNK_A"
assert_not_contains "chunk skips later file" "$chunk_out" "Summary file: $CHUNK_C"
assert_contains "chunk still emits findings for selected file" "$chunk_out" "chunk-b"

bad_chunk_exit=0
bash "$DETECT" --offset -1 "$CLEAN" >/dev/null 2>&1 || bad_chunk_exit=$?
assert_exit "negative --offset exits 2" 2 "$bad_chunk_exit"

PORC_REPO="$TEST_TMPDIR/porcelain-repo"
init_fixture_repo "$PORC_REPO"

fixture_landed() {
  grep -qF -- "$2" < <(git -C "$1" status --porcelain -z 2>/dev/null | tr '\0' '\n')
}

printf '# plain\n\nEmpirically observed in the plain file.\n' >"$PORC_REPO/plain.md"

printf '# arrow\n\nEmpirically observed in the arrow file.\n' >"$PORC_REPO/notes -> draft.md" 2>/dev/null || true
if fixture_landed "$PORC_REPO" 'notes -> draft.md'; then
  porc_out="$(cd "$PORC_REPO" && bash "$DETECT" 2>/dev/null)"
  assert_contains "untracked path containing ' -> ' is not split as a rename" "$porc_out" "notes -> draft.md"
else
  # discriminating-skip-ok: regression guard for #3171's arrow gate, not a #3164
  find "$PORC_REPO" -maxdepth 1 -name '*draft.md' -delete 2>/dev/null
  skip_case "filesystem rejects an arrow in a filename"
fi

porc_out="$(cd "$PORC_REPO" && bash "$DETECT" 2>/dev/null)"
assert_contains "ordinary untracked path still discovered" "$porc_out" "plain.md"

printf '# renamed\n\nEmpirically observed in the renamed file.\n' >"$PORC_REPO/before.md"
git -C "$PORC_REPO" add before.md
git -C "$PORC_REPO" commit -qm 'seed rename fixture'
git -C "$PORC_REPO" mv before.md after.md
rename_out="$(cd "$PORC_REPO" && bash "$DETECT" 2>/dev/null)"
assert_contains "rename record resolves to the new path" "$rename_out" "after.md"
assert_not_contains "rename record does not keep the old path" "$rename_out" "before.md"

printf '# backslash\n\nEmpirically observed in the backslash file.\n' >"$PORC_REPO/back\\-slash.md" 2>/dev/null || true
if fixture_landed "$PORC_REPO" 'back\-slash.md'; then
  bs_out="$(cd "$PORC_REPO" && bash "$DETECT" 2>/dev/null)"
  assert_contains "backslash path is unescaped and discovered" "$bs_out" 'back\-slash.md'
else
  # discriminating-skip-ok: regression guard for #3171's `\\` unescape, not a
  find "$PORC_REPO" -maxdepth 1 -name '*slash.md' -delete 2>/dev/null
  skip_case "filesystem rejects a backslash in a filename"
fi

NEG="$TEST_TMPDIR/negation.md"
cat >"$NEG" <<'EOF'
# Negation fixture

Do not use markdown in your response.

Never call the tool directly.

Avoid restating the rule in the body.

The agent must not emit a bare summary.
EOF
neg_out="$(bash "$DETECT" "$NEG")"
assert_contains "bare prohibition is a negation finding" "$neg_out" "Finding shape: negation"
assert_contains "negation is Tier 2 (its treatment includes an edit)" "$neg_out" "Finding tier: 2"
neg_count="$(count_negations "$neg_out")"
assert_contains "only the three IMPERATIVE prohibitions flag" "count=$neg_count" "count=3"
assert_not_contains "a subject-led prohibition is out of scope" "$neg_out" "must not emit a bare summary"

PAIRED="$TEST_TMPDIR/negation-paired.md"
cat >"$PAIRED" <<'EOF'
# Paired fixture

Do not use markdown; instead compose smoothly flowing prose paragraphs.

Never hardcode the roster — prefer a category citation.

Use a durable pointer in place of a slice path.

Report the cause rather than the symptom.
EOF
paired_out="$(bash "$DETECT" "$PAIRED")"
assert_not_contains "a paired positive suppresses the finding" "$paired_out" "Finding shape: negation"

BARE_IMP="$TEST_TMPDIR/negation-bare-imperative.md"
cat >"$BARE_IMP" <<'EOF'
# Bare-imperative pairing fixture

Never confirm a load-bearing deletion from this context — delegate to a fresh, non-fork subagent that has not seen the doc.

Never emit a bare summary — just mark the row.

Do not use markdown; compose flowing prose.

Never confirm the deletion: ask a fresh subagent.
EOF
bare_imp_out="$(bash "$DETECT" "$BARE_IMP")"
assert_not_contains "a bare imperative after an em-dash suppresses the finding" \
  "$bare_imp_out" "Finding shape: negation"

BARE_IMP_NEG="$TEST_TMPDIR/negation-bare-imperative-neg.md"
cat >"$BARE_IMP_NEG" <<'EOF'
# Bare-imperative still-a-finding fixture

Never confirm a load-bearing deletion from this context.

Never emit a bare summary — because the log is huge.

Never emit a bare summary, just.
EOF
bare_imp_neg_out="$(bash "$DETECT" "$BARE_IMP_NEG")"
bare_imp_neg_count="$(count_negations "$bare_imp_neg_out")"
assert_contains "unpaired and function-word clauses still flag" \
  "count=$bare_imp_neg_count" "count=3"

BARE_IMP_TWO="$TEST_TMPDIR/negation-two-prohibitions.md"
cat >"$BARE_IMP_TWO" <<'EOF'
# Two-prohibition fixture

Never call the tool directly; avoid invoking its wrapper.
EOF
bare_imp_two_out="$(bash "$DETECT" "$BARE_IMP_TWO")"
assert_contains "a second prohibition is not a paired positive" \
  "$bare_imp_two_out" "Finding shape: negation"

GUARD="$TEST_TMPDIR/negation-guardrail.md"
cat >"$GUARD" <<'EOF'
# Guardrail fixture

Never commit a secret to the repository.

Do not force-push to a shared branch.

Never run rm -rf against a production checkout.

Do not rewrite history on someone else's branch.

Never log a credential or an api key.
EOF
guard_out="$(bash "$DETECT" "$GUARD")"
assert_not_contains "hard guardrails are never flagged" "$guard_out" "Finding shape: negation"

GUARD_TICKS="$TEST_TMPDIR/negation-guardrail-ticks.md"
cat >"$GUARD_TICKS" <<'EOF'
# Guardrail-in-backticks fixture

Never pass `--force` to that command.
EOF
gt_out="$(bash "$DETECT" "$GUARD_TICKS")"
assert_not_contains "a backticked guardrail marker still carves out" "$gt_out" "Finding shape: negation"

EXAMPLE="$TEST_TMPDIR/negation-example.md"
cat >"$EXAMPLE" <<'EOF'
# Worked-example fixture

Do not use markdown -> compose flowing prose paragraphs.
EOF
ex_out="$(bash "$DETECT" "$EXAMPLE")"
assert_not_contains "a worked example is not a finding" "$ex_out" "Finding shape: negation"

NEG_FM="$TEST_TMPDIR/negation-frontmatter.md"
cat >"$NEG_FM" <<'EOF'
---
description: "Do not use markdown. Never call the tool directly."
---

# Frontmatter fixture

Body prose with no prohibition at all.
EOF
fm_out="$(bash "$DETECT" "$NEG_FM")"
assert_not_contains "frontmatter prohibitions never flag" "$fm_out" "Finding shape: negation"

NEG_SUBSTR="$TEST_TMPDIR/negation-substrings.md"
cat >"$NEG_SUBSTR" <<'EOF'
# Substring-collision fixture

Do not preferentially select the first item.

Do not send it to the secretary.

Never tokenize the payload by hand.
EOF
substr_out="$(bash "$DETECT" "$NEG_SUBSTR")"
substr_count="$(count_negations "$substr_out")"
assert_contains "a longer word never satisfies a withholding marker" "count=$substr_count" "count=3"

NEG_DONUT="$TEST_TMPDIR/negation-donut.md"
cat >"$NEG_DONUT" <<'EOF'
# Contraction fixture

Choose a donut for breakfast.

The shouldnt token is not a contraction either.
EOF
donut_out="$(bash "$DETECT" "$NEG_DONUT")"
assert_not_contains "a word containing the contraction letters is not a prohibition" "$donut_out" "Finding shape: negation"

APOS="$TEST_TMPDIR/negation-apostrophe.md"
cat >"$APOS" <<'EOF'
# Apostrophe fixture

Don't add a preamble.
EOF
apos_out="$(bash "$DETECT" "$APOS")"
assert_contains "a real contraction still flags" "$apos_out" "Finding shape: negation"

NEG_MARKER="$TEST_TMPDIR/negation-marker.md"
cat >"$NEG_MARKER" <<'EOF'
# Marker fixture

Never commit a secret. Do not use markdown.
EOF
marker_out="$(bash "$DETECT" "$NEG_MARKER")"
assert_contains "marker comes from the triggering sentence" "$marker_out" "Finding marker: do not"
assert_not_contains "marker is not the carved-out sentence's" "$marker_out" "Finding marker: never"

NEG_ABBREV="$TEST_TMPDIR/negation-abbrev.md"
cat >"$NEG_ABBREV" <<'EOF'
# Abbreviation fixture

Never store an api key, e.g. a deploy token, in the repo. Do not use markdown.
EOF
abbrev_out="$(bash "$DETECT" "$NEG_ABBREV")"
assert_contains "a guardrail word in an earlier clause cannot suppress a later prohibition" \
  "$abbrev_out" "Finding shape: negation"
assert_contains "and the marker is the later sentence's" "$abbrev_out" "Finding marker: do not"

NEG_SAME="$TEST_TMPDIR/negation-same-sentence.md"
cat >"$NEG_SAME" <<'EOF'
# Same-sentence guardrail fixture

Never commit a credential to the repository.
EOF
same_out="$(bash "$DETECT" "$NEG_SAME")"
assert_not_contains "a same-sentence guardrail still carves out" "$same_out" "Finding shape: negation"

NEG_SCOPE="$TEST_TMPDIR/negation-scope.md"
cat >"$NEG_SCOPE" <<'EOF'
# Scope fixture

The config never loads on a cold start.

Older versions do not support this flag.

The scanner should not be confused with a linter.

Prefer a runtime derivation; never hardcode the roster.

| Do not use markdown. | rewrite to the positive |
EOF
scope_out="$(bash "$DETECT" "$NEG_SCOPE")"
assert_not_contains "descriptive prose and mid-sentence cues are out of scope" \
  "$scope_out" "Finding shape: negation"

NEG_FORMS="$TEST_TMPDIR/negation-forms.md"
cat >"$NEG_FORMS" <<'EOF'
# Imperative forms fixture

Do not use markdown in your response.

- Never call the tool directly.

**Avoid restating the rule in the body.**

> Do not emit a bare summary.
EOF
forms_out="$(bash "$DETECT" "$NEG_FORMS")"
forms_count="$(count_negations "$forms_out")"
assert_contains "plain, list, bolded and blockquoted imperatives all still flag" \
  "count=$forms_count" "count=4"

NEG_WRAP_PAIRED="$TEST_TMPDIR/negation-wrap-paired.md"
cat >"$NEG_WRAP_PAIRED" <<'EOF'
# Wrapped paired fixture

Do not use markdown;
compose flowing prose instead.
EOF
wrap_paired_out="$(bash "$DETECT" "$NEG_WRAP_PAIRED")"
assert_not_contains "a wrapped sentence with its positive on the next line is not flagged" \
  "$wrap_paired_out" "Finding shape: negation"

NEG_WRAP_BARE="$TEST_TMPDIR/negation-wrap-bare.md"
cat >"$NEG_WRAP_BARE" <<'EOF'
# Wrapped bare fixture

Do not use markdown
in the summary body.
EOF
wrap_bare_out="$(bash "$DETECT" "$NEG_WRAP_BARE")"
assert_contains "a wrapped sentence with no positive is flagged" \
  "$wrap_bare_out" "Finding shape: negation"
assert_contains "and is attributed to the first line of the sentence" \
  "$wrap_bare_out" $'Finding shape: negation\nFinding line: 3'

NEG_WRAP_CTRL="$TEST_TMPDIR/negation-wrap-control.md"
cat >"$NEG_WRAP_CTRL" <<'EOF'
# Unwrapped control

Never emit a bare summary.
EOF
wrap_ctrl_out="$(bash "$DETECT" "$NEG_WRAP_CTRL")"
assert_contains "an unwrapped imperative still flags" \
  "$wrap_ctrl_out" "Finding shape: negation"

LINE_SCOPED="$TEST_TMPDIR/negation-line-scoped-sibling.md"
cat >"$LINE_SCOPED" <<'EOF'
# Line-scoped sibling fixture

Empirically
observed inside a wrap that would match if joined.
EOF
line_scoped_out="$(bash "$DETECT" "$LINE_SCOPED")"
assert_not_contains "citation does not accumulate across a soft wrap" \
  "$line_scoped_out" "Finding shape: citation"

NEG_FENCE_WRAP="$TEST_TMPDIR/negation-fence-wrap.md"
cat >"$NEG_FENCE_WRAP" <<'EOF'
# Fence-bounded wrap

```text
Do not use markdown
in the fenced body.
```

Do not use markdown
in the summary body.
EOF
fence_wrap_out="$(bash "$DETECT" "$NEG_FENCE_WRAP")"
fence_wrap_count="$(count_negations "$fence_wrap_out")"
assert_contains "a fenced wrap is skipped and the body wrap still flags once" \
  "count=$fence_wrap_count" "count=1"
assert_contains "the body wrap is attributed past the fence" \
  "$fence_wrap_out" $'Finding shape: negation\nFinding line: 8'

NEG_IGNORE_WRAP="$TEST_TMPDIR/negation-ignore-wrap.md"
cat >"$NEG_IGNORE_WRAP" <<'EOF'
# Opt-out-bounded wrap

<!-- markdown-discipline-ignore -->
Do not use markdown
in the ignored paragraph.

Do not use markdown
in the summary body.
EOF
ignore_wrap_out="$(bash "$DETECT" "$NEG_IGNORE_WRAP")"
ignore_wrap_count="$(count_negations "$ignore_wrap_out")"
assert_contains "an ignored wrap is skipped and the body wrap still flags once" \
  "count=$ignore_wrap_count" "count=1"

NEG_TWO_WRAP="$TEST_TMPDIR/negation-two-in-paragraph.md"
cat >"$NEG_TWO_WRAP" <<'EOF'
# Two-sentence paragraph

Do not use markdown.
Never include XML.
EOF
two_wrap_out="$(bash "$DETECT" "$NEG_TWO_WRAP")"
two_wrap_count="$(count_negations "$two_wrap_out")"
assert_contains "each imperative sentence in a paragraph flags" \
  "count=$two_wrap_count" "count=2"
assert_contains "the first sentence is attributed to its own line" \
  "$two_wrap_out" $'Finding shape: negation\nFinding line: 3'
assert_contains "the second sentence is attributed to its own line" \
  "$two_wrap_out" $'Finding shape: negation\nFinding line: 4'

NEG_DUP="$TEST_TMPDIR/negation-duplicate-sentences.md"
cat >"$NEG_DUP" <<'EOF'
# Duplicate-sentence paragraph

Do not use markdown.
Do not use markdown.
EOF
dup_out="$(bash "$DETECT" "$NEG_DUP")"
dup_lines="$(printf '%s\n' "$dup_out" | awk '/^Finding shape: negation$/{getline; if($1=="Finding" && $2=="line:") print $3}')"
assert_contains "identical later sentence keeps its own line" \
  "$(printf '%s' "$dup_lines")" $'3\n4'

NEG_LIST_SIBLING="$TEST_TMPDIR/negation-list-siblings.md"
cat >"$NEG_LIST_SIBLING" <<'EOF'
# List-sibling fixture

- Do not use markdown
- Prefer HTML.
EOF
list_sib_out="$(bash "$DETECT" "$NEG_LIST_SIBLING")"
assert_contains "a later list item cannot pair an earlier item" \
  "$list_sib_out" "Finding shape: negation"

NEG_TICK_ATTR="$TEST_TMPDIR/negation-tick-attr.md"
cat >"$NEG_TICK_ATTR" <<'EOF'
# Tick attribution fixture

Use `foo`.
Do not use markdown.
EOF
tick_attr_out="$(bash "$DETECT" "$NEG_TICK_ATTR")"
assert_contains "attribution ignores earlier inline backticks" \
  "$tick_attr_out" $'Finding shape: negation\nFinding line: 4'

NEG_ORDER="$TEST_TMPDIR/negation-order.md"
cat >"$NEG_ORDER" <<'EOF'
# Order fixture

Do not use markdown
in the summary. Empirically observed later.
EOF
order_out="$(bash "$DETECT" "$NEG_ORDER")"
order_shapes="$(printf '%s\n' "$order_out" | awk '/^Finding shape:/{print $3}')"
assert_contains "findings print in line-number order" \
  "$(printf '%s' "$order_shapes")" $'negation\ncitation'

NEG_SENTGATE="$TEST_TMPDIR/negation-sentence-gate.md"
cat >"$NEG_SENTGATE" <<'EOF'
# Per-sentence fixture

Do not use markdown; instead use HTML. Older versions do not support SVG.
EOF
sentgate_out="$(bash "$DETECT" "$NEG_SENTGATE")"
assert_not_contains "a descriptive later sentence cannot ride an imperative opener" \
  "$sentgate_out" "Finding shape: negation"

NEG_TWO="$TEST_TMPDIR/negation-two-imperatives.md"
cat >"$NEG_TWO" <<'EOF'
# Two-imperative fixture

Never commit a secret. Do not use markdown.
EOF
two_out="$(bash "$DETECT" "$NEG_TWO")"
assert_contains "an imperative later sentence still selects" "$two_out" "Finding shape: negation"
assert_contains "and reports its own marker" "$two_out" "Finding marker: do not"

NEG_MARKERS="$TEST_TMPDIR/negation-markers.md"
cat >"$NEG_MARKERS" <<'EOF'
# Marker fixture

1. Do not use markdown.

2) Never call the tool directly.

- [ ] Avoid restating the rule in the body.

- [x] Do not emit a bare summary.
EOF
markers_out="$(bash "$DETECT" "$NEG_MARKERS")"
markers_count="$(count_negations "$markers_out")"
assert_contains "both ordered-list delimiters and both checkbox states reach the cue" \
  "count=$markers_count" "count=4"

SKILL_MD="$SCRIPT_DIR/../SKILL.md"
if [[ -f "$SKILL_MD" ]]; then
  skill_grep="$(sed -n 's/^- Uncommitted \.md files.*| \(grep [^|]*\) | head.*/\1/p' "$SKILL_MD")"
  if [[ -n "$skill_grep" ]]; then
    skill_out="$(cd "$PORC_REPO" && eval "git status --porcelain 2>/dev/null | $skill_grep")"
    if fixture_landed "$PORC_REPO" 'notes -> draft.md'; then
      assert_contains "SKILL.md preview keeps a quoted .md path" "$skill_out" 'notes -> draft.md'
    else
      # discriminating-skip-ok: covers 0.20.1's preview grep, not this change; the
      skip_case "filesystem rejects an arrow in a filename (SKILL.md preview parity)"
    fi
    assert_contains "SKILL.md preview still keeps an ordinary .md path" "$skill_out" 'plain.md'
  else
    fail "SKILL.md preview grep is extractable" "a grep expression" "no match in $SKILL_MD"
  fi
else
  fail "SKILL.md exists for the parity check" "$SKILL_MD" "missing"
fi

ESC_REPO="$TEST_TMPDIR/porcelain-escapes-repo"
init_fixture_repo "$ESC_REPO"

nonascii_name='café.md'
printf '# non-ascii\n\nEmpirically observed in the non-ASCII file.\n' >"$ESC_REPO/$nonascii_name"
printf '# spaced\n\nEmpirically observed in the spaced file.\n' >"$ESC_REPO/spaced name.md"

esc_discriminators=0

esc_out="$(cd "$ESC_REPO" && bash "$DETECT" 2>/dev/null)"
if fixture_landed "$ESC_REPO" "$nonascii_name"; then
  assert_contains "octal-escaped non-ASCII path is discovered" "$esc_out" "$nonascii_name"
  esc_discriminators=$((esc_discriminators + 1))
else
  # discriminating-skip-ok: the control-byte case below proves the same escape
  find "$ESC_REPO" -maxdepth 1 -name '*.md' ! -name 'spaced name.md' -delete 2>/dev/null
  skip_case "filesystem rejects a non-ASCII byte in a filename"
fi
assert_contains "quoted spaced path is still discovered" "$esc_out" "spaced name.md"

tab_name="$(printf 'tab\there.md')"
printf '# tab\n\nEmpirically observed in the tab file.\n' >"$ESC_REPO/$tab_name" 2>/dev/null || true
if fixture_landed "$ESC_REPO" "$tab_name"; then
  tab_out="$(cd "$ESC_REPO" && bash "$DETECT" 2>/dev/null)"
  assert_contains "octal-escaped control-byte path is discovered" "$tab_out" "$tab_name"
  esc_discriminators=$((esc_discriminators + 1))
else
  # discriminating-skip-ok: the non-ASCII case above proves the same escape
  find "$ESC_REPO" -maxdepth 1 -name '*here.md' -delete 2>/dev/null
  skip_case "filesystem rejects a tab in a filename"
fi

if [[ "$esc_discriminators" -eq 0 ]]; then
  fail_discriminating_skip "no octal-escaped fixture landed — #3164's proving coverage did not run"
fi

printf '# origin\n\nEmpirically observed in the origin file.\n' >"$ESC_REPO/origin.md"
git -C "$ESC_REPO" add origin.md
git -C "$ESC_REPO" commit -qm 'seed escaped-rename fixture'
git -C "$ESC_REPO" mv origin.md "$nonascii_name-renamed.md"
if fixture_landed "$ESC_REPO" "$nonascii_name-renamed.md"; then
  esc_rename_out="$(cd "$ESC_REPO" && bash "$DETECT" 2>/dev/null)"
  assert_contains "escaped rename resolves to the new path" "$esc_rename_out" "$nonascii_name-renamed.md"
else
  # discriminating-skip-ok: same escape class as the untracked cases above, which
  skip_case "filesystem rejects a non-ASCII byte in a renamed filename"
fi

RENAME_REPO="$TEST_TMPDIR/rename-origin-repo"
init_fixture_repo "$RENAME_REPO"
printf '# secret\n\nEmpirically observed in the secret file.\n' >"$RENAME_REPO/secret.md"
printf '# abc\n\nEmpirically observed in the abc file.\n' >"$RENAME_REPO/abcsecret.md"
git -C "$RENAME_REPO" add secret.md abcsecret.md
git -C "$RENAME_REPO" commit -qm 'seed rename-origin collision fixture'
git -C "$RENAME_REPO" mv abcsecret.md moved.md
rename_origin_out="$(cd "$RENAME_REPO" && bash "$DETECT" 2>/dev/null)"
assert_contains "rename resolves to the new path" "$rename_origin_out" "Summary file: moved.md"
assert_not_contains "rename origin is consumed, not sliced into a clean committed file" "$rename_origin_out" "Summary file: secret.md"

NL_REPO="$TEST_TMPDIR/newline-name-repo"
init_fixture_repo "$NL_REPO"
nl_name="$(printf 'new\nline.md')"
printf '# newline\n\nEmpirically observed in the newline file.\n' >"$NL_REPO/$nl_name" 2>/dev/null || true
if fixture_landed "$NL_REPO" "$nl_name"; then
  nl_out="$(cd "$NL_REPO" && bash "$DETECT" 2>/dev/null)"
  assert_contains "newline-bearing path survives sort/dedup" "$nl_out" "Empirically observed in the newline file"
else
  # discriminating-skip-ok: the tab and non-ASCII cases already prove the
  skip_case "filesystem rejects a newline in a filename"
fi

RECALL="$SCRIPT_DIR/../evals/fixtures/recall-paraphrases.md"
recall_out="$(bash "$DETECT" "$RECALL" 2>/dev/null)"
assert_contains "off-level why-this-file-exists is preamble" "$recall_out" "Finding shape: preamble"
assert_contains "Motivation heading is preamble" "$recall_out" "Motivation"
assert_contains "Renamed from is citation" "$recall_out" "Finding shape: citation"
assert_contains "Renamed from excerpt" "$recall_out" "Renamed from foo to bar"
assert_contains "table slash-command is enum-list" "$recall_out" "Finding shape: enum-list"
assert_contains "table /net-audit excerpt" "$recall_out" "/net-audit"
assert_contains "bold roster is enum-list" "$recall_out" "Agent config"
assert_not_contains "recall fixture is not a no-targets run" "$recall_out" "status: no-targets"

PREAMBLE_H3="$TEST_TMPDIR/preamble-h3.md"
printf '%s\n' '### Why this file exists' >"$PREAMBLE_H3"
preamble_h3_out="$(bash "$DETECT" "$PREAMBLE_H3")"
assert_contains "H3 why-this-file-exists flags" "$preamble_h3_out" "Finding shape: preamble"

MOTIVATION="$TEST_TMPDIR/motivation.md"
printf '%s\n' '## Motivation' >"$MOTIVATION"
motivation_out="$(bash "$DETECT" "$MOTIVATION")"
assert_contains "Motivation heading flags" "$motivation_out" "Finding shape: preamble"

RENAMED="$TEST_TMPDIR/renamed.md"
printf '%s\n' 'Renamed from foo to bar.' >"$RENAMED"
renamed_out="$(bash "$DETECT" "$RENAMED")"
assert_contains "Renamed from flags as citation" "$renamed_out" "Finding shape: citation"

TABLE="$TEST_TMPDIR/table.md"
# shellcheck disable=SC2016  # literal backticks belong in the fixture text
printf '%s\n' '| Consumer | Role |' '|---|---|' '| `/net-audit` | scans |' >"$TABLE"
table_out="$(bash "$DETECT" "$TABLE")"
assert_contains "table consumer row flags as enum-list" "$table_out" "Finding shape: enum-list"
assert_not_contains "table separator is not a finding excerpt" "$table_out" "Finding excerpt: |---|"

TABLE_PATH="$TEST_TMPDIR/table-path.md"
printf '%s\n' '| File | Role |' '|---|---|' '| plugins/foo/SKILL.md | reads it |' >"$TABLE_PATH"
table_path_out="$(bash "$DETECT" "$TABLE_PATH")"
assert_not_contains "table repository path is not enum-list" "$table_path_out" "Finding shape: enum-list"

PLUGINS_NOUN="$TEST_TMPDIR/plugins-noun.md"
printf '%s\n' 'The following three plugins consume this rule.' >"$PLUGINS_NOUN"
plugins_out="$(bash "$DETECT" "$PLUGINS_NOUN")"
assert_contains "following N plugins is enum-list" "$plugins_out" "Finding shape: enum-list"

BOLD_ROSTER="$TEST_TMPDIR/bold-roster.md"
printf '%s\n' '- **Agent config** — personal override' >"$BOLD_ROSTER"
bold_out="$(bash "$DETECT" "$BOLD_ROSTER")"
assert_contains "bold roster flags as enum-list" "$bold_out" "Finding shape: enum-list"

missing_out="$(bash "$DETECT" "$TEST_TMPDIR/does-not-exist.md" 2>/dev/null)"
assert_contains "missing file prints status: no-targets on stdout" "$missing_out" "status: no-targets"
EMPTY_DIR="$TEST_TMPDIR/empty-dir"
mkdir -p "$EMPTY_DIR"
empty_dir_out="$(bash "$DETECT" "$EMPTY_DIR" 2>/dev/null)"
assert_contains "empty dir prints status: no-targets on stdout" "$empty_dir_out" "status: no-targets"
assert_not_contains "clean scanned file is not no-targets" "$clean_out" "status: no-targets"

ORIGIN="$SCRIPT_DIR/../evals/fixtures/origin-notes.md"
origin_out="$(bash "$DETECT" "$ORIGIN" 2>/dev/null)"
assert_contains "origin note flags as citation" "$origin_out" "Finding shape: citation"
assert_contains "parenthesized ported-from flags" "$origin_out" "(ported from the melodic-software dotfiles profile)"
assert_contains "merged-date flags" "$origin_out" "Merged 2026-07-24 from dot_bashrc"
assert_contains "added-date flags" "$origin_out" "Added 2026-08-10 while wiring"
assert_contains "copied-from flags" "$origin_out" "Copied from the provisioning repo"
assert_contains "backported-date flags" "$origin_out" "Backported 2026-09-01 from main"
assert_contains "five citations and nothing else" "$origin_out" "T1=5 T2=0 T3=0"
assert_not_contains "freshness stamp is not a citation" "$origin_out" "verified 2026-09-03"
assert_not_contains "why-sentence is not a citation" "$origin_out" "Must stay ordered"
assert_not_contains "bare date is not a citation" "$origin_out" "Finding excerpt: 2026-08-10"
assert_not_contains "mid-sentence copied-from in prose is not a citation" "$origin_out" "The data was copied"
assert_not_contains "linked attribution is not a citation" "$origin_out" "the upstream guide"
assert_not_contains "origin note under ## Sources is exempt" "$origin_out" "Finding line: 25"
assert_not_contains "origin note under ## History is exempt" "$origin_out" "Finding line: 29"
assert_not_contains "origin fixture is not a no-targets run" "$origin_out" "status: no-targets"

COPIED_PROSE="$TEST_TMPDIR/copied-prose.md"
printf '%s\n' 'The data was copied from the upstream table before the join runs.' >"$COPIED_PROSE"
copied_prose_out="$(bash "$DETECT" "$COPIED_PROSE")"
assert_not_contains "mid-sentence copied from is not a citation" "$copied_prose_out" "Finding shape: citation"

BULLET_ORIGIN="$TEST_TMPDIR/bullet-origin.md"
printf '%s\n' '- Copied from the provisioning repo.' >"$BULLET_ORIGIN"
bullet_origin_out="$(bash "$DETECT" "$BULLET_ORIGIN")"
assert_contains "bulleted origin note is a citation" "$bullet_origin_out" "Finding shape: citation"

LINKED_ORIGIN="$TEST_TMPDIR/linked-origin.md"
printf '%s\n' '- Adapted from [the upstream guide](https://example.com/guide).' >"$LINKED_ORIGIN"
linked_origin_out="$(bash "$DETECT" "$LINKED_ORIGIN")"
assert_not_contains "linked origin pointer is not a citation" "$linked_origin_out" "Finding shape: citation"

INDENT_ORIGIN="$TEST_TMPDIR/indent-origin.md"
printf '%s\n' '   Ported from the upstream repo.' >"$INDENT_ORIGIN"
indent_origin_out="$(bash "$DETECT" "$INDENT_ORIGIN")"
assert_not_contains "plain indentation is not a prose clause opener" "$indent_origin_out" "Finding shape: citation"

BACKSLASH_ORIGIN="$TEST_TMPDIR/backslash-origin.md"
printf '%s\n' 'Cache helper\ copied from the dotfiles profile.' >"$BACKSLASH_ORIGIN"
backslash_origin_out="$(bash "$DETECT" "$BACKSLASH_ORIGIN")"
assert_not_contains "a backslash is not a prose clause opener" "$backslash_origin_out" "Finding shape: citation"

REFLINK_ORIGIN="$TEST_TMPDIR/reflink-origin.md"
printf '%s\n' 'Adapted from [the upstream guide][1].' >"$REFLINK_ORIGIN"
reflink_origin_out="$(bash "$DETECT" "$REFLINK_ORIGIN")"
assert_not_contains "a reference-style link stands the origin cue down" "$reflink_origin_out" "Finding shape: citation"

STAMPS="$TEST_TMPDIR/stamps.md"
printf '%s\n' 'Checked 2026-09-03 against v2.1.259' 'Confirmed 2026-09-03 against v2.1.259' 'As of 2026-09-03 the flag is still required' 'Last updated 2026-09-03' >"$STAMPS"
stamps_out="$(bash "$DETECT" "$STAMPS")"
assert_not_contains "no stamp verb reads as a citation" "$stamps_out" "Finding shape: citation"

TERM_PROSE="$TEST_TMPDIR/terminator-prose.md"
printf '%s\n' 'Ported fromage is a cheese.' 'Added 2026-09-011 to the list.' 'Added 2026-09-01x to the list.' >"$TERM_PROSE"
term_prose_out="$(bash "$DETECT" "$TERM_PROSE")"
assert_contains "the prose origin cues need the same terminator" "$term_prose_out" "T1=0 T2=0 T3=0"

DT_PROSE="$TEST_TMPDIR/datetime-prose.md"
printf '%s\n\n%s\n' 'Added 2026-09-01T12:00 from the vendor feed.' 'Merged 2026-09-01T12:00:00Z from the vendor feed.' >"$DT_PROSE"
dt_prose_out="$(bash "$DETECT" "$DT_PROSE")"
assert_contains "an ISO-8601 datetime is still a citation" "$dt_prose_out" "T1=2 T2=0 T3=0"

RENAMED_LINKED="$TEST_TMPDIR/renamed-linked.md"
printf '%s\n' 'Renamed from foo to bar, per [the ADR](https://example.com/adr).' >"$RENAMED_LINKED"
renamed_linked_out="$(bash "$DETECT" "$RENAMED_LINKED")"
assert_contains "the link stand-down does not reach the existing cues" "$renamed_linked_out" "Finding shape: citation"

mkdir -p "$TEST_TMPDIR/owned/skills/demo" "$TEST_TMPDIR/owned/agents" "$TEST_TMPDIR/owned/docs"
OWNED_LINE='See PR #1234 for why.'
printf '%s\n' "$OWNED_LINE" >"$TEST_TMPDIR/owned/skills/demo/SKILL.md"
printf '%s\n' "$OWNED_LINE" >"$TEST_TMPDIR/owned/agents/worker.md"
printf '%s\n' "$OWNED_LINE" >"$TEST_TMPDIR/owned/docs/foo.md"
owned_skill_out="$(bash "$DETECT" "$TEST_TMPDIR/owned/skills/demo/SKILL.md")"
assert_not_contains "SKILL.md history note is left to /skill-quality:check" "$owned_skill_out" "Finding shape: ticket-pr-residue"
owned_agent_out="$(bash "$DETECT" "$TEST_TMPDIR/owned/agents/worker.md")"
assert_not_contains "agents/*.md history note is left to /harness-config:audit-instructions" "$owned_agent_out" "Finding shape: ticket-pr-residue"
owned_doc_out="$(bash "$DETECT" "$TEST_TMPDIR/owned/docs/foo.md")"
assert_contains "the same line in docs/foo.md still flags" "$owned_doc_out" "Finding shape: ticket-pr-residue"

OTHER_LINE='As you asked, this section documents the retry policy.'
printf '%s\n' "$OTHER_LINE" >"$TEST_TMPDIR/owned/skills/demo/SKILL.md"
printf '%s\n' "$OTHER_LINE" >"$TEST_TMPDIR/owned/agents/worker.md"
owned_skill_other="$(bash "$DETECT" "$TEST_TMPDIR/owned/skills/demo/SKILL.md")"
assert_contains "SKILL.md still flags conversational-antecedent" "$owned_skill_other" "Finding shape: conversational-antecedent"
owned_agent_other="$(bash "$DETECT" "$TEST_TMPDIR/owned/agents/worker.md")"
assert_contains "agents/*.md still flags conversational-antecedent" "$owned_agent_other" "Finding shape: conversational-antecedent"

NEG_REPRO="$TEST_TMPDIR/negation-table-multiverb.md"
cat >"$NEG_REPRO" <<'EOF'
# Table and multi-verb fixture

| Key | Meaning |
|-----|---------|
| foo | Turns on the cache. Never set it in CI. |

Never clone, push or delete a branch here.

Never clone a repository here.
EOF
neg_repro_out="$(bash "$DETECT" "$NEG_REPRO")"
assert_contains "both prose prohibitions flag, the table row does not" \
  "count=$(count_negations "$neg_repro_out")" "count=2"
assert_not_contains "a table row never enters the negation buffer" \
  "$neg_repro_out" "Finding line: 5"
assert_contains "a comma verb list sharing the prohibition is not an alternative" \
  "$neg_repro_out" $'Finding shape: negation\nFinding line: 7'

NEG_COMMA_CUE="$TEST_TMPDIR/negation-comma-cue.md"
cat >"$NEG_COMMA_CUE" <<'EOF'
# Comma pairing-cue fixture

Never hardcode the roster, use a category citation.

Never edit the lockfile by hand, just use the package manager.
EOF
neg_comma_cue_out="$(bash "$DETECT" "$NEG_COMMA_CUE")"
assert_not_contains "a comma clause opening with a pairing cue still suppresses" \
  "$neg_comma_cue_out" "Finding shape: negation"

TMPL_REPO="$TEST_TMPDIR/tmpl-repo"
init_fixture_repo "$TMPL_REPO"
mkdir -p "$TMPL_REPO/skills/demo"
printf '%s\n' 'Empirically observed in the template file.' >"$TMPL_REPO/notes.md.tmpl"
printf '%s\n' "$OWNED_LINE" >"$TMPL_REPO/skills/demo/SKILL.md.tmpl"
tmpl_status_out="$(cd "$TMPL_REPO" && bash "$DETECT" 2>/dev/null)"
assert_contains "git-status mode discovers a .md.tmpl file" "$tmpl_status_out" "Summary file: notes.md.tmpl"
tmpl_dir_out="$(bash "$DETECT" "$TMPL_REPO" 2>/dev/null)"
assert_contains "directory expansion discovers a .md.tmpl file" "$tmpl_dir_out" "notes.md.tmpl | T1=1"
assert_contains "directory expansion discovers SKILL.md.tmpl" "$tmpl_dir_out" "SKILL.md.tmpl | T1=0"
assert_not_contains "SKILL.md.tmpl routes ticket-pr-residue like SKILL.md" \
  "$tmpl_dir_out" "Finding shape: ticket-pr-residue"

EXCL_REPO="$TEST_TMPDIR/exclude-paths-repo"
init_fixture_repo "$EXCL_REPO"
mkdir -p "$EXCL_REPO/docs/conventions" "$EXCL_REPO/vendor/nested" "$EXCL_REPO/docs/guides"
cat >"$EXCL_REPO/docs/conventions/docs-hygiene.yaml" <<'EOF'
exclude_paths:
  - "vendor/**"
  - "**/*.generated.md"
  - "ROOT-MIRROR.md"
EOF
printf '# vendor\n\nEmpirically observed in vendored corpus.\n' >"$EXCL_REPO/vendor/nested/corpus.md"
printf '# gen\n\nEmpirically observed in generated file.\n' >"$EXCL_REPO/docs/guides/api.generated.md"
printf '# root\n\nEmpirically observed in root mirror.\n' >"$EXCL_REPO/ROOT-MIRROR.md"
printf '# keep\n\nEmpirically observed in audited guide.\n' >"$EXCL_REPO/docs/guides/keep.md"

excl_out="$(cd "$EXCL_REPO" && bash "$DETECT" "$EXCL_REPO" 2>/dev/null)"
assert_not_contains "exclude_paths drops vendor/** from audit-noise scan" "$excl_out" "vendor/nested/corpus.md"
assert_not_contains "exclude_paths drops **/*.generated.md from audit-noise scan" "$excl_out" "api.generated.md"
assert_not_contains "exclude_paths drops root file from audit-noise scan" "$excl_out" "ROOT-MIRROR.md"
assert_contains "non-excluded file is still scanned by audit-noise" "$excl_out" "docs/guides/keep.md"

excl_only_out="$(cd "$EXCL_REPO" && bash "$DETECT" vendor/nested/corpus.md 2>/dev/null)"
assert_contains "all targets excluded emits status: no-targets" "$excl_only_out" "status: no-targets"
assert_contains "all targets excluded reports files=0" "$excl_only_out" "Summary total: files=0"

excl_sub_out="$(cd "$EXCL_REPO/docs/guides" && bash "$DETECT" ../../vendor/nested/corpus.md keep.md 2>/dev/null)"
assert_not_contains "exclude_paths drops ../ traversal into vendor/** when invoked from a subdirectory" "$excl_sub_out" "vendor/nested/corpus.md"
assert_contains "subdirectory invocation still scans non-excluded target" "$excl_sub_out" "docs/guides/keep.md"

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed (%d skipped).\n' "$CASE_NUM" "$SKIPPED"
  exit 0
fi
printf '\n%d/%d checks failed (%d skipped).\n' "$FAILED" "$CASE_NUM" "$SKIPPED" >&2
exit 1
