#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DETECT="$SCRIPT_DIR/detect.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

PIP_USER_SITE_HOME="${HOME:-}"
export HOME="$TEST_TMPDIR/home"
export CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig"
mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"

make_repo() {
  git init -q "$1" >/dev/null 2>&1
}

# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"
EXPECTED_CASES=403

assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$3" "$2"; fi
}

EM=$'\xe2\x80\x94'
CHECKMARK=$'\xe2\x9c\x85'
WARNSIGN=$'\xe2\x9a\xa0'
LQUO=$'\xe2\x80\x9c'
RQUO=$'\xe2\x80\x9d'
APOS=$'\xe2\x80\x99'

SLOP="$TEST_TMPDIR/slop.md"
cat >"$SLOP" <<EOF
# A pivotal document

This stands as a testament to the vibrant tapestry of the field ${EM} a
crucial, groundbreaking interplay that will delve into the intricacies.
Meticulously bolstered, showcasing renowned and enduring work.
EOF

CLEAN="$TEST_TMPDIR/clean.md"
cat >"$CLEAN" <<'EOF'
# Release notes

The parser now accepts empty input. Tests cover the failure paths one by one.
See the changelog for upgrade steps. Nothing else changed in this release.
EOF

ALLRULES="$TEST_TMPDIR/allrules.md"
cat >"$ALLRULES" <<EOF
# Every pattern rule

- ${CHECKMARK} an emoji bullet line
Some ${LQUO}curly quoted${RQUO} text here.
It is not just fast, but also correct in every case.
Despite its growth, the project faces significant challenges ahead.
As of my knowledge cutoff, this was true.
A leaked marker oaicite:12 sits here.
See https://example.com/?utm_source=chatgpt for details.
It serves as a hub. It stands as a marker. It functions as a portal.
The tool is fast, simple, and reliable. Cheap, quick, and easy too. It reads
clean, tight, and portable in every shell we tried this week.
EOF

MARKED="$TEST_TMPDIR/marked.md"
cat >"$MARKED" <<EOF
# Marker handling

An exempted line ${EM} with an em dash. <!-- ai-slop-ignore -->
EOF

REASONED="$TEST_TMPDIR/reasoned.md"
cat >"$REASONED" <<EOF
# Markers carrying a reason

A line marker ${EM} with a reason. <!-- ai-slop-ignore: quoting the tell itself -->

<!-- ai-slop-ignore-start: sample block, quoted verbatim -->
Inside the block ${EM} stays exempt.
<!-- ai-slop-ignore-end: end of sample -->

After the block, an em dash ${EM} must still be flagged.
EOF

FENCED="$TEST_TMPDIR/fenced.md"
cat >"$FENCED" <<EOF
# Code fences

