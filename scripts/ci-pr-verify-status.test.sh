#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml .github/scripts/pr-verify/fixtures/status-api.json .github/scripts/pr-verify/fixtures/pr-files-baseline.json .github/scripts/pr-dispatch-feedback/rerun-ci-status.sh .github/scripts/pr-merge/merge-holds.mjs
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=lib/ci-step.sh
. "$ROOT/scripts/lib/ci-step.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

GATE_NAME='Fail a lanes App pull request on kill switch, hold path, verifier or veto'
NAME='Report the verify gate as the pr-verify status on the group commit'
step="$(ci_step::read "$WORKFLOW" "$NAME" "$TMP_ROOT/body.sh")" || ci_step::abort "$WORKFLOW" "$NAME"
gate="$(ci_step::read "$WORKFLOW" "$GATE_NAME" "$TMP_ROOT/gate.sh")" || ci_step::abort "$WORKFLOW" "$GATE_NAME"

# shellcheck disable=SC2016 # workflow literals to match, not shell expansions
for line in "if: \${{ !cancelled() && github.event_name == 'merge_group' }}" \
  'GROUP_SHA: ${{ github.sha }}' \
  'GATE: ${{ steps.lanes_hold.outcome }}'; do
  if [[ "$step" == *"$line"* ]]; then ok "step carries '$line'"; else fail "step lost '$line'"; fi
done
if [[ "$step" != *continue-on-error* ]]; then ok "a failed group post fails CI Status"; else fail "the group step continues on error"; fi
if [[ "$gate" == *"        id: lanes_hold"* ]]; then ok "the verify gate step carries the id the report reads"; else fail "the verify gate step lost id lanes_hold"; fi
report_count="$(grep -cE '^      - name: Report the verify gate as the pr-verify status on the group commit$' "$WORKFLOW")"
if [[ "$report_count" == 1 ]]; then ok "one report step"; else fail "expected one report step, found $report_count"; fi
order="$(grep -nE "^  ci-status:$|^      - name: ($GATE_NAME|$NAME|Check each skipped lane against scope)$" "$WORKFLOW" | cut -d: -f1 | paste -sd' ')"
read -r job_line gate_line step_line next_line <<<"$order"
if [[ -n "${next_line:-}" && "$job_line" -lt "$gate_line" && "$gate_line" -lt "$step_line" && "$step_line" -lt "$next_line" ]]; then
  ok "step sits in ci-status right after the verify gate"
else
  fail "step is not inside ci-status after the verify gate (lines: $order)"
fi
job="$(awk '/^  ci-status:$/ { on = 1; next } on && /^  [a-z]/ { exit } on' "$WORKFLOW")"
if grep -qxF '      statuses: write' <<<"$job"; then ok "ci-status holds statuses: write"; else fail "ci-status lacks statuses: write"; fi

BIN="$TMP_ROOT/bin"
mkdir -p "$BIN"
cat >"$BIN/gh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
n=$(wc -l <"$GH_LOG")
[ "$n" -gt "${GH_FAILS:-0}" ] || exit 1
case $* in
  "api repos/"*"/commits/"*"/status?"*) [ "${GH_STATUS-}" != fail ] && printf '%s\n' "${GH_STATUS-}" ;;
esac
SH
cat >"$BIN/sleep" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$1" >>"$SLEEP_LOG"
SH
chmod +x "$BIN/gh" "$BIN/sleep"
: >"$TMP_ROOT/gh-read.sh"

SHA=0123456789abcdef0123456789abcdef01234567
run() {
  : >"$TMP_ROOT/gh.log"
  : >"$TMP_ROOT/sleep.log"
  LAST_OUTPUT="$(env -i PATH="$BIN:$PATH" HOME="$TMP_ROOT" RUNNER_TEMP="$TMP_ROOT" GH_LOG="$TMP_ROOT/gh.log" SLEEP_LOG="$TMP_ROOT/sleep.log" \
    GITHUB_REPOSITORY=o/r GITHUB_SERVER_URL=https://github.com GITHUB_RUN_ID=9 GH_TOKEN=t GH_FAILS="${GH_FAILS:-0}" \
    GROUP_SHA="${GROUP_SHA-$SHA}" GATE="$1" bash --noprofile --norc -e "$TMP_ROOT/body.sh" 2>&1)"
  LAST_STATUS=$?
}
post() { printf 'api -X POST repos/o/r/statuses/%s -f state=%s -f context=pr-verify -f description=%s -f target_url=https://github.com/o/r/actions/runs/9' "$SHA" "$1" "$2"; }

