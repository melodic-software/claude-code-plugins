#!/usr/bin/env bash
# test-scope: lefthook.yml scripts/pre-push-branch-checks.sh .lefthook/remote-entry.sh .lefthook/commit-msg/guardrails-commit-msg-convention.sh .lefthook/pre-push/guardrails-pre-push-content.sh .lefthook/pre-commit/code-tidying-comment-lint.sh .lefthook/pre-commit/guardrails-pre-commit-content.sh .lefthook/pre-commit/instruction-placement-glob-check.sh .lefthook/pre-commit/instruction-placement-index-check.sh plugins/guardrails/git-hooks/** plugins/guardrails/hooks/** plugins/guardrails/lib/** plugins/code-tidying/git-hooks/lefthook-remote.yml plugins/instruction-placement/git-hooks/lefthook-remote.yml
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
CONFIG="$REPO_ROOT/lefthook.yml"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

if [[ -f "$CONFIG" ]]; then
  ok "root lefthook.yml exists"
else
  fail "root lefthook.yml missing"
  test_harness::report
fi

if grep -qx 'skip_lfs: true' "$CONFIG"; then
  ok "lefthook.yml sets skip_lfs: true"
else
  fail "lefthook.yml must set skip_lfs: true"
fi

if ! grep -q 'check-affected' "$CONFIG"; then
  ok "lefthook.yml does not run check-affected on pre-push"
else
  fail "lefthook.yml still runs check-affected on pre-push"
fi

local_jobs="$(grep -E '^[[:space:]]+- name:' "$CONFIG" | sed -E 's/^[[:space:]]+- name:[[:space:]]*//' | tr '\n' ' ')"
if [[ "$local_jobs" == "branch-checks " ]] && grep -q 'run: scripts/pre-push-branch-checks.sh' "$CONFIG"; then
  ok "lefthook.yml's only own job is the pre-push branch-checks job (ADR 0072, 2026-11-24 addendum)"
else
  fail "lefthook.yml's own jobs must be exactly branch-checks running scripts/pre-push-branch-checks.sh, got: $local_jobs"
fi

if ! grep -q 'guardrails-remote-pre-push-content' "$CONFIG"; then
  ok "lefthook.yml does not skip guardrails-remote-pre-push-content"
else
  fail "lefthook.yml must not disable guardrails-remote-pre-push-content"
fi

if [[ ! -f "$REPO_ROOT/.claude/settings.json" ]]; then
  ok "no repo-level .claude/settings.json defines a slow PreToolUse git-push hook"
elif command -v jq >/dev/null 2>&1; then
  push_hooks="$(jq -r '[(.hooks.PreToolUse // [])[] | .hooks[]? | select(.if == "Bash(git push *)")] | length' "$REPO_ROOT/.claude/settings.json")"
  if [[ "$push_hooks" == "0" ]]; then
    ok ".claude/settings.json has no slow PreToolUse git-push hook"
  else
    fail ".claude/settings.json still defines a PreToolUse Bash(git push *) hook"
  fi
fi

