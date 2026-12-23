#!/usr/bin/env bash
# shellcheck disable=SC2154  # FAILED/CASE_NUM initialized by sourced tests/lib.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TRACKER="$SCRIPT_DIR/../work-item-tracker.sh"
gh_state_dir="${GHX_STATE_DIR:-}"
source "$SCRIPT_DIR/../tests/lib.sh"
GHX_STATE_DIR="$gh_state_dir"
# shellcheck source=../lib/binding.sh
source "$SCRIPT_DIR/../lib/binding.sh"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  echo "usage: run-conformance.sh --binding <name>  (runs the abstract seam conformance suite through the core CLI against the named adapter binding under bindings/<name>.sh)"
  exit 0
fi

usage_error() {
  echo "usage: run-conformance.sh --binding <name>" >&2
  exit 2
}

binding_name=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --binding)
      [[ $# -ge 2 ]] || usage_error
      binding_name="$2"
      shift 2
      ;;
    *)
      usage_error
      ;;
  esac
done
[[ -n "$binding_name" ]] || usage_error
if ! [[ "$binding_name" =~ ^[a-z][a-z0-9-]*$ ]]; then
  echo "run-conformance: invalid binding name '$binding_name' (expected ^[a-z][a-z0-9-]*\$)" >&2
  exit 2
fi
resolve_binding_file() {
  local name="$1" root
  if [[ -n "${WIT_CONFORMANCE_BINDINGS_DIR:-}" ]]; then
    printf '%s\n' "$WIT_CONFORMANCE_BINDINGS_DIR/$name.sh"
    return 0
  fi
  if root="$(wit_project_root)"; then
    local local_file="$root/tools/work-item-tracker/conformance/bindings/$name.sh"
    if [[ -f "$local_file" ]]; then
      printf '%s\n' "$local_file"
      return 0
    fi
  fi
  printf '%s\n' "$SCRIPT_DIR/bindings/$name.sh"
}

BINDING_FILE_SH="$(resolve_binding_file "$binding_name")"
[[ -f "$BINDING_FILE_SH" ]] || {
  echo "run-conformance: no binding for '$binding_name' (searched consumer-local then plugin-bundled) — last tried $BINDING_FILE_SH" >&2
  exit 2
}

CB_REPO=""
# shellcheck source=/dev/null
source "$BINDING_FILE_SH"
cb_setup
BINDING_DIR="$(mktemp -d)"
cp "$WORK_ITEM_TRACKER_BINDING" "$BINDING_DIR/binding.json"
export WORK_ITEM_TRACKER_BINDING="$BINDING_DIR/binding.json"
trap 'cb_teardown; rm -rf "$BINDING_DIR"' EXIT

repo_args=()
[[ -n "$CB_REPO" ]] && repo_args=(--repo "$CB_REPO")

WIT_OUT=""

wit_case() {
  local label="$1" expected_rc="$2" rc
  shift 2
  WIT_OUT="$(bash "$TRACKER" "$@" 2>/dev/null)"
  rc=$?
  assert_eq "$label (exit code)" "$expected_rc" "$rc"
  case "$WIT_OUT" in
    *$'\r'*) fail "$label (stdout CR-free)" "no CR" "CR present" ;;
    *) pass "$label (stdout CR-free)" ;;
  esac
}

wit_out() {
  jq -r "$1" <<<"$WIT_OUT"
}

wit_out_ids() {
  jq -c '[.items[].id]' <<<"$WIT_OUT"
}

assert_schema_version() {
  assert_eq "$1 (schema_version)" "1.0" "$(wit_out '.schema_version')"
}

assert_truncated_flag() {
  assert_eq "$1 (truncated is a boolean)" "boolean" "$(wit_out '.truncated | type')"
}

RUN_TAG="conf-$(date -u +%Y%m%dT%H%M%SZ)-$$"

