#!/usr/bin/env bash
# test-scope: plugins/evals/skills/plugin-eval/scripts/run-validity.py plugins/evals/skills/plugin-eval/scripts/shell_words.py plugins/evals/skills/plugin-eval/scripts/bash_reads.py plugins/evals/skills/plugin-eval/scripts/bash_paths.py plugins/evals/skills/plugin-eval/scripts/validity_case.py plugins/evals/skills/plugin-eval/scripts/denial_sandbox.py plugins/evals/skills/plugin-eval/scripts/denial_matchers.py plugins/evals/skills/plugin-eval/scripts/denial_extract.py plugins/evals/skills/plugin-eval/scripts/denial_report.py plugins/evals/skills/plugin-eval/scripts/model_id.py plugins/evals/skills/plugin-eval/scripts/validity_denials.py
# test-scope: plugins/evals/skills/plugin-eval/scripts/test_shell_words.py plugins/evals/skills/plugin-eval/scripts/test_validity_denials.py plugins/evals/skills/plugin-eval/scripts/test_run_validity.py plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/* plugins/evals/scripts/redact.py plugins/evals/vendor/gitleaks/* .github/scripts/plugin-eval/fixtures/scoped-validity.txt
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="$SCRIPT_DIR/run-validity.py"

# shellcheck source=plugins/evals/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
find_python "$ENGINE" "run-validity.py"

rc=0
"$PYTHON" "$SCRIPT_DIR/test_shell_words.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_validity_denials.py" || rc=$?
"$PYTHON" "$SCRIPT_DIR/test_run_validity.py" || rc=$?
exit "$rc"
