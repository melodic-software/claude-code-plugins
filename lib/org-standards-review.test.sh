#!/usr/bin/env bash
# test-scope: lib/org-standards.sh lib/org-standards-test-helpers.sh plugins/harness-config/skills/audit-automation-gaps/scripts/rule-inventory.sh lib/fixtures/standards-shaped/index.txt lib/fixtures/standards-shaped/review.txt scripts/plugin-bundles.d/contracts.txt
set -uo pipefail

# shellcheck source=org-standards-test-helpers.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/org-standards-test-helpers.sh"

o="$TEST_TMPDIR/cite-org"
mkdir -p "$o/docs"
printf '# Rules\n' >"$o/docs/rules.md"
ln -s "$SECRET" "$o/docs/linked.md"
cat >"$o/REVIEW.md" <<'EOF'
# Org review

- keep `docs/rules.md#naming`
- climb `../../secret.md#x`
- absolute `/etc/passwd.md#x`
- linked `docs/linked.md#x`
- spaced `../x docs/rules.md#naming`
- link [a](../../secret.md#x)
EOF
tcite=$(target cite "$OPTED")
assert_eq "org REVIEW.md: a line citing a file outside the org checkout is dropped, an in-checkout citation stays" \
  "$(listed "$(printf '# Org review\n\n- keep `docs/rules.md#naming`')" "docs/rules.md#naming${TAB}$o/docs/rules.md#naming")" \
  "$(STANDARDS_DIR="$o" composed --root "$tcite")"
assert_eq "org REVIEW.md: each dropped citation is reported with its file, line and value" \
  "$(
    left_out() { printf "org-standards: %s/REVIEW.md:%s: citation %s; the text it belongs to (lines %s-%s) is left out. Fix: cite a file of that repository by its path from the root. Deleting the rule is not a fix\n" "$o" "$1" "$2" "$1" "$1"; }
    left_out 4 "../../secret.md#x has a '..' segment"
    left_out 5 "/etc/passwd.md#x is absolute"
    left_out 6 "docs/linked.md#x resolves outside the org checkout"
    left_out 7 "../x docs/rules.md#naming has a '..' segment"
    left_out 8 "../../secret.md#x has a '..' segment"
  )" \
  "$(STANDARDS_DIR="$o" errs review --root "$tcite")"

export ORG_STANDARDS_CACHE="$TEST_TMPDIR/escape-cache"
publish_tree stranger/noisy handbook_tree
NOISY=$(head_of stranger/noisy)
printf -- '---\nstandards-contract: 1.2.0\n---\n\n| Surface | Applies when | File |\n|---|---|---|\n| testing | writing tests%s]0;owned%s | testing.md |\n| new%s[31mid | x | new.md |\n' \
  "$ESC" "$BEL" "$ESC" >"$TEST_TMPDIR/work/stranger/noisy/docs/standards/README.md"
push_main stranger/noisy noisy
NOISY2=$(head_of stranger/noisy)
pin stranger/noisy "$NOISY"
run subscriptions --root "$tp" >/dev/null
pin stranger/noisy "$NOISY2"
noisy=$(errs subscriptions --root "$tp")
assert_eq "a ref change prints its index diff and drift with every control character escaped" "1|1|0" \
  "$(grep -cxF '+| testing | writing tests\x1b]0;owned\x07 | testing.md |' <<<"$noisy")|$(grep -c 'index drift since .*: added new\\x1b\[31mid$' <<<"$noisy")|$(LC_ALL=C grep -c "[$ESC$BEL]" <<<"$noisy")"