\`\`\`text
An em dash inside a fence ${EM} stays exempt. So does ${CHECKMARK}.
\`\`\`

And one in inline code: \`a ${EM} b\` also stays exempt.
EOF

FILEMARK="$TEST_TMPDIR/filemark.md"
cat >"$FILEMARK" <<EOF
<!-- ai-slop-ignore-file: catalog-style file -->
Full of em dashes ${EM} and delve, tapestry, pivotal, crucial vocabulary.
EOF

DOCMARKS="$TEST_TMPDIR/docmarks.md"
cat >"$DOCMARKS" <<EOF
# Documents the markers without using them

Opt-outs: \`<!-- ai-slop-ignore -->\` per line, \`<!-- ai-slop-ignore-start -->\`
and \`<!-- ai-slop-ignore-end -->\` for blocks, \`<!-- ai-slop-ignore-file -->\`
for whole files. Each takes an optional reason: \`<!-- ai-slop-ignore: why -->\`.
After the mentions, an em dash ${EM} must still be flagged.
EOF

MIXEDMARK="$TEST_TMPDIR/mixedmark.md"
cat >"$MIXEDMARK" <<EOF
# Mentions one form, uses another

Open a block with \`<!-- ai-slop-ignore-start -->\`, em dash ${EM} here. <!-- ai-slop-ignore -->
EOF

MIDFILEMARK="$TEST_TMPDIR/midfilemark.md"
cat >"$MIDFILEMARK" <<EOF
# Content first

An em dash ${EM} before the marker.

<!-- ai-slop-ignore-file: declared late -->

Vocabulary after: delve, tapestry, pivotal.
EOF

MIDEMOJI="$TEST_TMPDIR/midemoji.md"
cat >"$MIDEMOJI" <<EOF
# Emoji in content position

The reaction was ${CHECKMARK} from the whole team.
EOF

GENPROSE="$TEST_TMPDIR/general-prose.md"
cat >"$GENPROSE" <<'EOF'
# General-prose rules

Great question! I hope this helps, and let me know if you need more.
We did this in order to ship, due to the fact that the deadline slipped.
It could potentially fail here and might possibly regress there.
We leverage tools to facilitate work and utilize helpers for the rest.
EOF

GENPROSENEG="$TEST_TMPDIR/general-prose-neg.md"
cat >"$GENPROSENEG" <<'EOF'
# Benign neighbors of the general-prose patterns

Feel free to customize the config for your repo. The run may fail on old
shells, and a question mark ends each prompt. Sort keys in ascending order to
keep diffs stable.
EOF

WORDBOUND="$TEST_TMPDIR/wordbound.md"
cat >"$WORDBOUND" <<'EOF'
# Phrase prefixes inside ordinary words

These are great questions for the reviewer to work through.
The team found the smoking guns in yesterday's logs.
EOF

out="$(bash "$DETECT" "$SLOP" 2>&1)"
rc=$?
assert_exit "slop fixture: exit 0" 0 "$rc"
assert_contains "slop: em-dash fires" "$out" "Finding: rule=ai-slop/audit/rule-em-dash"
assert_contains "slop: em-dash condition is zero-tolerance" "$out" "fired=zero-tolerance"
assert_contains "slop: vocabulary fires" "$out" "Finding: rule=ai-slop/audit/rule-ai-vocabulary"
assert_contains "slop: vocabulary condition carries threshold" "$out" "threshold 3.0"

out="$(bash "$DETECT" "$CLEAN" 2>&1)"
rc=$?
assert_exit "clean fixture: exit 0" 0 "$rc"
assert_not_contains "clean fixture: no findings from any rule" "$out" "Finding:"
assert_contains "clean fixture: summary reports zero" "$out" "Summary total: 0 findings"

out="$(bash "$DETECT" "$ALLRULES" 2>&1)"
assert_contains "roster: emoji-formatting fires on bullet line" "$out" "Finding: rule=ai-slop/audit/rule-emoji-formatting"
assert_contains "roster: curly-artifacts fires" "$out" "Finding: rule=ai-slop/audit/rule-curly-artifacts"
assert_contains "roster: negative-parallelism fires" "$out" "Finding: rule=ai-slop/audit/rule-negative-parallelism"
assert_contains "roster: challenges-conclusion fires" "$out" "Finding: rule=ai-slop/audit/rule-challenges-conclusion"
assert_contains "roster: knowledge-cutoff fires" "$out" "Finding: rule=ai-slop/audit/rule-knowledge-cutoff-disclaimer"
assert_contains "roster: citation-artifacts fires" "$out" "Finding: rule=ai-slop/audit/rule-llm-citation-artifacts"
assert_contains "roster: utm-params fires" "$out" "Finding: rule=ai-slop/audit/rule-utm-params"
assert_contains "roster: copulative-avoidance density fires" "$out" "Finding: rule=ai-slop/audit/rule-copulative-avoidance"
assert_not_contains "roster: rule-of-three is rubric-demoted, no finding" "$out" "rule=ai-slop/audit/rule-rule-of-three"

out="$(bash "$DETECT" "$MIDEMOJI" 2>&1)"
assert_not_contains "emoji negative: content-position emoji does not fire the formatting rule" "$out" "Finding: rule=ai-slop/audit/rule-emoji-formatting"

CURLYAPOS="$TEST_TMPDIR/curly-apostrophe.md"
cat >"$CURLYAPOS" <<EOF
# Curly apostrophes

The parser isn${APOS}t a rewrite, it${APOS}s a patch.
You${APOS}re absolutely right about the timeout.
It${APOS}s worth noting that the job retries twice.
Caching the parse: that${APOS}s the unlock.
He said "it${APOS}s worth noting that" and moved on.
EOF
out="$(bash "$DETECT" "$CURLYAPOS" 2>&1)"
for slug in rule-negative-parallelism rule-chatbot-artifacts rule-model-era-phrases; do
  assert_contains "curly apostrophe: $slug fires" "$out" "rule=ai-slop/audit/$slug findings=1 declined=0"
done
assert_contains "curly apostrophe: a wording rule fires unquoted and declines quoted" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=1 declined=1 declined_marker=0 declined_quote=1"
assert_contains "curly apostrophe: the typography rule still reads the original bytes" "$out" "rule=ai-slop/audit/rule-curly-artifacts findings=5"
assert_contains "curly apostrophe: a wording excerpt keeps the file's apostrophes" "$out" \
  "rule-negative-parallelism file=$CURLYAPOS line=3 fired=construction match excerpt=The parser isn${APOS}t a rewrite, it${APOS}s a patch."
assert_contains "curly apostrophe: a filler-phrase excerpt keeps the file's apostrophe" "$out" \
  "rule-filler-phrases file=$CURLYAPOS line=5 fired=filler phrase excerpt=It${APOS}s worth noting that the job retries twice."
assert_not_contains "curly apostrophe: no excerpt swaps in a straight apostrophe" "$out" "excerpt=It's worth noting"

CURLYHEAD="$TEST_TMPDIR/curly-heading.md"
printf '# What%ss New in the Release\n\nIt%ss worth noting that "we don%st ship" on Fridays.\n' "$APOS" "$APOS" "$APOS" >"$CURLYHEAD"
out="$(bash "$DETECT" "$CURLYHEAD" 2>&1)"
assert_contains "curly apostrophe: a heading excerpt keeps the file's apostrophe" "$out" \
  "line=1 fired=title-case heading excerpt=# What${APOS}s New in the Release"
assert_contains "curly apostrophe: an excerpt still leaves out the quoted span, apostrophes kept" "$out" \
  "line=3 fired=filler phrase excerpt=It${APOS}s worth noting that  on Fridays."

APOSREPO="$TEST_TMPDIR/apos-repo"
mkdir -p "$APOSREPO/docs/conventions"
make_repo "$APOSREPO"
printf 'phrase_add: ["chef.s kiss"]\n' >"$APOSREPO/docs/conventions/ai-slop.yaml"
printf '# Notes\n\nThe layout is a chef%ss kiss.\n' "$APOS" >"$APOSREPO/notes.md"
out="$(CLAUDE_PROJECT_DIR="$APOSREPO" bash "$DETECT" "$APOSREPO/notes.md" 2>&1)"
assert_contains "curly apostrophe: a phrase_add fragment spelled with . fires" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=1"

NOTJUST="$TEST_TMPDIR/not-just.md"
cat >"$NOTJUST" <<'EOF'
# Parallelism arms

It is not just a tool, it's a platform.
This is not merely a cache; it's a store.
The flag affects not only new runs. It's read at startup.
Pass it not only in CI, where the runner sets it.
If the value is not just a path, it should be quoted.
When this is not only a warning, it stops the run.
When the flag isn't set, it starts empty.
EOF
out="$(bash "$DETECT" "$NOTJUST" 2>&1)"
assert_contains "negative parallelism: not just X, it's Y fires with a comma and a semicolon" "$out" "rule=ai-slop/audit/rule-negative-parallelism findings=2"
assert_not_contains "negative parallelism: the halves in two sentences do not fire" "$out" "line=5"
assert_not_contains "negative parallelism: not only with no it's and no but does not fire" "$out" "line=6"
for line in 7 8 9; do
  assert_not_contains "negative parallelism: a conditional with it plus an s- verb does not fire (line $line)" "$out" "line=$line"
done

TITLECASE="$TEST_TMPDIR/title-case.md"
cat >"$TITLECASE" <<'EOF'
# Deployment Guide

## Key Features and Benefits

### Step 2: Choosing a Rollout Plan
EOF
out="$(bash "$DETECT" "$TITLECASE" 2>&1)"
assert_contains "title case: every title-cased heading fires" "$out" "rule=ai-slop/audit/rule-title-case findings=3"
assert_contains "title case: the finding names the heading line" "$out" "line=3 fired=title-case heading excerpt=## Key Features and Benefits"

SENTCASE="$TEST_TMPDIR/sentence-case.md"
cat >"$SENTCASE" <<'EOF'
# Release notes

## Reading the `Retry Policy`
## The HTTP API
## Deploying with GitHub Actions
## Installing Postgres
## Phase 2
## Phase 2: Build the parser
## 3.1 Overview
## Overview (Optional)
## Running in Docker on staging
## Rollback?
## The "Key Features"

The job runs on GitHub Actions, and the report goes to Postgres at night.
A Paragraph In Title Case is not a heading.

```markdown
## Key Features and Benefits
```

> ## Quoted Heading Text
EOF
out="$(bash "$DETECT" "$SENTCASE" 2>&1)"
assert_not_contains "title case negative: sentence case, code spans, acronyms, names and labels stay quiet" "$out" "Finding: rule=ai-slop/audit/rule-title-case"

NAMEUNKNOWN="$TEST_TMPDIR/name-unknown.md"
printf '# Notes\n\n## Installing Postgres\n\nPostgres runs at night.\n' >"$NAMEUNKNOWN"
out="$(bash "$DETECT" "$NAMEUNKNOWN" 2>&1)"
assert_contains "title case: a sentence start is not evidence of a name" "$out" "rule=ai-slop/audit/rule-title-case findings=1"

TCMARK="$TEST_TMPDIR/title-case-marked.md"
printf '# Notes\n\n## Key Features <!-- ai-slop-ignore: product page heading -->\n\nPlain text.\n' >"$TCMARK"
out="$(bash "$DETECT" "$TCMARK" 2>&1)"
assert_contains "title case: a line marker declines the heading" "$out" "rule=ai-slop/audit/rule-title-case findings=0 declined=1 declined_marker=1"

TCREPO="$TEST_TMPDIR/title-case-repo"
mkdir -p "$TCREPO/docs/conventions"
make_repo "$TCREPO"
cp "$TITLECASE" "$TCREPO/docs/guide.md"
printf 'disabled_rules: ["rule-title-case"]\n' >"$TCREPO/docs/conventions/ai-slop.yaml"
out="$(CLAUDE_PROJECT_DIR="$TCREPO" bash "$DETECT" "$TCREPO/docs/guide.md" 2>&1)"
assert_contains "title case: disabled_rules turns it off" "$out" "rule=ai-slop/audit/rule-title-case findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0 disabled=1"
printf 'rule_allowed_paths:\n  rule-title-case: ["docs/**"]\n' >"$TCREPO/docs/conventions/ai-slop.yaml"
out="$(CLAUDE_PROJECT_DIR="$TCREPO" bash "$DETECT" "$TCREPO/docs/guide.md" 2>&1)"
assert_contains "title case: rule_allowed_paths declines the file" "$out" "rule=ai-slop/audit/rule-title-case findings=0 declined=1 declined_marker=0 declined_quote=0 declined_config=1"

EXTREPO="$TEST_TMPDIR/ext-repo"
mkdir -p "$EXTREPO/docs/conventions"
make_repo "$EXTREPO"
printf 'Written in order to ship.\n' | tee "$EXTREPO/a.md" "$EXTREPO/b.mdx" "$EXTREPO/c.txt" >/dev/null
git -C "$EXTREPO" add a.md b.mdx c.txt
out="$(CLAUDE_PROJECT_DIR="$EXTREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "prose_extensions: show-config names the default" "$out" "Effective: prose_extensions=md [layer: default]"
out="$(CLAUDE_PROJECT_DIR="$EXTREPO" bash "$DETECT" 2>&1)"
assert_contains "prose_extensions: the default scans markdown only" "$out" "across 1 files scanned"
printf 'prose_extensions: ["md", "mdx"]\n' >"$EXTREPO/docs/conventions/ai-slop.yaml"
out="$(CLAUDE_PROJECT_DIR="$EXTREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "prose_extensions: show-config names the layer" "$out" "Effective: prose_extensions=md mdx [layer: $EXTREPO/docs/conventions/ai-slop.yaml]"
out="$(CLAUDE_PROJECT_DIR="$EXTREPO" bash "$DETECT" 2>&1)"
assert_contains "prose_extensions: the bare scan reads every listed extension" "$out" "across 2 files scanned"
assert_contains "prose_extensions: the added file is reported" "$out" "file=b.mdx"
printf 'prose_extensions: [".md", "m*", "txt"]\n' >"$EXTREPO/docs/conventions/ai-slop.yaml"
out="$(CLAUDE_PROJECT_DIR="$EXTREPO" bash "$DETECT" 2>&1)"
assert_contains "prose_extensions: an entry that is not a bare extension is skipped with a note" "$out" "Note: prose_extensions entry is not a bare extension, skipped: 'm*'"
assert_contains "prose_extensions: the valid entries still apply" "$out" "across 1 files scanned"
printf 'prose_extensions: []\n' >"$EXTREPO/docs/conventions/ai-slop.yaml"
out="$(CLAUDE_PROJECT_DIR="$EXTREPO" bash "$DETECT" 2>&1)"
assert_contains "prose_extensions: an empty list keeps the default" "$out" "across 1 files scanned"

BQEMOJI="$TEST_TMPDIR/bqemoji.md"
cat >"$BQEMOJI" <<EOF
# Blockquote emoji

> ${WARNSIGN} note
> ### ${WARNSIGN} note
  - ${WARNSIGN} note
EOF
out="$(bash "$DETECT" "$BQEMOJI" 2>&1)"
assert_contains "emoji: blockquote, blockquote-heading, and indented-bullet markers all fire" "$out" "rule=ai-slop/audit/rule-emoji-formatting findings=3"

BQNEG="$TEST_TMPDIR/bqneg.md"
cat >"$BQNEG" <<EOF
# Blockquote content

> The reaction was ${CHECKMARK} from the team.
EOF
out="$(bash "$DETECT" "$BQNEG" 2>&1)"
assert_not_contains "emoji negative: content-position emoji behind a blockquote does not fire" "$out" "Finding: rule=ai-slop/audit/rule-emoji-formatting"

BQCODE="$TEST_TMPDIR/bqcode.md"
cat >"$BQCODE" <<EOF
# Quoted code

>     ${WARNSIGN} literal code inside a quoted code block

> ${WARNSIGN} a real callout
EOF
out="$(bash "$DETECT" "$BQCODE" 2>&1)"
assert_contains "emoji: the real callout in a quote fires" "$out" "rule=ai-slop/audit/rule-emoji-formatting findings=1"
assert_not_contains "emoji negative: an indented code line inside a quote does not fire" "$out" "literal code"

out="$(bash "$DETECT" "$GENPROSE" 2>&1)"
assert_contains "general-prose: chatbot-artifacts fires" "$out" "Finding: rule=ai-slop/audit/rule-chatbot-artifacts"
assert_contains "general-prose: filler-phrases fires" "$out" "Finding: rule=ai-slop/audit/rule-filler-phrases"
assert_contains "general-prose: stacked-hedging fires" "$out" "Finding: rule=ai-slop/audit/rule-stacked-hedging"
assert_contains "general-prose: plain-word vocab additions fire the density rule" "$out" "Finding: rule=ai-slop/audit/rule-ai-vocabulary"

out="$(bash "$DETECT" "$GENPROSENEG" 2>&1)"
assert_not_contains "general-prose negative: benign near-miss phrasing stays quiet" "$out" "Finding:"

out="$(bash "$DETECT" "$WORDBOUND" 2>&1)"
assert_not_contains "word boundary: 'great questions' does not fire the chat-residue rule" "$out" "Finding:"
WORDBOUNDPOS="$TEST_TMPDIR/wordboundpos.md"
cat >"$WORDBOUNDPOS" <<'EOF'
# The real thing

Great question! The retry budget is three attempts.
Found the smoking gun in the connection pool.
EOF
out="$(bash "$DETECT" "$WORDBOUNDPOS" 2>&1)"
assert_contains "word boundary: the exact phrases still fire" "$out" "rule=ai-slop/audit/rule-chatbot-artifacts findings=2"

GENPROSEOUT="$TEST_TMPDIR/general-prose-out.txt"
bash "$DETECT" "$GENPROSE" >"$GENPROSEOUT" 2>&1 || true
bash "$SCRIPT_DIR/emit-findings.sh" --from "$GENPROSEOUT" --out "$TEST_TMPDIR/findings/general-prose.md" --branch test-branch >/dev/null 2>&1
chatbot_row="$(LC_ALL=C grep -m1 'rule-chatbot-artifacts' "$TEST_TMPDIR/findings/general-prose.md")"
assert_contains "general-prose: chatbot-artifacts emits at IMPORTANT (crosswalk mirror)" "$chatbot_row" "IMPORTANT"
filler_row="$(LC_ALL=C grep -m1 'rule-filler-phrases' "$TEST_TMPDIR/findings/general-prose.md")"
assert_contains "general-prose: filler-phrases emits at SUGGESTION (crosswalk mirror)" "$filler_row" "SUGGESTION"

QUOTED="$TEST_TMPDIR/quoted.md"
cat >"$QUOTED" <<EOF
# Quoted material

> The source says we did this in order to ship on time ${EM} verbatim quote.

The guide bans "in order to" and recommends the shorter form.

Plain prose written in order to trip the wording rule.
EOF
out="$(bash "$DETECT" "$QUOTED" 2>&1)"
assert_contains "quote exemption: unquoted filler still fires" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=1"
assert_contains "quote exemption: blockquote and quoted-span hits declined" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=1 declined=2"
assert_contains "quote exemption: typography rule still fires inside the blockquote" "$out" "Finding: rule=ai-slop/audit/rule-em-dash"

QUOTEDBLOCK="$TEST_TMPDIR/quotedblock.md"
cat >"$QUOTEDBLOCK" <<EOF
# Quoted block markers

> <!-- ai-slop-ignore-start: verbatim quote -->
> The source says ship ${EM} now.
> <!-- ai-slop-ignore-end: end of quote -->
EOF
out="$(bash "$DETECT" "$QUOTEDBLOCK" 2>&1)"
assert_contains "quote markers: a quoted start/end pair does not suppress the em dash" "$out" "rule=ai-slop/audit/rule-em-dash findings=1 declined=0"

OUTSIDEBLOCK="$TEST_TMPDIR/outsideblock.md"
cat >"$OUTSIDEBLOCK" <<EOF
# Outside block markers

<!-- ai-slop-ignore-start: verbatim quote -->
> The source says ship ${EM} now.
<!-- ai-slop-ignore-end: end of quote -->
EOF
out="$(bash "$DETECT" "$OUTSIDEBLOCK" 2>&1)"
assert_contains "quote markers: a start/end pair outside the blockquote suppresses the em dash" "$out" "rule=ai-slop/audit/rule-em-dash findings=0 declined=1 declined_marker=1"

UNCLOSED="$TEST_TMPDIR/unclosed.md"
cat >"$UNCLOSED" <<EOF
# Unclosed block

<!-- ai-slop-ignore-start: verbatim quote -->
> The source says ship ${EM} now.
> <!-- ai-slop-ignore-end: end of quote -->

Later prose ${EM} after the quote.
EOF
out="$(bash "$DETECT" "$UNCLOSED" 2>&1)"
assert_contains "quote markers: a quoted end does not close, declining later prose" "$out" "rule=ai-slop/audit/rule-em-dash findings=0 declined=2 declined_marker=2"

CUTOFF="$TEST_TMPDIR/cutoff.md"
cat >"$CUTOFF" <<'EOF'
# Source-gap speculation

As of my last knowledge update, the API had no batch endpoint.
While specific details are scarce, the rollout continued.
This is not widely documented behavior.
The change appears in the provided sources only.
Based on available information, the flag defaults to off.
EOF
out="$(bash "$DETECT" "$CUTOFF" 2>&1)"
assert_contains "cutoff families: all five source-gap lines fire" "$out" "rule=ai-slop/audit/rule-knowledge-cutoff-disclaimer findings=5"

RAP="$TEST_TMPDIR/rap-repo"
mkdir -p "$RAP/docs/conventions"
make_repo "$RAP"
cat >"$RAP/docs/conventions/ai-slop.yaml" <<'EOF'
rule_allowed_paths:
  rule-filler-phrases: ["quirks/**"]
EOF
mkdir -p "$RAP/quirks"
printf '# Quirks\n\nWritten in order to stay exempt here.\n' >"$RAP/quirks/doc.md"
printf '# Plain\n\nWritten in order to fire here.\n' >"$RAP/plain.md"
out="$(CLAUDE_PROJECT_DIR="$RAP" bash "$DETECT" "$RAP/quirks/doc.md" "$RAP/plain.md" 2>&1)"
assert_contains "rule_allowed_paths: unlisted file still fires" "$out" "file=plain.md"
assert_not_contains "rule_allowed_paths: listed path declines the one rule" "$out" "file=quirks/doc.md"
assert_contains "rule_allowed_paths: decline counted for the exempted rule" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=1 declined=1"

DECOY="$TEST_TMPDIR/rap-decoy"
mkdir -p "$DECOY/quirks/inner"
printf 'decoy\n' >"$DECOY/quirks/decoy.txt"
printf 'decoy\n' >"$DECOY/quirks/inner/decoy.txt"
mkdir -p "$RAP/quirks/nested"
printf '# Nested\n\nWritten in order to stay exempt here too.\n' >"$RAP/quirks/nested/deep.md"
out="$(cd "$DECOY" && CLAUDE_PROJECT_DIR="$RAP" bash "$DETECT" "$RAP/quirks/doc.md" "$RAP/quirks/nested/deep.md" "$RAP/plain.md" 2>&1)"
assert_not_contains "glob expansion: exemption survives a cwd where the glob expands" "$out" "file=quirks/doc.md"
assert_not_contains "glob expansion: ** crosses / for nested paths" "$out" "file=quirks/nested/deep.md"
assert_contains "glob expansion: unlisted file still fires from the decoy cwd" "$out" "file=plain.md"
assert_contains "glob expansion: both exempt files counted as declined" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=1 declined=2"

WIDE="$TEST_TMPDIR/rap-wide"
mkdir -p "$WIDE/docs/conventions" "$WIDE/sub/deep"
make_repo "$WIDE"
cat >"$WIDE/docs/conventions/ai-slop.yaml" <<'EOF'
rule_allowed_paths:
  rule-filler-phrases: ["sub/*.md"]
EOF
printf '# Deep\n\nWritten in order to test star depth.\n' >"$WIDE/sub/deep/nested.md"
out="$(CLAUDE_PROJECT_DIR="$WIDE" bash "$DETECT" "$WIDE/sub/deep/nested.md" 2>&1)"
assert_contains "glob semantics: * crosses / (case fnmatch, no FNM_PATHNAME)" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=0 declined=1"

PHRASES_FIX="$TEST_TMPDIR/model-phrases.md"
cat >"$PHRASES_FIX" <<'EOF'
# Model phrases

Calibration is the part most people skip.
The honest take is that this works.
Small files parse faster, and that's the unlock.
We quoted "that's the unlock" on this line to document it.
EOF
out="$(bash "$DETECT" "$PHRASES_FIX" 2>&1)"
assert_contains "model phrases: anchored constructions fire per occurrence" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=3 declined=1"
assert_contains "model phrases: finding rows name the rule" "$out" "Finding: rule=ai-slop/audit/rule-model-era-phrases"

BAREFIX="$TEST_TMPDIR/bare-phrases.md"
cat >"$BAREFIX" <<'EOF'
# Bare forms

The unlock flow starts on the device screen.
An honest take from a human maintainer follows.
EOF
out="$(bash "$DETECT" "$BAREFIX" 2>&1)"
assert_contains "model phrases: bare bigrams do not fire (anchored roster only)" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=0 declined=0"

PREPO="$TEST_TMPDIR/phrase-repo"
mkdir -p "$PREPO/docs/conventions"
make_repo "$PREPO"
cat >"$PREPO/docs/conventions/ai-slop.yaml" <<'EOF'
phrase_add: ["chef.s kiss architecture"]
phrase_remove: ["(the|my) honest take"]
EOF
cat >"$PREPO/doc.md" <<'EOF'
# Doc

Calibration is the part most people skip.
The honest take is that this works.
This design is chef's kiss architecture, honestly.
The kiss of death for caches is a stale key.
EOF
out="$(CLAUDE_PROJECT_DIR="$PREPO" bash "$DETECT" "$PREPO/doc.md" 2>&1)"
assert_contains "phrase config: add fires whole, remove silences, no word-split" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=2 declined=0"

EMPTYREPO="$TEST_TMPDIR/phrase-empty"
mkdir -p "$EMPTYREPO/docs/conventions"
make_repo "$EMPTYREPO"
cat >"$EMPTYREPO/docs/conventions/ai-slop.yaml" <<'EOF'
phrase_remove: ["the part most people skip", "(the|my) honest take", "that.s the unlock"]
EOF
cp "$PHRASES_FIX" "$EMPTYREPO/doc.md"
out="$(CLAUDE_PROJECT_DIR="$EMPTYREPO" bash "$DETECT" "$EMPTYREPO/doc.md" 2>&1)"
assert_not_contains "phrase config: emptied roster emits no findings" "$out" "Finding: rule=ai-slop/audit/rule-model-era-phrases"
assert_contains "phrase config: emptied roster still reports its summary row" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=0 declined=0"

BADREPO="$TEST_TMPDIR/phrase-bad"
mkdir -p "$BADREPO/docs/conventions"
make_repo "$BADREPO"
cat >"$BADREPO/docs/conventions/ai-slop.local.yaml" <<'EOF'
phrase_add: ["", "broken ("]
EOF
cp "$PHRASES_FIX" "$BADREPO/doc.md"
out="$(CLAUDE_PROJECT_DIR="$BADREPO" bash "$DETECT" "$BADREPO/doc.md" 2>&1)"
assert_contains "phrase hygiene: invalid fragment skipped with a note naming it" "$out" "phrase_add fragment is not a valid ERE, skipped: 'broken ('"
assert_contains "phrase hygiene: shipped roster keeps firing past the bad fragment" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=3 declined=1"
out="$(CLAUDE_PROJECT_DIR="$BADREPO" bash "$DETECT" "$CLEAN" 2>&1)"
assert_not_contains "phrase hygiene: empty-string element does not flood clean prose" "$out" "Finding: rule=ai-slop/audit/rule-model-era-phrases"

CLRREPO="$TEST_TMPDIR/phrase-clear"
mkdir -p "$CLRREPO/docs/conventions"
make_repo "$CLRREPO"
cat >"$CLRREPO/docs/conventions/ai-slop.yaml" <<'EOF'
phrase_add: ["chef.s kiss architecture"]
EOF
cat >"$CLRREPO/docs/conventions/ai-slop.local.yaml" <<'EOF'
phrase_add: []
EOF
cat >"$CLRREPO/doc.md" <<'EOF'
# Doc

This design is chef's kiss architecture, honestly.
EOF
out="$(CLAUDE_PROJECT_DIR="$CLRREPO" bash "$DETECT" "$CLRREPO/doc.md" 2>&1)"
assert_contains "phrase config: explicit empty array clears the inherited add list" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=0 declined=0"

TRUNCPHRASE="$TEST_TMPDIR/phrase-trunc"
mkdir -p "$TRUNCPHRASE/docs/conventions"
make_repo "$TRUNCPHRASE"
printf '%s\n' 'phrase_add: ["chef.s kiss architecture"]' 'bad: {flow: map}' >"$TRUNCPHRASE/docs/conventions/ai-slop.local.yaml"
cp "$CLRREPO/doc.md" "$TRUNCPHRASE/doc.md"
out="$(CLAUDE_PROJECT_DIR="$TRUNCPHRASE" bash "$DETECT" "$TRUNCPHRASE/doc.md" 2>&1)"
assert_contains "phrase config: unparsable YAML layer is refused, no phrase added" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=0 declined=0"

DISREPO="$TEST_TMPDIR/phrase-disabled"
mkdir -p "$DISREPO/docs/conventions"
make_repo "$DISREPO"
cat >"$DISREPO/docs/conventions/ai-slop.yaml" <<'EOF'
disabled_rules: ["rule-model-era-phrases"]
EOF
cp "$PHRASES_FIX" "$DISREPO/doc.md"
out="$(CLAUDE_PROJECT_DIR="$DISREPO" bash "$DETECT" "$DISREPO/doc.md" 2>&1)"
assert_not_contains "phrase config: disabled rule emits no findings" "$out" "Finding: rule=ai-slop/audit/rule-model-era-phrases"
assert_contains "phrase config: disabled rule reported in summary" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0 disabled=1"

out="$(CLAUDE_PROJECT_DIR="$PREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "show-config: effective phrase roster shown" "$out" "model_phrases=(the part most people skip|that.s the unlock|chef.s kiss architecture)"

CATALOG_MD="$SCRIPT_DIR/../reference/catalog.md"
grade_violations="$(awk '/^## Model-era additions/{insec=1} insec && /^### rule-/{slug=$2} insec && /evidence: locally-observed/{lo[slug]=1} insec && /v1: script/{sc[slug]=1} END{for (s in lo) if (s in sc) print s}' "$CATALOG_MD")"
if [[ -z "$grade_violations" ]]; then
  pass "catalog gate: no locally-observed entry ships as a script rule"
else
  fail "catalog gate: no locally-observed entry ships as a script rule" "no slugs" "$grade_violations"
fi

out="$(bash "$DETECT" "$MARKED" 2>&1)"
assert_not_contains "line marker: em dash on marked line not flagged" "$out" "Finding: rule=ai-slop/audit/rule-em-dash"
assert_contains "line marker: declined count nonzero" "$out" "declined=1"

out="$(bash "$DETECT" "$REASONED" 2>&1)"
assert_not_contains "reasoned line marker: marked line not flagged" "$out" "line=3"
assert_not_contains "reasoned block: block interior not flagged" "$out" "line=6"
assert_contains "reasoned block: -end with a reason still closes the block" "$out" "line=9"
assert_contains "reasoned markers: line and block interior both declined" "$out" "declined=2"

out="$(bash "$DETECT" "$FENCED" 2>&1)"
assert_not_contains "fences: fenced and inline-code content not flagged" "$out" "Finding:"

out="$(bash "$DETECT" "$FILEMARK" 2>&1)"
assert_not_contains "file marker: whole file exempt" "$out" "Finding:"
assert_contains "file marker: counted as declined file" "$out" "(1 files declined)"

out="$(bash "$DETECT" "$DOCMARKS" 2>&1)"
assert_contains "marker mentions: backticked docs do not exempt the file" "$out" "Finding: rule=ai-slop/audit/rule-em-dash"
assert_contains "marker mentions: no decline from prose mentions" "$out" "rule=ai-slop/audit/rule-em-dash findings=1 declined=0"

out="$(bash "$DETECT" "$MIXEDMARK" 2>&1)"
assert_not_contains "mixed marker line: a mention of another form does not veto a real marker" "$out" "Finding:"
assert_contains "mixed marker line: the real line marker still declines" "$out" "rule=ai-slop/audit/rule-em-dash findings=0 declined=1"

out="$(bash "$DETECT" "$MIDFILEMARK" 2>&1)"
assert_not_contains "mid-file file marker: whole file exempt, nothing scanned" "$out" "Finding:"
assert_contains "mid-file file marker: counted as declined file" "$out" "(1 files declined)"

out="$(bash "$DETECT" --paths-file "$TEST_TMPDIR/nope" 2>&1)"
rc=$?
assert_exit "unreadable paths-file: exit 2" 2 "$rc"

out="$(bash "$DETECT" --bogus 2>&1)"
rc=$?
assert_exit "unknown option: exit 2" 2 "$rc"

pf="$TEST_TMPDIR/paths.txt"
printf '%s\n%s\n' "$SLOP" "$CLEAN" >"$pf"
out="$(bash "$DETECT" --paths-file "$pf" --offset 0 --limit 1 2>&1)"
assert_contains "chunking: limit 1 scans one file" "$out" "across 1 files scanned"

LT="$TEST_TMPDIR/list-targets"
mkdir -p "$LT/sub" "$LT/vendor" "$LT/docs/conventions"
make_repo "$LT"
printf 'one\n' >"$LT/a.md"
printf 'two\n' >"$LT/sub/b.md"
printf 'three\n' >"$LT/vendor/c.md"
printf '%s\n' 'excluded_paths: ["vendor/**"]' >"$LT/docs/conventions/ai-slop.yaml"
git -C "$LT" add -A >/dev/null 2>&1
TAB=$'\t'
out="$(CLAUDE_PROJECT_DIR="$LT" bash "$DETECT" --list-targets --offset 0 --limit 1 "$LT" "$LT/missing.md" 2>/dev/null)"
rc=$?
assert_exit "list-targets: exit 0" 0 "$rc"
assert_contains "list-targets: key is the file= spelling, then the path" "$out" "a.md${TAB}$LT/a.md"
assert_contains "list-targets: a directory target expands" "$out" "sub/b.md${TAB}$LT/sub/b.md"
assert_not_contains "list-targets: excluded_paths drops the file" "$out" "vendor/c.md"
assert_not_contains "list-targets: a missing file is dropped" "$out" "missing.md"
assert_eq "list-targets: offset and limit are ignored, no Summary rows" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "2"
out="$(bash "$DETECT" --list-targets --show-config 2>&1)"
assert_contains "list-targets: --show-config wins" "$out" "Config layers"
printf '%s\t%s\n' slop.md "$SLOP" >"$TEST_TMPDIR/listed.tsv"
out="$(bash "$DETECT" --paths-file "$TEST_TMPDIR/listed.tsv" 2>&1)"
assert_contains "list-targets: its output is a valid --paths-file" "$out" "across 1 files scanned"
TABF="$TEST_TMPDIR/tab${TAB}in${TAB}name.md"
if printf 'x\n' >"$TABF" 2>/dev/null && [[ -f "$TABF" ]]; then
  printf '%s\n' "$TABF" >"$TEST_TMPDIR/tabpath.txt"
  out="$(bash "$DETECT" --paths-file "$TEST_TMPDIR/tabpath.txt" 2>&1)"
  assert_contains "paths-file: a line with two tabs is the whole path" "$out" "across 1 files scanned"
else
  skip "paths-file: a line with two tabs is the whole path" "no tab in file names"
fi

EPREPO="$TEST_TMPDIR/empty-pf-repo"
mkdir -p "$EPREPO"
printf 'Tracked %s here.\n' "$EM" >"$EPREPO/tracked.md"
(
  cd "$EPREPO" || exit 1
  git init -q .
  git add tracked.md 2>/dev/null
)
printf '\n\n' >"$TEST_TMPDIR/empty-paths.txt"
out="$(CLAUDE_PROJECT_DIR="$EPREPO" bash "$DETECT" --paths-file "$TEST_TMPDIR/empty-paths.txt" 2>&1)"
assert_not_contains "empty paths-file: the repository listing is not scanned" "$out" "tracked.md"
assert_contains "empty paths-file: stderr says the list is empty" "$out" "lists no paths"
assert_contains "empty paths-file: zero-file Summary" "$out" "0 findings across 0 files scanned"

cfgdir="$TEST_TMPDIR/repo/docs/conventions"
mkdir -p "$cfgdir"
make_repo "$TEST_TMPDIR/repo"
cp "$SLOP" "$TEST_TMPDIR/repo/allowed.md"
cat >"$cfgdir/ai-slop.yaml" <<'EOF'
em_dash_allowed_paths: ["allowed.md"]
thresholds:
  ai_vocabulary: 999
  copulative_avoidance: 999
disabled_rules: ["rule-significance-inflation"]
EOF
out="$(cd "$TEST_TMPDIR/repo" && CLAUDE_PROJECT_DIR="$TEST_TMPDIR/repo" bash "$DETECT" "$TEST_TMPDIR/repo/allowed.md" 2>&1)"
assert_not_contains "config: em_dash_allowed_paths exempts the document" "$out" "Finding: rule=ai-slop/audit/rule-em-dash"
assert_not_contains "config: raised threshold silences vocabulary rule" "$out" "Finding: rule=ai-slop/audit/rule-ai-vocabulary"
assert_not_contains "config: disabled rule emits no findings" "$out" "Finding: rule=ai-slop/audit/rule-significance-inflation"
assert_contains "config: disabled rule reported in summary" "$out" "rule=ai-slop/audit/rule-significance-inflation findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0 disabled=1"

out="$(CLAUDE_PROJECT_DIR="$TEST_TMPDIR/repo" bash "$DETECT" --show-config 2>&1)"
assert_contains "show-config: names the supplying layer" "$out" "$cfgdir/ai-slop.yaml"
assert_contains "show-config: effective threshold shown" "$out" "threshold_ai_vocabulary=999"
assert_contains "show-config: disabled rules shown" "$out" "disabled_rules=rule-significance-inflation"

HOMEROOT="$TEST_TMPDIR/home-root"
mkdir -p "$HOMEROOT/.claude"
printf '%s\n' '{ "thresholds": { "ai_vocabulary": 777 } }' >"$HOMEROOT/.claude/ai-slop.json"
out="$(HOME="$HOMEROOT" CLAUDE_PROJECT_DIR="$HOMEROOT" bash "$DETECT" --show-config 2>&1)"
assert_not_contains "home root: retired user-global JSON is ignored" "$out" "$HOMEROOT/.claude/ai-slop.json"
assert_contains "home root: bundled default applies" "$out" "threshold_ai_vocabulary=3.0 (rule rule-ai-vocabulary) [layer: default]"
make_repo "$HOMEROOT"
mkdir -p "$HOMEROOT/docs/conventions"
printf '%s\n' 'thresholds:' '  ai_vocabulary: 666' >"$HOMEROOT/docs/conventions/ai-slop.yaml"
out="$(HOME="$HOMEROOT" CLAUDE_PROJECT_DIR="$HOMEROOT" bash "$DETECT" --show-config 2>&1)"
assert_not_contains "a git repository at the home is still a home root: its YAML is not a team layer" "$out" "$HOMEROOT/docs/conventions/ai-slop.yaml"
NONREPO="$TEST_TMPDIR/non-repo-root"
mkdir -p "$NONREPO/docs/conventions"
printf '%s\n' 'thresholds:' '  ai_vocabulary: 555' >"$NONREPO/docs/conventions/ai-slop.yaml"
out="$(CLAUDE_PROJECT_DIR="$NONREPO" bash "$DETECT" --show-config 2>&1)"
assert_not_contains "a non-repo root: its YAML is not a team layer" "$out" "$NONREPO/docs/conventions/ai-slop.yaml"

DUALREPO="$TEST_TMPDIR/dual-read-repo"
DUALHOME="$TEST_TMPDIR/dual-read-home"
mkdir -p "$DUALREPO/docs/conventions" "$DUALHOME/.claude"
make_repo "$DUALREPO"
DUALTEAM="$DUALREPO/docs/conventions/ai-slop.yaml"
DUALLOCAL="$DUALREPO/docs/conventions/ai-slop.local.yaml"
DUALOLD="$DUALHOME/.claude/ai-slop.json"
printf '%s\n' 'thresholds:' '  ai_vocabulary: 5' '  copulative_avoidance: 6' >"$DUALTEAM"
printf '%s\n' 'thresholds:' '  ai_vocabulary: 11' >"$DUALLOCAL"
out="$(CLAUDE_PROJECT_DIR="$DUALREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "new layer only: the personal override supplies its value" "$out" "threshold_ai_vocabulary=11 (rule rule-ai-vocabulary) [layer: $DUALLOCAL]"
assert_not_contains "new layer only: no old-path warning" "$out" "old path"

rm "$DUALLOCAL"
printf '%s\n' '{ "thresholds": { "ai_vocabulary": 22 } }' >"$DUALOLD"
out="$(HOME="$DUALHOME" CLAUDE_PROJECT_DIR="$DUALREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "retired user-global JSON alone: ignored, team layer stands" "$out" "threshold_ai_vocabulary=5 (rule rule-ai-vocabulary) [layer: $DUALTEAM]"
assert_not_contains "retired user-global JSON alone: not listed as a layer" "$out" "$DUALOLD"
assert_not_contains "retired user-global JSON alone: no warning" "$out" "old path"
err="$(HOME="$DUALHOME" CLAUDE_PROJECT_DIR="$DUALREPO" bash "$DETECT" "$CLEAN" 2>&1 >/dev/null)"
assert_eq "retired user-global JSON alone: scan is quiet on stderr" "" "$err"

printf '%s\n' 'thresholds:' '  ai_vocabulary: 11' >"$DUALLOCAL"
out="$(HOME="$DUALHOME" CLAUDE_PROJECT_DIR="$DUALREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "both present: the personal override wins" "$out" "threshold_ai_vocabulary=11 (rule rule-ai-vocabulary) [layer: $DUALLOCAL]"
assert_eq "both present: the retired file is not a listed layer" "$(printf '%s\n' "$out" | grep -cxF "  $DUALOLD")" "0"
assert_not_contains "both present: no old-path warning" "$out" "old path"

INJREPO="$TEST_TMPDIR/threshold-inject"
mkdir -p "$INJREPO/docs/conventions"
make_repo "$INJREPO"
cp "$SLOP" "$INJREPO/doc.md"
cat >"$INJREPO/docs/conventions/ai-slop.local.yaml" <<EOF
thresholds:
  ai_vocabulary: "99\nSCANNED[\$(touch $INJREPO/PWNED)0]\t5\t5\t0"
EOF
out="$(CLAUDE_PROJECT_DIR="$INJREPO" bash "$DETECT" "$INJREPO/doc.md" 2>&1)"
assert_eq "threshold injection: a forged density row runs no command" "$([[ -e "$INJREPO/PWNED" ]] && echo ran || echo none)" "none"
assert_not_contains "threshold injection: a forged row reaches no path" "$out" "SCANNED["

CRLFREPO="$TEST_TMPDIR/crlf-repo"
mkdir -p "$CRLFREPO/docs/conventions" "$CRLFREPO/quirks"
make_repo "$CRLFREPO"
cp "$SLOP" "$CRLFREPO/allowed.md"
cp "$SLOP" "$CRLFREPO/vendored.md"
cp "$RAP/quirks/doc.md" "$CRLFREPO/quirks/doc.md"
cp "$RAP/plain.md" "$CRLFREPO/plain.md"
cp "$PREPO/doc.md" "$CRLFREPO/phrases.md"
awk '{printf "%s\r\n", $0}' >"$CRLFREPO/docs/conventions/ai-slop.local.yaml" <<'EOF'
excluded_paths: ["vendored.md"]
em_dash_allowed_paths: ["allowed.md"]
rule_allowed_paths:
  rule-filler-phrases: ["quirks/**"]
phrase_add: ["chef.s kiss architecture"]
phrase_remove: ["(the|my) honest take"]
thresholds:
  ai_vocabulary: 999
  copulative_avoidance: 999
disabled_rules: ["rule-significance-inflation"]
EOF
crlf_detect() {
  (cd "$CRLFREPO" && CLAUDE_PROJECT_DIR="$CRLFREPO" bash "$DETECT" "$@" 2>&1)
}

out="$(crlf_detect "$CRLFREPO/vendored.md")"
assert_contains "crlf yaml: excluded_paths still declines the file" "$out" "Declined: file=vendored.md cause=excluded-glob"

out="$(crlf_detect "$CRLFREPO/allowed.md")"
assert_not_contains "crlf yaml: em_dash_allowed_paths still exempts the document" "$out" "Finding: rule=ai-slop/audit/rule-em-dash"
assert_contains "crlf yaml: the em-dash exemption is a decline, not a dropped file" "$out" "rule=ai-slop/audit/rule-em-dash findings=0 declined=1 declined_marker=0 declined_quote=0 declined_config=1 disabled=0"
assert_contains "crlf yaml: disabled_rules still applies" "$out" "rule=ai-slop/audit/rule-significance-inflation findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0 disabled=1"

out="$(crlf_detect "$CRLFREPO/quirks/doc.md" "$CRLFREPO/plain.md")"
assert_not_contains "crlf yaml: rule_allowed_paths still declines the listed path" "$out" "file=quirks/doc.md"
assert_contains "crlf yaml: rule_allowed_paths decline still counted" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=1 declined=1"

out="$(crlf_detect "$CRLFREPO/phrases.md")"
assert_contains "crlf yaml: phrase_add and phrase_remove still apply" "$out" "rule=ai-slop/audit/rule-model-era-phrases findings=2 declined=0"

out="$(crlf_detect --show-config)"
assert_contains "crlf yaml: scalar threshold parses without the carriage return" "$out" "threshold_ai_vocabulary=999 (rule"

TRUNCREPO="$TEST_TMPDIR/trunc-yaml-repo"
mkdir -p "$TRUNCREPO/docs/conventions"
make_repo "$TRUNCREPO"
printf '%s\n' 'thresholds:' '  ai_vocabulary: 999' 'bad: {flow: map}' >"$TRUNCREPO/docs/conventions/ai-slop.yaml"
out="$(CLAUDE_PROJECT_DIR="$TRUNCREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "malformed layer: the partially parsed threshold is refused" "$out" "threshold_ai_vocabulary=3.0 (rule"

OKREPO="$TEST_TMPDIR/trunc-ok-repo"
mkdir -p "$OKREPO/docs/conventions"
make_repo "$OKREPO"
printf '%s\n' 'thresholds:' '  ai_vocabulary: 999' >"$OKREPO/docs/conventions/ai-slop.yaml"
out="$(CLAUDE_PROJECT_DIR="$OKREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "malformed layer: the same value from a well-formed layer still applies" "$out" "threshold_ai_vocabulary=999 (rule"

OLDREPO="$TEST_TMPDIR/old-json-repo"
mkdir -p "$OLDREPO/.claude"
make_repo "$OLDREPO"
printf '%s\n' '{ "thresholds": { "ai_vocabulary": 999 } }' >"$OLDREPO/.claude/ai-slop.json"
printf '%s\n' '{ "thresholds": { "copulative_avoidance": 999 } }' >"$OLDREPO/.claude/ai-slop.local.json"
out="$(CLAUDE_PROJECT_DIR="$OLDREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "yaml: the old team file is not read when the YAML is absent" "$out" "threshold_ai_vocabulary=3.0 (rule rule-ai-vocabulary) [layer: default]"
assert_contains "yaml: a value no layer supplied reports the default layer" "$out" "threshold_copulative_avoidance=4.0 (rule rule-copulative-avoidance) [layer: default]"
assert_not_contains "yaml: neither old file is a listed layer" "$out" "$OLDREPO/.claude/"

YREPO="$TEST_TMPDIR/yaml-repo"
mkdir -p "$YREPO/.claude" "$YREPO/docs/conventions"
make_repo "$YREPO"
printf '%s\n' '{ "thresholds": { "ai_vocabulary": 999 }, "disabled_rules": ["rule-em-dash"], "excluded_paths": ["old/**"] }' >"$YREPO/.claude/ai-slop.json"
cat >"$YREPO/docs/conventions/ai-slop.yaml" <<'EOF'
# a comment with a "quote" and a # hash
thresholds:
  ai_vocabulary: 2.5   # trailing comment
disabled_rules:
  - "rule-emoji-formatting"
excluded_paths: ["vendor/**", "gen/*.md"]
em_dash_allowed_paths: []
rule_allowed_paths:
  rule-ai-vocabulary:
    - "docs/marketing/**"
  rule-em-dash: []
EOF
out="$(CLAUDE_PROJECT_DIR="$YREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "yaml: the YAML is a listed layer" "$out" "$YREPO/docs/conventions/ai-slop.yaml"
assert_not_contains "yaml: the old file is not read beside it" "$out" "$YREPO/.claude/ai-slop.json"
assert_contains "yaml: a scalar comes from the YAML" "$out" "threshold_ai_vocabulary=2.5 (rule rule-ai-vocabulary) [layer: $YREPO/docs/conventions/ai-slop.yaml]"
assert_contains "yaml: a list comes from the YAML and names its layer" "$out" "disabled_rules=rule-emoji-formatting [layer: $YREPO/docs/conventions/ai-slop.yaml]"
assert_contains "yaml: a flow-sequence list is read" "$out" "excluded_paths=vendor/** gen/*.md [layer: $YREPO/docs/conventions/ai-slop.yaml]"
assert_contains "yaml: a per-rule glob list names its layer" "$out" "rule_allowed_paths[rule-ai-vocabulary]=docs/marketing/** [layer: $YREPO/docs/conventions/ai-slop.yaml]"
assert_not_contains "yaml: an empty per-rule list leaves the rule unexempted" "$out" "rule_allowed_paths[rule-em-dash]"

printf '%s\n' 'thresholds:' '  copulative_avoidance: 7' 'disabled_rules: []' >"$YREPO/docs/conventions/ai-slop.local.yaml"
out="$(CLAUDE_PROJECT_DIR="$YREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "yaml: the personal override supplies its own scalar" "$out" "threshold_copulative_avoidance=7 (rule rule-copulative-avoidance) [layer: $YREPO/docs/conventions/ai-slop.local.yaml]"
assert_contains "yaml: the team YAML still supplies the key the personal override left" "$out" "threshold_ai_vocabulary=2.5 (rule rule-ai-vocabulary) [layer: $YREPO/docs/conventions/ai-slop.yaml]"
assert_contains "yaml: an explicit empty list in the personal override clears the team list" "$out" "disabled_rules= [layer: $YREPO/docs/conventions/ai-slop.local.yaml]"

printf '%s\n' 'phrase_remove:' '  - "(the|my) honest take"' >"$YREPO/docs/conventions/ai-slop.local.yaml"
out="$(CLAUDE_PROJECT_DIR="$YREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "yaml: phrase_remove alone names its layer" "$out" "model_phrases=(the part most people skip|that.s the unlock) [layer: add default, remove $YREPO/docs/conventions/ai-slop.local.yaml]"

LAYREPO="$TEST_TMPDIR/yaml-layer-names-repo"
mkdir -p "$LAYREPO/docs/conventions"
make_repo "$LAYREPO"
LAYTEAM="$LAYREPO/docs/conventions/ai-slop.yaml"
LAYLOCAL="$LAYREPO/docs/conventions/ai-slop.local.yaml"
printf '%s\n' 'vocab_add: ["zyx"]' 'em_dash_allowed_paths: ["a/**"]' >"$LAYTEAM"
printf '%s\n' 'vocab_remove: ["delve"]' 'rule_allowed_paths:' '  rule-em-dash: ["b/**"]' >"$LAYLOCAL"
out="$(CLAUDE_PROJECT_DIR="$LAYREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "yaml: vocab_add and vocab_remove each name their layer" "$out" " zyx [layer: add $LAYTEAM, remove $LAYLOCAL]"
assert_contains "yaml: em_dash_allowed_paths names its layer" "$out" "em_dash_allowed_paths=a/** [layer: $LAYTEAM]"
assert_contains "yaml: an em dash allowlist from both keys names both layers" "$out" "rule_allowed_paths[rule-em-dash]=b/** a/** [layer: $LAYLOCAL, $LAYTEAM]"
assert_contains "yaml: a list no layer sets names the default layer" "$out" "disabled_rules= [layer: default]"

BADY="$TEST_TMPDIR/yaml-bad-repo"
mkdir -p "$BADY/docs/conventions"
make_repo "$BADY"
printf '%s\n' 'thresholds: {ai_vocabulary: 999}' >"$BADY/docs/conventions/ai-slop.yaml"
out="$(CLAUDE_PROJECT_DIR="$BADY" bash "$DETECT" --show-config 2>&1)"
assert_contains "yaml: a layer outside the subset is refused" "$out" "threshold_ai_vocabulary=3.0 (rule rule-ai-vocabulary) [layer: default]"

cp "$SLOP" "$YREPO/doc.md"
printf '%s\n' 'excluded_paths:' '  - "doc.md"' >"$YREPO/docs/conventions/ai-slop.yaml"
rm -f "$YREPO/docs/conventions/ai-slop.local.yaml"
out="$(cd "$YREPO" && CLAUDE_PROJECT_DIR="$YREPO" bash "$DETECT" --list-targets "$YREPO/doc.md" 2>&1)"
assert_not_contains "yaml: excluded_paths from the YAML drops the target" "$out" "doc.md"

a="$(bash "$DETECT" "$ALLRULES" 2>&1)"
b="$(LC_ALL=C bash "$DETECT" "$ALLRULES" 2>&1)"
if [[ "$a" == "$b" ]]; then
  pass "portability: output identical under LC_ALL=C"
else
  fail "portability: output identical under LC_ALL=C" "identical" "differs"
fi

FENCY="$TEST_TMPDIR/fency.md"
cat >"$FENCY" <<EOF
# Fences

   \`\`\`text
   An em dash ${EM} inside an indented fence stays exempt.
   ~~~
   Still inside the backtick fence: delve, tapestry ${EM} exempt too.
   \`\`\`

An em dash ${EM} in prose after the fence closes must flag.
EOF

out="$(bash "$DETECT" "$FENCY" 2>&1)"
assert_contains "fences: prose after close still flags" "$out" "rule=ai-slop/audit/rule-em-dash findings=1 "
assert_not_contains "fences: indented fence content exempt, tilde does not close backtick fence" "$out" "delve"

LISTFENCE="$TEST_TMPDIR/listfence.md"
cat >"$LISTFENCE" <<EOF
# Ordered list fence

1. \`\`\`text
   Inside a fence ${EM} cromulentia stays exempt.
   \`\`\`

An em dash ${EM} after the closer must flag.
EOF
out="$(bash "$DETECT" "$LISTFENCE" 2>&1)"
assert_contains "ordered-marker fence: prose after the closer still flags" "$out" "line=7"
assert_not_contains "ordered-marker fence: fenced content stays exempt" "$out" "cromulentia"

BULLETFENCE="$TEST_TMPDIR/bulletfence.md"
cat >"$BULLETFENCE" <<EOF
# Bullet list fence

- \`\`\`text
  Inside a bullet fence ${EM} zephyrantic stays exempt.
  \`\`\`

An em dash ${EM} after the bullet closer must flag.
EOF
out="$(bash "$DETECT" "$BULLETFENCE" 2>&1)"
assert_contains "bullet-marker fence: prose after the closer still flags" "$out" "line=7"
assert_not_contains "bullet-marker fence: fenced content stays exempt" "$out" "zephyrantic"

UNCLOSED="$TEST_TMPDIR/unclosed.md"
cat >"$UNCLOSED" <<EOF
# Unclosed fence

\`\`\`text
An em dash ${EM} inside a fence that never closes.
EOF
out="$(bash "$DETECT" "$UNCLOSED" 2>&1)"
rc=$?
assert_exit "unclosed fence: the run still exits 0" 0 "$rc"
assert_contains "unclosed fence: the warning names the opening line" "$out" "code fence opened at line 3"
assert_contains "unclosed fence: the warning names the file" "$out" "unclosed.md"

LONGNUM="$TEST_TMPDIR/longnum.md"
cat >"$LONGNUM" <<EOF
# Long number

1234567890. \`\`\`text

An em dash ${EM} after it must still flag.
EOF
out="$(bash "$DETECT" "$LONGNUM" 2>&1)"
assert_contains "ordered marker: a ten-digit number does not open a fence" "$out" "rule=ai-slop/audit/rule-em-dash findings=1 "

DEDENT="$TEST_TMPDIR/dedent.md"
cat >"$DEDENT" <<EOF
- \`\`\`text
  inside the item ${EM} stays exempt
after the item ${EM} must flag
EOF
out="$(bash "$DETECT" "$DEDENT" 2>&1)"
assert_contains "list fence dedent: the dedented line is scanned" "$out" "rule=ai-slop/audit/rule-em-dash findings=1 "
assert_contains "list fence dedent: it is the line below the item" "$out" "line=3"
assert_not_contains "list fence dedent: the item's own fenced content stays exempt" "$out" "inside the item"
assert_not_contains "list fence dedent: a container-ended fence is not reported unclosed" "$out" "is never closed"

DEDENTBLANK="$TEST_TMPDIR/dedentblank.md"
cat >"$DEDENTBLANK" <<EOF
1. \`\`\`text
   inside the item ${EM} stays exempt

after the blank line ${EM} must flag
EOF
out="$(bash "$DETECT" "$DEDENTBLANK" 2>&1)"
assert_contains "list fence dedent: a blank line keeps the fence open" "$out" "rule=ai-slop/audit/rule-em-dash findings=1 "
assert_contains "list fence dedent: the paragraph below the blank line is scanned" "$out" "line=4"
assert_not_contains "list fence dedent: content before the blank line stays exempt" "$out" "inside the item"

DEDENTFENCE="$TEST_TMPDIR/dedentfence.md"
cat >"$DEDENTFENCE" <<EOF
- \`\`\`text
  inside the item
\`\`\`
after the new opener ${EM} is code
EOF
out="$(bash "$DETECT" "$DEDENTFENCE" 2>&1)"
assert_contains "list fence dedent: a column-zero fence below the item opens a new block" "$out" "rule=ai-slop/audit/rule-em-dash findings=0 "
assert_not_contains "list fence dedent: the line inside that new block stays exempt" "$out" "after the new opener"
assert_contains "list fence dedent: the new block running to EOF is reported unclosed" "$out" "code fence opened at line 3 is never closed"

GENERATED="$TEST_TMPDIR/generated.md"
cat >"$GENERATED" <<EOF
# Generated region

Mentioning \`<!-- BEGIN GENERATED: x -->\` in prose opens nothing ${EM} must flag.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->
Inside the region ${EM} zephyrantic stays exempt.
<!-- END GENERATED: plugin options -->

After the region ${EM} must flag.
EOF
out="$(bash "$DETECT" "$GENERATED" 2>&1)"
assert_contains "generated region: prose outside it flags" "$out" "rule=ai-slop/audit/rule-em-dash findings=2 "
assert_contains "generated region: the line after END is scanned" "$out" "line=9"
assert_not_contains "generated region: its content stays exempt" "$out" "zephyrantic"

GENUNCLOSED="$TEST_TMPDIR/genunclosed.md"
cat >"$GENUNCLOSED" <<EOF
# Unclosed region

<!-- BEGIN GENERATED: x -->
An em dash ${EM} in a region that never closes.
EOF
out="$(bash "$DETECT" "$GENUNCLOSED" 2>&1)"
assert_contains "generated region: an unclosed one is reported" "$out" "generated region opened at line 3 is never closed"

DIRT="$TEST_TMPDIR/dirt"
mkdir -p "$DIRT/sub"
cat >"$DIRT/a.md" <<EOF
An em dash ${EM} here.
EOF
cat >"$DIRT/sub/b.md" <<EOF
Another em dash ${EM} here.
EOF

out="$(bash "$DETECT" "$DIRT" 2>&1)"
assert_contains "dir target: expands recursively to markdown" "$out" "2 files scanned"
assert_contains "dir target: findings from nested file" "$out" "sub/b.md"

GITDIR="$TEST_TMPDIR/gitrepo"
mkdir -p "$GITDIR/docs"
git -C "$GITDIR" init -q
cat >"$GITDIR/docs/tracked.md" <<EOF
A tracked em dash ${EM} here.
EOF
cat >"$GITDIR/docs/untracked.md" <<EOF
An untracked em dash ${EM} here.
EOF
git -C "$GITDIR" add docs/tracked.md
cat >"$GITDIR/sibling.md" <<EOF
A sibling em dash ${EM} here.
EOF
git -C "$GITDIR" add sibling.md
out="$(bash "$DETECT" "$GITDIR/docs" 2>&1)"
assert_contains "dir target in git repo: tracked file scanned via ls-files" "$out" "file=$GITDIR/docs/tracked.md"
assert_contains "dir target in git repo: only the tracked file counts" "$out" "1 files scanned"
assert_not_contains "dir target in git repo: sibling outside the subtree is not scanned" "$out" "sibling.md"

GITSPELL="$(git -C "$GITDIR/docs" rev-parse --show-toplevel)/docs"
PWDSPELL="$(cd "$GITDIR/docs" && pwd)"

out="$(bash "$DETECT" "$GITSPELL" 2>&1)"
assert_contains "dir target, git spelling: the emitted path keeps that spelling" "$out" "file=$GITSPELL/tracked.md"
assert_contains "dir target, git spelling: only the tracked file counts" "$out" "1 files scanned"

out="$(bash "$DETECT" "$PWDSPELL" 2>&1)"
assert_contains "dir target, shell spelling: the emitted path keeps that spelling" "$out" "file=$PWDSPELL/tracked.md"
assert_contains "dir target, shell spelling: only the tracked file counts" "$out" "1 files scanned"

out="$(bash "$DETECT" "$GITDIR/docs/" 2>&1)"
assert_contains "dir target with a trailing slash: the emitted path is not doubled" "$out" "file=$GITDIR/docs/tracked.md"
assert_not_contains "dir target with a trailing slash: no doubled separator" "$out" "file=$GITDIR/docs//tracked.md"
assert_contains "dir target with a trailing slash: only the tracked file counts" "$out" "1 files scanned"

BAREREPO="$TEST_TMPDIR/barerepo"
mkdir -p "$BAREREPO/unicode"
git -C "$BAREREPO" init -q
printf 'A tracked em dash %s here.\n' "$EM" >"$BAREREPO/unicode/notes${EM}name.md"
printf 'A tracked em dash %s here too.\n' "$EM" >"$BAREREPO/ascii.md"
git -C "$BAREREPO" add "unicode/notes${EM}name.md" ascii.md

out="$(cd "$BAREREPO" && CLAUDE_PROJECT_DIR="$BAREREPO" bash "$DETECT" 2>&1)"
assert_contains "bare invocation: the non-ASCII tracked file is in the report" "$out" "file=unicode/notes${EM}name.md"
assert_contains "bare invocation: both tracked files count" "$out" "2 files scanned"

BADLS_BIN="$TEST_TMPDIR/bin-badls"
mkdir -p "$BADLS_BIN"
REAL_GIT="$(command -v git)"
cat >"$BADLS_BIN/git" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do
  if [[ "\$a" == "ls-files" ]]; then
    echo "fatal: stubbed ls-files failure" >&2
    exit 128
  fi
done
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$BADLS_BIN/git"
out="$(cd "$BAREREPO" && PATH="$BADLS_BIN:$PATH" CLAUDE_PROJECT_DIR="$BAREREPO" bash "$DETECT" 2>&1)"
assert_contains "bare invocation, listing fails: the summary reports 0 files scanned" "$out" "0 files scanned"

REAL_AWK="$(command -v awk)"
make_failing_awk() {
  mkdir -p "$1"
  cat >"$1/awk" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do
  if [[ "\$a" == *scan.awk ]]; then
    n=\$(( \$(cat "$1/calls" 2>/dev/null || echo 0) + 1 ))
    echo "\$n" >"$1/calls"
    if [[ "\$n" -le $2 ]]; then
      echo "awk: fatal error: internal error" >&2
      exit $3
    fi
  fi
done
exec "$REAL_AWK" "\$@"
EOF
  chmod +x "$1/awk"
}
RETRY_DOC="$TEST_TMPDIR/retry.md"
printf 'One em dash %s in prose.\n' "$EM" >"$RETRY_DOC"

make_failing_awk "$TEST_TMPDIR/bin-awk-abort-once" 1 134
out="$(PATH="$TEST_TMPDIR/bin-awk-abort-once:$PATH" bash "$DETECT" "$RETRY_DOC" 2>&1)"
rc=$?
assert_exit "extraction aborts once: the retry completes the scan" 0 "$rc"
assert_contains "extraction aborts once: a retry notice reaches stderr" "$out" "prose extraction aborted (awk exit 134); retrying once"
assert_contains "extraction aborts once: the retried scan still reports the finding" "$out" "Finding: rule=ai-slop/audit/rule-em-dash"

make_failing_awk "$TEST_TMPDIR/bin-awk-abort-always" 99 134
out="$(PATH="$TEST_TMPDIR/bin-awk-abort-always:$PATH" bash "$DETECT" "$RETRY_DOC" 2>&1)"
rc=$?
assert_exit "extraction always aborts: the scan exits 2" 2 "$rc"
assert_contains "extraction always aborts: the failure message stands" "$out" "prose extraction failed; nothing was scanned"
assert_eq "extraction always aborts: it is retried once, not more" "$(cat "$TEST_TMPDIR/bin-awk-abort-always/calls")" "2"

make_failing_awk "$TEST_TMPDIR/bin-awk-error" 99 2
out="$(PATH="$TEST_TMPDIR/bin-awk-error:$PATH" bash "$DETECT" "$RETRY_DOC" 2>&1)"
rc=$?
assert_exit "extraction fails without an abort: the scan exits 2" 2 "$rc"
assert_eq "extraction fails without an abort: no retry runs" "$(cat "$TEST_TMPDIR/bin-awk-error/calls")" "1"

LONGLINE="$(printf 'x%.0s' $(seq 1 75)) em${EM}dash tail"
BOUNDARY="$TEST_TMPDIR/boundary.md"
printf '%s\n' "$LONGLINE" >"$BOUNDARY"
out="$(bash "$DETECT" "$BOUNDARY" 2>&1)"
if LC_ALL=C grep -q $'\xe2\x80\x94' <<<"$out"; then
  pass "excerpt truncation: em dash at boundary survives whole"
elif LC_ALL=C grep -q $'\xe2' <<<"$out"; then
  fail "excerpt truncation: no partial multi-byte sequence" "whole em dash or none" "lone lead byte present"
else
  pass "excerpt truncation: partial sequence dropped cleanly"
fi

EMIT="$SCRIPT_DIR/emit-findings.sh"
EMITSRC="$TEST_TMPDIR/emitsrc.md"
cat >"$EMITSRC" <<EOF
# Mixed-tier sample

A pipe | and an em dash ${EM} on one line.

As of my knowledge cutoff, this was true.
EOF

DETOUT="$TEST_TMPDIR/detect-out.txt"
bash "$DETECT" "$EMITSRC" >"$DETOUT" 2>&1 || true
FOUT="$TEST_TMPDIR/findings/ai-slop.md"

out="$(bash "$EMIT" --from "$DETOUT" --out "$FOUT" --branch test-branch 2>&1)"
assert_contains "emit: reports destination" "$out" "wrote $FOUT"
fcontent="$(cat "$FOUT")"
assert_contains "emit: frontmatter type" "$fcontent" "type: review-findings"
assert_contains "emit: frontmatter branch" "$fcontent" "branch: test-branch"
if LC_ALL=C grep -qE '^date: [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' "$FOUT"; then
  pass "emit: ISO-8601 extended UTC date"
else
  fail "emit: ISO-8601 extended UTC date" "YYYY-MM-DDThh:mm:ssZ" "$(grep '^date:' "$FOUT")"
fi
assert_contains "emit: finding cell leads with qualified rule id" "$fcontent" "ai-slop/audit/rule-em-dash"
assert_contains "emit: prose pipe arrives sanitized" "$fcontent" "pipe / and"

SYNTH="$TEST_TMPDIR/synth-out.txt"
cat >"$SYNTH" <<'EOF'
Finding: rule=ai-slop/audit/rule-em-dash file=doc.md line=1 fired=zero|tolerance excerpt=text
Summary rule=ai-slop/audit/rule-em-dash findings=1 declined=0 disabled=0
EOF
bash "$EMIT" --from "$SYNTH" --out "$TEST_TMPDIR/findings/synth.md" --branch test-branch >/dev/null 2>&1
assert_contains "emit: pipe escaped in cell" "$(cat "$TEST_TMPDIR/findings/synth.md")" 'zero\|tolerance'

ALREADY="$TEST_TMPDIR/already-esc.txt"
cat >"$ALREADY" <<'EOF'
Finding: rule=ai-slop/audit/rule-em-dash file=doc.md line=1 fired=a\|b excerpt=text
Summary rule=ai-slop/audit/rule-em-dash findings=1 declined=0 disabled=0
EOF
ALREADY_OUT="$TEST_TMPDIR/findings/already-esc.md"
bash "$EMIT" --from "$ALREADY" --out "$ALREADY_OUT" --branch test-branch >/dev/null 2>&1
already_row="$(LC_ALL=C grep -m1 '^| 1 ' "$ALREADY_OUT")"
assert_not_contains "emit: an already-escaped pipe is not double-escaped" "$already_row" '\\\|'
assert_contains "emit: and survives as a single-escaped literal" "$already_row" 'a\|b'
already_delims="$(printf '%s' "$already_row" | sed 's/\\|//g' | awk -F'|' '{print NF - 1}')"
assert_contains "emit: so the row still parses as exactly 7 cells" "delims=$already_delims" "delims=8"

SPELL_REAL="$TEST_TMPDIR/spell-real"
SPELL_LINK="$TEST_TMPDIR/spell-link"
mkdir -p "$SPELL_REAL"
(
  cd "$SPELL_REAL" || exit 1
  git init -q .
  git config user.email t@example.com
  git config user.name Test
)
ln -s "$SPELL_REAL" "$SPELL_LINK"
printf 'Finding: rule=ai-slop/audit/rule-em-dash file=%s/doc.md line=1 fired=zero excerpt=text\n' "$SPELL_LINK" >"$TEST_TMPDIR/spell.txt"
printf 'Summary rule=ai-slop/audit/rule-em-dash findings=1 declined=0 disabled=0\n' >>"$TEST_TMPDIR/spell.txt"
SPELL_OUT="$TEST_TMPDIR/findings/spell.md"
(cd "$SPELL_LINK" && bash "$EMIT" --from "$TEST_TMPDIR/spell.txt" --out "$SPELL_OUT" --branch test-branch) >/dev/null 2>&1
spell_body="$(cat "$SPELL_OUT")"
assert_contains "emit: a pwd-spelled absolute path is relativized" "$spell_body" "| doc.md:1 |"
assert_not_contains "emit: Location carries no absolute prefix" "$spell_body" "$SPELL_LINK/doc.md"
assert_not_contains "emit: Location carries no git-toplevel prefix either" "$spell_body" "$SPELL_REAL/doc.md"

SPOOF="$TEST_TMPDIR/spoof.md"
cat >"$SPOOF" <<EOF
The docs file=README.md line=12 ${EM} see reference.
EOF
SPOOFOUT="$TEST_TMPDIR/spoof-out.txt"
bash "$DETECT" "$SPOOF" >"$SPOOFOUT" 2>&1 || true
bash "$EMIT" --from "$SPOOFOUT" --out "$TEST_TMPDIR/findings/spoof.md" --branch test-branch >/dev/null 2>&1
assert_contains "emit: excerpt field tokens cannot spoof Location" \
  "$(cat "$TEST_TMPDIR/findings/spoof.md")" "spoof.md:1 |"
first_row="$(LC_ALL=C grep -m1 '^| 1 |' "$FOUT")"
assert_contains "emit: IMPORTANT ranks first" "$first_row" "IMPORTANT"
assert_contains "emit: surfaces zero-result rules listed" "$fcontent" "rule-utm-params"

out="$(bash "$EMIT" --from "$DETOUT" --out "$FOUT" --branch test-branch 2>&1)"
assert_contains "emit: non-overwrite suffix on existing file" "$out" "ai-slop-2.md"

CLEANOUT="$TEST_TMPDIR/clean-out.txt"
bash "$DETECT" "$CLEAN" >"$CLEANOUT" 2>&1 || true
bash "$EMIT" --from "$CLEANOUT" --out "$TEST_TMPDIR/findings/none.md" --branch test-branch >/dev/null 2>&1
if [[ -f "$TEST_TMPDIR/findings/none.md" ]] && LC_ALL=C grep -q '^## Findings' "$TEST_TMPDIR/findings/none.md"; then
  pass "emit: zero findings still writes (coverage is the payload)"
else
  fail "emit: zero findings still writes (coverage is the payload)" "file with empty Findings" "missing"
fi

if bash "$EMIT" --from "$EMITSRC" --out "$TEST_TMPDIR/findings/garbage.md" --branch test-branch >/dev/null 2>&1; then
  fail "emit: refuses non-detector input" "exit 3" "exit 0"
else
  rc=$?
  if [[ "$rc" -eq 3 && ! -e "$TEST_TMPDIR/findings/garbage.md" ]]; then
    pass "emit: refuses non-detector input"
  else
    fail "emit: refuses non-detector input" "exit 3, no file" "exit $rc"
  fi
fi

emit_branch_line() {
  local b="$1" out="$TEST_TMPDIR/findings/ybranch.md"
  rm -f "$TEST_TMPDIR/findings/ybranch"*.md
  bash "$EMIT" --from "$DETOUT" --out "$out" --branch "$b" </dev/null >/dev/null 2>&1 || true
  [[ -f "$out" ]] || {
    printf 'MISSING\n'
    return 0
  }
  LC_ALL=C grep -m1 '^branch:' "$out" </dev/null || true
}
assert_branch_line() {
  local got
  got="$(emit_branch_line "$1")"
  if [[ "$got" == "$2" ]]; then pass "$3"; else fail "$3" "$2" "$got"; fi
}

for b in '?foo' ':foo' ',foo' '[foo' ']foo' '{foo' '}foo' '#foo' \
  '&foo' '*foo' '!foo' '|foo' '>foo' '%foo' '@foo' '`foo' "'foo"; do
  assert_branch_line "$b" "branch: \"$b\"" \
    "emit: indicator branch '$b' is emitted as a quoted scalar"
