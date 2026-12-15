#!/usr/bin/env bash
set -eo pipefail

: "${GITHUB_REF:?GITHUB_REF is required}"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
: "${RUNNER_TEMP:?RUNNER_TEMP is required}"
# shellcheck source=/dev/null
declare -F gh_read >/dev/null || . "$RUNNER_TEMP/gh-read.sh"
BASE_SHA="${BASE_SHA:-}"
BASE_CONFIG="${BASE_CONFIG:-}"
LANES_APP_ID="${LANES_APP_ID:-}"
AUTOMATION_LANES_ENABLED="${AUTOMATION_LANES_ENABLED:-}"
AUTOMATION_LANES_REPO_ENABLED="${AUTOMATION_LANES_REPO_ENABLED:-}"

pr=$(sed -nE 's#^(refs/heads/)?gh-readonly-queue/.+/pr-([0-9]+)-[0-9a-f]{40}$#\2#p' <<<"$GITHUB_REF")
if [[ -z "$pr" ]]; then
  echo "::error::cannot read a pull request number from the merge-group ref '$GITHUB_REF'."
  exit 1
fi
if [[ ! $BASE_SHA =~ ^[0-9a-f]{40}$ ]]; then
  echo "::error::the base commit '$BASE_SHA' is not a commit SHA."
  exit 1
fi
tracker=
if [[ ! -d "$BASE_CONFIG" ]]; then
  echo "::error::could not read docs/conventions/work-items.yaml at $BASE_SHA; re-run this run."
  exit 1
fi
if [[ -e "$BASE_CONFIG/docs/conventions/work-items.yaml" ]] && ! tracker=$(yq -o=json -I=0 '.tracker' "$BASE_CONFIG/docs/conventions/work-items.yaml"); then
  echo "::error::cannot read the human-gated role label from docs/conventions/work-items.yaml at $BASE_SHA"
  exit 1
fi
module=$BASE_CONFIG/.github/scripts/pr-merge/merge-holds.mjs
if [[ ! -s "$module" ]]; then
  echo "::error::cannot read merge-holds.mjs at $BASE_SHA; re-run this run."
  exit 1
fi
# shellcheck disable=SC2016 # JavaScript, not shell
label_holds() {
  TRACKER=$tracker node --input-type=module -e 'import { readFileSync } from "node:fs";
    import { pathToFileURL } from "node:url";
    const [mode, module, labels, number] = process.argv.slice(1);
    const { humanGatedLabel, labelHolds } = await import(pathToFileURL(module).href);
    const text = process.env.TRACKER ?? "";
    const tracker = text === "" ? null : JSON.parse(text);
    const out = mode === "label" ? humanGatedLabel(tracker) : labelHolds(JSON.parse(readFileSync(labels, "utf8")), tracker, Number(number));
    if (mode === "label" ? typeof out !== "string" || !out : !Array.isArray(out) || !out.every((reason) => typeof reason === "string" && reason)) {
      throw new Error("no verdict");
    }
    console.log(mode === "label" ? out : JSON.stringify(out));' "$@"
}
set +e
human_gated=$(label_holds label "$module")
rc=$?
set -e
if [[ "$rc" -ne 0 || -z "$human_gated" ]]; then
  echo "::error::cannot read the human-gated role label from docs/conventions/work-items.yaml at $BASE_SHA with its merge-holds.mjs; the error above names the setting or the module fault."
  exit 1
fi
# shellcheck disable=SC2016 # GraphQL variables, not shell
link=$(gh_read graphql -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){pullRequest(number:$n){labels(first:100){totalCount nodes{name}} author{__typename ... on Bot{databaseId}} body closingIssuesReferences(first:10){totalCount nodes{number repository{nameWithOwner} labels(first:100){totalCount nodes{name}}}}}}}' \
  -F o="${GITHUB_REPOSITORY%%/*}" -F r="${GITHUB_REPOSITORY#*/}" -F n="$pr") || {
  echo "::error::could not read the labels and issue link of #$pr; re-run this run."
  exit 1
}
jq -ec '.data.repository.pullRequest.labels | objects | select(.totalCount == (.nodes | length)) | [.nodes[].name]
  | if all(.[]; type == "string") then . else error("a label name is not a string") end' <<<"$link" >"$RUNNER_TEMP/queued-labels.json" || {
  echo "::error::the labels of #$pr could not all be read; a person merges it."
  exit 1
}
set +e
reasons=$(label_holds holds "$module" "$RUNNER_TEMP/queued-labels.json" "$pr")
rc=$?
set -e
if [[ "$rc" -ne 0 || -z "$reasons" ]] ||
  ! failing=$(jq -r 'if type == "array" then .[] else error("not a list") end' <<<"$reasons"); then
  echo "::error::merge-holds.mjs at $BASE_SHA could not judge the labels of #$pr; re-run this run."
  exit 1
fi
if [[ -n "$failing" ]]; then
  while IFS= read -r reason; do
    echo "::error::${reason//%/%25}"
  done <<<"$failing"
  exit 1
