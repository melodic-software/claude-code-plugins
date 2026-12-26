#!/usr/bin/env bash
# test-scope: plugins/powershell-format/.claude-plugin/plugin.json plugins/powershell-format/prerequisites.json plugins/powershell-format/lib/prerequisites.mjs
# test-scope: plugins/powershell-format/git-hooks/psscriptanalyzer.ps1 plugins/powershell-format/git-hooks/format.sh plugins/powershell-format/git-hooks/lint.sh
# test-scope: plugins/powershell-format/git-hooks/adapters.sh plugins/powershell-format/lib/git-hooks/check-lib.sh plugins/powershell-format/lib/git-hooks/resolve-tool.sh lib/ecosystem-org-record.sh lib/git-hooks/missing-tool.sh lib/git-hooks/standards-check-lib.sh plugins/powershell-format/git-hooks/entries.json

set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_PLUGIN_DATA CLAUDE_PROJECT_DIR CLAUDECODE AI_AGENT
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="$PLUGIN_ROOT/prerequisites.json"

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}
expect() {
  if [[ "$2" == "$3" ]]; then ok "$1"; else fail "$1: want [$2] got [$3]"; fi
}

report_and_exit() {
  echo
  echo "PASS=$PASS FAIL=$FAIL"
  [[ $FAIL -eq 0 ]]
  exit $?
}

if ! command -v jq >/dev/null 2>&1; then
  fail "jq is not on PATH; the manifest cases read prerequisites.json with it"
  report_and_exit
fi

expect "hooks directory is retired (no Claude Code hooks)" "absent" \
  "$([[ -e "$PLUGIN_ROOT/hooks" ]] && echo present || echo absent)"
expect "plugin.json: powershell_format_end_of_turn is retired" "false" \
  "$(jq '.userConfig | has("powershell_format_end_of_turn")' "$PLUGIN_ROOT/.claude-plugin/plugin.json")"

if jq -e '(.requires | map(.id)) == ["pwsh", "node"]' "$MANIFEST" >/dev/null 2>&1; then
  ok "manifest: declares exactly pwsh and node"
else
  fail "manifest: expected tools pwsh and node: $(cat "$MANIFEST" 2>&1)"
fi
expect "manifest: pwsh is needed only where a settings file is" '["PSScriptAnalyzerSettings.psd1"]' \
  "$(jq -c '.requires[] | select(.id == "pwsh") | .when.config_any' "$MANIFEST")"
expect "manifest: session_probe is gated on POWERSHELL_FORMAT_ENABLED" "POWERSHELL_FORMAT_ENABLED" \
  "$(jq -r '.session_probe.run_if_unset_or_true' "$MANIFEST" | tr -d '\r')"

if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* ]]; then
  echo "SKIP: the probe cases run git alone on PATH, which Git for Windows cannot"
else
  PROBE_DIR="$(mktemp -d)" || exit 2
  trap 'rm -rf "${PROBE_DIR:?}"' EXIT
  ln -s "$(command -v git)" "$PROBE_DIR/git"
  PROBE_NODE="$(node -p process.execPath)"
  probe_says() {
    local r="$1" f
    shift
    git init -q "$r"
    for f in "$@"; do mkdir -p "$(dirname "$r/$f")" && : >"$r/$f"; done
    git -C "$r" add -- "$@"
    (cd "$r" && printf '{"session_id":"t"}' | env -i PATH="$PROBE_DIR" HOME="$r" CLAUDE_PROJECT_DIR="$r" \
      "$PROBE_NODE" "$PLUGIN_ROOT/lib/prerequisites.mjs" probe "$PLUGIN_ROOT") || echo "probe exited $?"
  }
  NOTICE="powershell-format: pwsh not on the hook PATH"
  case "$(probe_says "$PROBE_DIR/root" PSScriptAnalyzerSettings.psd1 build.ps1)" in
    *"$NOTICE"*) ok "probe: a settings file at the repository root reports a missing pwsh" ;;
    *) fail "probe: a root settings file did not report pwsh" ;;
  esac
  case "$(probe_says "$PROBE_DIR/nested" mod/PSScriptAnalyzerSettings.psd1)" in
    *"$NOTICE"*) ok "probe: a settings file tracked only in a subdirectory reports a missing pwsh" ;;
    *) fail "probe: a nested settings file did not report pwsh" ;;
  esac
  case "$(probe_says "$PROBE_DIR/none" mod/build.ps1)" in
    *"$NOTICE"* | *"probe exited"*) fail "probe: a repository with no settings file reported pwsh, or the probe failed" ;;
    *) ok "probe: a repository with no settings file stays quiet about pwsh" ;;
  esac
fi

report_and_exit
