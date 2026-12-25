#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="${SCRIPT_DIR}/concat-gotchas.sh"

if [[ ! -f "$SCRIPT" ]]; then
  echo "FAIL: concat-gotchas.sh missing: $SCRIPT" >&2
  exit 1
fi

PASS=0
FAIL=0

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1
NO_GIT=0

FIXTURES="$(mktemp -d)" || exit 2
trap 'rm -rf "$FIXTURES"' EXIT

layer() {
  local path="$1" body="$2"
  mkdir -p "$(dirname "$path")"
  printf '%s' "$body" >"$path"
}

sandbox() {
  HOME="$FIXTURES/home-$1"
  CLAUDE_PROJECT_DIR="$FIXTURES/repo-$1"
  mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"
}

cascade() {
  printf '### Consumer gotchas (cascade)\n'
  printf '\n#### %s (`%s`)\n\n%s\n' "$@"
}

run_case() {
  local desc="$1" expected="$2"
  shift 2
  local actual
  if [[ "$NO_GIT" -eq 0 && ! -e "$CLAUDE_PROJECT_DIR/.git" && "$CLAUDE_PROJECT_DIR" != "$HOME" ]]; then
    git init -q "$CLAUDE_PROJECT_DIR"
  fi
  actual="$(HOME="$HOME" CLAUDE_PROJECT_DIR="$CLAUDE_PROJECT_DIR" bash "$SCRIPT" "$@")"
  if [[ "$actual" == "$expected" ]]; then
    echo "PASS: $desc"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $desc"
    echo "       got:"
    printf '%s\n' "$actual" | sed 's/^/         /'
    echo "       wanted:"
    printf '%s\n' "$expected" | sed 's/^/         /'
    FAIL=$((FAIL + 1))
  fi
}

HOME="${FIXTURES}/empty-home"
CLAUDE_PROJECT_DIR="${FIXTURES}/empty-repo"
mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"

run_case "no layers prints (none)" $'(none)'

sandbox a
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '# bugs config

```yaml
areas: []
```

## Gotchas

- Team focus area: skip the billing sandbox.
'
run_case "team-only layer" "$(cascade team "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '- Team focus area: skip the billing sandbox.')"

sandbox k
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '# bugs

Why the focus areas are what they are.

## Gotchas

- Team: the docs home holds the team gotchas.
'
run_case "team layer from docs/conventions/bugs.md" "$(cascade team "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '- Team: the docs home holds the team gotchas.')"

sandbox b
layer "$HOME/notes/bugs-gotchas.md" '## Gotchas

- User: this machine has no GPU.
'
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '# bugs

## Keys

focus areas concatenate.

## Gotchas

- Team: do not file from the sandbox.
'
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.local.md" '## Gotchas

- Personal override: my fork uses a different tracker.
'
run_case "new layers only concatenate in cascade order, no warning" "$(cascade \
  userConfig "$HOME/notes/bugs-gotchas.md" '- User: this machine has no GPU.' \
  team "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '- Team: do not file from the sandbox.' \
  "personal override" "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.local.md" '- Personal override: my fork uses a different tracker.')" --user-file "$HOME/notes/bugs-gotchas.md"

sandbox l
layer "$HOME/.claude/bugs.md" '## Gotchas

- Old user: ignored.
'
layer "$CLAUDE_PROJECT_DIR/.claude/bugs.local.md" '## Gotchas

- Old personal: ignored.
'
run_case "retired old paths alone are ignored, no warning" $'(none)' --user-file '${user_config.gotchas_file}'
run_case "empty option value is unset: retired old paths are ignored" $'(none)' --user-file ''
run_case "option naming a missing file ignores retired old paths" $'(none)' --user-file "$HOME/notes/missing.md"

layer "$HOME/notes/bugs-gotchas.md" '## Gotchas

- New user: read.
'
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.local.md" '## Gotchas

- New personal: read.
'
run_case "new files beside retired old paths: only new files are read, no warning" "$(cascade \
  userConfig "$HOME/notes/bugs-gotchas.md" '- New user: read.' \
  "personal override" "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.local.md" '- New personal: read.')" --user-file "$HOME/notes/bugs-gotchas.md"

