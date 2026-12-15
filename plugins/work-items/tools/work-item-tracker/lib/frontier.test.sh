#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=frontier.sh
source "$SCRIPT_DIR/frontier.sh"
source "$SCRIPT_DIR/../tests/lib.sh"

frontier_ids() {
  wit_filter_frontier "$@" | jq -r '[.items[].id] | join(",")'
}

frontier_count() {
  wit_filter_frontier "$@" | jq '.items | length'
}

FIXTURE='{
  "schema_version": "1.0",
  "items": [
    {"id":"github:o/r#1","state":"open","assignees":[],"labels":[],"blocked_by_count":0},
    {"id":"github:o/r#2","state":"open","assignees":[],"labels":[],"blocked_by_count":2},
    {"id":"github:o/r#3","state":"open","assignees":["someone"],"labels":[],"blocked_by_count":0},
    {"id":"github:o/r#4","state":"closed","assignees":[],"labels":[],"blocked_by_count":0},
    {"id":"github:o/r#5","state":"open","assignees":[],"labels":["needs-human"],"blocked_by_count":0}
  ]
}'

IDS="$(frontier_ids false <<<"$FIXTURE")"
assert_eq "default frontier keeps open+unblocked+unassigned" "github:o/r#1,github:o/r#5" "$IDS"
SCHEMA="$(wit_filter_frontier false <<<"$FIXTURE" | jq -r '.schema_version')"
assert_eq "schema_version passthrough" "1.0" "$SCHEMA"

IDS="$(frontier_ids true <<<"$FIXTURE")"
assert_eq "autonomous frontier drops needs-human (default label)" "github:o/r#1" "$IDS"

REMAPPED='{
  "schema_version": "1.0",
  "items": [
    {"id":"github:o/r#1","state":"open","assignees":[],"labels":[],"blocked_by_count":0},
    {"id":"github:o/r#5","state":"open","assignees":[],"labels":["needs-human"],"blocked_by_count":0},
    {"id":"github:o/r#6","state":"open","assignees":[],"labels":["do-not-auto-pick"],"blocked_by_count":0}
  ]
}'
IDS="$(frontier_ids true "do-not-auto-pick" <<<"$REMAPPED")"
assert_eq "autonomous frontier drops the configured remap and the default human-gated label" \
  "github:o/r#1" "$IDS"

EMPTY='{"schema_version":"1.0","items":[]}'
COUNT="$(frontier_count false <<<"$EMPTY")"
assert_eq "empty input yields empty frontier" "0" "$COUNT"

TRUNC='{"schema_version":"1.0","items":[{"id":"github:o/r#4","state":"closed","blocked_by_count":0}],"truncated":true}'
assert_eq "a truncated listing filtered to nothing stays truncated" "true" \
  "$(wit_filter_frontier false <<<"$TRUNC" | jq -c '.truncated')"
assert_eq "a complete listing reports truncated:false" "false" \
  "$(wit_filter_frontier true <<<'{"schema_version":"1.0","items":[],"truncated":false}' | jq -c '.truncated')"
assert_eq "a listing without the flag yields a frontier without it" "false" \
  "$(wit_filter_frontier false <<<"$EMPTY" | jq -c 'has("truncated")')"

SPARSE='{"schema_version":"1.0","items":[{"id":"github:o/r#9","state":"open","blocked_by_count":0}]}'
COUNT="$(frontier_count true <<<"$SPARSE")"
assert_eq "sparse item survives filters" "1" "$COUNT"

CONTAINERS='{
  "schema_version": "1.0",
  "items": [
    {"id":"github:o/r#1","state":"open","assignees":[],"labels":[],"blocked_by_count":0},
    {"id":"github:o/r#10","state":"open","assignees":[],"labels":["spec-container"],"blocked_by_count":0}
  ]
}'
IDS="$(frontier_ids false <<<"$CONTAINERS")"
assert_eq "default frontier excludes the container (spec-container)" "github:o/r#1" "$IDS"
IDS="$(frontier_ids true <<<"$CONTAINERS")"
assert_eq "autonomous frontier also excludes the container" "github:o/r#1" "$IDS"
IDS="$(frontier_ids false <<<'{"schema_version":"1.0","items":[{"id":"github:o/r#11","state":"open","assignees":[],"labels":["work-map"],"blocked_by_count":0}]}')"
assert_eq "the retired work-map label is not the default container label" "github:o/r#11" "$IDS"

