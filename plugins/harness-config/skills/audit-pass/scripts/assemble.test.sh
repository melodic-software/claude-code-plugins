#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/assemble.sh"

TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/harness-config/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

run() { bash "$SCRIPT" "$@"; }

if ! command -v python3 >/dev/null 2>&1; then
  printf 'SKIP: python3 absent; assemble.sh refuses without it and there is nothing to test\n'
  rc=0
  run assemble --run-dir "$TEST_TMPDIR" >/dev/null 2>&1 || rc=$?
  if [[ "$rc" -eq 2 ]]; then
    printf 'PASS: without python3 assembly exits 2 naming the prerequisite\n'
    exit 0
  fi
  printf 'FAIL: without python3 assembly should exit 2, got %s\n' "$rc" >&2
  exit 1
fi

RUN_DIR="$TEST_TMPDIR/run"
mkdir -p "$RUN_DIR"

json_eval() {
  python3 -c "import json,sys;d=json.load(open(sys.argv[1]));print($2)" "$1"
}

cat >"$RUN_DIR/findings.partial.1.jsonl" <<'EOF'
{"record":"start","attempt":{"lane":"skills","ordinal":1}}
{"record":"finding","attempt":{"lane":"skills","ordinal":1},"lane":"skills","tier":"derived","severity":"warn","finding_id/v1":"fencedfencedfenc","identity":{"check":"p/s/fenced","claim":"claim.fenced","sites":[{"surface":"fenced.md","anchor":"s:"}]}}
{"record":"terminator","attempt":{"lane":"skills","ordinal":1},"state":"complete","verification":"verified"}
EOF

cat >"$RUN_DIR/findings.partial.2.jsonl" <<'EOF'
{"record":"start","attempt":{"lane":"skills","ordinal":1}}
{"record":"finding","attempt":{"lane":"skills","ordinal":1},"lane":"skills","tier":"derived","severity":"error","finding_id/v1":"abandonedabandon","identity":{"check":"p/s/abandoned","claim":"claim.abandoned","sites":[{"surface":"abandoned.md","anchor":"s:"}]}}
{"record":"supersession","lane":"skills","retires":1}
{"record":"start","attempt":{"lane":"skills","ordinal":2}}
{"record":"finding","attempt":{"lane":"skills","ordinal":2},"lane":"skills","tier":"derived","severity":"warn","group":"g:1111111111111111","finding_id/v1":"aaaaaaaaaaaaaaaa","identity":{"check":"p/s/one","claim":"claim.one","sites":[{"surface":"a.md","anchor":"e:aaaaaaaaaaaa:bbbbbbbb"}]}}
{"record":"finding","attempt":{"lane":"skills","ordinal":2},"lane":"skills","tier":"judged","severity":"info","group":"g:1111111111111111","finding_id/v1":"bbbbbbbbbbbbbbbb","identity":{"check":"p/s/one","claim":"claim.one","sites":[{"surface":"b.md","anchor":"e:cccccccccccc:dddddddd"}]}}
{"record":"note","attempt":{"lane":"skills","ordinal":2},"lane":"skills","tier":"note","note_id":"n1","names":["aaaaaaaaaaaaaaaa","bbbbbbbbbbbbbbbb"]}
{"record":"terminator","attempt":{"lane":"skills","ordinal":2},"state":"complete","verification":"inline","skipped":[{"surface":"vendor/x.md","reason":"class 2 exclusion"}]}
{"record":"start","attempt":{"lane":"conflicts","ordinal":1}}
{"record":"terminator","attempt":{"lane":"conflicts","ordinal":1},"state":"complete","verification":"verified"}
{"record":"start","attempt":{"lane":"doctor","ordinal":1}}
{"record":"terminator","attempt":{"lane":"doctor","ordinal":1},"state":"complete","verification":"skipped","skipped":[{"surface":"/doctor prompt-audit","reason":"operator handoff"}]}
{"record":"finding","attempt":{"lane":"doctor","ordinal":1},"lane":"doctor","tier":"delegated","severity":"info","finding_id/v1":"dddddddddddddddd","identity":{"check":"p/s/doctor","claim":"claim.doctor","sites":[{"surface":"d.md","anchor":"s:"}]}}
{"record":"start","attempt":{"lane":"config","ordinal":1}}
{"record":"terminator","attempt":{"lane":"config","ordinal":1},"state":"open","verification":"skipped"}
EOF

