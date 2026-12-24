#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EMIT="$SCRIPT_DIR/emit-findings.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed (the script reads a JSON sidecar)" >&2
  exit 0
fi
if ! command -v git >/dev/null 2>&1; then
  echo "SKIP: git not installed (branch and relativization need it)" >&2
  exit 0
fi

# shellcheck source=plugins/attribution/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
SKIPPED=0

skip() {
  SKIPPED=$((SKIPPED + 1))
  printf 'SKIP (host: %s): %s\n' "$2" "$1"
}
assert_match() {
  if [[ "$2" =~ $3 ]]; then pass "$1"; else fail "$1" "matches: $3" "$2"; fi
}
assert_fails() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    fail "$label" "non-zero exit" "exit 0"
  else
    pass "$label"
  fi
}

REPO="$TEST_TMPDIR/repo"
mkdir -p "$REPO/docs"
printf '%s\n' '# Doc' >"$REPO/docs/page.md"
git -C "$REPO" init -q
git -C "$REPO" config user.email "test@example.com"
git -C "$REPO" config user.name "Test"
git -C "$REPO" add -A
git -C "$REPO" commit -qm "fixture"
git -C "$REPO" checkout -qb feature/attribution-relay

REPORTS="$TEST_TMPDIR/reports"
OUTDIR="$TEST_TMPDIR/out"
mkdir -p "$REPORTS" "$OUTDIR"

write_report() {
  printf '%s\n' "$2" >"$REPORTS/$1"
}

write_report full.json '{
  "counts": {"files": 1347},
  "findings": [
    {
      "id": "f-0001",
      "rule": "attribution/audit/rule-verbatim-copy",
      "file": "docs/page.md",
      "span": {"start_line": 44, "end_line": 51},
      "class": "verbatim",
      "tier": "fingerprint-confirmed",
      "source": {"url": "https://code.claude.com/docs/skills.md", "fetched": "2026-08-27",
                 "identity": {"checked": true}},
      "fingerprint": {"containment": 0.42, "longest_span_words": 27}
    },
    {
      "rule": "attribution/audit/rule-stamp-expired",
      "file": "docs/page.md",
      "line": 12,
      "stamp_date": "2025-01-01",
      "window_days": 180,
      "days_over": 424
    },
    {
      "rule": "attribution/audit/rule-trigger-less-stamp",
      "file": "docs/page.md",
      "line": 20,
      "stamp_date": "2026-05-05"
    },
    {
      "rule": "attribution/audit/rule-verbatim-copy",
      "file": "docs/page.md",
      "span": {"start_line": 70, "end_line": 72},
      "class": "paraphrase",
      "tier": "llm-suspected"
    },
    {
      "rule": "attribution/audit/rule-verbatim-copy",
      "file": "docs/page.md",
      "span": {"start_line": 80, "end_line": 82},
      "tier": "source-fetched-similar"
    }
  ]
}'

write_report empty.json '{"counts": {"files": 10}, "findings": []}'
write_report notdetector.json '{"summary": "nothing to do here"}'
write_report garbage.json 'this is not json at all'
write_report unparsed.json '{"findings": [{"file": "docs/page.md", "line": 3, "note": "no rule id"}]}'

run() { (cd "$REPO" && bash "$EMIT" "$@"); }
emit_case() {
  CASE_OUT="$OUTDIR/$1.md"
  run --report "$REPORTS/$1.json" --out "$CASE_OUT" >/dev/null 2>&1
  CASE_EXIT=$?
  BODY="$(cat "$CASE_OUT" 2>/dev/null)"
  ROWS="$(grep -c '^| [0-9]' "$CASE_OUT" 2>/dev/null)"
}

OUT="$(bash "$EMIT" --help 2>&1)"
assert_exit "--help exits 0" "$?" "0"
assert_contains "--help names the script" "$OUT" "emit-findings.sh"

run --report "$REPORTS/full.json" >/dev/null 2>&1
assert_exit "a missing --out exits 2" "$?" "2"

run --out "$OUTDIR/x.md" >/dev/null 2>&1
assert_exit "a missing --report exits 2" "$?" "2"

run --report "$REPORTS/absent.json" --out "$OUTDIR/x.md" >/dev/null 2>&1
assert_exit "a nonexistent report exits 2" "$?" "2"

run --report "$REPORTS/notdetector.json" --out "$OUTDIR/x.md" >/dev/null 2>&1
assert_exit "a report with no findings key exits 3" "$?" "3"

run --report "$REPORTS/garbage.json" --out "$OUTDIR/x.md" >/dev/null 2>&1
assert_exit "an unparsable report exits 3" "$?" "3"

run --nope --report "$REPORTS/full.json" --out "$OUTDIR/x.md" >/dev/null 2>&1
assert_exit "an unknown argument exits 2" "$?" "2"

TARGET="$OUTDIR/20260828T120000Z-attribution.md"
run --report "$REPORTS/full.json" --out "$TARGET" >/dev/null 2>&1
assert_exit "a clean run exits 0" "$?" "0"

assert_file "the file is written" "$TARGET"
BODY="$(cat "$TARGET")"

assert_contains "frontmatter declares the consumed type" "$BODY" "type: review-findings"
assert_contains "frontmatter carries the branch" "$BODY" "branch: feature/attribution-relay"
assert_match "date is a full ISO-8601 instant with an explicit Z" \
  "$BODY" 'date: [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z'
assert_contains "the Findings section is present" "$BODY" "## Findings"
assert_contains "the table header is the contract's columns" "$BODY" \
  "| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |"

ROWS="$(grep -c '^| [0-9]' "$TARGET")"
assert_eq "only the three relay-eligible findings become rows" "$ROWS" "3"
assert_contains "the fingerprint-confirmed copy is a row" "$BODY" "rule-verbatim-copy"
assert_contains "the expired stamp is a row" "$BODY" "rule-stamp-expired"
assert_contains "the trigger-less stamp is a row" "$BODY" "rule-trigger-less-stamp"
assert_not_contains "an llm-suspected verdict never reaches the relay" "$BODY" "llm-suspected"
assert_not_contains "a source-fetched-similar verdict never reaches the relay" "$BODY" "source-fetched-similar"
assert_contains "withheld judgment findings are counted, not dropped" "$BODY" "2 judgment"

NF_SEARCHED='["https://code.claude.com/docs/llms.txt","site search: nf-surface.example"]'

write_report notfound-absent.json '{
  "counts": {"files": 3},
  "findings": [
    {
      "rule": "attribution/audit/rule-verbatim-copy",
      "file": "docs/page.md",
      "span": {"start_line": 90, "end_line": 93},
      "tier": "not-found"
    }
  ]
}'

write_report notfound-empty.json '{
  "counts": {"files": 3},
  "findings": [
    {
      "rule": "attribution/audit/rule-verbatim-copy",
      "file": "docs/page.md",
      "span": {"start_line": 90, "end_line": 93},
      "tier": "not-found",
      "searched": []
    }
  ]
}'

write_report notfound-listed.json "{
  \"counts\": {\"files\": 3},
  \"findings\": [
    {
      \"rule\": \"attribution/audit/rule-verbatim-copy\",
      \"file\": \"docs/page.md\",
      \"span\": {\"start_line\": 90, \"end_line\": 93},
      \"tier\": \"not-found\",
      \"searched\": $NF_SEARCHED
    }
  ]
}"

emit_case notfound-absent
assert_exit "a not-found finding with no searched array exits 3" "$CASE_EXIT" "3"
assert_no_file "the refused sidecar writes nothing" "$CASE_OUT"

emit_case notfound-empty
assert_exit "a not-found finding with an empty searched array exits 3" "$CASE_EXIT" "3"
assert_no_file "the empty-listing sidecar writes nothing" "$CASE_OUT"

emit_case notfound-listed
assert_exit "a not-found finding naming its surfaces is accepted" "$CASE_EXIT" "0"
assert_file "the accepted sidecar still writes the file" "$CASE_OUT"
assert_eq "an accepted not-found finding still emits no relay row" \
  "$ROWS" "0"
assert_not_contains "the not-found tier name never reaches the relay" "$BODY" "not-found"
assert_not_contains "the searched array never reaches the relay" "$BODY" "searched"
assert_not_contains "a searched surface never reaches the relay" "$BODY" \
  "nf-surface.example"
assert_contains "the withheld not-found finding is counted" "$BODY" "1 judgment"