done

assert_branch_line '"foo' 'branch: "\"foo"' \
  'emit: indicator branch (leading double quote) is quoted and escaped'

for b in 'has: colon' 'has #hash'; do
  assert_branch_line "$b" "branch: \"$b\"" \
    "emit: branch '$b' is quoted (plain scalar would end early)"
done

for b in 'main' 'feat/3179-slug' 'release-1.2_x'; do
  assert_branch_line "$b" "branch: $b" \
    "emit: ordinary branch '$b' stays an unquoted plain scalar"
done

for b in true null 123 yes FALSE '~'; do
  assert_branch_line "$b" "branch: \"$b\"" "emit: implicit-type branch '$b' is quoted"
done

assert_branch_line '@with"quote' 'branch: "@with\"quote"' \
  "emit: a quote character inside an indicator branch is escaped"

EXPECTED_IMPORTANT="rule-knowledge-cutoff-disclaimer rule-llm-citation-artifacts rule-chatbot-artifacts"
EXPECTED_SUGGESTION="rule-em-dash rule-emoji-formatting rule-curly-artifacts rule-significance-inflation rule-negative-parallelism rule-challenges-conclusion rule-utm-params rule-filler-phrases rule-stacked-hedging rule-model-era-phrases rule-title-case rule-ai-vocabulary rule-copulative-avoidance"