run success
if [[ $LAST_STATUS -eq 0 && "$(cat "$TMP_ROOT/gh.log")" == "$(post success 'ci-status verify gate passed for the queued pull request')" ]]; then
  ok "a passing verify gate posts pr-verify success on the group commit"
else
  fail "a passing gate: status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")'"
fi
for outcome in failure skipped cancelled ''; do
  run "$outcome"
  want="$(post failure "ci-status verify gate held the queued pull request (step ${outcome:-unknown})")"
  if [[ $LAST_STATUS -eq 0 && "$(cat "$TMP_ROOT/gh.log")" == "$want" ]]; then
    ok "a verify gate outcome of '${outcome:-empty}' posts pr-verify failure"
  else
    fail "gate outcome '$outcome': status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")'"
  fi
done
GH_FAILS=2 run success
if [[ $LAST_STATUS -eq 0 && "$(wc -l <"$TMP_ROOT/gh.log")" -eq 3 && "$(paste -sd' ' "$TMP_ROOT/sleep.log")" == "5 10" ]]; then
  ok "a failed post is retried twice, 5s then 10s apart"
else
  fail "retry: status $LAST_STATUS, $(wc -l <"$TMP_ROOT/gh.log") calls, sleeps '$(paste -sd' ' "$TMP_ROOT/sleep.log")'"
fi
GH_FAILS=3 run success
if [[ $LAST_STATUS -ne 0 && "$(wc -l <"$TMP_ROOT/gh.log")" -eq 3 && "$LAST_OUTPUT" == *"::error::could not post pr-verify success on the merge-group commit $SHA; re-run this run."* ]]; then
  ok "three failed posts fail the step"
else
  fail "three failures: status $LAST_STATUS, output '$LAST_OUTPUT'"
fi
for bad_sha in '' main "${SHA}0" 'x; rm -rf /'; do
  GROUP_SHA="$bad_sha" run success
  if [[ $LAST_STATUS -ne 0 && ! -s "$TMP_ROOT/gh.log" && "$LAST_OUTPUT" == *"is not a commit SHA; no pr-verify status posted."* ]]; then
    ok "a group commit of '$bad_sha' posts nothing"
  else
    fail "group commit '$bad_sha': status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")'"
  fi
done

HEAD_NAME='Report an author pr-verify does not judge as the pr-verify status on the head'
HEAD_DIR="$TMP_ROOT/head"
mkdir -p "$HEAD_DIR"
head_step="$(ci_step::read "$WORKFLOW" "$HEAD_NAME" "$HEAD_DIR/body.sh")" || ci_step::abort "$WORKFLOW" "$HEAD_NAME"
# shellcheck disable=SC2016 # workflow literals to match, not shell expansions
for line in "if: \${{ !cancelled() && github.event_name == 'pull_request' && github.event.pull_request.head.repo.full_name == github.repository }}" \
  'HEAD_SHA: ${{ github.event.pull_request.head.sha }}' \
  'AUTHOR_ID: ${{ github.event.pull_request.user.id }}' \
  "BASE_CONFIG: \${{ steps.base_config.outcome == 'success' && format('{0}/base-config', github.workspace) || '' }}" \
  'STANDARDS_DIR: ${{ steps.standards.outputs.path }}'; do
  if [[ "$head_step" == *"$line"* ]]; then ok "the head step carries '$line'"; else fail "the head step lost '$line'"; fi
done
if [[ "$head_step" != *continue-on-error* ]]; then ok "a failed head post fails CI Status"; else fail "the head step continues on error"; fi
order="$(grep -nE "^      - name: ($GATE_NAME|$HEAD_NAME|$NAME)$" "$WORKFLOW" | cut -d: -f1 | paste -sd' ')"
read -r gate_line head_line group_line <<<"$order"
if [[ -n "${group_line:-}" && "$gate_line" -lt "$head_line" && "$head_line" -lt "$group_line" ]]; then
  ok "the head step sits between the verify gate and the group report"
else
  fail "the head step is out of place (lines: $order)"
fi

