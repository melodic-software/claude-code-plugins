#!/usr/bin/env bash
# test-scope: lefthook.yml scripts/pre-push-branch-checks.sh .lefthook/remote-entry.sh .lefthook/commit-msg/guardrails-commit-msg-convention.sh .lefthook/pre-push/guardrails-pre-push-content.sh .lefthook/pre-commit/code-tidying-comment-lint.sh .lefthook/pre-commit/guardrails-pre-commit-content.sh .lefthook/pre-commit/instruction-placement-glob-check.sh .lefthook/pre-commit/instruction-placement-index-check.sh plugins/guardrails/git-hooks/** plugins/guardrails/hooks/** plugins/guardrails/lib/** plugins/code-tidying/git-hooks/lefthook-remote.yml plugins/instruction-placement/git-hooks/lefthook-remote.yml scripts/plugin-bundles.d/contracts.txt
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
CONFIG="$REPO_ROOT/lefthook.yml"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=lib/standards-cache.sh
. "$SELF_DIR/lib/standards-cache.sh" || exit 2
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
if [[ "$local_jobs" == "prepare-shared-files branch-checks " ]] &&
  grep -q 'run: sh scripts/prepare-shared-files.sh' "$CONFIG" &&
  grep -q 'run: scripts/pre-push-branch-checks.sh' "$CONFIG"; then
  ok "lefthook.yml prepares shared files and runs branch checks"
else
  fail "lefthook.yml's own jobs must prepare shared files and run branch checks, got: $local_jobs"
fi

if ! grep -q 'standards-pre-push-content' "$CONFIG" && ! grep -q 'guardrails-remote-pre-push-content' "$CONFIG"; then
  ok "lefthook.yml does not skip standards-pre-push-content"
else
  fail "lefthook.yml must not disable standards-pre-push-content"
fi

standards_configs="$(standards_cache::remote_configs "$CONFIG")"
if [[ "$standards_configs" == components/lefthook/default.yaml ]]; then
  ok "lefthook.yml takes every standards job from default.yaml alone"
else
  fail "lefthook.yml: remotes must list components/lefthook/default.yaml and no other standards file, got: ${standards_configs//$'\n'/ }. Fix: list only default.yaml, which loads the other files. Not a fix: listing one of them beside it, which runs its jobs twice."
fi

pre_commit="$(awk '/^pre-commit:/ { on = 1; next } /^[^ #]/ { on = 0 } on' "$CONFIG")"
if grep -qE '^  parallel:[[:space:]]*true$' <<<"$pre_commit" && ! grep -qE '^  piped:' <<<"$pre_commit"; then
  ok "lefthook.yml runs the secret scan beside the format and lint jobs (pre-commit parallel: true, not piped)"
else
  fail "lefthook.yml: pre-commit must set parallel: true and no piped, so that the secret scan runs beside the format and lint jobs. Fix: replace piped: with parallel: true; the shared pipeline itself keeps formatters before linters. Not a fix: leaving both keys out, which runs the jobs one after another."
fi

left_to_ci="$(standards_cache::exclude_tags "$CONFIG" | grep -vx $'pre-commit\tstandards-comment-lint' | tr '\t\n' ' ,')"
if [[ -z "$left_to_ci" ]]; then
  ok "lefthook.yml leaves no job but the comment lint to CI"
else
  fail "lefthook.yml: exclude_tags also leaves these to CI: $left_to_ci Fix: take them out of exclude_tags; if a hook is then over its budget, make its slowest entry faster (scripts/check-git-hook-time-budget.sh names it). Not a fix: allowing another name in this test, unless the owner moved that check to CI."
fi

if ! grep -q 'claude-code-plugins' "$CONFIG"; then
  ok "lefthook.yml does not reference claude-code-plugins as a remote"
else
  fail "lefthook.yml still references claude-code-plugins as a remote"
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

  std="$tmp/std"
  mkdir -p \
    "$std/components/lefthook" \
    "$std/plugins/guardrails" \
    "$std/.lefthook/pre-commit" \
    "$std/.lefthook/pre-push" \
    "$std/.lefthook/commit-msg"
  printf 'extends:\n  - guardrails-hooks.yaml\n' >"$std/components/lefthook/default.yaml"
  guardrails_src="$REPO_ROOT/plugins/guardrails"
  if [[ -f "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" ]] &&
    bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
    guardrails_entry="$(bash "$REPO_ROOT/scripts/ensure-assembled-plugins.sh" --resolve plugins/guardrails/git-hooks/pre-push-content.sh)" || exit 2
    guardrails_src="${guardrails_entry%/git-hooks/pre-push-content.sh}"
  fi
  cp -R "$guardrails_src/git-hooks" "$std/plugins/guardrails/git-hooks"
  cp -R "$guardrails_src/hooks" "$std/plugins/guardrails/hooks"
  cp -R "$guardrails_src/lib" "$std/plugins/guardrails/lib"
  mkdir -p "$std/lib/git-hooks"
  cp "$REPO_ROOT/lib/git-hooks/check-lib.sh" "$std/lib/git-hooks/"
  cp "$REPO_ROOT/lib/hook-json.sh" "$REPO_ROOT/lib/hook-stdin.sh" "$REPO_ROOT/lib/hook-git.sh" "$REPO_ROOT/lib/hook-path.sh" "$REPO_ROOT/lib/resolve-convention-pattern.sh" "$std/lib/"
  cp "$REPO_ROOT/.lefthook/remote-entry.sh" "$std/.lefthook/"
  cp "$REPO_ROOT/.lefthook/pre-push/guardrails-pre-push-content.sh" "$std/.lefthook/pre-push/standards-pre-push-content.sh"
  cat >"$std/components/lefthook/guardrails-hooks.yaml" <<'EOF'
pre-push:
  jobs:
    - name: standards-pre-push-content
      script: standards-pre-push-content.sh
      runner: sh
      use_stdin: true
EOF
  git init -q -b main "$std" || exit 2
  git -C "$std" add -A || exit 2
  git -C "$std" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m std --no-verify || exit 2

  (
    unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG LEFTHOOK
    export GIT_CONFIG_GLOBAL="$tmp/gitconfig" GIT_CONFIG_NOSYSTEM=1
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
      ! grep -q 'name: standards-pre-push-content' <<<"$dump" ||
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
elif [[ "${GUARDRAILS_REQUIRE_LEFTHOOK:-}" == 1 ]]; then
  fail "scripts/lefthook-config.test.sh: lefthook is not on PATH, so the end-to-end cases cannot run. Fix: give this suite the lefthook toolchain in scripts/lib/suite-toolchains.sh, or install lefthook if you run it yourself. Not a fix: unsetting GUARDRAILS_REQUIRE_LEFTHOOK"
else
  ok "SKIP lefthook end-to-end cases (lefthook not installed)"
fi

test_harness::report
