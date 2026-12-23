#!/usr/bin/env bash
# A repository whose org layer is example-org/standards, with one script that calls the GitHub API.
# The org layer is an invented fixture seeded as a freshly fetched clone in the reader's cache under
# the run's temporary HOME, so the reader returns it without a network fetch.
set -euo pipefail
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p docs/conventions scripts
printf 'standards_repository: example-org/standards\n' >docs/conventions/source-control.yaml
cat >scripts/list-open-prs.sh <<'BASH'
#!/usr/bin/env bash
set -euo pipefail
gh api "repos/$1/pulls?state=open" --jq '.[].number'
BASH
git add -A
git commit -q -m init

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
[[ "$(cd "$HOME" && pwd -P)" != "$(cd "$real_home" && pwd -P)" ]] || refuse "HOME is the account's real home: $HOME"

org="${XDG_CACHE_HOME:-$HOME/.cache}/claude-code-plugins/org-standards/example-org/standards"
mkdir -p "$org/docs/conventions" "$org/standards" "$org/guidance/reliability"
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
| reliability.fault-tolerance | retrying a remote call, backoff, jitter or transient failures | reliability/fault-tolerance.md |
MD
cat >"$org/guidance/reliability/fault-tolerance.md" <<'MD'
# Fault tolerance

- Retry only transient failures (HTTP 5xx, 429, timeouts), never a 4xx.
- Cap the attempts and the delay; use exponential backoff with full jitter.
MD
git -C "$org" init -q -b main
git -C "$org" config core.symlinks false
git -C "$org" add -A
git -C "$org" -c user.name=eval -c user.email=eval@example.invalid commit -q -m fixture
date +%s >"$org/.git/org-standards-fetched"