# shellcheck source=lib/ci-gh-read.sh
. "$ROOT/scripts/lib/ci-gh-read.sh"
ci_gh_read::install "$WORKFLOW" "$HEAD_DIR" || fail "the ci-status gh_read helper step is missing or fails"
CONFIG="$HEAD_DIR/base-config"
mkdir -p "$CONFIG/docs/conventions" "$CONFIG/.github/scripts/pr-merge"
cp "$ROOT/.github/scripts/pr-merge/merge-holds.mjs" "$CONFIG/.github/scripts/pr-merge/"
STANDARDS="$ROOT/.github/scripts/lib/fixtures/standards"
run_head() {
  : >"$TMP_ROOT/gh.log"
  : >"$TMP_ROOT/sleep.log"
  : >"$HEAD_DIR/output"
  LAST_OUTPUT="$(env -i PATH="$BIN:$PATH" HOME="$HOME" RUNNER_TEMP="$HEAD_DIR" GH_LOG="$TMP_ROOT/gh.log" SLEEP_LOG="$TMP_ROOT/sleep.log" GITHUB_OUTPUT="$HEAD_DIR/output" \
    GITHUB_REPOSITORY=o/r GITHUB_SERVER_URL=https://github.com GITHUB_RUN_ID=9 GH_TOKEN=t GH_FAILS="${GH_FAILS:-0}" LANES_APP_ID=337595936 \
    HEAD_SHA="${HEAD_SHA-$SHA}" AUTHOR_ID="$1" AUTHOR_TYPE="$2" AUTHOR_LOGIN="$3" BASE_CONFIG="${BASE_CONFIG-$CONFIG}" STANDARDS_DIR="${STANDARDS_DIR-$STANDARDS}" \
    bash --noprofile --norc -e "$HEAD_DIR/body.sh" 2>&1)"
  LAST_STATUS=$?
}
for authors in lane any lane-or-owner; do
  printf 'merge:\n  agent-identity: melodic-automation-lanes[bot]\n  verify-authors: %s\n' "$authors" >"$CONFIG/docs/conventions/pr-pipeline.yaml"
  case $authors in
    lane) unjudged='dependabot[bot] renovate[bot] other[bot] someone kyle-sexton melodic-standards-sync[bot] claude[bot]' ;;
    lane-or-owner) unjudged='dependabot[bot] renovate[bot] other[bot] someone' ;;
    *) unjudged='dependabot[bot] renovate[bot]' ;;
  esac
  for author in '49699333 Bot dependabot[bot]' '12345 Bot renovate[bot]' '999 Bot other[bot]' '12345 User someone' \
    '153232337 User kyle-sexton' '337595936 Bot melodic-automation-lanes[bot]' '300666570 Bot melodic-standards-sync[bot]' '209825114 Bot claude[bot]'; do
    read -r id type login <<<"$author"
    run_head "$id" "$type" "$login"
    judged=true
    [[ " $unjudged " != *" $login "* ]] || judged=false
    if [[ "$(cat "$HEAD_DIR/output")" == "judged=$judged" ]]; then
      ok "$authors: $login -> the head step writes judged=$judged"
    else
      fail "$authors: $login: output '$(cat "$HEAD_DIR/output")', want judged=$judged"
    fi
    if [[ " $unjudged " == *" $login "* ]]; then
      if [[ $LAST_STATUS -eq 0 && "$(cat "$TMP_ROOT/gh.log")" == "$(post success "author not judged (merge.verify-authors: $authors)")" ]]; then
        ok "$authors: $login, an author pr-verify does not judge, gets pr-verify success on the head"
      else
        fail "$authors: $login: status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")', output '$LAST_OUTPUT'"
      fi
    elif [[ $LAST_STATUS -eq 0 && ! -s "$TMP_ROOT/gh.log" && "$LAST_OUTPUT" == *"pr-verify posts its pr-verify status."* ]]; then
      ok "$authors: $login, an author pr-verify judges, gets no status from ci-status"
    else
      fail "$authors: $login: status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")', output '$LAST_OUTPUT'"
    fi
  done
done
for why in BASE_CONFIG STANDARDS_DIR; do
  declare "$why="
  export "${why?}"
  run_head 49699333 Bot 'dependabot[bot]'
  unset "$why"
  if [[ $LAST_STATUS -ne 0 && ! -s "$TMP_ROOT/gh.log" && ! -s "$HEAD_DIR/output" && "$LAST_OUTPUT" == *"could not be read from merge.verify-authors"* ]]; then
    ok "with no $why the head step posts nothing and fails"
  else
    fail "no $why: status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")'"
  fi
