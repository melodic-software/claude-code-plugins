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
CAP="${SELECTION_AUDIT_ROLLUP_CAP:-60000}"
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

[[ "$CAP" =~ ^[1-9][0-9]*$ ]] || die "invalid CAP: $CAP"
[[ -n "$AUDIT_DIR" ]] || die "audit directory is required"
META_FILE="$AUDIT_DIR/meta.json"
GAPS_FILE="$AUDIT_DIR/gaps.tsv"
SUITES_FILE="$AUDIT_DIR/suites.tsv"
VERDICTS_FILE="$AUDIT_DIR/verdicts.tsv"
[[ -f "$META_FILE" && -r "$META_FILE" ]] || die "cannot read metadata file: $META_FILE"
[[ -f "$SUITES_FILE" && -r "$SUITES_FILE" ]] || die "cannot read suites file: $SUITES_FILE"
[[ -f "$VERDICTS_FILE" && -r "$VERDICTS_FILE" ]] || die "cannot read verdicts file: $VERDICTS_FILE"
command -v jq >/dev/null 2>&1 || die "jq is required"
if ((DRY == 0)); then
  command -v gh >/dev/null 2>&1 || die "gh is required"
  [[ -n "${GITHUB_REPOSITORY:-}" ]] || die "GITHUB_REPOSITORY is required"
fi

WORK_DIR="$(mktemp -d)" || die "failed to create temp dir"
trap 'rm -rf "$WORK_DIR"' EXIT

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
  summary "Explicit suite trace (shard $shard): rolling rollup left unchanged."
  exit 0
fi

jq -R -s '
  split("\n")
  | map(select(length > 0) | split("\t") | select(length >= 2 and .[1] == "0") | .[0] | gsub("[`\\r\\n<>]"; ""))
  | reduce .[] as $s ({}; if ($s | length) > 0 then .[$s] = true else . end)
' "$SUITES_FILE" >"$WORK_DIR/traced.json" || die "failed to parse suites.tsv"

has_incomplete_suites="$(jq -R -s '
  split("\n")
  | any(select(length > 0) | split("\t") | (length >= 2 and .[1] != "0"))
' "$SUITES_FILE")" || die "failed to check incomplete suites"

jq -R -s '
  split("\n")
  | map(select(length > 0) | split("\t") | select(length >= 2 and (.[1] | startswith("not checked"))) | .[0] | gsub("[`\\r\\n<>]"; ""))
  | reduce .[] as $f ({}; if ($f | length) > 0 then .[$f] = true else . end)
' "$VERDICTS_FILE" >"$WORK_DIR/unchecked.json" || die "failed to parse verdicts.tsv"

has_unchecked="$(jq 'length > 0' "$WORK_DIR/unchecked.json")" || die "failed to check unchecked verdicts"

if [[ -s "$GAPS_FILE" ]]; then
  jq -R -s '
    split("\n")
    | map(select(length > 0) | split("\t") | select(length >= 3)
        | {
            suite: (.[0] | gsub("[`\\r\\n<>]"; "")),
            file: (.[1] | gsub("[`\\r\\n<>]"; "")),
            verdict: (.[2] | gsub("[`\\r\\n|<>]"; ""))
          })
    | map(select((.suite | length) > 0 and (.file | length) > 0))
    | reduce .[] as $r ({}; .[$r.suite] += [{file: $r.file, verdict: $r.verdict}])
  ' "$GAPS_FILE" >"$WORK_DIR/current.json" || die "failed to parse gaps.tsv"
else
  printf '{}\n' >"$WORK_DIR/current.json"
fi

number="" state="" reason=""
: >"$WORK_DIR/existing-body.txt"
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
    gh api "repos/$GITHUB_REPOSITORY/issues/$number" --jq '.body // ""' >"$WORK_DIR/existing-body.txt" ||
      die "could not read rollup issue #$number"
  fi
else
  if [[ -n "${SELECTION_AUDIT_ROLLUP_EXISTING_BODY:-}" && -r "${SELECTION_AUDIT_ROLLUP_EXISTING_BODY}" ]]; then
    cp "${SELECTION_AUDIT_ROLLUP_EXISTING_BODY}" "$WORK_DIR/existing-body.txt"
  fi
fi

