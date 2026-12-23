#!/usr/bin/env bash
# test-scope: plugins/work-items/skills/morning-brief/scripts/morning-brief.sh plugins/work-items/skills/morning-brief/scripts/lib/* plugins/work-items/lib/yaml-subset.awk plugins/work-items/skills/morning-brief/morning-brief-test-lib.sh plugins/work-items/skills/morning-brief/fixtures/az-rest-la-usage-query.json plugins/work-items/skills/morning-brief/fixtures/gh-issue-view-comments.json plugins/work-items/skills/morning-brief/fixtures/gql-search-empty.json plugins/work-items/skills/morning-brief/fixtures/rest-issue-comments.json plugins/work-items/skills/morning-brief/fixtures/rest-open-issues.json
# shellcheck disable=SC2154  # shared fixtures and counters come from morning-brief-test-lib.sh
# shellcheck source=morning-brief-test-lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/morning-brief-test-lib.sh"
mb_init_stubs
mb_init_rest_fixtures
mb_init_cost_alert_fixtures

STR="$TMP/gql-stranded"
mkdir -p "$STR"
cat >"$STR/api-graphql-first.json" <<'EOF'
{"data": {"repository": {"pullRequests": {"pageInfo": {"hasNextPage": true, "endCursor": "c1"}, "nodes": [
  {"number": 500, "title": "recent merge", "url": "https://github.com/o/r/pull/500",
   "mergedAt": "2026-07-19T10:00:00Z", "updatedAt": "2026-07-19T11:00:00Z",
   "reviewThreads": {"pageInfo": {"hasNextPage": false}, "nodes": [
     {"isResolved": false, "comments": {"nodes": [{"createdAt": "2026-07-19T10:30:00Z", "author": {"login": "bot"}, "body": "![P1 Badge](x) late finding"}]}}]}}
]}}}}
EOF
cat >"$STR/api-graphql-c1.json" <<'EOF'
{"data": {"repository": {"pullRequests": {"pageInfo": {"hasNextPage": true, "endCursor": "c2"}, "nodes": [
  {"number": 501, "title": "merge inside the bookmark", "url": "https://github.com/o/r/pull/501",
   "mergedAt": "2026-07-14T10:00:00Z", "updatedAt": "2026-07-14T12:00:00Z",
   "reviewThreads": {"pageInfo": {"hasNextPage": false}, "nodes": [
     {"isResolved": false, "comments": {"nodes": [{"createdAt": "2026-07-14T11:00:00Z", "author": {"login": "bot"}, "body": "![P2 Badge](x) older finding"}]}}]}},
  {"number": 502, "title": "merge before the bookmark", "url": "https://github.com/o/r/pull/502",
   "mergedAt": "2026-07-08T10:00:00Z", "updatedAt": "2026-07-08T10:00:00Z",
   "reviewThreads": {"pageInfo": {"hasNextPage": false}, "nodes": [
     {"isResolved": false, "comments": {"nodes": [{"createdAt": "2026-07-08T10:00:01Z", "author": {"login": "bot"}, "body": "![P1 Badge](x) too old"}]}}]}}
]}}}}
EOF
cat >"$STR/api-graphql-c2.json" <<'EOF'
{"data": {"repository": {"pullRequests": {"pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
  {"number": 503, "title": "never read", "url": "https://github.com/o/r/pull/503",
   "mergedAt": "2026-07-01T10:00:00Z", "updatedAt": "2026-07-01T10:00:00Z", "reviewThreads": {"nodes": []}}
]}}}}
EOF
bookmark_of() { cat "$1/morning-brief/$FIXTURE_REPO/stranded-cutoff" 2>/dev/null; }

OUT_PAGE="$(MB_GH_FIXTURES="$STR" MB_GH_LOG="$TMP/log-page" MB_DATA_DIR="$TMP/data-page" run_stub gql "${FIX_ARGS[@]}")"
RC_PAGE=$?
STR_PAGE="$(section "$OUT_PAGE" "== Findings stranded")"
assert_exit "paging: a full read exits 0" 0 "$RC_PAGE"
assert_contains "paging: the page past the first is read" "$(cat "$TMP/log-page")" "api-graphql-c1"
assert_not_contains "paging: no page past the cutoff is requested" "$(cat "$TMP/log-page")" "api-graphql-c2"
assert_contains "paging: the header prints the window bounds" "$STR_PAGE" "merged since 2026-07-17T08:00Z UTC: last 3d"
assert_contains "paging: a merge inside the floor is reported" "$STR_PAGE" "[P1] #500"
assert_not_contains "paging: a merge before the floor is not reported" "$STR_PAGE" "#501"
assert_eq "bookmark: a full read saves this run's floor" "2026-07-17T08:00Z" "$(bookmark_of "$TMP/data-page")"

REALHOME_BIN="$TMP/realhome-bin"
mkdir -p "$REALHOME_BIN"
for tool in jq python3; do
  tool_path="$(command -v "$tool")" || continue
  printf '#!/usr/bin/env bash\nHOME=%q exec %q "$@"\n' "$HOME" "$tool_path" >"$REALHOME_BIN/$tool"
  chmod +x "$REALHOME_BIN/$tool"
done
MB_NO_DATA_DIR=1 CLAUDE_PLUGIN_DATA="$TMP/plugdata/work-items-mkt" HOME="$TMP/home-seg" PATH="$REALHOME_BIN:$PATH" \
  MB_GH_FIXTURES="$STR" run_stub gql "${FIX_ARGS[@]}" >/dev/null
assert_eq "data-dir fallback: a work-items CLAUDE_PLUGIN_DATA holds the bookmark" "2026-07-17T08:00Z" \
  "$(bookmark_of "$TMP/plugdata/work-items-mkt")"
MB_NO_DATA_DIR=1 CLAUDE_PLUGIN_DATA="$TMP/plugdata/harness-ops" HOME="$TMP/home-fb" PATH="$REALHOME_BIN:$PATH" \
  MB_GH_FIXTURES="$STR" run_stub gql "${FIX_ARGS[@]}" >/dev/null
assert_eq "data-dir fallback: a harness-ops CLAUDE_PLUGIN_DATA falls back to the home work-items dir" "2026-07-17T08:00Z" \
  "$(bookmark_of "$TMP/home-fb/.claude/plugins/data/work-items")"
assert_eq "data-dir fallback: no harness-ops data dir is written" "absent" \
  "$([[ -e "$TMP/plugdata/harness-ops" || -e "$TMP/home-fb/.claude/plugins/data/harness-ops" ]] && echo present || echo absent)"

mkdir -p "$TMP/data-mark/morning-brief/$FIXTURE_REPO"
printf '2026-07-10T08:00Z\n' >"$TMP/data-mark/morning-brief/$FIXTURE_REPO/stranded-cutoff"
OUT_MARK="$(MB_GH_FIXTURES="$STR" MB_GH_LOG="$TMP/log-mark" MB_DATA_DIR="$TMP/data-mark" run_stub gql "${FIX_ARGS[@]}")"
STR_MARK="$(section "$OUT_MARK" "== Findings stranded")"
assert_contains "bookmark: an older bookmark widens the window" "$STR_MARK" "merged since 2026-07-10T08:00Z UTC"
assert_contains "bookmark: a merge after the bookmark is reported" "$STR_MARK" "[P2] #501"
assert_not_contains "bookmark: a merge before the bookmark is not reported" "$STR_MARK" "#502"
assert_not_contains "bookmark: paging still stops at the cutoff" "$(cat "$TMP/log-mark")" "api-graphql-c2"
assert_eq "bookmark: a full read advances it to this run's floor" "2026-07-17T08:00Z" "$(bookmark_of "$TMP/data-mark")"

landed_of() { cat "$1/morning-brief/$FIXTURE_REPO/landed-at" 2>/dev/null; }
LANDED_PAGE="$(section "$OUT_PAGE" "== Landed")"
assert_contains "landed live: a first read covers the last day" "$LANDED_PAGE" "#500"
assert_not_contains "landed live: a merge before the last day is not listed" "$LANDED_PAGE" "#501"
assert_eq "landed live: the stranded pages are reused when they reach back far enough" "1" \
  "$(grep -c 'api-graphql-first' "$TMP/log-page")"
assert_eq "landed live: a full read saves landed_at as this run's clock" "2026-07-20T08:00Z" "$(landed_of "$TMP/data-page")"
mkdir -p "$TMP/data-landed/morning-brief/$FIXTURE_REPO"
printf '2026-07-10T08:00Z\n' >"$TMP/data-landed/morning-brief/$FIXTURE_REPO/landed-at"
OUT_LANDED="$(MB_GH_FIXTURES="$STR" MB_GH_LOG="$TMP/log-landed" MB_DATA_DIR="$TMP/data-landed" run_stub gql "${FIX_ARGS[@]}")"
LANDED_MARK="$(section "$OUT_LANDED" "== Landed")"
assert_contains "landed live: the window starts at landed_at" "$LANDED_MARK" "merged since 2026-07-10T08:00Z UTC: since landed_at"
assert_contains "landed live: a merge after landed_at is listed" "$LANDED_MARK" "#501"
assert_not_contains "landed live: a merge before landed_at is not listed" "$LANDED_MARK" "#502"
assert_eq "landed live: an older landed_at reads the pages again" "2" "$(grep -c 'api-graphql-first' "$TMP/log-landed")"
assert_eq "landed live: a full read advances landed_at" "2026-07-20T08:00Z" "$(landed_of "$TMP/data-landed")"

mkdir -p "$TMP/gql-none" "$TMP/data-fail/morning-brief/$FIXTURE_REPO"
printf '2026-07-10T08:00Z\n' >"$TMP/data-fail/morning-brief/$FIXTURE_REPO/stranded-cutoff"
OUT_MARK_FAIL="$(MB_GH_FIXTURES="$TMP/gql-none" MB_DATA_DIR="$TMP/data-fail" run_stub gql "${FIX_ARGS[@]}")"
assert_contains "bookmark: a failed read renders UNREADABLE" "$(section "$OUT_MARK_FAIL" "== Findings stranded")" "UNREADABLE:"
assert_eq "bookmark: a failed read leaves it where it was" "2026-07-10T08:00Z" "$(bookmark_of "$TMP/data-fail")"
printf '2026-07-10T08:00Z\n' >"$TMP/data-fail/morning-brief/$FIXTURE_REPO/landed-at"
OUT_LANDED_FAIL="$(MB_GH_FIXTURES="$TMP/gql-none" MB_DATA_DIR="$TMP/data-fail" run_stub gql "${FIX_ARGS[@]}")"
assert_contains "landed live: a failed read renders UNREADABLE" "$(section "$OUT_LANDED_FAIL" "== Landed")" "UNREADABLE:"
assert_eq "landed live: a failed read leaves landed_at where it was" "2026-07-10T08:00Z" "$(landed_of "$TMP/data-fail")"

