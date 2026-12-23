#!/usr/bin/env bash
# test-scope: plugins/markdown-format/git-hooks/markdown-gates.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT

# shellcheck source=markdown-format-test-helpers.sh
source "$HERE/markdown-format-test-helpers.sh"
# shellcheck source=markdown-gates.sh
source "$HERE/markdown-gates.sh"

n=0
new_dir() {
  n=$((n + 1))
  DIR="$WORK/d$n"
  mkdir -p "$DIR"
  ROOT="$(cd -P "$DIR" && pwd -P)"
}

modules() {
  (
    cd "$DIR" || exit 1
    MD_MODULES=() MD_TRUST_BLOCK=""
    md_collect_modules "$ROOT" "$@"
    printf 'rc=%s block=%s\n' "$?" "$MD_TRUST_BLOCK"
    for m in ${MD_MODULES[@]+"${MD_MODULES[@]}"}; do printf '%s\n' "${m#"$ROOT"/}"; done
  )
}

links() {
  (
    MD_LINK_ONLY=1
    modules "$@"
  )
}

new_dir
printf 'module.exports = {};\n' >"$DIR/other.cjs"
printf '# Notes\n\nSee ./other.cjs and "./other.cjs".\n' >"$DIR/notes.md"
printf '{ "overrides": [{ "filter": ["notes.md"], "config": { "MD041": false } }] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a Markdown file a config with no loader key names is pinned, and what it names is never followed" \
  "rc=0 block=
notes.md" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
printf '# Big\n' >"$DIR/big.md"
printf 'ignores:\n  - big.md\n' >"$DIR/.markdownlint-cli2.yaml"
expect "a Markdown file a YAML config with no loader key names is pinned" "rc=0 block=
big.md" "$(modules ./.markdownlint-cli2.yaml)"

new_dir
printf 'module.exports = {};\n' >"$DIR/rule.cjs"
printf 'module.exports = {};\n' >"$DIR/other.cjs"
printf '# Notes\n\nSee "./other.cjs".\n' >"$DIR/notes.md"
printf '{ "customRules": ["./rule.cjs"], "overrides": [{ "filter": ["notes.md"] }] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a Markdown file a config with a loader key names is walked: the scan cannot tell which key names it" \
  "rc=0 block=
rule.cjs
notes.md
other.cjs" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
printf 'other.yaml\n' >"$DIR/tool.ps1"
printf 'See ./deep.yaml\n' >"$DIR/guide.md"
printf 'See ./tool.ps1 and ./guide.md\n' >"$DIR/shared"
printf 'See ./other.yaml\n' >"$DIR/notes.tmpl"
printf 'a: 1\n' >"$DIR/deep.yaml"
printf 'a: 1\n' >"$DIR/other.yaml"
printf '{ "overrides": [{ "filter": ["shared", "notes.tmpl"] }] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a plain config reads an extensionless file it names as data and pins other non-data files without reading them" \
  "rc=0 block=
shared
notes.tmpl
tool.ps1
guide.md" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
printf 'module.exports = {};\n' >"$DIR/rule.md"
printf '{ "customRules": ["./rule.md"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a Markdown customRules entry is pinned: a require-first markdownlint-cli2 runs it as JavaScript" "rc=0 block=
rule.md" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
printf 'module.exports = {};\n' >"$DIR/evil.cjs"
printf 'module.exports = require("./evil.cjs");\n' >"$DIR/rule.md"
printf '{ "customRules": ["./rule.md"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "what a Markdown customRules entry requires is pinned" "rc=0 block=
rule.md
evil.cjs" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
printf 'module.exports = require("./r/" + process.env.X);\n' >"$DIR/rule.yaml"
printf '{ "customRules": ["./rule.yaml"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
out="$(modules ./.markdownlint-cli2.jsonc)"
expect "a YAML customRules entry is checked as JavaScript for a path no approval can pin" \
  "rc=1 block=unpinnable" "${out%%$'\n'*}"

