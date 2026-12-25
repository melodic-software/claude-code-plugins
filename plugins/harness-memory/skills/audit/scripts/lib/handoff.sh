# shellcheck shell=bash

_HANDOFF_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-memory/skills/audit/scripts/lib/candidate-handoff.sh
source "$_HANDOFF_LIB_DIR/candidate-handoff.sh"

handoff_candidate() {
  printf '{"id":"%s","dimension":"%s","summary":"%s","locations":[{"path":"%s"}],"evidence":"%s","rung":3,"confidence":"%s","size_hint":"S","human_gated":%s}' \
    "$(candidate_handoff_json_escape "$1")" "${1%%:*}" "$(candidate_handoff_json_escape "$3")" "$(candidate_handoff_json_escape "$2")" \
    "$(candidate_handoff_json_escape "$4")" "medium-low" "$5"
}

handoff_gap() {
  candidate_handoff_gap "$@"
}

handoff_envelope() {
  local status="ok"
  if [[ -n "$4" ]]; then
    status="partial"
    (($5 == 0)) && status="gap"
  fi
  candidate_handoff_envelope "harness-memory" "audit" "$1" "$2" "$status" "$3" "$4"
}

handoff_from_line() {
  local line="$1" re
  re='^FAIL \[N1\]: (.+) is blocked by a CLAUDE\.md'
  if [[ "$line" =~ $re ]]; then
    handoff_candidate "nested-agents-unwired:${BASH_REMATCH[1]}" "${BASH_REMATCH[1]}" \
      "${BASH_REMATCH[1]} never loads: a CLAUDE.md on its path displaces it and none imports it" "$line" false
    return
  fi
  re='^WARN \[RD1\]: (.+) is always-loaded,'
  if [[ "$line" =~ $re ]]; then
    handoff_candidate "orphan-rule:${BASH_REMATCH[1]}" "${BASH_REMATCH[1]}" \
      "${BASH_REMATCH[1]} is an always-loaded rule that nothing describes or references" "$line" true
    return
  fi
  re='^FAIL \[RF1\]: (.+):[0-9]+ scopes with ([^:]+):,'
  if [[ "$line" =~ $re ]]; then
    handoff_candidate "rule-ignored-key:${BASH_REMATCH[1]}:${BASH_REMATCH[2]}" "${BASH_REMATCH[1]}" \
      "${BASH_REMATCH[1]} scopes with ${BASH_REMATCH[2]}:, which Claude Code ignores, so it loads in every session" "$line" true
    return
  fi
  re='^FAIL \[RF2\]: (.+):[0-9]+ front matter does not parse'
  if [[ "$line" =~ $re ]]; then
    handoff_candidate "rule-frontmatter-unparsable:${BASH_REMATCH[1]}" "${BASH_REMATCH[1]}" \
      "${BASH_REMATCH[1]} has front matter Claude Code cannot parse, so it loads in every session" "$line" true
    return
  fi
  re='^WARN \[M2-missing\]: MEMORY\.md links (.+) but the file does not exist'
  if [[ "$line" =~ $re ]]; then
    handoff_candidate "memory-index-missing:${BASH_REMATCH[1]}" "." \
      "The auto-memory MEMORY.md links ${BASH_REMATCH[1]}, which does not exist" "$line" true
    return
  fi
  re='^WARN \[M2-orphan\]: (.+) exists in the memory dir but is not indexed'
  if [[ "$line" =~ $re ]]; then
    handoff_candidate "memory-index-orphan:${BASH_REMATCH[1]}" "." \
      "Auto-memory topic file ${BASH_REMATCH[1]} is not indexed in MEMORY.md" "$line" true
  fi
}
