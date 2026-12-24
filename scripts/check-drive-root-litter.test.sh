#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/check-drive-root-litter.sh"

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SCRIPT_DIR/lib/fixture-tree.sh"

TMP=""
fixture_tree::build TMP --label drive-root-litter

SINKS='' WORK_DIR=.
run() {
  local ostype="$1" root="$2"
  shift 2
  [[ "$root" == "-" ]] && root=''
  OUT="$(cd "$WORK_DIR" && OSTYPE="$ostype" DRIVE_ROOT_LITTER_MOUNT_ROOT="$root" \
    DRIVE_ROOT_LITTER_IGNORE_SINKS="$SINKS" bash "$SUT" "$@" 2>&1)"
  RC=$?
}

expect_clean() {
  if ((RC == 0)) && grep -q 'no drive-root litter found' <<<"$OUT"; then
    ok "$1"
  else
    fail "$1: expected exit 0 and no litter: rc=$RC out=$OUT"
  fi
}

export DRIVE_ROOT_LITTER_IGNORE_SINKS=tmp

mkdir -p "$TMP/clean/c/data" "$TMP/clean/d/repos" "$TMP/clean/d/worktrees"

mkdir -p "$TMP/litter/c/data" "$TMP/litter/d/repos"
mkdir -p "$TMP/litter/d/d/worktrees/harness" "$TMP/litter/c/d/worktrees"

mkdir -p "$TMP/nearmiss/c/data" "$TMP/nearmiss/d/repos"
mkdir -p "$TMP/nearmiss/d/a" "$TMP/nearmiss/d/z" "$TMP/nearmiss/c/q"

mkdir -p "$TMP/nodrives/usr" "$TMP/nodrives/opt"

mkdir -p "$TMP/checkout/c/data" "$TMP/checkout/d/c/work/repo"

mkdir -p "$TMP/sink/c/data" "$TMP/sink/d/repos"
mkdir -p "$TMP/sink/c/tmp/tmp.rSFIkHm5DO"

mkdir -p "$TMP/sinkupper/c/data" "$TMP/sinkupper/d/repos" "$TMP/sinkupper/c/TMP"

mkdir -p "$TMP/sinkcheckout/c/data" "$TMP/sinkcheckout/c/tmp/work/repo"

mkdir -p "$TMP/both/c/data" "$TMP/both/d/repos" "$TMP/both/c/d" "$TMP/both/d/tmp"

run linux-gnu -
if ((RC == 0)) && grep -qi 'no-op on a non-Windows host' <<<"$OUT"; then
  ok "bare invocation on a POSIX host is a reported no-op (exit 0)"
else
  fail "POSIX host should no-op with a reason: rc=$RC out=$OUT"
fi

run darwin24 "$TMP/litter"
if ((RC == 0)) && grep -qi 'no-op on a non-Windows host' <<<"$OUT"; then
  ok "the mount-root seam does not bypass the non-Windows gate"
else
  fail "seam bypassed the host gate: rc=$RC out=$OUT"
fi

run msys "$TMP/clean"
expect_clean "clean drive roots pass (exit 0)"
if ! grep -q 'worktrees' <<<"$OUT"; then
  ok "multi-character directories at a drive root are ignored"
else
  fail "multi-character directory reported as litter: $OUT"
fi

run msys "$TMP/litter"
if ((RC == 1)); then
  ok "a drive-root directory named for a mounted drive fails (exit 1)"
else
  fail "litter should fail with exit 1: rc=$RC out=$OUT"
fi
if grep -q "$TMP/litter/d/d" <<<"$OUT"; then
  ok "the failure names the offending path"
else
  fail "failure output should name the path: $OUT"
fi
if grep -q "$TMP/litter/c/d" <<<"$OUT"; then
  ok "litter is detected on every drive root, not only the first"
else
  fail "second drive root not scanned: $OUT"
fi
if grep -q 'windows-path-emit' <<<"$OUT"; then
  ok "the failure routes the reader to the owning convention"
else
  fail "failure output should cite the convention doc: $OUT"
fi
if grep -qi 'may have measured something other than what' <<<"$OUT"; then
  ok "the failure names the test-validity cost, not just the litter"
else
  fail "failure output should flag the run's results as suspect: $OUT"
fi
if grep -qi 'registered git worktree' <<<"$OUT"; then
  ok "the remediation warns that the tree may hold a registered worktree"
else
  fail "remediation should warn about a registered worktree before removal: $OUT"
fi
if grep -q 'worktree remove --force' <<<"$OUT"; then
  ok "the remediation names the deregistering command, not a bare delete"
else
  fail "remediation should name 'git worktree remove --force': $OUT"
fi

run msys "$TMP/nearmiss"
expect_clean "single-letter directories naming no mounted drive are not litter"

run msys "$TMP/nodrives"
if ((RC == 0)) && grep -q 'no drives found' <<<"$OUT"; then
  ok "a mount root with no drives reports and exits 0"
else
  fail "no-drives root should report and pass: rc=$RC out=$OUT"
fi

WORK_DIR="$TMP/checkout/d/c/work/repo" run msys "$TMP/checkout"
expect_clean "a drive-root directory containing the cwd is not reported as litter"
run msys "$TMP/checkout"
if ((RC == 1)) && grep -q "$TMP/checkout/d/c" <<<"$OUT"; then
  ok "the same directory is litter when it does not contain the cwd"
else
  fail "exclusion suppressed too much: rc=$RC out=$OUT"
fi