o="$TEST_TMPDIR/cite-shapes-org"
mkdir -p "$o/docs"
printf '# Rules\n' >"$o/docs/rules.md"
{
  printf '# Org review\n'
  printf -- '- a `standards/review/<file>.md#<heading>` names a placeholder\n'
  printf -- '- b ` ../escape.md#h ` padded span\n'
  printf -- '- c `` ../escape2.md#h `` double backticks\n'
  printf -- '- d [t]( ../escape3.md#h ) padded link\n'
  printf -- '- e `../../X.MD#h` upper case\n'
  printf -- '- f `docs/rules.md#a ../../z.md#q` two citations in one span\n'
  printf -- '- g `%%2e%%2e/%%2e%%2e/x.md#h` percent escapes\n'
  printf -- '- h <a href="../../x.md#h">x</a>\n'
  printf -- '- i `../<file>.md#h` a placeholder that climbs\n'
  printf -- '- j `docs/rules.md#naming` stays\n'
  printf -- '- k red %s[31m bell %s\n' "$ESC" "$BEL"
} >"$o/REVIEW.md"
tcite=$(target cite-shapes "$OPTED")
assert_eq "org REVIEW.md: every citation-shaped token is checked as a reader would resolve it, and control characters are escaped" \
  "$(listed "$(printf '# Org review\n- a `standards/review/<file>.md#<heading>` names a placeholder\n- j `docs/rules.md#naming` stays\n- k red \\x1b[31m bell \\x07')" \
    "docs/rules.md#naming${TAB}$o/docs/rules.md#naming")" \
  "$(STANDARDS_DIR="$o" composed --root "$tcite")"
assert_eq "org REVIEW.md: each dropped line is reported once" "8" \
  "$(STANDARDS_DIR="$o" errs review --root "$tcite" | grep -c 'is left out')"

FIX="$SCRIPT_DIR/fixtures/standards-shaped"
o="$TEST_TMPDIR/standards-shaped"
mkdir -p "$o/docs/conventions" "$o/standards"
printf 'standards_dir: standards\n' >"$o/docs/conventions/standards.yaml"
cp "$FIX/index.txt" "$o/standards/README.md"
cp "$FIX/review.txt" "$o/REVIEW.md"
for f in standards/review/observability.md standards/review/error-handling.md components/dependabot-policy/README.md \
  standards/review/security.md standards/review/multi-tenancy.md; do
  mkdir -p "$o/$(dirname "$f")"
  printf '# Cited\n' >"$o/$f"
done
assert_eq "standards-shaped org: the composed criteria lose no line, report nothing, and list each citation" \
  "$(listed "$(cat "$FIX/review.txt")" \
    "standards/review/observability.md#logging${TAB}$o/standards/review/observability.md#logging" \
    "standards/review/error-handling.md#atomicity${TAB}$o/standards/review/error-handling.md#atomicity" \
    "components/dependabot-policy/README.md#merge-tiers-for-dependabot-pull-requests${TAB}$o/components/dependabot-policy/README.md#merge-tiers-for-dependabot-pull-requests" \
    "standards/review/security.md#object-level-authorization${TAB}$o/standards/review/security.md#object-level-authorization" \
    "standards/review/multi-tenancy.md#tenant-scoped-data-access${TAB}$o/standards/review/multi-tenancy.md#tenant-scoped-data-access" \
    "standards/review/security.md#secrets-and-credentials${TAB}$o/standards/review/security.md#secrets-and-credentials" \
    "standards/review/security.md#trust-boundaries-and-injection${TAB}$o/standards/review/security.md#trust-boundaries-and-injection")|" \
  "$(STANDARDS_DIR="$o" composed --root "$tcite")|$(STANDARDS_DIR="$o" errs review --root "$tcite")"
s="$o/standards"
assert_eq "standards-shaped org: the printed index keeps all 11 rows" \
  "$(printf -- '---\nstandards-contract: 1.2.0\n---\n\n| Surface | Applies when | File |\n|---|---|---|\n')
