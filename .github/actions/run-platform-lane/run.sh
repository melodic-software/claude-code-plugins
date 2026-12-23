#!/usr/bin/env bash
set -euo pipefail

: "${LANE:?}" "${STEPS_JSON:?}"

DRY_RUN="${RUN_PLATFORM_LANE_DRY_RUN:-0}"
PLAN_FILE="${RUN_PLATFORM_LANE_PLAN_FILE:-scripts/test-windows-plan.txt}"

selected_lines="$(jq -r '.[]' <<<"$STEPS_JSON" | tr -d '\r')"

run_cmd() {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf 'DRY_RUN:'
    printf ' %q' "$@"
    printf '\n'
    return 0
  fi
  "$@"
}

run_with_timeout() {
  local secs="$1" label="$2"
  shift 2
  if [[ "$DRY_RUN" == "1" ]]; then
    printf 'DRY_RUN(timeout=%ss):' "$secs"
    printf ' %q' "$@"
    printf '\n'
    return 0
  fi
  local rc=0
  if command -v timeout >/dev/null 2>&1; then
    timeout "$secs" "$@" || rc=$?
    if [[ "$rc" -eq 124 ]]; then
      echo "::error::run-platform-lane: ${label} timed out after ${secs}s"
    fi
  else
    perl -e 'my $t = shift; $SIG{ALRM} = sub { kill 15, $pid if $pid; exit 124 }; $pid = fork(); die $! unless defined $pid; if ($pid == 0) { exec @ARGV or exit 127 } alarm $t; waitpid($pid, 0); exit($? >> 8);' "$secs" "$@" || rc=$?
    if [[ "$rc" -eq 124 ]]; then
      echo "::error::run-platform-lane: ${label} timed out after ${secs}s"
    fi
  fi
  return "$rc"
}

run_in_dir() {
  local dir="$1"
  shift
  if [[ "$DRY_RUN" == "1" ]]; then
    printf 'DRY_RUN(dir=%s):' "$dir"
    printf ' %q' "$@"
    printf '\n'
    return 0
  fi
  (cd "$dir" && "$@")
}

unlisted_hook_suites() {
  local suite
  for suite in lib/hook-*.test.sh; do
    awk -v s="$suite" '!/^[[:blank:]]*#/ && ($2 == s || index($2, s "@") == 1) { found = 1 } END { exit found }' "$PLAN_FILE" &&
      printf '%s\n' "$suite"
  done
  return 0
}

run_suites() {
  local rc=0 suite
  for suite in "$@"; do
    if [[ "$DRY_RUN" == "1" ]]; then
      printf 'DRY_RUN: bash %q\n' "$suite"
    elif ! bash "$suite"; then
      rc=1
    fi
  done
  return "$rc"
}

run_step() {
  local lane="$1" key="$2" path part="" tests=plugins/planning/shared/tests
  path="${key%@*}"
  [[ "$key" == "$path" ]] || part="${key##*@}"
  echo "::group::${lane}: ${key}"
  case "${lane}:${path}" in
    test-windows-*:plugins/machine-health/skills/audit/scripts/run-tests.ps1 | \
      test-windows-*:plugins/gaming/skills/dlss5/scripts/Invoke-Dlss5Mod.ps1 | \
      test-windows-*:plugins/kindle-dedrm/skills/manage/tests)
      echo "Delegated to shell: pwsh step (${key})"
      ;;
    test-windows-*:plugins/disk-hygiene/skills/clean/scripts/test_hygiene.py)
      run_in_dir plugins/disk-hygiene/skills/clean/scripts python -m unittest -v test_hygiene
      ;;
    test-windows-*:scripts/check-exec-form-windows-probe.sh)
      local pyyaml_ver
      pyyaml_ver="$(awk '/^pyyaml==/ { sub(/^pyyaml==/, ""); sub(/[[:space:]\\].*$/, ""); print; exit }' .github/requirements-ci.txt)"
      run_cmd python -m pip install --disable-pip-version-check "pyyaml==${pyyaml_ver}"
      EXEC_FORM_WINDOWS_PROBE_REQUIRE_SPAWN=1 run_cmd bash "$path"
      ;;
    test-windows-*:lib/hook-bash-parse.test.sh)
      local suites=("$path") suite
      while IFS= read -r suite; do suites+=("$suite"); done < <(unlisted_hook_suites)
      run_suites "${suites[@]}"
      ;;
    test-windows-*:plugins/performance/scripts/test_ratchet_stop.py)
      run_in_dir plugins/performance/scripts python -m unittest -v test_ratchet_stop
      ;;
    test-macos-*:plugins/performance/scripts/test_ratchet_stop.py)
      run_with_timeout 120 "${lane}:${key}" bash -c 'cd plugins/performance/scripts && exec python -m unittest -v test_ratchet_stop'
      ;;
    test-windows-*:plugins/code-tidying/skills/remove-comments/scripts/detect.test.sh)
      run_suites "$path" plugins/code-tidying/skills/remove-comments/scripts/detect-lexer.test.sh
      ;;
    test-windows-*:plugins/source-control/scripts/test_worktree_inventory.py)
      run_cmd python -I -B "$path" -v WindowsInventoryTest
      ;;
    test-windows-*:plugins/planning/shared/tests/test_server.py)
      run_cmd python .github/actions/run-platform-lane/run-unittest-part.py "${part:-1/1}" "$tests" 'test_s*.py' test_tunnel.py
      ;;
    test-macos-*:plugins/planning/shared/tests/test_*.py)
      local timeout_secs=120
      case "${path##*/}" in
        test_server.py | test_share.py) timeout_secs=420 ;;
        test_tunnel.py) timeout_secs=180 ;;
        *) ;;
      esac
      run_with_timeout "$timeout_secs" "${lane}:${key}" python .github/actions/run-platform-lane/run-unittest-part.py "${part:-1/1}" "$tests" "${path##*/}"
      ;;
    *:*.test.mjs)
      run_cmd node --test "$path"
      ;;
    *:*.test.sh)
      SUITE_SHARD="$part" run_cmd bash "$path"
      ;;
    *)
      echo "::error::run-platform-lane: unknown step '${lane}:${key}'"
      echo "::endgroup::"
      return 2
      ;;
  esac
  echo "::endgroup::"
}

executed=0
while IFS= read -r line; do
  line="${line%%#*}"
  read -r row_lane row_key _ <<<"$line"
  [[ "$row_lane" == "$LANE" && -n "$row_key" ]] || continue
  grep -Fxq -- "$row_key" <<<"$selected_lines" || continue
  run_step "$row_lane" "$row_key"
  executed=$((executed + 1))
done <"$PLAN_FILE"

echo "run-platform-lane: executed ${executed} step(s) in ${LANE}"