run msys "$TMP/sink"
if ((RC == 1)) && grep -q "$TMP/sink/c/tmp" <<<"$OUT"; then
  ok "a drive-root tmp directory fails and is named (exit 1)"
else
  fail "drive-root tmp should fail with exit 1: rc=$RC out=$OUT"
fi
if ! grep -q "$TMP/sink/c/data" <<<"$OUT" && ! grep -q "$TMP/sink/d/repos" <<<"$OUT"; then
  ok "ordinary non-sink directories at a drive root are not reported"
else
  fail "non-sink directory reported as litter: $OUT"
fi
run msys "$TMP/sinkupper"
if ((RC == 1)) && grep -q "$TMP/sinkupper/c/TMP" <<<"$OUT"; then
  ok "an uppercase drive-root TMP is detected (case-insensitive match)"
else
  fail "uppercase TMP should be detected: rc=$RC out=$OUT"
fi

SINKS=tmp run msys "$TMP/sink"
expect_clean "DRIVE_ROOT_LITTER_IGNORE_SINKS=tmp exempts a deliberate drive-root tmp"
SINKS=TMP run msys "$TMP/sink"
expect_clean "an uppercase opt-out value (TMP) exempts a lowercase tmp"
SINKS=tmp run msys "$TMP/sinkupper"
expect_clean "a lowercase opt-out value exempts an uppercase TMP directory"
SINKS=tmp run msys "$TMP/litter"
if ((RC == 1)); then
  ok "the sink opt-out leaves the single-letter class armed"
else
  fail "sink opt-out suppressed the single-letter class: rc=$RC out=$OUT"
fi

WORK_DIR="$TMP/sinkcheckout/c/tmp/work/repo" run msys "$TMP/sinkcheckout"
expect_clean "a drive-root tmp containing the cwd is not reported as litter"
run msys "$TMP/sinkcheckout"
if ((RC == 1)) && grep -q "$TMP/sinkcheckout/c/tmp" <<<"$OUT"; then
  ok "the same tmp directory is litter when it does not contain the cwd"
else
  fail "sink exclusion suppressed too much: rc=$RC out=$OUT"
fi

run msys "$TMP/both"
if ((RC == 1)) && grep -q "$TMP/both/c/d" <<<"$OUT" && grep -q "$TMP/both/d/tmp" <<<"$OUT"; then
  ok "single-letter and temp-sink hits are reported in one run"
else
  fail "both classes should be reported together: rc=$RC out=$OUT"
fi

mkdir -p "$TMP/scratch/c/data" "$TMP/scratch/d/.work/running-retros" "$TMP/scratch/d/.config"
run msys "$TMP/scratch"
if ((RC == 1)) && grep -q "$TMP/scratch/d/.work" <<<"$OUT"; then
  ok "a drive-root .work scratch directory fails and is named (exit 1)"
else
  fail "drive-root .work should fail with exit 1: rc=$RC out=$OUT"
fi
if ! grep -q "$TMP/scratch/d/.config" <<<"$OUT"; then
  ok "an ordinary dot-directory at a drive root is not reported"
else
  fail "non-sink dot-directory reported as litter: $OUT"
fi
if grep -qi 'working directory was a drive root' <<<"$OUT"; then
  ok "the failure explains how scratch lands at a drive root"
else
  fail "failure output should explain the drive-root working directory: $OUT"
fi
SINKS=.work run msys "$TMP/scratch"
expect_clean "DRIVE_ROOT_LITTER_IGNORE_SINKS=.work exempts a deliberate drive-root .work"

for sink in ev builds .pnpm-store; do
  dir_case="$TMP/sink-${sink#.}"
  mkdir -p "$dir_case/c/data" "$dir_case/d/$sink" "$dir_case/d/unrelated"
  run msys "$dir_case"
  if ((RC == 1)) && grep -q "$dir_case/d/$sink" <<<"$OUT"; then
    ok "a drive-root $sink directory fails and is named (exit 1)"
  else
    fail "drive-root $sink should fail with exit 1: rc=$RC out=$OUT"
  fi
  if ! grep -q "$dir_case/d/unrelated" <<<"$OUT"; then
    ok "unrelated directory beside $sink is not reported"
  else
    fail "unrelated directory reported beside $sink: $OUT"
  fi
  SINKS="$sink" run msys "$dir_case"
  expect_clean "DRIVE_ROOT_LITTER_IGNORE_SINKS=$sink exempts a deliberate drive-root $sink"
done

mkdir -p "$TMP/sink-extra-upper/c/EV" "$TMP/sink-extra-upper/c/BUILDS" "$TMP/sink-extra-upper/d/.PNPM-STORE"
run msys "$TMP/sink-extra-upper"
if ((RC == 1)) && grep -q "$TMP/sink-extra-upper/c/EV" <<<"$OUT" && grep -q "$TMP/sink-extra-upper/c/BUILDS" <<<"$OUT" && grep -q "$TMP/sink-extra-upper/d/.PNPM-STORE" <<<"$OUT"; then
  ok "uppercase EV, BUILDS, and .PNPM-STORE are detected (case-insensitive match)"
else
  fail "uppercase extra sinks should be detected: rc=$RC out=$OUT"
fi

run msys "$TMP/clean" --check
if ((RC == 2)) && grep -q 'usage' <<<"$OUT"; then
  ok "an unexpected argument is a usage error (exit 2)"
else
  fail "arguments should exit 2: rc=$RC out=$OUT"
fi

test_harness::report
