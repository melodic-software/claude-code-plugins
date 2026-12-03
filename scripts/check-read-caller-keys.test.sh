#!/usr/bin/env bash
# test-scope: scripts/ci-deps/package.json
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT_SRC="$SCRIPT_DIR/check-read-caller-keys.sh"
SUT_MJS="$SCRIPT_DIR/check-read-caller-keys.mjs"
DEPS_DIR="$SCRIPT_DIR/../scripts/ci-deps"

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SCRIPT_DIR/lib/fixture-tree.sh"

mk_tree() {
  local dir
  fixture_tree::build "$1" --sut "$SUT_SRC" --sut "$SUT_MJS" --label read-caller-keys || return 1
  dir="${!1}"
  mkdir -p "$dir/.github/workflows" "$dir/scripts/ci-deps"
  cp "$DEPS_DIR/package.json" "$dir/scripts/ci-deps/"
  ln -s "$DEPS_DIR/node_modules" "$dir/scripts/ci-deps/node_modules"
  cat >"$dir/.github/workflows/pr-run-activity-read.yml" <<'EOF'
on:
  workflow_call:
    secrets:
      claude-code-oauth-token:
        required: false
permissions: {}
jobs:
  run:
    permissions:
      contents: read
      pull-requests: read
    runs-on: ubuntu-24.04
    steps:
      - run: echo read
EOF
  cat >"$dir/.github/workflows/pr-run-activity-write.yml" <<'EOF'
on:
  workflow_call:
    secrets:
      app-private-key:
        required: true
jobs:
  run:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/create-github-app-token@bcd2ba49218906704ab6c1aa796996da409d3eb1 # v3.2.0
        with:
          private-key: ${{ secrets.app-private-key }}
EOF
  cat >"$dir/.github/workflows/pr-unblock-fix-ci.yml" <<'EOF'
on: pull_request
jobs:
  claude:
    # A caller of this file must not pass app-private-key.
    uses: ./.github/workflows/pr-run-activity-read.yml
    with:
      lane: pr-unblock-fix-ci
      activity: claude
    secrets:
      claude-code-oauth-token: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
EOF
  cat >"$dir/.github/workflows/pr-refine.yml" <<'EOF'
on: pull_request
jobs:
  simplify:
    uses: ./.github/workflows/pr-run-activity-write.yml
    secrets:
      app-private-key: ${{ secrets.AUTOMATION_LANES_APP_PRIVATE_KEY }}
EOF
}

run_case() { test_harness::check_case mk_tree check-read-caller-keys.sh "$@"; }

CALLER=.github/workflows/pr-unblock-fix-ci.yml
REFINE=.github/workflows/pr-refine.yml
ISSUE=.github/workflows/work-resolve-issue.yml
READ=.github/workflows/pr-run-activity-read.yml
WRITE=.github/workflows/pr-run-activity-write.yml
# shellcheck disable=SC2016  # a literal workflow expression, never expanded
KEY_LINE='      app-private-key: ${{ secrets.AUTOMATION_LANES_APP_PRIVATE_KEY }}'

run_case "a read caller passing only the OAuth token passes" 0 ":" "(1 caller(s))"

run_case "a read caller that passes the App key fails" 1 \
  "printf '%s\n' '$KEY_LINE' >>$CALLER" \
  "$CALLER:11: references the App key in a run that reaches $READ"

run_case "a read caller that mints from the key secret itself fails" 1 \
  "printf '  mint:\n    runs-on: ubuntu-24.04\n    steps:\n      - uses: actions/create-github-app-token@v3\n        with:\n          private-key: \${{ secrets.KEY }}\n' >>$CALLER" \
  "$CALLER:16: references the App key"

run_case "a lane mixing read and write activities in one caller fails" 1 \
  "printf '  simplify:\n    uses: ./$WRITE\n    secrets:\n%s\n' '$KEY_LINE' >>$CALLER" \
  "$CALLER:14: references the App key" "$WRITE:4: references the App key"