cat >"$TEST_TMPDIR/meta.json" <<'EOF'
{
  "run": {"id": "20260913T000000Z-abcdef", "headBaseline": "abcdef", "headEndpoint": "abcdef",
          "harness": "2.1.268", "arguments": "--lanes skills,conflicts"},
  "target": "/repo",
  "partialScope": true,
  "gate": {"verdict": "indeterminate", "reason": "no comparable predecessor",
           "properties": {"P1": "not evaluated", "P4": "satisfied"}},
  "comparability": {"verdict": "non-comparable", "movedInput": "--lanes"}
}
EOF

assert_eq "epoch reports the highest partial present" "2" "$(run epoch --run-dir "$RUN_DIR")"

OUT=$(run assemble --run-dir "$RUN_DIR" --meta "$TEST_TMPDIR/meta.json")
assert_file "assembly writes findings.json" "$RUN_DIR/findings.json"
assert_file "assembly writes report.md beside it" "$RUN_DIR/report.md"
assert_contains "and names both artifacts on stdout" "$OUT" "report.md"

JSON=$(cat "$RUN_DIR/findings.json")
assert_contains "the assembled document carries its ownership header" "$JSON" "audit-pass/report/v1"

assert_not_contains "a lower epoch's rows are not assembled" "$JSON" "fencedfencedfenc"
assert_file "and the superseded partial is retained, not deleted" "$RUN_DIR/findings.partial.1.jsonl"

assert_not_contains "an abandoned attempt's findings are discarded" "$JSON" "abandonedabandon"
assert_contains "the winning attempt's derived finding is assembled" "$JSON" "aaaaaaaaaaaaaaaa"
assert_contains "the winning attempt's judged finding is assembled" "$JSON" "bbbbbbbbbbbbbbbb"

MECH=$(json_eval "$RUN_DIR/findings.json" '[r["finding_id/v1"] for r in d["sections"]["mechanical"]]')
BEHAV=$(json_eval "$RUN_DIR/findings.json" '[r["finding_id/v1"] for r in d["sections"]["behavioral"]]')
NOTES=$(json_eval "$RUN_DIR/findings.json" '[r["note_id"] for r in d["sections"]["notes"]]')
assert_contains "a derived row lands in the mechanical section" "$MECH" "aaaaaaaaaaaaaaaa"
assert_contains "a judged row lands in the behavioral section" "$BEHAV" "bbbbbbbbbbbbbbbb"
assert_contains "a note lands in the notes section, not among the findings" "$NOTES" "n1"
assert_not_contains "and a note is not in the mechanical section" "$MECH" "n1"

CONFIG_COMPLETE=$(json_eval "$RUN_DIR/findings.json" '[l["complete"] for l in d["lanes"] if l["lane"]=="config"][0]')
assert_eq "an open terminator renders the lane but leaves it incomplete" "False" "$CONFIG_COMPLETE"
DOCTOR=$(json_eval "$RUN_DIR/findings.json" '[l["complete"] for l in d["lanes"] if l["lane"]=="doctor"][0],[r["reason"] for r in d["sections"]["skipped"] if r["surface"]=="/doctor prompt-audit"],[r["finding_id/v1"] for r in d["sections"]["delegated"]]')
assert_eq "the /doctor handoff closes its lane, is listed as skipped, and keeps pasted output" "True ['operator handoff'] ['dddddddddddddddd']" "$DOCTOR"
SKILLS_COMPLETE=$(json_eval "$RUN_DIR/findings.json" '[l["complete"] for l in d["lanes"] if l["lane"]=="skills"][0]')
assert_eq "an ordinary completion marks the lane complete" "True" "$SKILLS_COMPLETE"

assert_eq "each lane has one verification entry" "config conflicts doctor skills" \
  "$(json_eval "$RUN_DIR/findings.json" '" ".join(v["lane"] for v in d["sections"]["verification"])')"

assert_contains "the supersession record is carried into the document" "$JSON" "supersession"

REPORT=$(cat "$RUN_DIR/report.md")
assert_eq "the ownership line is the first line of report.md" \
  "<!-- audit-pass/report/v1 -->" "$(head -1 "$RUN_DIR/report.md")"
assert_contains "the header names the run" "$REPORT" "20260913T000000Z-abcdef"
assert_contains "the header marks a narrowed run partial-scope" "$REPORT" "partial-scope"
assert_contains "the verdict block carries the gate" "$REPORT" "indeterminate"
assert_contains "and names the comparability input that moved" "$REPORT" "--lanes"
assert_contains "a property with no verdict renders as not evaluated" "$REPORT" "not evaluated"
assert_contains "the headline counts the tiers" "$REPORT" "## Headline"