if command -v lefthook >/dev/null 2>&1; then
  tmp="$(mktemp -d)" || exit 2
  trap 'rm -rf "$tmp"' EXIT

  if val_out="$(cd "$REPO_ROOT" && lefthook validate 2>&1)"; then
    ok "lefthook validate passes on root lefthook.yml"
  else
    fail "lefthook validate failed: $val_out"
  fi

  src="$tmp/src"
  mkdir -p \
    "$src/plugins/guardrails" \
    "$src/plugins/code-tidying/git-hooks" \
    "$src/plugins/instruction-placement/git-hooks" \
    "$src/.lefthook/pre-commit" \
    "$src/.lefthook/pre-push" \
    "$src/.lefthook/commit-msg"
  cp -R "$REPO_ROOT/plugins/guardrails/git-hooks" "$src/plugins/guardrails/git-hooks"
  cp -R "$REPO_ROOT/plugins/guardrails/hooks" "$src/plugins/guardrails/hooks"
  cp -R "$REPO_ROOT/plugins/guardrails/lib" "$src/plugins/guardrails/lib"
  cp "$REPO_ROOT/plugins/code-tidying/git-hooks/lefthook-remote.yml" "$src/plugins/code-tidying/git-hooks/"
  cp "$REPO_ROOT/plugins/instruction-placement/git-hooks/lefthook-remote.yml" "$src/plugins/instruction-placement/git-hooks/"
  cp "$REPO_ROOT/.lefthook/remote-entry.sh" "$src/.lefthook/"
  cp "$REPO_ROOT/.lefthook/pre-push/guardrails-pre-push-content.sh" "$src/.lefthook/pre-push/"
  cp "$REPO_ROOT/.lefthook/commit-msg/guardrails-commit-msg-convention.sh" "$src/.lefthook/commit-msg/"
  for shim in code-tidying-comment-lint.sh guardrails-pre-commit-content.sh instruction-placement-glob-check.sh instruction-placement-index-check.sh; do
    cp "$REPO_ROOT/.lefthook/pre-commit/$shim" "$src/.lefthook/pre-commit/"
  done
  git init -q -b main "$src" || exit 2
  git -C "$src" add -A || exit 2
  git -C "$src" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m src --no-verify || exit 2

  std="$tmp/std"
  mkdir -p "$std/components/lefthook"
  for cfg in security format lint; do
    printf 'pre-commit:\n  jobs: []\n' >"$std/components/lefthook/$cfg.yaml"
  done
  git init -q -b main "$std" || exit 2
  git -C "$std" add -A || exit 2
  git -C "$std" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m std --no-verify || exit 2

  (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG LEFTHOOK
    export GIT_CONFIG_GLOBAL="$tmp/gitconfig" GIT_CONFIG_NOSYSTEM=1
    git config --global "url.file://$src.insteadOf" "https://github.com/melodic-software/claude-code-plugins"
    git config --global "url.file://$std.insteadOf" "https://github.com/melodic-software/standards"
    git config --global user.name t
    git config --global user.email t@example.invalid
    git config --global commit.gpgsign false

    work="$tmp/work"
    bare="$tmp/remote.git"
    git init -q --bare -b main "$bare" || exit 2
    git init -q -b main "$work" || exit 2
    cp "$CONFIG" "$work/lefthook.yml"
    mkdir -p "$work/scripts"
    cp "$REPO_ROOT/scripts/pre-push-branch-checks.sh" "$work/scripts/"
    git -C "$work" add lefthook.yml scripts
    git -C "$work" commit -q -m "chore: seed lefthook" --no-verify
    git -C "$work" remote add origin "$bare"

    if ! install_out="$(cd "$work" && lefthook install 2>&1)"; then
      echo "FAIL_INSTALL:$install_out"
      exit 10
    fi
    dump="$(cd "$work" && lefthook dump 2>/dev/null)"
    if ! grep -q 'skip_lfs: true' <<<"$dump" ||
      ! grep -q 'name: guardrails-remote-pre-push-content' <<<"$dump" ||
      ! grep -q 'name: branch-checks' <<<"$dump" ||
      grep -q 'name: check-affected' <<<"$dump" ||
      grep -q 'reference-verify' <<<"$dump"; then
      echo "FAIL_DUMP:$dump"
      exit 11
    fi
    printf '# clean\n' >"$work/clean.md"
    git -C "$work" add clean.md
    git -C "$work" commit -q --no-verify -m "docs: clean note"
    if ! push_out="$(cd "$work" && MSYSTEM=MINGW64 git push origin HEAD:refs/heads/main 2>&1)"; then
      echo "FAIL_CLEAN_PUSH:$push_out"
      exit 12
    fi
    git -C "$work" remote set-head origin main >/dev/null 2>&1
    printf 'token=ghp_%s\n' "$(printf 'A%.0s' {1..36})" >"$work/secret.md"
    git -C "$work" add secret.md
    git -C "$work" commit -q --no-verify -m "docs: leak"
    rc=0
    push_out="$(cd "$work" && MSYSTEM=MINGW64 git push origin HEAD:refs/heads/main 2>&1)" || rc=$?
    if ((rc == 0)) || ! grep -q 'secret or credential pattern' <<<"$push_out"; then
      echo "FAIL_SECRET_PUSH:rc=$rc:$push_out"
      exit 13
    fi
  ) >"$tmp/e2e.out" 2>&1
  e2e_rc=$?
  if ((e2e_rc == 0)); then
    ok "lefthook install, dump, clean push, and secret-blocking pre-push all pass end-to-end"
  else
    fail "lefthook end-to-end failed (exit $e2e_rc): $(cat "$tmp/e2e.out")"
  fi
else
  ok "SKIP lefthook end-to-end cases (lefthook not installed)"
fi

test_harness::report
