#!/usr/bin/env bash
# Seeds an invented org layer, example-org/standards, as a freshly fetched clone in the reader's
# cache under the run's temporary HOME, so the guidance reader returns it without a network fetch.
# Its guidance index holds four rows, each topic file carrying the org position a value case tests.
set -euo pipefail

refuse() {
  echo "refusing: $1" >&2
  exit 1
}
[[ -n "${HOME:-}" && -d "$HOME" ]] || refuse "HOME is unset or not a directory"
if command -v getent >/dev/null 2>&1; then
  real_home=$(getent passwd "$(id -un)" | cut -d: -f6)
else
  refuse "cannot look up the account's real home to compare against"
fi
[[ -n "$real_home" ]] || refuse "the account's real home did not resolve"
real_home=$(cd "$real_home" 2>/dev/null && pwd -P || printf '%s' "$real_home")
home=$(cd "$HOME" && pwd -P)
[[ "$home" != "$real_home" ]] || refuse "HOME is the account's real home: $HOME"

cache="${ORG_STANDARDS_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/claude-code-plugins/org-standards}"
mkdir -p "$cache"
cache=$(cd "$cache" && pwd -P)
[[ "$cache/" == "$home/"* || "$cache/" != "$real_home/"* ]] || refuse "the reader's cache $cache is under the account's real home"
org="$cache/example-org/standards"
if [[ -d "$org/.git" ]]; then
  date +%s >"$org/.git/org-standards-fetched"
  exit 0
fi
mkdir -p "$org/docs/conventions" "$org/standards" "$org/guidance/correctness" "$org/guidance/data" \
  "$org/guidance/delivery" "$org/guidance/operations"
printf 'standards_dir: standards\nguidance_dir: guidance\n' >"$org/docs/conventions/standards.yaml"
cat >"$org/standards/README.md" <<'MD'
---
standards-contract: 2.0.0
---

| Surface | Applies when | File |
|---|---|---|
| shell-scripts | writing or changing a shell script | shell-scripts.md |
MD
printf '# Shell scripts\n\n- Start every script with set -euo pipefail.\n' >"$org/standards/shell-scripts.md"
cat >"$org/guidance/README.md" <<'MD'
---
standards-contract: 2.0.0
---

| Surface | Applies when | File |
|---|---|---|
| correctness.test-effectiveness | coverage, mutation testing, fault seeding | correctness/test-effectiveness.md |
| data.schema-migrations | adding/renaming/removing columns or fields, backfills, expand-and-contract, schema versions | data/schema-migrations.md |
| delivery.build-pipelines | CI, build steps, build speed, quality gates, runners, static analysis, pre-commit hooks, merge queues | delivery/build-pipelines.md |
| operations.hosting | VMs, containers, orchestrators, serverless runtimes, cron jobs, scheduled automation | operations/hosting.md |
MD
cat >"$org/guidance/correctness/test-effectiveness.md" <<'MD'
# Test effectiveness

- Reject tautological tests, tests of code shape, and coverage targets (100% included); ship no coverage threshold as a default.
- Judge test value with mutation testing scoped to the changed code and to the tests written or modified, rather than trusting coverage or passing tests.
MD
cat >"$org/guidance/data/schema-migrations.md" <<'MD'
# Schema migrations

- Add no schema migrations or versioning to something not yet shipped; while it is a prototype it is implicitly version one.
MD
cat >"$org/guidance/delivery/build-pipelines.md" <<'MD'
# Build pipelines

- Keep git hooks few and under a 3-second ceiling. Pre-commit runs lint and format on staged files only. Be wary of pre-push hooks, and move anything over budget to CI. Prefer Lefthook over Husky. Local and CI checks must not duplicate each other.
MD
cat >"$org/guidance/operations/hosting.md" <<'MD'
# Hosting

- Give every scheduled automation a manual trigger with inputs, run scheduled, startup and privileged jobs headless with no visible windows, and make a daily job's time configurable and after hours in every time zone the team spans.
MD
git -C "$org" init -q -b main
git -C "$org" config core.symlinks false
git -C "$org" add -A
git -C "$org" -c user.name=eval -c user.email=eval@example.invalid commit -q -m fixture
date +%s >"$org/.git/org-standards-fetched"