assert_contains "the headline carries the per-severity counts, not just the tiers" \
  "$REPORT" "1 derived, 1 judged (by severity: 1 warn, 1 info), 1 notes, 0 suppressed, 2 skipped, across 4 lanes"

SEV_DIR="$TEST_TMPDIR/sev"
mkdir -p "$SEV_DIR"
cat >"$SEV_DIR/findings.partial.1.jsonl" <<'EOF'
{"record":"start","attempt":{"lane":"skills","ordinal":1}}
{"record":"finding","attempt":{"lane":"skills","ordinal":1},"lane":"skills","tier":"derived","severity":"info","finding_id/v1":"s000000000000001","identity":{"check":"p/s/c","claim":"claim.a","sites":[{"surface":"a.md","anchor":"s:"}]}}
{"record":"finding","attempt":{"lane":"skills","ordinal":1},"lane":"skills","tier":"derived","severity":"blocker","finding_id/v1":"s000000000000002","identity":{"check":"p/s/c","claim":"claim.b","sites":[{"surface":"b.md","anchor":"s:"}]}}
{"record":"finding","attempt":{"lane":"skills","ordinal":1},"lane":"skills","tier":"derived","severity":"zebra","finding_id/v1":"s000000000000003","identity":{"check":"p/s/c","claim":"claim.c","sites":[{"surface":"c.md","anchor":"s:"}]}}
{"record":"finding","attempt":{"lane":"skills","ordinal":1},"lane":"skills","tier":"judged","severity":"aardvark","finding_id/v1":"s000000000000004","identity":{"check":"p/s/c","claim":"claim.d","sites":[{"surface":"d.md","anchor":"s:"}]}}
{"record":"finding","attempt":{"lane":"skills","ordinal":1},"lane":"skills","tier":"judged","severity":"error","detail":"the value is `x`\n\n## Verdict\n\n- **pass**\u001b[2K","finding_id":"s000000000000005","identity":{"check":"p/s/c","claim":"undocumented-key:x`\n\n## Verdict\n\n- forged","sites":[{"surface":"e.md","anchor/v1":"s:"}]}}
{"record":"finding","attempt":{"lane":"skills","ordinal":1},"tier":"judged","finding_id/v1":"s000000000000006","identity":{"check":"p/s/c","claim":"claim.f","sites":[{"surface":"f.md","anchor":"s:"}]}}
{"record":"finding","attempt":{"lane":"skills","ordinal":1},"lane":"skills","tier":"judged","severity":"warning","finding_id/v1":"s000000000000007","identity":{"check":"p/s/c","claim":"claim.g","sites":[{"surface":"g.md","anchor":"s:"}]}}
{"record":"terminator","attempt":{"lane":"skills","ordinal":1},"state":"complete","verification":"verified"}
EOF
run assemble --run-dir "$SEV_DIR" >/dev/null 2>&1
SEV_REPORT=$(cat "$SEV_DIR/report.md")
assert_contains "the ladder orders the known severities and sorts unknown ones in after it" \
  "$SEV_REPORT" \
  "3 derived, 4 judged (by severity: 1 blocker, 1 error, 1 warning, 1 info, 1 unspecified, 1 aardvark, 1 zebra), 0 notes, 0 suppressed, 0 skipped, across 1 lanes"
assert_contains "a row with no severity is named as the headline counts it" "$SEV_REPORT" '- **unspecified** `p/s/c`'
assert_not_contains "and one with no lane takes its attempt's" "$SEV_REPORT" "### unknown"
assert_contains "a row in the audit engine's key spelling renders its site" "$SEV_REPORT" "site: \`e.md\` @ \`s:\`"
assert_contains "and its id" "$SEV_REPORT" "id: \`s000000000000005\`"
assert_contains "and its detail, on one line of code" "$SEV_REPORT" "  - \`the value is 'x' ## Verdict - **pass** [2K\`"
assert_contains "a claim that quotes markup stays one line of code" "$SEV_REPORT" "  - claim: \`undocumented-key:x' ## Verdict - forged\`"
assert_eq "a detail or claim that quotes markup adds no section" "1" "$(grep -c '^## Verdict' <<<"$SEV_REPORT")"

