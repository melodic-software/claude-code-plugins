#!/usr/bin/env bash
# test-scope: .github/scripts/measure-skill-edit/write-prompt-and-schema.sh .github/workflows/measure-skill-edit.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/measure-skill-edit/write-prompt-and-schema.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

out="$(MODEL="" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::the resolve-issue route's model is default"* ]]; then
  ok "fails closed when MODEL is empty"
else
  fail "empty MODEL: rc=$rc out='$out'"
fi

WORK="$TMP_ROOT/work"
mkdir -p "$WORK/.base/.github/scripts/plugin-eval"
printf 'process.exit(0);\n' >"$WORK/.base/.github/scripts/plugin-eval/deterministic-suite.mjs"
prompt_file="$TMP_ROOT/prompt.md"
schema_file="$TMP_ROOT/schema.json"
out="$(cd "$WORK" && MODEL=claude-sonnet-4-6 DATA=hill-climb-data SKILL_DIR=.base/plugins/demo/skills/alpha \
  CASES_DIR=.base/plugins/demo/evals-deterministic PROMPT_FILE="$prompt_file" SCHEMA_FILE="$schema_file" \
  bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -qF '.base/plugins/demo/skills/alpha' "$prompt_file" &&
  grep -qF 'hill-climb-data/a' "$prompt_file" &&
  grep -qF 'started_at=' "$prompt_file" &&
  grep -qF 'harnessProblems' "$prompt_file" &&
  jq -e '.additionalProperties == false and .properties.harnessProblems.type == "array" and (.required | index("harnessProblems") != null)' "$schema_file" >/dev/null; then
  ok "substitutes paths, time budget, and harnessProblems into prompt and strict JSON schema"
else
  fail "prompt/schema generation failed: rc=$rc out='$out'"
fi

test_harness::report