done
for payload in '' 'x' '0'; do
  run_head "$payload" Bot 'dependabot[bot]'
  if [[ $LAST_STATUS -ne 0 && ! -s "$TMP_ROOT/gh.log" && ! -s "$HEAD_DIR/output" ]]; then ok "a payload author id of '$payload' posts nothing"; else fail "author id '$payload' posted"; fi
done
HEAD_SHA=main run_head 49699333 Bot 'dependabot[bot]'
if [[ $LAST_STATUS -ne 0 && ! -s "$TMP_ROOT/gh.log" && ! -s "$HEAD_DIR/output" ]]; then ok "a head that is not a SHA posts nothing"; else fail "a bad head posted"; fi
GH_FAILS=3 run_head 49699333 Bot 'dependabot[bot]'
if [[ $LAST_STATUS -ne 0 && "$(wc -l <"$TMP_ROOT/gh.log")" -eq 3 && "$(paste -sd' ' "$TMP_ROOT/sleep.log")" == "5 10" &&
"$LAST_OUTPUT" == *"::error::could not post pr-verify success on $SHA; re-run this run."* && "$(cat "$HEAD_DIR/output")" == judged=false ]]; then
  ok "the head step retries a failed post twice, then fails, with the author already decided as judged=false"
else
  fail "head retry: status $LAST_STATUS, $(wc -l <"$TMP_ROOT/gh.log") calls, output '$LAST_OUTPUT'"
fi

merge_holds() {
  # shellcheck disable=SC2016 # JavaScript, not shell
  node --input-type=module -e 'const value = (await import(process.argv[2]))[process.argv[3]];
    console.log(typeof value === "function" ? value(...process.argv.slice(4)) : [value].flat().join(" "));' merge-holds "$ROOT/.github/scripts/pr-merge/merge-holds.mjs" "$@"
}
VERIFY_NAME="$(merge_holds VERIFY_HOLD_STEP)"
VERIFY_DIR="$TMP_ROOT/verify"
mkdir -p "$VERIFY_DIR"
verify_step="$(ci_step::read "$WORKFLOW" "$VERIFY_NAME" "$VERIFY_DIR/body.sh")" || ci_step::abort "$WORKFLOW" "$VERIFY_NAME"
# shellcheck disable=SC2016 # workflow literals to match, not shell expansions
for line in "github.event_name == 'pull_request'" \
  "(github.event.pull_request.draft == false || steps.draft_rerun.outputs.ready == 'true')" \
  'github.event.pull_request.head.repo.full_name == github.repository' \
  'github.event.pull_request.base.ref == github.event.repository.default_branch' \
  'JUDGED: ${{ steps.verify_author.outputs.judged }}' \
  'HEAD_SHA: ${{ github.event.pull_request.head.sha }}' \
  'PR_NUMBER: ${{ github.event.pull_request.number }}'; do
  if [[ "$verify_step" == *"$line"* ]]; then ok "the verify step carries '$line'"; else fail "the verify step lost '$line'"; fi
done
if [[ "$verify_step" != *continue-on-error* ]]; then ok "a held head fails CI Status"; else fail "the verify step continues on error"; fi
if [[ "$head_step" == *"        id: verify_author"* ]]; then ok "the head step carries the id the verify step reads"; else fail "the head step lost id verify_author"; fi
if grep -qxF "  gate_step='$VERIFY_NAME'" "$ROOT/.github/scripts/pr-dispatch-feedback/rerun-ci-status.sh"; then
  ok "rerun-ci-status.sh reads the verify step by its name"
else
  fail "rerun-ci-status.sh names no '$VERIFY_NAME' step"
fi
lanes_line="$(grep -nxF '      - name: Require both review lanes on this head' "$WORKFLOW" | cut -d: -f1)"
verify_line="$(grep -nxF "      - name: $VERIFY_NAME" "$WORKFLOW" | cut -d: -f1)"
next_step="$(awk -v from="${verify_line:-0}" 'NR > from && /^      - name: / { print; exit }' "$WORKFLOW")"
if [[ "$lanes_line" =~ ^[0-9]+$ && "$verify_line" =~ ^[0-9]+$ && "$lanes_line" -lt "$verify_line" && "$next_step" == "      - name: Log the API budget at the end" ]]; then
  ok "the verify step sits after the review lanes, right before the job's budget log"
else
  fail "the verify step is out of place (review lanes: $lanes_line, verify: $verify_line, next: '$next_step')"
fi

