#!/usr/bin/env bash
# test-scope: tsconfig.json .github/standards/tsconfig/tsconfig.json plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/skills/plugin-eval/scripts/suite_refs.py plugins/evals/skills/plugin-eval/scripts/eval_visibility.py plugins/evals/skills/plugin-eval/scripts/grader_proof.py plugins/evals/skills/plugin-eval/scripts/select_classifier.py plugins/evals/skills/plugin-eval/scripts/no_run_text.py plugins/evals/skills/plugin-eval/scripts/diff_hunks.py plugins/evals/skills/plugin-eval/scripts/case_text.py plugins/evals/scripts/case_skills.py plugins/evals/scripts/case_covers.py plugins/evals/skills/validate/scripts/validate-cases.py plugins/evals/skills/validate/scripts/empty-bunfig.toml plugins/evals/skills/plugin-eval/scripts/select_test_helpers.py .github/scripts/plugin-eval/select-plugins.mjs
# test-scope: .github/scripts/plugin-eval/compare-arms.sh .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/merge-holds/*.mjs .github/actions/log-api-budget/rate-guard.mjs .github/scripts/lib/github-client.mjs .github/scripts/lib/trusted-actors.mjs plugins/evals/skills/plugin-eval/scripts/node_gate.py plugins/evals/skills/plugin-eval/scripts/fixtures/select-siblings/**
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="$SCRIPT_DIR/select-cases.py"

# shellcheck source=plugins/evals/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
find_python "$ENGINE" "select-cases.py"

rc=0
"$PYTHON" "$SCRIPT_DIR/test_select_cases.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_select_cases_no_run.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_select_cases_wording.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_select_cases_mapping.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_select_cases_compare.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_select_cases_covers.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_select_cases_graders.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_select_cases_siblings.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_select_cases_hidden.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_select_cases_conditioned.py" || rc=$?
exit "$rc"