run_case "a key reached through a nested local reusable workflow fails" 1 \
  "printf 'on: workflow_call\njobs:\n  write:\n    uses: \"./$WRITE\"\n' >.github/workflows/helper.yml &&
   printf '  helper:\n    uses: ./.github/workflows/helper.yml\n' >>$CALLER" \
  "$WRITE:12: references the App key in a run that reaches $READ"

run_case "a parent that calls the write workflow and a reusable reaching the read one fails" 1 \
  "printf 'on: workflow_call\njobs:\n  review:\n    uses: ./$CALLER\n' >.github/workflows/middle.yml &&
   printf 'on: pull_request\njobs:\n  middle:\n    uses: ./.github/workflows/middle.yml\n  write:\n    uses: ./$WRITE\n    secrets:\n%s\n' '$KEY_LINE' >.github/workflows/top.yml" \
  ".github/workflows/top.yml:8: references the App key"

run_case "a folded uses path to the read workflow is still a caller" 1 \
  "printf 'on: push\njobs:\n  a:\n    uses: >-\n      ./$READ\n    secrets:\n%s\n' '$KEY_LINE' >.github/workflows/folded.yml" \
  ".github/workflows/folded.yml:7: references the App key"

run_case "a quoted read workflow reference is still a caller" 1 \
  "printf 'on: push\njobs:\n  a:\n    uses: \"./$READ\"\n    secrets:\n      app-private-key: x\n' >.github/workflows/quoted.yml" \
  ".github/workflows/quoted.yml:6: references the App key"

run_case "a lower-case App key secret name fails" 1 \
  "printf '      other: \${{ secrets.automation_lanes_app_private_key }}\n' >>$CALLER" \
  "$CALLER:11: references the App key"

run_case "a secret expression on a shell comment line of a run block fails" 1 \
  "printf '  echo:\n    runs-on: ubuntu-24.04\n    steps:\n      - run: |\n          echo hi\n          # \${{ secrets.AUTOMATION_LANES_APP_PRIVATE_KEY }}\n' >>$CALLER" \
  "$CALLER:16: references the App key"

run_case "a full-path call to the read workflow is a caller, in any case" 1 \
  "printf 'on: push\njobs:\n  a:\n    uses: Melodic-Software/Claude-Code-Plugins/$READ@main\n    secrets:\n      app-private-key: x\n' >.github/workflows/full.yml" \
  ".github/workflows/full.yml:6: references the App key"

run_case "a quoted or spaced private-key input key fails" 1 \
  "printf '      \"private-key\": x\n  mint:\n    runs-on: ubuntu-24.04\n    steps:\n      - uses: actions/create-github-app-token@v3\n        with:\n          private-key : y\n' >>$CALLER" \
  "$CALLER:11: references the App key" "$CALLER:17: references the App key"

run_case "a read caller passing a secret off the allowlist fails" 1 \
  "printf '      other: \${{ secrets.DEPLOY_TOKEN }}\n' >>$CALLER" \
  "$CALLER:11: reads secrets.DEPLOY_TOKEN, which is not on the read-run allowlist"

run_case "a read caller passing the pr-unblock role's Claude Code OAuth token passes" 0 \
  "printf '      other: \${{ secrets.PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN }}\n' >>$CALLER"

run_case "a read caller passing the pr-unblock role's Claude API key passes" 0 \
  "printf '      claude-api-key: \${{ secrets.PR_UNBLOCK_CLAUDE_API_KEY }}\n' >>$CALLER"

run_case "a read caller passing the automations role's Claude API key fails" 1 \
  "printf '      claude-api-key: \${{ secrets.AUTOMATIONS_CLAUDE_API_KEY }}\n' >>$CALLER" \
  "$CALLER:11: reads secrets.AUTOMATIONS_CLAUDE_API_KEY, which is not on the read-run allowlist"

