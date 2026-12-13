#!/usr/bin/env bash
# test-scope: plugins/source-control/skills/babysit-prs/SKILL.md
# test-scope: plugins/source-control/skills/pull-request/SKILL.md
# test-scope: plugins/source-control/skills/babysit-loop/SKILL.md
# test-scope: plugins/source-control/skills/worktree/SKILL.md
# test-scope: plugins/source-control/skills/setup/SKILL.md
# test-scope: plugins/source-control/skills/commit/SKILL.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

check_budget() {
  local rel="$1" max_bytes="$2"
  local path="$ROOT/$rel"
  if [[ ! -f "$path" ]]; then
    bad "$rel exists" "missing $path"
    return
  fi
  local bytes
  bytes="$(wc -c <"$path" | tr -d '[:space:]')"
  if ((bytes <= max_bytes)); then
    ok "$rel (${bytes} B <= ${max_bytes} B)"
  else
    bad "$rel ceiling" "${bytes} B > ${max_bytes} B"
  fi
}

check_contains() {
  local rel="$1" needle="$2" label="$3"
  local path="$ROOT/$rel"
  if [[ ! -f "$path" ]]; then
    bad "$rel missing $label" "missing $path"
    return
  fi
  if grep -Fq -- "$needle" "$path"; then
    ok "$rel keeps $label"
  else
    bad "$rel missing $label" "expected substring: $needle"
  fi
}

check_budget "plugins/source-control/skills/babysit-prs/SKILL.md" 27500
check_budget "plugins/source-control/skills/pull-request/SKILL.md" 22500
check_budget "plugins/source-control/skills/babysit-loop/SKILL.md" 19500
check_budget "plugins/source-control/skills/worktree/SKILL.md" 17000
check_budget "plugins/source-control/skills/setup/SKILL.md" 12000
check_budget "plugins/source-control/skills/commit/SKILL.md" 13000

check_contains "plugins/source-control/skills/babysit-prs/SKILL.md" 'source-control-babysit-merge' "merge readiness wrapper"
check_contains "plugins/source-control/skills/babysit-prs/SKILL.md" 'babysit-readiness-gate.sh' "readiness gate script"
check_contains "plugins/source-control/skills/babysit-prs/SKILL.md" '--allow-unpinned-head' "unpinned-head prohibition"
check_contains "plugins/source-control/skills/babysit-prs/SKILL.md" 'READINESS_OK' "readiness token distinction"
check_contains "plugins/source-control/skills/babysit-prs/SKILL.md" 'source-control-babysit-resolve-thread' "thread resolution wrapper"

check_contains "plugins/source-control/skills/pull-request/SKILL.md" '--verify-local' "verify-local ready flag"
check_contains "plugins/source-control/skills/pull-request/SKILL.md" 'skipped (CI covers it)' "CI-covered skip line"
check_contains "plugins/source-control/skills/pull-request/SKILL.md" 'fetch-logs' "tiered CI log fetcher"
check_contains "plugins/source-control/skills/pull-request/SKILL.md" '--max-bytes' "fetch-logs byte cap flag"
check_contains "plugins/source-control/skills/pull-request/SKILL.md" 'read-review-venue.sh' "review venue helper"

check_contains "plugins/source-control/skills/babysit-loop/SKILL.md" '## Rate-limits floor (inlined)' "inlined rate-limits floor"
check_contains "plugins/source-control/skills/babysit-loop/SKILL.md" 'LOOP_LANE_RATE_LIMIT_PAUSE=1' "opt-in rate-limit pause env"
check_contains "plugins/source-control/skills/babysit-loop/SKILL.md" 'resolve-version-bump-conflict.sh' "version-bump conflict resolver"
check_contains "plugins/source-control/skills/babysit-loop/SKILL.md" '<!-- work-items:escalation lane=babysit-loop kind=escalated -->' "escalation marker comment"

check_contains "plugins/source-control/skills/worktree/SKILL.md" '--fallback-root-file' "worktree fallback root file flag"
check_contains "plugins/source-control/skills/worktree/SKILL.md" '--acknowledge-stranded' "stranded worktree override flag"
check_contains "plugins/source-control/skills/worktree/SKILL.md" 'nesting-invariant.md' "nesting invariant reference"

check_contains "plugins/source-control/skills/setup/SKILL.md" 'docs/conventions/**/*.local.*' "personal override gitignore rule"
check_contains "plugins/source-control/skills/setup/SKILL.md" 'source-control-babysit-merge' "babysit merge canary"
check_contains "plugins/source-control/skills/setup/SKILL.md" '--keep-data' "uninstall keep-data rule"

check_contains "plugins/source-control/skills/commit/SKILL.md" 'exec-bit-check.sh' "exec-bit check helper"
check_contains "plugins/source-control/skills/commit/SKILL.md" 'write-changelog-fragments.sh' "changelog fragment helper"
check_contains "plugins/source-control/skills/commit/SKILL.md" 'git commit -F - --cleanup=verbatim' "heredoc verbatim commit form"

test_harness::report
