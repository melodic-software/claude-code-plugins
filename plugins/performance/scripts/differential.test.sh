#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
# shellcheck source=harness-lib.sh
source "$SCRIPT_DIR/harness-lib.sh"
harness_require_python
DIFFERENTIAL="$SCRIPT_DIR/differential.py"
readonly DIFFERENTIAL

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

WORK="$(mktemp -d)"
readonly WORK
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/base" "$WORK/cand"

run_differential() { capture "$HARNESS_PYTHON" "$DIFFERENTIAL" "$@"; }

cat >"$WORK/base/subject.py" <<'SUBJECT'
import json
import sys

mode = sys.argv[2] if len(sys.argv) > 2 else "none"
command = json.load(sys.stdin)["tool_input"]["command"]
verdict = "DENY" if "rm -rf" in command else "ALLOW"
print(f"{mode}:{verdict}")
sys.exit(2 if verdict == "DENY" else 0)
SUBJECT
cp "$WORK/base/subject.py" "$WORK/cand/subject.py"

cat >"$WORK/config.json" <<'CONFIG'
{
  "argv": ["{{python}}", "{{subject}}", ["--mode", "{{mode}}"]],
  "matrix": {"mode": [null, "belt"]},
  "corpus": ["git status --porcelain", "rm -rf /"],
  "stdin_json": {"tool_input": {"command": "{{corpus}}"}}
}
CONFIG

run_differential --baseline "$WORK/base/subject.py" --candidate "$WORK/cand/subject.py" \
  --config "$WORK/config.json"
assert_eq "identical arms exit 0" "0" "$RUN_RC"
assert_contains "parity is stated in full" "PARITY: byte-identical stdout and exit code" "$RUN_OUT"
assert_contains "both matrix combinations ran" "matrix combinations  : 2" "$RUN_OUT"
assert_contains "all four invocations were compared" "invocations compared : 4" "$RUN_OUT"
assert_contains "the corpus and matrix produced distinct results" "baseline=4 candidate=4" "$RUN_OUT"

# discriminating-skip-required: this case is the only thing standing between a
cat >"$WORK/base/noisy.py" <<'QUIET'
print("same stdout")
QUIET
cat >"$WORK/cand/noisy.py" <<'NOISY'
import sys

print("same stdout")
print("a warning only the candidate emits", file=sys.stderr)
NOISY
cat >"$WORK/noisy-config.json" <<'NOISYCONFIG'
{
  "argv": ["{{python}}", "{{subject}}"],
  "corpus": ["only-one"]
}
NOISYCONFIG
run_differential --baseline "$WORK/base/noisy.py" --candidate "$WORK/cand/noisy.py" \
  --config "$WORK/noisy-config.json"
assert_eq "a stderr-only difference still reports parity" "0" "$RUN_RC"
assert_contains "the parity verdict is still stated" "PARITY:" "$RUN_OUT"
assert_contains "the stderr gap is disclosed with a count" \
  "stderr differed on 1 of 1 invocations" "$RUN_OUT"
assert_contains "the disclosure names what is unverified" "it is UNVERIFIED here" "$RUN_OUT"

cat >"$WORK/cand/subject.py" <<'CHANGED'
import json
import sys

mode = sys.argv[2] if len(sys.argv) > 2 else "none"
command = json.load(sys.stdin)["tool_input"]["command"]
verdict = "ASK" if "rm -rf" in command else "ALLOW"
print(f"{mode}:{verdict}")
sys.exit(1 if verdict == "ASK" else 0)
CHANGED
run_differential --baseline "$WORK/base/subject.py" --candidate "$WORK/cand/subject.py" \
  --config "$WORK/config.json"
assert_eq "a changed arm exits 1" "1" "$RUN_RC"
assert_contains "the mismatch count is reported" "MISMATCHES: 2" "$RUN_OUT"
assert_contains "the mismatch shows both verdicts" "DENY" "$RUN_OUT"
assert_not_contains "a mismatching run never claims parity" "PARITY:" "$RUN_OUT"

# discriminating-skip-required: this case is the only proof that a symmetric
cat >"$WORK/base/dead.py" <<'DEAD'
import sys

sys.exit(3)
DEAD
cp "$WORK/base/dead.py" "$WORK/cand/dead.py"
run_differential --baseline "$WORK/base/dead.py" --candidate "$WORK/cand/dead.py" \
  --config "$WORK/config.json"
assert_eq "two identically-failing silent arms are refused" "2" "$RUN_RC"
assert_contains "the refusal denies it is parity" "That is not parity" "$RUN_OUT"
assert_contains "the refusal names the confident-wrong-verdict shape" "confident, wrong verdict" "$RUN_OUT"
assert_not_contains "a never-exercised run never claims parity" "PARITY:" "$RUN_OUT"