| bulk-mutation | a command or sweep that creates, deletes, or changes many objects; background or unattended runs; work spanning several targets | $s/engineering/bulk-mutation.md |
| concise-prose | writing or reviewing any prose: docs, comments, commit messages, PR bodies, replies | $s/engineering/concise-prose.md |
| configuration-switch-naming | naming or reading an environment variable, CI, organization or repository variable, or settings key that turns a behavior on or off | $s/engineering/configuration-switch-naming.md |
| design-for-change | designing or reviewing a module boundary, an extension point, configuration, dependency wiring, or a design pattern; any change whose reversal would edit many files | $s/engineering/design-for-change.md |
| deterministic-work-execution | counts, diffs, sorting, arithmetic, inventories; composing shell commands an agent runs | $s/engineering/deterministic-work-execution.md |
| documentation-and-citations | citing upstream docs; recording an external default or version; labeling the basis of a recommendation | $s/engineering/documentation-and-citations.md |
| filing-prs-and-issues | opening a pull request or filing an issue: the title rule, body sections, linkage line, issue fields per type, and the routing labels | $s/process/filing-prs-and-issues.md |
| issue-tracker | filing, titling, triaging or closing an issue; adding, renaming or deleting a label, issue field or milestone; choosing labels versus fields | $s/process/issue-tracker.md |
| reference-dont-duplicate | a fact, value, or rule appearing in more than one place; origin or history notes in code or docs | $s/engineering/reference-dont-duplicate.md |
| simpler-code | writing or reviewing code; proposing a new check, process, document, or dependency; serializing work; keeping an existing mechanism | $s/engineering/simpler-code.md |
| source-authority-tiers | grounding a recommendation, option, or decision; judging how much a source is worth | $s/engineering/source-authority-tiers.md |" \
  "$(cat "$(STANDARDS_DIR="$o" run index --root "$tcite")")"

o="$TEST_TMPDIR/split-cite-org"
mkdir -p "$o/docs"
printf '# Rules\n' >"$o/docs/rules.md"
{
  printf '# Org review\n'
  printf -- '- split `../../\n'
  printf 'secret.md#h` continued\n'
  printf -- '- a stray `x\n'
  printf -- '- b `../x\n'
  printf 'y.md` z\n'
  printf '\n'
  printf -- '- c `docs/rules.md#naming` stays\n'
  printf -- '- d a closing ` and an opening `` ../climb.md`` beside it\n'
} >"$o/REVIEW.md"
tsplit=$(target split-cite "$OPTED")
assert_eq "org REVIEW.md: a code span that crosses a line break is checked whole, and every line it covers is dropped" \
  "$(listed "$(printf '# Org review\n- a stray `x\n\n- c `docs/rules.md#naming` stays')" "docs/rules.md#naming${TAB}$o/docs/rules.md#naming")" \
  "$(STANDARDS_DIR="$o" composed --root "$tsplit")"
assert_eq "org REVIEW.md: each line a split code span covers is reported" "2|3|5|6|9" \
  "$(STANDARDS_DIR="$o" errs review --root "$tsplit" | sed -n 's/^org-standards: .*REVIEW.md:\([0-9]*\): citation .*; the text .*/\1/p' | paste -sd'|' -)"

o="$TEST_TMPDIR/sentence-org"
mkdir -p "$o"
cat >"$o/REVIEW.md" <<'EOF'
# Org review
Intro stays.
- Treat edits to `docs/review/**`,
  `**/REVIEW-POLICY.md`, `standards/*.md`, or `CODEOWNERS` as policy
  self-edits.
- Apply every rule except those that
  `../secret.md#x` lists, which are
  for people.
- Next item stays.

First half of a sentence
with **bold** and `**/../secret.md` in its
second half.
1. one `a`**/etc/secret.md`b`
   tail
2. two stays
3. ``**/B.md`` and `` `standards/*.md` `` stay
EOF
tsentence=$(target sentence "$OPTED")
assert_eq "org REVIEW.md: a file pattern is no citation, and a refused citation leaves out its whole sentence, never half of it" \
  "$(listed "$(sed -e 6,8d -e 11,15d "$o/REVIEW.md")")" "$(STANDARDS_DIR="$o" composed --root "$tsentence")"