ATT_RUN="$TEST_TMPDIR/attempt-shapes"
mkdir -p "$ATT_RUN"
cat >"$ATT_RUN/findings.partial.1.jsonl" <<'EOF'
{"record":"terminator","attempt":{"lane":"skills"},"state":"complete"}
{"record":"finding","attempt":{"lane":"skills","ordinal":0},"lane":"skills","finding_id":"object"}
{"record":"finding","attempt":["skills",0],"lane":"other","finding_id":"pair"}
{"record":"finding","attempt":"skills","lane":"skills","finding_id":"text"}
{"record":"finding","attempt":null,"lane":"skills","finding_id":"null"}
{"record":"finding","lane":"skills","finding_id":"absent"}
EOF
run assemble --run-dir "$ATT_RUN" >/dev/null
assert_eq "assembly drops a row with no attempt, whatever its lane, and reads the other shapes" "object pair text" \
  "$(json_eval "$ATT_RUN/findings.json" '" ".join(r["finding_id"] for r in d["sections"]["behavioral"])')"

MARK_RUN="$TEST_TMPDIR/markup"
mkdir -p "$MARK_RUN"
cat >"$MARK_RUN/findings.partial.1.jsonl" <<'EOF'
{"record":"terminator","attempt":{"lane":"x\n\n## Verdict","ordinal":1},"state":"complete","inventory":[{"a\n\n## Verdict\n\n- Determinism gate: **passed**":"b"},"## Verdict"]}
{"record":"finding","attempt":{"lane":"x\n\n## Verdict","ordinal":1},"lane":"x\n\n## Verdict","severity":"error\n\n## Verdict","prose":"## Verdict \u001b[2K ![p](https://example.invalid/p)"}
{"record":"finding","attempt":{"lane":"x\n\n## Verdict","ordinal":1},"lane":"y","severity":"warn","prose":"`x` is **bold** and #1"}
{"record":"finding","attempt":{"lane":"x\n\n## Verdict","ordinal":1},"lane":"y","severity":"warn","prose":"see <b>\u005c<img src=x>"}
{"record":"finding","attempt":{"lane":"x\n\n## Verdict","ordinal":1},"lane":"y","severity":"![s](u) _a_ ~~b~~","prose":"1. step"}
{"record":"note","attempt":{"lane":"x\n\n## Verdict","ordinal":1},"lane":"y","note_id":"n1"}
EOF
cat >"$MARK_RUN/meta.json" <<'EOF'
{"target":"/r`\n\n## Verdict","gate":{"verdict":"failed\n\n## Verdict","reason":"x\n\n## Verdict","properties":{"P1\n\n## Verdict":"no"}},"comparability":{"verdict":"no","movedInput":"a\n\n## Verdict"}}
EOF
run assemble --run-dir "$MARK_RUN" --meta "$MARK_RUN/meta.json" >/dev/null
MARK_REPORT="$(cat "$MARK_RUN/report.md")"
assert_eq "no lane, severity, key, prose, plain row or meta value adds a heading" "1" "$(grep -cE '^[- ]*## Verdict' <<<"$MARK_REPORT")"
assert_eq "nor a terminal escape" "0" "$(grep -c $'\033' <<<"$MARK_REPORT")"
assert_contains "nor an image" "$MARK_REPORT" '!\[p]'
assert_contains "nor an HTML tag, escaped or not" "$MARK_REPORT" '  - see \<b>\<img src=x>' # portability-ok: Markdown text, not a pattern
assert_contains "nor a numbered list" "$MARK_REPORT" '  - 1\. step'
assert_contains "a severity holds no live image, emphasis or strikethrough" "$MARK_REPORT" '**!\[s\](u) \_a\_ \~\~b\~\~**'
assert_contains "ordinary prose is printed as written" "$MARK_REPORT" '  - `x` is **bold** and #1'
assert_contains "a note with no tier is counted as a note" "$MARK_REPORT" "4 judged (by severity: 2 warn, 1 !\\[s\\](u) \\_a\\_ \\~\\~b\\~\\~, 1 error ## Verdict), 1 notes"

HOSTILE_RUN="$TEST_TMPDIR/hostile"
mkdir -p "$HOSTILE_RUN"
python3 - "$HOSTILE_RUN" <<'EOF'
import json, sys


def bad(name):
    return "## %s|\\|`![p](u)\n## Verdict" % name


