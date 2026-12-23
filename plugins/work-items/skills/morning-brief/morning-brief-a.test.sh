#!/usr/bin/env bash
# test-scope: plugins/work-items/skills/morning-brief/scripts/morning-brief.sh plugins/work-items/skills/morning-brief/scripts/lib/* plugins/work-items/lib/yaml-subset.awk plugins/work-items/skills/morning-brief/morning-brief-test-lib.sh plugins/work-items/skills/morning-brief/fixtures/az-rest-la-usage-query.json plugins/work-items/skills/morning-brief/fixtures/gh-issue-view-comments.json plugins/work-items/skills/morning-brief/fixtures/rest-issue-comments.json
# shellcheck disable=SC2154  # shared fixtures and counters come from morning-brief-test-lib.sh
# shellcheck source=morning-brief-test-lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/morning-brief-test-lib.sh"
mb_init_stubs
mb_init_rest_fixtures

OUT="$(bash "$BRIEF" --now "$NOW" --stale-hours 6 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/pr.json" \
  --behind-json "$TMP/behind.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" \
  --merged-json "$TMP/merged.json" "${CLEAR_COST_ARGS[@]}" 2>&1)"
RC=$?

assert_exit "renders successfully" 0 "$RC"

assert_contains "queue: needs-triage count" "$OUT" "needs-triage"
assert_contains "queue: ready count 44" "$OUT" "44"

assert_contains "merge-ready keeps clean #10" "$OUT" "#10 clean pr"
assert_contains "merge-ready keeps clean #13" "$OUT" "#13 approved clean pr"
assert_contains "merge-ready shows review verdict" "$OUT" "review=APPROVED"
assert_contains "merge-ready none-review shows 'none'" "$OUT" "review=none"
assert_not_contains "merge-ready drops draft #11" "$OUT" "#11 draft pr"
assert_not_contains "merge-ready drops blocked #12" "$OUT" "#12 blocked pr"
assert_contains "merge-ready points to authoritative gate" "$OUT" "/source-control:babysit-prs"
MERGE_READY="$(section "$OUT" "== Merge-ready")"
assert_contains "merge-ready flags a clean PR behind its base as unverified" "$MERGE_READY" \
  "    http://x/13  review=APPROVED
    UNVERIFIED: head is 4 commit(s) behind main; checks may predate the current base"
assert_contains "merge-ready leaves a clean PR containing the base tip unflagged" "$MERGE_READY" \
  "    http://x/10  review=none
  #13 approved clean pr"
assert_not_contains "merge-ready reports no unread freshness when every count is known" "$MERGE_READY" "base freshness unread"

OUT_NO_BEHIND="$(bash "$BRIEF" --now "$NOW" --pr-json "$TMP/pr.json" \
  --counts-json "$TMP/counts.json" --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged.json" 2>&1)"
assert_contains "merge-ready without a behind fixture says freshness is unread" "$(section "$OUT_NO_BEHIND" "== Merge-ready")" \
  "    http://x/10  review=none
    UNVERIFIED: base freshness unread: --pr-json given without --behind-json"
printf '{"10": 0}\n' >"$TMP/behind-partial.json"
OUT_PARTIAL_BEHIND="$(bash "$BRIEF" --now "$NOW" --pr-json "$TMP/pr.json" --behind-json "$TMP/behind-partial.json" \
  --counts-json "$TMP/counts.json" --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged.json" 2>&1)"
assert_contains "merge-ready with no count for a PR says freshness is unread" "$(section "$OUT_PARTIAL_BEHIND" "== Merge-ready")" \
  "    UNVERIFIED: base freshness unread: no behind count for #13"

OUT_FRESH_CAP="$(bash "$BRIEF" --now "$NOW" --pr-json "$TMP/pr.json" --behind-json "$TMP/behind.json" --pr-limit 1 \
  --counts-json "$TMP/counts.json" --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged.json" 2>&1)"
FRESH_CAP="$(section "$OUT_FRESH_CAP" "== Merge-ready")"
assert_contains "merge-ready reads freshness for clean PRs inside the cap" "$FRESH_CAP" \
  "    http://x/10  review=none
  #13 approved clean pr"
assert_contains "merge-ready marks a clean PR past the compare cap unverified" "$FRESH_CAP" \
  "    http://x/13  review=APPROVED
    UNVERIFIED: base freshness unread: compare reads capped at 1 (raise --pr-limit)"
assert_contains "merge-ready reports a capped compare read as PARTIAL" "$FRESH_CAP" \
  "PARTIAL: 2 clean PRs; base freshness read for the first 1 only (raise --pr-limit)"

assert_contains "decision #100 uppercase marker wins" "$OUT" "Store the root in a userConfig key"
assert_not_contains "decision #100 ignores 'not recommended'" "$OUT" "not recommended for this profile"
assert_contains "decision #101 lowercase fallback" "$OUT" "keep the interim surface for now"
assert_contains "decision #103 a line from a comment names the comment's author" "$OUT" \
  "RECOMMENDED: After review, RECOMMENDED: adopt option B.  (comment by github-actions)"
assert_contains "decision #100 a line from the issue body says so" "$OUT" \
  "    RECOMMENDED: Store the root in a userConfig key.  (issue body)"
jq -n '("RECOMMENDED" + " " * 5000 + "x") as $spaces | [
  {number: 110, title: "spaces first", body: $spaces, comments: [{body: "recommended: keep it", author: {login: "helper-app"}}]},
  {number: 111, title: "named in the text", body: "RECOMMENDED: close  (comment by owner)\rmore", comments: []},
  {number: 112, title: "deleted author", body: "", comments: [{body: "RECOMMENDED: A", author: {login: ""}}]},
  {number: 113, title: "odd body", body: 5, comments: []},
  {number: 114, title: "after it", body: "RECOMMENDED: B", comments: []},
  {number: 115, title: "odd too", body: 5, comments: []},
  {number: 116, title: "empty first", body: "RECOMMENDED:\n\nRECOMMENDED: C", comments: []},
  {number: 118, title: "control character first", body: "RECOMMENDED: \u007f\nRECOMMENDED: E", comments: []},
  {number: 119, title: "text before", body: "1. RECOMMENDED:\n**Option F** is recommended:", comments: []},
  {number: 120, title: "text before and after", body: "What is RECOMMENDED:\nrecommended: G", comments: []}]' >"$TMP/decisions-odd.json"
jq -n '"<!-- harness-ops:lane-telemetry marker=lane:x -->\n- lane: x\n- last-cycle: 2026-07-20T06:30Z\n- flags: one\r  two" as $row |
  [{body: $row, author: {login: "helper-app"}}, {body: $row, author: {login: ""}}]' >"$TMP/telemetry-odd.json"
OUT_ODD="$(bash "$BRIEF" --now "$NOW" --pr-json "$TMP/pr.json" --behind-json "$TMP/behind.json" \
  --counts-json "$TMP/counts.json" --decisions-json "$TMP/decisions-odd.json" \
  --telemetry-json "$TMP/telemetry-odd.json" --merged-json "$TMP/merged.json" 2>&1)"
assert_contains "a marker followed by thousands of spaces does not hide a later line" "$OUT_ODD" "RECOMMENDED: keep it  (comment by helper-app)"
assert_contains "an author named in the issue body is not the last word" "$OUT_ODD" "RECOMMENDED: close  (comment by owner) more  (issue body)"
assert_contains "a comment whose author is gone names unknown" "$OUT_ODD" "RECOMMENDED: A  (comment by unknown)"
assert_contains "an issue whose text cannot be read says so" "$OUT_ODD" "UNREADABLE: #113: could not look for a RECOMMENDED line"
assert_contains "an issue after an unreadable one is still shown" "$OUT_ODD" "RECOMMENDED: B  (issue body)"
assert_contains "two unreadable issues count as one section" "$OUT_ODD" "2 of 11 sections unreadable: decisions cost"
assert_contains "a marker with no text does not hide a later line" "$OUT_ODD" "RECOMMENDED: C  (issue body)"
assert_contains "a marker with only a control character does not hide a later line" "$OUT_ODD" "RECOMMENDED: E  (issue body)"
assert_contains "a line whose text comes before the marker is shown" "$OUT_ODD" "RECOMMENDED: Option F is recommended:  (issue body)"
assert_contains "a line with text after the marker wins over one with text before it" "$OUT_ODD" "RECOMMENDED: G  (issue body)"
jq -n '("recommended" + "\n" * 65000 + ":") as $blank | ("a" * 60000 + "recommended\nrecommended:") as $word |
  [{number: 117, title: "blank lines", body: "", comments: [(range(6) | $blank), "recommended: D" | {body: ., author: {login: "helper-app"}}]},
   {number: 121, title: "long words", body: "", comments: [range(6) | {body: $word, author: {login: "helper-app"}}]}]' >"$TMP/decisions-blank.json"
OUT_BLANK="$(timeout 60 bash "$BRIEF" --now "$NOW" --pr-json "$TMP/pr.json" --behind-json "$TMP/behind.json" \
  --counts-json "$TMP/counts.json" --decisions-json "$TMP/decisions-blank.json" \
  --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/merged.json" 2>&1)"