run --report "$REPORTS/full.json" --out "$OUTDIR/nf-unrelated.md" >/dev/null 2>&1
assert_exit "a sidecar with no not-found finding is unaffected" "$?" "0"

COPY_ROW="$(grep 'rule-verbatim-copy' "$TARGET" | head -1)"
assert_contains "Tier is looked up from the crosswalk" "$COPY_ROW" "| IMPORTANT |"
assert_contains "Confidence is high for a deterministic rule that fired" "$COPY_ROW" "| high |"
assert_contains "Location is repo-relative file:line" "$COPY_ROW" "docs/page.md:44"
assert_contains "the Finding cell leads with the qualified rule id" "$COPY_ROW" \
  "| attribution/audit/rule-verbatim-copy:"
assert_contains "the Finding cell carries the fired values" "$COPY_ROW" "27"
assert_contains "the copy row names its source" "$COPY_ROW" "https://code.claude.com/docs/skills.md"
assert_contains "the Action names the producer-owned remediation" "$COPY_ROW" "attribution:audit fix"

STAMP_ROW="$(grep 'rule-stamp-expired' "$TARGET" | head -1)"
assert_contains "the stamp row carries its fired values" "$STAMP_ROW" "424"
assert_contains "the stamp row names its window" "$STAMP_ROW" "180"
assert_contains "the stamp row is not auto-applicable" "$STAMP_ROW" "re-deriv"

assert_eq "ranks run 1..N in order" \
  "$(grep -o '^| [0-9]* |' "$TARGET" | tr -dc '0-9' | tr -d '\n')" "123"

write_report pipes.json '{
  "findings": [
    {
      "rule": "attribution/audit/rule-verbatim-copy",
      "file": "docs/page.md",
      "span": {"start_line": 5, "end_line": 6},
      "tier": "fingerprint-confirmed",
      "source": {"url": "https://example.com/a"},
      "fingerprint": {"containment": 0.5, "longest_span_words": 20},
      "excerpt": "a | b and an already \\| escaped pipe\nplus a newline"
    }
  ]
}'
emit_case pipes
PIPE_ROW="$(grep 'rule-verbatim-copy' "$CASE_OUT" | head -1)"
assert_eq "the escaped row still has exactly the contract's columns" \
  "$(printf '%s' "$PIPE_ROW" | sed 's/\\|//g' | tr -cd '|' | wc -c | tr -d ' ')" "8"
assert_contains "a bare pipe is escaped" "$PIPE_ROW" '\|'
assert_not_contains "an already-escaped pipe is not double-escaped" "$PIPE_ROW" '\\|'
assert_contains "a newline inside a cell is replaced" "$PIPE_ROW" "pipe plus a newline"

write_report pipe-path.json '{
  "findings": [
    {"rule": "attribution/audit/rule-stamp-expired", "file": "a|b.md", "line": 1,
     "stamp_date": "2025-01-01", "window_days": 180, "days_over": 9}
  ]
}'
emit_case pipe-path
PIPE_PATH_ROW="$(grep 'rule-stamp-expired' "$CASE_OUT" | head -1)"
assert_eq "a pipe in a path keeps the row at the contract's columns" \
  "$(printf '%s' "$PIPE_PATH_ROW" | sed 's/\\|//g' | tr -cd '|' | wc -c | tr -d ' ')" "8"
assert_contains "and the path is escaped in place" "$PIPE_PATH_ROW" 'a\|b.md:1'

emit_case unparsed
assert_exit "a finding with no rule id still exits 0" "$CASE_EXIT" "0"
assert_contains "an unrecognized finding lands in Unparsed" "$BODY" "## Unparsed"
assert_contains "the unparsed finding keeps its raw text" "$BODY" "no rule id"

write_report withheld-nf.json '{
  "counts": {"files": 2},
  "findings": [
    {"tier": "not-found", "file": "a.md", "searched": ["https://LEAKCANARY.example/u"]}
  ]
}'
write_report withheld-sfs.json '{
  "counts": {"files": 2},
  "findings": [
    {"tier": "source-fetched-similar", "file": "b.md", "excerpt": "LEAKCANARY-SFS"}
  ]
}'
write_report withheld-llm.json '{
  "counts": {"files": 2},
  "findings": [
    {"tier": "llm-suspected", "file": "c.md", "excerpt": "LEAKCANARY-LLM"}
  ]
}'
write_report withheld-vs.json '{
  "counts": {"files": 2},
  "findings": [
    {"tier": "vendored-snapshot", "file": "e.md", "excerpt": "LEAKCANARY-VS"}
  ]
}'

for wcase in "nf:not-found:LEAKCANARY.example" \
  "sfs:source-fetched-similar:LEAKCANARY-SFS" \
  "llm:llm-suspected:LEAKCANARY-LLM" \
  "vs:vendored-snapshot:LEAKCANARY-VS"; do
  IFS=: read -r wname wtier wcanary <<<"$wcase"
  emit_case "withheld-$wname"
  assert_exit "a rule-less $wtier finding still exits 0" "$CASE_EXIT" "0"
  assert_not_contains "a rule-less $wtier tier name never reaches the file" "$BODY" "$wtier"
  assert_not_contains "a rule-less $wtier payload never reaches the file" "$BODY" "$wcanary"
  assert_not_contains "a rule-less $wtier finding opens no Unparsed section" "$BODY" "## Unparsed"
  assert_contains "a rule-less $wtier finding is counted, not dropped" "$BODY" "1 judgment"
done

write_report withheld-vs-rule.json '{
  "counts": {"files": 2},
  "findings": [
    {"rule": "attribution/audit/rule-verbatim-copy", "tier": "vendored-snapshot",
     "file": "e.md", "excerpt": "LEAKCANARY-VSRULE",
     "source": {"route": "vendored-snapshot"}}
  ]
}'
emit_case withheld-vs-rule
assert_exit "a rule-paired vendored-snapshot finding exits 0" "$CASE_EXIT" "0"
assert_eq "a rule-paired vendored-snapshot finding is no relay row" \
  "$ROWS" "0"
assert_not_contains "a rule-paired vendored-snapshot tier name never reaches the file" \
  "$BODY" "vendored-snapshot"
assert_not_contains "a rule-paired vendored-snapshot payload never reaches the file" \
  "$BODY" "LEAKCANARY-VSRULE"
assert_contains "a rule-paired vendored-snapshot finding is counted as judgment" \
  "$BODY" "1 judgment"
assert_not_contains "a rule-paired vendored-snapshot finding is not counted as ineligible" \
  "$BODY" "Not relay-eligible"

write_report withheld-cased.json '{
  "counts": {"files": 2},
  "findings": [
    {"tier": "LLM-Suspected", "file": "c.md", "excerpt": "LEAKCANARY-CASED"}
  ]
}'
emit_case withheld-cased
assert_not_contains "a differently-cased judgment tier is still withheld" \
  "$BODY" "LLM-Suspected"
assert_not_contains "a differently-cased judgment payload is still withheld" \
  "$BODY" "LEAKCANARY-CASED"
assert_contains "a differently-cased judgment finding is counted" "$BODY" "1 judgment"

write_report withheld-nested.json '{
  "counts": {"files": 2},
  "findings": [
    {"file": "d.md", "line": 4, "verdict": {"tier": "llm-suspected"},
     "excerpt": "LEAKCANARY-NEST"}
  ]
}'
emit_case withheld-nested
assert_not_contains "a nested judgment tier is still withheld" "$BODY" "llm-suspected"
assert_not_contains "a nested judgment payload is still withheld" "$BODY" "LEAKCANARY-NEST"
assert_contains "a nested judgment finding is counted" "$BODY" "1 judgment"

write_report withheld-padded.json '{
  "findings": [{"tier": "  not-found  ", "file": "a.md", "note": "PADCANARY",
                "searched": ["https://x.example/"]}]
}'
write_report withheld-arraytier.json '{
  "findings": [{"tier": ["not-found"], "file": "a.md", "note": "ARRCANARY",
                "searched": ["https://ARRSURFACE.example/u"]}]
}'
write_report withheld-objtier.json '{
  "findings": [{"tier": {"name": "llm-suspected"}, "file": "a.md", "note": "OBJCANARY"}]
}'
write_report withheld-capkey.json '{
  "findings": [{"Tier": "not-found", "file": "a.md", "note": "CAPCANARY",
                "searched": ["https://CAPSURFACE.example/u"]}]
}'