wit_case "capabilities" 0 capabilities
assert_schema_version "capabilities"
PROVIDER="$(wit_out '.provider')"
# Checked on JSON type: jq -r prints null for a JSON null and for the string "null" alike:
# https://jqlang.org/manual/
if jq -e '.provider | type == "string" and length > 0' <<<"$WIT_OUT" >/dev/null; then
  pass "capabilities names a provider"
else
  fail "capabilities names a provider" "JSON string of length > 0" "$(jq -c '.provider' <<<"$WIT_OUT")"
fi
CAPS="$WIT_OUT"

wit_case "no verb → usage" 2
wit_case "unknown verb → usage" 2 definitely-not-a-verb
WIT_OUT="$(WORK_ITEM_TRACKER_BINDING="/nonexistent-$$.json" bash "$TRACKER" capabilities 2>/dev/null)"
assert_eq "missing binding → exit 3" "3" "$?"

OVERRIDE_PATH="$(wit_override_path "$WORK_ITEM_TRACKER_BINDING")"
printf '%s\n' '{"config":{"lease_ttl_hours":1}}' >"$OVERRIDE_PATH"
wit_case "allowlisted personal override key merges; verbs still dispatch" 0 capabilities
printf '%s\n' '{"provider":"someone-elses-provider"}' >"$OVERRIDE_PATH"
WIT_OUT="$(bash "$TRACKER" capabilities 2>/dev/null)"
assert_eq "non-overridable personal override key → exit 3" "3" "$?"
rm -f "$OVERRIDE_PATH"
wit_case "personal override removal restores the team binding" 0 capabilities

SKEW_ROOT="$(mktemp -d)"
mkdir -p "$SKEW_ROOT/$PROVIDER"
SKEW_MANIFEST="$SKEW_ROOT/$PROVIDER/capabilities.json"

write_skew_manifest() {
  printf '{"schema_version":"%s","provider":"%s","verbs":{"capabilities":true}}\n' \
    "$1" "$PROVIDER" >"$SKEW_MANIFEST"
}

write_skew_manifest "99.0"
SKEW_ERR="$(WIT_ADAPTERS_DIR="$SKEW_ROOT" bash "$TRACKER" capabilities 2>&1 >/dev/null)"
assert_eq "major-skew manifest refused (exit code)" "3" "$?"
assert_contains "major-skew stderr names both versions" "$SKEW_ERR" "99.0"

cat >"$SKEW_ROOT/$PROVIDER/capabilities.sh" <<EOF
#!/usr/bin/env bash
jq -c . "$SKEW_MANIFEST"
EOF
write_skew_manifest "1.99"
WIT_OUT="$(WIT_ADAPTERS_DIR="$SKEW_ROOT" bash "$TRACKER" capabilities 2>/dev/null)"
assert_eq "newer-minor manifest proceeds (exit code)" "0" "$?"
SKEW_ERR="$(WIT_ADAPTERS_DIR="$SKEW_ROOT" bash "$TRACKER" capabilities 2>&1 >/dev/null)"
assert_contains "newer-minor proceeds with a stderr notice" "$SKEW_ERR" "newer than core"
rm -rf "$SKEW_ROOT"

verb_supported() {
  [[ "$(jq -r --arg v "$1" '.verbs[$v] // false' <<<"$CAPS")" == "true" ]]
}

FAKE_ID="$PROVIDER:conformance/x#1"

wit_case_if_unsupported() {
  verb_supported "$1" || wit_case "unsupported $1 → exit 6" 6 "$@"
}

