#!/usr/bin/env bash
# test-scope: plugins/evals/skills/plugin-eval/scripts/recalibrate-judge.py plugins/evals/skills/plugin-eval/scripts/judge-promotion-hook.sh
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="$SCRIPT_DIR/recalibrate-judge.py"
HOOK="$SCRIPT_DIR/judge-promotion-hook.sh"
SUITE="$SCRIPT_DIR/test_recalibrate_judge.py"

EVALS_DIR="${SCRIPT_DIR%/skills/plugin-eval/scripts}"
# shellcheck source=plugins/evals/lib/test-helpers.sh
source "$EVALS_DIR/lib/test-helpers.sh"
find_python "$ENGINE" "recalibrate-judge.py"

PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); }
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}

if [[ "${CI_SKIP_PYTHON_UNIT:-}" != "1" ]]; then
  "$PYTHON" "$SUITE" || fail "unit suite failed"
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/before.json" <<'JSON'
{"schemaVersion":1,"models":[{"id":"judge-a","status":"active"}],"profiles":[{"workType":"review","capabilityTier":"high","workload":"judge","candidates":["judge-a"]}]}
JSON
cat >"$tmp/after.json" <<'JSON'
{"schemaVersion":1,"models":[{"id":"judge-b","status":"active"}],"profiles":[{"workType":"review","capabilityTier":"high","workload":"judge","candidates":["judge-b"]}]}
JSON
cat >"$tmp/good-holdout.json" <<'JSON'
{
  "modelSnapshot": "judge-b",
  "pairs": [
    {"human":true,"judge":true},{"human":true,"judge":true},{"human":true,"judge":true},{"human":true,"judge":true},{"human":true,"judge":true},
    {"human":true,"judge":true},{"human":true,"judge":true},{"human":true,"judge":true},{"human":true,"judge":true},{"human":true,"judge":true},
    {"human":false,"judge":false},{"human":false,"judge":false},{"human":false,"judge":false},{"human":false,"judge":false},{"human":false,"judge":false},
    {"human":false,"judge":false},{"human":false,"judge":false},{"human":false,"judge":false},{"human":false,"judge":false},{"human":false,"judge":true}
  ]
}
JSON
cat >"$tmp/bad-holdout.json" <<'JSON'
[
  {"human":true,"judge":false},{"human":true,"judge":false},{"human":false,"judge":true},{"human":false,"judge":true},
  {"human":true,"judge":true},{"human":false,"judge":false}
]
JSON

if PYTHON_BIN="$PYTHON" bash "$HOOK" --before-catalog "$tmp/before.json" --after-catalog "$tmp/before.json" >/dev/null; then
  ok
else
  fail "unchanged catalog should exit 0 without --holdout"
fi

if PYTHON_BIN="$PYTHON" bash "$HOOK" --before-catalog "$tmp/before.json" --after-catalog "$tmp/after.json" --holdout "$tmp/good-holdout.json" --json >"$tmp/out.json"; then
  if grep -q '"modelSnapshot": "judge-b"' "$tmp/out.json"; then
    ok
  else
    fail "expected judge-b snapshot"
  fi
else
  fail "promoted catalog with passing holdout should exit 0"
fi

if PYTHON_BIN="$PYTHON" bash "$HOOK" --before-catalog "$tmp/before.json" --after-catalog "$tmp/after.json" --holdout "$tmp/bad-holdout.json" >/dev/null 2>&1; then
  fail "promoted catalog with failing holdout should exit 1"
else
  ok
fi

if PYTHON_BIN="$PYTHON" bash "$HOOK" --before-catalog "$tmp/before.json" --after-catalog "$tmp/after.json" --detect-only --json >"$tmp/detect.json"; then
  if grep -q '"promotionDetected": true' "$tmp/detect.json"; then
    ok
  else
    fail "expected promotionDetected true"
  fi
else
  fail "--detect-only should exit 0"
fi

git_cfg="$tmp/gitconfig"
: >"$git_cfg"
repo="$tmp/repo"
mkdir -p "$repo/standards/components/model-routing"
cp "$tmp/before.json" "$repo/standards/components/model-routing/catalog.json"
GIT_CONFIG_GLOBAL="$git_cfg" git -C "$repo" init -q -b main
GIT_CONFIG_GLOBAL="$git_cfg" git -C "$repo" add standards/components/model-routing/catalog.json
GIT_CONFIG_GLOBAL="$git_cfg" git -C "$repo" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q -m "base catalog"
cp "$tmp/after.json" "$repo/standards/components/model-routing/catalog.json"
if PYTHON_BIN="$PYTHON" bash "$HOOK" --repo "$repo" --base main --head WORKTREE --holdout "$tmp/good-holdout.json" --json >"$tmp/git-worktree.json"; then
  if grep -q '"modelSnapshot": "judge-b"' "$tmp/git-worktree.json"; then
    ok
  else
    fail "expected judge-b from git worktree diff"
  fi
else
  fail "git WORKTREE hook check with good holdout should exit 0"
fi

empty_repo="$tmp/empty-repo"
mkdir -p "$empty_repo"
: >"$empty_repo/README.md"
GIT_CONFIG_GLOBAL="$git_cfg" git -C "$empty_repo" init -q -b main
GIT_CONFIG_GLOBAL="$git_cfg" git -C "$empty_repo" add README.md
GIT_CONFIG_GLOBAL="$git_cfg" git -C "$empty_repo" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q -m "no catalog yet"
if PYTHON_BIN="$PYTHON" bash "$HOOK" --repo "$empty_repo" --base main --head WORKTREE --json >"$tmp/absent-both.json" && grep -q '"promotionDetected": false' "$tmp/absent-both.json"; then
  ok
else
  fail "absent catalog on both sides should emit valid JSON no-op"
fi
mkdir -p "$empty_repo/standards/components/model-routing"
cp "$tmp/after.json" "$empty_repo/standards/components/model-routing/catalog.json"
PYTHON_BIN="$PYTHON" bash "$HOOK" --repo "$empty_repo" --base main --head WORKTREE --json >"$tmp/base-absent-head-present.json"
base_absent_rc=$?
if [[ "$base_absent_rc" -eq 1 ]] && grep -q '"promotionDetected": true' "$tmp/base-absent-head-present.json"; then
  ok
else
  fail "catalog introduced at WORKTREE with active judge should exit 1 and report promotionDetected true under --json (got rc=$base_absent_rc)"
fi

PYTHON_BIN="$PYTHON" bash "$HOOK" --repo "$empty_repo" --base main --head main --before-model old-judge --after-model new-judge --json >"$tmp/explicit-models.json"
explicit_models_rc=$?
if [[ "$explicit_models_rc" -eq 1 ]] && grep -q '"promotedModels": \[' "$tmp/explicit-models.json" && grep -q '"new-judge"' "$tmp/explicit-models.json"; then
  ok
else
  fail "explicit --before-model/--after-model without catalogs should gate instead of reading empty catalogs (got rc=$explicit_models_rc)"
fi

if ((FAIL > 0)); then
  echo "$PASS passed, $FAIL failed" >&2
  exit 1
fi
echo "recalibrate-judge.test.sh: $PASS passed, 0 failed"
