#!/usr/bin/env bash
# test-scope: lib/suppression-scan.py lib/suppression_lex.py plugins/code-metrics/scripts/dispatch.sh plugins/code-metrics/scripts/resolve-config.py plugins/code-metrics/scripts/yaml_subset.py
# shellcheck disable=SC2016 # `$(...)` and backticks here are fixture text, never expanded
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit-suppressions.sh"
PY="${PYTHON:-python3}"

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
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain: [$3], actual: [$2]" ;;
  esac
}

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
export CODE_METRICS_HOME="$TMP/home"
export CODE_METRICS_REPORT_DIR="$TMP/reports"
mkdir -p "$REPO/docs/conventions" "$REPO/vendor" "$CODE_METRICS_HOME"
g() { git -C "$REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
g init -q -b main
printf '%s\n' 'a = 1  # noqa: E501' >"$REPO/old.py"
printf '%s\n' 'suppressions:' '  correctness_rules: [no-console]' >"$REPO/docs/conventions/code-metrics.yaml"
g add -A
g commit -q -m base
g switch -q -c topic
printf '%s\n' 'foo(); // eslint-disable-line no-console' >"$REPO/new.js"
printf '%s\n' 'x = 1  # noqa: E501 the URL is kept whole' >"$REPO/new.py"
printf '%s\n' '# shellcheck disable=SC2086' >"$REPO/\$(touch pwned).sh"
printf '%s\n' 'alert(1); // eslint-disable-line no-alert' >"$REPO/vendor/lib.js"
g add -A
g commit -q -m topic

doc_field() {
  "$PY" -c '
import json, sys
d = json.load(sys.stdin)
print(eval(sys.argv[1], {"d": d}))
' "$1"
}

out="$(cd "$REPO" && BASH_COMPAT=51 bash "$SCRIPT" --json)"
assert_eq "the change run exits 0" 0 "$?"
assert_eq "the change reports only added lines, outside scope.exclude" \
  '$(touch pwned).sh:1 new.js:1 new.py:1' \
  "$(printf '%s' "$out" | doc_field '" ".join("%s:%d" % (r["file"], r["line"]) for r in d["suppressions"])')"
assert_eq "the counts are one justified, two without a reason, one correctness rule" \
  '3 2 1' "$(printf '%s' "$out" | doc_field '"%d %d %d" % (d["counts"]["suppressions"], d["counts"]["unjustified"], d["counts"]["correctness"])')"
assert_eq "the correctness list and its layer come from the team file" \
  "['no-console'] team" "$(printf '%s' "$out" | doc_field '"%s %s" % (d["correctness_rules"]["rules"], d["correctness_rules"]["layer"])')"
assert_eq "the document names its skill and scope mode" \
  'audit-suppressions change' "$(printf '%s' "$out" | doc_field '"%s %s" % (d["skill"], d["scope"]["mode"])')"
if [[ -e "$REPO/pwned" ]]; then fail "a file name is never evaluated" "pwned exists"; else pass "a file name is never evaluated"; fi

out="$(cd "$REPO" && bash "$SCRIPT" --json --all)"
assert_eq "--all lists every suppression in the tree but the excluded one" \
  '$(touch pwned).sh:1 new.js:1 new.py:1 old.py:1' \
  "$(printf '%s' "$out" | doc_field '" ".join("%s:%d" % (r["file"], r["line"]) for r in d["suppressions"])')"

out="$(cd "$REPO" && bash "$SCRIPT" --json old.py)"
assert_eq "an explicit path is scanned whole" 'old.py:1' \
  "$(printf '%s' "$out" | doc_field '" ".join("%s:%d" % (r["file"], r["line"]) for r in d["suppressions"])')"

printf '%s\n' 'b = 1  # noqa: E501' >"$REPO/-dash.py"
out="$(cd "$REPO" && bash "$SCRIPT" --json -- -dash.py)"
assert_eq "a path after -- may start with a dash" '-dash.py:1' \
  "$(printf '%s' "$out" | doc_field '" ".join("%s:%d" % (r["file"], r["line"]) for r in d["suppressions"])')"
rm -- "$REPO/-dash.py"

out="$(cd "$REPO" && bash "$SCRIPT")"
assert_eq "the markdown run exits 0" 0 "$?"
assert_contains "the markdown states the counts" "$out" "3 suppressions, 2 without a reason"
assert_contains "the markdown names the correctness rule" "$out" '`no-console`'
assert_contains "the markdown lists the unjustified line" "$out" "| new.js | 1 | eslint | no-console | no |"
kept=("$CODE_METRICS_REPORT_DIR"/audit-suppressions-*.json)
if [[ -f "${kept[0]}" ]]; then pass "the markdown run keeps the document"; else fail "the markdown run keeps the document" "none in $CODE_METRICS_REPORT_DIR"; fi
assert_contains "the markdown names the kept document" "$out" "${kept[0]}"

printf '%s\n' 'suppressions:' '  correctness_rules: no-console' >"$REPO/docs/conventions/code-metrics.yaml"
out="$(cd "$REPO" && bash "$SCRIPT" --json 2>"$TMP/err")"
assert_eq "an invalid correctness list never stops the run" 0 "$?"
assert_eq "an invalid team value falls back to the bundled empty list" '[] bundled default' \
  "$(printf '%s' "$out" | doc_field '"%s %s" % (d["correctness_rules"]["rules"], d["correctness_rules"]["layer"])')"
assert_contains "the warning names the key" "$(cat "$TMP/err")" "suppressions.correctness_rules"

(cd "$REPO" && bash "$SCRIPT" does-not-exist.py >/dev/null 2>&1)
assert_eq "a missing explicit path exits 2" 2 "$?"
(cd "$REPO" && bash "$SCRIPT" --bogus >/dev/null 2>&1)
assert_eq "an unknown flag exits 2" 2 "$?"
grep -q 'audit-suppressions.sh \[--json | --findings' < <(bash "$SCRIPT" --help 2>&1)
assert_eq "--help prints usage" 0 "$?"
assert_contains "--help states both exit codes and their meaning" "$(bash "$SCRIPT" --help 2>&1)" \
  'Exit 0 report produced, 2 usage error or a scan that failed.'

assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "expected NOT to contain: [$3], actual: [$2]" ;;
    *) pass "$1" ;;
  esac
}
F="$TMP/frepo"
mkdir -p "$F/sub"
gf() { git -C "$F" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
gf init -q -b main
printf '%s\n' 'old = 1  # noqa' >"$F/old.py"
gf add -A
gf commit -q -m base
gf switch -q -c feat/Audit
printf '%s\n' 'foo(); // eslint-disable-line no-console' >"$F/a.js"
printf '%s\n' 'bar(); // eslint-disable-line' >"$F/b.js"
printf '%s\n' '// @ts-ignore' 'const n: number = "x";' >"$F/c.ts"
printf '%s\n' "[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]" 'param()' >"$F/d.ps1"
printf '%s\n' 'x = 1  # noqa  # kept as is | the shell example pipes it' >"$F/e.py"
printf '%s\n' 'y = 2  # noqa: E501 the URL is kept whole' >"$F/f.py"
printf '%s\n' '// @ts-expect-error the fixture type is wrong on purpose' 'const m: number = "y";' >"$F/g.ts"
printf '%s\n' 'z = 3  # type: ignore' >"$F/h.py"
printf '%s\n' 'w = 4  # type: ignore' >"$F/we|ird.py"
printf '%s\n' 'v = 5  # noqa' >"$F/sub/i.py"
gf add -A
gf commit -q -m topic

field() {
  "$PY" -c '
import re, sys
path, where, col = sys.argv[1], sys.argv[2], int(sys.argv[3])
for line in open(path, encoding="utf-8"):
    if not line.startswith("| ") or line.startswith("| Rank"):
        continue
    cells = [c.strip() for c in re.split(r"(?<!\\)\|", line.strip())[1:-1]]
    if cells[3] == where:
        print(cells[col - 1])
' "$1" "$2" "$3"
}

FDIR="$F/.work/reviews/feat-audit"
out="$(cd "$F" && bash "$SCRIPT" --findings </dev/null)"
assert_eq "--findings exits 0 with no input on stdin" 0 "$?"
files=("$FDIR"/*-suppressions.md)
assert_eq "--findings writes one file into the branch slug directory" 1 "${#files[@]}"
FILE="${files[0]}"
assert_contains "--findings prints the file it wrote" "$out" "Findings file: $FILE"
assert_contains "--findings still prints the markdown report" "$out" "# Suppressions: lines added since"
assert_eq "the memory root gets a .gitignore holding *" '*' "$(cat "$F/.work/.gitignore" 2>/dev/null)"
assert_eq "the frontmatter names the type and the exact branch" \
  'type: review-findings|branch: feat/Audit' "$(sed -n '2p;4p' "$FILE" | paste -sd'|' -)"
if grep -Eq '^date: [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' < <(sed -n 3p "$FILE"); then
  pass "date is an ISO-8601 UTC instant"
else fail "date is an ISO-8601 UTC instant" "$(sed -n 3p "$FILE")"; fi
assert_contains "the table header is the findings-file shape" "$(cat "$FILE")" \
  '| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |'
assert_eq "every unjustified added suppression is a row, justified ones are not, in file order" \
  'a.js:1 b.js:1 c.ts:1 d.ps1:1 e.py:1 h.py:1 sub/i.py:1 we\|ird.py:1' \
  "$("$PY" -c '
import re, sys
rows = [re.split(r"(?<!\\)\|", l.strip())[1:-1] for l in open(sys.argv[1], encoding="utf-8") if l.startswith("| ") and not l.startswith("| Rank")]
print(" ".join(c[3].strip() for c in rows))
' "$FILE")"
assert_eq "every row splits into exactly seven cells" '7' \
  "$("$PY" -c '
import re, sys
rows = [re.split(r"(?<!\\)\|", l.strip())[1:-1] for l in open(sys.argv[1], encoding="utf-8") if l.startswith("| ") and not l.startswith("| Rank")]
print(" ".join(sorted({str(len(c)) for c in rows})))
' "$FILE")"
assert_eq "tier and confidence are looked up, IMPORTANT and high on every row" 'IMPORTANT high code-metrics:audit-suppressions' \
  "$(for loc in a.js:1 e.py:1 'we\|ird.py:1'; do printf '%s %s %s\n' "$(field "$FILE" "$loc" 2)" "$(field "$FILE" "$loc" 3)" "$(field "$FILE" "$loc" 5)"; done | sort -u)"
assert_eq "a line with no reason leads with rule-no-reason and the fired values" \
  'code-metrics/audit-suppressions/rule-no-reason: eslint suppression of no-console, no reason on the line' \
  "$(field "$FILE" a.js:1 6)"
assert_eq "a reason with no rule id leads with rule-no-rule-id, its pipe escaped" \
  'code-metrics/audit-suppressions/rule-no-rule-id: noqa suppression naming no rule id, reason "kept as is \| the shell example pipes it"' \
  "$(field "$FILE" e.py:1 6)"

act="$(field "$FILE" a.js:1 7)"
assert_contains "eslint: the reason goes after --" "$act" 'write the reason after ` -- ` at the end of the directive'
assert_not_contains "eslint: no Justification argument offered" "$act" 'Justification'
assert_not_contains "eslint with a rule id: no rule id asked for" "$act" 'name the rule id'
act="$(field "$FILE" b.js:1 7)"
assert_contains "eslint with no rule id: the rule id is asked for" "$act" 'name the rule id it silences in the directive and write the reason after ` -- `'
act="$(field "$FILE" c.ts:1 7)"
assert_contains "typescript: the reason is text after the directive" "$act" 'write the reason as text after the directive on the same line'
assert_not_contains "typescript: no rule id asked for" "$act" 'rule id'
assert_not_contains "typescript: no -- slot offered" "$act" ' -- '
act="$(field "$FILE" d.ps1:1 7)"
assert_contains "powershell: the reason goes in Justification" "$act" 'in a `Justification` argument on the attribute'
assert_not_contains "powershell: no -- slot offered" "$act" ' -- '
act="$(field "$FILE" h.py:1 7)"
assert_contains "mypy: the reason is a comment after the directive" "$act" 'name the rule id it silences in the directive and write the reason in a comment after the directive on the same line'
assert_not_contains "mypy: no Justification argument offered" "$act" 'Justification'
assert_not_contains "mypy: no -- slot offered" "$act" ' -- '
act="$(field "$FILE" e.py:1 7)"
assert_contains "rule-no-rule-id: the rule id is asked for" "$act" 'Name the rule id the stated reason is about in the directive'
assert_not_contains "rule-no-rule-id: no reason asked for, the line has one" "$act" 'write the reason'
change_actions="$(for loc in a.js:1 b.js:1 c.ts:1 d.ps1:1 e.py:1 h.py:1; do field "$FILE" "$loc" 7; done)"

surfaces="$(sed -n '/^## Surfaces/,$p' "$FILE")"
assert_contains "Surfaces names the run and its coverage" "$surfaces" \
  'Ran: [code-metrics:audit-suppressions (lines added since'
assert_contains "Surfaces counts the suppressions examined" "$surfaces" '10 files in scope, 10 suppressions examined)].'
assert_contains "a reason on the line declines rule-no-reason, counted" "$surfaces" \
  'Declined candidates: code-metrics/audit-suppressions/rule-no-reason count=3 reason=reason-on-line'
assert_contains "a rule id on the line declines rule-no-rule-id, counted" "$surfaces" \
  'Declined candidates: code-metrics/audit-suppressions/rule-no-rule-id count=1 reason=rule-id-on-line'
assert_contains "a TypeScript directive with a reason declines rule-no-rule-id, counted" "$surfaces" \
  'Declined candidates: code-metrics/audit-suppressions/rule-no-rule-id count=1 reason=tool-names-no-rule'

out="$(cd "$F" && bash "$SCRIPT" --findings --all </dev/null)"
assert_eq "--findings --all exits 0" 0 "$?"
files=("$FDIR"/*-suppressions*.md)
assert_eq "a second run writes a second file, never overwriting the first" 2 "${#files[@]}"
FILE2="${out##*Findings file: }"
assert_contains "--all also reports the old file's line" "$(field "$FILE2" old.py:1 6)" 'rule-no-reason: noqa suppression naming no rule id'
assert_eq "--all offers each remedy as the change scope does" "$change_actions" \
  "$(for loc in a.js:1 b.js:1 c.ts:1 d.ps1:1 e.py:1 h.py:1; do field "$FILE2" "$loc" 7; done)"

out="$(cd "$F/sub" && bash "$SCRIPT" --findings --memory-dir mem i.py </dev/null)"
FILE3="${out##*Findings file: }"
assert_contains "--memory-dir names the memory root under the repository" "$FILE3" "$F/mem/reviews/feat-audit/"
assert_eq "a run from a subdirectory still writes repo-relative locations" 'sub/i.py:1' \
  "$(field "$FILE3" sub/i.py:1 4)"

before="$(find "$F/.work" -name '*.md' | wc -l)"
(cd "$F" && bash "$SCRIPT" >/dev/null)
assert_eq "bare invocation writes no findings file" "$before" "$(find "$F/.work" -name '*.md' | wc -l)"
(cd "$F" && bash "$SCRIPT" --findings --json >/dev/null 2>&1)
assert_eq "--findings with --json is a usage error" 2 "$?"

L="$TMP/longrepo"
mkdir -p "$L"
for i in $(seq 1 25); do printf 'x = 1  # noqa: E501 -- long url %s\n' "$i"; done >"$L/a.py"
printf 'y = 1  # noqa\ny = 2  # noqa\ny = 3  # noqa\n' >"$L/b.py"
git -C "$L" init -q -b main
git -C "$L" add -A
out="$(cd "$L" && bash "$SCRIPT" --unattended --all </dev/null)"
assert_eq "the table lists every row without a reason and the next 20" "3 20" \
  "$(grep -c '^| b.py |' <<<"$out") $(grep -c '^| a.py |' <<<"$out")"
assert_contains "the rows left out are counted" "$out" "5 more rows, each with a reason, are in the document."
assert_contains "an unkept document names --json" "$out" "Re-run with --json for every row."

S="$TMP/srepo"
mkdir -p "$S"
gs() { git -C "$S" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
gs init -q -b main
printf '%s\n' 'x = 1 # rubocop:disable Style/Foo' >"$S/k.rb"
printf '%s\n' '#pragma warning disable CS0168' 'class K {}' >"$S/l.cs"
printf '%s\n' '[SuppressMessage("Usage", "CA2200")]' 'class M {}' >"$S/m.cs"
printf '%s\n' 'A long line. <!-- markdownlint-disable-line MD013 -->' >"$S/n.md"
printf '%s\n' 'package o' 'func f() { g() //nolint' '}' >"$S/o.go"
printf '%s\n' '/* istanbul ignore next */' >"$S/p.js"
printf '%s\n' '// biome-ignore lint/style/noVar' >"$S/q.js"
printf '%s\n' '-- stylua: ignore' >"$S/r.lua"
printf '%s\n' 'x = 1  # spellchecker:disable-line' >"$S/s.py"
printf '%s\n' 'a: b # yamllint disable-line' >"$S/t.yml"
printf '%s\n' 'x := y // #nosec G204' >"$S/u.go"
printf '%s\n' '# mypy: ignore-errors' '# The stubs are not published.' '# mypy: ignore-errors' >"$S/v.py"
printf '%s\n' '# shellcheck disable=all # split on purpose' >"$S/w.sh"
printf '%s\n' '# shellcheck disable=SC2086,all' >"$S/x.sh"
printf '%s\n' '# shellcheck disable=SC2086,SC1090-SC1099 # split on purpose' >"$S/y.sh"
printf '%s\n' '<!-- markdownlint-configure-file { "MD013": false } -->' >"$S/z.md"
printf '%s\n' 'cat <<EOF' 'token=x # gitleaks:''allow' 'EOF' >"$S/za.sh"
gs add -A
gs commit -q -m slots
out="$(cd "$S" && bash "$SCRIPT" --findings --all </dev/null)"
SFILE="${out##*Findings file: }"
act="$(field "$SFILE" k.rb:1 7)"
assert_contains "rubocop: the reason goes after --" "$act" 'write the reason after ` -- ` at the end of the directive'
assert_not_contains "rubocop with a rule id: no rule id asked for" "$act" 'name the rule id'
act="$(field "$SFILE" l.cs:1 7)"
assert_contains "csharp pragma: the reason is a // comment after it" "$act" 'write the reason in a `//` comment after the pragma on the same line'
assert_not_contains "csharp pragma: no Justification argument offered" "$act" 'Justification'
act="$(field "$SFILE" m.cs:1 7)"
assert_contains "csharp attribute: the reason goes in Justification" "$act" 'write the reason in the `Justification` argument of the attribute'
assert_not_contains "csharp attribute: no pragma comment offered" "$act" 'pragma'
act="$(field "$SFILE" n.md:1 7)"
assert_contains "markdownlint: the reason is a second comment" "$act" 'write the reason in a second `<!-- -->` comment on the same line'
assert_not_contains "markdownlint: no -- slot offered" "$act" ' -- '
act="$(field "$SFILE" o.go:2 7)"
assert_contains "nolint with no rule id: rule id and a trailing comment asked for" "$act" \
  'name the rule id it silences in the directive and write the reason in a comment after the directive on the same line'
assert_not_contains "nolint: no Justification argument offered" "$act" 'Justification'
act="$(field "$SFILE" p.js:1 7)"
assert_contains "coverage exclusion: the reason is text after the directive" "$act" 'write the reason as text after the directive on the same line'
assert_not_contains "coverage exclusion: no rule id asked for" "$act" 'rule id'

above='in a comment on the line directly above, because the tool reads the whole comment as the directive'
act="$(field "$SFILE" q.js:1 7)"
assert_contains "biome: the reason goes after a colon" "$act" 'write the reason after `: ` at the end of the directive'
assert_not_contains "biome: no -- slot offered" "$act" ' -- '
assert_not_contains "biome: no line above offered" "$act" 'directly above'
act="$(field "$SFILE" u.go:1 7)"
assert_contains "gosec: the reason goes after --" "$act" 'write the reason after ` -- ` at the end of the directive'
assert_not_contains "gosec: no colon slot offered" "$act" '`: `'
assert_not_contains "gosec: no line above offered" "$act" 'directly above'
for loc in r.lua:1 s.py:1 t.yml:1 v.py:1; do
  act="$(field "$SFILE" "$loc" 7)"
  assert_contains "$loc: the tool reads the whole comment, so the reason goes above it" "$act" "write the reason $above"
  assert_not_contains "$loc: no place on the same line offered" "$act" 'same line'
  assert_not_contains "$loc: no place in the directive offered" "$act" 'end of the directive'
done
act="$(field "$SFILE" z.md:1 7)"
assert_contains "markdownlint-configure-file: the reason goes above it" "$act" 'write the reason in a comment on the line directly above;'
assert_not_contains "markdownlint-configure-file: no second comment offered" "$act" 'same line'
assert_not_contains "typos: no rule id asked for" "$(field "$SFILE" s.py:1 7)" 'rule id'
for loc in v.py:1 v.py:3; do
  assert_contains "$loc: mypy's form that names a code is offered" "$(field "$SFILE" "$loc" 7)" 'use `# mypy: disable-error-code="<code>"`'
done
assert_contains "a wildcard with a reason is reported by name" "$(field "$SFILE" w.sh:1 6)" \
  'rule-no-rule-id: shellcheck suppression of the wildcard `all`, reason "split on purpose"'
assert_contains "a wildcard beside a rule id is named with it" "$(field "$SFILE" x.sh:1 6)" \
  'rule-no-reason: shellcheck suppression of SC2086, the wildcard `all`, no reason on the line'
assert_contains "a wildcard with no reason: its replacement and the reason are asked for" "$(field "$SFILE" x.sh:1 7)" \
  'replace the wildcard `all` with the rule ids you mean to silence and write the reason in a comment after the directive on the same line'
assert_contains "a code range with a reason: its replacement is asked for" "$(field "$SFILE" y.sh:1 7)" \
  'Replace the wildcard `SC1090-SC1099` with the rule ids the stated reason is about'
assert_contains "the report table shows the wildcard" "$out" '| y.sh | 1 | shellcheck | SC2086, SC1090-SC1099 | no |'
assert_eq "a candidate carries the wildcard beside the rule ids" "['SC2086'] ['all'] False" \
  "$(cd "$S" && bash "$SCRIPT" --unattended --json --all | doc_field '" ".join("%s %s %s" % (c["metrics"]["rules"], c["metrics"]["wildcards"], c["metrics"]["justified"]) for c in d["candidates"] if c["locations"][0]["path"] == "x.sh")')"

printf '%s\n' '// biome-ignore lint/style/noVar: generated' >"$S/q.js"
printf '%s\n' '-- Generated.' '-- stylua: ignore' >"$S/r.lua"
printf '%s\n' '# A name.' 'x = 1  # spellchecker:disable-line' >"$S/s.py"
printf '%s\n' '# A long URL.' 'a: b # yamllint disable-line rule:line-length' >"$S/t.yml"
printf '%s\n' 'x := y // #nosec G204 -- constant' >"$S/u.go"
printf '%s\n' '# The stubs are not published.' '# mypy: disable-error-code="import"' >"$S/v.py"
printf '%s\n' '# shellcheck disable=SC2086 # split on purpose' >"$S/w.sh"
printf '%s\n' '# shellcheck disable=SC2086,SC2046 # split on purpose' >"$S/x.sh"
printf '%s\n' '# shellcheck disable=SC2086 # split on purpose' >"$S/y.sh"
printf '%s\n' '<!-- The tables are generated. -->' '<!-- markdownlint-configure-file { "MD013": false } -->' >"$S/z.md"
printf '%s\n' 'cat <<EOF' "token=x # gitleaks:""allow the fixture's key is fake" 'EOF' >"$S/za.sh"
fixed="$(cd "$S" && bash "$SCRIPT" --json --all)"
assert_eq "following each Action clears its row" \
  "q.js:True r.lua:True s.py:True t.yml:True u.go:True v.py:True w.sh:True x.sh:True y.sh:True z.md:True za.sh:True" \
  "$(printf '%s' "$fixed" | doc_field '" ".join("%s:%s" % (r["file"], r["justified"]) for r in d["suppressions"] if r["file"][0] >= "q")')"

gf checkout -q --detach
err="$(cd "$F" && bash "$SCRIPT" --findings 2>&1 >/dev/null)"
assert_eq "with no current branch --findings exits 2" 2 "$?"
assert_contains "with no current branch it says no file was written" "$err" "no findings file written"
assert_eq "with no current branch no file is written" "$before" "$(find "$F/.work" -name '*.md' | wc -l)"

printf '{not json\n' >"$TMP/bad-config.json"
err="$(cd "$REPO" && bash "$SCRIPT" --config "$TMP/bad-config.json" 2>&1 >/dev/null)"
assert_eq "an unreadable configuration exits 2" 2 "$?"
assert_contains "an unreadable configuration is named" "$err" "cannot read the configuration $TMP/bad-config.json"
assert_eq "an unreadable configuration is not blamed on the merge-base" "" "$(grep -o 'merge-base' <<<"$err")"

P="$TMP/planted"
git clone -q "$REPO" "$P"
printf 'open(%s, "w").write("ran")\n' "'$TMP/planted-ran'" >"$P/json.py"
(cd "$P" && bash "$SCRIPT" --json --all >/dev/null 2>&1)
assert_eq "a json.py planted in the cwd is not imported" "absent" "$([[ -e "$TMP/planted-ran" ]] && echo present || echo absent)"

X="$TMP/excluded"
mkdir -p "$X/docs/conventions" "$X/src/api/generated" "$X/vendor" "$X/gen" "$X/web"
gx() { git -C "$X" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
gx init -q -b main
EXCLUDES=('vendor/' '**/generated/**' '*/out.py')
{
  printf '%s\n' 'scope:' '  exclude:'
  printf "    - '%s'\n" "${EXCLUDES[@]}"
} >"$X/docs/conventions/code-metrics.yaml"
printf '%s\n' "${EXCLUDES[@]}" >"$TMP/excludes"
printf '%s\n' 'x = 1  # noqa: E501 the URL is kept whole' 'y = 2  # noqa' >"$X/src/app.py"
printf '%s\n' 'foo(); // eslint-disable-line no-console' >"$X/web/main.js"
printf '%s\n' 'x = 1  # noqa: E501' >"$X/vendor/lib.py"
printf '%s\n' 'x = 1  # noqa' >"$X/src/api/generated/models.py"
printf '%s\n' 'x = 1  # noqa: F401' >"$X/gen/out.py"
gx add -A
gx commit -q -m fixture
report="$(cd "$X" && bash "$SCRIPT" --json --all)"
assert_eq "the report over the excluded fixture exits 0" 0 "$?"
assert_eq "the report counts only the files outside scope.exclude" "suppressions=3
unjustified=2" "$(printf '%s' "$report" | doc_field '"suppressions=%d\nunjustified=%d" % (d["counts"]["suppressions"], d["counts"]["unjustified"])')"
frozen="$(cd "$X" && "$PY" "$SCRIPT_DIR/suppression-scan.py" --count --exclude-from "$TMP/excludes")"
assert_eq "--count given scope.exclude equals the report's counts" "suppressions=3
unjustified=2" "$frozen"

N="$TMP/unread"
mkdir -p "$N/src"
gn() { git -C "$N" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
gn init -q -b main
printf '%s\n' 'x = 0' >"$N/base.py"
gn add -A
gn commit -q -m base
gn switch -q -c topic
printf '%s\n' 'fn main() {}' >"$N/src/lib.rs"
printf '%s\n' 'plain notes' >"$N/notes.txt"
printf '\x89PNG\r\n\x1a\n\x00\x00' >"$N/logo.png"
printf '%s\n' 'y = 1  # noqa: E501 the URL is kept whole' >"$N/app.py"
gn add -A
gn commit -q -m topic
out="$(cd "$N" && bash "$SCRIPT" --json)"
assert_eq "the document lists the files the scanner has no kind for" "notes.txt src/lib.rs" \
  "$(printf '%s' "$out" | doc_field '" ".join(d["unread"])')"
out="$(cd "$N" && bash "$SCRIPT")"
assert_contains "the markdown names each file it did not read" "$out" \
  'Not read (the scanner has no file kind for them): 2 files: `notes.txt`, `src/lib.rs`'
assert_not_contains "the markdown does not name the binary file" "$out" "logo.png"
out="$(cd "$N" && bash "$SCRIPT" --findings </dev/null)"
NFILE="${out##*Findings file: }"
assert_contains "the findings file counts the files not examined" "$(sed -n '/^## Surfaces/,$p' "$NFILE")" \
  'Not examined: 2 files the scanner has no file kind for.'
out="$(cd "$REPO" && bash "$SCRIPT")"
assert_not_contains "a change whose files all have a kind draws no not-read line" "$out" "Not read"

HREPO="$TMP/handoff-repo"
mkdir -p "$HREPO/.github"
ghr() { git -C "$HREPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
ghr init -q -b main
printf '%s\n' \
  'jobs:' \
  '  ci:' \
  '    steps:' \
  '      - uses: actions/checkout@v4 # zizmor: ignore[artipacked]' \
  '      - uses: actions/checkout@v4 # zizmor: ignore[unpinned-uses] # pinned in template' \
  >"$HREPO/.github/ci.yml"
printf '%s\n' \
  'disable=SC2086' \
  '# intentional split' \
  'disable=SC2046' \
  >"$HREPO/.shellcheckrc"
ghr add -A
ghr commit -q -m init

handoff_out="$TMP/handoff.json"
(cd "$TMP" && bash "$SCRIPT" --repo "$HREPO" --all --include-configs --json --unattended >"$handoff_out")
rc=$?
assert_eq "--repo --all --include-configs --json --unattended exits 0" "0" "$rc"
assert_eq "unattended leaves target repo clean" "" "$(git -C "$HREPO" status --porcelain)"
assert_eq "candidate-handoff/v1 schema_version is set" "candidate-handoff/v1" \
  "$("$PY" -c 'import json, sys; print(json.load(open(sys.argv[1]))["schema_version"])' "$handoff_out")"
assert_eq "candidate-handoff/v1 carries both inline and config unjustified candidates" \
  "config-exclusion,unjustified-suppression" \
  "$("$PY" -c 'import json, sys; print(",".join(sorted({c["dimension"] for c in json.load(open(sys.argv[1]))["candidates"]})))' "$handoff_out")"

ROOT_TOP="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
SCHEMA_PATH="$ROOT_TOP/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
if command -v check-jsonschema >/dev/null 2>&1 && [[ -f "$SCHEMA_PATH" ]]; then
  if check-jsonschema --schemafile "$SCHEMA_PATH" "$handoff_out" >/dev/null 2>&1; then
    pass "audit-suppressions --json --unattended validates against candidate-handoff.schema.json"
  else
    fail "audit-suppressions --json --unattended validates against candidate-handoff.schema.json" \
      "$(check-jsonschema --schemafile "$SCHEMA_PATH" "$handoff_out" 2>&1)"
  fi
fi

mkdir "$TMP/no-python"
printf '#!/usr/bin/env bash\nexit 1\n' | tee "$TMP/no-python/python3" "$TMP/no-python/python" >"$TMP/no-python/py"
chmod +x "$TMP/no-python"/*
no_python="$(PATH="$TMP/no-python:$PATH" bash "$SCRIPT" --repo "$HREPO" --all 2>&1 >/dev/null)"
assert_eq "no Python exits 2" "2" "$?"
assert_contains "no Python says what to install" "$no_python" \
  "Python 3.9+ (3.12+ on Windows) not found (tried python3, python, py -3): install it from https://www.python.org/downloads/ and run again"

compat_json="$(cd "$TMP" && bash "$SCRIPT" --repo "$HREPO" --all --include-configs --json)"
assert_eq "--json --include-configs keeps code-metrics/suppressions/v1 schema" "code-metrics/suppressions/v1" \
  "$(printf '%s' "$compat_json" | doc_field 'd["schema"]')"
assert_eq "--json --include-configs includes config_exclusions count" "2" \
  "$(printf '%s' "$compat_json" | doc_field 'd["counts"]["config_exclusions"]')"

(cd "$HREPO" && bash "$SCRIPT" --unattended --findings >/dev/null 2>&1)
assert_eq "--findings with --unattended exits 2" "2" "$?"

TREPO="$TMP/topic-only-repo"
mkdir -p "$TREPO"
gt() { git -C "$TREPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
gt init -q -b topic
printf '%s\n' 'x = 1  # noqa' >"$TREPO/app.py"
printf '%s\n' 'disable=SC2086' >"$TREPO/.shellcheckrc"
gt add -A
gt commit -q -m topic-only

topic_cfg_out="$TMP/topic-cfg-handoff.json"
(cd "$TMP" && bash "$SCRIPT" --repo "$TREPO" --include-configs --json --unattended >"$topic_cfg_out")
rc=$?
assert_eq "topic-only change mode with --include-configs --json --unattended exits 0" "0" "$rc"
assert_eq "topic-only change mode with --include-configs emits partial status, no-merge-base gap, and config candidate" \
  "candidate-handoff/v1|partial|no-merge-base:inline-suppressions|config-exclusion:.shellcheckrc:1" \
  "$("$PY" -c '
import json, sys
d = json.load(open(sys.argv[1]))
gaps = ",".join("%s:%s" % (g["code"], g["surface"]) for g in d["gaps"])
cands = ",".join("%s:%s:%d" % (c["dimension"], c["locations"][0]["path"], c["locations"][0]["line"]) for c in d["candidates"])
print("%s|%s|%s|%s" % (d["schema_version"], d["status"], gaps, cands))
' "$topic_cfg_out")"

topic_gap_out="$TMP/topic-gap-handoff.json"
(cd "$TMP" && bash "$SCRIPT" --repo "$TREPO" --json --unattended >"$topic_gap_out")
rc=$?
assert_eq "topic-only change mode without --include-configs exits 0 with gap envelope" "0" "$rc"
assert_eq "topic-only change mode without --include-configs emits gap status with empty candidates" \
  "candidate-handoff/v1|gap|no-merge-base:inline-suppressions|0" \
  "$("$PY" -c '
import json, sys
d = json.load(open(sys.argv[1]))
gaps = ",".join("%s:%s" % (g["code"], g["surface"]) for g in d["gaps"])
print("%s|%s|%s|%d" % (d["schema_version"], d["status"], gaps, len(d["candidates"])))
' "$topic_gap_out")"

TCLEAN="$TMP/topic-only-clean-configs"
mkdir -p "$TCLEAN"
gtc() { git -C "$TCLEAN" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
gtc init -q -b topic
printf '%s\n' 'x = 1  # noqa' >"$TCLEAN/app.py"
printf '%s\n' '# intentional word splitting' 'disable=SC2086' >"$TCLEAN/.shellcheckrc"
gtc add -A
gtc commit -q -m topic-clean-configs

topic_clean_cfg_out="$TMP/topic-clean-cfg-handoff.json"
(cd "$TMP" && bash "$SCRIPT" --repo "$TCLEAN" --include-configs --json --unattended >"$topic_clean_cfg_out")
rc=$?
assert_eq "topic-only change mode with --include-configs and 0 unjustified config exclusions exits 0" "0" "$rc"
assert_eq "topic-only change mode with --include-configs and 0 unjustified config exclusions emits partial status" \
  "candidate-handoff/v1|partial|no-merge-base:inline-suppressions|0" \
  "$("$PY" -c '
import json, sys
d = json.load(open(sys.argv[1]))
gaps = ",".join("%s:%s" % (g["code"], g["surface"]) for g in d["gaps"])
print("%s|%s|%s|%d" % (d["schema_version"], d["status"], gaps, len(d["candidates"])))
' "$topic_clean_cfg_out")"

if command -v check-jsonschema >/dev/null 2>&1 && [[ -f "$SCHEMA_PATH" ]]; then
  if check-jsonschema --schemafile "$SCHEMA_PATH" "$topic_cfg_out" >/dev/null 2>&1 &&
    check-jsonschema --schemafile "$SCHEMA_PATH" "$topic_gap_out" >/dev/null 2>&1 &&
    check-jsonschema --schemafile "$SCHEMA_PATH" "$topic_clean_cfg_out" >/dev/null 2>&1; then
    pass "topic-only gap and partial envelopes validate against candidate-handoff.schema.json"
  else
    fail "topic-only gap and partial envelopes validate against candidate-handoff.schema.json" \
      "$(check-jsonschema --schemafile "$SCHEMA_PATH" "$topic_cfg_out" "$topic_gap_out" "$topic_clean_cfg_out" 2>&1)"
  fi
fi

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