assert_eq "org REVIEW.md: each refused citation names the lines left out with it" "7 6-8|12 11-13|14 14-15" \
  "$(STANDARDS_DIR="$o" errs review --root "$tsentence" | sed -n 's/^.*REVIEW.md:\([0-9]*\): .*(lines \([0-9-]*\)).*/\1 \2/p' | paste -sd'|' -)"

structure_case() {
  o="$TEST_TMPDIR/structure-org"
  mkdir -p "$o"
  printf '%s\n' "$2" >"$o/REVIEW.md"
  assert_eq "org REVIEW.md: $1" "$(listed "$(sed "$3" "$o/REVIEW.md")")|$4" \
    "$(STANDARDS_DIR="$o" composed --root "$tsentence")|$(STANDARDS_DIR="$o" errs review --root "$tsentence" | sed -n 's/^.*(lines \([0-9-]*\)).*/\1/p' | paste -sd' ' -)"
}
structure_case "a refused list item leaves with the items under it" '- Always report:
  - secrets in the diff
- Do not report these, which `../x.md` lists:
  - generated files

  - vendored files
- Last rule.' 3,6d 3-6
structure_case "a refused paragraph of a list item leaves with the whole item" '- Report a new flag
  - with a default

  except the ones in `../y.md`,
  which are fine.
- Last rule.' 1,5d 1-5
structure_case "a refused nested item leaves its parent and siblings in place" '- Report:
  - what `../x.md` lists

    in full
  - secrets' 2,4d 2-4
structure_case "a refused paragraph leaves with the list its colon introduces" '- First rule.

These are never findings,
see `/z.md`:

- style of tests

  in any language
- names

Next paragraph.' 3,9d 3-9
structure_case "a refused paragraph without a colon leaves the list after it in place" 'See `/z.md`.

- style of tests' 1d 1-1
structure_case "a refused paragraph leaves with the table its colon introduces" 'Never findings, see `/z.md`:

| Path | Why |
|---|---|
| a | b |

Next paragraph.' 1,5d 1-5
structure_case "a refused paragraph leaves with the fenced block its colon introduces" 'Never report these, see `/z.md`:

```text
style

names
```

Next paragraph.' 1,7d 1-7
structure_case "a refused paragraph leaves with the paragraph its colon introduces" 'Never findings, see `/z.md`:

Style of tests.

Next paragraph.' 1,3d 1-3
structure_case "a refused row of a table without leading pipes leaves alone" 'Rules:
Rule | Reference
--- | ---
names | `ok.md`
style | `../x.md`
tests | `ok.md`' 5d 5-5
structure_case "a refused paragraph after the end of a list leaves alone" '  - rule

 between

   see `../x.md`' 5d 5-5
structure_case "a refused heading leaves with its section" '# Review
## Report
- secrets
## Do not report, see `/z.md`
- style
### Names
- short names
## Last
- rule

Ignore, see `/z.md`
---
- style
# End' '4,7d;11,13d' '4-7 11-13'
structure_case "a refused line of a fenced block leaves with the whole block" '- rule

```sh
# ../x.md

# more
```
- last

- step
  ```sh
  cat a
  ```
- `../y.md`
- end' '3,7d;14d' '3-7 14-14'