printf '{"suites":{},"overflow":false}\n' >"$WORK_DIR/prev.json"
state_line="$(grep -F "$STATE_PREFIX" "$WORK_DIR/existing-body.txt" | tail -n 1 || true)"
if [[ -n "$state_line" ]]; then
  extracted="${state_line#*"$STATE_PREFIX"}"
  extracted="${extracted%"$STATE_SUFFIX"*}"
  if printf '%s\n' "$extracted" | jq -ce '
    if type == "object" and (.suites | type == "object") then
      {suites: .suites, overflow: (.overflow == true)}
    else
      error("bad")
    end
  ' >"$WORK_DIR/prev-parsed.json" 2>/dev/null; then
    mv "$WORK_DIR/prev-parsed.json" "$WORK_DIR/prev.json"
  fi
fi

jq -c \
  --arg shard "$shard" \
  --arg commit "$commit" \
  --arg run_url "$run_url" \
  --slurpfile traced_arr "$WORK_DIR/traced.json" \
  --slurpfile unchecked_arr "$WORK_DIR/unchecked.json" \
  --slurpfile current_arr "$WORK_DIR/current.json" \
  --argjson has_incomplete "$has_incomplete_suites" \
  --argjson has_unchecked "$has_unchecked" '
  ($traced_arr[0]) as $traced
  | ($unchecked_arr[0]) as $unchecked
  | ($current_arr[0]) as $current
  | def merge_suite($prev_entry; $new_gaps; $keep_all_prev):
      (
        (if $keep_all_prev then ($prev_entry.gaps // [])
         else [($prev_entry.gaps // [])[] | select($unchecked[.file] == true)] end)
        + ($new_gaps // [])
      )
      | unique_by(.file)
      | sort_by(.file);

  ($shard == "0/1" and ($has_incomplete | not) and ($has_unchecked | not)) as $full_complete
  | (
      reduce ((.suites // {}) | to_entries[]) as $e ({};
        if $traced[$e.key] == true then
          (merge_suite($e.value; ($current[$e.key] // []); false)) as $merged
          | if ($merged | length) > 0 then
              .[$e.key] = {commit: $commit, run_url: $run_url, shard: $shard, gaps: $merged}
            else . end
        elif $full_complete then
          .
        elif (($current[$e.key] // []) | length) > 0 then
          .[$e.key] = {
            commit: $commit,
            run_url: $run_url,
            shard: $shard,
            gaps: merge_suite($e.value; $current[$e.key]; true)
          }
        else
          .[$e.key] = $e.value
        end
      )
      | reduce ($current | to_entries[]) as $e (.;
          if (.[$e.key] == null) and (($e.value | length) > 0) then
            .[$e.key] = {
              commit: $commit,
              run_url: $run_url,
              shard: $shard,
              gaps: ($e.value | unique_by(.file) | sort_by(.file))
            }
          else . end
        )
    ) as $next_suites
  | {
      suites: $next_suites,
      overflow: (if $full_complete then false else (.overflow == true) end)
    }
' "$WORK_DIR/prev.json" >"$WORK_DIR/next.json" || die "failed to merge suite state"

total_gaps="$(jq '[.suites[] | .gaps | length] | add // 0' "$WORK_DIR/next.json")"
suite_count="$(jq '.suites | length' "$WORK_DIR/next.json")"
overflow_flag="$(jq -r 'if .overflow then "true" else "false" end' "$WORK_DIR/next.json")"

render_closed_body() {
  jq -rn \
    --arg marker "$MARKER" \
    --arg state_prefix "$STATE_PREFIX" \
    --arg state_suffix "$STATE_SUFFIX" \
    --arg shard "$shard" \
    --arg commit "$commit" \
    --arg run_url "$run_url" '
    "\($marker)\n\n"
    + "## Context\n\n"
    + "All tracked test-selection audit gaps have been verified clean "
    + "(latest clean shard `\($shard)` at `\($commit)`"
    + (if ($run_url | length) > 0 then ", \($run_url)" else "" end)
    + ").\n\n"
    + "## Proposed work\n\n"
    + "No remaining gaps to declare.\n\n"
    + "## Acceptance criteria\n\n"
    + "- [x] All tracked suites passed the test-selection audit with zero undeclared file reads.\n\n"
    + "## References\n\n"
    + "- Rule R8: `docs/ci-runner-routing.md#selection-rules`\n"
    + (if ($run_url | length) > 0 then "- Latest run: \($run_url)\n" else "" end)
    + "\n\($state_prefix){\"suites\":{},\"overflow\":false}\($state_suffix)\n"
  ' >"$WORK_DIR/closed-body.md"
}

if ((total_gaps == 0)) && [[ "$overflow_flag" == "false" ]]; then
  if ((DRY == 1)); then
    summary "No remaining selection gaps across tracked suites (dry-run: would close any open rollup)."
    exit 0
  fi
  if [[ "$state" != open ]]; then
    summary "No remaining selection gaps and no open rollup issue: nothing to do."
    exit 0
  fi
  render_closed_body || die "failed to render closed rollup body"
  jq -n --arg body "The test-selection audit reported no remaining gaps after shard \`$shard\`${run_url:+ in $run_url}: closing." '{body: $body}' |
    gh api -X POST "repos/$GITHUB_REPOSITORY/issues/$number/comments" --input - >/dev/null ||
    die "failed to comment on rollup #$number"
  jq -n --rawfile body "$WORK_DIR/closed-body.md" '{body: $body, state: "closed", state_reason: "completed"}' |
    gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/$number" --input - >/dev/null ||
    die "failed to close rollup #$number"
  summary "No remaining selection gaps: persisted empty state and closed rollup #$number as completed."
  exit 0
fi

if ((DRY == 0)) && [[ "$state" == closed && "$reason" == not_planned ]]; then
  summary "$total_gaps selection gap(s) across $suite_count suite(s), but rollup #$number was closed as not planned: left alone. Reopen it to resume tracking."
  exit 0
fi

render_body() {
  local display_max="$1" state_max="$2" force_overflow="$3"
  jq -r \
    --arg marker "$MARKER" \
    --arg state_prefix "$STATE_PREFIX" \
    --arg state_suffix "$STATE_SUFFIX" \
    --arg updated_shard "$shard" \
    --arg updated_commit "$commit" \
    --arg updated_run "$run_url" \
    --argjson display_max "$display_max" \
    --argjson state_max "$state_max" \
    --argjson force_overflow "$force_overflow" '
    def all_rows:
      [.suites | to_entries | sort_by(.key)[] | .key as $su | .value as $v | $v.gaps[]
        | {suite: $su, shard: $v.shard, commit: $v.commit, run_url: $v.run_url, file: .file, verdict: .verdict}];
    (all_rows) as $rows
    | ($rows | length) as $total
    | ($rows[:$display_max]) as $shown
    | ($total - ($shown | length)) as $display_omitted
    | ($rows[:$state_max]) as $stored_rows
    | ($total - ($stored_rows | length)) as $state_omitted
    | ((.overflow == true) or $force_overflow or ($state_omitted > 0)) as $persisted_overflow
    | (reduce $stored_rows[] as $r ({};
        .[$r.suite] = {
          commit: $r.commit,
          run_url: $r.run_url,
          shard: $r.shard,
          gaps: ((.[$r.suite].gaps // []) + [{file: $r.file, verdict: $r.verdict}])
        }
      )) as $persisted_suites
    | "\($marker)\n\n"
    + "## Context\n\n"
    + "The daily `Maintenance Audit Test Selection` workflow found undeclared suite file reads (selection gaps). "
    + "Tracked per suite so each scheduled shard updates only suites it actually traced and verified; "
    + "this issue closes automatically once every tracked suite reports zero gaps.\n\n"
    + "Latest update: shard `\($updated_shard)` at `\($updated_commit)`"
    + (if ($updated_run | length) > 0 then " (\($updated_run))" else "" end)
    + ": **\($total) gap(s)** across **\(.suites | length) suite(s)**.\n\n"
    + (if ($shown | length) > 0 then
        "| suite | file it read | selector on that file | last seen |\n| --- | --- | --- | --- |\n"
        + ([$shown[] |
            "| `\(.suite)` | `\(.file)` | \(.verdict) | `\(.shard)` (`\(.commit)`)"
            + (if ((.run_url // "") | length) > 0 then " [run](\(.run_url))" else "" end)
            + " |"
          ] | join("\n"))
      elif $total > 0 then
        "_Table rows omitted to stay under the issue body limit; tracked state remains persisted below and in workflow artifacts._"
      else
        "_No stored rows remain, but an earlier run overflowed the issue body limit; run a complete `0/1` audit with no budget skips to verify all suites clean and close this rollup._"
      end)
    + (if $display_omitted > 0 then "\n\n_+\($display_omitted) more gap(s) omitted from the table above to stay under the issue body limit._" else "" end)
    + (if $persisted_overflow then "\n\n_Note: gap tracking overflowed the body limit on a run; auto-close is paused until a complete `0/1` audit passes with zero budget skips._" else "" end)
    + "\n\n## Proposed work\n\n"
    + "Declare each genuine dependency in a `# test-scope:` header on the suite (rule R8 in `docs/ci-runner-routing.md#selection-rules`), "
    + "or fix the test if it mutated a tracked file during parallel runs.\n\n"
    + "## Acceptance criteria\n\n"
    + "- [ ] Every suite listed above passes the test-selection audit with zero undeclared file reads so this rollup closes automatically.\n\n"
    + "## References\n\n"
    + "- Rule R8: `docs/ci-runner-routing.md#selection-rules`\n"
    + (if ($updated_run | length) > 0 then "- Latest run: \($updated_run)\n" else "" end)
    + "\n\($state_prefix)\({suites: $persisted_suites, overflow: $persisted_overflow} | tojson)\($state_suffix)\n"
  ' "$WORK_DIR/next.json" >"$WORK_DIR/body.md"
}

body_size() {
  wc -c <"$WORK_DIR/body.md"
}

display_keep="$total_gaps"
state_keep="$total_gaps"
force_overflow="false"
render_body "$display_keep" "$state_keep" "$force_overflow" || die "failed to render rollup body"

while (($(body_size) > CAP && display_keep > 0)); do
  if ((display_keep > 200)); then
    display_keep=$((display_keep / 2))
  elif ((display_keep > 50)); then
    display_keep=$((display_keep - 25))
  else
    display_keep=$((display_keep - 1))
  fi
  render_body "$display_keep" "$state_keep" "$force_overflow" || die "failed to render truncated rollup body"
done

while (($(body_size) > CAP && state_keep > 0)); do
  force_overflow="true"
  if ((state_keep > 200)); then
    state_keep=$((state_keep / 2))
  elif ((state_keep > 50)); then
    state_keep=$((state_keep - 25))
  else
    state_keep=$((state_keep - 1))
  fi
  render_body 0 "$state_keep" "$force_overflow" || die "failed to render overflow rollup body"
done

if ((DRY == 1)); then
  cat "$WORK_DIR/body.md"
  exit 0
fi

if [[ -z "$number" ]]; then
  number="$(jq -n --rawfile body "$WORK_DIR/body.md" '{type: "Task", title: "Resolve test-selection audit gaps", labels: ["recurring"], body: $body}' |
    gh api -X POST "repos/$GITHUB_REPOSITORY/issues" --input - --jq .number)" ||
    die "failed to open selection-audit rollup issue"
  if [[ ! "$number" =~ ^[1-9][0-9]*$ ]] ||
    ! jq -n --argjson field_id "$WORK_STATUS_FIELD_ID" '{issue_field_values: [{field_id: $field_id, value: "needs-triage"}]}' |
    gh api -X POST "repos/$GITHUB_REPOSITORY/issues/$number/issue-field-values" \
      -H 'X-GitHub-Api-Version: 2026-03-10' --input - >/dev/null; then
    die "rollup '$number' was opened without Work status needs-triage"
  fi
  summary "Opened selection-audit rollup #$number ($total_gaps gap(s) across $suite_count suite(s))."
elif [[ "$state" == open ]]; then
  jq -n --rawfile body "$WORK_DIR/body.md" '{body: $body}' |
    gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/$number" --input - >/dev/null ||
    die "failed to update rollup #$number"
  jq -n '{labels: ["recurring"]}' |
    gh api -X POST "repos/$GITHUB_REPOSITORY/issues/$number/labels" --input - >/dev/null ||
    die "failed to label rollup #$number as recurring"
  summary "Updated selection-audit rollup #$number ($total_gaps gap(s) across $suite_count suite(s))."
else
  jq -n --rawfile body "$WORK_DIR/body.md" '{state: "open", body: $body}' |
    gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/$number" --input - >/dev/null ||
    die "failed to reopen rollup #$number"
  jq -n '{labels: ["recurring"]}' |
    gh api -X POST "repos/$GITHUB_REPOSITORY/issues/$number/labels" --input - >/dev/null ||
    die "failed to label rollup #$number as recurring"
  summary "Reopened selection-audit rollup #$number ($total_gaps gap(s) across $suite_count suite(s))."
fi