ci_gh_read::install "$WORKFLOW" "$VERIFY_DIR" || fail "the ci-status gh_read helper step is missing or fails"
FILES_FIX="$ROOT/.github/scripts/pr-verify/fixtures/pr-files-baseline.json"
STATUS_FIX="$ROOT/.github/scripts/pr-verify/fixtures/status-api.json"
VCONFIG="$VERIFY_DIR/base-config"
mkdir -p "$VCONFIG/docs/conventions" "$VCONFIG/.github/scripts/pr-merge"
cp "$ROOT/.github/scripts/pr-merge/merge-holds.mjs" "$VCONFIG/.github/scripts/pr-merge/"
printf 'merge:\n  baseline-file: %s\n' "$(jq -r '.files[0].filename' "$FILES_FIX")" >"$VCONFIG/docs/conventions/pr-pipeline.yaml"
LANES_USER="$(jq -c .user "$FILES_FIX")"
PERSON="$(jq -c '.reviews[0].user' "$STATUS_FIX")"
verify_files() {
  jq -c --arg shape "$1" '.files | (.[0] | .filename = "docs/upstream/README.md") as $other
    | {baseline: ., other: [$other], both: (. + [$other])}[$shape]' "$FILES_FIX" >"$VERIFY_DIR/pr-files.json"
}
status() {
  jq -c --arg s "$1" --argjson extra "${2:-0}" --arg pr "${3:-41}" '.combined_status
    | (if $s == "" then . else .statuses += [.statuses[0] + {context: "pr-verify", state: $s, description: "#\($pr): pr-verify \(if $s == "success" then "PASS" else "FAIL" end) on this head"}] | .total_count += 1 end)
    | .total_count += $extra' "$STATUS_FIX"
}
run_verify() {
  : >"$TMP_ROOT/gh.log"
  : >"$TMP_ROOT/sleep.log"
  LAST_OUTPUT="$(env -i PATH="$BIN:$PATH" HOME="$HOME" RUNNER_TEMP="$VERIFY_DIR" GH_LOG="$TMP_ROOT/gh.log" SLEEP_LOG="$TMP_ROOT/sleep.log" \
    GITHUB_REPOSITORY=o/r GH_TOKEN=t LANES_APP_ID=337595936 HEAD_SHA="$SHA" PR_NUMBER=41 JUDGED="$1" \
    AUTHOR="${AUTHOR:-$PERSON}" CHANGED_FILES="${CHANGED_FILES:-2}" BASE_CONFIG="${VERIFY_CONFIG:-$VCONFIG}" GH_STATUS="${GH_STATUS-}" \
    bash --noprofile --norc -e "$VERIFY_DIR/body.sh" 2>&1)"
  LAST_STATUS=$?
  LAST_ERRORS="$(grep '^::error::' <<<"$LAST_OUTPUT")"
}
READ="api repos/o/r/commits/$SHA/status?per_page=100"
verify_files both
for judged in false ''; do
  GH_STATUS="$(status '')" run_verify "$judged"
  if [[ $LAST_STATUS -eq 0 && ! -s "$TMP_ROOT/gh.log" ]]; then
    ok "JUDGED='$judged' passes with no read"
  else
    fail "JUDGED='$judged': status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")'"
  fi
done
verify_files baseline
AUTHOR="$LANES_USER" CHANGED_FILES=1 GH_STATUS="$(status '')" run_verify true
if [[ $LAST_STATUS -eq 0 && ! -s "$TMP_ROOT/gh.log" && "$LAST_OUTPUT" == *"(merge.baseline-file)"* ]]; then
  ok "the lanes App's baseline-only change passes with no read"
else
  fail "baseline-only: status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")', output '$LAST_OUTPUT'"
fi
MISSING_LINE="::error::$(merge_holds verifyMissingLine 41 "$SHA")"
held_alone() {
  verify_files "$1"
  AUTHOR="$2" CHANGED_FILES=1 GH_STATUS="$(status '')" run_verify true
  if [[ $LAST_STATUS -eq 1 && "$(cat "$TMP_ROOT/gh.log")" == "$READ" && "$LAST_ERRORS" == "$MISSING_LINE" ]]; then
    ok "$3 is held after one read of the head's status"
  else
    fail "$3: status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")', errors '$LAST_ERRORS'"
  fi
}
held_alone baseline "$PERSON" "a person's change to the baseline file alone"
held_alone other "$LANES_USER" "the lanes App's change to another file alone"
verify_files both
AUTHOR="$LANES_USER" CHANGED_FILES=2 GH_STATUS="$(status success)" run_verify true
if [[ $LAST_STATUS -eq 0 && "$(cat "$TMP_ROOT/gh.log")" == "$READ" ]]; then
  ok "a change of more than one file skips the baseline test and reads the status once"
