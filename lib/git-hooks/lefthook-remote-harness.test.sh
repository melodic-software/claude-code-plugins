#!/usr/bin/env bash
# test-scope: lib/git-hooks/lefthook-remote-harness.sh .lefthook/remote-entry.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASH_BIN="$(command -v bash)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

mkdir -p "$WORK/plugins/fake/git-hooks" "$WORK/bin"
: >"$WORK/plugins/fake/git-hooks/lefthook-remote.yml"
cat >"$WORK/plugins/fake/git-hooks/suite.sh" <<EOF
HERE="$WORK/plugins/fake/git-hooks"
. "$HERE/lefthook-remote-harness.sh"
lr_require_tools "\$1"
echo "seeded cases ran"
lr_done
EOF
ln -s "$(command -v awk)" "$WORK/bin/awk"

run() {
  env -i PATH="$WORK/bin" ${1:+LEFTHOOK_REMOTE_REQUIRE_TOOLS="$1"} "$BASH_BIN" "$WORK/plugins/fake/git-hooks/suite.sh" "$2" 2>&1
}

out="$(run "" lr-no-such-tool)"
expect "default: a missing tool skips the seeded cases and passes" \
  "0|SKIP: lr-no-such-tool not on PATH -- the seeded fake cases skipped|" \
  "$?|$(grep '^SKIP' <<<"$out")|$(grep 'seeded cases ran' <<<"$out")"

out="$(run 1 lr-no-such-tool)"
expect "LEFTHOOK_REMOTE_REQUIRE_TOOLS=1: a missing tool fails the suite, naming the tool" \
  "1|FAIL: lr-no-such-tool is on PATH for the seeded fake cases (LEFTHOOK_REMOTE_REQUIRE_TOOLS=1): want [yes] got [no]||" \
  "$?|$(grep '^FAIL' <<<"$out")|$(grep '^SKIP' <<<"$out")|$(grep 'seeded cases ran' <<<"$out")"

out="$(run 0 lr-no-such-tool)"
expect "LEFTHOOK_REMOTE_REQUIRE_TOOLS=0 skips like the default" "0|yes" "$?|$(grep -q '^SKIP: lr-no-such-tool' <<<"$out" && echo yes)"

out="$(run 1 awk)"
expect "LEFTHOOK_REMOTE_REQUIRE_TOOLS=1: a tool on PATH runs the seeded cases" "0|seeded cases ran" "$?|$(grep 'seeded cases ran' <<<"$out")"

cat >"$WORK/plugins/fake/git-hooks/pair.sh" <<EOF
HERE="$WORK/plugins/fake/git-hooks"
. "$HERE/lefthook-remote-harness.sh"
lr_expect_pair "\$1" "\$2"
lr_done
EOF
printf '%s\n' '{"entries":[{"name":"format","event":"pre-commit"},{"name":"lint","event":"pre-commit"}]}' >"$WORK/pair.json"
printf '%s\n' '{"entries":[{"name":"format","event":"pre-commit"},{"name":"lint","event":"pre-push"}]}' >"$WORK/no-pair.json"

pair() {
  local entries=$1 config=$2 out
  out="$(env -i PATH="$PATH" "$BASH_BIN" "$WORK/plugins/fake/git-hooks/pair.sh" "$WORK/$entries" "$WORK/$config" 2>&1)"
  echo "$?|$(tail -n 1 <<<"$out")"
}

cat >"$WORK/piped.yml" <<'EOF'
pre-commit:
  jobs:
    - name: fake-remote
      group:
        piped: true
        jobs:
          - name: fake-remote-format
            script: fake-format.sh
          - name: fake-remote-lint
            script: fake-lint.sh
pre-push:
  jobs:
    - name: fake-remote-lint-full
      script: fake-lint-full.sh
EOF
grep -v 'piped: true' "$WORK/piped.yml" >"$WORK/unpiped.yml"
cat >"$WORK/lint-first.yml" <<'EOF'
pre-commit:
  jobs:
    - name: fake-remote
      group:
        piped: true
        jobs:
          - name: fake-remote-lint
            script: fake-lint.sh
          - name: fake-remote-format
            script: fake-format.sh
EOF
cat >"$WORK/flat.yml" <<'EOF'
pre-commit:
  jobs:
    - name: fake-remote-format
      script: fake-format.sh
    - name: fake-remote-lint
      script: fake-lint.sh
EOF

expect "pair: a piped group with format first passes" "0|lefthook-remote: 1 passed, 0 failed" "$(pair pair.json piped.yml)"
expect "pair: a group without piped: true fails" "1|lefthook-remote: 0 passed, 1 failed" "$(pair pair.json unpiped.yml)"
expect "pair: lint listed before format fails" "1|lefthook-remote: 0 passed, 1 failed" "$(pair pair.json lint-first.yml)"
expect "pair: format and lint as flat jobs fail" "1|lefthook-remote: 0 passed, 1 failed" "$(pair pair.json flat.yml)"
expect "pair: a plugin without a pre-commit pair asserts nothing" "0|lefthook-remote: 0 passed, 0 failed" "$(pair no-pair.json flat.yml)"

cat >"$WORK/plugins/fake/git-hooks/block.sh" <<EOF
HERE="$WORK/plugins/fake/git-hooks"
. "$HERE/lefthook-remote-harness.sh"
REPO="$WORK"
lr_job_indent
lr_commit
lr_expect_block block fake-remote-lint '^a finding\$'
lr_done
EOF
printf '#!/bin/sh\necho "a finding"\nexit 1\n' >"$WORK/entry.sh"
mkdir "$WORK/fakes"
# shellcheck disable=SC2016 # the fakes' own text
printf '#!/bin/sh\necho "$FAKE_VERSION"\n' >"$WORK/fakes/lefthook"
# shellcheck disable=SC2016 # the fakes' own text
printf '#!/bin/sh\nprintf "%%s\\n" "$FAKE_OUTPUT" >&2\nexit 1\n' >"$WORK/fakes/git"
chmod +x "$WORK/fakes/lefthook" "$WORK/fakes/git"