for scase in "padded:not-found:PADCANARY" "arraytier:not-found:ARRCANARY" \
  "objtier:llm-suspected:OBJCANARY" "capkey:not-found:CAPCANARY"; do
  IFS=: read -r sname sverdict scanary <<<"$scase"
  emit_case "withheld-$sname"
  assert_not_contains "a $sname tier declaration names no verdict in the file" \
    "$BODY" "$sverdict"
  assert_not_contains "a $sname tier declaration leaks no payload" "$BODY" "$scanary"
  assert_contains "a $sname tier declaration is counted" "$BODY" "1 judgment"
done

assert_not_contains "an array-tier searched surface never reaches the file" \
  "$(cat "$OUTDIR/withheld-arraytier.md")" "ARRSURFACE.example"
assert_not_contains "a capitalized-key searched surface never reaches the file" \
  "$(cat "$OUTDIR/withheld-capkey.md")" "CAPSURFACE.example"

write_report unparsed-prose-tier.json '{
  "findings": [{"file": "a.md", "note": "PROSECANARY mentions llm-suspected in prose"}]
}'
emit_case unparsed-prose-tier
assert_contains "a verdict name in free text is not a tier declaration" \
  "$BODY" "PROSECANARY"
assert_contains "such a record is reported as unmapped, not withheld" \
  "$BODY" "Unmapped: 1"

write_report withheld-with-rule.json '{
  "counts": {"files": 2},
  "findings": [
    {"rule": "attribution/audit/rule-stamp-expired", "file": "e.md", "line": 7,
     "tier": "llm-suspected", "stamp_date": "2025-01-01", "window_days": 180,
     "days_over": 424}
  ]
}'
emit_case withheld-with-rule
assert_not_contains "a judgment tier on a stamp rule is still withheld" \
  "$BODY" "llm-suspected"
assert_eq "a judgment tier on a stamp rule emits no relay row" \
  "$ROWS" "0"
assert_contains "a judgment tier on a stamp rule is counted" "$BODY" "1 judgment"

write_report gate-capkey.json '{
  "findings": [{"Tier": "not-found", "file": "a.md", "note": "GATECAP"}]
}'
write_report gate-arraytier.json '{
  "findings": [{"tier": ["not-found"], "file": "a.md", "note": "GATEARR"}]
}'
write_report gate-padded.json '{
  "findings": [{"tier": "  NOT-FOUND  ", "file": "a.md", "note": "GATEPAD"}]
}'
write_report gate-verdict.json '{
  "findings": [{"verdict": {"tier": "not-found"}, "file": "a.md", "note": "GATEVERDICT"}]
}'

for gname in capkey arraytier padded verdict; do
  emit_case "gate-$gname"
  assert_exit "an evasively spelled not-found with no searched array exits 3 ($gname)" \
    "$CASE_EXIT" "3"
  assert_no_file "the refused $gname sidecar writes nothing" "$CASE_OUT"
done

write_report gate-unrelated.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-stamp-expired", "file": "u.md", "line": 3,
    "stamp_date": "2025-01-01", "window_days": 180, "days_over": 424,
    "xref": {"tier": "prior run said not-found"}
  }]
}'
emit_case gate-unrelated
assert_exit "a not-found named outside the declared tier is not gated" "$CASE_EXIT" "0"

write_report verdict-string.json '{
  "counts": {"files": 2},
  "findings": [{"verdict": "not-found", "file": "vs.md", "excerpt": "VSTRCANARY",
                "searched": ["https://vs.example/u"]}]
}'
write_report verdict-array.json '{
  "counts": {"files": 2},
  "findings": [{"verdict": ["llm-suspected"], "file": "va.md", "excerpt": "VARRCANARY"}]
}'
write_report verdict-deep.json '{
  "counts": {"files": 2},
  "findings": [{"verdict": {"result": {"tier": "llm-suspected"}}, "file": "vd.md",
                "excerpt": "VDEEPCANARY"}]
}'
write_report verdict-cased.json '{
  "counts": {"files": 2},
  "findings": [{"Verdict": "llm-suspected", "file": "vc.md", "excerpt": "VCASECANARY"}]
}'
write_report verdict-on-stamp.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-stamp-expired", "file": "vst.md",
                "line": 3, "verdict": "llm-suspected", "stamp_date": "2025-01-01",
                "window_days": 180, "days_over": 9}]
}'

for vc in "string:not-found:VSTRCANARY" "array:llm-suspected:VARRCANARY" \
  "deep:llm-suspected:VDEEPCANARY" "cased:llm-suspected:VCASECANARY" \
  "on-stamp:llm-suspected:none"; do
  IFS=: read -r vn vv vk <<<"$vc"
  emit_case "verdict-$vn"
  assert_eq "a whole-verdict declaration emits no relay row ($vn)" \
    "$ROWS" "0"
  assert_not_contains "a whole-verdict declaration names no verdict in the file ($vn)" \
    "$BODY" "$vv"
  assert_not_contains "a whole-verdict declaration opens no Unparsed section ($vn)" \
    "$BODY" "## Unparsed"
  assert_contains "a whole-verdict declaration is counted as judgment ($vn)" \
    "$BODY" "1 judgment"
  if [[ "$vk" != "none" ]]; then
    assert_not_contains "a whole-verdict declaration leaks no payload ($vn)" "$BODY" "$vk"
  fi
done

write_report verdict-beside-confirmed.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "vb.md",
    "span": {"start_line": 9}, "tier": "fingerprint-confirmed",
    "source": {"url": "https://vb.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 30},
    "verdict": {"prior": "llm-suspected", "agents": 2}
  }]
}'
emit_case verdict-beside-confirmed
assert_exit "a declared tier beside a judges verdict exits 0" "$CASE_EXIT" "0"
assert_eq "a declared fingerprint-confirmed tier wins over a verdict beside it" \
  "$ROWS" "1"
assert_not_contains "and the copy is not counted as a judgment finding" \
  "$BODY" "judgment findings"

write_report verdict-superseded.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "vsup.md",
    "span": {"start_line": 10}, "tier": "fingerprint-confirmed",
    "source": {"url": "https://vsup.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 31},
    "verdict": {"superseded_by": "not-found"}
  }]
}'
emit_case verdict-superseded
assert_exit "a superseded outcome beside a declared tier refuses nothing" "$CASE_EXIT" "0"
assert_eq "and the confirmed copy still reaches the relay" \
  "$ROWS" "1"

write_report tier-unusable-null.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-future", "tier": null,
                "verdict": {"result": {"tier": "not-found"}}, "excerpt": "UNUSABLENULL",
                "searched": ["https://un.example/u"]}]
}'
write_report tier-unusable-empty.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-future", "tier": [],
                "verdict": ["source-fetched-similar"], "excerpt": "UNUSABLEEMPTY"}]
}'
write_report tier-unusable-word.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-future", "tier": "pending",
                "verdict": {"tier": "llm-suspected"}, "excerpt": "UNUSABLEWORD"}]
}'
for uu in "null:not-found:UNUSABLENULL" "empty:source-fetched-similar:UNUSABLEEMPTY" \
  "word:llm-suspected:UNUSABLEWORD"; do
  IFS=: read -r un uv uk <<<"$uu"
  emit_case "tier-unusable-$un"
  assert_not_contains "an unusable tier does not disarm the verdict read ($un)" \
    "$BODY" "$uv"
  assert_not_contains "an unusable tier leaks no payload ($un)" "$BODY" "$uk"
  assert_not_contains "an unusable tier opens no Unparsed section ($un)" \
    "$BODY" "## Unparsed"
  assert_contains "an unusable tier is counted, not dropped ($un)" "$BODY" "1 judgment"
done

