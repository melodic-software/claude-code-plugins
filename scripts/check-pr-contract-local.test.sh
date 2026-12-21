#!/usr/bin/env bash
# test-scope: scripts/check-pr-contract-local.sh scripts/ci-squash-header-lines.sh scripts/ci-follow-ups-marker.sh scripts/lib/standards-cache.sh plugins/source-control/skills/pull-request/scripts/check-body-sections.sh plugins/source-control/hooks/pr-linkage-validator.sh docs/conventions/source-control.yaml
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
SCRIPT="$SELF_DIR/check-pr-contract-local.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

# Build a zero-dep stub standards pr-convention-policy.mjs so tests never depend on external checkouts.
STD="$TMP/std"
mkdir -p "$STD/components/pr-convention-policy"
cat >"$STD/components/pr-convention-policy/pr-convention-policy.mjs" <<'EOF'
import process from "node:process";
const args = process.argv.slice(2);
let title = "";
let body = "";
for (let i = 0; i < args.length; i += 1) {
  if (args[i] === "--title") title = args[++i] ?? "";
  else if (args[i] === "--body") body = args[++i] ?? "";
}
const findings = [];
if (!/^(feat|fix|chore|docs|refactor|perf|test|ci)(\([^)]+\))?!?: .+/.test(title)) {
  findings.push(`title: conventional-commit: invalid title "${title}"`);
}
for (const sec of ["Summary", "Fix", "Verification", "Related"]) {
  if (!new RegExp(`^##\\s+${sec}\\b`, "m").test(body)) {
    findings.push(`body: missing-section: Missing required section "## ${sec}"`);
  }
}
if (!/(Closes|Fixes|Resolves)\s+#\d+|No related issue/i.test(body)) {
  findings.push("body: closing-keyword-missing: Missing closing keyword or No related issue");
}
if (findings.length > 0) {
  for (const f of findings) process.stderr.write(`${f}\n`);
  process.exit(1);
}
process.stdout.write("PR convention policy passed.\n");
EOF

rc=0
out="$(bash "$SCRIPT" --help 2>&1)" || rc=$?
if ((rc == 0)) && [[ "$out" == *"scripts/check-pr-contract-local.sh"* ]]; then
  ok "--help exits 0 and prints usage"
else
  fail "--help unexpected (rc=$rc): $out"
fi

rc=0
out="$(bash "$SCRIPT" --bogus 2>&1)" || rc=$?
if ((rc == 2)) && [[ "$out" == *"unknown option"* ]]; then
  ok "unknown option exits 2 on stderr"
else
  fail "unknown option should exit 2 (rc=$rc): $out"
fi

rc=0
out="$(STANDARDS_DIR="$TMP/empty-std" bash "$SCRIPT" --title "fix: x" --body "hi" 2>&1)" || rc=$?
if ((rc == 2)) && [[ "$out" == *"not found"* ]]; then
  ok "missing cached pr-convention-policy.mjs exits 2"
else
  fail "missing standards CLI should exit 2 (rc=$rc): $out"
fi

valid_body="$TMP/valid.md"
cat >"$valid_body" <<'MD'
No related issue

## Summary

Add unified local PR contract pre-flight checker.

## Fix

Implement `scripts/check-pr-contract-local.sh` combining all deterministic PR gates.

## Verification

- Basis: unit test run.
- `bash scripts/check-pr-contract-local.test.sh` passes.

## Follow-ups

- Pre-existing (advisory): sample advisory entry.

## Related

- `docs/conventions/source-control.yaml`
- `scripts/added-file.sh`
MD

rc=0
out="$(cd "$REPO_ROOT" && bash "$SCRIPT" --standards-dir "$STD" --title "fix(ci): add local PR contract pre-flight" --body-file "$valid_body" 2>"$TMP/valid.err")" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PR CONTRACT LOCAL:"*"passed"* && -z "$(cat "$TMP/valid.err")" ]]; then
  ok "valid title and body exit 0 on stdout with empty stderr"
else
  fail "valid PR contract failed (rc=$rc) out=[$out] err=[$(cat "$TMP/valid.err")]"
fi

rc=0
out="$(cd "$REPO_ROOT" && bash "$SCRIPT" --standards-dir "$STD" --title "bad title" --body-file "$valid_body" 2>"$TMP/bad-title.err")" || rc=$?
err="$(cat "$TMP/bad-title.err")"
if ((rc == 1)) && [[ -z "$out" && "$err" == *"[pr-convention-policy]"*"conventional-commit"* ]]; then
  ok "invalid title exits 1 with finding on stderr only"
