#!/usr/bin/env bash
# test-scope: plugins/source-control/.claude-plugin/plugin.json scripts/plan-test-lanes.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/prep-warnings.sh"

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

# shellcheck source=../../babysit-prs/scripts/babysit-python.sh
source "$SCRIPT_DIR/../../babysit-prs/scripts/babysit-python.sh"
_babysit_probe_python py -3 || _babysit_probe_python python3 || _babysit_probe_python python ||
  skip_suite "no Python 3.11+ interpreter"

TEST_TMPDIR="$(native_mktemp_dir)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
REPO="$TEST_TMPDIR/repo"

g() { git -C "$REPO" -c user.name=test -c user.email=test@example.com "$@"; }

write() {
  mkdir -p "$(dirname "$REPO/$1")"
  printf '%s\n' "${@:2}" >"$REPO/$1"
}

git init -q "$REPO"
g symbolic-ref HEAD refs/heads/main
write plugins/p/skills/s/SKILL.md "# s" "one" "two"
write plugins/p/skills/s/evals/evals.json "{}"
write plugins/p/agents/a.md "# a" "one" "two"
write plugins/p/.claude-plugin/plugin.json '{"name": "p"}'
write .github/scripts/pr-unblock/thread-scope.mjs "export {};"
write .github/scripts/pr-merge/gate-check.mjs "export {};"
write docs/conventions/pr-pipeline.yaml "merge:" "  diff-check:" '    denied-paths: ["notes/**"]' \
  "    floor-paths:" '      - glob: ".github/scripts/pr-merge/gate-check.mjs"' "        class: trust"
write notes/n.md "n"
write README.md "readme"
g add -A
g commit -q -m base

branch() {
  g checkout -q -f main
  g clean -fdq
  g checkout -q -b "$1"
}

commit() {
  g add -A
  g commit -q -m "$1"
}

run() { bash "$SCRIPT" --dir "$REPO" --base main; }

branch skill-cut
write plugins/p/skills/s/SKILL.md "# s" "one"
commit cut
out=$(run)
assert_exit "a skill cut is still a read" 0 "$?"
assert_contains "a skill cut with no eval change warns, naming the file" "$out" \
  "skill-cut plugins/p/skills/s/SKILL.md:"
assert_contains "the warning names the eval home" "$out" "plugins/p/skills/s/evals/"

branch skill-cut-with-evals
write plugins/p/skills/s/SKILL.md "# s" "one"
write plugins/p/skills/s/evals/evals.json '{"evals": []}'
commit cut
out=$(run)
assert_exit "the same cut with an eval change exits 0" 0 "$?"
assert_not_contains "the same cut with an eval change does not warn" "$out" "skill-cut"

branch skill-cut-deleting-evals
write plugins/p/skills/s/SKILL.md "# s" "one"
g rm -q plugins/p/skills/s/evals/evals.json
commit cut
assert_contains "a cut whose eval change is a deletion still warns" "$(run)" \
  "skill-cut plugins/p/skills/s/SKILL.md:"

branch workflow
write .github/scripts/pr-merge/gate-check.mjs "export {};" "// edited"
write .github/scripts/pr-unblock/thread-scope.mjs "export {};" "// edited"
commit workflow
out=$(run)
assert_contains "an edit to a gate-class floor file warns, naming the file" "$out" \
  "protected-path .github/scripts/pr-merge/gate-check.mjs:"
assert_contains "the warning names the floor glob" "$out" \
  "high-path:.github/scripts/pr-merge/gate-check.mjs"
assert_not_contains "an enforcement-class file a lane clears does not warn" "$out" \
  "protected-path .github/scripts/pr-unblock/thread-scope.mjs"

branch neither
write README.md "readme" "more"
commit readme
out=$(run)
assert_exit "a branch touching neither exits 0" 0 "$?"
assert_silent "a branch touching neither prints nothing" "$out"

branch corpus-trigger-workflow
write config/source-control.yaml \
  "corpus_trigger_patterns:" \
  '  - pattern: ".github/workflows/pr-require-checks.yml"' \
  '    reason: "pr-require-checks workflow triggers whole-corpus CI"' \
  '  - pattern: ".github/actions/pr-require-checks/select-tests/action.yml"' \
  '    reason: "select-tests action triggers whole-corpus CI"' \
  '  - pattern: ".github/capabilities/pr-checks/plan-test-lanes.ts"' \
  '    reason: "plan-test-lanes capability triggers whole-corpus CI"'