WAYFIND='{
  "schema_version": "1.0",
  "items": [
    {"id":"github:o/r#1","state":"open","assignees":[],"labels":["agent-ready"],"blocked_by_count":0},
    {"id":"github:o/r#12","state":"open","assignees":[],"labels":["agent-ready","wayfind: research"],"blocked_by_count":0},
    {"id":"github:o/r#13","state":"open","assignees":[],"labels":["wayfind: task"],"blocked_by_count":0},
    {"id":"github:o/r#14","state":"open","assignees":[],"labels":["area: wayfind:"],"blocked_by_count":0}
  ]
}'
IDS="$(frontier_ids false <<<"$WAYFIND")"
assert_eq "default frontier excludes wayfind: items" "github:o/r#1,github:o/r#14" "$IDS"
IDS="$(frontier_ids true <<<"$WAYFIND")"
assert_eq "autonomous frontier excludes wayfind: items even when agent-ready" \
  "github:o/r#1,github:o/r#14" "$IDS"
COUNT="$(frontier_count false <<<'{"schema_version":"1.0","items":[{"id":"local:a#1","state":"open","labels":[1],"blocked_by_count":0}]}')"
assert_eq "a non-string label does not fail the wayfind check" "1" "$COUNT"

SESSION_OWNED='{
  "schema_version": "1.0",
  "items": [
    {"id":"github:o/r#1","state":"open","assignees":[],"labels":["agent-ready"],"blocked_by_count":0},
    {"id":"github:o/r#15","state":"open","assignees":[],"labels":["agent-ready","session-owned"],"blocked_by_count":0},
    {"id":"github:o/r#16","state":"open","assignees":[],"labels":["mine"],"blocked_by_count":0}
  ]
}'
IDS="$(frontier_ids true <<<"$SESSION_OWNED")"
assert_eq "autonomous frontier drops a session-owned item even when agent-ready" \
  "github:o/r#1,github:o/r#16" "$IDS"
IDS="$(frontier_ids false <<<"$SESSION_OWNED")"
assert_eq "default frontier keeps a session-owned item for the owning session" \
  "github:o/r#1,github:o/r#15,github:o/r#16" "$IDS"
IDS="$(WIT_SESSION_OWNED_LABEL=mine frontier_ids true <<<"$SESSION_OWNED")"
assert_eq "autonomous frontier drops the remapped session-owned label, not the stale default" \
  "github:o/r#1,github:o/r#15" "$IDS"

REMAP_CONTAINER='{
  "schema_version": "1.0",
  "items": [
    {"id":"github:o/r#1","state":"open","assignees":[],"labels":[],"blocked_by_count":0},
    {"id":"github:o/r#10","state":"open","assignees":[],"labels":["spec-container"],"blocked_by_count":0},
    {"id":"github:o/r#11","state":"open","assignees":[],"labels":["decision-map"],"blocked_by_count":0}
  ]
}'
IDS="$(frontier_ids false "needs-human" "decision-map" <<<"$REMAP_CONTAINER")"
assert_eq "explicit container label excludes the remap, not the stale default" \
  "github:o/r#1,github:o/r#10" "$IDS"

WORK_CLASS='{
  "schema_version": "1.0",
  "items": [
    {"id":"github:o/r#1","state":"open","assignees":[],"labels":["agent-ready","work-class: scoped"],"blocked_by_count":0},
    {"id":"github:o/r#2","state":"open","assignees":[],"labels":["agent-ready","work-class: structural"],"blocked_by_count":0},
    {"id":"github:o/r#4","state":"open","assignees":[],"labels":["work-class: read-only"],"blocked_by_count":0},
    {"id":"github:o/r#5","state":"open","assignees":[],"labels":["work-class: mechanical"],"blocked_by_count":0},
    {"id":"github:o/r#12","state":"open","assignees":[],"labels":["agent-ready"],"blocked_by_count":0}
  ]
}'
IDS="$(frontier_ids true <<<"$WORK_CLASS")"
assert_eq "autonomous frontier lists structural and unclassified agent-ready items" \
  "github:o/r#1,github:o/r#2,github:o/r#4,github:o/r#5,github:o/r#12" "$IDS"