wit_case_if_unsupported create-item --title x
wit_case_if_unsupported get-item "$FAKE_ID"
wit_case_if_unsupported claim "$FAKE_ID"
wit_case_if_unsupported renew-lease "$FAKE_ID" --lease-comment-id 1
wit_case_if_unsupported release "$FAKE_ID" --lease-comment-id 1
wit_case_if_unsupported reclaim "$FAKE_ID"
wit_case_if_unsupported link-blocks "$FAKE_ID" --blocked-by "$FAKE_ID"
wit_case_if_unsupported add-sub-item "$FAKE_ID" --parent "$FAKE_ID"
wit_case_if_unsupported label-provenance "$FAKE_ID" --label agent-ready
wit_case_if_unsupported set-fields "$FAKE_ID" --field 1=2
wit_case_if_unsupported set-labels "$FAKE_ID" --add needs-human
wit_case_if_unsupported set-native-status "$FAKE_ID" --status Done
wit_case_if_unsupported get-field-options --field Size
wit_case_if_unsupported get-statuses --field "Work status" "$FAKE_ID"
wit_case_if_unsupported add-recurrence "$FAKE_ID" --source-link https://example.com/1 --note seen
wit_case_if_unsupported put-artifact "$FAKE_ID" --body "x" --name "a.md"
wit_case_if_unsupported list-artifacts "$FAKE_ID"
wit_case_if_unsupported get-artifact "$FAKE_ID" --artifact 1
wit_case_if_unsupported link-relates "$FAKE_ID" --related-to "$FAKE_ID"
wit_case_if_unsupported unlink-relates "$FAKE_ID" --related-to "$FAKE_ID"
wit_case_if_unsupported list-relates "$FAKE_ID"
if ! verb_supported list-items; then
  wit_case "unsupported list-items gates list-frontier → exit 6" 6 list-frontier
fi
if ! verb_supported list-sub-items; then
  wit_case "unsupported list-sub-items → exit 6" 6 list-sub-items "$FAKE_ID"
  wit_case "unsupported list-sub-items gates list-frontier --parent → exit 6" 6 list-frontier --parent "$FAKE_ID"
fi

wit_case "status-storage" 0 status-storage "${repo_args[@]+"${repo_args[@]}"}"
assert_schema_version "status-storage"
assert_eq "status-storage names field or labels" "ok" "$(wit_out 'if (.storage == "field" and .field == "Work status")
  or (.storage == "labels" and .field == null) then "ok" else "bad" end')"
if ! verb_supported get-field-options; then
  assert_eq "status-storage without get-field-options → labels" "labels" "$(wit_out '.storage')"
else
  wit_case "get-field-options absent field" 0 get-field-options --field "conformance-absent-field" "${repo_args[@]+"${repo_args[@]}"}"
  assert_schema_version "get-field-options"
  assert_eq "get-field-options absent field → null field_id, empty options" "null|[]" \
    "$(wit_out '"\(.field_id)|\(.options | tojson)"')"
fi