write_report verdict-tier-unusable-word.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-nomination", "file": "vu.md",
                "verdict": {"tier": "pending", "result": "not-found", "confidence": "low"},
                "excerpt": "VUWORDCANARY", "searched": ["https://vu.example/u"]}]
}'
write_report verdict-tier-unusable-null.json '{
  "counts": {"files": 2},
  "findings": [{"verdict": {"tier": null, "outcome": "llm-suspected"},
                "file": "vu2.md", "note": "VUNULLCANARY"}]
}'
write_report verdict-tier-unusable-blank.json '{
  "counts": {"files": 2},
  "findings": [{"verdict": {"tier": "", "outcome": "source-fetched-similar",
                            "evidence": "VUBLANKCANARY"}, "file": "vu3.md"}]
}'
write_report verdict-tier-unusable-sni.json '{
  "counts": {"files": 2},
  "findings": [{"verdict": {"tier": "unset", "outcome": "source-not-identified"},
                "file": "vu4.md", "excerpt": "VUSNICANARY",
                "searched": ["https://vu4.example/u"]}]
}'
for vu in "word:not-found:VUWORDCANARY" "null:llm-suspected:VUNULLCANARY" \
  "blank:source-fetched-similar:VUBLANKCANARY" \
  "sni:source-not-identified:VUSNICANARY"; do
  IFS=: read -r vun vuv vuk <<<"$vu"
  emit_case "verdict-tier-unusable-$vun"
  assert_eq "an unusable verdict.tier emits no relay row ($vun)" \
    "$ROWS" "0"
  assert_not_contains "an unusable verdict.tier does not hide the outcome ($vun)" \
    "$BODY" "$vuv"
  assert_not_contains "an unusable verdict.tier leaks no payload ($vun)" "$BODY" "$vuk"
  assert_not_contains "an unusable verdict.tier opens no Unparsed section ($vun)" \
    "$BODY" "## Unparsed"
  assert_contains "an unusable verdict.tier is counted ($vun)" "$BODY" "1 judgment"
done

write_report verdict-tier-unusable-gate.json '{
  "counts": {"files": 2},
  "findings": [{"verdict": {"tier": "pending", "result": "not-found"}, "file": "vg.md"}]
}'
emit_case verdict-tier-unusable-gate
assert_exit "an unusable verdict.tier does not let a not-found skip the gate" "$CASE_EXIT" "3"

write_report verdict-tier-unusable-stamp.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-stamp-expired", "file": "vs2.md",
                "line": 1, "stamp_date": "2020-01-01", "window_days": 9, "days_over": 2,
                "verdict": {"tier": "pending", "result": "not-found"},
                "searched": ["https://vs2.example/u"]}]
}'
emit_case verdict-tier-unusable-stamp
assert_eq "a stamp rule carrying a smuggled outcome emits no relay row" \
  "$ROWS" "0"
assert_contains "and it is counted as withheld" "$BODY" "1 judgment"

write_report tier-unusable-ungated.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-future", "tier": "pending",
                "verdict": "not-found", "excerpt": "UNUSABLEGATE"}]
}'
emit_case tier-unusable-ungated
assert_exit "an unusable tier does not let a not-found skip the searched gate" "$CASE_EXIT" "3"

write_report verdict-child-confirmed.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "vch.md",
    "span": {"start_line": 11},
    "verdict": {"tier": "fingerprint-confirmed", "superseded_by": "not-found"},
    "source": {"url": "https://vch.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 32}
  }]
}'
emit_case verdict-child-confirmed
assert_exit "a verdict declaring a confirmed tier child refuses nothing" "$CASE_EXIT" "0"
assert_eq "and its copy reaches the relay" "$ROWS" "1"
assert_not_contains "and it is not counted as withheld" \
  "$BODY" "judgment findings"

write_report record-wrapped-object.json '{
  "counts": {"files": 2},
  "findings": [[{"tier": "not-found", "excerpt": "WRAPOBJCANARY"}]]
}'
write_report record-bare-string.json '{
  "counts": {"files": 2}, "findings": ["not-found"]
}'
write_report record-nested-array.json '{
  "counts": {"files": 2}, "findings": [[["llm-suspected"]]]
}'
for rw in "wrapped-object:not-found:WRAPOBJCANARY" "bare-string:not-found:none" \
  "nested-array:llm-suspected:none"; do
  IFS=: read -r rn rv rk <<<"$rw"
  emit_case "record-$rn"
  assert_not_contains "a wrapped verdict record names no verdict in the file ($rn)" \
    "$BODY" "$rv"
  assert_not_contains "a wrapped verdict record opens no Unparsed section ($rn)" \
    "$BODY" "## Unparsed"
  assert_contains "a wrapped verdict record is counted ($rn)" "$BODY" "1 judgment"
  if [[ "$rk" != "none" ]]; then
    assert_not_contains "a wrapped verdict record leaks no payload ($rn)" "$BODY" "$rk"
  fi
done

write_report record-wrapped-benign.json '{
  "counts": {"files": 2},
  "findings": [
    [{"note": "BENIGNWRAPCANARY"}],
    {"rule": "attribution/audit/rule-stamp-expired", "file": "ok.md", "line": 4,
     "stamp_date": "2025-01-01", "window_days": 180, "days_over": 9}
  ]
}'
emit_case record-wrapped-benign
assert_contains "a benign wrapped record still lands in Unparsed" \
  "$BODY" "BENIGNWRAPCANARY"
assert_contains "and the well-formed finding beside it still relays" "$BODY" "ok.md:4"

write_report gate-verdict-searched.json '{
  "counts": {"files": 2},
  "findings": [{"verdict": {"tier": "not-found", "searched": ["https://gv.example/u"]},
                "file": "gv.md", "note": "GATEVSCANARY"}]
}'
write_report gate-verdict-cased-searched.json '{
  "counts": {"files": 2},
  "findings": [{"Verdict": {"tier": "not-found", "searched": ["https://gvc.example/u"]},
                "file": "gvc.md", "note": "GATEVCCANARY"}]
}'
write_report gate-tier-object-searched.json '{
  "counts": {"files": 2},
  "findings": [{"tier": {"name": "not-found", "searched": ["https://gt.example/u"]},
                "file": "gt.md", "note": "GATETOCANARY"}]
}'
write_report gate-verdict-list-searched.json '{
  "counts": {"files": 2},
  "findings": [{"verdict": [{"tier": "not-found", "searched": ["https://gl.example/u"]}],
                "file": "gl.md", "note": "GATEGLCANARY"}]
}'
for gs in verdict-searched verdict-cased-searched tier-object-searched \
  verdict-list-searched; do
  emit_case "gate-$gs"
  assert_exit "a not-found naming its surfaces where it declared the outcome ($gs)" \
    "$CASE_EXIT" "0"
  assert_file "and the accepted sidecar still writes the file ($gs)" "$CASE_OUT"
  assert_contains "and the finding is still withheld and counted ($gs)" \
    "$BODY" "1 judgment"
done

write_report neutral-published-name.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-stamp-expired", "file": "sn.md",
                "line": 5, "tier": "source-not-identified", "excerpt": "SNICANARY",
                "stamp_date": "2025-01-01", "window_days": 180, "days_over": 9,
                "searched": ["https://sn.example/u"]}]
}'
emit_case neutral-published-name
assert_eq "the published neutral tier emits no relay row" \
  "$ROWS" "0"
assert_not_contains "the published neutral tier names no verdict in the file" \
  "$BODY" "source-not-identified"
assert_not_contains "the published neutral tier leaks no payload" "$BODY" "SNICANARY"
assert_contains "the published neutral tier is counted" "$BODY" "1 judgment"

write_report neutral-published-ungated.json '{
  "counts": {"files": 2},
  "findings": [{"tier": "source-not-identified", "file": "sn2.md", "note": "SNI2"}]
}'
emit_case neutral-published-ungated
assert_exit "the published neutral tier names its surfaces like the other spelling" \
  "$CASE_EXIT" "3"

write_report truncated.json '{"findings": [{"rule": "x"'
TRUNC_ERR="$(run --report "$REPORTS/truncated.json" --out "$OUTDIR/truncated.md" 2>&1)"
assert_exit "a truncated sidecar exits 3" "$?" "3"
assert_contains "and says it is not a JSON object" "$TRUNC_ERR" "not a JSON object"
assert_not_contains "and does not blame a missing findings key" \
  "$TRUNC_ERR" "no findings key"
GARB_ERR="$(run --report "$REPORTS/garbage.json" --out "$OUTDIR/garbage2.md" 2>&1)"
assert_contains "non-JSON input says it is not a JSON object" \
  "$GARB_ERR" "not a JSON object"

write_report findings-scalar.json '{"findings": "none"}'
FSC="$OUTDIR/findings-scalar.md"
FSC_ERR="$(run --report "$REPORTS/findings-scalar.json" --out "$FSC" 2>&1)"
assert_exit "a non-list findings key exits 3" "$?" "3"
assert_contains "and says the findings key is not a list" "$FSC_ERR" "not a list"
assert_not_contains "and does not blame the not-found check" "$FSC_ERR" "not-found finding"