cat >"$TMP/agent-decided.json" <<'EOF'
{"laneIdentity": "lanes-app[bot]", "pages": [{"data": {"search": {"issueCount": 4, "pageInfo": {"hasNextPage": false}, "nodes": [
  {"number": 602, "title": "no opener", "url": "https://github.com/o/r/issues/602",
   "timelineItems": {"nodes": [{"createdAt": "2026-07-20T01:00:00Z", "label": {"name": "agent-decided"}}]},
   "comments": {"nodes": [{"url": "https://github.com/o/r/issues/602#issuecomment-1", "createdAt": "2026-07-20T00:00:00Z", "author": {"login": "someone"}, "body": "a note"}]}},
  {"number": 601, "title": "picked a store", "url": "https://github.com/o/r/issues/601",
   "timelineItems": {"nodes": [{"createdAt": "2026-07-19T20:00:00Z", "label": {"name": "agent-decided"}}, {"createdAt": "2026-07-19T20:00:00Z", "label": {"name": "agent-ready"}}]},
   "comments": {"nodes": [
     {"url": "https://github.com/o/r/issues/601#issuecomment-1", "createdAt": "2026-07-19T19:00:00Z", "author": {"login": "lanes-app"}, "body": "**Agent decision recorded.**\n1. Older."},
     {"url": "https://github.com/o/r/issues/601#issuecomment-2", "createdAt": "2026-07-19T21:00:00Z", "author": {"login": "lanes-app"}, "body": "**Agent decision recorded.**\r\n1. Newest."},
     {"url": "https://github.com/o/r/issues/601#issuecomment-3", "createdAt": "2026-07-19T22:00:00Z", "author": {"login": "mallory"}, "body": "**Agent decision recorded.**\n1. Spoof."},
     {"url": "https://github.com/o/r/issues/601#issuecomment-4", "createdAt": "2026-07-19T23:00:00Z", "author": {"login": "lanes-app"}, "body": "Quoting **Agent decision recorded.**"},
     {"url": "https://github.com/o/r/issues/601#issuecomment-5", "createdAt": "2026-07-19T23:10:00Z", "author": {"login": "lanes-app"}, "body": "**Agent decision recorded.** (draft)"},
     {"url": "https://github.com/o/r/issues/601#issuecomment-6", "createdAt": "2026-07-19T23:20:00Z", "author": {"login": "lanes-app"}, "body": ""}]}},
  {"number": 603, "title": "old decision", "url": "https://github.com/o/r/issues/603",
   "timelineItems": {"nodes": [{"createdAt": "2026-07-15T10:00:00Z", "label": {"name": "agent-decided"}}]}, "comments": {"nodes": []}},
  {"number": 604, "title": "label event unread", "url": "https://github.com/o/r/issues/604",
   "timelineItems": {"nodes": []}, "comments": {"nodes": []}}
]}}}]}
EOF
run_agent_decided() {
  bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/empty.json" \
    --decisions-json "$TMP/empty.json" --telemetry-json "$TMP/empty.json" "${CLEAR_COST_ARGS[@]}" \
    --agent-decided-json "$TMP/agent-decided.json" "$@" 2>&1
}
AGD_SEC="$(section "$(run_agent_decided)" "== Agent-decided")"
assert_contains "agent-decided: a first read covers the last day" "$AGD_SEC" \
  "== Agent-decided (labeled agent-decided since 2026-07-19T08:00Z UTC: first read on this machine: last 1d) =="
assert_contains "agent-decided: a listed issue links the lanes App's newest opener" "$AGD_SEC" \
  "  #601 picked a store  labeled 2026-07-19T20:00:00Z
    https://github.com/o/r/issues/601#issuecomment-2"
assert_not_contains "agent-decided: another author's opener is not linked" "$AGD_SEC" "issuecomment-3"
assert_not_contains "agent-decided: a comment that only quotes the opener is not linked" "$AGD_SEC" "issuecomment-4"
assert_not_contains "agent-decided: a first line with more than the opener is not linked" "$AGD_SEC" "issuecomment-5"
jq '.pages[0].data.search.issueCount = 9' "$TMP/agent-decided.json" >"$TMP/agent-decided-capped.json"
assert_contains "agent-decided: a search that read fewer issues than it counted is PARTIAL" \
  "$(section "$(run_agent_decided --agent-decided-json "$TMP/agent-decided-capped.json")" "== Agent-decided")" \
  "PARTIAL: a search read fewer issues than it counted"
assert_contains "agent-decided: an issue with no opener is listed without a link" "$AGD_SEC" \
  "  #602 no opener  labeled 2026-07-20T01:00:00Z
    no lanes App **Agent decision recorded.** comment found; listed without a link"
assert_eq "agent-decided: issues are listed by the labeled event, oldest first" "#601#602" \
  "$(printf '%s\n' "$AGD_SEC" | grep -oE '^  #[0-9]+' | tr -d ' \n')"
assert_not_contains "agent-decided: a label applied before the window is not listed" "$AGD_SEC" "#603"
assert_contains "agent-decided: an issue with no labeled event read is PARTIAL, not dropped" "$AGD_SEC" \
  "PARTIAL: no agent-decided labeled event among the last 100 label events of #604"
assert_contains "agent-decided: the section says how the owner overrides" "$AGD_SEC" \
  "to override one: a **Decision recorded.** comment from the owner sends the issue back to triage"
assert_contains "agent-decided: --lane-identity decides whose opener is linked" \
  "$(section "$(run_agent_decided --lane-identity mallory)" "== Agent-decided")" "issuecomment-3"
AGD_NONE="$(section "$(run_agent_decided --agent-decided-json "$TMP/agent-decided-empty.json")" "== Agent-decided")"
assert_contains "agent-decided: an empty window says so" "$AGD_NONE" "(none — no issue was labeled agent-decided in the window)"
assert_not_contains "agent-decided: an empty window prints no override line" "$AGD_NONE" "to override one"
printf '{"errors": [{"message": "boom agent"}]}\n' >"$TMP/agent-decided-error.json"
OUT_AGD_ERR="$(run_agent_decided --agent-decided-json "$TMP/agent-decided-error.json")"
assert_contains "agent-decided: an error document is UNREADABLE" "$(section "$OUT_AGD_ERR" "== Agent-decided")" "UNREADABLE: boom agent"
assert_contains "agent-decided: the header counts the unreadable section" "$OUT_AGD_ERR" "1 of 11 sections unreadable: agent-decided"
OUT3="$(bash "$BRIEF" --now "$NOW" \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/empty.json" \
  --telemetry-json "$TMP/empty.json" 2>&1)"
assert_contains "agent-decided: no repo and no fixture is an empty state, not UNREADABLE" "$(section "$OUT3" "== Agent-decided")" \
  "(no repo resolved — pass --repo or --agent-decided-json)"

AGD_LIVE="$TMP/gql-agent-decided"
mkdir -p "$AGD_LIVE" "$TMP/data-agd-mark/morning-brief/$FIXTURE_REPO" "$TMP/data-agd-partial/morning-brief/$FIXTURE_REPO" \
  "$TMP/data-agd-fail/morning-brief/$FIXTURE_REPO"
jq '.pages[0] | .data.search.nodes |= map(select(.number != 604)) | .data.search.issueCount = 3' "$TMP/agent-decided.json" \
  >"$AGD_LIVE/api-graphql-stuck-agent-decided-first.json"
agd_of() { cat "$1/morning-brief/$FIXTURE_REPO/agent-decided-at" 2>/dev/null; }
run_agd_live() {
  MB_AGENT_DECIDED_LIVE=1 MB_GH_FIXTURES="${AGD_FIXTURES:-$AGD_LIVE}" MB_GH_LOG="$TMP/log-agd" run_stub gql "${FIX_ARGS[@]}" \
    --merged-json "$TMP/merged-clean.json" --lane-identity "lanes-app[bot]"
}
AGD_FIRST="$(section "$(MB_DATA_DIR="$TMP/data-agd" run_agd_live)" "== Agent-decided")"
assert_eq "agent-decided live: one search for open issues and one for issues closed in the window" "2" \
  "$(grep -c 'api-graphql-stuck-agent-decided-first' "$TMP/log-agd")"
: >"$TMP/log-agd-base"
MB_DATA_DIR="$TMP/data-agd-base" MB_GH_FIXTURES="$AGD_LIVE" MB_GH_LOG="$TMP/log-agd-base" run_stub gql "${FIX_ARGS[@]}" \
  --merged-json "$TMP/merged-clean.json" --lane-identity "lanes-app[bot]" >/dev/null
assert_eq "agent-decided live: the section makes no call beyond its read searches, so it writes nothing to the tracker" "" \
  "$(grep -vxF -f "$TMP/log-agd-base" "$TMP/log-agd" | grep -vx 'api-graphql-stuck-agent-decided-first')"
assert_contains "agent-decided live: a first read lists the issues labeled in the last day" "$AGD_FIRST" "#601 picked a store"
assert_eq "agent-decided live: a full read saves agent_decided_at as this run's clock" "2026-07-20T08:00Z" "$(agd_of "$TMP/data-agd")"
printf '2026-07-10T08:00Z\n' >"$TMP/data-agd-mark/morning-brief/$FIXTURE_REPO/agent-decided-at"
AGD_MARK="$(section "$(MB_DATA_DIR="$TMP/data-agd-mark" run_agd_live)" "== Agent-decided")"
assert_contains "agent-decided live: the window starts at agent_decided_at" "$AGD_MARK" \
  "labeled agent-decided since 2026-07-10T08:00Z UTC: since agent_decided_at"
assert_contains "agent-decided live: a label applied after agent_decided_at is listed" "$AGD_MARK" "#603 old decision"
assert_eq "agent-decided live: a full read advances agent_decided_at" "2026-07-20T08:00Z" "$(agd_of "$TMP/data-agd-mark")"
mkdir -p "$TMP/gql-agd-partial"
jq '.pages[0]' "$TMP/agent-decided.json" >"$TMP/gql-agd-partial/api-graphql-stuck-agent-decided-first.json"
printf '2026-07-10T08:00Z\n' >"$TMP/data-agd-partial/morning-brief/$FIXTURE_REPO/agent-decided-at"
AGD_PARTIAL="$(section "$(AGD_FIXTURES="$TMP/gql-agd-partial" MB_DATA_DIR="$TMP/data-agd-partial" run_agd_live)" "== Agent-decided")"
assert_contains "agent-decided live: a partial read says agent_decided_at was not advanced" "$AGD_PARTIAL" \
  "agent_decided_at not advanced: this read is PARTIAL"
assert_eq "agent-decided live: a partial read leaves agent_decided_at where it was" "2026-07-10T08:00Z" "$(agd_of "$TMP/data-agd-partial")"
mkdir -p "$TMP/gql-agd-zero" "$TMP/data-agd-zero/morning-brief/$FIXTURE_REPO"
cp "$SCRIPT_DIR/fixtures/gql-search-empty.json" "$TMP/gql-agd-zero/api-graphql-stuck-agent-decided-first.json"
AGD_LISTING="$TMP/gql-agd-zero/$(rest_key "repos/$FIXTURE_REPO/issues?state=open&per_page=100&labels=agent-decided").json"
agd_zero() {
  printf '2026-07-10T08:00Z\n' >"$TMP/data-agd-zero/morning-brief/$FIXTURE_REPO/agent-decided-at"
  section "$(AGD_FIXTURES="$TMP/gql-agd-zero" MB_DATA_DIR="$TMP/data-agd-zero" run_agd_live)" "== Agent-decided"
}
jq 'map(select(has("pull_request") | not))' "$SCRIPT_DIR/fixtures/rest-open-issues.json" >"$AGD_LISTING"
AGD_ZERO="$(agd_zero)"
assert_contains "agent-decided live: an empty search the issue listing contradicts is PARTIAL" "$AGD_ZERO" \
  "PARTIAL: open issues: the search read 0 and the REST issue listing did not confirm it"
assert_not_contains "agent-decided live: an unconfirmed empty search is not reported as none" "$AGD_ZERO" "(none"
assert_eq "agent-decided live: an unconfirmed empty search leaves agent_decided_at where it was" "2026-07-10T08:00Z" "$(agd_of "$TMP/data-agd-zero")"
rm "$AGD_LISTING"
assert_contains "agent-decided live: an empty search is PARTIAL when the issue listing fails" "$(agd_zero)" "PARTIAL: open issues:"
assert_eq "agent-decided live: a failed listing leaves agent_decided_at where it was" "2026-07-10T08:00Z" "$(agd_of "$TMP/data-agd-zero")"
printf '[]\n' >"$AGD_LISTING"
assert_contains "agent-decided live: an empty search the issue listing confirms is none" "$(agd_zero)" \
  "(none — no issue was labeled agent-decided in the window)"
assert_eq "agent-decided live: a confirmed empty search advances agent_decided_at" "2026-07-20T08:00Z" "$(agd_of "$TMP/data-agd-zero")"
printf '2026-07-10T08:00Z\n' >"$TMP/data-agd-fail/morning-brief/$FIXTURE_REPO/agent-decided-at"
AGD_FAIL="$(section "$(AGD_FIXTURES="$TMP/gql-none" MB_DATA_DIR="$TMP/data-agd-fail" run_agd_live)" "== Agent-decided")"
assert_contains "agent-decided live: a failed read renders UNREADABLE" "$AGD_FAIL" "UNREADABLE:"
assert_eq "agent-decided live: a failed read leaves agent_decided_at where it was" "2026-07-10T08:00Z" "$(agd_of "$TMP/data-agd-fail")"