run_case "the issue lane passing its role's Claude API key passes" 0 \
  "cp $CALLER $ISSUE && printf '      claude-api-key: \${{ secrets.ISSUE_LANE_CLAUDE_API_KEY }}\n' >>$ISSUE" \
  "(2 caller(s))"

run_case "the issue lane passing its role's Claude Code OAuth token passes" 0 \
  "cp $CALLER $ISSUE && printf '      other: \${{ secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN }}\n' >>$ISSUE"

run_case "pr-refine passing the pr-unblock role's secrets passes" 0 \
  "cp $CALLER $REFINE && printf '      claude-api-key: \${{ secrets.PR_UNBLOCK_CLAUDE_API_KEY }}\n      other: \${{ secrets.PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN }}\n' >>$REFINE"

run_case "a read caller passing the fallback Claude Code OAuth token passes" 0 \
  "printf '      fallback-claude-code-oauth-token: \${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}\n' >>$CALLER"

run_case "pr-unblock-fix-ci passing the issue lane's Claude Code OAuth token fails" 1 \
  "printf '      other: \${{ secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN }}\n' >>$CALLER" \
  "$CALLER:11: reads secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN, which is in neither the shared read-run set nor pr-unblock-fix-ci.yml's CALLER_SECRETS entry"

run_case "the issue lane passing the pr-unblock role's Claude API key fails" 1 \
  "cp $CALLER $ISSUE && printf '      claude-api-key: \${{ secrets.PR_UNBLOCK_CLAUDE_API_KEY }}\n' >>$ISSUE" \
  "$ISSUE:11: reads secrets.PR_UNBLOCK_CLAUDE_API_KEY, which is in neither the shared read-run set nor work-resolve-issue.yml's CALLER_SECRETS entry"

run_case "a read caller missing from the map fails" 1 \
  "cp $CALLER .github/workflows/pr-review.yml" \
  ".github/workflows/pr-review.yml: its run reaches $READ, but CALLER_SECRETS in scripts/check-read-caller-keys.mjs has no entry for it"

run_case "a workflow whose run reaches the read workflow through a caller and is missing from the map fails" 1 \
  "printf 'on: workflow_call\njobs:\n  review:\n    uses: ./$CALLER\n' >.github/workflows/middle.yml" \
  ".github/workflows/middle.yml: its run reaches $READ, but CALLER_SECRETS"

run_case "a role secret in the read workflow itself fails" 1 \
  "printf '        env:\n          K: \${{ secrets.PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN }}\n' >>$READ" \
  "$READ:16: reads secrets.PR_UNBLOCK_CLAUDE_CODE_OAUTH_TOKEN, a role secret, which only a caller with that role in CALLER_SECRETS may name"

run_case "a read caller passing another role's Claude API key fails" 1 \
  "printf '      claude-api-key: \${{ secrets.INTAKE_CLAUDE_API_KEY }}\n' >>$CALLER" \
  "$CALLER:11: reads secrets.INTAKE_CLAUDE_API_KEY, which is in neither the shared read-run set nor pr-unblock-fix-ci.yml's CALLER_SECRETS entry"

run_case "secrets: inherit in a read caller fails" 1 \
  "sed 's/^    secrets:\$/    secrets: inherit/; /claude-code-oauth-token/d' $CALLER >$CALLER.new && mv $CALLER.new $CALLER" \
  "$CALLER:9: passes secrets: inherit"

run_case "toJSON(secrets) in a read caller's run fails" 1 \
  "printf '  dump:\n    runs-on: ubuntu-24.04\n    steps:\n      - run: echo \"\${{ toJSON(secrets) }}\"\n' >>$CALLER" \
  "$CALLER:14: reads every secret through toJSON(secrets)"