block() {
  local version=$1 indent=$2 job=$3 output out
  output="$(sh "$HERE/../../.lefthook/remote-entry.sh" pre-commit "$job" "$WORK/entry.sh" 2>&1 | sed "s/^/$indent/")"
  out="$(env -i PATH="$WORK/fakes:$PATH" FAKE_VERSION="$version" FAKE_OUTPUT="$output" "$BASH_BIN" "$WORK/plugins/fake/git-hooks/block.sh" 2>&1)"
  echo "$?|$(grep '^lefthook-remote: ' <<<"$out")"
}

passes="0|lefthook-remote: 1 passed, 0 failed"
fails="1|lefthook-remote: 0 passed, 1 failed"
expect "block: lefthook 2.2.2 prints the job's output at column 0" "$passes" "$(block 2.2.2 "" fake-remote-lint)"
expect "block: lefthook 2.3.2, which prefixes its version, indents the job's output" "$passes" "$(block "› 2.3.2" "  " fake-remote-lint)"
expect "block: lefthook 2.3.3 indents the job's output" "$passes" "$(block 2.3.3 "  " fake-remote-lint)"
expect "block: lefthook 2.10.0 counts as later than 2.3" "$passes" "$(block 2.10.0 "  " fake-remote-lint)"
expect "block: lefthook 3.0.0 counts as later than 2.3" "$passes" "$(block 3.0.0 "  " fake-remote-lint)"
expect "block: an indent lefthook 2.2.2 does not add fails" "$fails" "$(block 2.2.2 "  " fake-remote-lint)"
expect "block: an indent deeper than lefthook 2.3.3 adds fails" "$fails" "$(block 2.3.3 "    " fake-remote-lint)"
expect "block: output naming another job fails" "$fails" "$(block 2.3.3 "  " fake-remote-format)"

out="$(SKIP_PLUGIN_GIT_HOOKS=1 sh "$HERE/../../.lefthook/remote-entry.sh" pre-commit bash-format-remote-format "$WORK/entry.sh" 2>&1)"
expect "remote-entry bypass: SKIP_PLUGIN_GIT_HOOKS=1 skips formatter/lint job with stderr report and exits 0" \
  "0|SKIPPED: bash-format-remote-format (SKIP_PLUGIN_GIT_HOOKS=1)" "$?|$out"

out="$(SKIP_PLUGIN_GIT_HOOKS=all sh "$HERE/../../.lefthook/remote-entry.sh" pre-commit bash-format-remote-format "$WORK/entry.sh" 2>&1)"
expect "remote-entry bypass: SKIP_PLUGIN_GIT_HOOKS=all skips formatter/lint job with stderr report and exits 0" \
  "0|SKIPPED: bash-format-remote-format (SKIP_PLUGIN_GIT_HOOKS=all)" "$?|$out"

out="$(SKIP_PLUGIN_GIT_HOOKS=bash-format-remote-format sh "$HERE/../../.lefthook/remote-entry.sh" pre-commit bash-format-remote-format "$WORK/entry.sh" 2>&1)"
expect "remote-entry bypass: named job skips matching formatter/lint job" \
  "0|SKIPPED: bash-format-remote-format (SKIP_PLUGIN_GIT_HOOKS=bash-format-remote-format)" "$?|$out"

out="$(SKIP_PLUGIN_GIT_HOOKS=other-job sh "$HERE/../../.lefthook/remote-entry.sh" pre-commit bash-format-remote-format "$WORK/entry.sh" 2>&1)"
expect "remote-entry bypass: non-matching name runs entry normally" \
  "1|a finding" "$?|$(head -n 1 <<<"$out")"

for skip_val in 1 all guardrails-remote-pre-commit-content pre-commit-content; do
  out="$(SKIP_PLUGIN_GIT_HOOKS="$skip_val" sh "$HERE/../../.lefthook/remote-entry.sh" pre-commit guardrails-remote-pre-commit-content "$WORK/entry.sh" 2>&1)"
  expect "remote-entry bypass: SKIP_PLUGIN_GIT_HOOKS=$skip_val never skips guardrails-remote-pre-commit-content" \
    "1|a finding" "$?|$out"
done

for skip_val in 1 all guardrails-remote-pre-push-content pre-push-content; do
  out="$(SKIP_PLUGIN_GIT_HOOKS="$skip_val" sh "$HERE/../../.lefthook/remote-entry.sh" pre-push guardrails-remote-pre-push-content "$WORK/entry.sh" 2>&1)"
  expect "remote-entry bypass: SKIP_PLUGIN_GIT_HOOKS=$skip_val never skips guardrails-remote-pre-push-content" \
    "1|a finding" "$?|$out"
done

out="$(SKIP_PLUGIN_GIT_HOOKS=1 CHECKS_NO_BYPASS=1 sh "$HERE/../../.lefthook/remote-entry.sh" pre-commit bash-format-remote-format "$WORK/entry.sh" 2>&1)"
expect "remote-entry bypass: CHECKS_NO_BYPASS=1 runs entry instead of skipping" \
  "1|a finding" "$?|$(head -n 1 <<<"$out")"

echo "lefthook-remote-harness: $PASS passed, $FAIL failed"
((FAIL == 0))
