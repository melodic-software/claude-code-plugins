#!/usr/bin/env bash
# test-scope: lib/candidate-handoff.sh
# test-scope: lib/json-escape.sh
# test-scope: schemas/candidate-handoff/candidate-handoff.schema.json
# test-scope: plugins/harness-memory/skills/audit/scripts/* plugins/harness-memory/skills/audit/scripts/lib/*
# test-scope: plugins/harness-ops/skills/observability/otel/handoff.sh plugins/harness-ops/skills/observability/otel/otel-sql.sh plugins/harness-ops/skills/observability/scripts/probe-observability-state.sh
# test-scope: plugins/ai-slop/skills/audit/scripts/detect.sh plugins/ai-slop/skills/audit/scripts/lib/* plugins/ai-slop/lib/*
# test-scope: plugins/attribution/skills/audit/scripts/check-stamps.sh plugins/attribution/skills/audit/scripts/lib.sh plugins/attribution/skills/audit/scripts/*.awk plugins/attribution/lib/*
# test-scope: plugins/docs-naming/skills/audit-file-names/scripts/* plugins/docs-naming/scripts/* plugins/docs-naming/lib/*
# test-scope: plugins/instruction-placement/scripts/detect.sh plugins/instruction-placement/scripts/detect-sections.awk plugins/instruction-placement/scripts/envelope-json.awk plugins/instruction-placement/scripts/lib/*
# test-scope: plugins/work-items/skills/measure-delivery/scripts/delivery-metrics.sh plugins/work-items/skills/measure-delivery/scripts/delivery-metrics.jq plugins/work-items/lib/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_CEILING_DIRECTORIES GIT_CONFIG CLAUDE_PROJECT_DIR CC_OTEL_STORE

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$LIB/.." && pwd)"
PLUGINS="$REPO_ROOT/plugins"
_CAND_ASSEMBLED="${PLUGIN_TEST_ASSEMBLED_ROOT:-}"
if [[ -n "$_CAND_ASSEMBLED" && "$_CAND_ASSEMBLED" != /* ]]; then
  _CAND_ASSEMBLED="$REPO_ROOT/$_CAND_ASSEMBLED"
fi
if [[ -n "$_CAND_ASSEMBLED" && -f "$_CAND_ASSEMBLED/.assembled-all" && -d "$_CAND_ASSEMBLED/plugins" ]]; then
  PLUGINS="$_CAND_ASSEMBLED/plugins"
elif [[ -f "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" ]] &&
  bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
  bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --all >/dev/null || exit 2
  PLUGINS="$REPO_ROOT/$(bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --print-root)/plugins"
fi

SCHEMA="$REPO_ROOT/schemas/candidate-handoff/candidate-handoff.schema.json"
VALIDATOR="${CHECK_JSONSCHEMA_BIN:-check-jsonschema}"

# shellcheck source=lib/candidate-handoff.sh
source "$LIB/candidate-handoff.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
TMP="$(cd -P "$TMP" && pwd)"

export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export CLAUDE_CONFIG_DIR="$TMP/claude-cfg"
mkdir -p "$CLAUDE_CONFIG_DIR"

PASSED=0
FAILED=0
pass() {
  PASSED=$((PASSED + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then
    pass "$1"
  else
    fail "$1" "$2" "$3"
  fi
}

validate_envelope() {
  local label="$1" json="$2" f="$TMP/env-$PASSED-$FAILED.json" err
  printf '%s\n' "$json" >"$f"
  if ! jq -e . "$f" >/dev/null 2>&1; then
    fail "$label (valid JSON)" "parsable JSON" "$json"
    return 1
  fi
  pass "$label (valid JSON)"
  if command -v "$VALIDATOR" >/dev/null 2>&1; then
    if err="$("$VALIDATOR" --schemafile "$SCHEMA" "$f" 2>&1)"; then
      pass "$label (schema valid)"
    else
      fail "$label (schema valid)" "valid against candidate-handoff.schema.json" "$err"
      return 1
    fi
  else
    printf 'SKIP: %s (%s not on PATH)\n' "$label (schema valid)" "$VALIDATOR"
  fi
}

command -v git >/dev/null 2>&1 || {
  echo "SKIP: git not on PATH"
  exit 0
}
command -v jq >/dev/null 2>&1 || {
  echo "SKIP: jq not on PATH"
  exit 0
}

now_val="$(candidate_handoff_now_ms)"
if [[ "$now_val" =~ ^[0-9]+$ && "$now_val" -ge 1000000000000 ]]; then
  pass "candidate_handoff_now_ms returns epoch milliseconds"
else
  fail "candidate_handoff_now_ms returns epoch milliseconds" ">= 1000000000000" "$now_val"
fi
elapsed_val="$(candidate_handoff_elapsed_ms)"
if [[ "$elapsed_val" =~ ^[0-9]+$ ]]; then
  pass "candidate_handoff_elapsed_ms returns non-negative integer"
else
  fail "candidate_handoff_elapsed_ms returns non-negative integer" "^[0-9]+$" "$elapsed_val"
fi
clamped_val="$(candidate_handoff_elapsed_ms "$((now_val + 60000))")"
assert_eq "candidate_handoff_elapsed_ms clamps future start to 0" "0" "$clamped_val"

LISTED_SCRIPTS=(
  "plugins/harness-memory/skills/audit/scripts/lib/handoff.sh"
  "plugins/harness-ops/skills/observability/otel/handoff.sh"
  "plugins/ai-slop/skills/audit/scripts/detect.sh"
  "plugins/attribution/skills/audit/scripts/check-stamps.sh"
  "plugins/docs-naming/skills/audit-file-names/scripts/inventory.sh"
  "plugins/instruction-placement/scripts/detect.sh"
  "plugins/work-items/skills/measure-delivery/scripts/delivery-metrics.sh"
)
for rel in "${LISTED_SCRIPTS[@]}"; do
  hits="$(grep -En '^[[:space:]]*(function[[:space:]]+)?[a-z_]*repo_identity[[:space:]]*\(\)' "$REPO_ROOT/$rel" || true)"
  assert_eq "no local repo_identity function in $rel" "" "$hits"
done

FIXTURE="$TMP/fixture-repo"
mkdir -p "$FIXTURE/docs"
printf '# Guide\n\nPlain prose for handoff identity testing.\n' >"$FIXTURE/docs/guide.md"
git -C "$FIXTURE" init -q
git -C "$FIXTURE" config user.name test
git -C "$FIXTURE" config user.email test@example.invalid
git -C "$FIXTURE" config commit.gpgsign false
git -C "$FIXTURE" add docs/guide.md
git -C "$FIXTURE" commit -q -m init

FIXTURE_ABS="$(cd "$FIXTURE" && pwd -P)"

for row in \
  "cred-https|https://user:s3cret@github.com/acme/widgets.git|acme/widgets" \
  "cred-ftp|ftp://user:s3cret@host.example/acme/widgets|acme/widgets" \
  "trailing-slash|https://github.com/acme/widgets/|acme/widgets" \
  "no-path-url|https://user:s3cret@github.com|$FIXTURE_ABS" \
  "at-non-scp|weird:user:s3cret@host|$FIXTURE_ABS"; do
  IFS='|' read -r label url expected <<<"$row"
  git -C "$FIXTURE" remote remove origin 2>/dev/null || true
  git -C "$FIXTURE" remote add origin "$url"
  actual="$(candidate_handoff_repo_identity "$FIXTURE")"
  assert_eq "repo_identity ($label)" "$expected" "$actual"
done

run_producer_repo() {
  local name="$1" dir="$2" out rc=0
  case "$name" in
    harness-memory)
      out="$(bash "$PLUGINS/harness-memory/skills/audit/scripts/audit-spine.sh" --repo "$dir" --json --unattended 2>/dev/null)" || rc=$?
      ;;
    harness-ops)
      out="$(bash "$PLUGINS/harness-ops/skills/observability/scripts/probe-observability-state.sh" --repo "$dir" --json --unattended 2>/dev/null)" || rc=$?
      ;;
    ai-slop)
      out="$(bash "$PLUGINS/ai-slop/skills/audit/scripts/detect.sh" --repo "$dir" --json --unattended 2>/dev/null)" || rc=$?
      ;;
    attribution)
      out="$(bash "$PLUGINS/attribution/skills/audit/scripts/check-stamps.sh" --repo "$dir" --json --unattended --as-of 2026-08-28 2>/dev/null)" || rc=$?
      ;;
    docs-naming)
      out="$(bash "$PLUGINS/docs-naming/skills/audit-file-names/scripts/inventory.sh" --repo "$dir" --json --unattended 2>/dev/null)" || rc=$?
      ;;
    instruction-placement)
      out="$(bash "$PLUGINS/instruction-placement/scripts/detect.sh" --repo "$dir" --json --unattended 2>/dev/null)" || rc=$?
      ;;
    work-items)
      out="$(bash "$PLUGINS/work-items/skills/measure-delivery/scripts/delivery-metrics.sh" --repo "$dir" --json --unattended 2>/dev/null)" || rc=$?
      ;;
    *) return 2 ;;
  esac
  if ((rc != 0)); then
    printf '__EXIT_%d__' "$rc"
    return 1
  fi
  jq -r '.repo' <<<"$out" 2>/dev/null || printf '__INVALID_JSON__'
}

PRODUCERS=(harness-memory harness-ops ai-slop attribution docs-naming instruction-placement work-items)
TABLE_CASES=(
  "https|https://github.com/acme/widgets.git|acme/widgets"
  "ssh|ssh://git@github.com:22/acme/widgets.git|acme/widgets"
  "scp-style|git@github.com:acme/widgets.git|acme/widgets"
  "git://|git://github.com/acme/widgets.git|acme/widgets"
  "local-path|/srv/repos/acme-widgets.git|/srv/repos/acme-widgets"
  "missing||$FIXTURE_ABS"
)

for row in "${TABLE_CASES[@]}"; do
  IFS='|' read -r kind url expected <<<"$row"
  git -C "$FIXTURE" remote remove origin 2>/dev/null || true
  if [[ -n "$url" ]]; then
    git -C "$FIXTURE" remote add origin "$url"
  fi
  lib_repo="$(candidate_handoff_repo_identity "$FIXTURE")"
  assert_eq "table[$kind] lib/candidate-handoff.sh" "$expected" "$lib_repo"
  for producer in "${PRODUCERS[@]}"; do
    got="$(run_producer_repo "$producer" "$FIXTURE")"
    assert_eq "table[$kind] $producer agrees on repo" "$expected" "$got"
  done
done

CTRL_ALL=$'\x01\x02\x07\x08\x0b\x0c\x1b\x1f'
CTRL_SUMMARY="summary with controls ${CTRL_ALL} tab"$'\t'"cr"$'\r'"nl"$'\n'"quote \" and slash \\"
CTRL_PATH="docs/ctrl-${CTRL_ALL}-tab"$'\t'"file.md"
CTRL_EVIDENCE="evidence with ${CTRL_ALL} and"$'\n'"second line"

escaped_summary="$(candidate_handoff_json_escape "$CTRL_SUMMARY")"
decoded_summary="$(printf '"%s"' "$escaped_summary" | jq -r . 2>/dev/null || printf '__PARSE_ERR__')"
assert_eq "json_escape round-trips all control bytes in summary" "$CTRL_SUMMARY" "$decoded_summary"

escaped_path="$(candidate_handoff_json_escape "$CTRL_PATH")"
decoded_path="$(printf '"%s"' "$escaped_path" | jq -r . 2>/dev/null || printf '__PARSE_ERR__')"
assert_eq "json_escape round-trips all control bytes in path" "$CTRL_PATH" "$decoded_path"

cand_direct="$(printf '{"id":"%s","dimension":"control-check","summary":"%s","locations":[{"path":"%s"}],"evidence":"%s","rung":3,"confidence":"%s","size_hint":"S","human_gated":false}' \
  "$(candidate_handoff_json_escape "control-check:$CTRL_PATH")" \
  "$escaped_summary" \
  "$escaped_path" \
  "$(candidate_handoff_json_escape "$CTRL_EVIDENCE")" \
  "medium-low")"
env_direct="$(candidate_handoff_envelope "test-plugin" "audit" "scripts/detect.sh" "acme/widgets" "ok" "$cand_direct" "")"
validate_envelope "direct envelope with control bytes in summary and path" "$env_direct"
assert_eq "direct envelope preserves decoded summary" "$CTRL_SUMMARY" "$(jq -r '.candidates[0].summary' <<<"$env_direct")"
assert_eq "direct envelope preserves decoded path" "$CTRL_PATH" "$(jq -r '.candidates[0].locations[0].path' <<<"$env_direct")"

env_hm="$(
  # shellcheck source=plugins/harness-memory/skills/audit/scripts/lib/handoff.sh
  source "$PLUGINS/harness-memory/skills/audit/scripts/lib/handoff.sh"
  c="$(handoff_candidate "nested-agents-unwired:$CTRL_PATH" "$CTRL_PATH" "$CTRL_SUMMARY" "$CTRL_EVIDENCE" false)"
  handoff_envelope "skills/audit/scripts/audit-spine.sh" "acme/widgets" "$c" "" 1
)"
validate_envelope "harness-memory handoff.sh envelope with control bytes" "$env_hm"
assert_eq "harness-memory envelope preserves decoded summary" "$CTRL_SUMMARY" "$(jq -r '.candidates[0].summary' <<<"$env_hm")"
assert_eq "harness-memory envelope preserves decoded path" "$CTRL_PATH" "$(jq -r '.candidates[0].locations[0].path' <<<"$env_hm")"

env_ho="$(
  # shellcheck source=plugins/harness-ops/skills/observability/otel/handoff.sh
  source "$PLUGINS/harness-ops/skills/observability/otel/handoff.sh"
  g="$(obs_handoff_gap "otel-store-absent" "$CTRL_PATH" "$CTRL_SUMMARY")"
  obs_handoff_envelope "skills/observability/scripts/probe-observability-state.sh" "acme/widgets" "" "$g" "gap"
)"
validate_envelope "harness-ops handoff.sh envelope with control bytes" "$env_ho"
assert_eq "harness-ops envelope preserves decoded gap surface" "$CTRL_PATH" "$(jq -r '.gaps[0].surface' <<<"$env_ho")"
assert_eq "harness-ops envelope preserves decoded gap detail" "$CTRL_SUMMARY" "$(jq -r '.gaps[0].detail' <<<"$env_ho")"

printf '\nPASS=%d FAIL=%d\n' "$PASSED" "$FAILED"
((FAILED == 0))
