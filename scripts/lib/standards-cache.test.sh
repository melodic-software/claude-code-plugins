#!/usr/bin/env bash
# test-scope: scripts/lib/standards-cache.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh" || exit 2
# shellcheck source=standards-cache.sh
. "$SELF_DIR/standards-cache.sh" || exit 2

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

std="$TMP/std"
mkdir -p "$std/components/policy-ratchets"
: >"$std/components/policy-ratchets/check-policy-ratchets.mjs"

if got="$(STANDARDS_DIR="$std" standards_cache::dir "$TMP" "components/policy-ratchets/check-policy-ratchets.mjs")" && [[ "$got" == "$std" ]]; then
  ok "dir honors STANDARDS_DIR when required path exists"
else
  fail "dir should return STANDARDS_DIR, got: ${got:-<empty>}"
fi

if STANDARDS_DIR="$std" standards_cache::dir "$TMP" "components/missing.mjs" >/dev/null 2>&1; then
  fail "dir should fail when required path is missing under STANDARDS_DIR"
else
  ok "dir fails cleanly when required path is missing under STANDARDS_DIR"
fi

if STANDARDS_DIR="" standards_cache::dir "$TMP" >/dev/null 2>&1; then
  fail "dir should fail when STANDARDS_DIR is explicitly empty"
else
  ok "dir does not fall back when STANDARDS_DIR is explicitly empty"
fi

repo="$TMP/repo"
mkdir -p "$repo"
git init -q -b main "$repo" || exit 2
mkdir -p "$repo/.git/info/lefthook-remotes/standards-main/components/lefthook"
: >"$repo/.git/info/lefthook-remotes/standards-main/components/lefthook/lint-grouped.yaml"
if got="$(unset STANDARDS_DIR && standards_cache::dir "$repo" "components/lefthook/lint-grouped.yaml")" &&
  [[ "$got" == *"/.git/info/lefthook-remotes/standards-main" ]]; then
  ok "dir falls back to git common-dir lefthook-remotes/standards-main"
else
  fail "dir should find lefthook-remotes/standards-main, got: ${got:-<empty>}"
fi

cat >"$TMP/lefthook.yml" <<'YAML'
remotes:
  - git_url: https://github.com/melodic-software/standards
    ref: main
    configs:
      - components/lefthook/security.yaml
      - components/lefthook/format-grouped.yaml  # grouped
      - "components/lefthook/lint-grouped.yaml"
  - git_url: https://github.com/other/repo
    configs:
      - other/ignored.yaml
pre-commit:
  piped: true
YAML
got="$(standards_cache::remote_configs "$TMP/lefthook.yml")"
want=$'components/lefthook/security.yaml\ncomponents/lefthook/format-grouped.yaml\ncomponents/lefthook/lint-grouped.yaml'
if [[ "$got" == "$want" ]]; then
  ok "remote_configs extracts only standards remote config paths without comments or quotes"
else
  fail "remote_configs mismatch: got [$got] want [$want]"
fi

globs=$'*.{ts,js,json}\036**/*.{ts,js,json}'
excludes=$'**/package-lock.json'
filtered="$(printf '%s\n' "index.ts" "src/app.js" "src/package-lock.json" "README.md" "a/b/c.json" |
  standards_cache::filter_paths "$globs" "$excludes")"
want_filtered=$'index.ts\nsrc/app.js\na/b/c.json'
if [[ "$filtered" == "$want_filtered" ]]; then
  ok "filter_paths matches doublestar + brace globs and applies excludes"
else
  fail "filter_paths mismatch: got [$filtered] want [$want_filtered]"
fi

paths=$'a.sh\nb/c.sh\n\nb/d.md'
filtered="$(standards_cache::filter_paths "" "" <<<"$paths")"
if [[ "$filtered" == $'a.sh\nb/c.sh\nb/d.md' ]]; then
  ok "filter_paths keeps every non-empty path when both glob lists are empty"
else
  fail "filter_paths with no globs mismatch: got [$filtered]"
fi

filtered="$(standards_cache::filter_paths $'\036**/*.sh' "" <<<"$paths")"
if [[ "$filtered" == $'a.sh\nb/c.sh' ]]; then
  ok "filter_paths skips an empty list entry and applies includes without excludes"
else
  fail "filter_paths include-only mismatch: got [$filtered]"
fi

filtered="$(standards_cache::filter_paths "" $'*.md\036b/*.sh' <<<"$paths")"
if [[ "$filtered" == $'a.sh\nb/d.md' ]]; then
  ok "filter_paths applies every exclude without includes"
else
  fail "filter_paths exclude-only mismatch: got [$filtered]"
fi

cat >"$TMP/other-remotes.yml" <<'YAML'
remotes:
  - configs:
      # named before its remote
      - components/lefthook/first.yaml
    git_url: https://github.com/melodic-software/standards
  - git_url: https://github.com/melodic-software/standards
    configs: [components/lefthook/flow.yaml]
  - {git_url: https://github.com/melodic-software/standards, configs: [components/lefthook/map.yaml]}
  - ref: main
    git_url: "https://example.invalid/hooks"
    configs:
      - one.yaml
      - two.yaml
pre-commit:
  jobs:
    - run: echo git_url
YAML
same() {
  local what=$1 got=$2 want=$3
  if [[ "$got" == "$want" ]]; then ok "$what"; else fail "$what: got [$got] want [$want]"; fi
}
same "other_remotes prints each remote that is not standards, once" \
  "$(standards_cache::other_remotes "$TMP/other-remotes.yml")" https://example.invalid/hooks
same "remote_configs reads configs listed before git_url" \
  "$(standards_cache::remote_configs "$TMP/other-remotes.yml")" components/lefthook/first.yaml
same "unread_remotes prints each standards remote whose configs it cannot read" \
  "$(standards_cache::unread_remotes "$TMP/other-remotes.yml")" \
  $'https://github.com/melodic-software/standards\na remote with no readable git_url'
printf '%s\n' 'remotes: [{git_url: https://github.com/melodic-software/standards}]' 'pre-commit:' >"$TMP/flow.yml"
same "unread_remotes reports a remotes section written on one line" \
  "$(standards_cache::unread_remotes "$TMP/flow.yml")" "a remote with no readable git_url"
same "unread_remotes prints nothing for a file it reads in full" \
  "$(standards_cache::unread_remotes "$TMP/lefthook.yml")" ""

cat >"$TMP/exclude.yml" <<'YAML'
pre-commit:
  exclude_tags:
    - one  # slow
    # a comment inside the list

    - "two"
  jobs:
    - name: not-excluded
pre-push:
  exclude_tags: [three, 'four']
YAML
same "exclude_tags reads past comments and blank lines, in block and flow lists, with the hook of each name" \
  "$(standards_cache::exclude_tags "$TMP/exclude.yml")" $'pre-commit\tone\npre-commit\ttwo\npre-push\tthree\npre-push\tfour'

test_harness::report