write_report tier-extended.json '{
  "counts": {"files": 2},
  "findings": [{"tier": "not-found-v2", "file": "x.md", "note": "EXTENDEDCANARY"}]
}'
emit_case tier-extended
assert_exit "an extended tier name is not a not-found finding to gate" "$CASE_EXIT" "0"
assert_contains "an extended tier name still opens Unparsed" "$BODY" "## Unparsed"
assert_contains "an extended tier name keeps its raw text" "$BODY" "EXTENDEDCANARY"
assert_contains "an extended tier name is reported as unmapped" "$BODY" "Unmapped: 1"
assert_not_contains "an extended tier name is not counted as withheld" \
  "$BODY" "judgment findings"

write_report tier-extended-llm.json '{
  "counts": {"files": 2},
  "findings": [{"tier": "llm-suspected-review", "file": "x.md", "note": "EXTLLMCANARY"}]
}'
emit_case tier-extended-llm
assert_contains "a suffixed llm tier name stays visible in Unparsed" \
  "$BODY" "EXTLLMCANARY"
assert_contains "a suffixed llm tier name is reported as unmapped" \
  "$BODY" "Unmapped: 1"

write_report tier-deep-wrapper.json '{
  "findings": [{"tier": {"history": [{"name": "  LLM-Suspected  "}]}, "file": "x.md",
                "note": "DEEPWRAPCANARY"}]
}'
emit_case tier-deep-wrapper
assert_not_contains "a verdict wrapped two containers deep is still withheld" \
  "${BODY,,}" "llm-suspected"
assert_not_contains "a deeply wrapped verdict leaks no payload" "$BODY" "DEEPWRAPCANARY"
assert_contains "a deeply wrapped verdict is counted" "$BODY" "1 judgment"

write_report tier-invisible-zwsp.json '{
  "findings": [{"tier": "\u200bnot-found\ufeff", "file": "x.md", "note": "INVIS-ZWSP",
                "searched": ["https://z.example/u"]}]
}'
write_report tier-invisible-zwnj.json '{
  "findings": [{"tier": "\u200cnot-found", "file": "x.md", "note": "INVIS-ZWNJ",
                "searched": ["https://z.example/u"]}]
}'
write_report tier-invisible-wj.json '{
  "findings": [{"tier": "\u2060llm-suspected", "file": "x.md", "note": "INVIS-WJ"}]
}'
write_report tier-invisible-lrm.json '{
  "findings": [{"tier": "\u200ellm-suspected\u200f", "file": "x.md", "note": "INVIS-LRM"}]
}'
write_report tier-invisible-shy.json '{
  "findings": [{"tier": "­not-found", "file": "x.md", "note": "INVIS-SHY",
                "searched": ["https://z.example/u"]}]
}'
write_report tier-invisible-mixed.json '{
  "findings": [{"tier": "\u200bnot-found\u2060", "file": "x.md", "note": "INVIS-MIXED",
                "searched": ["https://z.example/u"]}]
}'
write_report tier-invisible-nbsp.json '{
  "findings": [{"tier": " not-found ", "file": "x.md", "note": "INVIS-NBSP",
                "searched": ["https://z.example/u"]}]
}'
write_report tier-invisible-interior.json '{
  "findings": [{"tier": "not-\u200dfound", "file": "x.md", "note": "INVIS-INTERIOR",
                "searched": ["https://z.example/u"]}]
}'
write_report tier-invisible-interior2.json '{
  "findings": [{"verdict": {"tier": "source-fetched-\u200bsimilar"}, "file": "x.md",
                "note": "INVIS-INTERIOR2"}]
}'
write_report tier-invisible-vs16.json '{
  "findings": [{"tier": "not-found\ufe0f", "file": "x.md", "note": "INVIS-VS16",
                "searched": ["https://z.example/u"]}]
}'
write_report tier-invisible-cgj.json '{
  "findings": [{"tier": "not-͏found", "file": "x.md", "note": "INVIS-CGJ",
                "searched": ["https://z.example/u"]}]
}'
for iv in "zwsp:not-found:INVIS-ZWSP" "zwnj:not-found:INVIS-ZWNJ" \
  "wj:llm-suspected:INVIS-WJ" "lrm:llm-suspected:INVIS-LRM" \
  "shy:not-found:INVIS-SHY" "mixed:not-found:INVIS-MIXED" \
  "nbsp:not-found:INVIS-NBSP" "interior:not-found:INVIS-INTERIOR" \
  "interior2:source-fetched-similar:INVIS-INTERIOR2" \
  "vs16:not-found:INVIS-VS16" "cgj:not-found:INVIS-CGJ"; do
  IFS=: read -r ivn ivv ivk <<<"$iv"
  emit_case "tier-invisible-$ivn"
  assert_eq "an invisibly padded verdict emits no relay row ($ivn)" \
    "$ROWS" "0"
  assert_not_contains "an invisibly padded verdict is still withheld ($ivn)" \
    "$BODY" "$ivv"
  assert_not_contains "an invisibly padded verdict leaks no payload ($ivn)" "$BODY" "$ivk"
  assert_contains "an invisibly padded verdict is counted ($ivn)" "$BODY" "1 judgment"
done

write_report tier-dash-u2010.json '{
  "findings": [{"tier": "not‐found", "file": "x.md", "note": "DASH2010CANARY",
                "searched": ["https://z.example/u"]}]
}'
write_report tier-dash-u2011.json '{
  "findings": [{"verdict": "llm‑suspected", "file": "x.md", "note": "DASH2011CANARY"}]
}'
write_report tier-dash-minus.json '{
  "findings": [{"tier": "not−found", "file": "x.md", "note": "DASHMINUSCANARY",
                "searched": ["https://z.example/u"]}]
}'
for dc in "u2010:not-found:DASH2010CANARY" "u2011:llm-suspected:DASH2011CANARY" \
  "minus:not-found:DASHMINUSCANARY"; do
  IFS=: read -r dcn dcv dck <<<"$dc"
  emit_case "tier-dash-$dcn"
  assert_not_contains "a hyphen homoglyph is still the verdict it renders as ($dcn)" \
    "$BODY" "$dcv"
  assert_not_contains "a hyphen homoglyph leaks no payload ($dcn)" "$BODY" "$dck"
  assert_contains "a hyphen homoglyph is counted ($dcn)" "$BODY" "1 judgment"
done

write_report tier-key-name.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-unknown", "file": "k.md", "line": 1,
                "tier": {"not-found": true}, "note": "KEYNAMECANARY",
                "searched": ["https://k.example/u"]}]
}'
write_report tier-key-wrapped.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-unknown", "file": "k2.md",
                "tier": [{"llm-suspected": 1}], "note": "KEYWRAPCANARY"}]
}'
write_report record-key-name.json '{
  "counts": {"files": 2},
  "findings": [[{"not-found": {"excerpt": "RECORDKEYCANARY"}}]]
}'
for kc in "tier-key-name:not-found:KEYNAMECANARY" \
  "tier-key-wrapped:llm-suspected:KEYWRAPCANARY" \
  "record-key-name:not-found:RECORDKEYCANARY"; do
  IFS=: read -r kcn kcv kck <<<"$kc"
  emit_case "$kcn"
  assert_not_contains "a verdict spelled as a key is still a verdict ($kcn)" \
    "$BODY" "$kcv"
  assert_not_contains "a verdict spelled as a key leaks no payload ($kcn)" "$BODY" "$kck"
  assert_not_contains "a verdict spelled as a key opens no Unparsed section ($kcn)" \
    "$BODY" "## Unparsed"
  assert_contains "a verdict spelled as a key is counted ($kcn)" "$BODY" "1 judgment"
done

write_report record-invisible-wrapped.json '{
  "counts": {"files": 2},
  "findings": [["llm-suspected\ufe0f", "WRAPINVISCANARY"]]
}'
emit_case record-invisible-wrapped
assert_not_contains "an invisibly spelled verdict in a wrapped record is withheld" \
  "$BODY" "## Unparsed"
assert_not_contains "and it leaks no payload" "$BODY" "WRAPINVISCANARY"
assert_contains "and it is counted" "$BODY" "1 judgment"

write_report tier-visible-space.json '{
  "counts": {"files": 2},
  "findings": [{"tier": "not found", "file": "x.md", "note": "VISIBLESPACECANARY"}]
}'
write_report tier-visible-accent.json '{
  "counts": {"files": 2},
  "findings": [{"tier": "not-fóund", "file": "x.md", "note": "VISIBLEACCENTCANARY"}]
}'
for vz in "space:VISIBLESPACECANARY" "accent:VISIBLEACCENTCANARY"; do
  IFS=: read -r vzn vzk <<<"$vz"
  emit_case "tier-visible-$vzn"
  assert_exit "a rendering character inside the name is not stripped ($vzn)" "$CASE_EXIT" "0"
  assert_contains "and the record keeps the unknown-tier appendix path ($vzn)" \
    "$BODY" "$vzk"