ROSTER="$(bash "$DETECT" "$CLEAN" 2>&1 | LC_ALL=C sed -n 's|^Summary rule=ai-slop/audit/\([a-z-]*\) .*|\1|p' | sort)"
EXPECTED_ROSTER="$(printf '%s %s' "$EXPECTED_IMPORTANT" "$EXPECTED_SUGGESTION" | tr ' ' '\n' | sort)"
if [[ "$ROSTER" == "$EXPECTED_ROSTER" ]]; then
  pass "roster agreement: detect.sh ships exactly the 16 tabled rules"
else
  fail "roster agreement: detect.sh ships exactly the 16 tabled rules" \
    "the tabled set" "$(diff <(echo "$EXPECTED_ROSTER") <(echo "$ROSTER") | tr '\n' ' ')"
fi

TIERSRC="$TEST_TMPDIR/tier-src.txt"
: >"$TIERSRC"
for slug in $EXPECTED_IMPORTANT $EXPECTED_SUGGESTION; do
  printf 'Finding: rule=ai-slop/audit/%s file=doc.md line=1 fired=synthetic excerpt=sample\n' "$slug" >>"$TIERSRC"
  printf 'Summary rule=ai-slop/audit/%s findings=1 declined=0 disabled=0\n' "$slug" >>"$TIERSRC"