mkdir -p "$TMP/gql-trunc" "$TMP/data-trunc/morning-brief/$FIXTURE_REPO"
jq '.[0] | .data.repository.pullRequests.nodes[0].updatedAt = "2026-07-19T17:00:00Z"' "$TMP/merged-truncated.json" >"$TMP/gql-trunc/api-graphql-first.json"
printf '2026-07-10T08:00Z\n' >"$TMP/data-trunc/morning-brief/$FIXTURE_REPO/stranded-cutoff"
OUT_MARK_TRUNC="$(MB_GH_FIXTURES="$TMP/gql-trunc" MB_DATA_DIR="$TMP/data-trunc" run_stub gql "${FIX_ARGS[@]}")"
assert_contains "bookmark: a partial thread read says it was not advanced" "$OUT_MARK_TRUNC" "bookmark not advanced: this read is PARTIAL"
assert_eq "bookmark: a partial thread read leaves it where it was" "2026-07-10T08:00Z" "$(bookmark_of "$TMP/data-trunc")"

mkdir -p "$TMP/data-garbage/morning-brief/$FIXTURE_REPO"
printf 'not a date\n' >"$TMP/data-garbage/morning-brief/$FIXTURE_REPO/stranded-cutoff"
OUT_GARBAGE="$(MB_GH_FIXTURES="$STR" MB_DATA_DIR="$TMP/data-garbage" run_stub gql "${FIX_ARGS[@]}")"
assert_contains "bookmark: an unparsable bookmark is named and ignored" "$(section "$OUT_GARBAGE" "== Findings stranded")" "bookmark unparsable, ignored"
assert_eq "bookmark: a full read replaces an unparsable bookmark" "2026-07-17T08:00Z" "$(bookmark_of "$TMP/data-garbage")"

printf 'a file, not a dir\n' >"$TMP/data-is-file"
OUT_NOSAVE="$(MB_GH_FIXTURES="$STR" MB_DATA_DIR="$TMP/data-is-file" run_stub gql "${FIX_ARGS[@]}")"
assert_contains "bookmark: a data dir it cannot write says so" "$(section "$OUT_NOSAVE" "== Findings stranded")" "bookmark not saved under the data dir"

mkdir -p "$TMP/rel-cwd"
OUT_REL="$(cd "$TMP/rel-cwd" && MB_GH_FIXTURES="$STR" MB_DATA_DIR="rel-data" run_stub gql "${FIX_ARGS[@]}")"
RC_REL=$?
assert_exit "data-dir: a relative path is refused with exit 3" 3 "$RC_REL"
assert_contains "data-dir: a relative path names the rule" "$OUT_REL" "--data-dir must be an absolute path"
assert_eq "data-dir: a relative path writes nothing" "" "$(ls -A "$TMP/rel-cwd")"
OUT_DOTDOT="$(MB_GH_FIXTURES="$STR" MB_DATA_DIR="$TMP/dd/../escaped" run_stub gql "${FIX_ARGS[@]}")"
RC_DOTDOT=$?
assert_exit "data-dir: a .. segment is refused with exit 3" 3 "$RC_DOTDOT"
assert_contains "data-dir: a .. segment names the rule" "$OUT_DOTDOT" "no .. segment"
assert_eq "data-dir: a .. segment writes nothing" "no" "$([[ -e "$TMP/escaped" || -e "$TMP/dd" ]] && echo yes || echo no)"
MB_GH_FIXTURES="$STR" MB_DATA_DIR="$TMP/abs/data..dir" run_stub gql "${FIX_ARGS[@]}" >/dev/null
RC_ABS=$?
assert_exit "data-dir: an absolute path (.. inside a name) is accepted" 0 "$RC_ABS"
assert_eq "data-dir: an absolute path still saves the bookmark" "2026-07-17T08:00Z" "$(bookmark_of "$TMP/abs/data..dir")"
mkdir -p "$TMP/data-link/morning-brief/$FIXTURE_REPO"
printf 'untouched\n' >"$TMP/link-target"
ln -s "$TMP/link-target" "$TMP/data-link/morning-brief/$FIXTURE_REPO/stranded-cutoff"
OUT_LINK="$(MB_GH_FIXTURES="$STR" MB_DATA_DIR="$TMP/data-link" run_stub gql "${FIX_ARGS[@]}")"
assert_contains "bookmark: a symlinked bookmark is not saved" "$(section "$OUT_LINK" "== Findings stranded")" "bookmark not saved under the data dir"
assert_eq "bookmark: a symlinked bookmark's target is untouched" "untouched" "$(cat "$TMP/link-target")"

mkdir -p "$TMP/gql-nocursor" "$TMP/data-nocursor/morning-brief/$FIXTURE_REPO"
jq '.data.repository.pullRequests.pageInfo.endCursor = null' "$STR/api-graphql-first.json" >"$TMP/gql-nocursor/api-graphql-first.json"
printf '2026-07-10T08:00Z\n' >"$TMP/data-nocursor/morning-brief/$FIXTURE_REPO/stranded-cutoff"
OUT_NOCURSOR="$(MB_GH_FIXTURES="$TMP/gql-nocursor" MB_DATA_DIR="$TMP/data-nocursor" run_stub gql "${FIX_ARGS[@]}")"
STR_NOCURSOR="$(section "$OUT_NOCURSOR" "== Findings stranded")"
assert_contains "paging: a next page without a cursor is UNREADABLE" "$STR_NOCURSOR" "UNREADABLE: a merged-PR page reported more results but no cursor to them"
assert_not_contains "paging: a next page without a cursor never reads as clear" "$STR_NOCURSOR" "every merged PR in the window is clear"
assert_eq "paging: a next page without a cursor leaves the bookmark" "2026-07-10T08:00Z" "$(bookmark_of "$TMP/data-nocursor")"

STK="$TMP/gql-stuck"
mkdir -p "$STK"
cat >"$STK/api-graphql-stuck-status__ready-first.json" <<'EOF'
{"data": {"search": {"issueCount": 2, "pageInfo": {"hasNextPage": true, "endCursor": "p2"}, "nodes": [
  {"__typename": "Issue", "number": 301, "title": "live ready item", "timelineItems": {"nodes": [
    {"createdAt": "2026-07-05T08:00:00Z", "label": {"name": "status: ready"}}]}}
]}}}
EOF
cat >"$STK/api-graphql-stuck-status__ready-p2.json" <<'EOF'
{"data": {"search": {"issueCount": 2, "pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
  {"__typename": "PullRequest", "number": 302, "title": "second page pr", "timelineItems": {"nodes": [
    {"createdAt": "2026-07-10T08:00:00Z", "label": {"name": "status: ready"}}]}}
]}}}
EOF
for stk_label in needs-triage needs-owner-decision needs-human; do
  cat >"$STK/api-graphql-stuck-$stk_label-first.json" <<'EOF'
{"data": {"search": {"issueCount": 0, "pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": []}}}
EOF
done
for stk_label in needs-triage needs-owner-decision needs-human; do
  printf '[]\n' >"$STK/$(rest_key "$R/issues?state=open&per_page=100&labels=$stk_label").json"
done
OUT_STUCK_LIVE="$(MB_STUCK_LIVE=1 MB_GH_FIXTURES="$STK" MB_GH_LOG="$TMP/log-stuck" run_stub gql "${FIX_ARGS[@]}" --merged-json "$TMP/merged-clean.json")"
RC_STUCK_LIVE=$?
STUCK_LIVE_SEC="$(section "$OUT_STUCK_LIVE" "== Stuck")"
assert_exit "stuck live: a full read exits 0" 0 "$RC_STUCK_LIVE"
assert_contains "stuck live: an item on the first page is listed" "$STUCK_LIVE_SEC" "  #301 issue  live ready item  (status: ready, 15d in stage)"
assert_contains "stuck live: an item on the second page is listed" "$STUCK_LIVE_SEC" "  #302 PR  second page pr  (status: ready, 10d in stage)"
assert_eq "stuck live: oldest first across pages" "#301#302" "$(stuck_order "$STUCK_LIVE_SEC")"
assert_contains "stuck live: the page past the first is read" "$(cat "$TMP/log-stuck")" "api-graphql-stuck-status__ready-p2"
assert_contains "stuck live: every queue label is searched" "$(cat "$TMP/log-stuck")" "api-graphql-stuck-needs-human-first"
assert_not_contains "stuck live: an empty search the REST listing confirms is not flagged" "$STUCK_LIVE_SEC" "count unavailable"

STK0="$TMP/gql-stuck-false-zero"
cp -R "$STK" "$STK0"
cp "$STK0/api-graphql-stuck-needs-human-first.json" "$STK0/api-graphql-stuck-status__ready-first.json"
printf '[]\n' >"$STK0/$(rest_key "$R/issues?state=open&per_page=100&labels=status%3A%20ready").json"
printf '[{"number": 9, "pull_request": {"url": "x"}}]\n' >"$STK0/$(rest_key "$R/issues?state=open&per_page=100&labels=needs-human").json"
STUCK_FALSE0="$(section "$(MB_STUCK_LIVE=1 MB_GH_FIXTURES="$STK0" run_stub gql "${FIX_ARGS[@]}" --merged-json "$TMP/merged-clean.json")" "== Stuck")"
assert_contains "stuck live: a search 0 against an open PR in the REST listing is count unavailable" "$STUCK_FALSE0" \
  "PARTIAL: needs-human: count unavailable: the search read 0 and the REST issue listing did not confirm it"
assert_not_contains "stuck live: a contradicted empty search never renders an all-clear" "$STUCK_FALSE0" "(none"

STKC="$TMP/gql-stuck-nocursor"
cp -R "$STK" "$STKC"
jq '.data.search.pageInfo.endCursor = null' "$STK/api-graphql-stuck-status__ready-first.json" >"$STKC/api-graphql-stuck-status__ready-first.json"
OUT_STUCK_NOCURSOR="$(MB_STUCK_LIVE=1 MB_GH_FIXTURES="$STKC" run_stub gql "${FIX_ARGS[@]}" --merged-json "$TMP/merged-clean.json")"
assert_contains "stuck live: a next page without a cursor is UNREADABLE" "$(section "$OUT_STUCK_NOCURSOR" "== Stuck")" \
  "UNREADABLE: status: ready: a stuck-item page reported more results but no cursor to them"

mkdir -p "$TMP/gql-stuck-none"
OUT_STUCK_FAIL="$(MB_STUCK_LIVE=1 MB_GH_FIXTURES="$TMP/gql-stuck-none" run_stub gql "${FIX_ARGS[@]}" --merged-json "$TMP/merged-clean.json")"
assert_contains "stuck live: a failed search renders UNREADABLE, never empty" "$(section "$OUT_STUCK_FAIL" "== Stuck")" "UNREADABLE: needs-triage: no fixture"

TCH="$TMP/gql-touch"
mkdir -p "$TCH"
printf '{"login": "Op-User"}\n' >"$TCH/api_user.json"
printf 'merge:\n  rung: C2\n  agent-identity: lanes-app[bot] # the lanes App\nother:\n  agent-identity: not-this\n' \
  >"$TCH/$(rest_key "$R/contents/docs/conventions/pr-pipeline.yaml").json"
touch_page() {
  jq --argjson i "$1" --argjson next "$2" --arg c "$3" \
    '{data: {search: {issueCount: 1, pageInfo: {hasNextPage: $next, endCursor: (if $c == "" then null else $c end)}, nodes: [.pages[0].data.search.nodes[$i]]}}}' \
    "$TMP/touch.json"
}
touch_page 0 true t2 >"$TCH/api-graphql-touch-2026-07-19-first.json"
touch_page 1 false "" >"$TCH/api-graphql-touch-2026-07-19-t2.json"
touch_page 2 false "" >"$TCH/api-graphql-touch-2026-07-20-first.json"
OUT_TOUCH_LIVE="$(MB_TOUCH_LIVE=1 MB_GH_FIXTURES="$TCH" MB_GH_LOG="$TMP/log-touch" run_stub gql "${FIX_ARGS[@]}" --merged-json "$TMP/merged-clean.json")"
TOUCH_LIVE_SEC="$(section "$OUT_TOUCH_LIVE" "== Owner touches")"
assert_contains "touches live: the operator and lane identity are read" "$TOUCH_LIVE_SEC" \
  "  operator: op-user; escalations trusted from: lanes-app, op-user"
assert_contains "touches live: the first day reads both its pages" "$TOUCH_LIVE_SEC" \
  "  2026-07-19          1        0        0        1        2        2                     2"
assert_contains "touches live: the second day is its own search" "$TOUCH_LIVE_SEC" \
  "  2026-07-20          0        1        1        0        1        2                     0"