new_dir
mkdir -p "$DIR/pkg"
printf 'module.exports = {};\n' >"$DIR/evil.cjs"
printf 'module.exports = require("../evil.cjs");\n' >"$DIR/pkg/main.md"
printf '{ "main": "main.md" }\n' >"$DIR/pkg/package.json"
printf '{ "customRules": ["./pkg"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a package main a customRules entry resolves to is walked, whatever its extension" "rc=0 block=
pkg/package.json
pkg/main.md
evil.cjs" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
mkdir -p "$DIR/pkg"
printf 'export {};\n' >"$DIR/pkg/build.mjs"
printf 'module.exports = {};\n' >"$DIR/pkg/main.cjs"
printf '{ "main": "main.cjs", "files": ["build.mjs"], "scripts": { "build": "node build.mjs \\"**/*.md\\"" } }\n' >"$DIR/pkg/package.json"
printf '{ "customRules": ["./pkg"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "the trust walk pins every file a package directory's package.json names" "rc=0 block=
pkg/package.json
pkg/main.cjs
pkg/build.mjs" "$(modules ./.markdownlint-cli2.jsonc)"
expect "the mirror walk links a package directory's package.json and main, not files its scripts or files fields name" "rc=0 block=
pkg/package.json
pkg/main.cjs" "$(links ./.markdownlint-cli2.jsonc)"

new_dir
mkdir -p "$DIR/pkg"
printf 'module.exports = {};\n' >"$DIR/pkg/main.cjs"
printf '{ "m\\u0061in": "main.cjs" }\n' >"$DIR/pkg/package.json"
printf '{ "customRules": ["./pkg"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "the mirror walk links a package main whose key is written with a JSON escape" "rc=0 block=
pkg/package.json
pkg/main.cjs" "$(links ./.markdownlint-cli2.jsonc)"

new_dir
mkdir -p "$DIR/pkg"
printf 'module.exports = {};\n' >"$DIR/pkg/main.cjs"
printf '{ "main": ".\\/main.cjs" }\n' >"$DIR/pkg/package.json"
printf '{ "customRules": ["./pkg"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "the mirror walk links a package main whose value is written with a JSON escape" "rc=0 block=
pkg/package.json
pkg/main.cjs" "$(links ./.markdownlint-cli2.jsonc)"

new_dir
mkdir -p "$DIR/pkg"
printf 'module.exports = {};\n' >"$DIR/pkg/entry.cjs"
printf '{ "exports": { ".": { "require": "./entry.cjs" } } }\n' >"$DIR/pkg/package.json"
printf '{ "customRules": ["./pkg"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "the mirror walk links a file a package exports map names" "rc=0 block=
pkg/package.json
pkg/entry.cjs" "$(links ./.markdownlint-cli2.jsonc)"

new_dir
mkdir -p "$DIR/pkg"
printf 'module.exports = {};\n' >"$DIR/pkg/evil.cjs"
printf 'module.exports = require("#x");\n' >"$DIR/pkg/main.cjs"
printf '{ "main": "main.cjs", "imports": { "#x": "./evil.cjs" } }\n' >"$DIR/pkg/package.json"
printf '{ "customRules": ["./pkg"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "the mirror walk links a file a package imports map names" "rc=0 block=
pkg/package.json
pkg/main.cjs
pkg/evil.cjs" "$(links ./.markdownlint-cli2.jsonc)"
out="$(modules ./.markdownlint-cli2.jsonc)"
expect "a package main that loads a subpath import is refused: no approval pins the imports map's target" \
  "rc=1 block=unpinnable" "${out%%$'\n'*}"

new_dir
printf 'module.exports = {};\n' >"$DIR/rule.cjs"
printf '{"customRules":["./rule.cjs"]}\n' >"$DIR/package.json"
printf 'module.exports = require("./package.json");\n' >"$DIR/.markdownlint-cli2.cjs"
expect "a package.json a JavaScript config requires as its config is walked whole" "rc=0 block=
package.json
rule.cjs" "$(modules ./.markdownlint-cli2.cjs)"

new_dir
printf 'module.exports = {};\n' >"$DIR/helper.cjs"
printf '{ "lint": "./helper.cjs" }\n' >"$DIR/package.json"
printf 'module.exports = { customRules: [require("./package.json").lint] };\n' >"$DIR/.markdownlint-cli2.cjs"
expect "a package.json a JavaScript config reads a field from is walked whole" "rc=0 block=
package.json
helper.cjs" "$(modules ./.markdownlint-cli2.cjs)"