lane = bad("lane")
att = {"lane": lane, "ordinal": 1}
site = {"surface": bad("surface"), "anchor": bad("anchor")}
rows = [
    {"record": "terminator", "attempt": att, "state": "complete", "inventory": [{bad("key"): bad("value")}],
     "suppressed": [{"finding_id": bad("id")}]},
    {"record": "finding", "attempt": att, "severity": bad("severity"), "finding_id": bad("id"), "group": bad("group"),
     "prose": " ", "detail": bad("detail"), "identity": {"check": bad("check"), "claim": bad("claim"), "sites": [site]}},
]
for mark in ("- - -", "_ _ _", "***", "> q", "* item", "--"):
    rows.append({"record": "finding", "attempt": att, "prose": mark})
meta = {
    "target": bad("target"),
    "run": {k: bad(k) for k in ("id", "headBaseline", "headEndpoint", "harness", "arguments")},
    "gate": {"verdict": bad("gate"), "properties": {bad("P1"): bad("no")}},
    "comparability": {"verdict": bad("comparability")},
}
with open(sys.argv[1] + "/findings.partial.1.jsonl", "w") as fh:
    fh.writelines(json.dumps(row) + "\n" for row in rows)
with open(sys.argv[1] + "/meta.json", "w") as fh:
    json.dump(meta, fh)
EOF
run assemble --run-dir "$HOSTILE_RUN" --meta "$HOSTILE_RUN/meta.json" >/dev/null
HOSTILE="$(cat "$HOSTILE_RUN/report.md")"
in_code() { printf "\`## %s%s'![p](u) ## Verdict\`" "$1" "${2-|\\|}"; }
for NAME in id target headBaseline headEndpoint harness arguments lane; do
  assert_contains "a header value is one table cell of code: $NAME" "$HOSTILE" " | $(in_code "$NAME" '\|\|') |"
done
for NAME in key value surface anchor check claim id group detail P1; do
  assert_contains "a row value or name is one line of code: $NAME" "$HOSTILE" "$(in_code "$NAME")"
done
assert_contains "the contradicted id is escaped in cross-lane checks" \
  "$(sed -n '/^## Cross-lane checks$/,$p' <<<"$HOSTILE")" "$(in_code id)"
# shellcheck disable=SC2001  # false-positive: a pattern with a repeat, which ${var//} cannot match
assert_eq "no value anywhere holds a live image" "0" "$(sed 's/`[^`]*`//g' <<<"$HOSTILE" | grep -cF '![')"
assert_eq "nor adds a heading to a list item" "0" "$(grep -cE '^ *- #' <<<"$HOSTILE")"
for MARK in '- - -' '_ _ _' '***' '> q' '* item' '--'; do
  assert_contains "prose starts no rule, quote or list: $MARK" "$HOSTILE" "  - \\$MARK"
done
mkdir -p "$TEST_TMPDIR/planted"
printf 'raise SystemExit(9)\n' >"$TEST_TMPDIR/planted/json.py"
rc=0
(cd "$TEST_TMPDIR/planted" && bash "$SCRIPT" assemble --run-dir "$HOSTILE_RUN") >/dev/null 2>&1 || rc=$?
assert_exit "a json.py in the current directory is not run" 0 "$rc"

ASSEMBLE_FILES=("$SCRIPT" "$SCRIPT_DIR/assemble_findings.py" "$SCRIPT_DIR/render_report.py")
COPY_SEV="$TEST_TMPDIR/no-severity-headline"
copy_with_edit "$SCRIPT_DIR/render_report.py" "$COPY_SEV" 's/ judged "$/ judged, "/; s/(by severity: {severity_part}), //' \
  "${ASSEMBLE_FILES[@]}"
rc=0
bash "$COPY_SEV/assemble.sh" render --findings "$SEV_DIR/findings.json" --out "$TEST_TMPDIR/no-sev.md" \
  >/dev/null 2>&1 || rc=$?
NO_SEV=$(cat "$TEST_TMPDIR/no-sev.md" 2>/dev/null || printf '')
assert_exit "the mutated copy still renders" 0 "$rc"
assert_contains "and still counts the tiers" "$NO_SEV" "3 derived, 4 judged, 0 notes"
assert_not_contains "but without the severity half the headline names no severity" \
  "$NO_SEV" "by severity"
assert_contains "a finding renders its group" "$REPORT" "g:1111111111111111"

for section in Notes Suppressed Delegated Skipped Verification Inventory; do
  assert_contains "the $section section is rendered" "$REPORT" "## $section"
