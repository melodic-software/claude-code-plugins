#!/usr/bin/env bash
# Exit: 0 rollup updated, closed, or unchanged; 2 usage, missing tool, or API/input error.
set -uo pipefail
# shellcheck source=/dev/null
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
export LC_ALL=C

SELF="selection-audit-rollup"
MARKER="<!-- selection-audit-gaps rollup -->"
STATE_PREFIX="<!-- selection-audit-state "
STATE_SUFFIX=" -->"
CAP=60000
WORK_STATUS_FIELD_ID=48484079 # magic-id: allow GitHub Work status issue field ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

usage() {
  printf 'usage: %s [--dry-run] <audit-dir> | --help\n' "${0##*/}"
}

die() {
  printf '%s: %s\n' "$SELF" "$*" >&2
  exit 2
}

DRY=0
AUDIT_DIR=""
while (($# > 0)); do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --dry-run) DRY=1 ;;
    -*) die "unknown option: $1" ;;
    *)
      [[ -z "$AUDIT_DIR" ]] || die "unexpected extra argument: $1"
      AUDIT_DIR="$1"
      ;;
  esac
  shift
done

[[ -n "$AUDIT_DIR" ]] || die "audit directory is required"
META_FILE="$AUDIT_DIR/meta.json"
GAPS_FILE="$AUDIT_DIR/gaps.tsv"
[[ -f "$META_FILE" && -r "$META_FILE" ]] || die "cannot read metadata file: $META_FILE"
command -v jq >/dev/null 2>&1 || die "jq is required"
if ((DRY == 0)); then
  command -v gh >/dev/null 2>&1 || die "gh is required"
  [[ -n "${GITHUB_REPOSITORY:-}" ]] || die "GITHUB_REPOSITORY is required"
fi

summary() {
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    printf '### Selection-audit gap rollup\n\n%s\n' "$1" >>"$GITHUB_STEP_SUMMARY"
  fi
  printf '%s\n' "$1"
}

meta_field() {
  jq -r "$1" "$META_FILE" 2>/dev/null || die "invalid metadata JSON: $META_FILE"
}

shard="$(meta_field '.shard // empty')"
commit="$(meta_field '.commit // "unknown"')"
run_url="$(meta_field '.run_url // ""')"
explicit_suites="$(meta_field 'if .explicit_suites == true then "true" else "false" end')"

[[ "$shard" =~ ^[0-9]+/[1-9][0-9]*$ ]] || die "invalid shard in meta.json: $shard"

if [[ "$explicit_suites" == "true" ]]; then
  summary "Explicit suite trace (shard $shard): rolling shard rollup left unchanged."
  exit 0
fi

current_gaps='[]'
if [[ -s "$GAPS_FILE" ]]; then
  current_gaps="$(jq -R -s '
    split("\n")
    | map(select(length > 0) | split("\t") | select(length >= 3)
        | {
            suite: (.[0] | gsub("[`\\r\\n<>]"; "")),
            file: (.[1] | gsub("[`\\r\\n<>]"; "")),
            verdict: (.[2] | gsub("[`\\r\\n|<>]"; ""))
          })
    | map(select((.suite | length) > 0 and (.file | length) > 0))
  ' "$GAPS_FILE")" || die "failed to parse gaps.tsv"
fi

