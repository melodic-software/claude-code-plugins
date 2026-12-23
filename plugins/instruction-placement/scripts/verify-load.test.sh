#!/usr/bin/env bash
# fixture-isolation-scope: this suite builds git fixtures and clears the
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/verify-load.sh"
CLAUDE_VERSION_FIXTURE="$SCRIPT_DIR/fixtures/claude-version.txt"
CLAUDE_RESULT_FIXTURE="$SCRIPT_DIR/fixtures/claude-p-result.json"
SCRATCH="$(mktemp -d)" || exit 2
trap 'rm -rf "$SCRATCH"' EXIT

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"
SKIPPED=0

skip() {
  SKIPPED=$((SKIPPED + 1))
  printf 'SKIP: %s\n  reason: %s\n' "$1" "$2"
}

run() { bash "$SCRIPT" "$@" 2>&1; }

build_fixture() {
  local dir
  dir="$(mktemp -d "$SCRATCH/fx.XXXXXX")" || exit 2
  mkdir -p "$dir/.claude/rules" "$dir/src"
  printf 'public class Invoice { }\n' >"$dir/src/Invoice.cs"
  printf 'export const x = 1;\n' >"$dir/src/client.ts"
  {
    printf -- '---\n'
    printf 'paths:\n  - "**/*.cs"\n'
    printf -- '---\n\n# C# conventions\n\nInterfaces are prefixed with I.\n'
  } >"$dir/.claude/rules/csharp.md"
  {
    printf -- '---\n'
    printf 'paths:\n  - "**/*.ts"\n'
    printf -- '---\n\n# TypeScript conventions\n\nUse strict mode.\n'
  } >"$dir/.claude/rules/typescript.md"
  printf '@AGENTS.md\n' >"$dir/CLAUDE.md"
  printf '# Project\n\nAlways run the tests.\n' >"$dir/AGENTS.md"
  git -C "$dir" init -q .
  git -C "$dir" -c user.email=t@t -c user.name=t add -A >/dev/null 2>&1
  git -C "$dir" -c user.email=t@t -c user.name=t commit -qm t >/dev/null 2>&1
  printf '%s' "$dir"
}

out="$(run --help)"
assert_contains "--help prints usage" "$out" "verify-load.sh"
assert_contains "--help documents --effort" "$out" "--effort"
assert_contains "--help documents low default effort" "$out" "defaults to low"

run >/dev/null 2>&1
assert_eq "a missing --trigger is a usage error" "2" "$?"

run --trigger nope.txt >/dev/null 2>&1
assert_eq "an unreadable --trigger is a usage error" "2" "$?"

run --trigger x --timeout abc >/dev/null 2>&1
assert_eq "a non-integer --timeout is a usage error" "2" "$?"

err="$(bash "$SCRIPT" --trigger x --effort bogus 2>&1 >/dev/null)"
assert_eq "an invalid --effort exits 2" "2" "$?"
assert_contains "an invalid --effort prints a clear stderr error" "$err" "--effort"

bash "$SCRIPT" --trigger x --effort >/dev/null 2>&1
assert_eq "a missing --effort value exits 2" "2" "$?"

repo="$(build_fixture)" || exit 2

run --root "$repo" --trigger src/Invoice.cs --claude /nonexistent-cli-xyz >/dev/null 2>&1
assert_eq "an absent CLI reports UNKNOWN, exit 3" "3" "$?"
out="$(run --root "$repo" --trigger src/Invoice.cs --claude /nonexistent-cli-xyz)"
assert_contains "the UNKNOWN verdict names the missing CLI" "$out" "UNKNOWN"
assert_contains "it does not claim a pass" "$out" "not available"
if [[ "$out" == *"VERDICT	PASS"* ]]; then
  fail "an unmeasurable run never reports PASS" "no PASS verdict" "$out"
else
  pass "an unmeasurable run never reports PASS"
fi

