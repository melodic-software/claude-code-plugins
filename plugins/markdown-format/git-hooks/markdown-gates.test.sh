#!/usr/bin/env bash
# test-scope: plugins/markdown-format/git-hooks/markdown-gates.sh
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)"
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

echo "markdown-gates: $PASS passed, $FAIL failed"
((FAIL == 0))