run_case "a computed secret name in a read caller's run fails" 1 \
  "printf '  pick:\n    runs-on: ubuntu-24.04\n    steps:\n      - run: echo \"\${{ secrets[format(\\\"{0}_KEY\\\", vars.P)] }}\"\n' >>$CALLER" \
  "$CALLER:14: reads a secret by a computed name"

run_case "a workflow that does not parse fails" 1 \
  "printf 'jobs: [unclosed\n' >.github/workflows/broken.yml" \
  ".github/workflows/broken.yml: does not parse as YAML"

LEG=.github/workflows/leg.yml
# shellcheck disable=SC2016  # literal workflow expressions, never expanded
mk_leg() { printf 'on:\n  workflow_call:\n    secrets:\n      credential:\n        required: false\njobs:\n  leg:\n    permissions: {}\n    runs-on: ubuntu-24.04\n    steps:\n      - run: echo ok\n        env:\n          KEY: ${{ secrets.%s }}\n' "$1" >"$LEG"; }
# shellcheck disable=SC2016  # literal workflow expressions, never expanded
call_leg() { printf '  leg:\n    uses: ./%s\n    secrets:\n      credential: ${{ secrets.%s }}\n' "$LEG" "$1" >>"$CALLER"; }

run_case "a reusable in a read caller's run reads the secret it declares, which the caller names" 0 \
  "mk_leg credential && call_leg PR_UNBLOCK_CLAUDE_API_KEY"

run_case "a reusable in a read caller's run reading a secret it does not declare fails" 1 \
  "mk_leg DEPLOY_TOKEN && call_leg PR_UNBLOCK_CLAUDE_API_KEY" \
  "$LEG:13: reads secrets.DEPLOY_TOKEN, which is not on the read-run allowlist"

run_case "a read caller passing the App key as a reusable's declared secret fails" 1 \
  "mk_leg credential && call_leg AUTOMATION_LANES_APP_PRIVATE_KEY" \
  "$CALLER:14: references the App key"

run_case "a read caller passing another role's key as a reusable's declared secret fails" 1 \
  "mk_leg credential && call_leg ISSUE_LANE_CLAUDE_API_KEY" \
  "$CALLER:14: reads secrets.ISSUE_LANE_CLAUDE_API_KEY"

run_case "a reusable with another trigger reading a secret it declares fails" 1 \
  "mk_leg credential && call_leg PR_UNBLOCK_CLAUDE_API_KEY && { printf 'on:\n  push:\n'; tail -n +2 $LEG; } >$LEG.new && mv $LEG.new $LEG" \
  "$LEG:14: reads secrets.credential, which is not on the read-run allowlist"

run_case "a read caller with another trigger reading secrets it declares under workflow_call fails" 1 \
  "{ printf 'on:\n  pull_request:\n  workflow_call:\n    secrets:\n      deploy_token:\n        required: false\n      issue_lane_claude_api_key:\n        required: false\n'; tail -n +2 $CALLER; } >$CALLER.new && mv $CALLER.new $CALLER &&
   printf '  model:\n    permissions: {}\n    runs-on: ubuntu-24.04\n    steps:\n      - run: echo model\n        env:\n          KEY: \${{ secrets.ISSUE_LANE_CLAUDE_API_KEY }}\n          OTHER: \${{ secrets.DEPLOY_TOKEN }}\n' >>$CALLER" \
  "$CALLER:24: reads secrets.ISSUE_LANE_CLAUDE_API_KEY, which is in neither the shared read-run set nor pr-unblock-fix-ci.yml's CALLER_SECRETS entry" \
  "$CALLER:25: reads secrets.DEPLOY_TOKEN, which is not on the read-run allowlist"

append_check_job() {
  printf '  %s:\n    permissions:\n      id-token: write\n    runs-on: ubuntu-24.04\n    steps:\n      - uses: actions/checkout@v7\n        with:\n          ref: %s\n' \
    "$1" "$2" >>"$READ"
}
rewrite() {
  "$@" <"$READ" >"$READ.tmp" && mv "$READ.tmp" "$READ"
}
# shellcheck disable=SC2016  # literal workflow expressions, never expanded
TIP='${{ github.event.repository.default_branch }}'
# shellcheck disable=SC2016
HEAD_REF='${{ github.event.pull_request.head.sha }}'

