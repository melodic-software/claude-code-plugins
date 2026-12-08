#!/usr/bin/env bash
# GENERATED from lib/gh-reads-checks.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
set -uo pipefail

here=${BASH_SOURCE[0]%/*}
[[ $here == "${BASH_SOURCE[0]}" ]] && here=.
# shellcheck source=gh.sh
source "$here/gh.sh"

usage() {
  cat >&2 <<'EOF'
usage: gh-reads-checks.sh commit-checks OWNER/REPO SHA (the full 40-character SHA)
  One JSON line per check on the commit: {kind, name, workflow, event, app, id, bucket}.
  Every page is read through lib/gh.sh; stdout is printed only when all of them were.
  Exit: 0 ok; 1 read, parse or page-cap failure; 2 usage; 75 rate-limit cool-down.
EOF
  exit 2
}

all_pages() {
  local rc
  gh api --paginate "$1"
  rc=$?
  ((rc == 0 || rc == 75)) || rc=1
  return "$rc"
}

# REST answers as rule rows. Check runs carry no workflow or event; the commit's workflow runs give both by
# check-suite id: https://docs.github.com/en/rest/actions/workflow-runs
# shellcheck disable=SC2016 # a jq program
rows_prog='
  def s: if . == null then "" else tostring | gsub("[\u0000-\u001f\u007f]"; " ") end;
  ([.[].workflow_runs[]? | {key: (.check_suite_id | s), value: {workflow: (.name | s), event: (.event | s)}}]
    | from_entries) as $wf
  | [(.[].check_runs[]? | ($wf[.check_suite.id | s] // {workflow: "", event: ""}) as $w
      | {kind: "run", name: (.name | s), workflow: $w.workflow, event: $w.event, app: (.app.slug | s), id: (.id | s),
         status: (.status | s), conclusion: (.conclusion | s), state: "", started_at: (.started_at | s),
         completed_at: (.completed_at | s), created_at: ""}),
     (.[].statuses[]? | {kind: "status", name: (.context | s), workflow: "", event: "", app: "", id: (.id | s),
         status: "", conclusion: "", state: (.state | s), started_at: "", completed_at: "",
         created_at: (.created_at | s)})]'

commit_checks() {
  local runs checks statuses rows winners
  runs=$(all_pages "repos/$1/actions/runs?head_sha=$2&per_page=100") || return
  checks=$(all_pages "repos/$1/commits/$2/check-runs?per_page=100") || return
  statuses=$(all_pages "repos/$1/commits/$2/status?per_page=100") || return
  if rows=$(printf '%s\n%s\n%s\n' "$runs" "$checks" "$statuses" | jq -s -c "$rows_prog") &&
    winners=$(jq -c -f "$here/check-rollup.jq" <<<"$rows") &&
    printf '%s\n%s\n' "$rows" "$winners" | jq -s -c '.[0] as $r
      | [.[1][] | $r[.i] + {bucket} | {kind, name, workflow, event, app, id, bucket}]
      | sort_by(.kind, .name, .workflow, .event, .app)[]'; then
    return 0
  fi
  printf 'gh-reads-checks: commit-checks %s %s: the answers did not parse as check runs and statuses\n' "$1" "$2" >&2
  return 1
}

case ${1:-} in
  commit-checks)
    [[ $# == 3 && $2 =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ && $3 =~ ^[0-9a-fA-F]{40}$ ]] || usage
    out=$(commit_checks "$2" "$(printf '%s' "$3" | tr 'A-F' 'a-f')") || exit
    ;;
  *) usage ;;
esac
[[ -z $out ]] || printf '%s\n' "$out"
