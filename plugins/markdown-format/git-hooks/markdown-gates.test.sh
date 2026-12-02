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
printf 'module.exports = {};\n' >"$DIR/rule.cjs"
printf 'module.exports = {};\n' >"$DIR/other.cjs"
printf '# Notes\n\nSee ./other.cjs and "./other.cjs".\n' >"$DIR/notes.md"
printf '{ "customRules": ["./rule.cjs"], "overrides": [{ "filter": ["notes.md"] }] }\n' >"$DIR/.markdownlint-cli2.jsonc"
expect "a JSONC config's Markdown filter entry is no module, and what it names is never followed" \
  "rc=0 block=
rule.cjs" "$(modules ./.markdownlint-cli2.jsonc)"

new_dir
printf 'module.exports = {};\n' >"$DIR/rule.cjs"
printf '# Big\n' >"$DIR/big.md"
printf 'customRules:\n  - ./rule.cjs\nignores:\n  - big.md\n' >"$DIR/.markdownlint-cli2.yaml"
expect "a YAML config's Markdown ignores entry is no module" "rc=0 block=
rule.cjs" "$(modules ./.markdownlint-cli2.yaml)"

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