run_case "a read workflow that names id-token fails" 1 \
  "printf '      id-token: write\n' >>$READ" \
  "$READ:15: the read workflow names id-token outside its check-broker job"

run_case "id-token in the check-broker job that checks out the default branch tip passes" 0 \
  "append_check_job check-broker '$TIP'" "(1 caller(s))"

run_case "id-token in the run job still fails beside a check-broker job" 1 \
  "append_check_job check-broker '$TIP' && rewrite awk '{ print } NR == 11 { print \"      id-token: write\" }'" \
  "$READ:12: the read workflow names id-token outside its check-broker job"

run_case "id-token in a job with another name fails" 1 \
  "append_check_job check-broker-2 '$TIP'" \
  "$READ:17: the read workflow names id-token outside its check-broker job"

run_case "a check-broker job that checks out the PR head fails" 1 \
  "append_check_job check-broker '$HEAD_REF'" \
  "$READ:20: the check-broker job checks out something other than this repository's default branch tip"

run_case "a check-broker checkout of another repository fails" 1 \
  "append_check_job check-broker '$TIP' && printf '          repository: other/repo\n' >>$READ" \
  "$READ:20: the check-broker job checks out something other than this repository's default branch tip"

append_tip_job() {
  {
    printf '  check-broker:\n    permissions:\n      id-token: write\n    runs-on: ubuntu-24.04\n    steps:\n      - id: tip\n'
    printf '        uses: melodic-software/ci-workflows/.github/actions/resolve-branch-tip@main\n        with:\n          branch: %s\n' "$1"
    cat <<'EOF'
      - uses: actions/checkout@v7
        with:
          ref: ${{ steps.tip.outputs.sha }}
EOF
  } >>"$READ"
}
# shellcheck disable=SC2016
TIP_SHA='${{ steps.tip.outputs.sha }}'
TIP_FAIL="$READ:24: the check-broker job checks out something other than this repository's default branch tip"
TIP_FAIL_25="$READ:25: the check-broker job checks out something other than this repository's default branch tip"

run_case "a check-broker checkout of the tip step's SHA on main passes" 0 \
  "append_tip_job main" "(1 caller(s))"

run_case "a check-broker checkout of the tip step's SHA on the default branch passes" 0 \
  "append_tip_job '$TIP'" "(1 caller(s))"

run_case "a tip step on another branch fails" 1 \
  "append_tip_job release" "$TIP_FAIL"

run_case "a tip step on the PR head branch fails" 1 \
  "append_tip_job '\${{ github.head_ref }}'" "$TIP_FAIL"

run_case "a tip step running another action fails" 1 \
  "append_tip_job main && rewrite sed 's#/resolve-branch-tip@#/other-tip@#'" "$TIP_FAIL"

run_case "a tip step at a tag fails" 1 \
  "append_tip_job main && rewrite sed 's#resolve-branch-tip@main#resolve-branch-tip@v1#'" "$TIP_FAIL"

run_case "a tip step reading another repository fails" 1 \
  "append_tip_job main && rewrite awk '{ print } NR == 23 { print \"          repository: other/repo\" }'" "$TIP_FAIL_25"

run_case "a tip step with its own token fails" 1 \
  "append_tip_job main && rewrite awk '{ print } NR == 23 { print \"          token: x\" }'" "$TIP_FAIL_25"

run_case "a tip step that runs a script fails" 1 \
  "append_tip_job main && rewrite awk '{ print } NR == 20 { print \"        run: echo sha=x\" }'" "$TIP_FAIL_25"

run_case "a tip step with env fails" 1 \
  "append_tip_job main && rewrite awk '{ print } NR == 20 { print \"        env: { X: y }\" }'" "$TIP_FAIL_25"