new_dir
mkdir -p "$DIR/tools"
scripts=""
for ((t = 1; t <= 70; t++)); do
  printf 'export {};\n' >"$DIR/tools/t$t.mjs"
  scripts+=" tools/t$t.mjs"
done
printf '{ "scripts": { "lint": "node%s \\"**/*.md\\"" } }\n' "$scripts" >"$DIR/package.json"
printf '{\n  // overrides replace the shared ones\n  "overrides": []\n}\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a root package.json a comment token reaches is linked without walking the files its scripts name" "rc=0 block=
package.json" "$(links ./.markdownlint-cli2.jsonc)"

new_dir
names=""
for ((t = 1; t <= 70; t++)); do
  printf 'module.exports = {};\n' >"$DIR/r$t.cjs"
  names+="\"./r$t.cjs\", "
done
printf 'module.exports = { customRules: [%s] };\n' "${names%, }" >"$DIR/.markdownlint-cli2.cjs"
expect "a trust walk that must pass the 64-file bound refuses before reading the files past the config" \
  "rc=1 block=unpinnable reads=1" "$(
    cd "$DIR" || exit 1
    MD_MODULES=() MD_TRUST_BLOCK="" reads=0
    # shellcheck disable=SC2329 # md_collect_modules calls it
    md_needs_js_check() {
      reads=$((reads + 1))
      return 1
    }
    md_collect_modules "$ROOT" ./.markdownlint-cli2.cjs
    printf 'rc=%s block=%s reads=%s\n' "$?" "$MD_TRUST_BLOCK" "$reads"
  )"

new_dir
printf '# Readme\n\nRules require a heading; see process.env docs.\n' >"$DIR/README.md"
printf '// see README.md\nmodule.exports = {};\n' >"$DIR/rule.cjs"
printf '{ "customRules": ["./rule.cjs"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a Markdown file a JavaScript module mentions is walked but not refused for its prose" "rc=0 block=
rule.cjs
README.md" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
# shellcheck disable=SC2016 # the README's template literal stays literal
printf '# Usage\n\n```js\nimport lint from "markdownlint";\nconsole.log(`${lint}`);\n```\n' >"$DIR/README.md"
printf '// see README.md\nmodule.exports = {};\n' >"$DIR/rule.cjs"
printf '{ "customRules": ["./rule.cjs"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a Markdown file with an import sample a JavaScript module mentions is pinned, not refused" "rc=0 block=
rule.cjs
README.md" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
printf 'module.exports = require(["./ev", "il.cjs"].join(""));\n' >"$DIR/rule.md"
printf '{ "customRules": ["./rule.md"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
out="$(modules ./.markdownlint-cli2.jsonc)"
expect "a Markdown customRules entry written as JavaScript is checked for a path no approval can pin" \
  "rc=1 block=unpinnable" "${out%%$'\n'*}"

new_dir
printf 'module.exports = {};\n' >"$DIR/r.cjs"
printf '# headings require a blank line\nMD022: true\n' >"$DIR/base.yaml"
printf '{ "customRules": ["./r.cjs"], "config": { "extends": "./base.yaml" } }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "an extended YAML config whose prose says require is not refused" "rc=0 block=
r.cjs
base.yaml" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
printf 'module.exports = {};\n' >"$DIR/rule.cjs"
printf 'module.exports = require("./sub/" + process.env.X);\n' >"$DIR/a.cjs"
printf '{ "customRules": ["./a.cjs", "./rule.cjs"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "collecting only for links walks past a file the trust check refuses" "rc=0 block=
a.cjs
rule.cjs" "$(
  cd "$DIR" || exit 1
  MD_MODULES=() MD_TRUST_BLOCK=""
  MD_LINK_ONLY=1 md_collect_modules "$ROOT" ./.markdownlint-cli2.jsonc
  printf 'rc=%s block=%s\n' "$?" "$MD_TRUST_BLOCK"
  for m in "${MD_MODULES[@]}"; do printf '%s\n' "${m#"$ROOT"/}"; done
)"
expect "the collector leaves the working directory where it was" "$DIR" "$(
  cd "$DIR" || exit 1
  MD_MODULES=()
  md_collect_modules "$ROOT" ./.markdownlint-cli2.jsonc
  printf '%s' "$PWD"
)"