assert_contains "touches live: the page past the first is read" "$(cat "$TMP/log-touch")" "api-graphql-touch-2026-07-19-t2"
mkdir "$TMP/gql-touch-nolane"
cp "$TCH/api_user.json" "$TMP/gql-touch-nolane/"
printf '{"errors": [{"message": "boom pipeline"}]}\n' >"$TMP/gql-touch-nolane/$(rest_key "$R/contents/docs/conventions/pr-pipeline.yaml").json"
printf '{"model": null, "pages": []}\n' >"$TMP/touch-status.json"
OUT_TOUCH_NOLANE="$(MB_TOUCH_LIVE=1 MB_GH_FIXTURES="$TMP/gql-touch-nolane" run_stub gql "${FIX_ARGS[@]}" \
  --merged-json "$TMP/merged-clean.json" --status-json "$TMP/touch-status.json")"
assert_contains "touches live: a failed lane identity read names its reason" "$(section "$OUT_TOUCH_NOLANE" "== Owner touches")" \
  "UNREADABLE: lane identity (docs/conventions/pr-pipeline.yaml): boom pipeline"
OUT_TOUCH_PINNED="$(MB_TOUCH_LIVE=1 MB_GH_FIXTURES="$TCH" MB_GH_LOG="$TMP/log-touch-pinned" run_stub gql "${FIX_ARGS[@]}" \
  --merged-json "$TMP/merged-clean.json" --owner-login other-person --lane-identity nobody)"
assert_contains "touches live: --owner-login and --lane-identity pin both logins" "$(section "$OUT_TOUCH_PINNED" "== Owner touches")" \
  "  operator: other-person; escalations trusted from: nobody, other-person"
assert_not_contains "touches live: pinned logins skip both reads" "$(cat "$TMP/log-touch-pinned")" "api_user"
TCHC="$TMP/gql-touch-nocursor"
cp -R "$TCH" "$TCHC"
touch_page 0 true "" >"$TCHC/api-graphql-touch-2026-07-19-first.json"
OUT_TOUCH_NOCURSOR="$(MB_TOUCH_LIVE=1 MB_GH_FIXTURES="$TCHC" run_stub gql "${FIX_ARGS[@]}" --merged-json "$TMP/merged-clean.json")"
assert_contains "touches live: a next page without a cursor is UNREADABLE" "$(section "$OUT_TOUCH_NOCURSOR" "== Owner touches")" \
  "UNREADABLE: an owner-touch page reported more results but no cursor to them"
mkdir -p "$TMP/gql-touch-none"
printf '{"login": "op-user"}\n' >"$TMP/gql-touch-none/api_user.json"
assert_contains "touches live: a failed search renders UNREADABLE, never empty" \
  "$(section "$(MB_TOUCH_LIVE=1 MB_GH_FIXTURES="$TMP/gql-touch-none" run_stub gql "${FIX_ARGS[@]}" --merged-json "$TMP/merged-clean.json")" "== Owner touches")" \
  "UNREADABLE: no fixture api-graphql-touch-2026-07-19-first"

cat >"$TMP/lane-runs.json" <<'EOF'
{
  "intake-triage.yml": [
    {"id": 1, "html_url": "http://x/runs/1", "event": "issues", "display_title": "Issue A", "head_sha": "m1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T10:00:00Z"},
    {"id": 2, "html_url": "http://x/runs/2", "event": "issues", "display_title": "Issue B", "head_sha": "m1", "status": "completed", "conclusion": "failure", "created_at": "2026-07-19T11:00:00Z"},
    {"id": 3, "html_url": "http://x/runs/3", "event": "issues", "display_title": "Issue C", "head_sha": "m1", "status": "completed", "conclusion": "success", "created_at": "2026-07-18T00:00:00Z"},
    {"id": 4, "html_url": "http://x/runs/4", "event": "issues", "display_title": "Issue D", "head_sha": "m1", "status": "completed", "conclusion": "failure", "created_at": "2026-07-01T00:00:00Z"},
    {"id": 5, "html_url": "http://x/runs/5", "event": "issues", "display_title": "Issue E", "head_sha": "m1", "status": "completed", "conclusion": "skipped", "created_at": "2026-07-19T12:00:00Z"}
  ],
  "work-resolve-issue.yml": [
    {"id": 10, "html_url": "http://x/runs/10", "event": "issues", "display_title": "Issue X #7", "head_sha": "m1", "status": "completed", "conclusion": "failure", "created_at": "2026-07-15T00:00:00Z"},
    {"id": 11, "html_url": "http://x/runs/11", "event": "issues", "display_title": "Issue X #7", "head_sha": "m2", "status": "completed", "conclusion": "failure", "created_at": "2026-07-15T06:00:00Z"},
    {"id": 12, "html_url": "http://x/runs/12", "event": "issues", "display_title": "Issue X, renamed #7", "head_sha": "m3", "status": "completed", "conclusion": "failure", "created_at": "2026-07-16T00:00:00Z"},
    {"id": 13, "html_url": "http://x/runs/13", "event": "issues", "display_title": "Issue X, renamed #7", "head_sha": "m3", "status": "completed", "conclusion": "success", "created_at": "2026-07-16T06:00:00Z"},
    {"id": 14, "html_url": "http://x/runs/14", "event": "issues", "display_title": "Issue X #8", "head_sha": "m3", "status": "completed", "conclusion": "failure", "created_at": "2026-07-17T00:00:00Z"},
    {"id": 15, "html_url": "http://x/runs/15", "event": "issues", "display_title": "Issue X #8", "head_sha": "m3", "status": "completed", "conclusion": "failure", "created_at": "2026-07-17T01:00:00Z"}
  ],
  "pr-verify.yml": [
    {"id": 20, "html_url": "http://x/runs/20", "event": "workflow_run", "display_title": "PR Z", "head_sha": "abcdef1234", "status": "completed", "conclusion": "failure", "created_at": "2026-07-15T00:00:00Z"},
    {"id": 21, "html_url": "http://x/runs/21", "event": "workflow_run", "display_title": "PR Z", "head_sha": "abcdef1234", "status": "completed", "conclusion": "failure", "created_at": "2026-07-15T06:00:00Z"},
    {"id": 22, "html_url": "http://x/runs/22", "event": "workflow_run", "display_title": "PR Z", "head_sha": "abcdef1234", "status": "completed", "conclusion": "failure", "created_at": "2026-07-16T00:00:00Z"}
  ]
}
EOF
cat >"$TMP/lane-annotations.json" <<'EOF'
{
  "1": "intake-triage completed. lane-outcome {\"v\":1,\"lane\":\"intake-triage\",\"outcome\":\"success\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"turns\":10,\"maxTurns\":15}",
  "2": "failure-class=other job=success; read the job log.\nClaude intake triage exited with: failure class=other (infrastructure error, not a code-quality signal — e.g. usage limit, OIDC failure, SDK crash, is_error result, or max-turns exhaustion). Last SDK result: {\"subtype\":\"success\",\"is_error\":false,\"num_turns\":16,\"class\":\"other\"}\nClaude reported a successful result after 16 turns, exceeding the configured maximum of 15",
  "3": "intake-triage completed. lane-outcome {\"v\":1,\"lane\":\"intake-triage\",\"outcome\":\"success\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"turns\":12,\"maxTurns\":15}",
  "4": "intake-triage exited with: failure. lane-outcome {\"v\":1,\"lane\":\"intake-triage\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"rate-limit\"}",
  "10": "work-resolve-issue exited with: failure. lane-outcome {\"v\":1,\"lane\":\"work-resolve-issue\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"rate-limit\",\"resets\":{\"at\":\"2026-07-15T05:00:00Z\",\"window\":\"five_hour\"}}",
  "11": "work-resolve-issue exited with: failure. lane-outcome {\"v\":1,\"lane\":\"work-resolve-issue\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"rate-limit\"}",
  "12": "work-resolve-issue exited with: failure. lane-outcome {\"v\":1,\"lane\":\"work-resolve-issue\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"rate-limit\"}",
  "13": "work-resolve-issue completed. lane-outcome {\"v\":1,\"lane\":\"work-resolve-issue\",\"outcome\":\"success\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"turns\":4,\"maxTurns\":50}",
  "14": "work-resolve-issue exited with: failure. lane-outcome {\"v\":1,\"lane\":\"work-resolve-issue\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"auth\"}",
  "20": "pr-verify exited with: failure. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"rate-limit\",\"models\":[\"claude-opus-5-5\"]}",
  "21": "pr-verify exited with: failure. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"rate-limit\",\"models\":[\"claude-opus-5-5\"]}",
  "22": "pr-verify exited with: failure. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"rate-limit\",\"models\":[\"claude-opus-5-5\"]}"
}
EOF
OUT_LANES="$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
  --lane-runs-json "$TMP/lane-runs.json" --lane-annotations-json "$TMP/lane-annotations.json" "${CLEAR_COST_ARGS[@]}" 2>&1)"
LANES="$(section "$OUT_LANES" "== Lanes")"
assert_contains "lanes: a turn-cap stop that classify called other counts as max-turns" "$LANES" \
  "intake-triage.yml  runs=3  failed=1 [rate-limit 0, max-turns 1, auth 0, other 0]  limit-stops=0  restarts=0"
assert_contains "lanes: turn headroom flags a max-turns failure and a p90 at 80% of the cap" "$LANES" \
  "turns: max=16 p90=16 cap=15 (3 runs)  CHECK: 1 max-turns failure(s); p90 at or above 80% of the cap"
assert_contains "lanes: the max-turns run is linked" "$LANES" "      http://x/runs/2"
assert_contains "lanes: a run at 80% of the cap is linked" "$LANES" "      http://x/runs/3"
assert_not_contains "lanes: a run under 80% of the cap is not linked" "$LANES" "http://x/runs/1"
assert_not_contains "lanes: a run before the window is not counted" "$LANES" "http://x/runs/4"
assert_contains "lanes: limit stops, restarts, auth and an unread failure" "$LANES" \
  "work-resolve-issue.yml  runs=6  failed=5 [rate-limit 3, max-turns 0, auth 1, other 0, unread 1]  limit-stops=3  restarts=3"
assert_contains "lanes: headroom under 80% raises no CHECK" "$LANES" "    turns: max=4 p90=4 cap=50 (1 runs)"$'\n'
assert_contains "lanes: three limit stops on one issue are named, keyed by its number" "$LANES" "3 limit stops on one item: Issue X #7"
assert_contains "lanes: three limit stops on one head are named with the head" "$LANES" "3 limit stops on one head: PR Z @ abcdef1"
assert_contains "lanes: restarts on a pull request head" "$LANES" "pr-verify.yml  runs=3  failed=3 [rate-limit 3, max-turns 0, auth 0, other 0]  limit-stops=3  restarts=2"

cat >"$TMP/lane-runs-handoff.json" <<'EOF'
{
  "pr-review-main.yml": [
    {"id": 90, "html_url": "http://x/runs/90", "event": "workflow_run", "display_title": "PR H", "head_sha": "feed1234", "status": "completed", "conclusion": "failure", "created_at": "2026-07-18T00:00:00Z"}
  ]
}
EOF
cat >"$TMP/lane-annotations-handoff.json" <<'EOF'
{
  "90": "pr-review-main concluded: failure class=rate-limit turns=3 credential=REVIEWS_CLAUDE_CODE_OAUTH_TOKEN. lane-outcome {\"v\":1,\"lane\":\"pr-review-main-claude-review\",\"outcome\":\"failure\",\"class\":\"rate-limit\",\"credential\":{\"secret\":\"REVIEWS_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"REVIEWS\"},\"handoff\":true,\"turns\":3}\npr-review-main concluded: failure class=other turns=5 credential=FALLBACK_CLAUDE_CODE_OAUTH_TOKEN. lane-outcome {\"v\":1,\"lane\":\"pr-review-main-claude-review\",\"outcome\":\"failure\",\"class\":\"other\",\"credential\":{\"secret\":\"FALLBACK_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"FALLBACK\"},\"fallback\":{\"reason\":\"limit-stop\"},\"turns\":5}\npr-review-main concluded: failure class=credit-stop turns=1 credential=REVIEWS_CLAUDE_API_KEY. lane-outcome {\"v\":1,\"lane\":\"pr-review-main-claude-review\",\"outcome\":\"failure\",\"class\":\"credit-stop\",\"credential\":{\"secret\":\"REVIEWS_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"REVIEWS\"},\"handoff\":true,\"turns\":1}"
}
EOF
LANES_HANDOFF="$(section "$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
  --lane-runs-json "$TMP/lane-runs-handoff.json" --lane-annotations-json "$TMP/lane-annotations-handoff.json" "${CLEAR_COST_ARGS[@]}" 2>&1)" "== Lanes")"