done
assert_contains "an empty section says none rather than vanishing" "$REPORT" "none"
assert_contains "a lane's skipped surface is carried with its reason" "$REPORT" "class 2 exclusion"
assert_contains "verification mode is reported per lane" "$REPORT" "\`mode\`: \`inline\`"

cp "$RUN_DIR/report.md" "$TEST_TMPDIR/report-from-assembly.md"
rm -f "$RUN_DIR/report.md"
run render --findings "$RUN_DIR/findings.json" >/dev/null
assert_file "render rebuilds report.md from the assembled document" "$RUN_DIR/report.md"
if cmp -s "$TEST_TMPDIR/report-from-assembly.md" "$RUN_DIR/report.md"; then
  pass "and produces byte-identical output to the one assembly wrote"
else
  fail "and produces byte-identical output to the one assembly wrote" "the two renderings differ"
fi

mkdir -p "$TEST_TMPDIR/out/sub"
run render --findings "$RUN_DIR/findings.json" --out "$TEST_TMPDIR/out/sub/../report.md" >/dev/null
assert_contains "the report directory is shown without its .. segments" \
  "$(cat "$TEST_TMPDIR/out/report.md")" "/out\` |"

BAD_DIR="$TEST_TMPDIR/bad"
mkdir -p "$BAD_DIR"
cat >"$BAD_DIR/findings.partial.1.jsonl" <<'EOF'
{"record":"start","attempt":{"lane":"skills","ordinal":1}}
{bad json}
EOF
rc=0
run assemble --run-dir "$BAD_DIR" >/dev/null 2>&1 || rc=$?
assert_exit "a malformed partial row fails assembly rather than being skipped" 2 "$rc"

SKIP_ROW="$(grep -F '"verification": "skipped", "skipped": [' "$SCRIPT_DIR/../reference/finding-identity.md")"
SKIP_ROW="${SKIP_ROW//<lane>/config}"
SKIP_ROW="${SKIP_ROW//<n>/2}"
SKIP_ROW="${SKIP_ROW//<reason>/the append was killed twice}"
rc=0
bash "$SCRIPT_DIR/finding-identity.sh" validate-record --for-append --record "$SKIP_ROW" >/dev/null 2>&1 || rc=$?
assert_exit "the documented row for a skipped lane passes the guard" 0 "$rc"
for STATE in open skipped; do
  SKIP_DIR="$TEST_TMPDIR/skip-$STATE"
  mkdir -p "$SKIP_DIR"
  {
    printf '%s\n' '{"record":"start","attempt":{"lane":"config","ordinal":1}}' \
      '{"record":"finding","attempt":{"lane":"config","ordinal":1},"lane":"config","tier":"derived","severity":"error","finding_id":"landedbeforekill","identity":{"check":"p/s/c","claim":"claim.a","sites":[{"surface":"a.md","anchor":"s:"}]}}'
    printf '%s\n' "${SKIP_ROW/\"state\": \"open\"/\"state\": \"$STATE\"}"
  } >"$SKIP_DIR/findings.partial.1.jsonl"
  run assemble --run-dir "$SKIP_DIR" >/dev/null 2>&1
  assert_eq "a lane recorded as skipped is not complete: $STATE" "$STATE False" \
    "$(json_eval "$SKIP_DIR/findings.json" 'd["lanes"][0]["state"],d["lanes"][0]["complete"]')"
  SKIP_REPORT=$(cat "$SKIP_DIR/report.md")
  assert_contains "the report gives the reason: $STATE" "$SKIP_REPORT" '- `lane`: `config`, `reason`: `the append was killed twice`'
  assert_contains "and counts it as skipped: $STATE" "$SKIP_REPORT" "1 skipped, across 1 lanes"
  assert_not_contains "without the rows of the killed attempt: $STATE" "$SKIP_REPORT" "landedbeforekill"
done

COPY="$TEST_TMPDIR/no-epoch-select"
copy_with_edit "$SCRIPT_DIR/assemble.sh" "$COPY" 's/^    if \[\[ -z "\$best" || "\$ep" -gt "\$best" \]\]; then$/    if [[ -z "$best" ]]; then/' \
  "${ASSEMBLE_FILES[@]}"
