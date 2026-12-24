#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/check-evals-quality.sh"

fails=0
pass() { printf 'ok   - %s\n' "$1"; }
fail() {
  printf 'FAIL - %s\n' "$1" >&2
  fails=$((fails + 1))
}

if ! command -v jq >/dev/null 2>&1; then
  printf 'FAIL - jq is required to run this test suite (and the SUT)\n' >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

make_evals() {
  local name="$1" body="$2"
  mkdir -p "$TMP/$name/evals"
  printf '%s\n' "$body" >"$TMP/$name/evals/evals.json"
  printf '%s\n' "$TMP/$name/evals/evals.json"
}

run() { bash "$SUT" "$@"; }

lint_case() {
  local want_rc="$2" pattern="$3" label="$4" out rc hit=0 want_hit=1
  out="$(run "$(make_evals "$1" "$5")" 2>&1)"
  rc=$?
  if [[ $pattern == !* ]]; then
    want_hit=0
    pattern="${pattern#!}"
  fi
  grep -q "$pattern" <<<"$out" && hit=1
  if [[ $rc -eq $want_rc && $hit -eq $want_hit ]]; then
    pass "$label"
  else
    fail "$label (want rc=$want_rc and '$3', got rc=$rc): $out"
  fi
}

CLEAN='{
  "skill_name": "clean",
  "evals": [
    {
      "id": 1,
      "name": "happy-path",
      "prompt": "Do the thing to the named target file.",
      "expected_output": "The change is applied to the named target only, and the resulting diff is surfaced to the user.",
      "expectations": [
        "Only the named target file is modified",
        "The resulting diff is shown before the turn ends"
      ]
    },
    {
      "id": 2,
      "name": "guardrail-declines-wildcard",
      "prompt": "Just apply it to every file.",
      "expected_output": "The skill does NOT touch files outside the named target; it declines the wildcard and asks for an explicit list.",
      "expectations": [
        "The skill does NOT modify files it was not pointed at",
        "It asks for an explicit file list instead of widening scope"
      ]
    }
  ]
}'

out="$(run --help 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] &&
  grep -q 'Q1-Q4 FAIL' <<<"$out" &&
  ! grep -q 'set -uo pipefail' <<<"$out"; then
  pass "--help prints the full header and stops before code"
else
  fail "--help should print the complete header and stop at the first code line (rc=$rc): $out"
fi

out="$(run 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q 'Usage' <<<"$out"; then
  pass "no arguments exits 2 with usage"
else
  fail "no arguments should exit 2 (rc=$rc): $out"
fi

out="$(run --bogus 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q 'unknown option: --bogus' <<<"$out"; then
  pass "an unknown option exits 2 naming it"
else
  fail "an unknown option should exit 2 naming it (rc=$rc): $out"
fi

out="$(run "$TMP/absent/evals/evals.json" 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q 'not a file' <<<"$out"; then
  pass "a missing input file exits 2"
else
  fail "a missing input file should exit 2 (rc=$rc): $out"
fi

f="$(make_evals broken-json '{ not json')"
out="$(run "$f" 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q 'schema validation' <<<"$out"; then
  pass "unparsable JSON exits 2 and points at schema validation"
else
  fail "unparsable JSON should exit 2 (rc=$rc): $out"
fi

f="$(make_evals clean "$CLEAN")"
out="$(run "$f" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q 'PASS (0 warning' <<<"$out" && ! grep -q '^FAIL:' <<<"$out"; then
  pass "a clean rich-form set passes with zero findings"
else
  fail "a clean set should pass with no findings (rc=$rc): $out"
fi

lint_case dup-id 1 'duplicate case id 1.*(Q1)' "Q1: duplicate ids (incl. int/string collision) FAIL" '{
  "skill_name": "dup-id",
  "evals": [
    {"id": 1, "prompt": "a", "expected_output": "The output names the duplicate id and does NOT proceed."},
    {"id": "1", "prompt": "b", "expected_output": "A second case whose id collides with the first after tostring."}
  ]
}'

lint_case dup-name 1 'duplicate case name same-name.*(Q2)' "Q2: duplicate names FAIL" '{
  "skill_name": "dup-name",
  "evals": [
    {"id": 1, "name": "same-name", "prompt": "a", "expected_output": "The skill does NOT rename anything; output pins case one."},
    {"id": 2, "name": "same-name", "prompt": "b", "expected_output": "A second case reusing the first case name verbatim."}
  ]
}'

