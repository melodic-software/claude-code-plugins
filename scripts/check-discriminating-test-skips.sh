#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

mapfile -t test_files < <(grep -rlF --include='*.test.sh' -- skip_case plugins .claude/hooks 2>/dev/null | sort)

if ((${#test_files[@]} > 0)); then
  out=$(awk -f scripts/lib/discriminating-test-skips-scan.awk "${test_files[@]}")

  if [[ -n "$out" ]]; then
    {
      while IFS= read -r v; do
        echo "DISCRIMINATING TEST SKIP: ${v}"
      done <<<"$out"
      echo
      echo "A skip that vacates discriminating coverage must call"
      echo "fail_discriminating_skip (failure + DISCRIMINATING SKIP marker), not"
      echo "skip_case. Documented exemptions carry '# discriminating-skip-ok:"
      echo "<reason>' at the site."
    } >&2
    exit 1
  fi
fi
echo "No discriminating skip_case sites found in plugin test entry scripts."