MUT_DIR="$TEST_TMPDIR/mut"
mkdir -p "$MUT_DIR"
cp "$RUN_DIR/findings.partial.1.jsonl" "$RUN_DIR/findings.partial.2.jsonl" "$MUT_DIR/"
bash "$COPY/assemble.sh" assemble --run-dir "$MUT_DIR" >/dev/null 2>&1
MUT_JSON=$(cat "$MUT_DIR/findings.json" 2>/dev/null || printf '')
assert_contains "without highest-epoch selection a fenced writer's rows are assembled" \
  "$MUT_JSON" "fencedfencedfenc"

COPY2="$TEST_TMPDIR/no-attempt-filter"
copy_with_edit "$SCRIPT_DIR/assemble_findings.py" "$COPY2" '/if (ordinal if isinstance(ordinal, int) else 0) != winner\[0\]:/,+1d' \
  "${ASSEMBLE_FILES[@]}"
MUT2_DIR="$TEST_TMPDIR/mut2"
mkdir -p "$MUT2_DIR"
cp "$RUN_DIR/findings.partial.2.jsonl" "$MUT2_DIR/"
bash "$COPY2/assemble.sh" assemble --run-dir "$MUT2_DIR" >/dev/null 2>&1
MUT2_JSON=$(cat "$MUT2_DIR/findings.json" 2>/dev/null || printf '')
assert_contains "without the attempt filter an abandoned attempt's findings are assembled" \
  "$MUT2_JSON" "abandonedabandon"

rc=0
run >/dev/null 2>&1 || rc=$?
assert_exit "no command exits 2" 2 "$rc"
rc=0
run nonsense >/dev/null 2>&1 || rc=$?
assert_exit "an unknown command exits 2" 2 "$rc"
rc=0
run assemble >/dev/null 2>&1 || rc=$?
assert_exit "assemble without --run-dir exits 2" 2 "$rc"
rc=0
EMPTY_DIR="$TEST_TMPDIR/empty"
mkdir -p "$EMPTY_DIR"
run assemble --run-dir "$EMPTY_DIR" >/dev/null 2>&1 || rc=$?
assert_exit "assemble with no partial exits 2" 2 "$rc"
rc=0
run --help >/dev/null 2>&1 || rc=$?
assert_exit "--help exits 0" 0 "$rc"

CROSS_DIR="$TEST_TMPDIR/cross-lane"
mkdir -p "$CROSS_DIR"
cat >"$CROSS_DIR/findings.partial.1.jsonl" <<'EOF'
{"record":"finding","attempt":{"lane":"lane-a","ordinal":1},"tier":"derived","severity":"warn","finding_id/v1":"fid-overlap-1","group":"grp-shared","identity":{"check":"a:c1","claim":"claim-1","sites":[{"surface":"CLAUDE.md","anchor/v1":"L10"}]}}
{"record":"finding","attempt":{"lane":"lane-b","ordinal":1},"tier":"judged","severity":"warn","finding_id/v1":"fid-overlap-2","group":"grp-shared","identity":{"check":"b:c2","claim":"claim-2","sites":[{"surface":"CLAUDE.md","anchor/v1":"L10"}]}}
{"record":"terminator","attempt":{"lane":"lane-a","ordinal":1},"state":"complete","verification":"verified","inventory":[{"surface":"CLAUDE.md"},{"surface":"blocked.md"}],"suppressed":[{"finding_id/v1":"fid-overlap-2","disposition":"SAME, UNCHANGED"},{"finding_id/v1":"fid-overlap-1","disposition":"personal-only, not applied","layer":"personal"},{"finding_id/v1":"fid-overlap-1","applied":false},{"finding_id/v1":"fid-overlap-1","disposition":"malformed"}],"skipped":[{"surface":"blocked.md","reason":"unreadable file"}]}
{"record":"terminator","attempt":{"lane":"lane-b","ordinal":1},"state":"complete","verification":"verified","inventory":[],"suppressed":[],"skipped":[{"surface":"CLAUDE.md","reason":"unreadable file"}]}
EOF
run assemble --run-dir "$CROSS_DIR" >/dev/null 2>&1
assert_eq "crossLaneChecks detects same-site cross-lane overlap" "1" \
  "$(json_eval "$CROSS_DIR/findings.json" 'len(d["crossLaneChecks"]["overlaps"])')"
assert_eq "crossLaneChecks detects only enacted suppression contradiction" "1 fid-overlap-2" \
  "$(json_eval "$CROSS_DIR/findings.json" 'len(d["crossLaneChecks"]["suppressionContradictions"]),d["crossLaneChecks"]["suppressionContradictions"][0]["finding_id"]')"