UNTRUSTED='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["agent-ready","work-class: scoped"],"blocked_by_count":0},
  {"id":"github:o/r#13","state":"open","assignees":[],"labels":["agent-ready","provenance: untrusted"],"blocked_by_count":0}]}'
IDS="$(frontier_ids true <<<"$UNTRUSTED")"
assert_eq "autonomous frontier drops provenance: untrusted even when agent-ready" \
  "github:o/r#1" "$IDS"
IDS="$(frontier_ids false <<<"$UNTRUSTED")"
assert_eq "default frontier still surfaces a provenance: untrusted item" \
  "github:o/r#1,github:o/r#13" "$IDS"

SIGNAL='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["agent-ready","work-class: scoped"],"blocked_by_count":0},
  {"id":"github:o/r#6","state":"open","assignees":[],"labels":["agent-ready","work-class: scoped","provenance: signal"],"blocked_by_count":0}]}'
IDS="$(frontier_ids true <<<"$SIGNAL")"
assert_eq "autonomous frontier drops provenance: signal even when agent-ready and scoped" \
  "github:o/r#1" "$IDS"
IDS="$(frontier_ids false <<<"$SIGNAL")"
assert_eq "default frontier still surfaces a provenance: signal item" \
  "github:o/r#1,github:o/r#6" "$IDS"

STATUS='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["agent-ready","work-class: scoped"],"blocked_by_count":0},
  {"id":"github:o/r#9","state":"open","assignees":[],"labels":["agent-ready","needs-owner-decision"],"blocked_by_count":0},
  {"id":"github:o/r#10","state":"open","assignees":[],"labels":["agent-ready","needs-reporter-info"],"blocked_by_count":0},
  {"id":"github:o/r#11","state":"open","assignees":[],"labels":["needs-spec"],"blocked_by_count":0}]}'
IDS="$(frontier_ids true <<<"$STATUS")"
assert_eq "autonomous frontier drops needs-owner-decision and needs-info even when agent-ready, and a parked needs-spec item" \
  "github:o/r#1" "$IDS"
IDS="$(frontier_ids false <<<"$STATUS")"
assert_eq "default frontier still surfaces needs-owner-decision, needs-info and needs-spec items" \
  "github:o/r#1,github:o/r#9,github:o/r#10,github:o/r#11" "$IDS"

CASED='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["agent-ready"],"blocked_by_count":0},
  {"id":"github:o/r#2","state":"open","assignees":[],"labels":["Needs-Human"],"blocked_by_count":0},
  {"id":"github:o/r#3","state":"open","assignees":[],"labels":["NEEDS-OWNER-DECISION"],"blocked_by_count":0},
  {"id":"github:o/r#4","state":"open","assignees":[],"labels":["Provenance: Untrusted"],"blocked_by_count":0},
  {"id":"github:o/r#5","state":"open","assignees":[],"labels":["Session-Owned"],"blocked_by_count":0}]}'
IDS="$(frontier_ids true <<<"$CASED")"
assert_eq "autonomous frontier drops hold labels in any letter case" "github:o/r#1" "$IDS"
for auto in true false; do
  for labels in '"needs-human"' 7 '{"needs-human":true}' '{"a":"needs-human"}'; do
    if OUT="$(wit_filter_frontier "$auto" <<<'{"schema_version":"1.0","items":[
      {"id":"github:o/r#1","state":"open","assignees":[],"labels":'"$labels"',"blocked_by_count":0}]}' 2>/dev/null)"; then
      fail "frontier lists nothing when an adapter's labels are no list (autonomous $auto, $labels)" "failure" "$OUT"
    else
      pass "frontier lists nothing when an adapter's labels are no list (autonomous $auto, $labels)"
    fi
  done
