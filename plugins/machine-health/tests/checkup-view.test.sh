#!/usr/bin/env bash
# test-scope: plugins/machine-health/.claude-plugin/plugin.json
# Exit 0 clean, 1 findings, 2 environment (node or a Chrome or Chromium binary missing).
set -euo pipefail
shopt -s inherit_errexit
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2

if ! command -v node >/dev/null 2>&1; then
  echo "checkup-view: node not found on PATH" >&2
  exit 2
fi

native() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }
unix() { if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1"; fi; }

chrome="${CHROME:-}"
if [[ -z "$chrome" ]]; then
  candidates=(google-chrome google-chrome-stable chromium chromium-browser
    "$HOME"/.cache/ms-playwright/chromium_headless_shell-*/chrome-*/chrome-headless-shell)
  [[ -z "${PROGRAMFILES:-}" ]] || candidates+=("$(unix "$PROGRAMFILES")/Google/Chrome/Application/chrome.exe")
  [[ -z "${LOCALAPPDATA:-}" ]] || candidates+=("$(unix "$LOCALAPPDATA")"/ms-playwright/chromium_headless_shell-*/chrome-*/chrome-headless-shell.exe)
  for candidate in "${candidates[@]}"; do
    if [[ -x "$candidate" ]]; then
      chrome="$candidate"
      break
    elif command -v "$candidate" >/dev/null 2>&1; then
      chrome="$(command -v "$candidate")"
      break
    fi
  done
fi
if [[ -z "$chrome" ]]; then
  echo "checkup-view: no Chrome or Chromium found (set CHROME); the row-id parity check cannot run" >&2
  exit 2
fi

work="$(mktemp -d)" || exit 2
trap 'rm -rf "$work"' EXIT

node "$(native "$PLUGIN_DIR")/tests/checkup-view-checks.mjs" "$(native "$PLUGIN_DIR")" "$(native "$work")" "$(native "$chrome")" "${CHECKUP_SCREENSHOTS:-}"