run_case "a tip step that may fail soft fails" 1 \
  "append_tip_job main && rewrite awk '{ print } NR == 20 { print \"        continue-on-error: true\" }'" "$TIP_FAIL_25"

run_case "a conditional tip checkout fails" 1 \
  "append_tip_job main && printf '        if: always()\n' >>$READ" "$TIP_FAIL"

run_case "a checkout of the tip step's SHA with no tip step fails" 1 \
  "append_check_job check-broker '$TIP_SHA'" \
  "$READ:20: the check-broker job checks out something other than this repository's default branch tip"

run_case "a checkout of the tip step's SHA before the tip step fails" 1 \
  "append_tip_job main && rewrite awk 'NR >= 20 && NR <= 23 { held = held \$0 \"\\n\"; next } { print } END { printf \"%s\", held }'" \
  "$READ:20: the check-broker job checks out something other than this repository's default branch tip"

run_case "a check-broker job that is a reusable-workflow call fails" 1 \
  "printf '  check-broker:\n    permissions:\n      id-token: write\n    uses: ./.github/workflows/other.yml\n' >>$READ" \
  "$READ:16: the check-broker job must be steps, not a reusable-workflow call"

run_case "write-all on the read workflow's run job fails" 1 \
  "rewrite awk 'NR == 9 { print \"    permissions: write-all\" } NR < 9 || NR > 11'" \
  "$READ:9: grants permissions: write-all in a run that reaches $READ"

run_case "a read workflow with no top-level permissions fails" 1 \
  "rewrite grep -v '^permissions: {}\$'" \
  "$READ:1: the read workflow's top-level permissions is not {}"

run_case "a read workflow job with no permissions map fails" 1 \
  "rewrite awk 'NR < 9 || NR > 11'" \
  "$READ:8: job run has no explicit permissions map"

append_scan_job() {
  local carrier_env='{ name: pr-pipeline-scan-carrier, deployment: false }'
  printf '  scan:\n    environment: %s\n    permissions:\n      contents: read\n    runs-on: ubuntu-24.04\n    steps:\n      - uses: ./.base/.github/actions/open-lane-output\n        with:\n          private-key: %s\n' \
    "${1:-$carrier_env}" "${2:-\${{ secrets.scan-carrier-private-key \}\}}" >>"$READ"
}
# shellcheck disable=SC2016  # literal workflow expressions, never expanded
CARRIER='${{ secrets.scan-carrier-private-key }}'
# shellcheck disable=SC2016
PASS='${{ secrets.SCAN_CARRIER_PRIVATE_KEY }}'

run_case "the scan job's open step may take the scan-carrier key, under its environment" 0 \
  "append_scan_job" "(1 caller(s))"

run_case "a read caller may pass the scan-carrier key by name in its secrets map" 0 \
  "printf '      scan-carrier-private-key: %s\n' '$PASS' >>$CALLER && append_scan_job" "(1 caller(s))"

run_case "a read caller passing the scan-carrier key under another name fails" 1 \
  "printf '      other: %s\n' '$PASS' >>$CALLER && append_scan_job" \
  "$CALLER:11: reads secrets.SCAN_CARRIER_PRIVATE_KEY outside"

run_case "the scan-carrier key in a caller job that does not call the read workflow fails" 1 \
  "printf '  other:\n    runs-on: ubuntu-24.04\n    steps:\n      - run: echo hi\n        env:\n          K: %s\n' '$PASS' >>$CALLER && append_scan_job" \
  "$CALLER:16: reads secrets.SCAN_CARRIER_PRIVATE_KEY outside"

run_case "the scan-carrier key passed to the write workflow fails" 1 \
  "printf '  simplify:\n    uses: ./$WRITE\n    secrets:\n      scan-carrier-private-key: %s\n' '$PASS' >>$CALLER && append_scan_job" \
  "$CALLER:14: reads secrets.SCAN_CARRIER_PRIVATE_KEY outside"