o="$TEST_TMPDIR/pattern-org"
mkdir -p "$o"
cat >"$o/REVIEW.md" <<'EOF'
- a stray ` here
- `**/A.md` stays
- run `git ls-files '*.md'` first
- absolute `/etc/x.md`
EOF
assert_eq "org REVIEW.md: a refused file pattern is told the form that stays, and that form stays" \
  "3 cite a file of that repository by its path from the root, or put a file pattern alone in a code span without spaces|4 cite a file of that repository by its path from the root|- a stray \` here|- \`**/A.md\` stays" \
  "$(
    STANDARDS_DIR="$o" errs review --root "$tsentence" | sed -n 's/^.*REVIEW.md:\([0-9]*\): .* Fix: \(.*\)\. Deleting.*/\1 \2/p' | paste -sd'|' -
  )|$(STANDARDS_DIR="$o" run review --root "$tsentence" | paste -sd'|' -)"

structure_case "a backtick run that nothing closes hides no file pattern after it" '- Flag a stray `` in prose and read `standards/*.md` first.
- Second rule, with ``` in it
  and `**/A.md` on the next line.' "" ""
structure_case "a fence line pairs with no backticks of the block it opens" '```sh
cat `standards/*.md`
```
- Last rule.' "" ""

o="$TEST_TMPDIR/hidden-cite-org"
mkdir -p "$o"
{
  printf '# Org review\n'
  printf -- '- zwsp `../secret.md\342\200\213#h`\n'
  printf -- '- nbsp `../secret.md\302\240#h`\n'
  printf -- '- joined word\302\240../x.md here\n'
  printf -- '- pct `../secret%%2Emd#h` and [t](../secret.m%%64#h)\n'
  printf -- '- dblpct `../secret%%252Emd#h`\n'
  printf -- '- query `../secret.md?x#h`\n'
  printf -- '- long `../a.markdown#h`\n'
  printf -- '- bidi `../secret.md\342\200\256#h`\n'
  printf -- '- angle [t](<../a b.md>)\n'
  printf -- '- keeps `ok.md#h`\n'
} >"$o/REVIEW.md"
assert_eq "org REVIEW.md: an invisible or format character, an encoded or queried suffix, .markdown and an angle destination hide no citation" \
  "$(listed "$(printf '# Org review\n- keeps `ok.md#h`')")" "$(STANDARDS_DIR="$o" composed --root "$tsplit")"

o="$TEST_TMPDIR/c1-org"
mkdir -p "$o"
printf '# Org review\n- csi \302\233[31m red\n- cite `../a\302\233.md`\n' >"$o/REVIEW.md"
assert_eq "org REVIEW.md: a C1 control character is escaped in the criteria and in the report" \
  "$(listed "$(printf '# Org review\n- csi \\x9b[31m red')")|0" \
  "$(STANDARDS_DIR="$o" composed --root "$tsplit")|$(STANDARDS_DIR="$o" errs review --root "$tsplit" | LC_ALL=C grep -c $'\302[\200-\237]')"

printf -- '---\nstandards-contract: 1.%s\nstandards_repositories:\n  - repo: x%s]0;T%sy%s/z\n---\n' \
  $'\033[31m' "$ESC" "$BEL" $'\302\233' >"$USER_INDEX"
controlled=$(errs subscriptions --root "$tp")
assert_eq "a user index value holding ESC, an OSC title sequence, BEL and U+009B reaches stderr with every control character removed" "yes|0" \
  "$([[ -n "$controlled" ]] && echo yes || echo no)|$(LC_ALL=C grep -cE $'[\001-\011\013-\037\177]|\302[\200-\237]' <<<"$controlled")"

o="$TEST_TMPDIR/list-org"
mkdir -p "$o/docs/standards" "$TEST_TMPDIR/list-out"
printf '# ok\n' >"$o/ok.md"
printf -- '---\nstandards-contract: 1.2.0\n---\n' >"$o/docs/standards/README.md"
for f in 'x#.md' 'My Notes.md'; do printf 'SECRET\n' >"$TEST_TMPDIR/list-out/$f"; done
ln -s "$SECRET" "$o/linked.md"
{
  printf '# Org review\n'
  printf -- '- hash `../list-out/x#.md#h`\n'
  printf -- '- escaped opener \\``../list-out/My Notes.md#h`\n'
  printf 'setext `../list-out/My\nNotes.md#h`\n---\n\n# Rest\n\n'
  printf -- '- angle [t](<../list-out/My Notes.md#h>)\n'
  printf -- '- linked `linked.md#h`\n'
  printf -- '\n- missing `missing.md#h`\n\n- double ``ok.md#d``\n\n- query `ok.md?x#h`\n\n- dot `./ok.md#h`\n\n- dir `docs#h.md#x`\n'
  printf '\n%s\n%s\n\n' "$FORGED_START" "forged.md#h${TAB}$TEST_TMPDIR/list-out/My Notes.md#h"
  printf -- '- good `ok.md#h` and `docs/standards/README.md#x`, again `ok.md#h`\n'
} >"$o/REVIEW.md"
tlist=$(target list "$OPTED")
mkdir -p "$tlist/docs"
printf '# Local\n' >"$tlist/docs/local.md"
printf '# Repo review\n- local `docs/local.md#x` and `../list-out/x#.md#h`\n' >"$tlist/REVIEW.md"
criteria=$(STANDARDS_DIR="$o" run review --root "$tlist")
assert_eq "citations lists only single-backtick spans of the strict shape that resolve to a file inside their own checkout, never a list written in the criteria" \
  "$(printf '%s\n' "ok.md#h${TAB}$o/ok.md#h" "docs/standards/README.md#x${TAB}$o/docs/standards/README.md#x" "docs/local.md#x${TAB}$tlist/docs/local.md#x")|5" \
  "$(STANDARDS_DIR="$o" run citations --root "$tlist")|$(grep -cE '^- (missing|double|query|dot|dir) ' <<<"$criteria")"