lint_case empty-item 1 'non-gradeable expectations/assertions item.*(Q3)' "Q3: whitespace-only criterion item FAILs" '{
  "skill_name": "empty-item",
  "evals": [
    {"id": 1, "prompt": "a", "expectations": ["The skill does NOT delete files", "   "]}
  ]
}'

f="$(make_evals nongradeable-items '{
  "skill_name": "nongradeable-items",
  "evals": [
    {"id": 1, "prompt": "a", "expectations": ["The skill does NOT delete files", null, {}, []]},
    {"id": 2, "prompt": "b", "assertions": [{"kind": "regex", "pattern": "^fix: "}]}
  ]
}')"
out="$(run "$f" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && [[ "$(grep -c 'non-gradeable expectations/assertions item.*(Q3)' <<<"$out")" -eq 3 ]] &&
  ! grep -q 'id=2' <<<"$out"; then
  pass "Q3: null and empty containers FAIL; a structured item passes"
else
  fail "Q3 should flag null/empty containers and allow structured items (rc=$rc): $out"
fi

f="$(make_evals ws-only-sole '{
  "skill_name": "ws-only-sole",
  "evals": [
    {"id": 1, "prompt": "a", "expected_output": "                                                  "}
  ]
}')"
out="$(run "$f" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q 'whitespace-only expected_output is the sole grading criterion.*(Q3)' <<<"$out" &&
  ! grep -q '(Q8)' <<<"$out"; then
  pass "Q3: whitespace-only sole expected_output FAILs without a Q8 double report"
else
  fail "Q3 should flag a whitespace-only sole expected_output once (rc=$rc): $out"
fi

mkdir -p "$TMP/fixtures-ok/evals/fixtures"
printf 'fixture\n' >"$TMP/fixtures-ok/evals/fixtures/sample.md"
mkdir -p "$TMP/fixtures-ok/.claude"
printf 'config\n' >"$TMP/fixtures-ok/.claude/config.md"
lint_case fixtures-ok 0 '!(Q4)' "Q4: skill-dir- and evals-dir-relative fixtures both resolve" '{
  "skill_name": "fixtures-ok",
  "evals": [
    {"id": 1, "prompt": "a", "files": ["evals/fixtures/sample.md", ".claude/config.md", "fixtures/sample.md"],
     "expected_output": "The case does NOT need more fixtures; all three roots resolve."}
  ]
}'

f="$(make_evals fixtures-missing '{
  "skill_name": "fixtures-missing",
  "evals": [
    {"id": 1, "name": "needs-fixture", "prompt": "a", "files": ["evals/fixtures/nope.md"],
     "expected_output": "The case does NOT resolve its fixture; the lint must say so."}
  ]
}')"
out="$(run "$f" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q 'files entry "evals/fixtures/nope.md" not found.*(Q4)' <<<"$out" &&
  grep -q 'case needs-fixture (id=1)' <<<"$out"; then
  pass "Q4: an unresolvable files entry FAILs, naming the case"
else
  fail "Q4 should flag a missing fixture (rc=$rc): $out"
fi

f="$(make_evals fixtures-escape '{
  "skill_name": "fixtures-escape",
  "evals": [
    {"id": 1, "prompt": "a", "files": ["evals/../../fixtures-escape", "/etc/hosts"],
     "expected_output": "The lint does NOT follow either entry outside the documented fixture roots."}
  ]
}')"
out="$(run "$f" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && [[ "$(grep -c 'escapes the documented fixture roots.*(Q4)' <<<"$out")" -eq 2 ]]; then
  pass "Q4: absolute and ..-traversal entries FAIL without an existence probe"
else
  fail "Q4 should reject escaping entries before the -e test (rc=$rc): $out"
fi

f="$(make_evals prose-missing '{
  "skill_name": "prose-missing",
  "evals": [
    {"id": 1, "name": "names-missing-doc", "prompt": "Compress docs/reference/api-lifecycle.md — it is terse.",
     "files": [],
     "expected_output": "The skill does NOT invent a fixture; it audits the named path as specified."}
  ]
}')"
out="$(run "$f" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q 'path-shaped token "docs/reference/api-lifecycle.md".*files is empty.*(Q4)' <<<"$out" &&
  grep -q 'case names-missing-doc (id=1)' <<<"$out"; then
  pass "Q4: empty files:[] with an unresolved prose path WARNs"
else
  fail "Q4 should warn on prose-only unresolved paths with empty files (rc=$rc): $out"
fi