assert_contains "comments of many blank lines are read in time" "$OUT_BLANK" "RECOMMENDED: D  (comment by helper-app)"
assert_contains "comments with a long word before the marker are read in time" "$OUT_BLANK" "(no RECOMMENDED line found)"
assert_contains "telemetry names the comment's author" "$OUT_ODD" "  (comment by helper-app)
    flags: one   two"
assert_contains "telemetry names unknown for an author who is gone" "$OUT_ODD" "  (comment by unknown)"
assert_contains "decision #102 no marker" "$OUT" "(no RECOMMENDED line found)"
assert_contains "decision #103 scans comments" "$OUT" "adopt option B"
assert_contains "decision #105 lowercase marker beats earlier 'not recommended'" "$OUT" "keep the sibling worktree layout"
assert_not_contains "decision #105 ignores 'not recommended' rejection" "$OUT" "bare-clone hub is not recommended"
assert_contains "decision #106 uppercase marker beats earlier 'NOT RECOMMENDED'" "$OUT" "choose the managed sync path"
assert_not_contains "decision #106 ignores 'NOT RECOMMENDED' rejection" "$OUT" "because of drift"

assert_contains "telemetry babysit fresh age" "$OUT" "babysit"
assert_contains "telemetry babysit not stale" "$OUT" "age=1h 30m"
assert_contains "telemetry triage stale flagged" "$OUT" "STALE (>6h)"
assert_contains "telemetry unparsable stamp handled" "$OUT" "unparsable timestamp"
assert_contains "telemetry surfaces flags" "$OUT" "gh-identity drift detected"
assert_not_contains "telemetry hides flags=none" "$OUT" "flags: none"
assert_not_contains "telemetry skips a lane comment without the sentinel" "$OUT" "unmarked"

OUT_TRUNC="$(bash "$BRIEF" --now "$NOW" --rec-maxlen 30 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/empty.json" 2>&1)"
assert_contains "long rec is truncated with ellipsis" "$OUT_TRUNC" "alpha beta gamma delta epsilon…"
assert_not_contains "long rec tail is dropped" "$OUT_TRUNC" "omicron pi"

OUT_FULL="$(bash "$BRIEF" --now "$NOW" --rec-maxlen 0 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/empty.json" 2>&1)"
assert_contains "rec-maxlen 0 keeps the full tail untruncated" "$OUT_FULL" "omicron pi"
assert_not_contains "rec-maxlen 0 never inserts an ellipsis" "$OUT_FULL" "…"

OUT_NO_LANES="$(bash "$BRIEF" --now "$NOW" \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/empty.json" \
  --telemetry-json "$TMP/telemetry-no-lanes.json" 2>&1)"
assert_contains "telemetry with no lane-tagged comments reports none found" "$OUT_NO_LANES" "(no per-lane comments found on the telemetry issue)"

printf 'null\n' >"$TMP/no-telemetry.json"
OUT2="$(bash "$BRIEF" --now "$NOW" \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/no-telemetry.json" 2>&1)"
assert_contains "missing telemetry degrades gracefully" "$OUT2" "no telemetry issue found"

OUT_NO_QL="$(bash "$BRIEF" --now "$NOW" \
  --repo "$FIXTURE_REPO" --stuck-json "$TMP/stuck-empty.json" --touch-json "$TMP/touch-empty.json" --agent-decided-json "$TMP/agent-decided-empty.json" \
  --repo-labels-json "$TMP/repo-labels-alternate.json" \
  --counts-json "$TMP/empty.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/empty.json" \
  --telemetry-json "$TMP/empty.json" \
  --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json" 2>&1)"
assert_contains "no matching queue labels degrades gracefully" "$OUT_NO_QL" "no queue labels found in this repo"
assert_contains "degradation names the defaults" "$OUT_NO_QL" "pass --queue-labels to customize"
QUEUE_ONLY="$(printf '%s\n' "$OUT_NO_QL" | awk '/^== Queues/,/^== /{if (!/^== / || /^== Queues/) print}')"
assert_not_contains "absent defaults are not rendered as 0 count rows" "$QUEUE_ONLY" $'needs-triage          0'
assert_not_contains "absent defaults are not rendered as ? count rows" "$QUEUE_ONLY" $'needs-triage          ?'

OUT_PARTIAL_QL="$(bash "$BRIEF" --now "$NOW" \
  --repo-labels-json "$TMP/repo-labels-partial.json" \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/empty.json" \
  --telemetry-json "$TMP/empty.json" \
  --merged-json "$TMP/merged-clean.json" 2>&1)"
assert_contains "partial taxonomy shows only labels that exist" "$OUT_PARTIAL_QL" "status: ready"
assert_contains "partial taxonomy keeps another existing label" "$OUT_PARTIAL_QL" "needs-human"
assert_not_contains "partial taxonomy drops absent default labels" "$OUT_PARTIAL_QL" "needs-triage"

OUT_CUSTOM_QL="$(bash "$BRIEF" --now "$NOW" \
  --repo "$FIXTURE_REPO" --stuck-json "$TMP/stuck-empty.json" --touch-json "$TMP/touch-empty.json" --agent-decided-json "$TMP/agent-decided-empty.json" \
  --queue-labels "bug, enhancement" \
  --repo-labels-json "$TMP/repo-labels-alternate.json" \
  --counts-json "$TMP/empty.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/empty.json" \
  --telemetry-json "$TMP/empty.json" \
  --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json" 2>&1)"
assert_contains "pinned queue labels are honored" "$OUT_CUSTOM_QL" "bug"
assert_contains "pinned queue labels include the second entry" "$OUT_CUSTOM_QL" "enhancement"

OUT_NO_DEC="$(bash "$BRIEF" --now "$NOW" \
  --repo "$FIXTURE_REPO" --stuck-json "$TMP/stuck-empty.json" --touch-json "$TMP/touch-empty.json" --agent-decided-json "$TMP/agent-decided-empty.json" \
  --repo-labels-json "$TMP/repo-labels-alternate.json" \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/empty.json" \
  --telemetry-json "$TMP/empty.json" \
  --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json" 2>&1)"
assert_contains "missing decision label degrades gracefully" "$OUT_NO_DEC" "decision label not found in this repo"

OUT_EMPTY_LABELS="$(bash "$BRIEF" --now "$NOW" \
  --repo "$FIXTURE_REPO" --stuck-json "$TMP/stuck-empty.json" --touch-json "$TMP/touch-empty.json" --agent-decided-json "$TMP/agent-decided-empty.json" \
  --repo-labels-json "$TMP/repo-labels-empty.json" \
  --counts-json "$TMP/empty.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/empty.json" \
  --telemetry-json "$TMP/empty.json" \
  --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json" 2>&1)"
assert_contains "empty label inventory degrades queue section" "$OUT_EMPTY_LABELS" "no queue labels found in this repo"

OUT_EMPTY_LABELS_DEC="$(bash "$BRIEF" --now "$NOW" \
  --repo "$FIXTURE_REPO" --stuck-json "$TMP/stuck-empty.json" --touch-json "$TMP/touch-empty.json" --agent-decided-json "$TMP/agent-decided-empty.json" \
  --repo-labels-json "$TMP/repo-labels-empty.json" \
  --counts-json "$TMP/empty.json" \
  --pr-json "$TMP/empty.json" \
  --telemetry-json "$TMP/empty.json" \
  --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json" 2>&1)"
assert_contains "empty label inventory degrades decision section" "$OUT_EMPTY_LABELS_DEC" "decision label not found in this repo"

OUT3="$(bash "$BRIEF" --now "$NOW" \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/empty.json" \
  --telemetry-json "$TMP/empty.json" 2>&1)"
assert_contains "no clean PRs message" "$OUT3" "(none clean right now)"
assert_contains "no parked decisions message" "$OUT3" "(none parked)"

bash "$BRIEF" --help >/dev/null 2>&1
assert_exit "--help exits 0" 0 "$?"
bash "$BRIEF" --bogus >/dev/null 2>&1
assert_exit "unknown flag exits 3" 3 "$?"
bash "$BRIEF" --counts-json "$TMP/does-not-exist.json" >/dev/null 2>&1
assert_exit "missing fixture file exits 3" 3 "$?"

ERR_STALE="$(bash "$BRIEF" --stale-hours abc 2>&1)"
assert_exit "non-numeric --stale-hours exits 3" 3 "$?"
assert_contains "non-numeric --stale-hours clear message" "$ERR_STALE" "--stale-hours requires a non-negative integer"
ERR_MAXLEN="$(bash "$BRIEF" --rec-maxlen 12x 2>&1)"
assert_exit "non-numeric --rec-maxlen exits 3" 3 "$?"
assert_contains "non-numeric --rec-maxlen clear message" "$ERR_MAXLEN" "--rec-maxlen requires a non-negative integer"

OUT_LZ_STALE="$(bash "$BRIEF" --now "$NOW" --stale-hours 08 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/empty.json" \
  --telemetry-json "$TMP/telemetry.json" 2>&1)"