done

write_report tier-freetext.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "ft.md",
    "span": {"start_line": 31}, "tier": "fingerprint-confirmed",
    "source": {"url": "https://ft.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 44},
    "verdict": {"tier": "the llm-suspected nomination was overruled by review"}
  }]
}'
emit_case tier-freetext
assert_exit "a review note in an allowlisted tier field exits 0" "$CASE_EXIT" "0"
assert_eq "a review note in verdict.tier does not withhold the copy" \
  "$ROWS" "1"
assert_contains "the surviving copy is counted as relay-eligible" \
  "$BODY" "Relay-eligible findings: 1."
assert_not_contains "the surviving copy is not counted as a judgment finding" \
  "$BODY" "judgment findings"

write_report tier-freetext-nf.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "ftn.md",
    "span": {"start_line": 32}, "tier": "fingerprint-confirmed",
    "source": {"url": "https://ftn.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 45},
    "verdict": {"tier": "human review: the not-found nomination was withdrawn"}
  }]
}'
emit_case tier-freetext-nf
assert_exit "a review note naming not-found is not a not-found finding" "$CASE_EXIT" "0"
assert_eq "and the copy it annotates still reaches the relay" \
  "$ROWS" "1"

write_report eligible-capkey.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "ec.md",
    "span": {"start_line": 41}, "TIER": "fingerprint-confirmed",
    "source": {"url": "https://ec.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 46}
  }]
}'
write_report eligible-verdict.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "ev.md",
    "span": {"start_line": 42}, "verdict": {"tier": "Fingerprint-Confirmed"},
    "source": {"url": "https://ev.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 47}
  }]
}'
for ecase in "capkey:ec.md:41" "verdict:ev.md:42"; do
  IFS=: read -r ename efile eline <<<"$ecase"
  emit_case "eligible-$ename"
  assert_eq "fingerprint-confirmed declared at an allowlisted position relays ($ename)" \
    "$ROWS" "1"
  assert_contains "the relayed row keeps its location ($ename)" "$BODY" "$efile:$eline"
  assert_not_contains "it is not counted as declaring no confirmed tier ($ename)" \
    "$BODY" "Not relay-eligible"
done

write_report malformed-mixed.json '{
  "counts": {"files": 2},
  "findings": [
    {"rule": "attribution/audit/rule-stamp-expired", "file": "good.md", "line": 7,
     "stamp_date": "2025-01-01", "window_days": 180, "days_over": 424},
    [{"tier": "MALFORMEDARRAY"}],
    "MALFORMEDSTRING",
    {"rule": "attribution/audit/rule-verbatim-copy", "file": "s.md",
     "span": "lines 4-9", "tier": "fingerprint-confirmed",
     "source": "https://bad.example/s", "fingerprint": "0.9",
     "note": "MALFORMEDSPAN"},
    {"rule": ["attribution/audit/rule-stamp-expired"], "file": "r.md",
     "note": "MALFORMEDRULE"}
  ]
}'
emit_case malformed-mixed
assert_exit "a malformed record does not refuse the sidecar" "$CASE_EXIT" "0"
assert_file "the well-formed findings are still written" "$CASE_OUT"
assert_contains "the well-formed stamp finding still reaches the relay" \
  "$BODY" "good.md:7"
assert_contains "a non-object record lands in Unparsed" "$BODY" "MALFORMEDARRAY"
assert_contains "a scalar record lands in Unparsed" "$BODY" "MALFORMEDSTRING"
assert_contains "a mistyped rule id lands in Unparsed" "$BODY" "MALFORMEDRULE"
assert_contains "a mistyped span still emits its copy row" "$BODY" "| s.md |"

write_report survive-nested-history.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "s1.md",
    "span": {"start_line": 11}, "tier": "fingerprint-confirmed",
    "source": {"url": "https://s1.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 40},
    "provenance": {"tier": {"current": "fingerprint-confirmed", "superseded": "not-found"}}
  }]
}'
write_report survive-related.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "s2.md",
    "span": {"start_line": 12}, "tier": "fingerprint-confirmed",
    "source": {"url": "https://s2.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 41},
    "related": [{"rule": "attribution/audit/rule-other", "tier": "not-found"},
                {"note": "see also"}]
  }]
}'
write_report survive-notes.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "s3.md",
    "span": {"start_line": 13}, "tier": "fingerprint-confirmed",
    "source": {"url": "https://s3.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 42},
    "notes": {"tier": "was source-fetched-similar last run; now confirmed"}
  }]
}'
write_report survive-review.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "s4.md",
    "span": {"start_line": 14}, "tier": "fingerprint-confirmed",
    "source": {"url": "https://s4.example/s"},
    "fingerprint": {"containment": 0.9, "longest_span_words": 43},
    "review": {"agents": 2,
               "tier": "unchanged; one agent argued llm-suspected and was vetoed"}
  }]
}'
write_report survive-stamp-review.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-stamp-expired", "file": "s5.md", "line": 15,
    "stamp_date": "2025-01-01", "window_days": 180, "days_over": 424,
    "review": {"tier": "escalate when the prior run said not-found"}
  }]
}'
write_report survive-xref.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-trigger-less-stamp", "file": "s6.md", "line": 16,
    "stamp_date": "2026-05-05",
    "xref": {"TIER": "prior: not-found"}
  }]
}'

for vcase in "nested-history:rule-verbatim-copy:s1.md:11" \
  "related:rule-verbatim-copy:s2.md:12" \
  "notes:rule-verbatim-copy:s3.md:13" \
  "review:rule-verbatim-copy:s4.md:14" \
  "stamp-review:rule-stamp-expired:s5.md:15" \
  "xref:rule-trigger-less-stamp:s6.md:16"; do
  IFS=: read -r vname vrule vfile vline <<<"$vcase"
  emit_case "survive-$vname"
  assert_exit "a relay-eligible finding with an unrelated nested tier exits 0 ($vname)" \
    "$CASE_EXIT" "0"
  assert_eq "an unrelated nested tier still emits its relay row ($vname)" \
    "$ROWS" "1"
  assert_contains "the surviving row names its rule ($vname)" "$BODY" "$vrule"
  assert_contains "the surviving row keeps its location ($vname)" \
    "$BODY" "$vfile:$vline"
  assert_contains "the surviving finding is counted as relay-eligible ($vname)" \
    "$BODY" "Relay-eligible findings: 1."
  assert_not_contains "a survivor is never counted as a withheld judgment ($vname)" \
    "$BODY" "judgment findings"
  assert_not_contains "a survivor opens no Unparsed section ($vname)" \
    "$BODY" "## Unparsed"
done

write_report survive-ambiguous.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-stamp-expired", "file": "s7.md", "line": 17,
    "stamp_date": "2025-01-01", "window_days": 180, "days_over": 424,
    "tier": ["fingerprint-confirmed", "not-found"],
    "searched": ["https://s7.example/u"]
  }]
}'
emit_case survive-ambiguous
assert_eq "a tier naming both a verdict and a relay tier emits no row" \
  "$ROWS" "0"
assert_contains "such a record is counted, never dropped" "$BODY" "1 judgment"

write_report ineligible-copy.json '{
  "counts": {"files": 2},
  "findings": [{
    "rule": "attribution/audit/rule-verbatim-copy", "file": "i.md",
    "span": {"start_line": 21}, "tier": "some-future-verdict",
    "note": "INELIGIBLECANARY"
  }]
}'
emit_case ineligible-copy
assert_eq "a copy declaring no fingerprint-confirmed tier emits no row" \
  "$ROWS" "0"
assert_contains "it is counted as not relay-eligible" "$BODY" "Not relay-eligible: 1"
assert_not_contains "it is not miscounted as a judgment finding" \
  "$BODY" "judgment findings"
assert_not_contains "an ineligible copy still leaks no payload" \
  "$BODY" "INELIGIBLECANARY"

write_report stamp-unreadable-tier.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-stamp-expired", "file": "su.md",
                "line": 3, "tier": "nоt-found", "stamp_date": "2020-01-01",
                "window_days": 90, "days_over": 5}]
}'
emit_case stamp-unreadable-tier
assert_eq "a stamp rule declaring an unreadable tier emits no relay row" \
  "$ROWS" "0"
