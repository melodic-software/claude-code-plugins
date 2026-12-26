#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/lib/standards-cache-hook-jobs.awk scripts/lib/standards-cache.sh scripts/lib/plugin-hook-assets.sh
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GATE="$ROOT/scripts/check-git-hook-time-budget.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*) x=4 ;;
  *) x=1 ;;
esac
gitleaks_sleep="$(awk "BEGIN { printf \"%.2f\", 0.40 * $x }")"
stage_sleep="$(awk "BEGIN { printf \"%.2f\", 0.25 * $x }")"
budget_ms=$((750 * x))

make_repo() {
  local dir=$1 parallel_line=$2
  mkdir -p "$dir/.lefthook/pre-commit" "$dir/.lefthook/pre-push"
  git -C "$dir" init -q -b main
  git -C "$dir" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
  cat >"$dir/lefthook.yml" <<EOF
remotes:
  - git_url: https://github.com/melodic-software/standards
    ref: main
    configs:
      - components/lefthook/default.yaml
pre-commit:
${parallel_line}
EOF
  mkdir -p "$dir/std/components/lefthook" "$dir/std/.lefthook/pre-commit" "$dir/std/.lefthook/pre-push"
  cat >"$dir/std/components/lefthook/default.yaml" <<'EOF'
pre-commit:
  jobs:
    - name: standards-gitleaks
      script: gitleaks.sh
      runner: sh
    - name: standards-pipeline
      group:
        piped: true
        jobs:
          - name: standards-format
            group:
              parallel: true
              jobs:
                - name: standards-format-shell
                  script: fmt.sh
                  runner: sh
          - name: standards-lint
            group:
              parallel: true
              jobs:
                - name: standards-lint-shell
                  script: lint.sh
                  runner: sh
pre-push:
  jobs:
    - name: standards-pre-push-content
      script: push.sh
      runner: sh
EOF
  printf '%s\n' '#!/bin/sh' "sleep $gitleaks_sleep" >"$dir/std/.lefthook/pre-commit/gitleaks.sh"
  printf '%s\n' '#!/bin/sh' "sleep $stage_sleep" >"$dir/std/.lefthook/pre-commit/fmt.sh"
  printf '%s\n' '#!/bin/sh' "sleep $stage_sleep" >"$dir/std/.lefthook/pre-commit/lint.sh"
  printf '%s\n' '#!/bin/sh' 'exit 0' >"$dir/std/.lefthook/pre-push/push.sh"
  chmod +x "$dir/std/.lefthook/pre-commit/"*.sh "$dir/std/.lefthook/pre-push/"*.sh
}

r_par="$TMP/par"
make_repo "$r_par" "  parallel: true"
out="$(STANDARDS_DIR="$r_par/std" bash "$GATE" --root "$r_par" --force --runs 1 --sizes 120 --budget-ms "$budget_ms" --ref-ms 1000 2>&1)"
rc=$?
if ((rc == 0)); then
  ok "pre-commit parallel: true counts longest top-level path (max(gitleaks, format+lint)) instead of summing"
else
  bad "pre-commit parallel: true should pass at ${budget_ms}ms when max(${gitleaks_sleep}, 2*${stage_sleep}) < budget < sum" "rc=$rc out=$out"
fi

r_seq="$TMP/seq"
make_repo "$r_seq" "  piped: false"
out="$(STANDARDS_DIR="$r_seq/std" bash "$GATE" --root "$r_seq" --force --runs 1 --sizes 120 --budget-ms "$budget_ms" --ref-ms 1000 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: pre-commit took "* ]]; then
  ok "without pre-commit parallel: true, top-level units still sum and fail over budget"
else
  bad "sequential pre-commit should sum and fail at ${budget_ms}ms" "rc=$rc out=$out"
fi

r_plain="$TMP/plain-group"
make_repo "$r_plain" "  parallel: true"
cat >"$r_plain/std/components/lefthook/default.yaml" <<'EOF'
pre-commit:
  jobs:
    - name: plain-seq
      group:
        jobs:
          - name: step-a
            script: fmt.sh
            runner: sh
          - name: step-b
            script: lint.sh
            runner: sh
    - name: piped-mixed
      group:
        piped: true
        jobs:
          - name: direct-job
            script: gitleaks.sh
            runner: sh
          - name: nested-par
            group:
              parallel: true
              jobs:
                - name: nested-step
                  script: fmt.sh
                  runner: sh
pre-push:
  jobs:
    - name: standards-pre-push-content
      script: push.sh
      runner: sh
EOF
mixed_budget_ms=$((550 * x))
out="$(STANDARDS_DIR="$r_plain/std" bash "$GATE" --root "$r_plain" --force --runs 1 --sizes 120 --budget-ms "$mixed_budget_ms" --ref-ms 1000 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: pre-commit took "* ]]; then
  ok "under parallel: true, a piped group sums a direct job with its nested group (0.65*x > 0.55*x fails)"
else
  bad "piped group with direct job + nested group should sum and fail at ${mixed_budget_ms}ms" "rc=$rc out=$out"
fi
cat >"$r_plain/std/components/lefthook/default.yaml" <<'EOF'
pre-commit:
  jobs:
    - name: plain-seq
      group:
        jobs:
          - name: step-a
            script: fmt.sh
            runner: sh
          - name: step-b
            script: lint.sh
            runner: sh
pre-push:
  jobs:
    - name: standards-pre-push-content
      script: push.sh
      runner: sh
EOF
plain_budget_ms=$((380 * x))
out="$(STANDARDS_DIR="$r_plain/std" bash "$GATE" --root "$r_plain" --force --runs 1 --sizes 120 --budget-ms "$plain_budget_ms" --ref-ms 1000 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: pre-commit took "* ]]; then
  ok "under parallel: true, a plain sequential group sums its members (0.50*x > 0.38*x fails)"
else
  bad "plain sequential group should sum its members and fail at ${plain_budget_ms}ms" "rc=$rc out=$out"
fi

no_pwsh_bin="$TMP/no-pwsh-bin"
mkdir -p "$no_pwsh_bin"
for cmd in bash sh git awk sed grep tr cut sort head tail cat mkdir rm cp mv ln paste seq date stat tee mktemp chmod find realpath dirname basename env jq wc python3 node sleep; do
  p="$(command -v "$cmd" 2>/dev/null || true)"
  [[ -n "$p" ]] && ln -s "$p" "$no_pwsh_bin/$cmd"
done
out="$(PATH="$no_pwsh_bin" STANDARDS_DIR="$r_par/std" bash "$GATE" --root "$r_par" --force --runs 1 --sizes 120 --budget-ms 9000 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"reference workload:"* && "$out" != *"pwsh"* ]]; then
  ok "reference workload runs without pwsh on PATH and omits pwsh weight"
else
  bad "reference workload should succeed without pwsh" "rc=$rc out=$out"
fi

test_harness::report