commit corpus-config
g checkout -q -b corpus-trigger-workflow-child
write .github/workflows/pr-require-checks.yml "name: PR Require Checks"
write .github/workflows/pr-scan-dependencies.yml "name: PR Scan Dependencies"
write .github/actions/pr-require-checks/select-tests/action.yml "name: Select Tests"
write .github/actions/pr-require-checks/lint-repo/action.yml "name: Lint Repo"
write .github/capabilities/pr-checks/plan-test-lanes.ts "export {};"
write .github/capabilities/pr-checks/fixtures/run-50739154248-needs.json "{}"
write .python-version "3.12"
write package.json '{"name":"repo"}'
commit corpus-triggers
assert_not_contains "a repository without the lane planner gets no corpus-trigger" "$(bash "$SCRIPT" --dir "$REPO" --base corpus-trigger-workflow)" "corpus-trigger"
write scripts/plan-test-lanes.sh "plan"
commit lane-planner
out=$(bash "$SCRIPT" --dir "$REPO" --base corpus-trigger-workflow)
assert_exit "corpus triggers still exit 0" 0 "$?"
assert_contains "pr-require-checks workflow edit emits corpus-trigger" "$out" "corpus-trigger .github/workflows/pr-require-checks.yml:"
assert_not_contains "unrelated workflow does not emit corpus-trigger" "$out" "corpus-trigger .github/workflows/pr-scan-dependencies.yml:"
assert_contains "select-tests action emits corpus-trigger" "$out" "corpus-trigger .github/actions/pr-require-checks/select-tests/action.yml:"
assert_not_contains "non-test pr-require-checks action does not emit corpus-trigger" "$out" "corpus-trigger .github/actions/pr-require-checks/lint-repo/action.yml:"
assert_contains "plan-test-lanes capability emits corpus-trigger" "$out" "corpus-trigger .github/capabilities/pr-checks/plan-test-lanes.ts:"
assert_not_contains "pr-checks fixture does not emit corpus-trigger" "$out" "corpus-trigger .github/capabilities/pr-checks/fixtures/run-50739154248-needs.json:"
assert_contains ".python-version emits corpus-trigger" "$out" "corpus-trigger .python-version:"
assert_contains "package.json emits corpus-trigger" "$out" "corpus-trigger package.json:"

branch corpus-trigger-flush-and-comments
write config/source-control.yaml \
  "corpus_trigger_patterns: # trailing comment on section key" \
  '- pattern: "tools/custom-*.py" # trailing comment on pattern' \
  '  reason: "custom tool triggers full corpus" # trailing comment on reason' \
  "- pattern: 'docs/hash # name.txt' # hash inside single quotes" \
  '  reason: "hash pattern triggers full corpus"'
commit flush-config
g checkout -q -b corpus-trigger-flush-child
write scripts/plan-test-lanes.sh "plan"
write tools/custom-check.py "pass"
write "docs/hash # name.txt" "hi"
commit flush-changes
out=$(bash "$SCRIPT" --dir "$REPO" --base corpus-trigger-flush-and-comments)
assert_exit "flush-indent and trailing-comment corpus config exits 0" 0 "$?"
assert_contains "flush-indent list item matches configured pattern" "$out" "corpus-trigger tools/custom-check.py: custom tool triggers full corpus"
assert_contains "quoted value preserves hash while stripping trailing comment" "$out" "corpus-trigger docs/hash # name.txt: hash pattern triggers full corpus"

branch corpus-trigger-bad-yaml
write config/source-control.yaml \
  "corpus_trigger_patterns:" \
  '  - [unclosed'
commit bad-source-control-yaml
g checkout -q -b corpus-trigger-bad-yaml-child
write scripts/plan-test-lanes.sh "plan"
write .python-version "3.12"
commit bad-yaml-changes
out=$(bash "$SCRIPT" --dir "$REPO" --base corpus-trigger-bad-yaml)
assert_exit "unparsable source-control.yaml still exits 0" 0 "$?"
assert_contains "unparsable source-control.yaml emits a diagnostic note" "$out" "note: config/source-control.yaml could not be parsed"
assert_contains "built-in corpus triggers still match on parse error" "$out" "corpus-trigger .python-version:"

REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -n "$REPO_ROOT" && -f "$REPO_ROOT/scripts/plan-test-lanes.sh" ]]; then
  parity_out=$(
    babysit_python - "$SCRIPT_DIR/prep_warnings.py" "$REPO_ROOT/scripts/plan-test-lanes.sh" "$REPO_ROOT" <<'PY'
import importlib.util, pathlib, re, sys
spec = importlib.util.spec_from_file_location("prep_warnings", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
plan_text = open(sys.argv[2], encoding="utf-8").read()
repo_root = pathlib.Path(sys.argv[3])
expected = set()
lines = plan_text.splitlines()
for idx, line in enumerate(lines):
    m = re.match(r"^[ \t]*([^#\n]+?)\)[ \t]*(whole(?:_bash|_python|_node)?=1|python_pin=1|node_pin=1)[ \t]*;;", line)
    if m:
        for pat in m.group(1).split("|"):
            expected.add(pat.strip())
        continue
    m_multi = re.match(r"^[ \t]*([^#\n]+?)\)[ \t]*$", line)
    if m_multi and idx + 1 < len(lines) and re.match(r"^[ \t]*(whole(?:_bash|_python|_node)?=1|python_pin=1|node_pin=1)(?![A-Za-z0-9_])", lines[idx + 1]):
        for pat in m_multi.group(1).split("|"):
            expected.add(pat.strip())
defaults = {pat for pat, _ in mod.CORPUS_TRIGGER_PATTERNS}
sibling_defaults = [pat for pat in defaults if pat.startswith("plugins/")]
if sibling_defaults:
    print(f"SIBLING DEFAULTS: {sibling_defaults}")
    sys.exit(1)
patterns, notes = mod.configured_corpus_triggers(repo_root=repo_root)
if notes:
    print(f"CONFIG NOTES: {notes}")
    sys.exit(1)
configured = {pat for pat, _ in patterns}
actual = defaults | configured
if actual != expected:
    print(f"MISMATCH actual={sorted(actual)} expected={sorted(expected)}")
    sys.exit(1)
print(f"OK {len(actual)}")
PY
  )
  assert_exit "CORPUS_TRIGGER_PATTERNS + repo config matches scripts/plan-test-lanes.sh case arms" 0 "$?"
  assert_contains "parity reports matching pattern count" "$parity_out" "OK 22"
fi

branch skill-add
write plugins/p/skills/t/SKILL.md "# t"
write plugins/p/skills/s/SKILL.md "# s" "one" "two" "three"
commit add
out=$(run)
assert_exit "an added skill exits 0" 0 "$?"
assert_silent "an added skill and an added line do not warn" "$out"

branch agent-cut
write plugins/p/agents/a.md "# a"
commit cut
assert_contains "an agent cut with no plugin eval change warns" "$(run)" \
  "skill-cut plugins/p/agents/a.md:"
write plugins/p/evals/case/eval.json "{}"
commit evals
out=$(run)
assert_exit "an agent cut with a plugin eval change exits 0" 0 "$?"
assert_not_contains "an agent cut with a plugin eval change does not warn" "$out" "skill-cut"

branch uncommitted
write plugins/p/skills/s/SKILL.md "# s"
write notes/new.md "new"
out=$(run)
assert_contains "an uncommitted cut counts" "$out" "skill-cut plugins/p/skills/s/SKILL.md:"
assert_contains "an untracked file under a configured denied path warns" "$out" \
  "protected-path notes/new.md: the guarded merge holds it for a person (high-path:notes/**)"
out=$(bash "$SCRIPT" --dir "$REPO/plugins" --base main)
assert_contains "run from a subdirectory, an untracked file elsewhere still warns" "$out" \
  "protected-path notes/new.md:"

branch unsafe-path
write "plugins/p/my file.md" "x"
commit unsafe
assert_contains "a path with an unsafe segment warns with the merge's unsafe-path code" "$(run)" \
  "protected-path plugins/p/my file.md: the guarded merge holds it for a person (high-path:**)"

branch manifest
write plugins/p/.claude-plugin/plugin.json '{"name": "p", "version": "1.0.0"}'
commit manifest
assert_contains "a plugin manifest change warns" "$(run)" \
  "protected-path plugins/p/.claude-plugin/plugin.json:"

branch unreadable-config
write docs/conventions/pr-pipeline.yaml "merge:" "  diff-check:" '    denied-paths: ["notes/**"'
commit config
g checkout -q -b unreadable-child
write notes/n.md "changed"
commit notes
out=$(bash "$SCRIPT" --dir "$REPO" --base unreadable-config)
assert_exit "an unreadable pipeline file is still a read" 0 "$?"
assert_contains "an unreadable pipeline file is reported" "$out" \
  "merge.diff-check.denied-paths not checked"
assert_not_contains "no configured path matches when it is unread" "$out" "protected-path notes/n.md"

branch bad-floor-config
write docs/conventions/pr-pipeline.yaml "merge:" "  diff-check:" "    floor-paths:" '      - "x/**"'
commit bad-floor
g checkout -q -b bad-floor-child
write .github/scripts/pr-merge/gate-check.mjs "export {};" "// edited"
commit gate-check
out=$(bash "$SCRIPT" --dir "$REPO" --base bad-floor-config)
assert_contains "a floor-paths row the merge refuses is reported" "$out" \
  "only the built-in floor is matched"
assert_not_contains "a refused row adds nothing to the floor" "$out" \
  "protected-path .github/scripts/pr-merge/gate-check.mjs"

bash "$SCRIPT" --dir "$REPO" >/dev/null 2>&1
assert_exit "a missing --base exits 1" 1 "$?"
bash "$SCRIPT" --dir "$REPO" --base -x >/dev/null 2>&1
assert_exit "a --base that reads as an option exits 1" 1 "$?"
bash "$SCRIPT" --dir "$REPO" --base no-such-ref >/dev/null 2>&1
assert_exit "a base that does not resolve exits 2" 2 "$?"

[[ $FAILED -eq 0 ]] || exit 1