assert_contains "and it is counted as not relay-eligible" \
  "$BODY" "Not relay-eligible: 1"

write_report stamp-benign-verdict.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-stamp-expired", "file": "sb.md",
                "line": 4, "verdict": {"reviewed_by": "alice", "agents": 2},
                "stamp_date": "2020-01-01", "window_days": 90, "days_over": 5}]
}'
emit_case stamp-benign-verdict
assert_eq "a stamp rule with a benign verdict still relays" \
  "$ROWS" "1"
assert_not_contains "and is not counted as ineligible" \
  "$BODY" "Not relay-eligible"

write_report stamp-verdict-names-judgment.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-stamp-expired", "file": "svj.md",
                "line": 1, "verdict": "not-found", "excerpt": "SVJCANARY",
                "stamp_date": "2020-01-01", "window_days": 90, "days_over": 5,
                "searched": ["https://svj.example/u"]}]
}'
emit_case stamp-verdict-names-judgment
assert_eq "a stamp rule whose verdict names a judgment verdict emits no relay row" \
  "$ROWS" "0"
assert_contains "and it is counted as withheld, not as ineligible" \
  "$BODY" "Withheld from the relay: 1 judgment"
assert_not_contains "and it takes the withheld path, not the unreadable-tier path" \
  "$BODY" "Not relay-eligible"
assert_not_contains "and it leaks no payload" "$BODY" "SVJCANARY"

write_report stamp-no-tier.json '{
  "counts": {"files": 2},
  "findings": [{"rule": "attribution/audit/rule-trigger-less-stamp", "file": "sn3.md",
                "line": 5, "stamp_date": "2026-05-05"}]
}'
emit_case stamp-no-tier
assert_eq "a stamp rule declaring no tier relays" \
  "$ROWS" "1"

write_report gate-searched-cased.json '{
  "counts": {"files": 2},
  "findings": [
    {"rule": "attribution/audit/rule-verbatim-copy", "file": "gsc.md",
     "span": {"start_line": 4}, "tier": "fingerprint-confirmed",
     "fingerprint": {"longest_span_words": 30, "containment": 0.9},
     "source": {"url": "https://gsc.example/s"}},
    {"tier": "not-found", "Searched": ["docs", "web"], "note": "GSCCANARY"}
  ]
}'
emit_case gate-searched-cased
assert_exit "a differently-cased searched key still names its surfaces" "$CASE_EXIT" "0"
assert_eq "and the relay-eligible finding beside it survives" \
  "$ROWS" "1"
assert_contains "and the not-found finding is withheld and counted" \
  "$BODY" "1 judgment"
assert_not_contains "and its payload never reaches the file" "$BODY" "GSCCANARY"

write_report unparsed-unknown-rule.json '{
  "counts": {"files": 2},
  "findings": [
    {"rule": "attribution/audit/rule-future-thing", "file": "f.md", "line": 9,
     "note": "UNPARSEDCANARY"}
  ]
}'
emit_case unparsed-unknown-rule
assert_contains "an unknown rule id still opens Unparsed" "$BODY" "## Unparsed"
assert_contains "an unknown rule id keeps its raw text" "$BODY" "UNPARSEDCANARY"
assert_contains "an unknown rule id is reported as unmapped" "$BODY" "Unmapped: 1"

write_report unparsed-unknown-tier.json '{
  "counts": {"files": 2},
  "findings": [
    {"tier": "some-future-verdict", "file": "g.md", "note": "UNKNOWNTIERCANARY"}
  ]
}'
emit_case unparsed-unknown-tier
assert_contains "an unknown tier still opens Unparsed" "$BODY" "## Unparsed"
assert_contains "an unknown tier keeps its raw text" "$BODY" "UNKNOWNTIERCANARY"
assert_contains "an unknown tier is reported as unmapped" "$BODY" "Unmapped: 1"

emit_case empty
assert_exit "a zero-finding run still exits 0" "$CASE_EXIT" "0"
assert_file "a zero-finding run still writes the file" "$CASE_OUT"
assert_contains "coverage is reported even with no findings" "$BODY" "## Surfaces"
assert_contains "the surfaces line names the corpus size" "$BODY" "10"

RS_BASE='{
  "rule": "attribution/audit/rule-restated-upstream-fact",
  "file": "rs.md", "line": 7, "class": "restated-fact", "tier": "llm-suspected",
  "excerpt": "RSEXCERPT a|b",
  "rubric": {"samples": 3, "unanimous": true, "verdict": "STANDS",
             "grades": {"R1-external-owner": {"pass": true, "evidence": "RSGRADECANARY"}}},
  "review": {"agents": 1, "verdict": "SURVIVES", "evidence": "RSREVIEWCANARY"}
}'

rs_case() {
  jq -c "$2" <<<"$RS_BASE" | jq -s '{counts: {files: 2}, findings: .}' >"$REPORTS/$1.json"
  emit_case "$1"
}
rs_withheld() {
  rs_case "$2" "$3"
  assert_exit "$1: the run still exits 0" "$CASE_EXIT" "0"
  assert_eq "$1: no row" "$ROWS" "0"
  assert_contains "$1: counted as withheld" "$BODY" "Withheld from the relay: 1 judgment"
  assert_not_contains "$1: not sent to Unparsed" "$BODY" "## Unparsed"
  assert_not_contains "$1: no grade leaks" "$BODY" "RSGRADECANARY"
  assert_not_contains "$1: no review leaks" "$BODY" "RSREVIEWCANARY"
}

rs_case rs-relay '.'
assert_eq "a unanimous survived restated fact is one row" "$ROWS" "1"
assert_contains "the row leads with the qualified rule id" "$BODY" \
  "attribution/audit/rule-restated-upstream-fact: restates a fact"
assert_contains "the fired values are the panel size and the refutation outcome" "$BODY" \
  "unanimous panel of 3 samples, refutation survived"
assert_contains "the tier is IMPORTANT and Confidence is omitted" "$BODY" \
  "| 1 | IMPORTANT |  | rs.md:7 | attribution:audit |"
assert_contains "the excerpt pipe is escaped" "$BODY" 'RSEXCERPT a\|b'
assert_contains "the relayed count is one" "$BODY" "Relay-eligible findings: 1."
assert_not_contains "no withheld count on a clean relay" "$BODY" "Withheld from the relay"
for leaked in llm-suspected source-fetched-similar not-found fingerprint-confirmed \
  STANDS SURVIVES RSGRADECANARY RSREVIEWCANARY; do
  assert_not_contains "the relayed file never carries $leaked" "$BODY" "$leaked"
done

rs_case rs-relay-fetched '.tier = "source-fetched-similar" | .source = {"url": "https://rs.example/page"}'
assert_eq "a survived restated fact at the fetched-source tier relays" "$ROWS" "1"
assert_contains "the source it was compared with is named" "$BODY" "; source https://rs.example/page"
assert_not_contains "and the tier name still does not appear" "$BODY" "source-fetched-similar"

rs_case rs-relay-notfound '.tier = "not-found" | .searched = ["RSSEARCHED-1", "RSSEARCHED-2"]'
assert_eq "a survived restated fact whose source search ended not-found relays" "$ROWS" "1"
assert_not_contains "and the searched surfaces stay out of the file" "$BODY" "RSSEARCHED"

rs_case rs-notfound-unlisted '.tier = "not-found"'
assert_exit "a not-found restated fact naming no surfaces is still refused" "$CASE_EXIT" "3"

rs_case rs-relay-no-tier 'del(.tier)'
assert_eq "the declared tier plays no part: a record declaring none relays" "$ROWS" "1"
rs_case rs-relay-folded '.rubric.verdict = "  stands " | .review.verdict = "Survives"'
assert_eq "a verdict spelled in another case still reads as the name it shows" "$ROWS" "1"

rs_case rs-relay-odd-values \
  '.rubric.samples = {"x": "llm-suspected"} | .source = {"url": {"tier": "not-found"}} | .excerpt = {"tier": "source-fetched-similar"}'
assert_eq "a record whose cell values are the wrong type still relays" "$ROWS" "1"
assert_contains "the panel size falls back to a question mark" "$BODY" "unanimous panel of ? samples"
for leaked in llm-suspected source-fetched-similar not-found; do
  assert_not_contains "a wrong-typed value never carries $leaked into the file" "$BODY" "$leaked"
done