done

TIEROUT="$TEST_TMPDIR/findings/tiers.md"
bash "$EMIT" --from "$TIERSRC" --out "$TIEROUT" --branch test-branch >/dev/null 2>&1
tier_content="$(cat "$TIEROUT")"

assert_tier() {
  local row
  row="$(LC_ALL=C grep -m1 "ai-slop/audit/$1 " "$TIEROUT")"
  case "$row" in
    *"| $2 |"*) pass "tier mirror: $1 is $2" ;;
    *) fail "tier mirror: $1 is $2" "$2" "$row" ;;
  esac
}
for slug in $EXPECTED_IMPORTANT; do assert_tier "$slug" IMPORTANT; done
for slug in $EXPECTED_SUGGESTION; do assert_tier "$slug" SUGGESTION; done

assert_not_contains "frontmatter: no uncomputed tier: field" "$tier_content" "tier:"
assert_contains "action: filler-phrases carries its substitution, not the generic judgment string" \
  "$(LC_ALL=C grep -m1 'rule-filler-phrases' "$TIEROUT")" 'in order to'
assert_contains "action: title-case names the sentence-case repair" \
  "$(LC_ALL=C grep -m1 'rule-title-case' "$TIEROUT")" "sentence case"
assert_contains "action: stacked-hedging names the one-hedge repair" \
  "$(LC_ALL=C grep -m1 'rule-stacked-hedging' "$TIEROUT")" "states the real uncertainty"