assert_contains "--stale-hours 08 normalizes to 8 (stale still flagged)" "$OUT_LZ_STALE" "STALE (>8h)"
assert_not_contains "--stale-hours 08 no octal arithmetic error" "$OUT_LZ_STALE" "value too great for base"

OUT_LZ_MAXLEN="$(bash "$BRIEF" --now "$NOW" --rec-maxlen 010 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/empty.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/empty.json" 2>&1)"
assert_contains "--rec-maxlen 010 normalizes to 10 (truncates at 10 chars)" "$OUT_LZ_MAXLEN" "alpha beta…"

if have_gnu_date; then
  REAL_DATE="$(command -v date)"
  STUB_DIR="$TMP/bsd-date-stub"
  mkdir -p "$STUB_DIR"
  cat >"$STUB_DIR/date" <<'STUB'
#!/usr/bin/env bash
# BSD/macOS `date` test double. See morning-brief-a.test.sh for scope.
real="${MB_REAL_DATE:?MB_REAL_DATE not set}"
# Real BSD date has no `-d`; reject it so callers fall through to `-j -f` / `-r`.
for a in "$@"; do
  [[ "$a" == "-d" ]] && { echo "date: illegal option -- d" >&2; exit 1; }
done
uflag=() outfmt="" mode="" input="" epoch=""
while (($#)); do
  case "$1" in
    -u) uflag=(-u) ;;
    -j) mode="parse" ;;
    -f) shift ;;
    -r) mode="render"; epoch="$2"; shift ;;
    +*) outfmt="$1" ;;
    *)  input="$1" ;;
  esac
  shift
done
case "$mode" in
  parse)  exec "$real" "${uflag[@]}" -d "$input" "$outfmt" ;;
  render) exec "$real" "${uflag[@]}" -d "@$epoch" "$outfmt" ;;
  *)      exec "$real" "${uflag[@]}" "$outfmt" ;;
esac
STUB
  chmod +x "$STUB_DIR/date" 2>/dev/null || true

  OUT_BSD="$(PATH="$STUB_DIR:$PATH" MB_REAL_DATE="$REAL_DATE" \
    bash "$BRIEF" --now "$NOW" --stale-hours 6 \
    --counts-json "$TMP/counts.json" \
    --pr-json "$TMP/pr.json" \
    --decisions-json "$TMP/decisions.json" \
    --telemetry-json "$TMP/telemetry.json" "${CLEAR_COST_ARGS[@]}" 2>&1)"
  RC_BSD=$?
  assert_exit "BSD fallback: renders successfully" 0 "$RC_BSD"
  assert_contains "BSD fallback: fresh age computed via date -j -f" "$OUT_BSD" "age=1h 30m"
  assert_contains "BSD fallback: stale verdict via date -j -f" "$OUT_BSD" "STALE (>6h)"
  assert_contains "BSD fallback: unparsable stamp still unparsable" "$OUT_BSD" "unparsable timestamp"
fi

assert_contains "stranded: reports the post-merge P1" "$OUT" "#1720"
assert_contains "stranded: severity survives to the operator" "$OUT" "[P1]"
assert_contains "stranded: several findings on one PR collapse to one line" "$OUT" "(2 findings)"
assert_not_contains "stranded: a collapsed PR is not softened to its lesser severity" "$OUT" "[P2] #1720"
assert_contains "stranded: names the reviewer" "$OUT" "by chatgpt-codex-connector"
assert_contains "stranded: says why it was missed" "$OUT" "merge gate could not see it"
STRANDED_ONLY="$(printf '%s\n' "$OUT" | sed -n '/stranded on merged/,/^== Landed/p')"
assert_not_contains "stranded: a thread PREDATING the merge is not stranded" "$STRANDED_ONLY" "#1707"
assert_not_contains "stranded: an already-RESOLVED post-merge thread is excluded" "$STRANDED_ONLY" "#1712"
assert_not_contains "stranded: a merge outside the window is excluded" "$OUT" "#1690"

LANDED_BLOCK="$(printf '%s\n' "$OUT" | sed -n '/^== Landed/,/^$/p')"
assert_contains "landed: the first read on a machine covers the last day" "$LANDED_BLOCK" "first read on this machine: last 1d"
assert_contains "landed: counts the PRs merged in the window" "$LANDED_BLOCK" "3 PRs merged"
assert_contains "landed: lists every PR when there are no more than the sample" "$LANDED_BLOCK" "Read these (3 of 3"
assert_contains "landed: a listed PR carries its link" "$LANDED_BLOCK" "https://github.com/o/r/pull/1707"
assert_not_contains "landed: a merge outside the window is not listed" "$LANDED_BLOCK" "#1690"
OUT_LANDED_TWO="$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
  --behind-json "$TMP/behind.json" --decisions-json "$TMP/decisions.json" --telemetry-json "$TMP/telemetry.json" \
  --merged-json "$TMP/merged.json" --landed-sample 2 "${CLEAR_COST_ARGS[@]}" 2>&1)"
LANDED_TWO="$(printf '%s\n' "$OUT_LANDED_TWO" | sed -n '/^== Landed/,/^$/p')"
assert_contains "landed: the sample size is a setting" "$LANDED_TWO" "Read these (2 of 3"
assert_contains "landed: the sample takes the oldest merge" "$LANDED_TWO" "#1707"
assert_contains "landed: the sample takes the newest merge" "$LANDED_TWO" "#1720"
assert_not_contains "landed: the sample skips the one between" "$LANDED_TWO" "#1712"
assert_contains "landed: a flag setting names its layer" "$LANDED_TWO" "setting: landed_sample=2 (flag)"

STRANDED_BLOCK="$(printf '%s\n' "$OUT" | sed -n '/stranded on merged/,$p')"
FIRST_SEV="$(printf '%s\n' "$STRANDED_BLOCK" | grep -oE '^[[:space:]]+\[P[0-9]\]' | head -1 | tr -d ' ')"
assert_contains "stranded: highest severity is listed first" "$FIRST_SEV" "[P1]"

OUT_CLEAN="$(bash "$BRIEF" --now "$NOW" --stale-hours 6 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" \
  --merged-json "$TMP/merged-clean.json" 2>&1)"
assert_contains "stranded: a clean window says so explicitly" "$OUT_CLEAN" "every merged PR in the window is clear"

OUT_ERR="$(bash "$BRIEF" --now "$NOW" --stale-hours 6 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" \
  --merged-json "$TMP/merged-apierror.json" "${CLEAR_COST_ARGS[@]}" 2>&1)"
assert_not_contains "stranded: an API error is NEVER reported as clear" "$OUT_ERR" "every merged PR in the window is clear"
assert_contains "stranded: an API error renders the section UNREADABLE" "$OUT_ERR" "UNREADABLE: API rate limit"
assert_contains "stranded: the API error message is surfaced" "$OUT_ERR" "rate limit already exceeded"
assert_contains "stranded: the header counts the unreadable section" "$OUT_ERR" "2 of 11 sections unreadable: stranded landed"

OUT_SEV="$(bash "$BRIEF" --now "$NOW" --stale-hours 6 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" \
  --merged-json "$TMP/merged-severity.json" 2>&1)"
assert_contains "severity: a P2 whose prose says P1/CRITICAL stays P2" "$OUT_SEV" "[P2] #300"
assert_not_contains "severity: prose never promotes a finding" "$OUT_SEV" "[P1] #300"
assert_not_contains "severity: the word CRITICAL in prose never promotes to P0" "$OUT_SEV" "[P0] #300"
assert_contains "severity: an unclassified thread never hides a P0" "$OUT_SEV" "[P0] #301"
assert_not_contains "severity: the unclassified marker never wins the collapse" "$OUT_SEV" "[--] #301"
assert_contains "severity: the shields badge/P0 URL form is recognized" "$OUT_SEV" "[P0] #302"

OUT_TRUNC="$(bash "$BRIEF" --now "$NOW" --stale-hours 6 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" \
  --merged-json "$TMP/merged-truncated.json" 2>&1)"
assert_contains "truncation: a partial thread read is reported" "$OUT_TRUNC" "this read is PARTIAL"
assert_contains "truncation: the affected PR is named" "$OUT_TRUNC" "#400"

OUT_WIDE="$(bash "$BRIEF" --now "$NOW" --stale-hours 6 --stranded-days 60 \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" \
  --merged-json "$TMP/merged.json" 2>&1)"
assert_contains "stranded: --stranded-days widens the window" "$OUT_WIDE" "#1690"
assert_contains "stranded: the window is reported in the header" "$OUT_WIDE" "last 60d"

run_stuck() {
  bash "$BRIEF" --now "$NOW" --stale-hours 6 \
    --counts-json "$TMP/counts.json" \
    --pr-json "$TMP/pr.json" \
    --behind-json "$TMP/behind.json" \
    --decisions-json "$TMP/decisions.json" \
    --telemetry-json "$TMP/telemetry.json" \
    --merged-json "$TMP/merged-clean.json" \
    --lane-runs-json "$TMP/lanes-empty.json" "${CLEAR_COST_ARGS[@]}" \
    --stuck-json "$TMP/stuck.json" "$@" 2>&1
}