rs_withheld "a split panel" rs-split '.rubric.unanimous = false'
rs_withheld "a panel verdict other than STANDS" rs-not-stands '.rubric.verdict = "MIXED"'
rs_withheld "a refuted finding" rs-vetoed '.review.verdict = "REFUTED"'
rs_withheld "a refutation outcome that is neither" rs-review-open '.review.verdict = "INCONCLUSIVE"'
rs_withheld "a judgment tier with no declared outcome" rs-no-outcome 'del(.rubric, .review)'
rs_withheld "a missing refutation block" rs-no-review 'del(.review)'
rs_withheld "a missing panel block" rs-no-rubric 'del(.rubric)'
rs_withheld "the rule id and class with no tier and no outcome" rs-bare 'del(.tier, .rubric, .review)'
rs_withheld "a unanimity that is a string" rs-string-unanimous '.rubric.unanimous = "true"'
rs_withheld "a unanimity that is a number" rs-number-unanimous '.rubric.unanimous = 1'
rs_withheld "a panel block that is not an object" rs-rubric-string '.rubric = "STANDS"'
rs_withheld "a refutation block that is a list" rs-review-list '.review = ["SURVIVES"]'
rs_withheld "a verdict that is a list" rs-verdict-list '.review.verdict = ["SURVIVES"]'
rs_withheld "a differently cased block key" rs-cased-key '.Rubric = .rubric | del(.rubric)'
rs_withheld "a class other than restated-fact" rs-wrong-class '.class = "paraphrase"'
rs_withheld "a missing class" rs-no-class 'del(.class)'
rs_withheld "a foreign plugin's rule id" rs-foreign-rule '.rule = "other/audit/rule-restated-upstream-fact"'
rs_withheld "a foreign plugin's rule id, another class and no tier" rs-foreign-rule-class \
  '.rule = "other/audit/rule-restated-upstream-fact" | .class = "paraphrase" | del(.tier)'

rs_withheld "the copy rule id under a fingerprint-confirmed tier" rs-copy-confirmed \
  '.rule = "attribution/audit/rule-verbatim-copy" | .tier = "fingerprint-confirmed"'
rs_withheld "the copy rule id and no tier" rs-copy-untiered \
  '.rule = "attribution/audit/rule-verbatim-copy" | del(.tier)'

write_report rs-copy-with-outcome.json "{
  \"counts\": {\"files\": 2},
  \"findings\": [{
    \"rule\": \"attribution/audit/rule-verbatim-copy\", \"file\": \"rc.md\",
    \"span\": {\"start_line\": 5}, \"class\": \"paraphrase\", \"tier\": \"llm-suspected\",
    \"rubric\": {\"samples\": 3, \"unanimous\": true, \"verdict\": \"STANDS\"},
    \"review\": {\"agents\": 1, \"verdict\": \"SURVIVES\"}
  }]
}"
emit_case rs-copy-with-outcome
assert_eq "a copy finding carrying a survived outcome is still withheld" \
  "$ROWS" "0"
assert_contains "and is counted as withheld" "$BODY" \
  "Withheld from the relay: 1 judgment"

jq --argjson rs "$RS_BASE" '.findings += [$rs]' "$REPORTS/full.json" >"$REPORTS/rs-mixed.json"
emit_case rs-mixed
assert_eq "the four relay rules give four rows" "$ROWS" "4"
assert_contains "the withheld count is unchanged by the new rule" "$BODY" \
  "Withheld from the relay: 2 judgment"
RS_ROW="$(grep '^| [0-9].*rule-restated-upstream-fact' "$CASE_OUT")"
RS_COPY_ROW="$(grep '^| [0-9].*rule-verbatim-copy' "$CASE_OUT")"
assert_match "the restated row ranks last" "$RS_ROW" '^\| 4 \|'
assert_contains "the copy row keeps Confidence high" "$RS_COPY_ROW" "| high |"
assert_contains "the copy row still names the fix flow" "$RS_COPY_ROW" '/attribution:audit fix'
assert_contains "the restated remedy is a pointer" "$RS_ROW" "a pointer at the point of use"
assert_contains "or a stamped record" "$RS_ROW" "stamped record (the decision in its own words, a pointer, an as-of date, an observable recheck trigger)"
assert_contains "and it says the row is report-only" "$RS_ROW" "Not auto-applicable: report-only"
assert_not_contains "the restated remedy never names the fix flow" "$RS_ROW" '/attribution:audit fix'
assert_not_contains "nor the sweep flow" "$RS_ROW" '/attribution:audit sweep'
assert_not_contains "nor a remediating invocation of any kind" "$RS_ROW" "remediated by"
assert_not_contains "and the stamp rows do not carry the restated remedy" \
  "$(grep '^| [0-9].*rule-stamp-expired' "$CASE_OUT")" "pointer at the point of use"

DUP="$OUTDIR/dup.md"
run --report "$REPORTS/full.json" --out "$DUP" >/dev/null 2>&1
run --report "$REPORTS/full.json" --out "$DUP" >/dev/null 2>&1
assert_file "a second write takes the -2 suffix" "$OUTDIR/dup-2.md"
run --report "$REPORTS/full.json" --out "$DUP" >/dev/null 2>&1
assert_file "a third write takes the -3 suffix" "$OUTDIR/dup-3.md"

BR="$OUTDIR/branch.md"
run --report "$REPORTS/full.json" --out "$BR" --branch 'no' >/dev/null 2>&1
assert_contains "a YAML-implicit-typed branch name is quoted" "$(cat "$BR")" 'branch: "no"'

BR2="$OUTDIR/branch2.md"
run --report "$REPORTS/full.json" --out "$BR2" --branch '#hash' >/dev/null 2>&1
assert_contains "a branch starting with a YAML indicator is quoted" "$(cat "$BR2")" 'branch: "#hash"'

write_report abs.json "{
  \"findings\": [
    {
      \"rule\": \"attribution/audit/rule-stamp-expired\",
      \"file\": \"$REPO/docs/page.md\",
      \"line\": 7,
      \"stamp_date\": \"2025-01-01\",
      \"window_days\": 180,
      \"days_over\": 100
    }
  ]
}"
emit_case abs

attribution_root_spelling_reaches_an_anchor() {
  local top alt
  top="$(git -C "$REPO" rev-parse --show-toplevel 2>/dev/null || true)"
  [[ -n "$top" ]] || return 1
  [[ "$top" == "$REPO" ]] && return 0
  alt="$(cd "$top" 2>/dev/null && pwd)" || return 1
  [[ "$alt" == "$REPO" ]]
}

if attribution_root_spelling_reaches_an_anchor; then
  assert_contains "an absolute path is relativized" "$BODY" "| docs/page.md:7 |"
  assert_not_contains "the repo root does not survive into Location" "$BODY" "$REPO/docs"
else
  skip "an absolute path is relativized" \
    'the fixture root has a third spelling git never reports, so no anchor names it'
  skip "the repo root does not survive into Location" \
    'the fixture root has a third spelling git never reports, so no anchor names it'
fi

assert_fails "an uncreatable destination directory exits non-zero" \
  bash "$EMIT" --report "$REPORTS/full.json" --out /proc/nope/deeper/x.md

OUT="$(run --report "$REPORTS/full.json" --out /proc/nope/deeper/x.md 2>&1)"
assert_not_contains "a failed write never claims it wrote" "$OUT" "wrote"

UNWRITABLE="$TEST_TMPDIR/unwritable"
mkdir -p "$UNWRITABLE"
chmod a-w "$UNWRITABLE"
if [[ ! -w "$UNWRITABLE" ]]; then
  assert_fails "an unwritable destination exits non-zero" \
    bash "$EMIT" --report "$REPORTS/full.json" --out "$UNWRITABLE/x.md"
else
  skip "an unwritable destination exits non-zero" \
    'this user ignores mode bits, so the destination stays writable'
fi
chmod u+w "$UNWRITABLE"

D1="$OUTDIR/det1.md"
D2="$OUTDIR/det2.md"
run --report "$REPORTS/full.json" --out "$D1" >/dev/null 2>&1
run --report "$REPORTS/full.json" --out "$D2" >/dev/null 2>&1
assert_eq "repeat runs differ only in their date line" \
  "$(diff <(grep -v '^date:' "$D1") <(grep -v '^date:' "$D2") >/dev/null && echo same)" "same"

printf '\nPassed: %s  Failed: %s  Host skips: %s\n' "$((CASE_NUM - FAILED))" "$FAILED" "$SKIPPED"
[[ "$FAILED" -eq 0 ]]