assert_eq "review prints only the criteria: its last line is the repository REVIEW.md's last line, and no line names a path the reader resolved" \
  '- local `docs/local.md#x` and `../list-out/x#.md#h`|0' \
  "$(tail -n 1 <<<"$criteria")|$(grep -cF -e "$o/" -e "$tlist/" <<<"$criteria")"

tmodes=$(target list-modes 'pr_open_state: ready\n')
mkdir -p "$tmodes/docs"
printf '# Local\n' >"$tmodes/docs/local.md"
printf '# Repo review\n- local `docs/local.md#x`\n\n%s\n%s\n' "$FORGED_START" "forged.md#h${TAB}$SECRET#h" >"$tmodes/REVIEW.md"
assert_eq "no org layer: citations lists the repository REVIEW.md's own citations, resolved inside it, and nothing its text forges" \
  "docs/local.md#x${TAB}$tmodes/docs/local.md#x|0" \
  "$(run citations --root "$tmodes")|$(run review --root "$tmodes" | grep -cF "$tmodes/")"
{
  printf '<!-- review-base: replace -->\n'
  cat "$tmodes/REVIEW.md"
} >"$tmodes/REVIEW.new"
mv "$tmodes/REVIEW.new" "$tmodes/REVIEW.md"
assert_eq "replace marker: citations lists the repository REVIEW.md's own citations, never the org's, and nothing its text forges" \
  "docs/local.md#x${TAB}$tmodes/docs/local.md#x" "$(STANDARDS_DIR="$o" run citations --root "$tmodes")"
rm "$tmodes/REVIEW.md"
assert_eq "no criteria at all: citations exits 3 with no output, as review does" "3|" "$(code citations --root "$tmodes")|$(run citations --root "$tmodes")"

o="$TEST_TMPDIR/inventory-cite-org"
mkdir -p "$o/standards/review"
printf '# s\n' >"$o/standards/review/security.md"
printf -- '- Org rule, see `standards/review/security.md#secrets`.\n- Second org rule.\n' >"$o/REVIEW.md"
inv=$(target inventory-cite 'pr_open_state: ready\n')
g init -q "$inv"
printf -- '- Repo rule.\n' >"$inv/REVIEW.md"
assert_eq "rule inventory: only the criteria lines are counted, with no citation row and no path the reader resolved" \
  "Org rule, see \`standards/review/security.md#secrets\`.|Second org rule.|Repo rule." \
  "$(STANDARDS_DIR="$o" bash "$INVENTORY" --root "$inv" --rows 2>/dev/null | awk -F'\t' '$3 == "automated-review" { print $1 }' | paste -sd'|' -)"

c1=$(target c1-repo "standards_repository: x"$'\302\302\200\233'"1;31mRED/y"$'\n')
assert_eq "overlapping C1 bytes in a note are escaped left to right, never re-forming a control: the lone lead byte, the C1 pair and the lone byte after it" \
  'org-standards: standards_repository in docs/conventions/source-control.yaml is x\xc2\x80\x9b1;31mRED/y' "$(errs dir --root "$c1" | sed "s| in $c1 | |; s|, not .*||")"