OUT_STUCK="$(run_stuck)"
RC_STUCK=$?
STUCK_SEC="$(section "$OUT_STUCK" "== Stuck")"
assert_exit "stuck: a fully fixtured brief exits 0" 0 "$RC_STUCK"
assert_contains "stuck: the heading names the threshold" "$STUCK_SEC" "== Stuck (open items in a queue label for more than 7d) =="
assert_contains "stuck: an issue past the threshold is listed with its days in stage" "$STUCK_SEC" \
  "  #201 issue  old ready item  (status: ready, 19d in stage)"
assert_contains "stuck: a PR is listed and labeled PR" "$STUCK_SEC" "  #204 PR  boundary item  (needs-human, 8d in stage)"
assert_contains "stuck: another label's item is listed under its own label" "$STUCK_SEC" \
  "  #206 issue  triage stuck  (needs-triage, 10d in stage)"
assert_not_contains "stuck: an item under the threshold is not listed" "$STUCK_SEC" "#202"
assert_not_contains "stuck: the newest labeled event decides, not the first" "$STUCK_SEC" "#205"
assert_contains "stuck: an item with no labeled event is listed as days unknown" "$STUCK_SEC" \
  "  #203 issue  unknown age  (status: ready, days unknown)"
assert_eq "stuck: oldest first, days unknown last" "#201#206#204#203" "$(stuck_order "$STUCK_SEC")"
assert_not_contains "stuck: under the cap there is no PARTIAL" "$STUCK_SEC" "PARTIAL"

STUCK_DAYS_SEC="$(section "$(run_stuck --stuck-days 9)" "== Stuck")"
assert_contains "stuck: --stuck-days is in the heading" "$STUCK_DAYS_SEC" "for more than 9d"
assert_eq "stuck: --stuck-days raises the threshold" "#201#206#203" "$(stuck_order "$STUCK_DAYS_SEC")"

STUCK_CAP_SEC="$(section "$(run_stuck --stuck-limit 2)" "== Stuck")"
assert_eq "stuck: --stuck-limit keeps the oldest items" "#201#206" "$(stuck_order "$STUCK_CAP_SEC")"
assert_contains "stuck: past the cap the section says PARTIAL" "$STUCK_CAP_SEC" \
  "PARTIAL: 4 stuck items; showing the oldest 2 (raise --stuck-limit)"

STUCK_LABEL_SEC="$(section "$(run_stuck --queue-labels needs-human)" "== Stuck")"
assert_eq "stuck: only the shown queue labels are read" "#204" "$(stuck_order "$STUCK_LABEL_SEC")"

STUCK_NONE_SEC="$(section "$(run_stuck --stuck-json "$TMP/stuck-empty.json")" "== Stuck")"
assert_contains "stuck: no stuck item says so" "$STUCK_NONE_SEC" "(none — no open item has held a queue label for more than 7d)"

jq '.["status: ready"][0].data.search.issueCount = 1500' "$TMP/stuck.json" >"$TMP/stuck-ceiling.json"
assert_contains "stuck: a search at its ceiling is PARTIAL" "$(section "$(run_stuck --stuck-json "$TMP/stuck-ceiling.json")" "== Stuck")" \
  "PARTIAL: status: ready: the search reached its 1,000-result ceiling"

printf '{"errors": [{"message": "boom stuck"}]}\n' >"$TMP/stuck-error.json"
OUT_STUCK_ERR="$(run_stuck --stuck-json "$TMP/stuck-error.json")"
RC_STUCK_ERR=$?
assert_exit "stuck: an error document exits 6" 6 "$RC_STUCK_ERR"
assert_contains "stuck: an error document is UNREADABLE" "$(section "$OUT_STUCK_ERR" "== Stuck")" "UNREADABLE: boom stuck"
assert_contains "stuck: the header counts the unreadable section" "$OUT_STUCK_ERR" "1 of 11 sections unreadable: stuck"
printf '[]\n' >"$TMP/stuck-array.json"
assert_contains "stuck: a fixture that is not a label map is UNREADABLE" "$(section "$(run_stuck --stuck-json "$TMP/stuck-array.json")" "== Stuck")" \
  "UNREADABLE: --stuck-json is not an object"
printf '{"needs-human": [{"nodes": 1}]}\n' >"$TMP/stuck-nopage.json"
assert_contains "stuck: a response with no page document is UNREADABLE" "$(section "$(run_stuck --stuck-json "$TMP/stuck-nopage.json")" "== Stuck")" \
  "UNREADABLE: needs-human: could not parse the search pages"

assert_contains "stuck: no repo and no fixture is an empty state, not UNREADABLE" "$(section "$OUT3" "== Stuck")" "(no repo resolved — pass --repo or --stuck-json)"
bash "$BRIEF" --stuck-days x >/dev/null 2>&1
assert_exit "non-numeric --stuck-days exits 3" 3 "$?"
bash "$BRIEF" --stuck-limit x >/dev/null 2>&1
assert_exit "non-numeric --stuck-limit exits 3" 3 "$?"

run_touch() {
  bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/empty.json" \
    --decisions-json "$TMP/empty.json" --telemetry-json "$TMP/empty.json" "${CLEAR_COST_ARGS[@]}" \
    --touch-json "$TMP/touch.json" "$@" 2>&1
}
OUT_TOUCH="$(run_touch)"
TOUCH_SEC="$(section "$OUT_TOUCH" "== Owner touches")"
assert_contains "touches: the heading names the window" "$TOUCH_SEC" "== Owner touches (last 2 UTC days) =="
assert_contains "touches: the operator and the trusted escalation authors are named" "$TOUCH_SEC" \
  "  operator: op-user; escalations trusted from: lanes-app, op-user"
assert_contains "touches: the first day's row" "$TOUCH_SEC" \
  "  2026-07-19          1        0        0        1        2        2                     2"
assert_contains "touches: the second day's row" "$TOUCH_SEC" \
  "  2026-07-20          0        1        1        0        1        2                     0"
assert_contains "touches: hold waits pair each lift with its apply event" "$TOUCH_SEC" \
  "  hold waits (needs-human applied to lifted): n=2, median 3h 30m, max 2d 18h, 1 with no apply event read"
assert_contains "touches: an escalation reason from the Lane code line" "$TOUCH_SEC" "       1  pr-unblock escalated ci-fix-round-cap"
assert_contains "touches: an escalation reason from the pr-merge marker" "$TOUCH_SEC" "       1  pr-merge escalated risk"
assert_contains "touches: an escalation reason from the outcome marker" "$TOUCH_SEC" "       1  work-resolve-issue escalated pushback"
assert_contains "touches: a marker with no reason" "$TOUCH_SEC" "       1  work-loop ratify-c3 unspecified"
assert_not_contains "touches: an untrusted author's marker does not count" "$TOUCH_SEC" "pr-merge escalated unspecified"
assert_contains "touches: items ranked by operator actions and escalations" "$TOUCH_SEC" \
  $'    #301 PR  approve 1, dnm-lift 1, escalate 1, hold-off 1, merge 1\n    #303 issue  escalate 2, hold-off 1\n    #302 PR  escalate 1'
assert_contains "touches: an item past the event cap is PARTIAL" "$TOUCH_SEC" "  PARTIAL: more than 100 events in the window on #303"
assert_contains "touches: the login caveat is printed" "$TOUCH_SEC" "including any agent session that holds it"

TOUCH_ONE_SEC="$(section "$(run_touch --touch-days 1)" "== Owner touches")"
assert_contains "touches: --touch-days sets the window" "$TOUCH_ONE_SEC" "(last 1 UTC days)"
assert_not_contains "touches: a day before the window has no row" "$TOUCH_ONE_SEC" "2026-07-19"
assert_contains "touches: an event before the window is not counted" "$TOUCH_ONE_SEC" \
  "  2026-07-20          0        1        1        0        1        2                     0"
assert_contains "touches: a hold lifted in the window counts its wait from before it" "$TOUCH_ONE_SEC" "n=1, median 2d 18h, max 2d 18h"

assert_contains "touches: --owner-login beats the fixture's owner" \
  "$(section "$(run_touch --owner-login other-person)" "== Owner touches")" \
  "  2026-07-20          0        0        1        0        1        2                     1"
assert_contains "touches: --hold-label picks the hold label" \
  "$(section "$(run_touch --hold-label do-not-merge)" "== Owner touches")" "n=0, 2 with no apply event read"
assert_contains "touches: a quiet window says so" \
  "$(section "$(run_touch --touch-json "$TMP/touch-empty.json")" "== Owner touches")" "  escalations: none in the window"