WRAPQ="$TEST_TMPDIR/wrapq.md"
cat >"$WRAPQ" <<'EOF'
# Wrapped quotes

The pattern fires on "challenges remained", "challenges
remainder", "challenges remaining", "challenges persisted"; it does not
fire on "challenges-adjacent".

Plain prose written in order to trip the wording rule.

- A bullet with an unmatched quote "here
- The next bullet is written in order to stay scanned

A 6" bolt is written in order to stay scanned, and so is
the line after the inch mark, written in order to stay scanned.
EOF
out="$(bash "$DETECT" "$WRAPQ" 2>&1)"
assert_contains "wrapped quote: documented phrases across a line break stay exempt" "$out" "rule=ai-slop/audit/rule-challenges-conclusion findings=0"
assert_contains "wrapped quote: exempt candidates counted under the quote cause" "$out" "rule=ai-slop/audit/rule-challenges-conclusion findings=0 declined=2 declined_marker=0 declined_quote=2 declined_config=0"
assert_contains "wrapped quote: an unmatched quote resets at the next list item; an inch mark opens nothing" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=4"

UNDERSCORE="$TEST_TMPDIR/underscore.md"
cat >"$UNDERSCORE" <<'EOF'
# Naming

Private fields take a leading underscore. The underscore is the convention;
one underscore per field, never two. A field with no underscore fails review,
and a field whose underscore is trailing fails too. Count the underscore once.
EOF
out="$(bash "$DETECT" "$UNDERSCORE" 2>&1)"
assert_contains "vocab: the noun underscore does not fire the density rule" "$out" "rule=ai-slop/audit/rule-ai-vocabulary findings=0"

SPLITMARK="$TEST_TMPDIR/splitmark.md"
cat >"$SPLITMARK" <<EOF
# Split

An em dash ${EM} with a marker. <!-- ai-slop-ignore: quoted example -->
EOF
out="$(bash "$DETECT" "$SPLITMARK" 2>&1)"
assert_contains "split declined: a line marker counts under marker" "$out" "rule=ai-slop/audit/rule-em-dash findings=0 declined=1 declined_marker=1 declined_quote=0 declined_config=0"
out="$(bash "$DETECT" "$QUOTED" 2>&1)"
assert_contains "split declined: quote-exempt hits count under quote" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=1 declined=2 declined_marker=0 declined_quote=2 declined_config=0"
out="$(CLAUDE_PROJECT_DIR="$RAP" bash "$DETECT" "$RAP/quirks/doc.md" 2>&1)"
assert_contains "split declined: a rule_allowed_paths exemption counts under config" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=0 declined=1 declined_marker=0 declined_quote=0 declined_config=1"

ATTRIB="$TEST_TMPDIR/attrib.md"
cat >"$ATTRIB" <<EOF
# Marker attribution

An em dash ${EM} on a marked line. <!-- ai-slop-ignore: attribution case -->
EOF
out="$(bash "$DETECT" "$ATTRIB" 2>&1)"
assert_contains "per-rule marker: the rule the exempted line matches is charged" "$out" "rule=ai-slop/audit/rule-em-dash findings=0 declined=1 declined_marker=1 declined_quote=0 declined_config=0"
assert_contains "per-rule marker: a rule the exempted line cannot match is charged nothing" "$out" "rule=ai-slop/audit/rule-utm-params findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0"

QUOTEDMARK="$TEST_TMPDIR/quotedmark.md"
cat >"$QUOTEDMARK" <<EOF
# Quoted marker

> A quote written in order to ship ${EM} here. <!-- ai-slop-ignore: quoted -->
EOF
out="$(bash "$DETECT" "$QUOTEDMARK" 2>&1)"
assert_contains "per-rule marker: a typography rule is charged the exempted blockquote line" "$out" "rule=ai-slop/audit/rule-em-dash findings=0 declined=1 declined_marker=1 declined_quote=0 declined_config=0"
assert_contains "per-rule marker: a wording rule is not charged quoted exempted material" "$out" "rule=ai-slop/audit/rule-filler-phrases findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0"

MARKREASON="$TEST_TMPDIR/markreason.md"
cat >"$MARKREASON" <<'EOF'
# Marker reason

Plain prose with no candidate in it. <!-- ai-slop-ignore: delve tapestry pivotal -->
EOF
out="$(bash "$DETECT" "$MARKREASON" 2>&1)"
assert_contains "per-rule marker: words inside the marker reason are not counted" "$out" "rule=ai-slop/audit/rule-ai-vocabulary findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0"

ALLBLOCK="$TEST_TMPDIR/allblock.md"
cat >"$ALLBLOCK" <<'EOF'
<!-- ai-slop-ignore-start: vocabulary sample -->
Delve tapestry pivotal crucial meticulous vibrant.
Intricate renowned enduring interplay groundbreaking.
<!-- ai-slop-ignore-end: end of sample -->
EOF
out="$(bash "$DETECT" "$ALLBLOCK" 2>&1)"
assert_contains "per-rule marker: a density rule counts exempted occurrences with no scannable words left" "$out" "rule=ai-slop/audit/rule-ai-vocabulary findings=0 declined=11 declined_marker=11 declined_quote=0 declined_config=0"
assert_contains "per-rule marker: a pattern rule the block cannot match stays at zero" "$out" "rule=ai-slop/audit/rule-utm-params findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0"

out="$(bash "$DETECT" "$FILEMARK" 2>&1)"
assert_contains "whole-file marker: a rule the prose matches is charged one file decline" "$out" "rule=ai-slop/audit/rule-em-dash findings=0 declined=1 declined_marker=1 declined_quote=0 declined_config=0"
assert_contains "whole-file marker: a rule the prose does not match is charged one file decline too" "$out" "rule=ai-slop/audit/rule-utm-params findings=0 declined=1 declined_marker=1 declined_quote=0 declined_config=0"

CHUNK_A="$TEST_TMPDIR/chunk-a.txt"
CHUNK_B="$TEST_TMPDIR/chunk-b.txt"
cat >"$CHUNK_A" <<'EOF'
Finding: rule=ai-slop/audit/rule-em-dash file=a.md line=3 fired=zero-tolerance excerpt=one
Summary rule=ai-slop/audit/rule-em-dash findings=1 declined=1 declined_marker=1 declined_quote=0 declined_config=0 disabled=0
Summary rule=ai-slop/audit/rule-filler-phrases findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0 disabled=1
Summary rule=ai-slop/audit/rule-utm-params findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0 disabled=0
Summary total: 1 findings across 3 files scanned (0 files declined)
EOF
cat >"$CHUNK_B" <<'EOF'
Declined: file=vendor/x.md cause=excluded-glob
Summary rule=ai-slop/audit/rule-em-dash findings=0 declined=2 declined_marker=0 declined_quote=2 declined_config=0 disabled=0
Summary rule=ai-slop/audit/rule-filler-phrases findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0 disabled=1
Summary rule=ai-slop/audit/rule-utm-params findings=0 declined=0 declined_marker=0 declined_quote=0 declined_config=0 disabled=0
Summary total: 0 findings across 2 files scanned (1 files declined)
EOF
CHUNKOUT="$TEST_TMPDIR/findings/chunked.md"
bash "$EMIT" --from "$CHUNK_A" --from "$CHUNK_B" --out "$CHUNKOUT" --branch test-branch >/dev/null 2>&1
ccontent="$(cat "$CHUNKOUT")"
assert_contains "emit chunked: files scanned and chunk count are summed" "$ccontent" "Scanned: 5 files in 2 chunk(s); 1 whole file(s) declined."
assert_contains "emit chunked: declined counts sum across chunks with their split" "$ccontent" "Declined candidates: ai-slop/audit/rule-em-dash count=3 (marker=1, quote=2, config=0)"
assert_contains "emit chunked: a config-disabled rule is named" "$ccontent" "Disabled by config: [ai-slop/audit/rule-filler-phrases]"
assert_contains "emit chunked: a rule with zero findings in every chunk returns no result" "$ccontent" "Returned no result: [ai-slop/audit/rule-utm-params]"
assert_not_contains "emit chunked: a rule that fired in one chunk is not called no-result" "$ccontent" "Returned no result: [ai-slop/audit/rule-em-dash"
assert_contains "emit chunked: the declined-file row survives" "$ccontent" "Declined: file=vendor/x.md cause=excluded-glob"
assert_contains "emit chunked: the finding row from the first chunk is present" "$ccontent" "a.md:3"