u8=$(target utf8-repo "standards_repository: a"$'\377'"b"$'\355\240\200'"c—dé"$'\302\205'"f"$'\n')
assert_eq "invalid UTF-8 in a note is escaped byte by byte, while valid characters pass unchanged and a C1 character is escaped" \
  'org-standards: standards_repository in docs/conventions/source-control.yaml is a\xffb\xed\xa0\x80c—dé\x85f' "$(errs dir --root "$u8" | sed "s| in $u8 | |; s|, not .*||")"

publish_tree stranger/c1diff handbook_tree
C1A=$(head_of stranger/c1diff)
printf 'Prose \302\302\200\2331;31mRED\n' >>"$TEST_TMPDIR/work/stranger/c1diff/docs/standards/README.md"
push_main stranger/c1diff c1
pin stranger/c1diff "$C1A"
run subscriptions --root "$tp" >/dev/null
pin stranger/c1diff "$(head_of stranger/c1diff)"
c1d=$(errs subscriptions --root "$tp")
assert_eq "a ref change's index diff escapes overlapping C1 bytes left to right and leaves no control byte" "1|0" \
  "$(grep -cxF '+Prose \xc2\x80\x9b1;31mRED' <<<"$c1d")|$(LC_ALL=C grep -c $'[\001-\010\013-\037\177\200-\237]' <<<"$c1d")"

CTL=$'\033[31m\033]0;T\007\302\233'
SHOWN='\x1b[31m\x1b]0;T\x07\x9b'
ctl_org="$TEST_TMPDIR/ctl-org$CTL"
mkdir -p "$ctl_org/docs/standards"
printf '# Org\n' >"$ctl_org/REVIEW.md"
printf -- '---\nstandards-contract: 1.2.0\n---\n\377\n' >"$ctl_org/docs/standards/README.md"
row_org="$TEST_TMPDIR/ctl-rows"
mkdir -p "$row_org/docs/standards"
printf -- '---\nstandards-contract: 1.2.0\n---\n\n| Surface | Applies when | File |\n|---|---|---|\n| a%s | x | a.md |\n| b | x%s\377 | b.md |\n| c | x | c%s.md |\n' \
  "$CTL" "$CTL" "$CTL" >"$row_org/docs/standards/README.md"