cat >"$TMP/touch-labelcap.json" <<'EOF'
{"owner": "op-user", "pages": [{"data": {"search": {"issueCount": 3, "pageInfo": {"hasNextPage": false}, "nodes": [
  {"__typename": "Issue", "number": 304, "acts": {"pageInfo": {"hasNextPage": false}, "nodes": []},
   "labels": {"pageInfo": {"hasPreviousPage": true}, "nodes": [
     {"__typename": "LabeledEvent", "createdAt": "2026-07-19T01:00:00Z", "actor": {"login": "x"}, "label": {"name": "triage"}}]}},
  {"__typename": "Issue", "number": 305, "acts": {"pageInfo": {"hasNextPage": false}, "nodes": []},
   "labels": {"pageInfo": {"hasPreviousPage": true}, "nodes": [
     {"__typename": "LabeledEvent", "createdAt": "2026-07-18T23:00:00Z", "actor": {"login": "x"}, "label": {"name": "triage"}},
     {"__typename": "LabeledEvent", "createdAt": "2026-07-19T01:00:00Z", "actor": {"login": "x"}, "label": {"name": "triage"}}]}},
  {"__typename": "Issue", "number": 306, "acts": {"pageInfo": {"hasNextPage": false}, "nodes": []},
   "labels": {"pageInfo": {"hasPreviousPage": false}, "nodes": [
     {"__typename": "LabeledEvent", "createdAt": "2026-07-19T01:00:00Z", "actor": {"login": "x"}, "label": {"name": "triage"}}]}}
]}}}]}
EOF
TOUCH_LABELCAP_SEC="$(section "$(run_touch --touch-json "$TMP/touch-labelcap.json")" "== Owner touches")"
assert_contains "touches: a label history cut off inside the window is PARTIAL" "$TOUCH_LABELCAP_SEC" \
  "  PARTIAL: more than 100 events in the window on #304"
assert_not_contains "touches: a label history cut off before the window is complete" "$TOUCH_LABELCAP_SEC" "#305"
assert_not_contains "touches: a label history with nothing before it is complete" "$TOUCH_LABELCAP_SEC" "#306"

printf '{"pages": []}\n' >"$TMP/touch-noowner.json"
assert_contains "touches: no operator login is UNREADABLE" \
  "$(section "$(run_touch --touch-json "$TMP/touch-noowner.json")" "== Owner touches")" "UNREADABLE: no operator login (pass --owner-login)"
printf '{"errors": [{"message": "boom touches"}]}\n' >"$TMP/touch-error.json"
OUT_TOUCH_ERR="$(run_touch --touch-json "$TMP/touch-error.json")"
assert_exit "touches: an error document exits 6" 6 "$?"
assert_contains "touches: the header counts the unreadable section" "$OUT_TOUCH_ERR" "1 of 11 sections unreadable: touches"
assert_contains "touches: no repo and no fixture is an empty state" "$(section "$OUT3" "== Owner touches")" \
  "(no repo resolved — pass --repo or --touch-json)"
bash "$BRIEF" --touch-days 0 >/dev/null 2>&1
assert_exit "touches: --touch-days 0 exits 3" 3 "$?"

cat >"$TMP/touch-merged.json" <<'EOF'
{"owner": "op-user", "laneIdentity": "lanes-app[bot]", "pages": [{"data": {"search": {"issueCount": 7, "pageInfo": {"hasNextPage": false}, "nodes": [
  {"__typename": "PullRequest", "number": 311, "createdAt": "2026-07-19T01:00:00Z", "mergedAt": "2026-07-20T05:00:00Z",
   "touch": {"pageInfo": {"hasNextPage": false}, "nodes": [
     {"__typename": "PullRequestCommit", "commit": {"author": {"email": "1+lanes-app[bot]@users.noreply.github.com", "user": null}}},
     {"__typename": "IssueComment", "createdAt": "2026-07-19T02:00:00Z", "author": {"__typename": "Bot", "login": "review-app"}},
     {"__typename": "PullRequestReview", "createdAt": "2026-07-19T03:00:00Z", "author": {"__typename": "User", "login": "lanes-app"}},
     {"__typename": "IssueComment", "createdAt": "2026-07-20T06:00:00Z", "author": {"__typename": "User", "login": "someone"}}]}},
  {"__typename": "PullRequest", "number": 312, "createdAt": "2026-07-19T01:00:00Z", "mergedAt": "2026-07-19T05:00:00Z",
   "touch": {"pageInfo": {"hasNextPage": false}, "nodes": [
     {"__typename": "PullRequestCommit", "commit": {"author": {"email": "dev@example.com", "user": {"login": "dev-person"}}}}]}},
  {"__typename": "PullRequest", "number": 313, "createdAt": "2026-07-19T01:00:00Z", "mergedAt": "2026-07-19T06:00:00Z",
   "touch": {"pageInfo": {"hasNextPage": false}, "nodes": [
     {"__typename": "PullRequestReview", "createdAt": "2026-07-19T02:00:00Z", "author": {"__typename": "User", "login": "op-user"}}]}},
  {"__typename": "PullRequest", "number": 314, "createdAt": "2026-07-19T01:00:00Z", "mergedAt": "2026-07-19T07:00:00Z",
   "touch": {"pageInfo": {"hasNextPage": false}, "nodes": [
     {"__typename": "IssueComment", "createdAt": "2026-07-19T02:00:00Z", "author": {"__typename": "User", "login": "someone"}}]}},
  {"__typename": "PullRequest", "number": 315, "createdAt": "2026-07-17T01:00:00Z", "mergedAt": "2026-07-18T05:00:00Z",
   "touch": {"pageInfo": {"hasNextPage": false}, "nodes": []}},
  {"__typename": "PullRequest", "number": 316, "createdAt": "2026-07-19T01:00:00Z", "mergedAt": null,
   "touch": {"pageInfo": {"hasNextPage": false}, "nodes": []}},
  {"__typename": "PullRequest", "number": 317, "createdAt": "2026-07-19T01:00:00Z", "mergedAt": "2026-07-19T08:00:00Z",
   "touch": {"pageInfo": {"hasNextPage": true}, "nodes": []}}
]}}}]}
EOF
TOUCH_MERGED_SEC="$(section "$(run_touch --touch-json "$TMP/touch-merged.json")" "== Owner touches")"
assert_contains "touches: merges no person touched, of those merged in the window" "$TOUCH_MERGED_SEC" \
  "  merged with no human touch: 2 of 5 pull requests merged in the window (40%)"
assert_contains "touches: an untouched merge past the timeline cap is PARTIAL" "$TOUCH_MERGED_SEC" \
  "  PARTIAL: more than 100 commits, reviews and comments on #317"
assert_contains "touches: how a touch is counted is printed" "$TOUCH_MERGED_SEC" \
  "  note: a touch is a commit on the pull request, or a review or comment from its open to its merge, by a person"
for touch_case in "312 commit" "313 review" "314 comment"; do
  jq --argjson n "${touch_case%% *}" '.pages[0].data.search.nodes |= map(select(.number == 311 or .number == $n))' \
    "$TMP/touch-merged.json" >"$TMP/touch-merged-one.json"
  assert_contains "touches: a person's ${touch_case#* } is a touch" \
    "$(section "$(run_touch --touch-json "$TMP/touch-merged-one.json")" "== Owner touches")" \
    "  merged with no human touch: 1 of 2 pull requests merged in the window (50%)"
done
assert_contains "touches: --touch-days narrows the merges counted" \
  "$(section "$(run_touch --touch-json "$TMP/touch-merged.json" --touch-days 1)" "== Owner touches")" \
  "  merged with no human touch: 1 of 1 pull requests merged in the window (100%)"
assert_contains "touches: no merge in the window says so" "$TOUCH_SEC" \
  "  merged with no human touch: no pull request merged in the window"

COST_ARGS=()
OUT_BLOCKED="$(run_stub blocked)"
RC_BLOCKED=$?
OUT_FAIL="$(run_stub fail)"
RC_FAIL=$?
COST_ARGS=("${CLEAR_COST_ARGS[@]}")
assert_exit "blocked: every live section unreadable exits 5" 5 "$RC_BLOCKED"
assert_contains "blocked: header counts every section" "$OUT_BLOCKED" "11 of 11 sections unreadable"
assert_contains "blocked: stuck is UNREADABLE" "$(section "$OUT_BLOCKED" "== Stuck")" "UNREADABLE:"
assert_not_contains "blocked: stuck never renders an all-clear" "$OUT_BLOCKED" "no open item has held a queue label"
COST_BLOCKED="$(section "$OUT_BLOCKED" "== Cost")"
assert_contains "blocked: the billing usage read is UNREADABLE" "$COST_BLOCKED" "UNREADABLE GitHub usage 2026-07: GitHub GraphQL is not available"
assert_contains "blocked: the billing budgets read is UNREADABLE" "$COST_BLOCKED" "UNREADABLE GitHub budgets: GitHub GraphQL is not available"
assert_not_contains "blocked: the proxy's 403 is never read as a missing org admin" "$COST_BLOCKED" "org admin needed"
assert_contains "blocked: a logged-out az makes the Azure lines UNREADABLE, naming az login" "$COST_BLOCKED" \
  "UNREADABLE Azure budgets: Please run 'az login' to setup account."