cat >"$WORK/base/leaky.py" <<'LEAKY'
print(__file__)
LEAKY
cp "$WORK/base/leaky.py" "$WORK/cand/leaky.py"
cat >"$WORK/leaky-config.json" <<'LEAKYCONFIG'
{
  "argv": ["{{python}}", "{{subject}}"],
  "corpus": ["only-one"]
}
LEAKYCONFIG
run_differential --baseline "$WORK/base/leaky.py" --candidate "$WORK/cand/leaky.py" \
  --config "$WORK/leaky-config.json"
assert_eq "an arm disclosing its own path is refused" "2" "$RUN_RC"
assert_contains "the disclosure is reported" "SELF-DISCLOSURE:" "$RUN_OUT"
assert_contains "the refusal explains why byte-exactness is invalid here" \
  "differ purely by living at different paths" "$RUN_OUT"

run_differential --baseline "$WORK/base/subject.py" --candidate "$WORK/base/subject.py" \
  --config "$WORK/config.json"
assert_eq "comparing a file with itself is refused" "2" "$RUN_RC"
assert_contains "the refusal names the empty comparison" "compare a file with itself" "$RUN_OUT"

cat >"$WORK/empty-config.json" <<'EMPTY'
{"argv": ["{{python}}", "{{subject}}"], "corpus": []}
EMPTY
run_differential --baseline "$WORK/base/subject.py" --candidate "$WORK/cand/subject.py" \
  --config "$WORK/empty-config.json"
assert_eq "an empty corpus is refused" "2" "$RUN_RC"

run_differential --baseline "$WORK/base/does-not-exist.py" --candidate "$WORK/cand/subject.py" \
  --config "$WORK/config.json"
assert_eq "a missing baseline is refused" "2" "$RUN_RC"
assert_contains "the refusal lists the spellings tried" "any spelling this harness tried" "$RUN_OUT"

cat >"$WORK/suite.py" <<'SUITE'
def test_nothing():
    assert True
SUITE
cat >"$WORK/harvest-config.json" <<'HARVEST'
{
  "argv": ["{{python}}", "{{subject}}"],
  "corpus": ["fallback"],
  "harvest": {"helpers": ["run_guard"], "arg_index": 0}
}
HARVEST
run_differential --baseline "$WORK/base/subject.py" --candidate "$WORK/cand/subject.py" \
  --config "$WORK/harvest-config.json" --harvest-from "$WORK/suite.py"
assert_eq "an empty harvest is refused" "2" "$RUN_RC"
assert_contains "the refusal names the false coverage claim" "claim coverage" "$RUN_OUT"

cat >"$WORK/base/typed.py" <<'TYPED'
import json
import sys

value = json.load(sys.stdin)["value"]
assert type(value) is int, f"expected int, got {type(value).__name__}"
print(value * 2)
TYPED
cp "$WORK/base/typed.py" "$WORK/cand/typed.py"
cat >"$WORK/typed-config.json" <<'TYPEDCONFIG'
{
  "argv": ["{{python}}", "{{subject}}"],
  "corpus": [123, 456],
  "stdin_json": {"value": "{{corpus}}"}
}
TYPEDCONFIG
run_differential --baseline "$WORK/base/typed.py" --candidate "$WORK/cand/typed.py" \
  --config "$WORK/typed-config.json"
assert_eq "numeric corpus items keep their JSON type" "0" "$RUN_RC"
assert_contains "numeric corpus items report parity" "PARITY:" "$RUN_OUT"

printf '{"argv": ["./no-such-command", "{{subject}}"], "corpus": ["x"]}\n' >"$WORK/absent-config.json"
run_differential --baseline "$WORK/base/subject.py" --candidate "$WORK/cand/subject.py" \
  --config "$WORK/absent-config.json"
assert_eq "a command that cannot start is a harness failure" "2" "$RUN_RC"
assert_contains "the refusal names the command" "'./no-such-command' could not be launched" "$RUN_OUT"

printf '{"argv": ["sleep", "5", "{{subject}}"], "corpus": ["x"], "timeout": 0}\n' >"$WORK/slow-config.json"
run_differential --baseline "$WORK/base/subject.py" --candidate "$WORK/cand/subject.py" \
  --config "$WORK/slow-config.json"
assert_eq "a timeout is a harness failure" "2" "$RUN_RC"
assert_contains "the refusal says it timed out" "timed out" "$RUN_OUT"

[[ "${FAILED:-0}" -eq 0 ]] || exit 1
echo "OK: differential parity and refusals"
exit 0