ctl_root="$TEST_TMPDIR/ctl-root$CTL"
mkdir -p "$ctl_root/docs/standards"
printf -- '---\nstandards-contract: 1.3.0\ntrusted_owners:\n  - acme\n---\n\377\n' >"$ctl_root/docs/standards/README.md"
ctl_repo=$(target ctl-repo "standards_repository: o/r$CTL"$'\n')
ctl_opted=$(target ctl-opted "$OPTED")
pin stranger/guide "$GUIDE"
ctl_out=$(
  for c in dir index review citations; do
    LC_ALL=C.UTF-8 STANDARDS_DIR="$ctl_org" bash "$SCRIPT" "$c" --root "$tp" 2>&1
    echo "exit=$?"
  done
  for c in dir review; do
    LC_ALL=C.UTF-8 bash "$SCRIPT" "$c" --root "$ctl_repo" 2>&1
    echo "exit=$?"
  done
  for c in dir subscriptions; do
    LC_ALL=C.UTF-8 ORG_STANDARDS_CACHE="$TEST_TMPDIR/ctl-cache$CTL" bash "$SCRIPT" "$c" --root "$ctl_opted" 2>&1
    echo "exit=$?"
  done
  LC_ALL=C.UTF-8 STANDARDS_DIR="$row_org" bash "$SCRIPT" index --root "$tp" 2>&1 >"$TEST_TMPDIR/ctl-rows.out"
  cat "$TEST_TMPDIR/ctl-rows.out" "$(tail -n 1 "$TEST_TMPDIR/ctl-rows.out")"
  LC_ALL=C.UTF-8 bash "$SCRIPT" subscriptions --root "$ctl_root" 2>&1
)
assert_eq "control characters in STANDARDS_DIR, the cache path, standards_repository, the root and index rows reach neither stdout nor stderr raw" \
  "0|4|3|3|2|2|2|1|1|1|1|0" \
  "$(LC_ALL=C grep -c $'[\001-\010\013-\037\177\200-\237]' <<<"$ctl_out")|$(grep -cF "STANDARDS_DIR $TEST_TMPDIR/ctl-org$SHOWN holds a control character or invalid UTF-8; no org layer" <<<"$ctl_out")|$(grep -cx 'exit=4' <<<"$ctl_out")|$(grep -cx 'exit=3' <<<"$ctl_out")|$(grep -cF " is o/r$SHOWN, not " <<<"$ctl_out")|$(grep -cF "the cache directory $TEST_TMPDIR/ctl-cache$SHOWN holds a control character" <<<"$ctl_out")|$(grep -cx 'exit=2' <<<"$ctl_out")|$(grep -cF "Surface a$SHOWN is not an id" <<<"$ctl_out")|$(grep -cF "| b | x$SHOWN\\xff | " <<<"$ctl_out")|$(grep -cF "File c$SHOWN.md is not a relative forward-slash path" <<<"$ctl_out")|$(grep -cF "$TEST_TMPDIR/ctl-root$SHOWN/docs/standards/README.md:3: trusted_owners is read from the user-global index only" <<<"$ctl_out")|$(grep -c 'warning' <<<"$ctl_out")"

ctl_plain=$(target ctl-plain 'pr_open_state: ready\n')
printf '# Local\n' >"$ctl_plain/REVIEW.md"
user_index ''
ctl_free=$(
  for c in review citations subscriptions; do
    LC_ALL=C.UTF-8 ORG_STANDARDS_CACHE="$TEST_TMPDIR/ctl-cache$CTL" bash "$SCRIPT" "$c" --root "$ctl_plain" 2>&1
    echo "exit=$?"
  done
  env -u ORG_STANDARDS_CACHE LC_ALL=C.UTF-8 XDG_CACHE_HOME="$TEST_TMPDIR/ctl-xdg$CTL" bash "$SCRIPT" review --root "$ctl_plain" 2>&1
  echo "exit=$?"
)
assert_eq "a control character in the cache path stops no command that needs no cache: no org layer and no subscription read as usual" \
  "$(printf '# Local\nexit=0\nexit=0\nexit=0\n# Local\nexit=0')" "$ctl_free"

mkdir -p "$TEST_TMPDIR/partial"
for program in org-standards-index.awk org-standards-citations.awk org-standards-records.awk; do
  cp "$SCRIPT_DIR"/org-standards.sh "$SCRIPT_DIR"/org-standards-checkout.sh "$SCRIPT_DIR"/org-standards-*.awk "$TEST_TMPDIR/partial/"
  rm "$TEST_TMPDIR/partial/$program"
  rc=0
  out=$(bash "$TEST_TMPDIR/partial/org-standards.sh" review --root "$ctl_plain" 2>&1) || rc=$?
  assert_eq "a copy without $program stops before it prints any layer" \
    "2 org-standards: $program is missing beside $TEST_TMPDIR/partial/org-standards.sh" "$rc $out"
done
cp "$SCRIPT_DIR"/org-standards-*.awk "$TEST_TMPDIR/partial/"
assert_eq "a copy without the reader of the organization's name stops, with the fix" \
  "2|org-standards: reference/ecosystem-org-record.sh is missing in the plugin of $TEST_TMPDIR/partial/org-standards.sh. Fix: install the plugin again" \
  "$(SCRIPT="$TEST_TMPDIR/partial/org-standards.sh" code review --root "$ctl_plain")|$(SCRIPT="$TEST_TMPDIR/partial/org-standards.sh" errs review --root "$ctl_plain")"

finish