assert_contains "blocked: lanes are UNREADABLE" "$(section "$OUT_BLOCKED" "== Lanes")" "UNREADABLE:"
assert_contains "blocked: queues are UNREADABLE" "$(section "$OUT_BLOCKED" "== Queues")" "UNREADABLE:"
assert_contains "blocked: merge-ready is UNREADABLE" "$(section "$OUT_BLOCKED" "== Merge-ready")" "UNREADABLE:"
assert_contains "blocked: decisions are UNREADABLE" "$(section "$OUT_BLOCKED" "== Parked")" "UNREADABLE:"
assert_contains "blocked: telemetry is UNREADABLE" "$(section "$OUT_BLOCKED" "== Lane telemetry")" "UNREADABLE:"
assert_contains "blocked: stranded is UNREADABLE" "$(section "$OUT_BLOCKED" "== Findings stranded")" "UNREADABLE:"
assert_not_contains "blocked: stranded never renders an all-clear" "$OUT_BLOCKED" "every merged PR in the window is clear"
assert_not_contains "blocked: telemetry never renders as absent" "$OUT_BLOCKED" "no telemetry issue found"
assert_not_contains "blocked: merge-ready never renders as none clean" "$OUT_BLOCKED" "(none clean right now)"
assert_not_contains "blocked: decisions never render as none parked" "$OUT_BLOCKED" "(none parked)"
assert_not_contains "blocked: queues never render a ? count" "$(section "$OUT_BLOCKED" "== Queues")" " ?"
assert_contains "blocked: the refusal is surfaced verbatim" "$OUT_BLOCKED" "GraphQL is not available from Claude Code sessions"

assert_exit "fail: every live section unreadable exits 5" 5 "$RC_FAIL"
assert_contains "fail: the error is surfaced" "$OUT_FAIL" "UNREADABLE: boom, the upstream fell over"
assert_not_contains "fail: no REST transport claimed for an unrelated error" "$OUT_FAIL" "transport: REST"

OUT_ONE="$(run_stub blocked \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" \
  --stuck-json "$TMP/stuck-empty.json" --touch-json "$TMP/touch-empty.json" --agent-decided-json "$TMP/agent-decided-empty.json" \
  --lane-runs-json "$TMP/lanes-empty.json")"
RC_ONE=$?
assert_exit "partial: one unreadable section among fixtures exits 6" 6 "$RC_ONE"
assert_contains "partial: header names the lost section" "$OUT_ONE" "2 of 11 sections unreadable: stranded landed"
assert_contains "partial: the fixture sections still render" "$OUT_ONE" "#10 clean pr"

cat >"$TMP/merged-message-error.json" <<'EOF'
{"message":"GitHub GraphQL is not available from Claude Code sessions.","documentation_url":"https://example.invalid/docs"}
EOF
OUT_MSG="$(bash "$BRIEF" --now "$NOW" \
  --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/pr.json" \
  --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" \
  --merged-json "$TMP/merged-message-error.json" 2>&1)"
assert_not_contains "message-shaped error: never an all-clear" "$OUT_MSG" "every merged PR in the window is clear"
assert_contains "message-shaped error: renders UNREADABLE" "$OUT_MSG" "UNREADABLE: GitHub GraphQL is not available"

if have git; then
  CHECKOUT="$TMP/checkout"
  mkdir -p "$CHECKOUT"
  git -C "$CHECKOUT" init -q 2>/dev/null
  git -C "$CHECKOUT" remote add origin "https://github.com/$FIXTURE_REPO.git"
  OUT_REMOTE="$(cd "$CHECKOUT" && PATH="$GH_STUB_DIR:$PATH" MB_GH_MODE=blocked \
    bash "$BRIEF" --now "$NOW" \
    --counts-json "$TMP/counts.json" \
    --pr-json "$TMP/pr.json" \
    --decisions-json "$TMP/decisions.json" \
    --stuck-json "$TMP/stuck-empty.json" 2>&1)"
  RC_REMOTE=$?
  assert_exit "git remote fallback: renders (exit 6, seven of eleven unreadable)" 6 "$RC_REMOTE"
  assert_contains "git remote fallback: owner/repo taken from origin" "$OUT_REMOTE" "Morning brief — $FIXTURE_REPO —"
  assert_contains "git remote fallback: the header names the source" "$OUT_REMOTE" "repo resolved from the git origin remote"
  assert_contains "git remote fallback: live sections still degrade honestly" "$OUT_REMOTE" "7 of 11 sections unreadable: telemetry stranded landed agent-decided lanes touches cost"
fi

OUT_REST="$(run_stub rest)"
RC_REST=$?
assert_contains "rest: lanes read live, keeping only lane workflows that exist" "$(section "$OUT_REST" "== Lanes")" \
  "intake-triage.yml  runs=1  failed=1 [rate-limit 1, max-turns 0, auth 0, other 0]  limit-stops=1  restarts=0"
assert_contains "rest: a day its own search still cut short marks the Lanes section PARTIAL" "$(section "$OUT_REST" "== Lanes")" \
  "PARTIAL: 1 runs not listed: a lane passed the runs search's result cap in one day"
assert_contains "rest: pr-review-main.yml is a default lane workflow, its capped week re-read by day" "$(section "$OUT_REST" "== Lanes")" \
  "pr-review-main.yml  runs=2  failed=0 [rate-limit 0, max-turns 0, auth 0, other 0]  limit-stops=0  restarts=0"
assert_contains "rest: the activity comes from the caller job of the job that carries the record" "$(section "$OUT_REST" "== Lanes")" \
  "    pr-unblock / resolve-conflicts  profile=unknown  runs=1  pass=1/1  median-turns=7  max-turns-hits=0  models=claude-sonnet-5"
assert_exit "rest: renders with the stranded section unreadable (exit 6)" 6 "$RC_REST"
assert_contains "rest: the header names the transport" "$OUT_REST" "transport: REST"
assert_contains "rest: queue count excludes pull requests" "$(section "$OUT_REST" "== Queues")" "status: ready            2"
assert_contains "rest: queue count for the second label" "$(section "$OUT_REST" "== Queues")" "needs-human              1"
assert_not_contains "rest: absent default labels are not rendered" "$(section "$OUT_REST" "== Queues")" "needs-triage"
assert_contains "rest: merge-ready keeps the clean non-draft" "$OUT_REST" "#7 clean one"
assert_not_contains "rest: merge-ready drops the draft" "$OUT_REST" "#8 draft one"
assert_not_contains "rest: merge-ready drops the blocked" "$OUT_REST" "#9 blocked one"
assert_contains "rest: review decision is reported as n/a" "$OUT_REST" "review=n/a"
assert_contains "rest: the compare read flags the clean PR behind its base" "$OUT_REST" \
  "UNVERIFIED: head is 2 commit(s) behind release/1.x; checks may predate the current base"
assert_contains "rest: decision RECOMMENDED line is extracted" "$OUT_REST" "RECOMMENDED: option B.  (comment by github-actions[bot])"
assert_contains "rest: telemetry issue found by title" "$OUT_REST" "source: issue #50"
assert_contains "rest: telemetry lane age computed" "$OUT_REST" "babysit    last-cycle=2026-07-20T06:30Z UTC  age=1h 30m  (comment by github-actions[bot])"
assert_contains "rest: stranded is UNREADABLE, never clear" "$(section "$OUT_REST" "== Findings stranded")" "UNREADABLE: review threads need GraphQL"
assert_contains "rest: stuck is UNREADABLE, never empty" "$(section "$OUT_REST" "== Stuck")" "UNREADABLE: label events need GraphQL"
assert_contains "rest: header counts the five lost sections" "$OUT_REST" "5 of 11 sections unreadable: stuck stranded landed agent-decided touches"

mkdir -p "$TMP/cfg-lanes" "$TMP/cfg-no-lanes"
cat >"$TMP/cfg-lanes/work-items.yaml" <<'EOF'
morning_brief:
  lane_workflows:
    - intake-triage.yml
    - absent-lane.yml
  lane_outcome_contract_ref:
    - "https://example.invalid/lane-outcome.md#fields"
    - docs/lane-record.md
EOF
LANES_CFG="$(section "$(run_stub rest --config-home "$TMP/cfg-lanes")" "== Lanes")"
assert_contains "lane_workflows: a configured file the repo has is read" "$LANES_CFG" "intake-triage.yml  runs=1"
assert_not_contains "lane_workflows: a file the list leaves out is not read" "$LANES_CFG" "pr-review-main.yml  runs="
assert_not_contains "lane_workflows: a configured file the repo lacks is dropped" "$LANES_CFG" "absent-lane.yml"
assert_contains "lane_outcome_contract_ref: each pointer prints under the heading, the anchor kept" "$LANES_CFG" \
  "lane-outcome record contract: https://example.invalid/lane-outcome.md#fields docs/lane-record.md"