number="" state="" reason="" existing_body=""
if ((DRY == 0)); then
  # shellcheck disable=SC2016 # jq string interpolation, not shell
  if ! listing="$(MARKER="$MARKER" gh api --paginate "repos/$GITHUB_REPOSITORY/issues?state=all&creator=github-actions%5Bbot%5D&per_page=100" \
    --jq '.[] | select(.pull_request == null)
      | select((.body // "") | sub("^[ \t\r\n]+"; "") | split("\n")[0] | rtrimstr("\r") == env.MARKER)
      | "\(.number) \(.state) \(.state_reason // "none")"')"; then
    die "could not read existing rollup issues: nothing written"
  fi
  while read -r n s r; do
    [[ "$n" =~ ^[0-9]+$ ]] || continue
    if [[ -z "$number" || ("$s" == open && "$state" != open) || ("$state" != open && "$s" != open && n -gt number) ]]; then
      number="$n" state="$s" reason="$r"
    fi
  done <<<"$listing"
  if [[ -n "$number" ]]; then
    existing_body="$(gh api "repos/$GITHUB_REPOSITORY/issues/$number" --jq '.body // ""')" ||
      die "could not read rollup issue #$number"
  fi
else
  if [[ -n "${SELECTION_AUDIT_ROLLUP_EXISTING_BODY:-}" && -r "${SELECTION_AUDIT_ROLLUP_EXISTING_BODY}" ]]; then
    existing_body="$(cat "${SELECTION_AUDIT_ROLLUP_EXISTING_BODY}")"
  fi
fi

prev_state='{"shards":{}}'
state_line="$(printf '%s\n' "$existing_body" | grep -F "$STATE_PREFIX" | tail -n 1 || true)"
if [[ -n "$state_line" ]]; then
  extracted="${state_line#*"$STATE_PREFIX"}"
  extracted="${extracted%"$STATE_SUFFIX"*}"
  if parsed="$(jq -ce 'if type == "object" and (.shards | type == "object") then {shards: .shards} else error("bad") end' <<<"$extracted" 2>/dev/null)"; then
    prev_state="$parsed"
  fi
fi

next_state="$(jq -c \
  --arg shard "$shard" \
  --arg commit "$commit" \
  --arg run_url "$run_url" \
  --argjson gaps "$current_gaps" '
  (if $shard == "0/1" then {shards: {}} else {shards: (.shards | del(.["0/1"]))} end)
  | if ($gaps | length) > 0 then
      .shards[$shard] = {commit: $commit, run_url: $run_url, gaps: $gaps}
    else
      .shards |= del(.[$shard])
    end
' <<<"$prev_state")" || die "failed to merge shard state"

total_gaps="$(jq '[.shards[] | .gaps | length] | add // 0' <<<"$next_state")"
shard_count="$(jq '.shards | length' <<<"$next_state")"

if ((total_gaps == 0)); then
  if ((DRY == 1)); then
    summary "No remaining selection gaps across tracked shards (dry-run: would close any open rollup)."
    exit 0
  fi
  if [[ "$state" != open ]]; then
    summary "No remaining selection gaps and no open rollup issue: nothing to do."
    exit 0
  fi
  gh api -X POST "repos/$GITHUB_REPOSITORY/issues/$number/comments" \
    -f body="The test-selection audit reported no remaining gaps after shard \`$shard\`${run_url:+ in $run_url}: closing." >/dev/null ||
    die "failed to comment on rollup #$number"
  gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/$number" \
    -f state=closed -f state_reason=completed >/dev/null ||
    die "failed to close rollup #$number"
  summary "No remaining selection gaps: closed rollup #$number as completed."
  exit 0
fi

if ((DRY == 0)) && [[ "$state" == closed && "$reason" == not_planned ]]; then
  summary "$total_gaps selection gap(s) across $shard_count shard(s), but rollup #$number was closed as not planned: left alone. Reopen it to resume tracking."
  exit 0
fi

render_body() {
  local max_rows="$1"
  jq -r \
    --arg marker "$MARKER" \
    --arg state_prefix "$STATE_PREFIX" \
    --arg state_suffix "$STATE_SUFFIX" \
    --arg updated_shard "$shard" \
    --arg updated_commit "$commit" \
    --arg updated_run "$run_url" \
    --argjson max_rows "$max_rows" '
    def shard_entries:
      .shards | to_entries | sort_by(.key);
    def all_rows:
      [shard_entries[] | .key as $sh | .value.gaps[] | {shard: $sh, suite: .suite, file: .file, verdict: .verdict}];
    (all_rows) as $rows
    | ($rows | length) as $total
    | ($rows[:$max_rows]) as $shown
    | ($total - ($shown | length)) as $omitted
    | (reduce $shown[] as $r ({}; .[$r.shard] += [$r])) as $by_shard
    | (reduce shard_entries[] as $e ({}; .[$e.key] = {
        commit: $e.value.commit,
        run_url: $e.value.run_url,
        gaps: (($by_shard[$e.key] // []) | map({suite, file, verdict}))
      })) as $kept_shards
    | ($kept_shards | to_entries | map(select((.value.gaps | length) > 0)) | from_entries) as $state_shards
    | "\($marker)\n\n"
    + "The daily `Maintenance Audit Test Selection` workflow found undeclared suite file reads (selection gaps). "
    + "Each scheduled shard updates its own section so other shards\u0027 gaps stay tracked until verified clean; "
    + "this issue closes automatically once every tracked shard reports zero gaps.\n\n"
    + "Latest update: shard `\($updated_shard)` at `\($updated_commit)`"
    + (if ($updated_run | length) > 0 then " (\($updated_run))" else "" end)
    + ": **\($total) gap(s)** across **\(shard_entries | length) shard(s)**.\n\n"
    + ([shard_entries[] | .key as $sh | .value as $v | ($by_shard[$sh] // []) as $sr |
        "### Shard `\($sh)` (`\($v.commit)`)"
        + (if (($v.run_url // "") | length) > 0 then " - [run](\($v.run_url))" else "" end)
        + "\n\n"
        + (if ($sr | length) > 0 then
            "| suite | file it read | selector on that file |\n| --- | --- | --- |\n"
            + ([$sr[] | "| `\(.suite)` | `\(.file)` | \(.verdict) |"] | join("\n"))
          else
            "_Rows omitted above body size cap; see the workflow artifact._"
          end)
      ] | join("\n\n"))
    + (if $omitted > 0 then "\n\n_+\($omitted) more gap(s) omitted to stay under the issue body limit; see the workflow artifacts._" else "" end)
    + "\n\nDeclare each genuine dependency in a `# test-scope:` header on the suite (rule R8 in `docs/ci-runner-routing.md#selection-rules`), "
    + "or fix the test if it mutated a tracked file during parallel runs.\n\n"
    + "\($state_prefix)\({shards: $state_shards} | tojson)\($state_suffix)\n"
  ' <<<"$next_state"
}

keep="$total_gaps"
body="$(render_body "$keep")" || die "failed to render rollup body"
while ((${#body} > CAP && keep > 0)); do
  if ((keep > 50)); then
    keep=$((keep - 25))
  else
    keep=$((keep - 1))
  fi
  body="$(render_body "$keep")" || die "failed to render truncated rollup body"
done

if ((DRY == 1)); then
  printf '%s' "$body"
  exit 0
fi

if [[ -z "$number" ]]; then
  number="$(gh api -X POST "repos/$GITHUB_REPOSITORY/issues" \
    -f type=Task \
    -f title="Test-selection audit gaps" \
    -f body="$body" \
    --jq .number)" || die "failed to open selection-audit rollup issue"
  if [[ ! "$number" =~ ^[1-9][0-9]*$ ]] ||
    ! jq -n --argjson field_id "$WORK_STATUS_FIELD_ID" '{issue_field_values: [{field_id: $field_id, value: "needs-triage"}]}' |
    gh api -X POST "repos/$GITHUB_REPOSITORY/issues/$number/issue-field-values" \
      -H 'X-GitHub-Api-Version: 2026-03-10' --input - >/dev/null; then
    die "rollup '$number' was opened without Work status needs-triage"
  fi
  summary "Opened selection-audit rollup #$number ($total_gaps gap(s) across $shard_count shard(s))."
elif [[ "$state" == open ]]; then
  gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/$number" -f body="$body" >/dev/null ||
    die "failed to update rollup #$number"
  summary "Updated selection-audit rollup #$number ($total_gaps gap(s) across $shard_count shard(s))."
else
  gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/$number" -f state=open -f body="$body" >/dev/null ||
    die "failed to reopen rollup #$number"
  summary "Reopened selection-audit rollup #$number ($total_gaps gap(s) across $shard_count shard(s))."
fi