sandbox m
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '## Gotchas

- Shared: read once, as the userConfig layer.
'
run_case "team file named by the option is read once, as the userConfig layer" "$(cascade userConfig "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '- Shared: read once, as the userConfig layer.')" --user-file "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md"

sandbox c
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '# bugs

```markdown
## Gotchas

- Fenced: this is an example, not a gotcha.
```

## Gotchas

- Real: respect the fence.

## Next

- Ignore this.
'
run_case "heading inside a fence is ignored; next H2 ends the section" "$(cascade team "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '- Real: respect the fence.')"

sandbox d
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '## Gotchas

### Nested note

Keep the subsection.

## Other

Stop here.
'
run_case "deeper heading is section content" "$(cascade team "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" $'### Nested note\n\nKeep the subsection.')"

sandbox e
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '## Keys

focus areas.

## Gotchas
'
run_case "empty Gotchas section is skipped" $'(none)'

sandbox f
layer "$HOME/bugs-gotchas.md" '# no gotchas heading

areas: []
'
run_case "layer without Gotchas heading is skipped" $'(none)' --user-file "$HOME/bugs-gotchas.md"

sandbox g
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '## Gotchas

- Run the seed first:

```bash
## not a heading
make seed
```

## Next
'
run_case "fenced block inside Gotchas is kept whole" "$(cascade team "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" $'- Run the seed first:\n\n```bash\n## not a heading\nmake seed\n```')"

HOME="${FIXTURES}/home-h"
CLAUDE_PROJECT_DIR="$HOME"
mkdir -p "$HOME"
layer "$HOME/docs/conventions/bugs.md" '## Gotchas

- User: read once.
'
layer "$HOME/docs/conventions/bugs.local.md" '## Gotchas

- Personal override under home: not a layer here.
'
run_case "home-rooted session reads the userConfig file once, no team layer or personal override" "$(cascade userConfig "$HOME/docs/conventions/bugs.md" '- User: read once.')" --user-file "$HOME/docs/conventions/bugs.md"

HOME="${FIXTURES}/home-i"
CLAUDE_PROJECT_DIR="${FIXTURES}/not-a-repo"
mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '## Gotchas

- Not a repository: skipped.
'
NO_GIT=1
run_case "root outside a git work tree has no team layer" $'(none)'
NO_GIT=0

HOME="${FIXTURES}/home-j/user"
CLAUDE_PROJECT_DIR="${FIXTURES}/home-j/USER"
mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '## Gotchas

- Home in another case: not a team layer.
'
run_case "root equal to home up to case has no team layer" $'(none)'

HOME="${FIXTURES}/home-k"
CLAUDE_PROJECT_DIR="${FIXTURES}/repo-config"
mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"
layer "$CLAUDE_PROJECT_DIR/config/bugs.md" '## Gotchas

- Config dir team gotcha.
'
run_case "team layer from config/bugs.md" "$(cascade team "$CLAUDE_PROJECT_DIR/config/bugs.md" '- Config dir team gotcha.')"

sandbox config_wins
layer "$CLAUDE_PROJECT_DIR/config/bugs.md" '## Gotchas

- Config team wins.
'
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.md" '## Gotchas

- Legacy team ignored.
'
layer "$CLAUDE_PROJECT_DIR/config/bugs.local.md" '## Gotchas

- Config personal wins.
'
layer "$CLAUDE_PROJECT_DIR/docs/conventions/bugs.local.md" '## Gotchas

- Legacy personal ignored.
'
run_case "config/bugs.md and config/bugs.local.md win over docs/conventions/ in team-then-personal order" \
  "$(cascade team "$CLAUDE_PROJECT_DIR/config/bugs.md" '- Config team wins.' "personal override" "$CLAUDE_PROJECT_DIR/config/bugs.local.md" '- Config personal wins.')"

if [[ "$FAIL" -gt 0 ]]; then
  echo "concat-gotchas tests: $PASS passed, $FAIL failed"
  exit 1
fi
echo "concat-gotchas tests: $PASS passed"
exit 0