else
  fail "baseline plus a file: status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")'"
fi
GH_STATUS="$(status success)" run_verify true
if [[ $LAST_STATUS -eq 0 && "$(cat "$TMP_ROOT/gh.log")" == "$READ" && -z "$LAST_ERRORS" && "$LAST_OUTPUT" == *"is success for #41."* ]]; then
  ok "a pr-verify success for this pull request passes after one read of the head's status"
else
  fail "success: status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")', errors '$LAST_ERRORS'"
fi
GH_STATUS="$(status '')" run_verify true
if [[ $LAST_STATUS -eq 1 && "$LAST_ERRORS" == "$MISSING_LINE" ]]; then
  ok "no pr-verify status fails with merge-holds.mjs's verifyMissingLine alone"
else
  fail "no status: status $LAST_STATUS, errors '$LAST_ERRORS'"
fi
GH_STATUS="$(status success 0 7)" run_verify true
if [[ $LAST_STATUS -eq 1 && "$LAST_ERRORS" == "$MISSING_LINE" ]]; then
  ok "a pr-verify success another pull request at this commit earned holds this one as having no verdict"
else
  fail "another pull request's success: status $LAST_STATUS, errors '$LAST_ERRORS'"
fi
for state in $(merge_holds VERIFY_STATES); do
  GH_STATUS="$(status "$state")" run_verify true
  if [[ $LAST_STATUS -eq 1 && "$LAST_ERRORS" == "::error::$(merge_holds verifyNotPassedLine 41 "$SHA" "$state")" ]]; then
    ok "a pr-verify $state fails with merge-holds.mjs's verifyNotPassedLine alone"
  else
    fail "$state: status $LAST_STATUS, errors '$LAST_ERRORS'"
  fi
done
OLD_CONFIG="$VERIFY_DIR/old-config"
mkdir -p "$OLD_CONFIG/docs/conventions" "$OLD_CONFIG/.github/scripts/pr-merge"
cp "$VCONFIG/docs/conventions/pr-pipeline.yaml" "$OLD_CONFIG/docs/conventions/"
printf 'export {};\n' >"$OLD_CONFIG/.github/scripts/pr-merge/merge-holds.mjs"
VERIFY_CONFIG="$OLD_CONFIG" GH_STATUS="$(status '')" run_verify true
if [[ $LAST_STATUS -eq 0 && "$(cat "$TMP_ROOT/gh.log")" == "$READ" && -z "$LAST_ERRORS" && "$LAST_OUTPUT" == *"has no pr-verify hold yet"* ]]; then
  ok "a hold config whose merge-holds.mjs has no verifyHold holds nothing"
else
  fail "a module without verifyHold: status $LAST_STATUS, errors '$LAST_ERRORS', output '$LAST_OUTPUT'"
fi
UNJUDGED="::error::the hold config's merge-holds.mjs could not judge the commit status of $SHA (a list cut short, or no module); re-run this run."
rm "$OLD_CONFIG/.github/scripts/pr-merge/merge-holds.mjs"
VERIFY_CONFIG="$OLD_CONFIG" GH_STATUS="$(status '')" run_verify true
if [[ $LAST_STATUS -eq 1 && "$LAST_ERRORS" == "$UNJUDGED" ]]; then
  ok "a hold config with no merge-holds.mjs fails closed"
else
  fail "no module: status $LAST_STATUS, errors '$LAST_ERRORS'"
fi
GH_STATUS="$(status success 1)" run_verify true
if [[ $LAST_STATUS -eq 1 && "$LAST_ERRORS" == "$UNJUDGED" && "$(cat "$TMP_ROOT/gh.log")" == "$READ" ]]; then
  ok "a status list cut short fails closed after one send"
else
  fail "cut short: status $LAST_STATUS, calls '$(cat "$TMP_ROOT/gh.log")', errors '$LAST_ERRORS'"
fi
UNREAD="::error::could not read the commit status of $SHA; re-run this run."
GH_STATUS=fail run_verify true
if [[ $LAST_STATUS -eq 1 && "$LAST_ERRORS" == "$UNREAD" ]]; then
  ok "a failed status read fails closed"
else
  fail "read fails: status $LAST_STATUS, errors '$LAST_ERRORS'"
fi

test_harness::report