done
IDS="$(WIT_WAYFIND_PREFIX=Map: frontier_ids false <<<'{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["a"],"blocked_by_count":0},
  {"id":"github:o/r#2","state":"open","assignees":[],"labels":["map: task"],"blocked_by_count":0},
  {"id":"github:o/r#3","state":"open","assignees":[],"labels":["MAP: task"],"blocked_by_count":0}]}')"
assert_eq "frontier drops the wayfind prefix in any letter case" "github:o/r#1" "$IDS"
IDS="$(WIT_SESSION_OWNED_LABEL=agent-session frontier_ids true <<<'{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["agent-ready"],"blocked_by_count":0},
  {"id":"github:o/r#2","state":"open","assignees":[],"labels":["Agent-Session"],"blocked_by_count":0}]}')"
assert_eq "autonomous frontier drops a remapped session-owned label in any letter case" "github:o/r#1" "$IDS"
IDS="$(WIT_SESSION_OWNED_LABEL=Mine WIT_HOLD_LABELS_JSON='["On Hold"]' frontier_ids true Human-Review Spec-Map <<<'{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["agent-ready"],"blocked_by_count":0},
  {"id":"github:o/r#2","state":"open","assignees":[],"labels":["mine"],"blocked_by_count":0},
  {"id":"github:o/r#3","state":"open","assignees":[],"labels":["spec-map"],"blocked_by_count":0},
  {"id":"github:o/r#4","state":"open","assignees":[],"labels":["on hold"],"blocked_by_count":0},
  {"id":"github:o/r#5","state":"open","assignees":[],"labels":["human-review"],"blocked_by_count":0}]}')"
assert_eq "autonomous frontier drops labels configured in another letter case" "github:o/r#1" "$IDS"

SCOPED='{"schema_version":"1.0","items":[
  {"id":"github:o/r#7","state":"open","assignees":[],"labels":["work-class: scoped"],"blocked_by_count":0}]}'
COUNT="$(frontier_count true <<<"$SCOPED")"
assert_eq "C3 scoped is not floored by the frontier" "1" "$COUNT"

NEARMISS='{"schema_version":"1.0","items":[
  {"id":"github:o/r#8","state":"open","assignees":[],"labels":["provenance: untrusted-lite"],"blocked_by_count":0}]}'
COUNT="$(frontier_count true <<<"$NEARMISS")"
assert_eq "floor matching is exact, not substring" "1" "$COUNT"

STATUSED='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["needs-human"],"blocked_by_count":0,"status":"agent-ready"},
  {"id":"github:o/r#2","state":"open","assignees":[],"labels":[],"blocked_by_count":0,"status":"needs-owner-decision"},
  {"id":"github:o/r#3","state":"open","assignees":[],"labels":["needs-reporter-info"],"blocked_by_count":0,"status":null},
  {"id":"github:o/r#4","state":"open","assignees":[],"labels":["agent-ready"],"blocked_by_count":0,"status":"needs-spec"},
  {"id":"github:o/r#5","state":"open","assignees":[],"labels":[],"blocked_by_count":0,"status":"ready"},
  {"id":"github:o/r#6","state":"open","assignees":[],"labels":["needs-reporter-info"],"blocked_by_count":0,"status":"agent-ready"}]}'
assert_eq "on field storage a field hold holds, and a hold label holds only when the field is unset" \
  "github:o/r#1,github:o/r#5,github:o/r#6" "$(frontier_ids true <<<"$STATUSED")"
assert_eq "the default frontier ignores status" "6" "$(frontier_count false <<<"$STATUSED")"