ITEM_A_ID="" ITEM_B_ID=""
if verb_supported create-item; then
  wit_case "create-item without --title → usage" 2 create-item "${repo_args[@]+"${repo_args[@]}"}"
  wit_case "create-item A" 0 create-item --title "$RUN_TAG A" --body "conformance" "${repo_args[@]+"${repo_args[@]}"}"
  assert_schema_version "create-item A"
  ITEM_A_ID="$(wit_out '.id')"
  if [[ "$ITEM_A_ID" =~ ^[a-z0-9][a-z0-9-]*:[^#[:space:]]+#[0-9]+$ ]]; then
    pass "create-item A id grammar"
  else
    fail "create-item A id grammar" "provider:owner/repo#number" "$ITEM_A_ID"
  fi
  assert_eq "create-item A state open" "open" "$(wit_out '.state')"
  wit_case "create-item B" 0 create-item --title "$RUN_TAG B" "${repo_args[@]+"${repo_args[@]}"}"
  ITEM_B_ID="$(wit_out '.id')"

  if [[ -n "$ITEM_A_ID" && -n "$ITEM_B_ID" ]]; then
    wit_case "create-item C with --parent + --blocked-by" 0 \
      create-item --title "$RUN_TAG C" --parent "$ITEM_A_ID" --blocked-by "$ITEM_B_ID" \
      "${repo_args[@]+"${repo_args[@]}"}"
    assert_eq "create-item C parent_id" "$ITEM_A_ID" "$(wit_out '.parent_id')"
    assert_eq "create-item C blocked_by_count" "1" "$(wit_out '.blocked_by_count')"
  fi
fi

if verb_supported get-item && [[ -n "$ITEM_A_ID" ]]; then
  wit_case "get-item malformed id → usage" 2 get-item "not-an-id"
  missing_id="$(sed -E 's/#[0-9]+$/#999999/' <<<"$ITEM_A_ID")"
  wit_case "get-item nonexistent → exit 5" 5 get-item "$missing_id"
  wit_case "get-item A" 0 get-item "$ITEM_A_ID"
  assert_schema_version "get-item A"
  assert_eq "get-item A unblocked" "0" "$(wit_out '.blocked_by_count')"
  assert_eq "get-item A carries no state_history unasked" "false" "$(wit_out 'has("state_history")')"
  wit_case "get-item A --history" 0 get-item "$ITEM_A_ID" --history
  assert_schema_version "get-item A --history"
  if [[ "$(jq -r '.features.state_history // false' <<<"$CAPS")" == "true" ]]; then
    assert_eq "get-item A --history: read, no events, no reopens" "true|[]|0" \
      "$(wit_out '"\(.state_history.available)|\(.state_history.events | tojson)|\(.state_history.reopen_count)"')"
  else
    assert_eq "get-item A --history: not available, no events" "false|null|null" \
      "$(wit_out '"\(.state_history.available)|\(.state_history.events)|\(.state_history.reopen_count)"')"
    assert_eq "get-item A --history: reason given" "true" "$(wit_out '.state_history.reason | type == "string" and length > 0')"
  fi
fi

if verb_supported change-link; then
  link_id="${ITEM_A_ID:-$FAKE_ID}"
  wit_case "change-link malformed id → usage" 2 change-link "not-an-id"
  wit_case "change-link" 0 change-link "$link_id"
  assert_schema_version "change-link"
  assert_eq "change-link item_id echoes the id" "$link_id" "$(wit_out '.item_id')"
  assert_eq "change-link shape" "ok" "$(wit_out 'if (.refs | type) == "string" and (.refs | length) > 0
    and ((.closes | type) == "string" or .closes == null)
    and (.branch_ref | type) == "string" and (.branch_ref | length) > 0 then "ok" else "bad" end')"
  branch_ref="$(wit_out '.branch_ref')"
  assert_eq "manifest declares a change_link.branch_pattern" "string" \
    "$(jq -r '.change_link.branch_pattern | type' <<<"$CAPS")"
  if [[ -n "$ITEM_A_ID" ]]; then
    item_repo="$(sed -E 's/^[^:]+:([^#]+)#.*$/\1/' <<<"$ITEM_A_ID")"
    wit_case "change-link --branch" 0 change-link --branch "feat/${branch_ref}-conformance" --repo "$item_repo"
    assert_eq "change-link --branch round-trips to the item" "$ITEM_A_ID" "$(wit_out '.item_id')"
  fi
  wit_case "change-link --branch without an item reference → exit 5" 5 change-link --branch "conformance"
else
  wit_case "unsupported change-link → exit 6" 6 change-link "$FAKE_ID"
fi

if verb_supported link-blocks && [[ -n "$ITEM_A_ID" && -n "$ITEM_B_ID" ]]; then
  wit_case "link-blocks B blocked-by A" 0 link-blocks "$ITEM_B_ID" --blocked-by "$ITEM_A_ID"
  wit_case "get-item B sees open blocker" 0 get-item "$ITEM_B_ID"
  assert_eq "B blocked_by_count" "1" "$(wit_out '.blocked_by_count')"
fi
if verb_supported add-sub-item && [[ -n "$ITEM_A_ID" && -n "$ITEM_B_ID" ]]; then
  wit_case "add-sub-item B under A" 0 add-sub-item "$ITEM_B_ID" --parent "$ITEM_A_ID"
  wit_case "get-item B sees parent" 0 get-item "$ITEM_B_ID"
  assert_eq "B parent_id" "$ITEM_A_ID" "$(wit_out '.parent_id')"
fi

if verb_supported list-sub-items && verb_supported add-sub-item && [[ -n "$ITEM_A_ID" && -n "$ITEM_B_ID" ]]; then
  wit_case "list-sub-items A" 0 list-sub-items "$ITEM_A_ID"
  assert_schema_version "list-sub-items A"
  assert_truncated_flag "list-sub-items A"
  assert_contains "A's children hold B" "$(wit_out_ids)" "$ITEM_B_ID"
  assert_eq "enumerated child B is re-parented to A" "$ITEM_A_ID" "$(wit_out '.items[0].parent_id')"
  wit_case "list-sub-items malformed parent id → usage" 2 list-sub-items "not-an-id"

  wit_case "list-frontier --parent A" 0 list-frontier --parent "$ITEM_A_ID"
  assert_schema_version "list-frontier --parent A"
  assert_truncated_flag "list-frontier --parent A"
  assert_not_contains "scoped frontier drops blocked child B" "$(wit_out_ids)" "$ITEM_B_ID"
fi

if verb_supported list-items && [[ -n "$ITEM_A_ID" && -n "$ITEM_B_ID" ]]; then
  wit_case "list-frontier" 0 list-frontier "${repo_args[@]+"${repo_args[@]}"}"
  assert_schema_version "list-frontier"
  assert_truncated_flag "list-frontier"
  frontier_ids="$(wit_out_ids)"
  assert_contains "frontier holds unblocked A" "$frontier_ids" "$ITEM_A_ID"
  assert_not_contains "frontier drops blocked B" "$frontier_ids" "$ITEM_B_ID"

  wit_case "list-frontier --autonomous" 0 list-frontier --autonomous "${repo_args[@]+"${repo_args[@]}"}"
  assert_schema_version "list-frontier --autonomous"
  assert_contains "autonomous frontier holds unblocked A" "$(wit_out_ids)" "$ITEM_A_ID"
  assert_eq "autonomous frontier statuses are names or null" "true" \
    "$(wit_out '[.items[] | select(has("status")) | .status | (type == "string" or type == "null")] | all')"

  wit_case "list-items" 0 list-items "${repo_args[@]+"${repo_args[@]}"}"
  assert_schema_version "list-items"
  assert_truncated_flag "list-items"
  assert_contains "list-items holds open A" "$(wit_out_ids)" "$ITEM_A_ID"
  assert_eq "list-items rows carry created_at as a UTC timestamp or null" "true" \
    "$(wit_out '[.items[] | has("created_at") and (.created_at == null
      or (.created_at | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")))] | all')"
  assert_eq "list-items rows carry milestone as a name or null" "true" \
    "$(wit_out '[.items[] | .milestone == null or (.milestone | type == "string" and length > 0)] | all')"
  assert_eq "list-items rows carry native_status as a name or null" "true" \
    "$(wit_out '[.items[] | .native_status == null or (.native_status | type == "string" and length > 0)] | all')"
  wit_case "list-items --label nobody carries" 0 list-items --label "$RUN_TAG-absent" "${repo_args[@]+"${repo_args[@]}"}"
  assert_truncated_flag "list-items --label"
  assert_eq "list-items --label nobody carries holds no items" "0" "$(wit_out '.items | length')"
  wit_case "list-frontier --label nobody carries" 0 list-frontier --label "$RUN_TAG-absent" "${repo_args[@]+"${repo_args[@]}"}"
  assert_eq "list-frontier --label nobody carries holds no items" "0" "$(wit_out '.items | length')"

  if verb_supported set-labels; then
    wit_case "set-status holds A via status-storage" 0 set-status "$ITEM_A_ID" needs-human
    assert_schema_version "set-status hold"
    assert_eq "set-status hold marks held:true" "true" "$(wit_out '.held')"
    wit_case "list-frontier --autonomous drops held A" 0 list-frontier --autonomous "${repo_args[@]+"${repo_args[@]}"}"
    assert_not_contains "held A leaves autonomous frontier" "$(wit_out_ids)" "$ITEM_A_ID"
    wit_case "set-status releases A back to agent-ready" 0 set-status "$ITEM_A_ID" agent-ready
    assert_eq "set-status release marks held:false" "false" "$(wit_out '.held')"
    wit_case "list-frontier --autonomous restores released A" 0 list-frontier --autonomous "${repo_args[@]+"${repo_args[@]}"}"
    assert_contains "released A returns to autonomous frontier" "$(wit_out_ids)" "$ITEM_A_ID"
  fi
fi

if verb_supported claim && [[ -n "$ITEM_A_ID" ]]; then
  wit_case "claim A" 0 claim "$ITEM_A_ID" --session-id "$RUN_TAG-s1"
  assert_schema_version "claim A"
  HOLDER="$(wit_out '.holder')"
  LEASE_CID="$(wit_out '.lease_comment_id')"
  if [[ -n "$HOLDER" && "$HOLDER" != "null" ]]; then
    pass "claim holder set"
  else
    fail "claim holder set" "non-empty holder" "$HOLDER"
  fi

  wit_case "second claim backs off → exit 7" 7 claim "$ITEM_A_ID" --session-id "$RUN_TAG-s2"

  if verb_supported renew-lease && [[ "$LEASE_CID" =~ ^[0-9]+$ ]]; then
    wit_case "renew-lease A" 0 renew-lease "$ITEM_A_ID" --lease-comment-id "$LEASE_CID"
    assert_schema_version "renew-lease A"
    if [[ -n "$ITEM_B_ID" ]]; then
      wit_case "renew-lease rejects a foreign item's comment → exit 7" 7 \
        renew-lease "$ITEM_B_ID" --lease-comment-id "$LEASE_CID"
    fi
  fi

  if verb_supported list-items; then
    wit_case "frontier drops claimed A" 0 list-frontier "${repo_args[@]+"${repo_args[@]}"}"
    assert_not_contains "claimed A left frontier" "$(wit_out_ids)" "$ITEM_A_ID"
  fi

  if verb_supported reclaim; then
    wit_case "reclaim live lease is a no-op" 0 reclaim "$ITEM_A_ID"
    assert_eq "live lease not reclaimed" "false" "$(wit_out '.reclaimed')"
    reclaim_reason="$(wit_out '.reason')"
    assert_contains "reclaim picked the active lease" "$reclaim_reason" "live"
    assert_not_contains "…and not the superseded one" "$reclaim_reason" "superseded"

    if [[ -n "$ITEM_B_ID" ]]; then
      wit_case "claim B with ttl 0" 0 claim "$ITEM_B_ID" --ttl-hours 0 --session-id "$RUN_TAG-s3"
      wit_case "reclaim expired B" 0 reclaim "$ITEM_B_ID"
      assert_eq "expired lease reclaimed" "true" "$(wit_out '.reclaimed')"
      wit_case "get-item B after reclaim" 0 get-item "$ITEM_B_ID"
      assert_eq "reclaim cleared assignees" "0" "$(wit_out '.assignees | length')"
    fi
  fi

  if verb_supported release && [[ "$LEASE_CID" =~ ^[0-9]+$ ]]; then
    if [[ -n "$ITEM_B_ID" ]]; then
      wit_case "release rejects a foreign item's lease → exit 7" 7 \
        release "$ITEM_B_ID" --lease-comment-id "$LEASE_CID"
    fi
    wit_case "release A" 0 release "$ITEM_A_ID" --lease-comment-id "$LEASE_CID"
    assert_schema_version "release A"
    assert_eq "live lease released" "true" "$(wit_out '.released')"
    wit_case "re-release A is a no-op" 0 release "$ITEM_A_ID" --lease-comment-id "$LEASE_CID"
    assert_eq "re-release reports released:false" "false" "$(wit_out '.released')"
    wit_case "same-identity claim after release holds" 0 claim "$ITEM_A_ID" --session-id "$RUN_TAG-s4"
  fi
fi

printf '\nConformance (%s): %d cases, %d failed\n' "$binding_name" "$CASE_NUM" "$FAILED"
[[ $FAILED -eq 0 ]] || exit 1
