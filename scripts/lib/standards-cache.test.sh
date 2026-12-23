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

cat >"$TMP/jobs.yml" <<'YAML'
pre-commit:
  exclude_tags: [slow-a, "slow b"] # local only
  jobs:
    - name: outer
      group:
        piped: true
        jobs:
          - name: fmt
            script: fmt.sh
            runner: sh
            args: "{staged_files}"
            glob:
              - "*.go" # root
              - "**/*.go"
            exclude: "vendor/**"
          - run: make lint
pre-push:
  exclude_tags:
    - slow-c
commit-msg:
  jobs:
    - name: ignored
      script: ignored.sh
YAML
got="$(standards_cache::exclude_tags "$TMP/jobs.yml")"
want=$'pre-commit\tslow-a\npre-commit\tslow\npre-commit\tb\npre-push\tslow-c'
if [[ "$got" == "$want" ]]; then
  ok "exclude_tags prints each tag with its event, from flow and block lists"
else
  fail "exclude_tags mismatch: got [$got] want [$want]"
fi
got="$(standards_cache::jobs cfg "$TMP/jobs.yml" | tr '\036\037' ';|')"
want='cfg|pre-commit|fmt|sh|script|fmt.sh|cfg:outer|1|0|{staged_files}|*.go;**/*.go|vendor/**
cfg|pre-commit|make lint||run|make lint|cfg:outer|1|0|||'
if [[ "$got" == "$want" ]]; then
  ok "jobs prints one record per pre-commit or pre-push job, with its group, globs and excludes"
else
  fail "jobs mismatch: got [$got] want [$want]"
fi

test_harness::report