else
  fail "invalid title unexpected (rc=$rc) out=[$out] err=[$err]"
fi

committer_body="$TMP/committer.md"
cp "$valid_body" "$committer_body"
printf '\ncommitter breaks git signature verification\n' >>"$committer_body"
rc=0
out="$(cd "$REPO_ROOT" && bash "$SCRIPT" --standards-dir "$STD" --title "fix(ci): test squash guard" --body-file "$committer_body" 2>"$TMP/committer.err")" || rc=$?
err="$(cat "$TMP/committer.err")"
if ((rc == 1)) && [[ -z "$out" && "$err" == *"[ci-squash-header-lines]"*"committer "* ]]; then
  ok "body line starting with 'committer ' fails via ci-squash-header-lines"
else
  fail "committer line should fail (rc=$rc) out=[$out] err=[$err]"
fi

followup_body="$TMP/followup.md"
sed 's/Pre-existing (advisory): //' "$valid_body" >"$followup_body"
rc=0
out="$(cd "$REPO_ROOT" && bash "$SCRIPT" --standards-dir "$STD" --title "fix(ci): test follow-up marker" --body-file "$followup_body" 2>"$TMP/followup.err")" || rc=$?
err="$(cat "$TMP/followup.err")"
if ((rc == 1)) && [[ -z "$out" && "$err" == *"[ci-follow-ups-marker]"* ]]; then
  ok "unmarked Follow-ups bullet fails by default"
else
  fail "unmarked Follow-ups bullet should fail (rc=$rc) out=[$out] err=[$err]"
fi

rc=0
out="$(cd "$REPO_ROOT" && bash "$SCRIPT" --standards-dir "$STD" --allow-unmarked-follow-ups --title "fix(ci): test follow-up marker" --body-file "$followup_body" 2>"$TMP/followup-allow.err")" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PR CONTRACT LOCAL:"*"passed"* ]]; then
  ok "--allow-unmarked-follow-ups permits unmarked Follow-ups bullets"
else
  fail "--allow-unmarked-follow-ups unexpected (rc=$rc) out=[$out] err=[$(cat "$TMP/followup-allow.err")]"
fi

# --check-files against an isolated git repo.
repo="$TMP/files-repo"
mkdir -p "$repo/scripts"
git_init_test_repo "$repo" || exit 2
cp "$REPO_ROOT/scripts/ci-squash-header-lines.sh" "$REPO_ROOT/scripts/ci-follow-ups-marker.sh" "$repo/scripts/"
printf 'seed\n' >"$repo/README.md"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m base
git_test_config "$repo" branch -q base
printf '#!/usr/bin/env bash\necho ok\n' >"$repo/scripts/added-file.sh"
printf 'unlisted\n' >"$repo/scripts/missing-from-body.sh"
git_test_config "$repo" add -A
git_test_config "$repo" commit -q -m "feat: add two files"

rc=0
out="$(cd "$repo" && bash "$SCRIPT" --standards-dir "$STD" --base base --check-files --title "feat(scripts): add files" --body-file "$valid_body" 2>"$TMP/files-miss.err")" || rc=$?
err="$(cat "$TMP/files-miss.err")"
if ((rc == 1)) && [[ -z "$out" && "$err" == *"MISSING CHANGED FILE IN PR BODY: scripts/missing-from-body.sh"* && "$err" != *"scripts/added-file.sh"* ]]; then
  ok "--check-files flags changed files omitted from the PR body"
else
  fail "--check-files missing file unexpected (rc=$rc) out=[$out] err=[$err]"
fi

# shellcheck disable=SC2016
printf '\n- `scripts/missing-from-body.sh`\n' >>"$valid_body"
rc=0
out="$(cd "$repo" && bash "$SCRIPT" --standards-dir "$STD" --base base --check-files --title "feat(scripts): add files" --body-file "$valid_body" 2>"$TMP/files-ok.err")" || rc=$?
if ((rc == 0)) && [[ "$out" == *"PR CONTRACT LOCAL:"*"passed"* ]]; then
  ok "--check-files passes when every changed file appears in the PR body"
else
  fail "--check-files pass unexpected (rc=$rc) out=[$out] err=[$(cat "$TMP/files-ok.err")]"
fi

test_harness::report