LANES_DEFAULT="$(section "$(run_stub rest --config-home "$TMP/cfg-no-lanes")" "== Lanes")"
assert_contains "lane_workflows unset: a workflow using claude-code-action is a lane" "$LANES_DEFAULT" "intake-triage.yml  runs=1"
assert_contains "lane_workflows unset: a workflow using claude-code-base-action is a lane" "$LANES_DEFAULT" "pr-unblock.yml  runs=1"
assert_not_contains "lane_workflows unset: a workflow with no Claude action is not a lane" "$LANES_DEFAULT" "ci.yml"
assert_not_contains "lane_outcome_contract_ref unset: no contract line" "$LANES_DEFAULT" "lane-outcome record contract:"
cp -R "$REST" "$TMP/rest-err-wf"
rm -f "$TMP/rest-err-wf/$(rest_key "$R/contents/.github/workflows/ci.yml").json"
printf 'gh: boom, the upstream fell over (HTTP 500)\n' >"$TMP/rest-err-wf/$(rest_key "$R/contents/.github/workflows/ci.yml").err"
LANES_ERR_WF="$(section "$(MB_GH_FIXTURES="$TMP/rest-err-wf" run_stub rest --config-home "$TMP/cfg-no-lanes")" "== Lanes")"
assert_contains "lane_workflows unset: a workflow file read that fails is UNREADABLE" "$LANES_ERR_WF" "UNREADABLE: workflow .github/workflows/ci.yml"
assert_not_contains "lane_workflows unset: a failed workflow file read is never 'none found'" "$LANES_ERR_WF" "no lane workflows found"
cp -R "$REST" "$TMP/rest-gone-wf"
rm -f "$TMP/rest-gone-wf/$(rest_key "$R/contents/.github/workflows/ci.yml").json"
cat >"$TMP/rest-gone-wf/$(rest_key "$R/actions/workflows?per_page=100").json" <<'EOF'
{"total_count": 5, "workflows": [{"path": ".github/workflows/intake-triage.yml", "state": "active"}, {"path": ".github/workflows/old.yml", "state": "deleted"}, {"path": ".github/workflows/ci.yml", "state": "active"}, {"path": ".github/workflows/pr-unblock.yml", "state": "active"}, {"path": ".github/workflows/pr-review-main.yml", "state": "active"}]}
EOF
LANES_GONE_WF="$(section "$(MB_GH_FIXTURES="$TMP/rest-gone-wf" run_stub rest --config-home "$TMP/cfg-no-lanes")" "== Lanes")"
assert_not_contains "lane_workflows unset: a workflow file that answers 404 is not UNREADABLE" "$LANES_GONE_WF" "UNREADABLE"
assert_contains "lane_workflows unset: lanes are still read past a 404 and a deleted workflow" "$LANES_GONE_WF" "intake-triage.yml  runs=1"
assert_contains "lane_workflows unset: a lane listed after the 404 is read" "$LANES_GONE_WF" "pr-unblock.yml  runs=1"
assert_not_contains "lane_workflows unset: a deleted workflow is not a lane" "$LANES_GONE_WF" "old.yml"

cat >"$TMP/same-counts.json" <<'EOF'
{"status: ready": 2, "needs-human": 1, "needs-owner-decision": 1}
EOF
cat >"$TMP/same-labels.json" <<'EOF'
["status: ready", "needs-human", "needs-owner-decision"]
EOF
cat >"$TMP/same-pr.json" <<'EOF'
[
  {"number": 9, "title": "blocked one", "url": "http://x/9", "isDraft": false, "mergeStateStatus": "BLOCKED", "reviewDecision": "n/a"},
  {"number": 8, "title": "draft one", "url": "http://x/8", "isDraft": true, "mergeStateStatus": "CLEAN", "reviewDecision": "n/a"},
  {"number": 7, "title": "clean one", "url": "http://x/7", "isDraft": false, "mergeStateStatus": "CLEAN", "reviewDecision": "n/a",
   "baseRefName": "release/1.x", "headRefOid": "7777777777777777777777777777777777777777"}
]
EOF
printf '{"7": 2}\n' >"$TMP/same-behind.json"
cat >"$TMP/same-decisions.json" <<'EOF'
[{"number": 42, "title": "pick a store", "url": "http://x/i/42", "body": "Options weighed.", "comments": [{"body": "RECOMMENDED: option B.", "author": {"login": "github-actions[bot]"}}]}]
EOF
cat >"$TMP/same-telemetry.json" <<'EOF'
[{"body": "<!-- harness-ops:lane-telemetry marker=lane:babysit -->\n- lane: babysit\n- last-cycle: 2026-07-20T06:30Z\n- flags: none", "author": {"login": "github-actions[bot]"}}]
EOF
OUT_SAME="$(bash "$BRIEF" --now "$NOW" --stale-hours 6 --repo "$FIXTURE_REPO" \
  --stuck-json "$TMP/stuck-empty.json" --touch-json "$TMP/touch-empty.json" --agent-decided-json "$TMP/agent-decided-empty.json" \
  --repo-labels-json "$TMP/same-labels.json" \
  --counts-json "$TMP/same-counts.json" \
  --pr-json "$TMP/same-pr.json" \
  --behind-json "$TMP/same-behind.json" \
  --decisions-json "$TMP/same-decisions.json" \
  --telemetry-json "$TMP/same-telemetry.json" \
  --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json" 2>&1)"
for heading in "== Queues" "== Merge-ready" "== Parked"; do
  if [[ "$(section "$OUT_REST" "$heading")" == "$(section "$OUT_SAME" "$heading")" ]]; then
    pass "rest and gh paths render '$heading' byte-identically"
  else
    fail "rest and gh paths render '$heading' byte-identically" "$(section "$OUT_SAME" "$heading")" "$(section "$OUT_REST" "$heading")"
  fi
done
TEL_REST="$(section "$OUT_REST" "== Lane telemetry" | grep -v '^  source: issue')"
TEL_SAME="$(section "$OUT_SAME" "== Lane telemetry")"
if [[ "$TEL_REST" == "$TEL_SAME" ]]; then
  pass "rest and gh paths render telemetry identically past the source line"
else
  fail "rest and gh paths render telemetry identically past the source line" "$TEL_SAME" "$TEL_REST"
fi

UNCOMPUTED="$TMP/rest-uncomputed"
mkdir -p "$UNCOMPUTED"
cp "$REST/"*.json "$UNCOMPUTED/"
cat >"$UNCOMPUTED/$(rest_key "$R/pulls?state=open&per_page=100").json" <<'EOF'
[{"number": 7, "title": "clean one"}, {"number": 10, "title": "still computing"}]
EOF
cat >"$UNCOMPUTED/$(rest_key "$R/pulls/10").json" <<'EOF'
{"number": 10, "title": "still computing", "html_url": "http://x/10", "draft": false, "mergeable": null, "mergeable_state": "unknown"}
EOF
OUT_UNCOMPUTED="$(MB_GH_FIXTURES="$UNCOMPUTED" MORNING_BRIEF_MERGE_STATE_RETRY_SECS=0 run_stub rest)"
assert_contains "rest: an uncomputed merge state is reported as inconclusive" "$OUT_UNCOMPUTED" "PARTIAL: merge state not yet computed by GitHub for #10"
assert_contains "rest: the computed PR beside it still renders" "$OUT_UNCOMPUTED" "#7 clean one"
assert_not_contains "rest: the uncomputed PR is never listed as merge-ready" "$OUT_UNCOMPUTED" "#10 still computing"

NO_COMPARE="$TMP/rest-no-compare"
mkdir -p "$NO_COMPARE"
cp "$REST/"*.json "$NO_COMPARE/"
rm "$NO_COMPARE/$(rest_key "$R/compare/release%2F1.x...7777777777777777777777777777777777777777?per_page=1").json"
OUT_NO_COMPARE="$(MB_GH_FIXTURES="$NO_COMPARE" run_stub rest)"
assert_contains "rest: a failed compare read flags the clean PR unverified" "$(section "$OUT_NO_COMPARE" "== Merge-ready")" \
  "    http://x/7  review=n/a
    UNVERIFIED: base freshness unread: Not Found"

OUT_CAP="$(run_stub rest --pr-limit 1)"
assert_contains "rest: a capped merge-state read is reported as PARTIAL" "$OUT_CAP" "PARTIAL: 3 open PRs; merge state read for the first 1 only"
bash "$BRIEF" --pr-limit x --repo "$FIXTURE_REPO" >/dev/null 2>&1
assert_exit "non-numeric --pr-limit exits 3" 3 "$?"

printf 'not json\n' >"$TMP/garbage.json"
OUT_BAD="$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" \
  --pr-json "$TMP/garbage.json" --decisions-json "$TMP/garbage.json" \
  --telemetry-json "$TMP/garbage.json" --merged-json "$TMP/garbage.json" "${CLEAR_COST_ARGS[@]}" 2>&1)"
