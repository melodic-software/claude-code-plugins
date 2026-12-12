# shellcheck shell=bash

handoff_now_ms() {
  local ms
  ms="$(date +%s%3N 2>/dev/null)"
  if [[ "$ms" =~ ^[0-9]+$ ]]; then
    printf '%s\n' "$ms"
  else
    printf '%s000\n' "$(date +%s)"
  fi
}

HANDOFF_START_MS="$(handoff_now_ms)"

handoff_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  printf '%s' "$s"
}

handoff_repo_identity() {
  local url
  url="$(git -C "$1" remote get-url origin 2>/dev/null | tr -d '\r')"
  url="${url%.git}"
  if [[ "$url" =~ ^(https?|ssh)://[^/]+/(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[2]}"
  elif [[ "$url" =~ ^[^@/]+@[^:]+:(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  elif [[ -n "$url" ]]; then
    printf '%s\n' "$url"
  else
    (cd "$1" && pwd -P)
  fi
}

handoff_candidate() {
  local confidence="medium-low"
  printf '{"id":"%s","dimension":"%s","summary":"%s","locations":[{"path":"%s"}],"evidence":"%s","rung":3,"confidence":"%s","size_hint":"S","human_gated":%s}' \
    "$(handoff_escape "$1")" "${1%%:*}" "$(handoff_escape "$3")" "$(handoff_escape "$2")" \
    "$(handoff_escape "$4")" "$confidence" "$5"
}

handoff_gap() {
  printf '{"code":"%s","surface":"%s","detail":"%s"}' \
    "$1" "$(handoff_escape "$2")" "$(handoff_escape "$3")"
}

handoff_envelope() {
  local status="ok" elapsed
  if [[ -n "$4" ]]; then
    status="partial"
    (($5 == 0)) && status="gap"
  fi
  elapsed=$(($(handoff_now_ms) - HANDOFF_START_MS))
  ((elapsed >= 0)) || elapsed=0
  printf '{"schema_version":"candidate-handoff/v1","producer":{"plugin":"harness-memory","skill":"audit","script":"%s"},"repo":"%s","status":"%s","elapsed_ms":%s,"candidates":[%s],"gaps":[%s]}\n' \
    "$1" "$(handoff_escape "$2")" "$status" "$elapsed" "$3" "$4"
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
