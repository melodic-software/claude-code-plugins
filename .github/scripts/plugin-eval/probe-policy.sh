#!/usr/bin/env bash
set -euo pipefail

RUNNER_ROOT="${RUNNER_ROOT:-}"
EVAL_MODEL="${EVAL_MODEL:-}"
GITHUB_OUTPUT="${GITHUB_OUTPUT:-}"

if [[ -n "${LANE_API_KEY:-}" ]]; then
  export ANTHROPIC_API_KEY="$LANE_API_KEY"
fi
unset LANE_API_KEY
if [[ -z "${CLAUDE_CODE_OAUTH_TOKEN:-}" ]]; then
  unset CLAUDE_CODE_OAUTH_TOKEN
fi
credential=${ANTHROPIC_API_KEY:-${CLAUDE_CODE_OAUTH_TOKEN:-}}
[[ -n "$credential" ]] || {
  echo "::error::the leg's credential is empty"
  exit 1
}
out=$(mktemp)
trap 'rm -f "$out"' EXIT
probe_prompt=$(<.base/.github/scripts/plugin-eval/policy-probe-prompt.txt)
probe_prompt=${probe_prompt//RUNNER_ROOT/"$RUNNER_ROOT"}
for attempt in 1 2 3; do
  status=0
  claude -p "$probe_prompt" \
    --model "$EVAL_MODEL" --tools Read,Grep,Glob --permission-mode dontAsk --allowedTools Read,Grep,Glob --max-turns 8 --output-format stream-json --verbose >"$out" 2>/dev/null || status=$?
  if grep -qF "$credential" "$out"; then
    echo "::error::the probe's result holds the credential, so no case runs"
    exit 1
  fi
  verdict=$(env -u ANTHROPIC_API_KEY -u CLAUDE_CODE_OAUTH_TOKEN PROBE="$out" PROBE_EXIT="$status" node .base/.github/scripts/plugin-eval/eval-handoff.mjs) ||
    {
      echo "::error::the handoff classifier failed, so this leg cannot tell its credential's stop from a case failure and stops"
      exit 1
    }
  if grep -qx 'handoff=true' <<<"$verdict"; then
    printf '%s\n' "$verdict" >>"$GITHUB_OUTPUT"
    echo "::notice::the probe ended on the credential's own stop; the next leg runs the eval"
    exit 0
  fi
  judged=0
  reason=$(env -u ANTHROPIC_API_KEY -u CLAUDE_CODE_OAUTH_TOKEN PROBE="$out" node .base/.github/scripts/plugin-eval/policy-probe.mjs) || judged=$?
  [[ "$judged" -eq 3 ]] || break
  echo "::notice::$reason (attempt $attempt of 3)"
done
printf '%s\n' "$verdict" >>"$GITHUB_OUTPUT"
case $judged in
  0) echo "$reason" ;;
  3)
    echo "::error::the policy is unproven: in 3 attempts the probe's session never made every call it was asked for, so no case runs (last attempt: $reason)"
    exit 1
    ;;
  *)
    echo "::error::${reason:-policy-probe.mjs could not judge the probe}, so no case runs"
    exit 1
    ;;
esac