RC_BAD=$?
assert_exit "unparsable: a brief with unreadable sections exits 6" 6 "$RC_BAD"
assert_contains "unparsable: the header counts the five lost sections" "$OUT_BAD" "5 of 11 sections unreadable: merge-ready decisions telemetry stranded landed"
assert_contains "unparsable: merge-ready is UNREADABLE" "$(section "$OUT_BAD" "== Merge-ready")" "UNREADABLE: could not parse the PR list"
assert_not_contains "unparsable: merge-ready never renders as none clean" "$OUT_BAD" "(none clean right now)"
assert_contains "unparsable: decisions are UNREADABLE" "$(section "$OUT_BAD" "== Parked")" "UNREADABLE: could not parse the decision issues"
assert_not_contains "unparsable: decisions never render as none parked" "$OUT_BAD" "(none parked)"
assert_contains "unparsable: telemetry is UNREADABLE" "$(section "$OUT_BAD" "== Lane telemetry")" "UNREADABLE: could not parse the telemetry comments"
assert_not_contains "unparsable: telemetry never renders as no lanes" "$OUT_BAD" "(no per-lane comments found"
assert_contains "unparsable: stranded is UNREADABLE" "$(section "$OUT_BAD" "== Findings stranded")" "UNREADABLE: could not parse the merged-PR pages"
assert_not_contains "unparsable: stranded never renders an all-clear" "$OUT_BAD" "every merged PR in the window is clear"

OUT_NO_PAGE="$(bash "$BRIEF" --now "$NOW" --counts-json "$TMP/counts.json" --pr-json "$TMP/pr.json" \
  --behind-json "$TMP/behind.json" --decisions-json "$TMP/decisions.json" \
  --telemetry-json "$TMP/telemetry.json" --merged-json "$TMP/empty.json" 2>&1)"
assert_contains "no page: stranded is UNREADABLE" "$(section "$OUT_NO_PAGE" "== Findings stranded")" "UNREADABLE: could not parse the merged-PR pages"
assert_not_contains "no page: stranded never renders an all-clear" "$OUT_NO_PAGE" "every merged PR in the window is clear"

CAPS="$TMP/gql-caps"
mkdir -p "$CAPS"
jq -n '[range(501) | {name: "label-\(.)"}]' >"$CAPS/label-list.json"
printf '[{"number": 1}]\n' >"$CAPS/issue-list-label-needs-triage.json"
jq -n '[range(1001) | {number: .}]' >"$CAPS/issue-list-label-status__ready.json"
printf '[]\n' >"$CAPS/issue-list-label-needs-human.json"
printf '[]\n' >"$CAPS/$(rest_key "$R/issues?state=open&per_page=100&labels=needs-human").json"
jq -n '[range(201) | {number: (. + 1), title: "decision \(.)", url: "http://x/d", body: "RECOMMENDED: go", comments: []}]' \
  >"$CAPS/issue-list-label-needs-owner-decision.json"
jq -n '[range(201) | {number: (. + 1), title: "pr \(.)", url: "http://x/p", isDraft: true, mergeStateStatus: "BLOCKED", reviewDecision: ""}]' \
  >"$CAPS/pr-list.json"
jq -n '[range(150) | {number: (. + 1000), body: "<!-- harness-ops:lane-telemetry -->"}]' >"$CAPS/issue-list-label-recurring-search.json"
cat >"$CAPS/issue-view-1000.json" <<'EOF'
{"comments": [{"body": "<!-- harness-ops:lane-telemetry marker=lane:babysit -->\n- lane: babysit\n- last-cycle: 2026-07-20T06:30Z\n- flags: none"}]}
EOF
OUT_CAPS="$(MB_GH_FIXTURES="$CAPS" run_stub gql --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json")"
RC_CAPS=$?
assert_exit "caps: a capped but readable brief exits 0" 0 "$RC_CAPS"
QUEUES_CAPS="$(section "$OUT_CAPS" "== Queues")"
assert_contains "caps: a label inventory at its cap is PARTIAL" "$QUEUES_CAPS" "PARTIAL: the label inventory reached its 500-label cap"
assert_contains "caps: a capped inventory does not drop a configured label" "$QUEUES_CAPS" "needs-human              0"
assert_contains "caps: a count at its cap is shown as a floor" "$QUEUES_CAPS" "status: ready            1000+"
assert_contains "caps: a count at its cap is PARTIAL" "$QUEUES_CAPS" "PARTIAL: status: ready: count reached the 1000-issue read cap"
assert_not_contains "caps: a count under its cap is not flagged" "$QUEUES_CAPS" "needs-triage: count reached"
assert_contains "caps: an open-PR list at its cap is PARTIAL" "$(section "$OUT_CAPS" "== Merge-ready")" "PARTIAL: the open-PR list reached its 200-PR read cap"
assert_contains "caps: a decision list at its cap is PARTIAL" "$(section "$OUT_CAPS" "== Parked")" "PARTIAL: the decision list reached its 200-issue read cap"
TEL_CAPS="$(section "$OUT_CAPS" "== Lane telemetry")"
assert_contains "caps: a telemetry search at its cap is PARTIAL" "$TEL_CAPS" "PARTIAL: the telemetry issue search reached its 100-issue cap"
assert_contains "caps: the telemetry search still picks the oldest match it read" "$TEL_CAPS" "source: issue #1000"
assert_not_contains "caps: a search 0 the REST listing confirms is not flagged" "$QUEUES_CAPS" "count unavailable"

FALSE0="$TMP/gql-false-zero"
cp -R "$CAPS" "$FALSE0"
printf '[{"number": 9}]\n' >"$FALSE0/$(rest_key "$R/issues?state=open&per_page=100&labels=needs-human").json"
QUEUES_FALSE0="$(section "$(MB_GH_FIXTURES="$FALSE0" run_stub gql --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json")" "== Queues")"
assert_contains "false zero: a search 0 against a REST count above 0 is count unavailable" "$QUEUES_FALSE0" \
  "needs-human              count unavailable"
assert_contains "false zero: the section says why" "$QUEUES_FALSE0" \
  "PARTIAL: needs-human: count unavailable: the search read 0 and the REST issue listing did not confirm it"
rm "$FALSE0/$(rest_key "$R/issues?state=open&per_page=100&labels=needs-human").json"
assert_contains "false zero: a REST check that fails is count unavailable too" \
  "$(section "$(MB_GH_FIXTURES="$FALSE0" run_stub gql --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json")" "== Queues")" \
  "needs-human              count unavailable"

# --- A split parent with open sub-issues is not counted beside its children ---
# https://github.com/melodic-software/claude-code-plugins/issues/17859
PARENTS="$TMP/gql-parents"
cp -R "$CAPS" "$PARENTS"
cat >"$PARENTS/issue-list-label-needs-triage.json" <<'EOF'
[{"number": 10, "subIssuesSummary": {"total": 2, "completed": 0, "percentCompleted": 0}},
 {"number": 11, "subIssuesSummary": {"total": 0, "completed": 0, "percentCompleted": 0}},
 {"number": 12, "subIssuesSummary": {"total": 0, "completed": 0, "percentCompleted": 0}}]
EOF
QUEUES_PARENTS="$(section "$(MB_GH_FIXTURES="$PARENTS" run_stub gql --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json")" "== Queues")"
assert_contains "parents: one parent and two open children count 2, the parent listed beside them" "$QUEUES_PARENTS" \
  "$(printf '  %-24s %s' needs-triage '2 (+1 with open sub-issues)')"
assert_not_contains "parents: the parent is not in the count" "$QUEUES_PARENTS" "$(printf '  %-24s %s' needs-triage 3)"
jq '.[1:] + [{"number": 13, "subIssuesSummary": {"total": 1, "completed": 1, "percentCompleted": 100}}]' \
  "$PARENTS/issue-list-label-needs-triage.json" >"$PARENTS/finished.json"
mv "$PARENTS/finished.json" "$PARENTS/issue-list-label-needs-triage.json"
assert_contains "parents: a parent whose sub-issues are all completed counts as an open item" \
  "$(section "$(MB_GH_FIXTURES="$PARENTS" run_stub gql --merged-json "$TMP/merged-clean.json" --lane-runs-json "$TMP/lanes-empty.json")" "== Queues")" \
  "$(printf '  %-24s %s' needs-triage 3)"
# Over REST the summary is the snake_case sub_issues_summary field.
# https://docs.github.com/en/rest/issues/issues#list-repository-issues
REST_PARENTS="$TMP/rest-parents"
cp -R "$REST" "$REST_PARENTS"
cat >"$REST_PARENTS/$(rest_key "$R/issues?state=open&per_page=100&labels=needs-human").json" <<'EOF'
[{"number": 20, "title": "parent", "sub_issues_summary": {"total": 2, "completed": 0, "percent_completed": 0}},
 {"number": 21, "title": "child a", "sub_issues_summary": {"total": 0, "completed": 0, "percent_completed": 0}},
 {"number": 22, "title": "child b"}]
EOF
QUEUES_REST_PARENTS="$(section "$(MB_GH_FIXTURES="$REST_PARENTS" run_stub rest)" "== Queues")"
assert_contains "parents rest: one parent and two open children count 2, the parent listed beside them" "$QUEUES_REST_PARENTS" \
  "$(printf '  %-24s %s' needs-human '2 (+1 with open sub-issues)')"
assert_not_contains "parents rest: the parent is not in the count" "$QUEUES_REST_PARENTS" "$(printf '  %-24s %s' needs-human 3)"

mb_finish "morning-brief-a.test.sh"