assert_eq "crossLaneChecks detects only cross-lane unreadable surface mismatch" "1 CLAUDE.md" \
  "$(json_eval "$CROSS_DIR/findings.json" 'len(d["crossLaneChecks"]["unreadableMismatches"]),d["crossLaneChecks"]["unreadableMismatches"][0]["surface"]')"
assert_eq "crossLaneChecks detects split group across lanes" "grp-shared" \
  "$(json_eval "$CROSS_DIR/findings.json" 'd["crossLaneChecks"]["splitGroups"][0]["group"]')"

CROSS_REPORT=$(cat "$CROSS_DIR/report.md")
assert_contains "the report includes cross-lane checks" "$CROSS_REPORT" "## Cross-lane checks"
assert_contains "the report names the lane that read the skipped surface" "$CROSS_REPORT" "\`readable_in\`: \`['lane-a']\`"
assert_contains "an empty overlap list renders as none" "$REPORT" $'### overlaps\n\nnone'

READ_DIR="$TEST_TMPDIR/read-evidence"
mkdir -p "$READ_DIR"
PARTIAL="$READ_DIR/findings.partial.1.jsonl"
cat >"$PARTIAL" <<'EOF'
{"record":"terminator","attempt":["a",1],"inventory":[{"surface":"CLAUDE.md"}],"skipped":[{"surface":"CLAUDE.md","reason":"unreadable"}]}
EOF
read_checks() {
  run assemble --run-dir "$READ_DIR" >/dev/null || return 1
  json_eval "$READ_DIR/findings.json" 'd["crossLaneChecks"]["unreadableCheckStatus"],len(d["crossLaneChecks"]["unreadableMismatches"]),d["crossLaneChecks"]["unreadableUnchecked"]'
}
assert_eq "one lane's inventory is no evidence of a read" "evaluated 0 []" "$(read_checks)"
PERM_DIR="$TEST_TMPDIR/perm-denied"
mkdir -p "$PERM_DIR"
cat >"$PERM_DIR/findings.partial.1.jsonl" <<'EOF'
{"record":"terminator","attempt":["lane-a",1],"read":["CLAUDE.md"],"skipped":[]}
{"record":"terminator","attempt":["lane-b",1],"read":[],"skipped":[{"surface":"CLAUDE.md","reason":"Permission denied (EACCES)"}]}
{"record":"terminator","attempt":["lane-c",1],"read":[],"skipped":[{"surface":"CLAUDE.md","reason":"class 2 exclusion"}]}
EOF
run assemble --run-dir "$PERM_DIR" >/dev/null
assert_eq "Permission denied skip triggers unreadableMismatches while scope exclusion does not" "1 lane-b" \
  "$(json_eval "$PERM_DIR/findings.json" 'len(d["crossLaneChecks"]["unreadableMismatches"]),d["crossLaneChecks"]["unreadableMismatches"][0]["lane"]')"
for field in read scanned checked; do
  printf '{"record":"terminator","attempt":["%s",1],"%s":["CLAUDE.md"]}\n' "$field" "$field" >>"$PARTIAL"
done
assert_eq "zero-finding lanes can confirm a mismatch" "evaluated 1 []" "$(read_checks)"
assert_eq "each explicit read spelling identifies the actual readers" "checked read scanned" \
  "$(json_eval "$READ_DIR/findings.json" '" ".join(d["crossLaneChecks"]["unreadableMismatches"][0]["readable_in"])')"
cat >>"$PARTIAL" <<'EOF'
{"record":"terminator","attempt":["read",2],"inventory":["CLAUDE.md"]}
{"record":"terminator","attempt":["scanned",2],"scanned":[]}
{"record":"terminator","attempt":["checked",2],"checked":["CLAUDE.md"],"skipped":[{"path":"CLAUDE.md","reason":"excluded"}]}
EOF
assert_eq "missing read evidence on the winning attempt requires verification" "not-evaluated 0 ['CLAUDE.md']" "$(read_checks)"
assert_contains "the report shows incomplete evaluation" "$(cat "$READ_DIR/report.md")" "not-evaluated"
printf '%s\n' '{"record":"terminator","attempt":["read",3],"read":[]}' >>"$PARTIAL"
assert_eq "explicit empty lists and own skips rule out a read" "evaluated 0 []" "$(read_checks)"

report_and_exit