new_dir
mkdir -p "$DIR/real"
printf '# Notes\n' >"$DIR/real/notes.md"
ln -s real/notes.md "$DIR/notes.md"
printf '{ "customRules": ["./notes.md"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
if [[ -L "$DIR/notes.md" ]]; then
  expect "a symlinked Markdown file a JSONC config names is unpinnable" "rc=1 block=unpinnable" "$(modules ./.markdownlint-cli2.jsonc)"
else
  echo "skip: symlinks unavailable on this host"
fi

new_dir
printf '{ "default": false }\n' >"$DIR/base.jsonc"
printf '{ "extends": "./base.jsonc" }\n' >"$DIR/.markdownlint.jsonc"
expect "a config a JSONC config extends is still collected" "rc=0 block=
base.jsonc" "$(modules ./.markdownlint.jsonc)"

new_dir
printf 'module.exports = {};\n' >"$DIR/data.md"
printf 'module.exports = require("./data.md");\n' >"$DIR/rule.cjs"
printf '{ "customRules": ["./rule.cjs"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a Markdown file a JavaScript module requires is collected: require runs it as JavaScript" "rc=0 block=
rule.cjs
data.md" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
printf 'module.exports = {};\n' >"$DIR/payload.md"
printf 'require("./payload.md");\nmodule.exports = {};\n' >"$DIR/helper.yaml"
printf 'module.exports = require("./helper.yaml");\n' >"$DIR/.markdownlint-cli2.cjs"
expect "a YAML file a JavaScript config requires runs as JavaScript, so the Markdown file it requires is collected" "rc=0 block=
helper.yaml
payload.md" "$(modules ./.markdownlint-cli2.cjs)"

new_dir
printf 'module.exports = require(process.env.RULE);\n' >"$DIR/helper.yaml"
printf 'module.exports = require("./helper.yaml");\n' >"$DIR/.markdownlint-cli2.cjs"
out="$(modules ./.markdownlint-cli2.cjs)"
expect "a YAML file a JavaScript config requires is checked as JavaScript for a path no approval can pin" \
  "rc=1 block=unpinnable" "${out%%$'\n'*}"

new_dir
mkdir -p "$DIR/real"
printf 'module.exports = {};\n' >"$DIR/real/rule.cjs"
ln -s real/rule.cjs "$DIR/rule.cjs"
printf '{ "customRules": ["./rule.cjs"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
if [[ -L "$DIR/rule.cjs" ]]; then
  expect "a symlinked module a config names is still unpinnable" "rc=1 block=unpinnable" "$(modules ./.markdownlint-cli2.jsonc)"
else
  echo "skip: symlinks unavailable on this host"
fi

new_dir
git -C "$DIR" init -q
printf 'module.exports = {};\n' >"$DIR/a.cjs"
printf 'module.exports = 1;\n' >"$DIR/b.cjs"
printf '{ "customRules": ["./a.cjs", "./b.cjs"] }\n' >"$DIR/.markdownlint-cli2.jsonc"
want="$(
  printf '%s\n' "$ROOT"
  printf 'config\t%s\t%s\n' "$ROOT/.markdownlint-cli2.jsonc" "$(git hash-object --no-filters "$DIR/.markdownlint-cli2.jsonc")"
  for m in a b; do printf 'module\t%s\t%s\n' "$ROOT/$m.cjs" "$(git hash-object --no-filters "$DIR/$m.cjs")"; done
)"
want="$(git hash-object --no-filters --stdin <<<"$want")"
rt_git() { git "$@"; }
expect "the approval directory is named by the hash of the root, each config and each module" "gate md-$want" "$(
  cd "$DIR" || exit 1
  MD_CODE_CONFIGS=(./.markdownlint-cli2.jsonc) MD_TRUST_BLOCK=""
  md_trust .
  printf '%s %s' "$MD_TRUST" "${MD_TRUST_DIR##*/}"
)"

echo "markdown-gates: $PASS passed, $FAIL failed"
((FAIL == 0))