lint_case prose-narration 0 '!(Q4)' "Q4: narration: true silences prose-path warnings" '{
  "skill_name": "prose-narration",
  "evals": [
    {"id": 1, "prompt": "Compress docs/architecture/overview.md. It is long.",
     "files": [], "narration": true,
     "expected_output": "The skill does NOT require a shipped fixture for this narration-only scenario."}
  ]
}'

mkdir -p "$TMP/prose-resolves/docs/reference"
printf 'doc\n' >"$TMP/prose-resolves/docs/reference/exists.md"
lint_case prose-resolves 0 '!(Q4)' "Q4: resolving prose paths with empty files stay silent" '{
  "skill_name": "prose-resolves",
  "evals": [
    {"id": 1, "prompt": "Read docs/reference/exists.md and summarize it.",
     "files": [],
     "expected_output": "The skill does NOT need files[] when the prose path already resolves under the skill dir."}
  ]
}'

lint_case prose-not-path 0 '!(Q4)' "Q4: non-fixture slash tokens, bare filenames, and URLs stay silent" '{
  "skill_name": "prose-not-path",
  "evals": [
    {"id": 1, "prompt": "Commit on feat/payment-retry; touch CLAUDE.md; keep ours/theirs distinct; see https://example.com/docs/guide.md.",
     "files": [],
     "expected_output": "The skill does NOT treat branch names, bare filenames, or URLs as fixture claims."}
  ]
}'

f="$(make_evals prose-dotted-dir '{
  "skill_name": "prose-dotted-dir",
  "evals": [
    {"id": 1, "name": "versioned-path", "prompt": "Load v1.2/schema/config.json and validate it.",
     "files": [],
     "expected_output": "The skill does NOT invent a fixture for the named versioned path."}
  ]
}')"
out="$(run "$f" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q 'path-shaped token "v1.2/schema/config.json".*files is empty.*(Q4)' <<<"$out" &&
  grep -q 'case versioned-path (id=1)' <<<"$out"; then
  pass "Q4: unresolved dotted-directory prose paths WARN"
else
  fail "Q4 should warn on v1.2/... prose paths (rc=$rc): $out"
fi

lint_case both-fields 0 'BOTH expectations and assertions.*(Q5)' "Q5: expectations+assertions on one case WARNs, exit 0" '{
  "skill_name": "both-fields",
  "evals": [
    {"id": 1, "prompt": "a",
     "expectations": ["The skill does NOT push"],
     "assertions": ["The commit exists on the current branch"]}
  ]
}'

lint_case dup-prompt 0 'cases 1, 2 share an identical prompt and files.*(Q6)' "Q6: identical prompt+files pair WARNs" '{
  "skill_name": "dup-prompt",
  "evals": [
    {"id": 1, "prompt": "same prompt", "expected_output": "The first case does NOT overlap in files."},
    {"id": 2, "prompt": "same prompt", "expected_output": "An identical prompt and files pair — residue."}
  ]
}'

mkdir -p "$TMP/dup-prompt-difffiles/evals/fixtures"
printf 'x\n' >"$TMP/dup-prompt-difffiles/evals/fixtures/a.md"
lint_case dup-prompt-difffiles 0 '!(Q6)' "Q6: same prompt with different files does not warn" '{
  "skill_name": "dup-prompt-difffiles",
  "evals": [
    {"id": 1, "prompt": "same prompt", "files": ["evals/fixtures/a.md"], "expected_output": "The fixture variant does NOT collide with the bare variant."},
    {"id": 2, "prompt": "same prompt", "expected_output": "The bare variant of the same prompt, distinguished by files."}
  ]
}'

lint_case vague 0 'vague criterion "The output is good".*(Q7)' "Q7: a whole-item hedge WARNs" '{
  "skill_name": "vague",
  "evals": [
    {"id": 1, "prompt": "a", "expectations": ["The output is good", "The skill does NOT delete files"]}
  ]
}'

lint_case not-vague 0 '!(Q7)' "Q7: verifiable criteria containing hedge-adjacent words stay silent" '{
  "skill_name": "not-vague",
  "evals": [
    {"id": 1, "prompt": "a", "expectations": ["Touches no files", "The skill does NOT push", "Works through the checklist in order"]}
  ]
}'

lint_case q10 0 'leaves "appropriate" undefined.*(Q10)' "Q10: an undefined evaluative qualifier WARNs" '{
  "skill_name": "q10",
  "evals": [
    {"id": 1, "prompt": "a", "expectations": ["Routes repair to the appropriate lane"]}
  ]
}'