MIRRORED='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":[],"blocked_by_count":0,"status":"needs-triage"},
  {"id":"github:o/r#2","state":"open","assignees":[],"labels":["agent-ready","needs-spec"],"blocked_by_count":0,"status":"needs-spec"},
  {"id":"github:o/r#3","state":"open","assignees":[],"labels":["needs-owner-decision"],"blocked_by_count":0,"status":"needs-owner-decision"},
  {"id":"github:o/r#5","state":"open","assignees":[],"labels":["status: ready","agent-ready"],"blocked_by_count":0,"status":"agent-ready"},
  {"id":"github:o/r#6","state":"open","assignees":[],"labels":["needs-human","agent-ready"],"blocked_by_count":0,"status":"needs-human"}]}'
assert_eq "a mirroring field changes no frontier answer" \
  "$(jq -c '.items |= map(del(.status))' <<<"$MIRRORED" | frontier_ids true)" "$(frontier_ids true <<<"$MIRRORED")"

CONFIGURED='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["needs-owner-decision"],"blocked_by_count":0},
  {"id":"github:o/r#2","state":"open","assignees":[],"labels":["on hold"],"blocked_by_count":0},
  {"id":"github:o/r#3","state":"open","assignees":[],"labels":[],"blocked_by_count":0,"status":"needs-human"},
  {"id":"github:o/r#4","state":"open","assignees":[],"labels":[],"blocked_by_count":0,"status":"parked"},
  {"id":"github:o/r#5","state":"open","assignees":[],"labels":["parked"],"blocked_by_count":0,"status":"parked"},
  {"id":"github:o/r#6","state":"open","assignees":[],"labels":["wayfind: task"],"blocked_by_count":0},
  {"id":"github:o/r#7","state":"open","assignees":[],"labels":["map: task"],"blocked_by_count":0}]}'
assert_eq "configured hold lists and wayfind prefix decide the autonomous frontier" \
  "github:o/r#1,github:o/r#3,github:o/r#6" \
  "$(WIT_HOLD_LABELS_JSON='["on hold"]' WIT_HOLD_STATES_JSON='["parked"]' \
    WIT_WAYFIND_PREFIX='map:' frontier_ids true <<<"$CONFIGURED")"

GATED_FIELD='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["needs-human","gated"],"blocked_by_count":0,"status":"agent-ready"}]}'
assert_eq "on field storage neither human-gated name holds as a label" \
  "github:o/r#1" "$(frontier_ids true gated <<<"$GATED_FIELD")"

UNSET='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["needs-human"],"blocked_by_count":0,"status":null},
  {"id":"github:o/r#2","state":"open","assignees":[],"labels":["needs-spec"],"blocked_by_count":0,"status":null},
  {"id":"github:o/r#3","state":"open","assignees":[],"labels":["agent-ready"],"blocked_by_count":0,"status":null}]}'
assert_eq "an unset field status leaves the labels to decide the hold" \
  "github:o/r#3" "$(frontier_ids true <<<"$UNSET")"
UNSET_REMAPPED='{"schema_version":"1.0","items":[
  {"id":"github:o/r#1","state":"open","assignees":[],"labels":["gated"],"blocked_by_count":0,"status":null},
  {"id":"github:o/r#2","state":"open","assignees":[],"labels":["area: ci"],"blocked_by_count":0,"status":null}]}'
assert_eq "an unset field status is held by the remapped human-gated label alone" \
  "github:o/r#2" "$(frontier_ids true gated <<<"$UNSET_REMAPPED")"

LABELED='{"schema_version":"1.0","truncated":true,"items":[
  {"id":"github:o/r#1","labels":["area: ci"]},
  {"id":"github:o/r#2","labels":["Area: CI"]},
  {"id":"github:o/r#3","labels":["area: ci-extra","area: ci"]},
  {"id":"github:o/r#4","labels":["area: ci-extra"]},
  {"id":"github:o/r#5"}]}'
assert_eq "label filter keeps only exact matches" "github:o/r#1,github:o/r#3" \
  "$(wit_filter_label "area: ci" <<<"$LABELED" | jq -r '[.items[].id] | join(",")')"
assert_eq "label filter passes truncated through" "true" \
  "$(wit_filter_label "area: ci" <<<"$LABELED" | jq -c '.truncated')"

[[ $FAILED -eq 0 ]] || exit 1