_repo_root="$SCRIPT_DIR"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
[[ -n "$_repo_root" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
HANDOFF_SCHEMA="$_repo_root/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
validator="${CHECK_JSONSCHEMA_BIN:-check-jsonschema}"
assert_handoff_valid() {
  local file="$TEST_TMPDIR/envelope-$CASE_NUM.json" verdict
  printf '%s\n' "$2" >"$file"
  if ! command -v "$validator" >/dev/null 2>&1 || [[ ! -f "$HANDOFF_SCHEMA" ]]; then
    skip "$1" "$validator or the schema is missing"
    return
  fi
  verdict="$(HOME="$PIP_USER_SITE_HOME" "$validator" --schemafile "$HANDOFF_SCHEMA" "$file" 2>&1)" && verdict=valid
  assert_eq "$1" "valid" "$verdict"
}
assert_jq() {
  if ! command -v jq >/dev/null 2>&1; then
    skip "$1" "jq is missing"
    return
  fi
  assert_eq "$1" "$2" "$(jq -r "$3" <<<"$4" 2>&1)"
}
tree_snapshot() {
  (cd "$1" && find . -print | LC_ALL=C sort && find . -type f -exec cksum {} + | LC_ALL=C sort)
}

HREPO="$TEST_TMPDIR/handoff-repo"
make_repo "$HREPO"
mkdir -p "$HREPO/docs"
cp "$SLOP" "$HREPO/docs/slop.md"
cp "$CLEAN" "$HREPO/clean.md"
git -C "$HREPO" add docs/slop.md clean.md
git -C "$HREPO" -c user.name=t -c user.email=t@example.com commit -q -m init
HOTHER="$TEST_TMPDIR/handoff-elsewhere"
mkdir -p "$HOTHER"

help_out="$(bash "$DETECT" --help)"
assert_contains "usage: lists --repo" "$help_out" "--repo <dir>"
assert_contains "usage: lists --json" "$help_out" "--json"
assert_contains "usage: lists --unattended" "$help_out" "--unattended"

missing_err="$(cd "$HOTHER" && bash "$DETECT" --repo "$TEST_TMPDIR/no-such-dir" 2>&1 >/dev/null)"
missing_rc="$(
  cd "$HOTHER" && bash "$DETECT" --repo "$TEST_TMPDIR/no-such-dir" >/dev/null 2>&1
  printf '%s' "$?"
)"
assert_exit "--repo: an unknown directory is a usage error" 2 "$missing_rc"
assert_contains "--repo: an unknown directory names the directory" "$missing_err" "--repo is not a directory: $TEST_TMPDIR/no-such-dir"

repo_text="$(cd "$HOTHER" && bash "$DETECT" --repo "$HREPO" 2>/dev/null)"
assert_contains "--repo: scans that directory's tracked markdown, not the working directory's" "$repo_text" "file=docs/slop.md"
assert_contains "--repo: counts the target repo's files" "$repo_text" "across 2 files scanned"
rel_text="$(cd "$HOTHER" && bash "$DETECT" --repo "$HREPO" docs/slop.md 2>/dev/null)"
assert_contains "--repo: a relative target resolves against the read root" "$rel_text" "across 1 files scanned"

json_out="$(cd "$HOTHER" && bash "$DETECT" --repo "$HREPO" --json 2>/dev/null)"
json_rc=$?
assert_exit "--json: a scan exits 0" 0 "$json_rc"
assert_handoff_valid "--json: the envelope validates against candidate-handoff/v1" "$json_out"
assert_jq "--json: stdout is one JSON document naming its schema" "candidate-handoff/v1" '.schema_version' "$json_out"
assert_jq "--json: the producer names the plugin, skill and script" "ai-slop/audit/skills/audit/scripts/detect.sh" \
  '.producer | "\(.plugin)/\(.skill)/\(.script)"' "$json_out"
assert_jq "--json: repo falls back to the read root's absolute path" "$(cd "$HREPO" && pwd -P)" '.repo' "$json_out"
assert_jq "--json: a full scan is ok with no gaps" "ok 0" '"\(.status) \(.gaps | length)"' "$json_out"
assert_jq "--json: one candidate per text Finding row" "$(grep -c '^Finding: ' <<<"$repo_text")" '.candidates | length' "$json_out"
assert_jq "--json: an em-dash candidate carries a stable id and its location" "rule-em-dash:docs/slop.md:3 rule-em-dash docs/slop.md 3" \
  '[.candidates[] | select(.dimension == "rule-em-dash")][0] | "\(.id) \(.dimension) \(.locations[0].path) \(.locations[0].line)"' "$json_out"
json_again="$(cd "$HOTHER" && bash "$DETECT" --repo "$HREPO" --json 2>/dev/null)"
assert_jq "--json: candidate ids are stable across runs" "$(jq -c '[.candidates[].id]' <<<"$json_out" 2>&1)" '[.candidates[].id] | tostring' "$json_again"

json_abs="$(cd "$HOTHER" && bash "$DETECT" --repo "$HREPO" --json "$SLOP" 2>/dev/null)"
assert_handoff_valid "--json: a target outside the read root still validates" "$json_abs"
assert_jq "--json: a target outside the read root is located at ." "." '.candidates[0].locations[0].path' "$json_abs"

json_norepo="$(cd "$HOTHER" && bash "$DETECT" --repo "$HOTHER" --json 2>/dev/null)"
norepo_rc=$?
assert_exit "--json: a read root outside git still exits 0" 0 "$norepo_rc"
assert_handoff_valid "--json: a not-a-repository envelope validates" "$json_norepo"
assert_jq "--json: a read root outside git is a gap" "gap not-a-repository" '"\(.status) \(.gaps[0].code)"' "$json_norepo"

HEMPTY="$TEST_TMPDIR/handoff-empty"
make_repo "$HEMPTY"
json_empty="$(cd "$HOTHER" && bash "$DETECT" --repo "$HEMPTY" --json 2>/dev/null)"
assert_handoff_valid "--json: an empty repository envelope validates" "$json_empty"
assert_jq "--json: a repository with no markdown is a gap, not a clean tree" "gap no-markdown" '"\(.status) \(.gaps[0].code)"' "$json_empty"

combo_rc="$(
  bash "$DETECT" --repo "$HREPO" --json --list-targets >/dev/null 2>&1
  printf '%s' "$?"
)"
assert_exit "--json: combined with --list-targets is a usage error" 2 "$combo_rc"

before="$(tree_snapshot "$HREPO")"
ro_out="$(cd "$HOTHER" && bash "$DETECT" --repo "$HREPO" --json --unattended 2>/dev/null </dev/null)"
assert_handoff_valid "--unattended: the envelope validates" "$ro_out"
assert_eq "--unattended: no file in the target repo is created or modified" "$before" "$(tree_snapshot "$HREPO")"
assert_eq "--unattended: the work tree stays clean" "" "$(git -C "$HREPO" status --porcelain)"

SYMLINK_CASES=(
  "symlink: a tracked link out of the repository is named on stderr"
  "symlink: the file it leads to is not scanned"
  "symlink: --list-targets leaves the link out"
  "symlink: --json reports the skipped link as a gap of a partial scan"
  "symlink: --json with only a skipped link is a gap that names it"
  "symlink: a link under excluded_paths is declined as excluded"
  "symlink: a link under excluded_paths is not named as skipped"
)
if ln -s /dev/null "$TEST_TMPDIR/symlink-probe" 2>/dev/null && [[ -L "$TEST_TMPDIR/symlink-probe" ]] &&
  command -v realpath >/dev/null 2>&1; then
  SLREPO="$TEST_TMPDIR/symlink-repo"
  SLOUT="$TEST_TMPDIR/symlink-outside"
  mkdir -p "$SLREPO" "$SLOUT"
  printf '# Outside\n\nIt is worth noting that this file is not in the repository.\n' >"$SLOUT/notes.md"
  cp "$CLEAN" "$SLREPO/clean.md"
  ln -s "$SLOUT/notes.md" "$SLREPO/linked.md"
  make_repo "$SLREPO"
  git -C "$SLREPO" add clean.md linked.md
  SLREPO_P="$(cd "$SLREPO" && pwd -P)"
  out="$(cd "$HOTHER" && bash "$DETECT" --repo "$SLREPO" 2>&1)"
  assert_contains "${SYMLINK_CASES[0]}" "$out" \
    "detect.sh: skipped a symlinked path that does not resolve to a file its repository tracks: $SLREPO_P/linked.md -> $(realpath -- "$SLOUT/notes.md")"
  assert_contains "${SYMLINK_CASES[1]}" "$out" "Summary total: 0 findings across 1 files scanned"
  listed="$(cd "$HOTHER" && bash "$DETECT" --repo "$SLREPO" --list-targets 2>/dev/null)"
  assert_eq "${SYMLINK_CASES[2]}" "$listed" "clean.md"$'\t'"$SLREPO_P/clean.md"
  out="$(cd "$HOTHER" && bash "$DETECT" --repo "$SLREPO" --json --unattended 2>/dev/null)"
  assert_eq "${SYMLINK_CASES[3]}" "$(jq -r '.status + " " + (.gaps | map(.code + ":" + .surface) | join(","))' <<<"$out")" \
    "partial symlink-skipped:linked.md"
  out="$(cd "$HOTHER" && bash "$DETECT" --repo "$SLREPO" --json --unattended linked.md 2>/dev/null)"
  assert_eq "${SYMLINK_CASES[4]}" "$(jq -r '.status + " " + (.gaps | map(.code + ":" + .surface) | join(","))' <<<"$out")" \
    "gap symlink-skipped:linked.md"
  mkdir -p "$SLREPO/docs/conventions"
  printf 'excluded_paths: ["linked.md"]\n' >"$SLREPO/docs/conventions/ai-slop.yaml"
  out="$(cd "$HOTHER" && bash "$DETECT" --repo "$SLREPO" 2>&1)"
  assert_contains "${SYMLINK_CASES[5]}" "$out" "Declined: file=linked.md cause=excluded-glob"
  assert_not_contains "${SYMLINK_CASES[6]}" "$out" "skipped a symlinked path"
else
  for name in "${SYMLINK_CASES[@]}"; do
    skip "$name" 'no symlinks or no realpath here'
  done
fi

FM_ONLY="$TEST_TMPDIR/frontmatter-only.md"
cat >"$FM_ONLY" <<EOF
---
name: em-dash-grader
pattern: '...${EM}...'
description: "In order to delve into a vibrant tapestry, it is worth noting."
---
# Clean body

Plain prose with no tells.
EOF
out="$(bash "$DETECT" "$FM_ONLY" 2>&1)"
assert_not_contains "frontmatter: pattern with em-dash and slop in YAML frontmatter yields zero findings" "$out" "Finding:"
assert_contains "frontmatter: frontmatter-only slop reports 0 findings total" "$out" "Summary total: 0 findings across 1 files scanned"

FM_PROSE="$TEST_TMPDIR/frontmatter-prose.md"
cat >"$FM_PROSE" <<EOF
---
name: grader
pattern: '...${EM}...'
---
# Real prose

An em dash ${EM} after frontmatter must fire.
Written in order to verify post-frontmatter wording.
EOF
out="$(bash "$DETECT" "$FM_PROSE" 2>&1)"
assert_contains "frontmatter: real em-dash after frontmatter still fires at exact line" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=$FM_PROSE line=7 fired=zero-tolerance"
assert_contains "frontmatter: real wording tell after frontmatter still fires at exact line" "$out" "Finding: rule=ai-slop/audit/rule-filler-phrases file=$FM_PROSE line=8 fired=filler phrase"
assert_contains "frontmatter: only post-frontmatter em-dash counts" "$out" "rule=ai-slop/audit/rule-em-dash findings=1 "

FM_DOTS="$TEST_TMPDIR/frontmatter-dots.md"
cat >"$FM_DOTS" <<EOF
---
pattern: '...${EM}...'
...
Clean prose after dot-closed frontmatter.
EOF
out="$(bash "$DETECT" "$FM_DOTS" 2>&1)"
assert_not_contains "frontmatter: closing ... delimiter skips YAML frontmatter" "$out" "Finding:"

FM_CRLF="$TEST_TMPDIR/frontmatter-crlf.md"
awk '{printf "%s\r\n", $0}' >"$FM_CRLF" <<EOF
---
pattern: '...${EM}...'
---
Prose ${EM} after CRLF frontmatter.
EOF
out="$(bash "$DETECT" "$FM_CRLF" 2>&1)"
assert_contains "frontmatter: CRLF frontmatter skipped and prose after it fires at line 4" "$out" "rule-em-dash file=$FM_CRLF line=4 "
assert_contains "frontmatter: CRLF frontmatter em-dash not double-counted" "$out" "rule=ai-slop/audit/rule-em-dash findings=1 "

FM_UNCLOSED="$TEST_TMPDIR/frontmatter-unclosed.md"
cat >"$FM_UNCLOSED" <<EOF
---
An em dash ${EM} after an unclosed leading horizontal rule must still fire.
EOF
out="$(bash "$DETECT" "$FM_UNCLOSED" 2>&1)"
assert_contains "frontmatter: unclosed leading --- does not swallow prose" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=$FM_UNCLOSED line=2 "

FM_MID="$TEST_TMPDIR/frontmatter-mid.md"
cat >"$FM_MID" <<EOF
# Heading

---
An em dash ${EM} between thematic breaks must fire.
---
EOF
out="$(bash "$DETECT" "$FM_MID" 2>&1)"
assert_contains "frontmatter: mid-file --- thematic breaks do not hide prose" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=$FM_MID line=4 "

FM_REPO="$TEST_TMPDIR/fm-json-repo"
make_repo "$FM_REPO"
cp "$FM_ONLY" "$FM_REPO/fm-only.md"
cp "$FM_PROSE" "$FM_REPO/fm-prose.md"
git -C "$FM_REPO" add fm-only.md fm-prose.md
fm_json="$(cd "$HOTHER" && bash "$DETECT" --repo "$FM_REPO" --json --unattended 2>/dev/null)"
assert_handoff_valid "frontmatter --json: envelope validates" "$fm_json"
assert_jq "frontmatter --json: only post-frontmatter findings emitted with exact line" "fm-prose.md:7,fm-prose.md:8" \
  '[.candidates[] | "\(.locations[0].path):\(.locations[0].line)"] | join(",")' "$fm_json"

EX_REPO="$TEST_TMPDIR/default-excl-repo"
make_repo "$EX_REPO"
mkdir -p "$EX_REPO/evals" "$EX_REPO/plugins/demo/evals/cases" "$EX_REPO/fixtures" "$EX_REPO/tests/fixtures/nested" "$EX_REPO/docs" "$EX_REPO/my-evals"
printf 'Root eval %s dash.\n' "$EM" >"$EX_REPO/evals/root-case.md"
printf 'Nested eval %s dash.\n' "$EM" >"$EX_REPO/plugins/demo/evals/cases/case.md"
printf 'Root fixture %s dash.\n' "$EM" >"$EX_REPO/fixtures/root-fix.md"
printf 'Nested fixture %s dash.\n' "$EM" >"$EX_REPO/tests/fixtures/nested/sample.md"
printf 'Real prose %s dash.\n' "$EM" >"$EX_REPO/docs/guide.md"
printf 'Near-miss dir %s dash.\n' "$EM" >"$EX_REPO/my-evals/note.md"
git -C "$EX_REPO" add -A >/dev/null 2>&1

out="$(CLAUDE_PROJECT_DIR="$EX_REPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "default excluded_paths: --show-config reports default globs" "$out" "Effective: excluded_paths=**/evals/** **/fixtures/** [layer: default]"