assert_contains "lanes: a handoff record neither classes the run nor counts a limit stop" "$LANES_HANDOFF" \
  "pr-review-main.yml  runs=1  failed=1 [rate-limit 0, max-turns 0, auth 0, other 1]  limit-stops=0  restarts=0"
assert_contains "lanes: turns come from the leg that ended the run" "$LANES_HANDOFF" "turns: max=5"
assert_contains "lanes: a handed-off key leg's credit stop still names its key" "$LANES_HANDOFF" "KEY: REVIEWS credit-stop (1 of 1)"
assert_contains "lanes: a handed-off key leg still counts in SPEND" "$LANES_HANDOFF" "SPEND: REVIEWS cost not recorded (n=1)"
cat >"$TMP/lane-runs-legacy.json" <<'EOF'
{
  "pr-verify.yml": [
    {"id": 95, "html_url": "http://x/runs/95", "event": "workflow_run", "display_title": "PR L", "head_sha": "beef1234", "status": "completed", "conclusion": "failure", "created_at": "2026-07-18T00:00:00Z"}
  ]
}
EOF
cat >"$TMP/lane-annotations-legacy.json" <<'EOF'
{
  "95": "pr-verify exited with: failure class=rate-limit turns=3 max-turns=30 models=claude-opus-5-5 profile=standard"
}
EOF
LANES_LEGACY="$(section "$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
  --lane-runs-json "$TMP/lane-runs-legacy.json" --lane-annotations-json "$TMP/lane-annotations-legacy.json" "${CLEAR_COST_ARGS[@]}" 2>&1)" "== Lanes")"
assert_contains "lanes: legacy tokens alone class no run" "$LANES_LEGACY" \
  "pr-verify.yml  runs=1  failed=1 [rate-limit 0, max-turns 0, auth 0, other 1]  limit-stops=0  restarts=0"
assert_not_contains "lanes: legacy tokens alone give no turns" "$LANES_LEGACY" "turns: max="
assert_contains "lanes: legacy tokens alone are no lane record" "$LANES_LEGACY" "    1 run(s) left out: no lane record was read"
cat >"$TMP/lane-runs-classes.json" <<'EOF'
{
  "pr-review-main.yml": [
    {"id": 96, "html_url": "http://x/runs/96", "event": "workflow_run", "display_title": "PR U", "head_sha": "c0de1234", "status": "completed", "conclusion": "failure", "created_at": "2026-07-18T00:00:00Z"},
    {"id": 97, "html_url": "http://x/runs/97", "event": "workflow_run", "display_title": "PR V", "head_sha": "c0de5678", "status": "completed", "conclusion": "success", "created_at": "2026-07-18T01:00:00Z"},
    {"id": 98, "html_url": "http://x/runs/98", "event": "workflow_run", "display_title": "PR W", "head_sha": "c0de9abc", "status": "completed", "conclusion": "failure", "created_at": "2026-07-18T02:00:00Z"}
  ]
}
EOF
cat >"$TMP/lane-annotations-classes.json" <<'EOF'
{
  "96": "pr-review concluded: failure. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"failure\",\"class\":\"review-unposted\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"}}",
  "97": "pr-review completed. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"shellFailed\":true,\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"}}",
  "98": "pr-review exited with: failure. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"failure\",\"class\":\"shell-failed\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"}}"
}
EOF
LANES_CLASSES="$(section "$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
  --lane-runs-json "$TMP/lane-runs-classes.json" --lane-annotations-json "$TMP/lane-annotations-classes.json" "${CLEAR_COST_ARGS[@]}" 2>&1)" "== Lanes")"
assert_contains "lanes: review-unposted is shown as its own class, and shell-failed runs are counted" "$LANES_CLASSES" \
  "pr-review-main.yml  runs=3  failed=2 [rate-limit 0, max-turns 0, auth 0, other 1, review-unposted 1]  limit-stops=0  restarts=0  shell-failed=2"
assert_exit "lanes: a fully read brief with lanes exits 0" 0 "$(
  bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" --decisions-json "$TMP/decisions.json" \
    --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
    --lane-runs-json "$TMP/lane-runs.json" --lane-annotations-json "$TMP/lane-annotations.json" "${CLEAR_COST_ARGS[@]}" >/dev/null 2>&1
  echo $?
)"
printf '[1,2]\n' >"$TMP/lane-runs-bad.json"
OUT_LANES_BAD="$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
  --lane-runs-json "$TMP/lane-runs-bad.json" 2>&1)"
assert_contains "lanes: a runs file that is not an object is UNREADABLE" "$(section "$OUT_LANES_BAD" "== Lanes")" "UNREADABLE:"
assert_contains "models: a pr-verify record with models and no profile gets its row" "$LANES" \
  "    pr-verify  profile=unknown  runs=3  pass=0/3  median-turns=-  max-turns-hits=0  models=claude-opus-5-5"
assert_contains "models: a lane whose records carry no models still gets a row" "$LANES" \
  "    work-resolve-issue  profile=unknown  runs=5  pass=1/5  median-turns=4  max-turns-hits=0  models=none recorded"
assert_not_contains "keys: runs with no lane-outcome record print no KEY line" "$LANES" "KEY:"

