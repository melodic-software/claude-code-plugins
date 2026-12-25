#!/usr/bin/env bash
# test-scope: scripts/lib/standards-cache.sh scripts/lib/standards-cache-*.awk
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh" || exit 2
# shellcheck source=standards-cache.sh
. "$SELF_DIR/standards-cache.sh" || exit 2

same() {
  local what=$1 got=$2 want=$3
  if [[ "$got" == "$want" ]]; then ok "$what"; else fail "$what: got [$got] want [$want]"; fi
}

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
same "remote_configs extracts only standards remote config paths without comments or quotes" \
  "$(standards_cache::remote_configs "$TMP/lefthook.yml")" \
  $'components/lefthook/security.yaml\ncomponents/lefthook/format-grouped.yaml\ncomponents/lefthook/lint-grouped.yaml'

globs=$'*.{ts,js,json}\036**/*.{ts,js,json}'
excludes=$'**/package-lock.json'
paths=$'index.ts\nsrc/app.js\nsrc/package-lock.json\nREADME.md\na/b/c.json'
same "filter_paths matches doublestar + brace globs and applies excludes" \
  "$(standards_cache::filter_paths "$globs" "$excludes" <<<"$paths")" $'index.ts\nsrc/app.js\na/b/c.json'

paths=$'Dockerfile\napp.dockerfile\nsrc/Dockerfile.dev\nsrc/readme.md'
same "filter_paths reads a wildcard inside a brace group as a wildcard" \
  "$(standards_cache::filter_paths '**/{Dockerfile,Dockerfile.*,*.dockerfile}' "" <<<"$paths")" $'Dockerfile\napp.dockerfile\nsrc/Dockerfile.dev'

paths=$'a.sh\nb/c.sh\n\nb/d.md'
same "filter_paths keeps every non-empty path when both glob lists are empty" \
  "$(standards_cache::filter_paths "" "" <<<"$paths")" $'a.sh\nb/c.sh\nb/d.md'
same "filter_paths skips an empty list entry and applies includes without excludes" \
  "$(standards_cache::filter_paths $'\036**/*.sh' "" <<<"$paths")" $'a.sh\nb/c.sh'
same "filter_paths applies every exclude without includes" \
  "$(standards_cache::filter_paths "" $'*.md\036b/*.sh' <<<"$paths")" $'a.sh\nb/d.md'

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

slices="$TMP/slices"
mkdir -p "$slices/nested"
cat >"$slices/secrets.yaml" <<'YAML'
pre-commit:
  jobs:
    - name: secret-scan
      script: secrets.sh
YAML
cat >"$slices/pipeline.yaml" <<'YAML'
extends: [nested/commit-message.yaml]
pre-commit:
  jobs:
    - name: pipeline
      group:
        piped: true
        jobs:
          - name: format
            group:
              parallel: true
              jobs:
                - name: format-shell
                  script: format-shell.sh
YAML
printf '%s\n' 'pre-push:' '  jobs:' '    - name: scan' '      script: scan.sh' >"$slices/nested/commit-message.yaml"
cat >"$slices/default.yaml" <<'YAML'
extends:
  - secrets.yaml  # first
  # then the rest
  - "pipeline.yaml"
YAML
listed="$(standards_cache::hook_jobs default "$slices/default.yaml")"
same "hook_jobs lists the same jobs for a file that extends others as for those files" "$listed" \
  "$(for slice in secrets.yaml pipeline.yaml; do standards_cache::hook_jobs default "$slices/$slice"; done)"
same "hook_jobs follows extends in block and flow lists, at every level" \
  "$(cut -d $'\037' -f 2,3 <<<"$listed" | tr '\037' ' ')" $'pre-commit secret-scan\npre-commit format-shell\npre-push scan'

mkdir -p "$slices/plugins/one" "$slices/plugins/.two"
printf '%s\n' 'extends: ["plugins/*/hooks.yml"]' >"$slices/by-glob.yaml"
printf '%s\n' 'extends: [secrets.yaml]' >"$slices/plugins/one/hooks.yml"
printf '%s\n' 'pre-push:' '  jobs:' '    - name: two' '      script: two.sh' >"$slices/plugins/.two/hooks.yml"
same "hook_jobs reads every file that a glob in extends matches, and nested names from the folder of the first file" \
  "$(standards_cache::hook_jobs glob "$slices/by-glob.yaml" | cut -d $'\037' -f 2,3 | tr '\037' ' ')" $'pre-push two\npre-commit secret-scan'

