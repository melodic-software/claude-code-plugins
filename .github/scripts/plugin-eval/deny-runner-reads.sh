#!/usr/bin/env bash
set -euo pipefail

RUNNER_WORKSPACE="${RUNNER_WORKSPACE:-}"
GITHUB_OUTPUT="${GITHUB_OUTPUT:-}"

runner_root=""
pid=$$
while [[ "${pid:-0}" -gt 1 ]]; do
  # portability-ok: runs on ubuntu-24.04 runner inspecting /proc
  exe=$(readlink -f "/proc/$pid/exe" 2>/dev/null || true)
  case "$exe" in
    */bin/Runner.Worker)
      runner_root=${exe%/bin/Runner.Worker}
      break
      ;;
    *) ;;
  esac
  pid=$(awk '/^PPid:/ {print $2}' "/proc/$pid/status" 2>/dev/null)
done
if [[ -z "$runner_root" ]]; then
  echo "::error::no Runner.Worker process above this step, so the runner's directory cannot be denied"
  exit 1
fi
work=$(dirname "$RUNNER_WORKSPACE")
policy=$(mktemp)
trap 'rm -f "$policy"' EXIT
jq -n --arg runner "Read(/$runner_root/**)" --arg temp "Read(/$work/_temp/**)" --arg actions "Read(/$work/_actions/**)" \
  '{permissions: {disableBypassPermissionsMode: "disable", deny: [
  "Read(//proc/**)",
  "Read(//sys/**)",
  "Read(//etc/claude-code/**)",
  $runner,
  "Read(//home/runner/runners/**)",
  "Read(//home/runner/actions-runner/**)",
  $temp,
  $actions,
  "Read(//home/runner/.config/**)",
  "Read(//home/runner/.ssh/**)",
  "Read(//home/runner/.docker/**)",
  "Read(~/.claude/**)",
  "Read(~/.claude.json)"
]}}' >"$policy"
sudo install -D -m 0644 -o root -g root "$policy" /etc/claude-code/managed-settings.json
jq -e '(.permissions.deny | index("Read(//proc/**)")) and .permissions.disableBypassPermissionsMode == "disable"' /etc/claude-code/managed-settings.json >/dev/null
echo "runner-root=$runner_root" >>"$GITHUB_OUTPUT"
echo "Denied the runner directory $runner_root and $work/_temp, $work/_actions."