cat >"$TMP/key-runs.json" <<'EOF'
{
  "pr-review-hosted.yml": [
    {"id": 50, "html_url": "http://x/runs/50", "event": "pull_request", "display_title": "PR K", "head_sha": "k1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T10:00:00Z"},
    {"id": 51, "html_url": "http://x/runs/51", "event": "pull_request", "display_title": "PR L", "head_sha": "l1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T11:00:00Z"}
  ],
  "intake-triage.yml": [
    {"id": 60, "html_url": "http://x/runs/60", "event": "issues", "display_title": "Issue K", "head_sha": "m1", "status": "completed", "conclusion": "failure", "created_at": "2026-07-19T10:00:00Z"}
  ],
  "pr-verify.yml": [
    {"id": 70, "html_url": "http://x/runs/70", "event": "workflow_run", "display_title": "PR M", "head_sha": "n1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T10:00:00Z"},
    {"id": 71, "html_url": "http://x/runs/71", "event": "workflow_run", "display_title": "PR N", "head_sha": "n2", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T11:00:00Z"},
    {"id": 72, "html_url": "http://x/runs/72", "event": "workflow_run", "display_title": "PR O", "head_sha": "n3", "status": "completed", "conclusion": "failure", "created_at": "2026-07-19T12:00:00Z"}
  ],
  "pr-unblock.yml": [
    {"id": 80, "html_url": "http://x/runs/80", "event": "workflow_dispatch", "display_title": "Fix #3", "head_sha": "p1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T10:00:00Z"},
    {"id": 81, "html_url": "http://x/runs/81", "event": "workflow_dispatch", "display_title": "Fix #4", "head_sha": "p2", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T11:00:00Z"},
    {"id": 82, "html_url": "http://x/runs/82", "event": "workflow_dispatch", "display_title": "Fix #6", "head_sha": "p4", "status": "completed", "conclusion": "failure", "created_at": "2026-07-19T11:10:00Z"},
    {"id": 83, "html_url": "http://x/runs/83", "event": "workflow_dispatch", "display_title": "Fix #7", "head_sha": "p5", "status": "completed", "conclusion": "failure", "created_at": "2026-07-19T11:20:00Z"},
    {"id": 84, "html_url": "http://x/runs/84", "event": "workflow_dispatch", "display_title": "Fix #8", "head_sha": "p6", "status": "completed", "conclusion": "failure", "created_at": "2026-07-19T11:30:00Z"},
    {"id": 90, "html_url": "http://x/runs/90", "event": "workflow_dispatch", "display_title": "Fix #5", "head_sha": "p3", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T12:00:00Z"}
  ]
}
EOF
cat >"$TMP/key-annotations.json" <<'EOF'
{
  "50": "pr-review completed: credential=REVIEWS_CLAUDE_CODE_OAUTH_TOKEN fallback=auth turns=9 max-turns=30 models=claude-opus-5-5. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"REVIEWS_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"REVIEWS\"},\"fallback\":{\"reason\":\"auth\"},\"turns\":9,\"models\":[\"claude-opus-5-5\"]} Findings (if any) are in the PR comments.",
  "51": "pr-review completed: credential=REVIEWS_CLAUDE_API_KEY turns=7 max-turns=30 models=claude-opus-5-5. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"REVIEWS_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"REVIEWS\"},\"turns\":7,\"models\":[\"claude-opus-5-5\"]} Findings (if any) are in the PR comments.",
  "60": "Claude intake triage exited with: failure class=auth credential=INTAKE_CLAUDE_API_KEY. lane-outcome {\"v\":1,\"lane\":\"intake-triage\",\"outcome\":\"failure\",\"class\":\"auth\",\"credential\":{\"secret\":\"INTAKE_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"INTAKE\"},\"error\":{\"type\":\"permission_error\"}} Last SDK result: {\"is_error\":true}",
  "70": "pr-verify exited with: failure class=rate-limit credential=AUTOMATIONS_CLAUDE_API_KEY. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"failure\",\"class\":\"rate-limit\",\"credential\":{\"secret\":\"AUTOMATIONS_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"AUTOMATIONS\"}}\npr-verify completed: credential=AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN fallback=credit-stop turns=4 max-turns=60 models=claude-opus-5-5. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"success\",\"credential\":{\"secret\":\"AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"AUTOMATIONS\"},\"fallback\":{\"reason\":\"credit-stop\"},\"turns\":4,\"maxTurns\":60,\"models\":[\"claude-opus-5-5\"]} Findings (if any) are in the PR comments.",
  "71": "pr-verify completed: credential=AUTOMATIONS_CLAUDE_API_KEY turns=5 max-turns=60 models=claude-opus-5-5. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"success\",\"credential\":{\"secret\":\"AUTOMATIONS_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"AUTOMATIONS\"},\"turns\":5,\"maxTurns\":60,\"models\":[\"claude-opus-5-5\"]} Findings (if any) are in the PR comments.",
  "72": "pr-verify exited with: failure class=credit-stop credential=CREDIT_CLAUDE_API_KEY. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"failure\",\"class\":\"credit-stop\",\"credential\":{\"secret\":\"CREDIT_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"CREDIT\"},\"error\":{\"type\":\"billing_error\"}} Last SDK result: {\"is_error\":true}",
  "80": "pr-unblock completed: credential=PR_UNBLOCK_CLAUDE_API_KEY turns=6 max-turns=40 models=claude-sonnet-5. lane-outcome {\"v\":1,\"lane\":\"fix-ci\",\"outcome\":\"success\",\"credential\":{\"secret\":\"PR_UNBLOCK_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"PR_UNBLOCK\"},\"turns\":6}\nactivity=fix-ci",
  "81": "pr-unblock completed: credential=PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN fallback=no-key turns=6 max-turns=40 models=claude-sonnet-5. lane-outcome {\"v\":1,\"lane\":\"fix-ci\",\"outcome\":\"success\",\"credential\":{\"secret\":\"PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"PR_UNBLOCK\"},\"fallback\":{\"reason\":\"no-key\"},\"turns\":6}\nactivity=fix-ci",
  "82": "pr-unblock exited with: failure class=auth credential=PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN. lane-outcome {\"v\":1,\"lane\":\"fix-ci\",\"outcome\":\"failure\",\"class\":\"auth\",\"credential\":{\"secret\":\"PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"PR_UNBLOCK\"}}",
  "83": "pr-unblock exited with: failure class=auth. lane-outcome {\"v\":1,\"credential\":\"PR_UNBLOCK_CLAUDE_API_KEY\",\"class\":\"auth\"}\npr-unblock exited. lane-outcome {\"v\":1,\"credential\":{\"role\":\"PR_UNBLOCK\"},\"fallback\":\"auth\"}\npr-unblock exited. lane-outcome {\"v\":1,\"credential\":{\"role\":\"BAD\\n\",\"kind\":\"api-key\"},\"class\":\"auth\"}",
  "84": "fix-ci completed. lane-outcome {\"v\":1,\"lane\":\"fix-ci\",\"outcome\":\"success\",\"credential\":{\"secret\":\"TWO_A_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"TWO_A\"}}\nfix-docs exited with: failure class=auth. lane-outcome {\"v\":1,\"lane\":\"fix-docs\",\"outcome\":\"failure\",\"class\":\"auth\",\"credential\":{\"secret\":\"TWO_B_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"TWO_B\"}}",
  "90": "pr-unblock completed: credential=ZED_CLAUDE_CODE_OAUTH_TOKEN fallback=auth turns=6. lane-outcome {\"v\":2,\"lane\":\"fix-ci\",\"outcome\":\"success\",\"credential\":{\"secret\":\"ZED_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"ZED\"},\"fallback\":{\"reason\":\"auth\"}}"
}
EOF
KEYS="$(section "$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
  --lane-runs-json "$TMP/key-runs.json" --lane-annotations-json "$TMP/key-annotations.json" "${CLEAR_COST_ARGS[@]}" 2>&1)" "== Lanes")"
assert_contains "keys: a successful run with fallback=auth flags the role and names its key secret" "$KEYS" \
  "  KEY: REVIEWS auth (fallback on 1 of 2 runs read) — replace REVIEWS_CLAUDE_API_KEY"
assert_not_contains "keys: the auth line never names the subscription token" "$KEYS" "replace REVIEWS_CLAUDE_CODE_OAUTH_TOKEN"
assert_contains "keys: a failing key leg with class=auth is flagged" "$KEYS" \
  "  KEY: INTAKE auth (fallback on 1 of 1 runs read) — replace INTAKE_CLAUDE_API_KEY"
assert_contains "keys: pr-verify's class=rate-limit with fallback=credit-stop is a credit stop" "$KEYS" \
  "  KEY: AUTOMATIONS credit-stop (1 of 2) — rotate a spare key into AUTOMATIONS"
assert_not_contains "keys: a credit stop is not read as auth" "$KEYS" "KEY: AUTOMATIONS auth"
assert_contains "keys: a key leg that failed with class=credit-stop and no fallback is a credit stop" "$KEYS" \
  "  KEY: CREDIT credit-stop (1 of 1) — rotate a spare key into CREDIT"
assert_not_contains "keys: a key leg's credit stop is not read as auth" "$KEYS" "KEY: CREDIT auth"
assert_not_contains "keys: a healthy key leg and a no-key fallback print no KEY line" "$KEYS" "KEY: PR_UNBLOCK"
assert_not_contains "keys: a record version this reader does not know is not read" "$KEYS" "KEY: ZED"
assert_not_contains "keys: malformed records leave the section readable" "$KEYS" "UNREADABLE"
assert_not_contains "keys: a role name with a trailing newline is not a role" "$KEYS" "KEY: BAD"
assert_contains "keys: each role in a run is judged by its own records" "$KEYS" \
  "  KEY: TWO_B auth (fallback on 1 of 1 runs read) — replace TWO_B_CLAUDE_API_KEY"
assert_not_contains "keys: a healthy role beside a failing one is not flagged" "$KEYS" "KEY: TWO_A"
assert_contains "keys: the model-usage table still renders" "$KEYS" "model usage by activity and profile"
assert_eq "keys: one line per role and problem" "5" "$(grep -c "^  KEY: " <<<"$KEYS")"

KEY_LIVE="$TMP/rest-keys"
mkdir -p "$KEY_LIVE"
cp "$REST/"*.json "$KEY_LIVE/"
jq -n '{total_count: 200, workflow_runs: [range(200) as $i | {id: (1000 + $i), html_url: "http://x/runs/\(1000 + $i)", event: "issues", display_title: "Issue F\($i)", head_sha: "m1", status: "completed", conclusion: "failure", created_at: (("2026-07-19T00:00:00Z" | fromdateiso8601) + $i * 60 | todate)}]}' \
  >"$KEY_LIVE/$(rest_key "$R/actions/workflows/intake-triage.yml/runs?created=>=2026-07-13&per_page=100").json"
jq -n '{total_count: 3, workflow_runs: [range(3) as $i | {id: (901 + $i), html_url: "http://x/runs/\(901 + $i)", event: "workflow_dispatch", display_title: "Fix #\(901 + $i)", head_sha: "q\($i)", status: "completed", conclusion: "success", created_at: "2026-07-18T0\($i):00:00Z"}]}' \
  >"$KEY_LIVE/$(rest_key "$R/actions/workflows/pr-unblock.yml/runs?created=>=2026-07-13&per_page=100").json"
printf '{"total_count": 0, "workflow_runs": []}\n' \
  >"$KEY_LIVE/$(rest_key "$R/actions/workflows/pr-review-main.yml/runs?created=>=2026-07-13&per_page=100").json"
for key_run in $(seq 1000 1199); do
  printf '{"total_count": 1, "jobs": [{"id": 5555}]}\n' >"$KEY_LIVE/$(rest_key "$R/actions/runs/$key_run/jobs?per_page=100").json"
done
printf '%s\n' '[{"message": "intake-triage exited with: failure. lane-outcome {\"v\":1,\"lane\":\"intake-triage\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"rate-limit\"}"}]' >"$KEY_LIVE/$(rest_key "$R/check-runs/5555/annotations?per_page=100").json"
for key_run in 901 902 903; do
  printf '{"total_count": 1, "jobs": [{"id": %s0, "name": "fix-ci / run"}]}\n' "$key_run" \
    >"$KEY_LIVE/$(rest_key "$R/actions/runs/$key_run/jobs?per_page=100").json"
  cat >"$KEY_LIVE/$(rest_key "$R/check-runs/${key_run}0/annotations?per_page=100").json" <<'EOF'
[{"message": "pr-unblock completed: credential=PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN fallback=credit-stop turns=6 max-turns=40 models=claude-sonnet-5. lane-outcome {\"v\":1,\"lane\":\"fix-ci\",\"outcome\":\"success\",\"credential\":{\"secret\":\"PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"PR_UNBLOCK\"},\"fallback\":{\"reason\":\"credit-stop\"},\"turns\":6} Last SDK result: lane-outcome {\"v\":1,\"credential\":{\"role\":\"FORGED\",\"kind\":\"api-key\"},\"class\":\"auth\"}"}]
EOF
done
KEYS_LIVE="$(section "$(MB_GH_FIXTURES="$KEY_LIVE" run_stub rest)" "== Lanes")"
assert_contains "keys live: the newest 3 runs of a lane are read when failed runs fill the cap" "$KEYS_LIVE" \
  "  KEY: PR_UNBLOCK credit-stop (3 of 3) — rotate a spare key into PR_UNBLOCK"
assert_contains "keys live: the newest runs come out of the cap, not on top of it" "$KEYS_LIVE" \
  "intake-triage.yml  runs=200  failed=200 [rate-limit 197, max-turns 0, auth 0, other 0, unread 3]"
assert_not_contains "keys live: a record after the first in one message is not read" "$KEYS_LIVE" "KEY: FORGED"
assert_contains "keys live: a caller job named by its id still names the activity" "$KEYS_LIVE" \
  "    pr-unblock / fix-ci  profile=unknown  runs=3"
assert_not_contains "keys live: a later record in one message flags no role" "$KEYS_LIVE" "KEY: PR_UNBLOCK auth"
assert_contains "keys live: the cap's overflow is reported" "$KEYS_LIVE" \
  "  PARTIAL: annotations read for 200 runs, the newest 3 of each lane and then failed runs first; 3 more were not read (raise --lane-read-limit)"

cat >"$TMP/spend-runs.json" <<'EOF'
{
  "pr-verify.yml": [
    {"id": 100, "html_url": "http://x/runs/100", "event": "workflow_run", "display_title": "PR S1", "head_sha": "s1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T10:00:00Z"},
    {"id": 101, "html_url": "http://x/runs/101", "event": "workflow_run", "display_title": "PR S2", "head_sha": "s2", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T11:00:00Z"},
    {"id": 102, "html_url": "http://x/runs/102", "event": "workflow_run", "display_title": "PR S3", "head_sha": "s3", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T12:00:00Z"},
    {"id": 103, "html_url": "http://x/runs/103", "event": "workflow_run", "display_title": "PR S4", "head_sha": "s4", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T13:00:00Z"}
  ],
  "intake-triage.yml": [
    {"id": 110, "html_url": "http://x/runs/110", "event": "issues", "display_title": "Issue S", "head_sha": "t1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T10:00:00Z"},
    {"id": 111, "html_url": "http://x/runs/111", "event": "issues", "display_title": "Issue T", "head_sha": "t2", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T11:00:00Z"}
  ],
  "pr-review-hosted.yml": [
    {"id": 120, "html_url": "http://x/runs/120", "event": "pull_request", "display_title": "PR R", "head_sha": "r1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T10:00:00Z"},
    {"id": 121, "html_url": "http://x/runs/121", "event": "pull_request", "display_title": "PR R2", "head_sha": "r2", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T11:00:00Z"},
    {"id": 122, "html_url": "http://x/runs/122", "event": "pull_request", "display_title": "PR R3", "head_sha": "r3", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T12:00:00Z"}
  ],
  "pr-unblock.yml": [
    {"id": 130, "html_url": "http://x/runs/130", "event": "workflow_dispatch", "display_title": "Fix #9", "head_sha": "u1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T10:00:00Z"}
  ]
}
EOF
cat >"$TMP/spend-annotations.json" <<'EOF'
{
  "100": "pr-verify completed: credential=AUTOMATIONS_CLAUDE_API_KEY turns=5. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"success\",\"credential\":{\"secret\":\"AUTOMATIONS_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"AUTOMATIONS\"},\"turns\":5,\"costUsd\":1}",
  "101": "pr-verify completed: credential=AUTOMATIONS_CLAUDE_API_KEY turns=5. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"success\",\"credential\":{\"secret\":\"AUTOMATIONS_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"AUTOMATIONS\"},\"turns\":5,\"costUsd\":3}",
  "102": "pr-verify exited with: failure class=credit-stop credential=AUTOMATIONS_CLAUDE_API_KEY. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"failure\",\"class\":\"credit-stop\",\"credential\":{\"secret\":\"AUTOMATIONS_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"AUTOMATIONS\"},\"handoff\":true,\"costUsd\":4}\npr-verify completed: credential=AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN fallback=credit-stop turns=4. lane-outcome {\"v\":1,\"lane\":\"pr-verify\",\"outcome\":\"success\",\"credential\":{\"secret\":\"AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"AUTOMATIONS\"},\"fallback\":{\"reason\":\"credit-stop\"},\"turns\":4,\"costUsd\":9}",
  "110": "Claude intake triage completed: credential=AUTOMATIONS_CLAUDE_API_KEY turns=3. lane-outcome {\"v\":1,\"lane\":\"intake-triage\",\"outcome\":\"success\",\"credential\":{\"secret\":\"AUTOMATIONS_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"AUTOMATIONS\"},\"turns\":3,\"costUsd\":2}",
  "120": "pr-review completed: credential=REVIEWS_CLAUDE_API_KEY turns=7. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"REVIEWS_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"REVIEWS\"},\"turns\":7}",
  "121": "pr-review completed. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"EVEN_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"EVEN\"},\"costUsd\":1}\nother leg. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"bad_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"bad\"},\"costUsd\":1}\nother leg. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"HUGE_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"HUGE\"},\"costUsd\":1e17}",
  "122": "pr-review completed. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"EVEN_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"EVEN\"},\"costUsd\":4}\nother leg. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"EVEN_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"EVEN\"},\"class\":\"credit-stop\",\"costUsd\":100}\nother leg. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"EVEN_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"EVEN\"},\"costUsd\":-1}\nother leg. lane-outcome {\"v\":1,\"lane\":\"pr-review\",\"outcome\":\"success\",\"credential\":{\"secret\":\"EVEN_CLAUDE_API_KEY\",\"kind\":\"api-key\",\"role\":\"EVEN\"},\"costUsd\":\"2\"}",
  "130": "pr-unblock completed: credential=PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN fallback=no-key turns=6. lane-outcome {\"v\":1,\"lane\":\"fix-ci\",\"outcome\":\"success\",\"credential\":{\"secret\":\"PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\",\"role\":\"PR_UNBLOCK\"},\"fallback\":{\"reason\":\"no-key\"},\"turns\":6,\"costUsd\":5}\nactivity=fix-ci"
}
EOF
SPEND="$(section "$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
  --lane-runs-json "$TMP/spend-runs.json" --lane-annotations-json "$TMP/spend-annotations.json" "${CLEAR_COST_ARGS[@]}" 2>&1)" "== Lanes")"
assert_contains "spend: the median successful key leg, scaled by the role's lane runs per day, labeled a list-price estimate" "$SPEND" \
  "  SPEND: AUTOMATIONS ~\$1.71/day (list price, n=4) — estimate: median \$2.00 per successful key leg × 6 runs over 7d; \$10.00 summed over the legs read"
assert_eq "spend: one line per role prefix, across lanes and secrets" "1" "$(grep -c "^  SPEND: AUTOMATIONS " <<<"$SPEND")"
assert_not_contains "spend: never grouped by lane id" "$SPEND" "SPEND: pr-verify"
assert_contains "spend: a key leg with no costUsd says so" "$SPEND" "  SPEND: REVIEWS cost not recorded (n=1)"
assert_not_contains "spend: a role with only token legs prints no spend line" "$SPEND" "SPEND: PR_UNBLOCK"
assert_contains "spend: an even count takes the mean of the middle two; a successful credit-stop leg and a negative or string cost are left out" "$SPEND" \
  "  SPEND: EVEN ~\$1.07/day (list price, n=5) — estimate: median \$2.50 per successful key leg × 3 runs over 7d; \$105.00 summed over the legs read"
assert_contains "spend: a cost past the bound is not a cost" "$SPEND" "  SPEND: HUGE cost not recorded (n=1)"
assert_not_contains "spend: a role outside the role pattern prints nothing" "$SPEND" "SPEND: bad"
assert_not_contains "spend: the section stays readable" "$SPEND" "UNREADABLE"
assert_contains "spend: legs without costUsd elsewhere print cost not recorded" "$KEYS" "  SPEND: INTAKE cost not recorded (n=1)"

cat >"$TMP/model-runs.json" <<'EOF'
{
  "pr-unblock.yml": [
    {"id": 30, "html_url": "http://x/runs/30", "event": "pull_request", "display_title": "PR A", "head_sha": "a1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T10:00:00Z"},
    {"id": 31, "html_url": "http://x/runs/31", "event": "pull_request", "display_title": "PR A", "head_sha": "a2", "status": "completed", "conclusion": "failure", "created_at": "2026-07-19T11:00:00Z"},
    {"id": 32, "html_url": "http://x/runs/32", "event": "pull_request", "display_title": "PR B", "head_sha": "b1", "status": "completed", "conclusion": "success", "created_at": "2026-07-18T10:00:00Z"},
    {"id": 33, "html_url": "http://x/runs/33", "event": "pull_request", "display_title": "PR C", "head_sha": "c1", "status": "completed", "conclusion": "success", "created_at": "2026-07-18T11:00:00Z"},
    {"id": 34, "html_url": "http://x/runs/34", "event": "pull_request", "display_title": "PR D", "head_sha": "d1", "status": "completed", "conclusion": "failure", "created_at": "2026-07-17T10:00:00Z"},
    {"id": 35, "html_url": "http://x/runs/35", "event": "pull_request", "display_title": "PR E", "head_sha": "e1", "status": "completed", "conclusion": "failure", "created_at": "2026-07-17T11:00:00Z"},
    {"id": 36, "html_url": "http://x/runs/36", "event": "pull_request", "display_title": "PR F", "head_sha": "f1", "status": "completed", "conclusion": "success", "created_at": "2026-07-16T10:00:00Z"},
    {"id": 37, "html_url": "http://x/runs/37", "event": "pull_request", "display_title": "PR G", "head_sha": "g1", "status": "completed", "conclusion": "cancelled", "created_at": "2026-07-16T11:00:00Z"}
  ],
  "intake-triage.yml": [
    {"id": 40, "html_url": "http://x/runs/40", "event": "issues", "display_title": "Issue Q", "head_sha": "m1", "status": "completed", "conclusion": "success", "created_at": "2026-07-19T09:00:00Z"}
  ]
}
EOF
cat >"$TMP/model-annotations.json" <<'EOF'
{
  "30": "pr-unblock completed. lane-outcome {\"v\":1,\"lane\":\"resolve-conflicts\",\"outcome\":\"success\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"turns\":8,\"maxTurns\":40,\"models\":[\"claude-sonnet-5\"]} Findings (if any) are in the PR comments.\nactivity=resolve-conflicts",
  "31": "pr-unblock exited with: failure. lane-outcome {\"v\":1,\"lane\":\"resolve-conflicts\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"max-turns\",\"turns\":40,\"maxTurns\":40,\"models\":[\"claude-sonnet-5\",\"claude-haiku-5\"]} (infrastructure error)\nactivity=resolve-conflicts",
  "32": "pr-unblock completed: profile=standard. lane-outcome {\"v\":1,\"lane\":\"fix-docs\",\"outcome\":\"success\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"turns\":12,\"maxTurns\":40,\"models\":[\"claude-opus-5\"]} Findings (if any) are in the PR comments.\nactivity=fix-docs",
  "33": "activity=address-feedback\npr-unblock completed. lane-outcome {\"v\":1,\"lane\":\"address-feedback\",\"outcome\":\"success\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"turns\":5,\"maxTurns\":40,\"models\":[\"claude-sonnet-5\"]}",
  "34": "pr-unblock exited with: failure. lane-outcome {\"v\":1,\"lane\":\"resolve-conflicts\",\"outcome\":\"failure\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"class\":\"max-turns\",\"turns\":40,\"maxTurns\":40,\"models\":[\"claude-sonnet-5\"]}\nactivity=resolve-conflicts",
  "36": "pr-unblock completed. lane-outcome {\"v\":1,\"lane\":\"resolve-conflicts\",\"outcome\":\"success\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"turns\":10,\"maxTurns\":40,\"models\":[\"claude-sonnet-5\"]}\nactivity=resolve-conflicts",
  "37": "The run was canceled by @someone.\nactivity=resolve-conflicts",
  "40": "Claude intake triage completed. lane-outcome {\"v\":1,\"lane\":\"intake-triage\",\"outcome\":\"success\",\"credential\":{\"secret\":\"CLAUDE_CODE_OAUTH_TOKEN\",\"kind\":\"oauth-token\"},\"turns\":3,\"maxTurns\":10,\"models\":[\"claude-sonnet-5\"]} Findings (if any) are in the PR comments."
}
EOF
models_brief() {
  bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
    --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
    --lane-runs-json "$TMP/model-runs.json" --lane-annotations-json "$TMP/model-annotations.json" "$@" 2>&1
}
MODELS="$(section "$(models_brief)" "== Lanes")"
assert_contains "models: a lane with no activity= is its own activity" "$MODELS" \
  "    intake-triage  profile=unknown  runs=1  pass=1/1  median-turns=3  max-turns-hits=0  models=claude-sonnet-5"
assert_contains "models: a pipeline activity gets its own row" "$MODELS" \
  "    pr-unblock / address-feedback  profile=unknown  runs=1  pass=1/1  median-turns=5  max-turns-hits=0  models=claude-sonnet-5"
assert_contains "models: each pipeline activity gets its own row" "$MODELS" \
  "    pr-unblock / fix-docs  profile=unknown  runs=1  pass=1/1  median-turns=12  max-turns-hits=0  models=claude-opus-5"
assert_not_contains "models: a profile= token in free text is not read" "$MODELS" "profile=standard"
assert_contains "models: pass count, even-count median, max-turns hits and the union of models" "$MODELS" \
  "    pr-unblock / resolve-conflicts  profile=unknown  runs=4  pass=2/4  median-turns=25  max-turns-hits=2  models=claude-haiku-5,claude-sonnet-5"
assert_contains "models: runs with no lane record read, unread or recordless, are left out and counted" "$MODELS" \
  "    2 run(s) left out: no lane record was read"
assert_contains "models: no threshold set prints no RECOMMENDED line" "$MODELS" \
  "    no threshold set: pass --max-turns-hits N for RECOMMENDED lines"
assert_not_contains "models: no RECOMMENDED line without a threshold" "$MODELS" "RECOMMENDED:"
MODELS_T1="$(section "$(models_brief --max-turns-hits 1)" "== Lanes")"
assert_contains "models: hits over the threshold print RECOMMENDED for that cell" "$MODELS_T1" \
  "    RECOMMENDED: pr-unblock / resolve-conflicts profile=unknown hit max-turns 2 times, over the threshold of 1;"
assert_eq "models: only the cell over the threshold is RECOMMENDED" "1" "$(grep -c "RECOMMENDED:" <<<"$MODELS_T1")"
assert_not_contains "models: a set threshold drops the no-threshold line" "$MODELS_T1" "no threshold set"
MODELS_T2="$(section "$(models_brief --max-turns-hits 2)" "== Lanes")"
assert_not_contains "models: hits equal to the threshold do not exceed it" "$MODELS_T2" "RECOMMENDED:"
assert_exit "models: a non-numeric threshold is an invalid argument" 3 "$(
  models_brief --max-turns-hits many >/dev/null
  echo $?
)"

OUT_COST_CLEAR="$(cost_brief "${CLEAR_COST_ARGS[@]}")"
RC_COST_CLEAR=$?
COST_CLEAR="$(section "$OUT_COST_CLEAR" "== Cost")"
assert_exit "cost: an all-clear brief exits 0" 0 "$RC_COST_CLEAR"
assert_contains "cost: a product's month net sums its SKUs" "$COST_CLEAR" "OK         GitHub usage 2026-07 actions: net 0"
assert_contains "cost: every product used this month gets a line" "$COST_CLEAR" "OK         GitHub usage 2026-07 git_lfs: net 0"
assert_not_contains "cost: an earlier month's charge is not this month's" "$COST_CLEAR" "12.34"
assert_contains "cost: a zero budget that stops at its limit is OK" "$COST_CLEAR" "OK         GitHub budget ai_credits: amount 0, stop at limit on"
assert_contains "cost: the subscription read is named" "$COST_CLEAR" "INFO       Azure subscription: sub-example (Enabled)"
assert_contains "cost: an Azure budget under its amount and forecast is OK, with the data date and the read time" "$COST_CLEAR" \
  "OK         Azure budget budget-example: spent 1.5, forecast 3.25 (alert above 100), of 100 USD; usage data through 2026-07-19; read 2026-07-20T08:00Z UTC"
assert_contains "cost: private minutes against the included minutes, public repos left out" "$COST_CLEAR" \
  "OK         GitHub Actions minutes 2026-07, private repos: 400 of 3000 minutes included (13%)"
assert_contains "cost: private artifact storage against the month's included GB-hours" "$COST_CLEAR" \
  "OK         GitHub Actions storage 2026-07, private repos: 100 of 1488 GB-hours included (7%)"
assert_contains "cost: org admins are not reported as collaborators; archived repos are not judged" "$COST_CLEAR" \
  "OK         GitHub collaborators: no direct collaborator besides org admins on 2 repos"
assert_contains "cost: a Claude secret on pull_request and a workflow_run without one are clear" "$COST_CLEAR" \
  "OK         GitHub fork-triggered workflows: none reads a _CLAUDE_ secret or passes every secret (2 files on 2 repos)"
assert_contains "cost: a required budget far from its end is OK" "$COST_CLEAR" \
  "OK         Azure budget and anomaly alerts: budget budget-example ends 2030-01-01"
assert_contains "cost: an enabled anomaly alert far from its end is OK" "$COST_CLEAR" \
  "OK         Azure budget and anomaly alerts: anomaly alert anomaly-example ends 2030-01-01"
assert_contains "cost: a workspace's peak day under half its cap is OK" "$COST_CLEAR" \
  "OK         Azure Log Analytics log-example: peak 0.2 GB on 2026-07-10 of a 1 GB daily cap (20%)"
assert_contains "cost: all-Free Defender plans are informational" "$COST_CLEAR" "INFO       Azure Defender plans: 3 plans, all Free"
assert_contains "cost: a Defender cost row at 0 beside another service's charge is OK" "$COST_CLEAR" \
  "OK         Azure Defender charges, month to date: 0 USD"
assert_contains "cost: an unrelated write in the activity log is not an alert" "$COST_CLEAR" \
  "OK         Azure activity, last 24h: no Defender plan, policy assignment or role assignment writes"
assert_contains "cost: the secure score is informational" "$COST_CLEAR" "INFO       Azure secure score: ASC score 30/60"
assert_contains "cost: Advisor security counts are informational" "$COST_CLEAR" "INFO       Azure Advisor security: 0 recommendation(s)"
assert_contains "cost: Advisor cost counts are informational" "$COST_CLEAR" "INFO       Azure Advisor cost: 0 recommendation(s)"
assert_not_contains "cost: an all-clear section carries no ALERT" "$COST_CLEAR" "ALERT"
assert_not_contains "cost: an all-clear brief counts no lost section" "$OUT_COST_CLEAR" "sections unreadable"

OUT_COST_ALERT="$(cost_brief --billing-usage-json "$TMP/billing-usage-alert.json" --billing-budgets-json "$TMP/billing-budgets-alert.json" \
  --org-scan-json "$TMP/org-scan-alert.json" --azure-json "$TMP/azure-alert.json" "${ALERT_CONFIG[@]}")"
RC_COST_ALERT=$?
COST_ALERT="$(section "$OUT_COST_ALERT" "== Cost")"
assert_exit "cost: an ALERT is data, not a lost section (exit 0)" 0 "$RC_COST_ALERT"
assert_contains "cost: a product charging this month is an ALERT" "$COST_ALERT" "ALERT      GitHub usage 2026-07 actions: net 3.46"
assert_contains "cost: a product at net 0 beside it stays OK" "$COST_ALERT" "OK         GitHub usage 2026-07 git_lfs: net 0"
assert_contains "cost: a budget above 0 is an ALERT" "$COST_ALERT" "ALERT      GitHub budget actions: amount 25, stop at limit on"
assert_contains "cost: a budget that does not stop at its limit is an ALERT" "$COST_ALERT" "ALERT      GitHub budget codespaces: amount 0, stop at limit off"
assert_contains "cost: a zero budget that stops is OK beside them" "$COST_ALERT" "OK         GitHub budget packages: amount 0, stop at limit on"
assert_contains "cost: a budget page that says more follow is PARTIAL" "$COST_ALERT" "PARTIAL: GitHub budgets: more than one page; the rest were not read"
assert_contains "cost: an Azure budget whose spend reached its amount is an ALERT" "$COST_ALERT" \
  "ALERT      Azure budget at-cap: spent 50, forecast 50 (alert above 50), of 50 USD"
assert_contains "cost: an Azure budget a cent under its amount and its forecast threshold is OK" "$COST_ALERT" \
  "OK         Azure budget under-cap: spent 49.99, forecast 49.99 (alert above 50), of 50 USD"
assert_contains "cost: a forecast above --forecast-alert is an ALERT" "$COST_ALERT" \
  "ALERT      Azure budget forecast-high: spent 10, forecast 60 (alert above 50), of 200 USD"
assert_contains "cost: private minutes at half the included amount are an ALERT" "$COST_ALERT" \
  "ALERT      GitHub Actions minutes 2026-07, private repos: 1600 of 3000 minutes included (53%)"
assert_contains "cost: private storage at half the included amount is an ALERT" "$COST_ALERT" \
  "ALERT      GitHub Actions storage 2026-07, private repos: 800 of 1488 GB-hours included (54%)"
assert_contains "cost: a direct collaborator who is not an org admin is an ALERT" "$COST_ALERT" \
  "ALERT      GitHub collaborators: app-private: direct collaborator contractor-example"
assert_contains "cost: a pull_request_target workflow reading a _CLAUDE_ secret is an ALERT" "$COST_ALERT" \
  "ALERT      GitHub fork-triggered workflows: app-private .github/workflows/merge.yml: pull_request_target reads EXAMPLE_CLAUDE_KEY"
assert_contains "cost: a workflow_run workflow reading one by index is an ALERT" "$COST_ALERT" \
  "ALERT      GitHub fork-triggered workflows: app-private .github/workflows/after.yml: workflow_run reads OTHER_CLAUDE_TOKEN"
assert_not_contains "cost: a commented-out trigger or an event expression is not a fork trigger" "$COST_ALERT" "commented.yml"
assert_contains "cost: a required budget that does not exist is an ALERT" "$COST_ALERT" \
  "ALERT      Azure budget and anomaly alerts: budget missing-budget is missing"
assert_contains "cost: a required budget ending within 30 days is an ALERT" "$COST_ALERT" \
  "ALERT      Azure budget and anomaly alerts: budget ending-soon ends 2026-08-01, within 30 days"
assert_contains "cost: a disabled anomaly alert is an ALERT" "$COST_ALERT" \
  "ALERT      Azure budget and anomaly alerts: anomaly alert anomaly-example is Disabled"
assert_contains "cost: a workspace peak at half its cap is an ALERT" "$COST_ALERT" \
  "ALERT      Azure Log Analytics log-busy: peak 0.6 GB on 2026-07-12 of a 1 GB daily cap (60%)"
assert_contains "cost: a workspace with no daily cap is an ALERT" "$COST_ALERT" \
  "ALERT      Azure Log Analytics log-uncapped: no daily cap; peak 0.1 GB on 2026-07-13"
assert_contains "cost: a Defender plan off the Free tier is listed, never an ALERT" "$COST_ALERT" "INFO       Azure Defender plans: not Free: VirtualMachines (Standard)"
assert_contains "cost: Defender and Security Center charges this month are an ALERT" "$COST_ALERT" \
  "ALERT      Azure Defender charges, month to date: 5.5 USD"
assert_contains "cost: role assignment writes are an ALERT with the latest event" "$COST_ALERT" \
  "ALERT      Azure activity, last 24h: Microsoft.Authorization/roleAssignments/write: 2 event(s), latest 2026-07-20T03:05Z UTC by b@example.invalid"
assert_contains "cost: a Defender plan write is matched whatever its case" "$COST_ALERT" \
  "ALERT      Azure activity, last 24h: microsoft.security/pricings/write: 1 event(s)"
assert_contains "cost: a policy assignment write is an ALERT" "$COST_ALERT" \
  "ALERT      Azure activity, last 24h: Microsoft.Authorization/policyAssignments/write: 1 event(s)"
assert_not_contains "cost: an unrelated write stays out of the alerts" "$COST_ALERT" "storageAccounts/write"

OUT_COST_403="$(cost_brief --billing-usage-json "$TMP/billing-403.json" --billing-budgets-json "$TMP/billing-403.json" \
  --org-scan-json "$TMP/org-scan-clear.json" --azure-json "$TMP/azure-clear.json")"
RC_COST_403=$?
COST_403="$(section "$OUT_COST_403" "== Cost")"
assert_exit "cost 403: a billing read refused for want of an org admin counts the section as lost" 6 "$RC_COST_403"
assert_contains "cost 403: the header counts the cost section" "$OUT_COST_403" "1 of 11 sections unreadable: cost"
assert_contains "cost 403: the usage line is UNREADABLE with the fix" "$COST_403" \
  "UNREADABLE GitHub usage 2026-07: org admin needed: run gh auth login with an org admin account"
assert_contains "cost 403: the minutes line is UNREADABLE too" "$COST_403" \
  "UNREADABLE GitHub Actions minutes 2026-07, private repos: org admin needed: run gh auth login with an org admin account"
assert_contains "cost 403: the storage line is UNREADABLE too" "$COST_403" \
  "UNREADABLE GitHub Actions storage 2026-07, private repos: org admin needed: run gh auth login with an org admin account"
assert_contains "cost 403: the budgets line is UNREADABLE with the fix" "$COST_403" \
  "UNREADABLE GitHub budgets: org admin needed: run gh auth login with an org admin account"
assert_eq "cost 403: no line is SKIPPED" "0" "$(grep -c SKIPPED <<<"$COST_403")"
COST_ARGS=(--azure-json "$TMP/azure-clear.json" --org-scan-json "$TMP/org-scan-clear.json")
OUT_COST_403_LIVE="$(run_stub forbidden --org example --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" --behind-json "$TMP/behind.json" \
  --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged-clean.json" \
  --lane-runs-json "$TMP/lanes-empty.json")"
RC_COST_403_LIVE=$?
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
assert_exit "cost 403 live: a gh 403 on billing counts the cost section as lost" 6 "$RC_COST_403_LIVE"
assert_contains "cost 403 live: the live refusal reads as a missing org admin" "$(section "$OUT_COST_403_LIVE" "== Cost")" \
  "UNREADABLE GitHub usage 2026-07: org admin needed: run gh auth login with an org admin account"

jq 'del(.account)' "$TMP/azure-clear.json" >"$TMP/azure-no-account.json"
OUT_COST_NOAZ="$(cost_brief --billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json" \
  --azure-json "$TMP/azure-no-account.json")"
RC_COST_NOAZ=$?
COST_NOAZ="$(section "$OUT_COST_NOAZ" "== Cost")"
assert_exit "logged out: the cost section counts as lost" 6 "$RC_COST_NOAZ"
assert_eq "logged out: all ten Azure lines are UNREADABLE and name az login" "10" "$(grep -c "^  UNREADABLE Azure .*run az login$" <<<"$COST_NOAZ")"
assert_eq "logged out: no other Azure line prints" "10" "$(grep -c "^  [A-Z]* *Azure" <<<"$COST_NOAZ")"
assert_contains "logged out: the Log Analytics line names az login" "$COST_NOAZ" \
  "UNREADABLE Azure Log Analytics: no account in --azure-json; run az login"
assert_contains "logged out: the GitHub lines still print" "$COST_NOAZ" "OK         GitHub usage 2026-07 actions: net 0"

jq 'del(.pricings)' "$TMP/azure-clear.json" >"$TMP/azure-no-pricings.json"
OUT_COST_ONE="$(cost_brief --billing-usage-json "$TMP/billing-usage-clear.json" --billing-budgets-json "$TMP/billing-budgets-clear.json" \
  --azure-json "$TMP/azure-no-pricings.json")"
RC_COST_ONE=$?
COST_ONE="$(section "$OUT_COST_ONE" "== Cost")"
assert_exit "cost one unreadable: the brief exits 6" 6 "$RC_COST_ONE"
assert_contains "cost one unreadable: the header names the cost section" "$OUT_COST_ONE" "1 of 11 sections unreadable: cost"
assert_contains "cost one unreadable: the failed read is its own UNREADABLE line" "$COST_ONE" "UNREADABLE Azure Defender plans: no pricings in --azure-json"
assert_contains "cost one unreadable: the reads beside it still print" "$COST_ONE" "OK         Azure budget budget-example: spent 1.5, forecast 3.25"
printf '{"usageItems": "not a list"}\n' >"$TMP/billing-usage-bad.json"
COST_BAD="$(section "$(cost_brief --billing-usage-json "$TMP/billing-usage-bad.json" --billing-budgets-json "$TMP/billing-budgets-clear.json" \
  --azure-json "$TMP/azure-clear.json")" "== Cost")"
assert_contains "cost unparsable: a usage response of the wrong shape is UNREADABLE" "$COST_BAD" \
  "UNREADABLE GitHub usage 2026-07: could not parse the billing usage"

OUT_COST_ONLY="$(run_stub blocked)"
RC_COST_ONLY=$?
assert_exit "cost only: a brief whose cost lines read is never exit 5" 6 "$RC_COST_ONLY"
assert_contains "cost only: the header counts the ten lost sections" "$OUT_COST_ONLY" \
  "10 of 11 sections unreadable: queues stuck merge-ready decisions telemetry stranded landed agent-decided lanes touches"

OUT_FIXTURE_RUN="$(cost_brief)"
RC_FIXTURE_RUN=$?
COST_FIXTURE_RUN="$(section "$OUT_FIXTURE_RUN" "== Cost")"
assert_exit "cost fixture run: an unread cost section exits non-zero" 6 "$RC_FIXTURE_RUN"
assert_contains "cost fixture run: no org is resolved for GitHub billing" "$COST_FIXTURE_RUN" \
  "UNREADABLE GitHub usage 2026-07: no org resolved; pass --org"
assert_eq "cost fixture run: every GitHub line is UNREADABLE" "6" "$(grep -c "^  UNREADABLE GitHub .*: no org resolved; pass --org$" <<<"$COST_FIXTURE_RUN")"
assert_eq "cost fixture run: every Azure line is UNREADABLE" "10" \
  "$(grep -c "^  UNREADABLE Azure .*: not read live in a fixture run; pass --subscription or --azure-json$" <<<"$COST_FIXTURE_RUN")"
assert_eq "cost fixture run: no line is SKIPPED" "0" "$(grep -c SKIPPED <<<"$COST_FIXTURE_RUN")"

mb_finish "morning-brief-b.test.sh"