run_case "the scan-carrier key in the read workflow's run job fails" 1 \
  "printf '        env:\n          K: %s\n' '$CARRIER' >>$READ && append_scan_job" \
  "$READ:16: reads secrets.scan-carrier-private-key outside"

run_case "the scan-carrier key in a second scan-job step fails" 1 \
  "append_scan_job && printf '      - run: echo hi\n        env:\n          K: %s\n' '$CARRIER' >>$READ" \
  "$READ:26: reads secrets.scan-carrier-private-key outside"

run_case "the open step reading the environment secret's own name, not the declared input, fails" 1 \
  "append_scan_job '' '$PASS'" \
  "$READ:23: references the App key" "$READ:23: reads secrets.SCAN_CARRIER_PRIVATE_KEY outside"

run_case "any other secret as the open step's private-key fails" 1 \
  "append_scan_job '' '\${{ secrets.DEPLOY_KEY }}'" \
  "$READ:23: references the App key" "$READ:23: reads secrets.DEPLOY_KEY, which is not on the read-run allowlist"

run_case "another environment on the scan job fails" 1 \
  "append_scan_job other-env" \
  "$READ:16: names an environment other than pr-pipeline-scan-carrier with deployment: false on the read workflow's scan job"

run_case "the carrier environment by bare name, which records a deployment, fails" 1 \
  "append_scan_job pr-pipeline-scan-carrier" \
  "$READ:16: names an environment other than pr-pipeline-scan-carrier with deployment: false"

run_case "another environment in the mapping form on the scan job fails" 1 \
  "append_scan_job '{ name: other-env, deployment: false }'" \
  "$READ:16: names an environment other than pr-pipeline-scan-carrier with deployment: false"

run_case "the carrier environment with a quoted deployment value fails" 1 \
  "append_scan_job '{ name: pr-pipeline-scan-carrier, deployment: \"false\" }'" \
  "$READ:16: names an environment other than pr-pipeline-scan-carrier with deployment: false"

run_case "the carrier environment with deployment: true fails" 1 \
  "append_scan_job '{ name: pr-pipeline-scan-carrier, deployment: true }'" \
  "$READ:16: names an environment other than pr-pipeline-scan-carrier with deployment: false"

run_case "the carrier environment with an extra key fails" 1 \
  "append_scan_job '{ name: pr-pipeline-scan-carrier, deployment: false, url: x }'" \
  "$READ:16: names an environment other than pr-pipeline-scan-carrier with deployment: false"

run_case "the carrier environment on any other job fails" 1 \
  "rewrite awk '{ print } NR == 8 { print \"    environment: { name: pr-pipeline-scan-carrier, deployment: false }\" }' && append_scan_job" \
  "$READ:9: names an environment other than pr-pipeline-scan-carrier"

run_case "an environment in a read caller fails" 1 \
  "printf '  deploy:\n    environment: { name: pr-pipeline-scan-carrier, deployment: false }\n    runs-on: ubuntu-24.04\n    steps:\n      - run: echo hi\n' >>$CALLER" \
  "$CALLER:12: names an environment other than pr-pipeline-scan-carrier"

run_case "a read workflow that references the key fails" 1 \
  "printf '      app-private-key:\n        required: true\n' >>$READ" \
  "$READ:15: references the App key"

run_case "a missing read workflow fails" 1 \
  "rm $READ" "$READ: missing"

run_case "a write-only caller may pass the key" 0 \
  "rm $CALLER" "(0 caller(s))"

tree=""
if mk_tree tree; then
  printf '      app-private-key: x\n' >>"$tree/$CALLER"
  test_harness::assert_discover_quiet "$tree/scripts/check-read-caller-keys.sh"
else
  fail "discover mode: fixture build failed"
fi

test_harness::assert_unknown_mode "$SUT_SRC"

test_harness::report