stub_cli_firing_settings_hooks() {
  cat >"$1" <<'STUB'
#!/usr/bin/env bash
settings=""
while [[ $# -gt 0 ]]; do
  [[ "$1" == --settings ]] && settings="$2"
  shift
done
loaded="$(jq -r '.hooks.InstructionsLoaded[0].hooks[0].command' "$settings")"
jq -cn --arg f "$PWD/AGENTS.md" '{file_path: $f, load_reason: "session_start"}' | bash -c "$loaded"
if [[ -n "${READ_PATH:-}" ]]; then
  read_hook="$(jq -r '.hooks.PostToolUse[] | select(.matcher == "Read") | .hooks[0].command' "$settings")"
  jq -cn --arg f "$READ_PATH" '{tool_name: "Read", tool_input: {file_path: $f}}' | bash -c "$read_hook"
fi
if [[ -n "${RESULT_JSON:-}" ]]; then printf '%s\n' "$RESULT_JSON"; else echo DONE; fi
STUB
  chmod +x "$1"
}

if command -v jq >/dev/null 2>&1; then
  slow_cli="$SCRATCH/slow-cli"
  printf '#!/usr/bin/env bash\nsleep 5\n' >"$slow_cli"
  chmod +x "$slow_cli"
  out="$(run --root "$repo" --trigger src/Invoice.cs --claude "$slow_cli" --timeout 1)"
  assert_contains "a probe cut by --timeout is reported as timed out" "$out" "timed out after 1s"

  failing_cli="$SCRATCH/failing-cli"
  printf '#!/usr/bin/env bash\necho boom >&2\nexit 7\n' >"$failing_cli"
  chmod +x "$failing_cli"
  out="$(run --root "$repo" --trigger src/Invoice.cs --claude "$failing_cli")"
  assert_contains "a failing CLI is reported with its own exit status" "$out" "the CLI exited 7: boom"
  if [[ "$out" == *"stderr cut"* ]]; then
    fail "a short stderr excerpt carries no cut marker" "no cut marker" "$out"
  else
    pass "a short stderr excerpt carries no cut marker"
  fi

  noisy_cli="$SCRATCH/noisy-cli"
  printf '#!/usr/bin/env bash\nprintf "%%0300d" 0 >&2\nexit 7\n' >"$noisy_cli"
  chmod +x "$noisy_cli"
  out="$(run --root "$repo" --trigger src/Invoice.cs --claude "$noisy_cli")"
  assert_contains "a stderr excerpt over 200 bytes is marked as cut" "$out" "[stderr cut at 200 bytes]"

  stub="$SCRATCH/stub-cli"
  stub_cli_firing_settings_hooks "$stub"
  out="$(run --root "$repo" --trigger src/Invoice.cs --claude "$stub" --expect .claude/rules/csharp.md)"
  rc=$?
  assert_eq "an unmet expectation with no Read of the trigger exits 3" "3" "$rc"
  assert_contains "and is UNKNOWN, naming the missing Read" "$out" \
    "$(printf 'VERDICT\tUNKNOWN\tthe probe session never called Read on src/Invoice.cs')"

  out="$(READ_PATH="$repo/src/client.ts" run --root "$repo" --trigger src/Invoice.cs --claude "$stub" \
    --expect .claude/rules/csharp.md)"
  assert_eq "a Read of another file does not count as reading the trigger" "3" "$?"

  out="$(READ_PATH="$repo/src/Invoice.cs" run --root "$repo" --trigger src/Invoice.cs --claude "$stub" \
    --expect .claude/rules/csharp.md)"
  rc=$?
  assert_eq "an unmet expectation after a Read of the trigger exits 1" "1" "$rc"
  assert_contains "and is a FAIL" "$out" "$(printf 'VERDICT\tFAIL\t1 expected surface(s)')"

  out="$(run --root "$repo" --trigger src/Invoice.cs --claude "$stub" --expect AGENTS.md)"
  assert_eq "a met expectation passes without a Read of the trigger" "0" "$?"

  result_json='{"type":"result","num_turns":2,"duration_ms":1500,"usage":{"input_tokens":10,"cache_creation_input_tokens":20,"cache_read_input_tokens":30,"output_tokens":4},"modelUsage":{"claude-x":{}}}'
  out="$(RESULT_JSON="$result_json" run --root "$repo" --trigger src/Invoice.cs --claude "$stub" --expect AGENTS.md)"
  assert_eq "a JSON result keeps the PASS exit" "0" "$?"
  assert_contains "the probe's usage prints as one USAGE row" "$out" \
    "$(printf 'USAGE\tclaude-x\t10\t20\t30\t4\t2\t1500')"
  if [[ "$(run --root "$repo" --trigger src/Invoice.cs --claude "$stub" --expect AGENTS.md)" == *USAGE* ]]; then
    fail "output that is not JSON prints no USAGE row" "no USAGE row" "$out"
  else
    pass "output that is not JSON prints no USAGE row"
  fi

  effort_stub="$SCRATCH/effort-stub"
  args_log="$SCRATCH/effort-args.log"
  ver_log="$SCRATCH/effort-ver.log"
  cat >"$effort_stub" <<STUB
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
  printf 'version\n' >>"$ver_log"
  if [[ "\${STUB_VERSION_RC:-0}" -ne 0 ]]; then
    exit "\$STUB_VERSION_RC"
  fi
  cat "$CLAUDE_VERSION_FIXTURE"
  exit 0
fi
printf '%s\n' "\$*" >>"$args_log"
settings=""
while [[ \$# -gt 0 ]]; do
  [[ "\$1" == --settings ]] && settings="\$2"
  shift
done
loaded="\$(jq -r '.hooks.InstructionsLoaded[0].hooks[0].command' "\$settings")"
jq -cn --arg f "\$PWD/AGENTS.md" '{file_path: \$f, load_reason: "session_start"}' | bash -c "\$loaded"
cat "$CLAUDE_RESULT_FIXTURE"
STUB
  chmod +x "$effort_stub"

  : >"$args_log"
  : >"$ver_log"
  out="$(
    unset CLAUDE_CODE_EFFORT_LEVEL
    run --root "$repo" --trigger src/Invoice.cs --claude "$effort_stub" --expect AGENTS.md
  )"
  assert_eq "default invocation with versioned CLI exits 0" "0" "$?"
  assert_contains "default invocation passes --effort low to claude -p" "$(cat "$args_log")" "--effort low"
  assert_contains "default invocation logs effort=low and cli_version" "$out" \
    "$(printf 'USAGE\tclaude-haiku-5-5\t2\t98015\t0\t4\t1\t1855\teffort=low\tcli_version=2.1.353')"
  assert_eq "claude --version is captured once" "1" "$(wc -l <"$ver_log" | tr -d ' ')"

  : >"$args_log"
  out="$(CLAUDE_CODE_EFFORT_LEVEL=medium \
    run --root "$repo" --trigger src/Invoice.cs --claude "$effort_stub" --expect AGENTS.md)"
  assert_eq "env effort invocation exits 0" "0" "$?"
  if [[ "$(cat "$args_log")" == *"--effort"* ]]; then
    fail "env effort invocation does not force --effort on claude -p argv" "no --effort flag" "$(cat "$args_log")"
  else
    pass "env effort invocation does not force --effort on claude -p argv"
  fi
  assert_contains "env effort logs resolved CLAUDE_CODE_EFFORT_LEVEL" "$out" \
    "$(printf 'effort=medium\tcli_version=2.1.353')"

  : >"$args_log"
  out="$(
    unset CLAUDE_CODE_EFFORT_LEVEL
    run --root "$repo" --trigger src/Invoice.cs --claude "$effort_stub" --effort high --expect AGENTS.md
  )"
  assert_eq "explicit --effort high override exits 0" "0" "$?"
  assert_contains "explicit --effort high passes --effort high to claude -p" "$(cat "$args_log")" "--effort high"
  if [[ "$(cat "$args_log")" == *"--effort low"* ]]; then
    fail "explicit --effort high does not also pass --effort low" "no --effort low" "$(cat "$args_log")"
  else
    pass "explicit --effort high does not also pass --effort low"
  fi
  assert_contains "explicit --effort high logs effort=high" "$out" \
    "$(printf 'effort=high\tcli_version=2.1.353')"

  : >"$args_log"
  out="$(CLAUDE_CODE_EFFORT_LEVEL=high \
    run --root "$repo" --trigger src/Invoice.cs --claude "$effort_stub" --effort medium --expect AGENTS.md)"
  assert_eq "--effort medium override with env set exits 0" "0" "$?"
  assert_contains "--effort medium passes --effort medium to claude -p" "$(cat "$args_log")" "--effort medium"
  assert_contains "--effort medium logs effort=medium over env" "$out" \
    "$(printf 'effort=medium\tcli_version=2.1.353')"

  out="$(
    unset CLAUDE_CODE_EFFORT_LEVEL
    STUB_VERSION_RC=1 \
      run --root "$repo" --trigger src/Invoice.cs --claude "$effort_stub" --expect AGENTS.md
  )"
  assert_eq "failing --version still exits 0" "0" "$?"
  assert_contains "failing --version falls back to cli_version=unknown with default effort=low" "$out" \
    "$(printf 'effort=low\tcli_version=unknown')"
else
  skip "probe failure reasons and the Read check" "jq is not installed"
fi

CLI=""
for candidate in \
  "${VERIFY_LOAD_CLAUDE_BIN:-}" \
  "${SCRIPT_DIR%/*/*/*}/node_modules/.bin/claude" \
  "$(command -v claude 2>/dev/null || true)"; do
  [[ -n "$candidate" && -x "$candidate" ]] && "$candidate" --version >/dev/null 2>&1 && {
    CLI="$candidate"
    break
  }
done

if [[ -z "$CLI" ]]; then
  skip "live probe: a path-scoped rule loads when a matching file is read" \
    "no Claude Code CLI found (set VERIFY_LOAD_CLAUDE_BIN to run this case)"
  skip "live probe: a non-matching rule does NOT load" \
    "no Claude Code CLI found (set VERIFY_LOAD_CLAUDE_BIN to run this case)"
else
  out="$(run --root "$repo" --trigger src/Invoice.cs --claude "$CLI" \
    --expect .claude/rules/csharp.md --expect AGENTS.md --timeout 300)"
  rc=$?

  if [[ "$out" == *"VERDICT	UNKNOWN"* ]]; then
    skip "live probe: a path-scoped rule loads when a matching file is read" \
      "probe could not run: $(printf '%s' "$out" | grep UNKNOWN | head -1)"
    skip "live probe: a non-matching rule does NOT load" "probe could not run"
  else
    assert_eq "a covering rule and the imported AGENTS.md both load (exit 0)" "0" "$rc"
    assert_contains "the covering rule is reported MET" "$out" \
      "$(printf 'EXPECTED\t.claude/rules/csharp.md\tMET')"
    assert_contains "the imported root surface is reported MET" "$out" \
      "$(printf 'EXPECTED\tAGENTS.md\tMET')"
    assert_contains "the load reason is reported" "$out" "path_glob_match"

    if [[ "$out" == *"typescript.md"* ]]; then
      fail "a non-matching rule does NOT load" "no typescript.md in the load set" "$out"
    else
      pass "a non-matching rule does NOT load"
    fi

    out_fail="$(run --root "$repo" --trigger src/Invoice.cs --claude "$CLI" \
      --expect .claude/rules/typescript.md --timeout 300)"
    rc_fail=$?
    if [[ "$out_fail" == *"VERDICT	UNKNOWN"* ]]; then
      skip "an unmet expectation fails" "probe could not run"
    else
      assert_eq "an unmet expectation exits 1" "1" "$rc_fail"
      assert_contains "the unmet surface is reported MISSING" "$out_fail" \
        "$(printf 'EXPECTED\t.claude/rules/typescript.md\tMISSING')"
    fi
  fi
fi

if [[ -n "$CLI" ]]; then
  near="$(build_fixture)" || exit 2
  mkdir -p "$near/.claude/rules"
  out="$(run --root "$near" --trigger src/Invoice.cs --claude "$CLI" \
    --expect old-rules/csharp.md --timeout 300)"
  if [[ "$out" == *"VERDICT	UNKNOWN"* ]]; then
    skip "a near-miss expectation is MISSING, not MET" "probe could not run"
  else
    assert_contains "a near-miss expectation is MISSING, not MET" "$out" \
      "$(printf 'EXPECTED\told-rules/csharp.md\tMISSING')"
    assert_contains "the real path-component suffix still matches" \
      "$(run --root "$near" --trigger src/Invoice.cs --claude "$CLI" \
        --expect rules/csharp.md --timeout 300)" \
      "$(printf 'EXPECTED\trules/csharp.md\tMET')"
  fi
else
  skip "a near-miss expectation is MISSING, not MET" "no Claude Code CLI found"
fi

dirty="$(git -C "$repo" status --porcelain | wc -l | tr -d ' ')"
assert_eq "the probe leaves the repository under test untouched" "0" "$dirty"

printf '\n%d case(s), %d failure(s), %d skipped\n' "$CASE_NUM" "$FAILED" "$SKIPPED"
[[ $FAILED -eq 0 ]] || exit 1
exit 0