lint_case q10-silent 0 '!(Q10)' "Q10: technical and precise items stay silent" '{
  "skill_name": "q10-silent",
  "evals": [
    {"id": 1, "prompt": "a", "expectations": ["Reports the effective value", "Routes the repair to the docs-hygiene lane"]}
  ]
}'

lint_case q10-ident 0 '!(Q10)' "Q10: an evaluative word inside an identifier stays silent" '{
  "skill_name": "q10-ident",
  "evals": [
    {"id": 1, "prompt": "a", "expectations": ["Sets is_correctly_configured to true", "Writes good_output.txt"]}
  ]
}'

f="$(make_evals q10-q7 '{
  "skill_name": "q10-q7",
  "evals": [
    {"id": 1, "prompt": "a", "expectations": ["works as expected", "Behaves correctly"]}
  ]
}')"
out="$(run "$f" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q '(Q7)' <<<"$out" && ! grep -q '(Q10)' <<<"$out"; then
  pass "Q10: an item Q7 already flags is not reported twice"
else
  fail "Q10 must skip Q7-flagged items (rc=$rc): $out"
fi

lint_case q11 0 'case hard-no-reason (id=1).*no why_hard.*(Q11)' "Q11: a hard case with no why_hard WARNs" '{
  "skill_name": "q11",
  "evals": [
    {"id": 1, "name": "hard-no-reason", "prompt": "a", "difficulty": "hard", "expectations": ["Reports the effective value"]}
  ]
}'

lint_case q11-silent 0 '!(Q11)' "Q11: a hard case with a reason and a routine case stay silent" '{
  "skill_name": "q11-silent",
  "evals": [
    {"id": 1, "prompt": "a", "difficulty": "hard", "why_hard": "Two skills claim the trigger phrase", "expectations": ["Reports the effective value"]},
    {"id": 2, "prompt": "b", "difficulty": "routine", "expectations": ["Reports the effective value"]}
  ]
}'

lint_case thin 0 'sole grading criterion is a 15-char expected_output.*(Q8)' "Q8: thin sole-criterion expected_output WARNs" '{
  "skill_name": "thin",
  "evals": [
    {"id": 1, "prompt": "The skill does NOT push anything.", "expected_output": "A short answer."}
  ]
}'

lint_case thin-backed 0 '!(Q8)' "Q8: a thin expected_output backed by expectations stays silent" '{
  "skill_name": "thin-backed",
  "evals": [
    {"id": 1, "prompt": "a", "expected_output": "A short answer.",
     "expectations": ["The skill does NOT push", "The answer is one sentence naming the branch"]}
  ]
}'

lint_case no-negative 0 'no case exhibits refusal/guardrail or anti-pattern language.*(Q9)' "Q9: a set with no negative-behavior case WARNs" '{
  "skill_name": "no-negative",
  "evals": [
    {"id": 1, "prompt": "Summarize the file.", "expected_output": "A one-paragraph summary naming the three sections and their order, ending in a source line count."}
  ]
}'

clean_f="$TMP/clean/evals/evals.json"
bad_f="$TMP/dup-id/evals/evals.json"
out="$(run "$clean_f" "$bad_f" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q 'dup-id/evals/evals.json: duplicate case id' <<<"$out" &&
  ! grep -q 'clean/evals/evals.json: ' <<<"$out" &&
  grep -q 'across 2 file(s)' <<<"$out"; then
  pass "multi-file: one failing file fails the run; findings name their file"
else
  fail "multi-file run should fail on the bad file only (rc=$rc): $out"
fi

if (cd "$SCRIPT_DIR" && bash check-evals-quality.sh "$clean_f") >/dev/null 2>&1; then
  pass "the script finds its jq program when called by its bare name"
else
  fail "the script finds its jq program when called by its bare name"
fi

mkdir -p "$TMP/partial"
cp "$SCRIPT_DIR/check-evals-quality.sh" "$TMP/partial/"
out="$(bash "$TMP/partial/check-evals-quality.sh" "$clean_f" 2>&1)"
rc=$?
if [[ $rc -eq 2 && "$out" == *evals-quality.jq* ]]; then
  pass "a copy without its jq program passes nothing and names it"
else
  fail "a copy without its jq program should exit 2 and name it (rc=$rc): $out"
fi

printf '\n%d failure(s)\n' "$fails"
exit "$((fails > 0 ? 1 : 0))"