out="$(cd "$HOTHER" && bash "$DETECT" --repo "$EX_REPO" 2>&1)"
assert_not_contains "default excluded_paths: root evals/ yields zero findings" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=evals/root-case.md"
assert_not_contains "default excluded_paths: nested evals/ yields zero findings" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=plugins/demo/evals/cases/case.md"
assert_not_contains "default excluded_paths: root fixtures/ yields zero findings" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=fixtures/root-fix.md"
assert_not_contains "default excluded_paths: nested fixtures/ yields zero findings" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=tests/fixtures/nested/sample.md"
assert_contains "default excluded_paths: excluded evals/ path is declined as excluded-glob" "$out" "Declined: file=plugins/demo/evals/cases/case.md cause=excluded-glob"
assert_contains "default excluded_paths: non-excluded docs/ prose still fires" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=docs/guide.md"
assert_contains "default excluded_paths: near-miss my-evals/ dir still fires" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=my-evals/note.md"
assert_contains "default excluded_paths: 2 scanned and 4 declined" "$out" "2 findings across 2 files scanned (4 files declined)"

out="$(cd "$HOTHER" && bash "$DETECT" --repo "$EX_REPO" evals/root-case.md 2>&1)"
assert_contains "default excluded_paths: relative root evals/ target is declined" "$out" "Declined: file=evals/root-case.md cause=excluded-glob"

listed="$(cd "$HOTHER" && bash "$DETECT" --repo "$EX_REPO" --list-targets 2>/dev/null)"
assert_not_contains "default excluded_paths: --list-targets omits evals/" "$listed" "evals/root-case.md"
assert_not_contains "default excluded_paths: --list-targets omits fixtures/" "$listed" "fixtures/root-fix.md"

mkdir -p "$EX_REPO/docs/conventions"
printf 'excluded_paths: []\n' >"$EX_REPO/docs/conventions/ai-slop.yaml"
out="$(cd "$HOTHER" && bash "$DETECT" --repo "$EX_REPO" 2>&1)"
assert_contains "default excluded_paths override: empty excluded_paths re-includes evals/ and fixtures/" "$out" "6 findings across 6 files scanned (0 files declined)"
assert_contains "default excluded_paths override: re-included evals/ fires" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=plugins/demo/evals/cases/case.md"
assert_contains "default excluded_paths override: re-included fixtures/ fires" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=tests/fixtures/nested/sample.md"

TMP_SPY_BIN="$TEST_TMPDIR/bin-mktemp-spy"
TMP_WATCH="$TEST_TMPDIR/scan-tmpdir"
mkdir -p "$TMP_SPY_BIN" "$TMP_WATCH"
REAL_MKTEMP="$(command -v mktemp)"
REAL_GREP="$(command -v grep)"
cat >"$TMP_SPY_BIN/mktemp" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$TMP_SPY_BIN/mktemp_calls"
exec "$REAL_MKTEMP" "\$@"
EOF
cat >"$TMP_SPY_BIN/grep" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do
  if [[ "\$a" == "-r" ]]; then
    printf '1\n' >>"$TMP_SPY_BIN/grep_r_calls"
    break
  fi
done
exec "$REAL_GREP" "\$@"
EOF
chmod +x "$TMP_SPY_BIN/mktemp" "$TMP_SPY_BIN/grep"
BATCH_REPO="$TEST_TMPDIR/batch-repo"
make_repo "$BATCH_REPO"
mkdir -p "$BATCH_REPO/docs"
for i in $(seq 1 50); do
  printf '# Doc %d\n\nClean prose line %d.\n' "$i" "$i" >"$BATCH_REPO/docs/doc-$i.md"
done
printf '# Slop\n\nAn em dash %s here.\n' "$EM" >"$BATCH_REPO/docs/slop.md"
git -C "$BATCH_REPO" add docs
batch_json="$(cd "$HOTHER" && TMPDIR="$TMP_WATCH" PATH="$TMP_SPY_BIN:$PATH" bash "$DETECT" --repo "$BATCH_REPO" --json --unattended 2>/dev/null)"
batch_rc=$?
mktemp_calls=0
scan_dir_calls=0
if [[ -f "$TMP_SPY_BIN/mktemp_calls" ]]; then
  mktemp_calls="$(wc -l <"$TMP_SPY_BIN/mktemp_calls" | tr -d ' ')"
  scan_dir_calls="$(grep -c 'ai-slop-detect' "$TMP_SPY_BIN/mktemp_calls" || true)"
fi
grep_r_calls=0
if [[ -f "$TMP_SPY_BIN/grep_r_calls" ]]; then
  grep_r_calls="$(wc -l <"$TMP_SPY_BIN/grep_r_calls" | tr -d ' ')"
fi
leftover_tmp="$(find "$TMP_WATCH" -mindepth 1 | wc -l | tr -d ' ')"
assert_exit "single-pass batch: 51-file repo exits 0" 0 "$batch_rc"
assert_handoff_valid "single-pass batch: JSON envelope validates" "$batch_json"
assert_jq "single-pass batch: reports the one finding" "1" '.candidates | length' "$batch_json"
assert_eq "single-pass batch: no per-file temp scan directory created" "0" "$scan_dir_calls"
assert_eq "single-pass batch: no grep -r fan-out passes run" "0" "$grep_r_calls"
if [[ "$mktemp_calls" -le 2 ]]; then
  pass "single-pass batch: at most a handful of temp creations (mktemp calls=$mktemp_calls)"
else
  fail "single-pass batch: at most a handful of temp creations" "<= 2 mktemp calls" "$mktemp_calls"
fi
assert_eq "single-pass batch: no leftover files in TMPDIR" "0" "$leftover_tmp"

OUTSIDE_SECRET="$TEST_TMPDIR/outside-secret.md"
printf '# Secret\n\nSensitive em dash %s LEAKED_SECRET_TOKEN here.\n' "$EM" >"$OUTSIDE_SECRET"
OUTROOT_REPO="$TEST_TMPDIR/out-of-root-git-repo"
make_repo "$OUTROOT_REPO"
printf '# Regular\n\nClean prose line.\n' >"$OUTROOT_REPO/a.md"
ln -s "$OUTSIDE_SECRET" "$OUTROOT_REPO/link.md"
git -C "$OUTROOT_REPO" add a.md link.md
out_symlink="$(cd "$HOTHER" && bash "$DETECT" "$OUTROOT_REPO" 2>&1)"
assert_not_contains "symlink guard: out-of-root symlink after regular file does not leak target" "$out_symlink" "LEAKED_SECRET_TOKEN"

NESTED_PARENT="$TEST_TMPDIR/nested-outer-repo"
make_repo "$NESTED_PARENT"
NESTED_SUB="$NESTED_PARENT/sub"
make_repo "$NESTED_SUB"
printf '# Sub Regular\n\nClean prose.\n' >"$NESTED_SUB/a.md"
ln -s "$OUTSIDE_SECRET" "$NESTED_SUB/link.md"
git -C "$NESTED_SUB" add a.md link.md
out_nested="$(cd "$HOTHER" && bash "$DETECT" "$NESTED_PARENT" 2>&1)"
assert_not_contains "symlink guard: nested git repo symlink does not leak target" "$out_nested" "LEAKED_SECRET_TOKEN"

FIXTURE_PARENT_REPO="$TEST_TMPDIR/fixtures/myrepo"
make_repo "$FIXTURE_PARENT_REPO"
mkdir -p "$FIXTURE_PARENT_REPO/docs"
printf '# Guide\n\nAn em dash %s here.\n' "$EM" >"$FIXTURE_PARENT_REPO/docs/guide.md"
git -C "$FIXTURE_PARENT_REPO" add docs/guide.md
out_fixture_parent="$(cd "$HOTHER" && bash "$DETECT" --repo "$FIXTURE_PARENT_REPO" 2>&1)"
rc_fixture_parent=$?
assert_exit "default excluded_paths: repo under fixtures/ ancestor exits 0" 0 "$rc_fixture_parent"
assert_contains "default excluded_paths: repo under fixtures/ ancestor still scans docs/guide.md" "$out_fixture_parent" "Finding: rule=ai-slop/audit/rule-em-dash file=docs/guide.md"

UNMATCHED_REPO="$TEST_TMPDIR/unmatched-glob-repo"
make_repo "$UNMATCHED_REPO"
mkdir -p "$UNMATCHED_REPO/docs/[draft" "$UNMATCHED_REPO/docs/conventions"
printf 'excluded_paths:\n  - "docs/[draft/*.md"\n' >"$UNMATCHED_REPO/docs/conventions/ai-slop.yaml"
printf '# Draft\n\nAn em dash %s here.\n' "$EM" >"$UNMATCHED_REPO/docs/[draft/wip.md"
printf '# Guide\n\nAn em dash %s here.\n' "$EM" >"$UNMATCHED_REPO/docs/guide.md"
git -C "$UNMATCHED_REPO" add -A >/dev/null 2>&1
out="$(cd "$HOTHER" && bash "$DETECT" --repo "$UNMATCHED_REPO" 2>&1)"
rc=$?
assert_exit "unmatched bracket glob: scan exits 0" 0 "$rc"
assert_contains "unmatched bracket glob: literal [ path is declined" "$out" "Declined: file=docs/[draft/wip.md cause=excluded-glob"
assert_contains "unmatched bracket glob: non-excluded file still reports finding" "$out" "Finding: rule=ai-slop/audit/rule-em-dash file=docs/guide.md"

CI_ERE_REPO="$TEST_TMPDIR/ci-ere-repo"
make_repo "$CI_ERE_REPO"
mkdir -p "$CI_ERE_REPO/docs/conventions"
printf 'phrase_add:\n  - "[[:upper:]]{4} magic"\n' >"$CI_ERE_REPO/docs/conventions/ai-slop.yaml"
printf '# Case test\n\nLine with ABCD magic here.\nLine with abcd magic here.\nLine with 1234 magic here.\n' >"$CI_ERE_REPO/docs/sample.md"
git -C "$CI_ERE_REPO" add -A >/dev/null 2>&1
out="$(cd "$HOTHER" && bash "$DETECT" --repo "$CI_ERE_REPO" 2>&1)"
rc=$?
assert_exit "phrase_add [[:upper:]]: scan exits 0" 0 "$rc"
assert_contains "phrase_add [[:upper:]]: matches uppercase ABCD magic" "$out" "Finding: rule=ai-slop/audit/rule-model-era-phrases file=docs/sample.md line=3"
assert_contains "phrase_add [[:upper:]]: matches lowercase abcd magic" "$out" "Finding: rule=ai-slop/audit/rule-model-era-phrases file=docs/sample.md line=4"
assert_not_contains "phrase_add [[:upper:]]: does not match digits 1234 magic" "$out" "line=5"

BS_REPO="$TEST_TMPDIR/json-backslash-repo"
make_repo "$BS_REPO"
printf '# Windows paths\n\nPath C:\\Temp\\demo with \\"quoted\\" text %s check.\n' "$EM" >"$BS_REPO/win.md"
git -C "$BS_REPO" add win.md
bs_json="$(cd "$HOTHER" && bash "$DETECT" --repo "$BS_REPO" --json --unattended 2>/dev/null)"
assert_handoff_valid "json_escape: backslash and quote excerpt produces valid handoff envelope" "$bs_json"
assert_jq "json_escape: excerpt preserves literal backslashes and escaped quote" \
  "Path C:\\Temp\\demo with \\\"quoted\\\" text ${EM} check." \
  '.candidates[0].metrics.excerpt' "$bs_json"
assert_jq "json_escape: evidence preserves literal Windows path" \
  "true" \
  '.candidates[0].evidence | contains("C:\\Temp\\demo")' "$bs_json"

PARITY_REPO="$TEST_TMPDIR/glob-parity-repo"
make_repo "$PARITY_REPO"
mkdir -p "$PARITY_REPO/docs/conventions" "$PARITY_REPO/nested" "$PARITY_REPO/sub/nested" \
  "$PARITY_REPO/docs/[draft" "$PARITY_REPO/abs" "$PARITY_REPO/keep"
cat >"$PARITY_REPO/docs/conventions/ai-slop.yaml" <<EOF
excluded_paths:
  - "**/nested/**"
  - "docs/doc-?.md"
  - "docs/v[0-9].md"
  - "docs/x[!0-9].md"
  - "docs/c[[:digit:]].md"
  - "docs/a+b(1).md"
  - "docs/[draft/*.md"
  - 'docs/lit\[1\].md'
  - "${PARITY_REPO}/abs/*.md"
EOF
for rel in \
  nested/a.md sub/nested/b.md \
  docs/doc-1.md docs/doc-10.md \
  docs/v3.md docs/va.md \
  docs/xa.md docs/x5.md \
  docs/c7.md docs/cz.md \
  'docs/a+b(1).md' docs/aaab1.md \
  'docs/[draft/wip.md' \
  'docs/lit[1].md' docs/lit1.md \
  abs/hit.md keep/ok.md; do
  printf '# Title\n\nAn em dash %s here.\n' "$EM" >"$PARITY_REPO/$rel"
done
git -C "$PARITY_REPO" add -A >/dev/null 2>&1
parity_listed="$(cd "$HOTHER" && bash "$DETECT" --repo "$PARITY_REPO" --list-targets 2>/dev/null | cut -f1 | LC_ALL=C sort)"
parity_scan="$(cd "$HOTHER" && bash "$DETECT" --repo "$PARITY_REPO" 2>&1)"
parity_scanned="$(printf '%s\n' "$parity_scan" | awk '/^Finding: / { for (i = 1; i <= NF; i++) if ($i ~ /^file=/) { sub(/^file=/, "", $i); print $i } }' | LC_ALL=C sort -u)"
parity_declined="$(printf '%s\n' "$parity_scan" | awk '/^Declined: .* cause=excluded-glob$/ { for (i = 1; i <= NF; i++) if ($i ~ /^file=/) { sub(/^file=/, "", $i); print $i } }' | LC_ALL=C sort -u)"
expected_parity_included="$(printf '%s\n' docs/aaab1.md docs/cz.md docs/doc-10.md docs/lit1.md docs/va.md docs/x5.md keep/ok.md | LC_ALL=C sort)"
expected_parity_declined="$(printf '%s\n' abs/hit.md 'docs/[draft/wip.md' 'docs/a+b(1).md' docs/c7.md docs/doc-1.md 'docs/lit[1].md' docs/v3.md docs/xa.md nested/a.md sub/nested/b.md | LC_ALL=C sort)"
assert_eq "glob parity: --list-targets (bash) and scan (awk) agree on included files" "$parity_listed" "$parity_scanned"
assert_eq "glob parity: excluded set matches bash and awk globs" "$expected_parity_declined" "$parity_declined"
assert_eq "glob parity: included set matches non-excluded files" "$expected_parity_included" "$parity_scanned"

echo
TOTAL=$((CASE_NUM + SKIPPED))
RC=0
if [[ "$TOTAL" -ne "$EXPECTED_CASES" ]]; then
  RC=1
  printf 'CASE COUNT MISMATCH: ran %d cases (%d pass/fail + %d host skip), expected %d.\n' \
    "$TOTAL" "$CASE_NUM" "$SKIPPED" "$EXPECTED_CASES" >&2
  printf 'Either a case did not run, so this tally cannot be trusted, or a case was added or removed and EXPECTED_CASES needs updating.\n' >&2
fi
if [[ "$FAILED" -ne 0 ]]; then
  RC=1
  echo "$FAILED of $CASE_NUM cases FAILED, $SKIPPED host skip(s)"
elif [[ "$RC" -eq 0 ]]; then
  echo "All $CASE_NUM cases passed, $SKIPPED host skip(s)"
fi
exit "$RC"