fi
echo "#$pr carries neither 'do-not-merge' nor '$human_gated'."
held=0
author=$(jq -er '.data.repository.pullRequest.author.__typename | strings' <<<"$link") || {
  echo "::error::the author of #$pr could not be read; re-run this run."
  exit 1
}
lanes=false
if [[ "$author" != User ]]; then
  lanes=$(jq -r --argjson id "$LANES_APP_ID" '.data.repository.pullRequest.author
    | if .__typename != "Bot" then false
      elif (.databaseId | type) == "number" then .databaseId == $id
      else error("no numeric databaseId") end' <<<"$link") || {
    echo "::error::the bot author id of #$pr could not be read; re-run this run."
    exit 1
  }
fi
if [[ "$AUTOMATION_LANES_ENABLED" != true || "$AUTOMATION_LANES_REPO_ENABLED" != true ]]; then
  if [[ "$lanes" == true ]]; then
    echo "::error::#$pr: the lanes kill switch is on (AUTOMATION_LANES_ENABLED=${AUTOMATION_LANES_ENABLED:-unset}, AUTOMATION_LANES_REPO_ENABLED=${AUTOMATION_LANES_REPO_ENABLED:-unset}); refusing merge group."
    exit 1
  fi
  comments=$(gh_read "repos/$GITHUB_REPOSITORY/issues/$pr/comments?per_page=100" --paginate --jq '.[] | @json') || {
    echo "::error::#$pr: the lanes kill switch is on and PR comments could not be read; refusing merge group."
    exit 1
  }
  # shellcheck disable=SC2016 # JavaScript, not shell
  if ! sw=$(jq -s --argjson n "$pr" --arg t "$author" '{number: $n, user: {type: $t}, comments: .}' <<<"$comments" |
    LANES_APP_ID="$LANES_APP_ID" AUTOMATION_LANES_ENABLED="$AUTOMATION_LANES_ENABLED" AUTOMATION_LANES_REPO_ENABLED="$AUTOMATION_LANES_REPO_ENABLED" \
      node --input-type=module -e 'import { readFileSync } from "node:fs";
      import { pathToFileURL } from "node:url";
      const { fromRest, switchHold } = await import(pathToFileURL(process.argv[2]).href);
      const data = JSON.parse(readFileSync(0, "utf8"));
      const reason = switchHold(data, {
        appId: process.env.LANES_APP_ID,
        enabled: process.env.AUTOMATION_LANES_ENABLED,
        repoEnabled: process.env.AUTOMATION_LANES_REPO_ENABLED,
        items: data.comments.map(fromRest),
      });
      if (reason) console.log(reason);' switch "$module"); then
    echo "::error::#$pr: merge-holds.mjs switchHold could not evaluate kill switch; refusing merge group."
    exit 1
  fi
  if [[ -n "$sw" ]]; then
    echo "::error::${sw//%/%25}"
    exit 1
  fi
fi
if [[ "$author" == User ]]; then
  echo "#$pr is a person's pull request, which the trust hold does not read."
  exit 0
fi
closing=$(jq -ec '.data.repository.pullRequest.closingIssuesReferences | objects | select(.totalCount == (.nodes | length))' <<<"$link") || {
  echo "::error::the closing issues of #$pr could not all be read; a person merges it."
  exit 1
}
issues=$(jq -r --arg repo "$GITHUB_REPOSITORY" '.nodes[]
  | select((.repository.nameWithOwner | ascii_downcase) == ($repo | ascii_downcase))
  | "\(.number) \(if .labels.totalCount == (.labels.nodes | length) then [.labels.nodes[].name] | tojson else "null" end)"' <<<"$closing")
total=$(jq -r .totalCount <<<"$closing")
if [[ "$total" == 0 ]]; then
  jq -r '.data.repository.pullRequest.body // ""' <<<"$link" >"$RUNNER_TEMP/queued-body.txt"
  # shellcheck disable=SC2016 # JavaScript, not shell
  refs=$(node --input-type=module -e 'import { readFileSync } from "node:fs";
    import { pathToFileURL } from "node:url";
    const { refsIssue } = await import(pathToFileURL(process.argv[2]).href);
    console.log(refsIssue(readFileSync(process.argv[1], "utf8")) ?? "");' \
    "$RUNNER_TEMP/queued-body.txt" "$BASE_CONFIG/.github/scripts/pr-merge/merge-holds.mjs") || {
    echo "::error::the Refs line of #$pr could not be read with merge-holds.mjs at $BASE_SHA; re-run this run."
    exit 1
  }
  if [[ -n "$refs" ]]; then
    names=$(gh_read "repos/$GITHUB_REPOSITORY/issues/$refs/labels?per_page=100" --paginate --jq '.[].name') || {
      echo "::error::could not read the labels of issue #$refs, which #$pr names; re-run this run."
      exit 1
    }
    issues="$refs $(jq -Rsc 'split("\n") | map(select(length > 0))' <<<"$names")"
  fi
fi
baseline=false
baseline_file=$(yq '.merge."baseline-file" // ""' "$BASE_CONFIG/docs/conventions/pr-pipeline.yaml" 2>/dev/null) || baseline_file=
if [[ -n "$baseline_file" && "$lanes" == true ]] && { [[ "$total" -gt 1 || -z "$issues" ]]; } &&
  pull_rest=$(gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr") &&
  gh_read "repos/$GITHUB_REPOSITORY/pulls/$pr/files?per_page=100" --paginate --jq '.[] | [.filename, .previous_filename] | @json' >"$RUNNER_TEMP/queued-files.jsonl" &&
  [[ "$(grep -c . "$RUNNER_TEMP/queued-files.jsonl")" == "$(jq -r '.changed_files' <<<"$pull_rest")" ]]; then
  jq -c '.user' <<<"$pull_rest" >"$RUNNER_TEMP/queued-user.json"
  baseline=$(baseline_only "$RUNNER_TEMP/queued-user.json" "$RUNNER_TEMP/queued-files.jsonl" "$baseline_file") || baseline=false
fi
if [[ "$baseline" == true ]]; then
  echo "#$pr is the lanes App's and changes only $baseline_file (merge.baseline-file), which needs no issue link."
fi
if [[ "$lanes" == true && "$baseline" != true ]] && { [[ "$total" -gt 1 || -z "$issues" ]]; }; then
  why="its Refs: lines name no single issue"
  [[ "$total" -eq 0 ]] || why="it closes $total issue(s), none or more than one here"
  echo "::error::#$pr is the lanes App's and does not link exactly one issue in this repository, as pr-merge's lane takes it: $why; a person merges it."
  exit 1
fi
if [[ -z "$issues" ]]; then
  echo "#$pr links no issue in this repository for the trust hold to read."
  exit 0
fi
if ! list=$(trusted_list) || ! humans=$(jq -ec '[.actors[] | select(.kind == "human" and (.id | type) == "number") | .id]' "$list"); then
  echo "::error::could not read trusted-actors.json from the standards checkout; re-run this run."
  exit 1
fi
bot_hold=$(yq -o=json -I=0 . "$BASE_CONFIG/docs/conventions/pr-pipeline.yaml" 2>/dev/null |
  node "$BASE_CONFIG/.github/scripts/pr-merge/merge-holds.mjs" switches /dev/stdin 2>/dev/null |
  jq -r '."merge.untrusted-removal-bot-hold"' 2>/dev/null) || bot_hold=true
[[ "$bot_hold" == false ]] || bot_hold=true
bot_why=
[[ "$bot_hold" != true ]] || bot_why=" or through an App"
while read -r number names; do
  if [[ "$names" == null ]]; then
    held=1
    echo "::error::the labels of issue #$number, which #$pr links, could not all be read (issue-labels-unreadable); a person merges it."
    continue
  fi
  rc=0
  jq -e 'any(.[]; ascii_downcase | contains("untrusted"))' <<<"$names" >/dev/null || rc=$?
  if [[ "$rc" -gt 1 ]]; then
    held=1
    echo "::error::the labels of issue #$number, which #$pr links, could not be matched (jq exit $rc); a person merges it."
    continue
  fi
  if [[ "$rc" -eq 0 ]]; then
    held=1
    echo "::error::issue #$number, which #$pr links, carries a label naming untrusted work (untrusted-provenance); the merge queue removes #$pr. A person on the trusted-actor list removing the label lifts it; re-queue to merge."
    continue
  fi
  events=$(gh_read "repos/$GITHUB_REPOSITORY/issues/$number/timeline?per_page=100" --paginate --jq '.[] | select(.event == "unlabeled") | @json') || {
    echo "::error::could not read the timeline of issue #$number, which #$pr links; re-run this run."
    exit 1
  }
  rc=0
  jq -se --argjson humans "$humans" --argjson bots "$bot_hold" 'any(.[]; (.label.name // "" | ascii_downcase | contains("untrusted"))
    and (if .actor.type == null then true elif .actor.type != "User" then $bots
      else (.actor.id as $id | any($humans[]; . == $id) | not) or (.performed_via_github_app != null and $bots) end))' <<<"$events" >/dev/null || rc=$?
  if [[ "$rc" -gt 1 ]]; then
    held=1
    echo "::error::the label removals on issue #$number, which #$pr links, could not be matched (jq exit $rc); a person merges it."
  elif [[ "$rc" -eq 0 ]]; then
    held=1
    echo "::error::a label naming untrusted work was removed from issue #$number, which #$pr links, by someone not on the trusted-actor list${bot_why} (untrusted-provenance-removed-by-non-human). No label change on that issue lifts it; a new issue a person files, and a new pull request linking it, does."
  elif [[ "$bot_hold" != true ]] && jq -se 'any(.[]; (.label.name // "" | ascii_downcase | contains("untrusted"))
    and (.actor.type != "User" or .performed_via_github_app != null))' <<<"$events" >/dev/null 2>&1; then
    echo "#$pr: bot removal holds are off (merge.untrusted-removal-bot-hold), so a bot or App removing a label naming untrusted work from issue #$number holds nothing."
  fi
done <<<"$issues"
[[ "$held" -eq 0 ]] || exit 1
echo "#$pr: its linked issue carries no label naming untrusted work, and no removal of one holds it."