printf '%s\n' 'pre-commit:' '  jobs:' '    - name: char-a' '      script: a.sh' >"$slices/hook-a.yaml"
printf '%s\n' 'pre-commit:' '  jobs:' '    - name: char-b' '      script: b.sh' >"$slices/hook-b.yaml"
printf '%s\n' 'extends: ["hook-[ab].yaml"]' >"$slices/by-class-flow.yaml"
printf '%s\n' 'extends:' '  - "hook-[ab].yaml"' >"$slices/by-class-block.yaml"
same "hook_jobs preserves bracket character-class globs in flow extends lists" \
  "$(standards_cache::hook_jobs cclass "$slices/by-class-flow.yaml" | cut -d $'\037' -f 2,3 | tr '\037' ' ')" $'pre-commit char-a\npre-commit char-b'
same "hook_jobs preserves bracket character-class globs in block extends lists" \
  "$(standards_cache::hook_jobs cclass "$slices/by-class-block.yaml" | cut -d $'\037' -f 2,3 | tr '\037' ' ')" $'pre-commit char-a\npre-commit char-b'

printf '%s\n' 'extends: ["*.yaml"]' >"$slices/plugins/loop.yaml"
if listed="$(standards_cache::hook_jobs loop "$slices/plugins/loop.yaml" 2>"$TMP/err")"; then
  fail "hook_jobs should fail when a file extends itself, got: $listed"
elif [[ "$(<"$TMP/err")" == *"loop.yaml more than once"*"Fix: "*"Not a fix: "* ]]; then
  ok "hook_jobs stops and names the file when extends loads one twice"
else
  fail "hook_jobs on a file that extends itself said [$(<"$TMP/err")]"
fi

printf '%s\n' 'extends:' '  - secrets.yaml' '  - gone.yaml' >"$slices/broken.yaml"
if listed="$(standards_cache::hook_jobs broken "$slices/broken.yaml" 2>"$TMP/err")"; then
  fail "hook_jobs should fail when a file that extends names is missing, got: $listed"
elif [[ -z "$listed" && "$(<"$TMP/err")" == *"broken.yaml: extends names gone.yaml"*"Fix: "*"Not a fix: "* ]]; then
  ok "hook_jobs lists nothing and names the file when extends names a missing one"
else
  fail "hook_jobs on a missing extended file: listed [$listed], said [$(<"$TMP/err")]"
fi

printf '%s\n' '"extends" :' '- secrets.yaml' >"$slices/quoted-key.yaml"
same "hook_jobs follows extends under a quoted key" \
  "$(standards_cache::hook_jobs quoted "$slices/quoted-key.yaml")" "$(standards_cache::hook_jobs quoted "$slices/secrets.yaml")"

unread_extends() {
  local what=$1 line=$2 listed
  shift 2
  printf '%s\n' "$@" >"$slices/unread.yaml"
  if listed="$(standards_cache::hook_jobs unread "$slices/unread.yaml" 2>"$TMP/err")"; then
    fail "hook_jobs should fail on $what, got: $listed"
  elif [[ -z "$listed" && "$(<"$TMP/err")" == *"unread.yaml:$line: "*"Fix: "*"Not a fix: "* ]]; then
    ok "hook_jobs lists nothing and names the line for $what"
  else
    fail "hook_jobs on $what: listed [$listed], said [$(<"$TMP/err")]"
  fi
}
unread_extends "a flow list that ends on a later line" 1 'extends: [secrets.yaml, # first' '  pipeline.yaml]'
unread_extends "a flow list that starts below its key" 2 'extends:' '  [' '    secrets.yaml,' '  ]'
unread_extends "a name that goes on below its key" 2 'extends: secrets.yaml' '  pipeline.yaml'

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

mkdir "$TMP/lib"
cp "$SELF_DIR"/standards-cache*.* "$TMP/lib/"
rm "$TMP/lib/standards-cache-hook-jobs.awk"
got="$(bash -c '. "$1"' _ "$TMP/lib/standards-cache.sh" 2>&1)" && fail "the library loads without one of its awk programs"
if [[ "$got" == *"standards-cache-hook-jobs.awk is missing beside it. Fix: "* ]]; then
  ok "the library does not load without one of its awk programs, and names the file"
else
  fail "a missing awk program is not named: $got"
fi

test_harness::report
