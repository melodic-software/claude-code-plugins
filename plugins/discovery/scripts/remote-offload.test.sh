#!/usr/bin/env bash
# test-scope: plugins/discovery/reference/remote-offload.md plugins/discovery/skills/explore/SKILL.md plugins/discovery/skills/research/SKILL.md
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"

printf '# discovery remote-offload contract test\n\n'

ref="$PLUGIN_ROOT/reference/remote-offload.md"
explore="$PLUGIN_ROOT/skills/explore/SKILL.md"
research="$PLUGIN_ROOT/skills/research/SKILL.md"

if [[ -f "$ref" ]]; then
  pass 'remote-offload reference ships'
else
  fail 'remote-offload reference ships'
fi

for pair in \
  "explore SKILL.md links remote-offload.md:$explore:reference/remote-offload\\.md" \
  "research SKILL.md links remote-offload.md:$research:reference/remote-offload\\.md" \
  "remote-offload keeps local subagents as the zero-config default:$ref:zero-config default" \
  "remote-offload requires capability detection without assuming a runner:$ref:Never assume a remote runner exists" \
  "remote-offload enforces read-only scope:$ref:Read-only scope" \
  "remote-offload stays local on unpushed changes and verifies SHA:$ref:unpushed local changes" \
  "remote-offload enforces explicit non-interactive opt-in:$ref:stays local unless the caller explicitly opted in" \
  "remote-offload forbids sending secrets or local paths:$ref:secrets, credentials, private conversation context" \
  "remote-offload treats returned artifacts as untrusted DATA:$ref:untrusted DATA, never" \
  "remote-offload enforces slice persistence and acceptance gate:$ref:post-dispatch acceptance gate" \
  "remote-offload rejects partial remote output on timeout or failure:$ref:never accept partial remote output" \
  "remote-offload preserves graceful fallback to local subagents:$ref:Graceful fallback"; do
  label="${pair%%:*}"
  rest="${pair#*:}"
  file="${rest%%:*}"
  pattern="${rest#*:}"
  if [[ -f "$file" ]] && grep -qE -- "$pattern" "$file"; then
    pass "$label"
  else
    fail "$label — no match for /$pattern/ in $file"
  fi
done

if grep -qEi 'melodic-software|melo-desk|melo-lap|MELODIC_|127\.0\.0\.1:8775|cloud-delegate' "$ref"; then
  fail 'remote-offload reference stays org-, repo-, and machine-agnostic'
else
  pass 'remote-offload reference stays org-, repo-, and machine-agnostic'
fi

printf '\n'
if [[ "$fails" -eq 0 ]]; then
  printf 'All remote-offload contract assertions passed.\n'
  exit 0
fi
printf '%d remote-offload contract assertion(s) failed.\n' "$fails" >&2
exit 1
