#!/usr/bin/env bash
# fixture-isolation-scope: this suite builds git fixtures and clears the
# shellcheck disable=SC2016 # fixtures contain literal markdown fences and globs
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
SCRIPT="$SCRIPT_DIR/detect.sh"

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"

assert_has() {
  if [[ $'\n'"$2"$'\n' == *$'\n'"$3"$'\n'* ]]; then pass "$1"; else fail "$1" "row: $3" "$2"; fi
}
assert_lacks_sub() {
  if [[ "$2" != *"$3"* ]]; then pass "$1"; else fail "$1" "must not contain: $3" "$2"; fi
}

run() { bash "$SCRIPT" "$@" 2>&1; }

commit_all() {
  git -C "$1" -c user.email=t@t -c user.name=t add -A >/dev/null 2>&1
  git -C "$1" -c user.email=t@t -c user.name=t commit -qm t >/dev/null 2>&1
}

out="$(run --help)"
assert_has "--help prints usage" "$(printf '%s' "$out" | head -1)" "detect.sh — deterministic fact emitter for instruction-placement's audit."

run --tier bogus >/dev/null 2>&1
assert_eq "an unknown --tier is a usage error" "2" "$?"
run --root /nonexistent-xyz >/dev/null 2>&1
assert_eq "an unusable --root is a usage error" "2" "$?"

repo="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$repo" init -q .
cat >"$repo/CLAUDE.md" <<'EOF'
# Project

Intro line.

## Build

Run make build.

## C# naming

Interfaces must be prefixed with I.
Async methods must end in Async.

### Nested detail

More text.
EOF
commit_all "$repo"

out="$(run --root "$repo" -- CLAUDE.md)"
assert_has "FILE record carries tier and line count" "$out" "$(printf 'FILE\tCLAUDE.md\tcore\t16')"
assert_has "first section spans to the line before the next heading" "$out" "$(printf 'SECTION\tCLAUDE.md\t1\t4\t1\tProject')"
assert_has "a level-2 section is recorded with its level" "$out" "$(printf 'SECTION\tCLAUDE.md\t5\t8\t2\tBuild')"
assert_has "a section ends where the next heading begins" "$out" "$(printf 'SECTION\tCLAUDE.md\t9\t13\t2\tC# naming')"
assert_has "the final section runs to end of file" "$out" "$(printf 'SECTION\tCLAUDE.md\t14\t16\t3\tNested detail')"

assert_has "normative markers are counted and named" "$out" "$(printf 'SIGNAL\tCLAUDE.md\t9\t2\tmust')"
assert_lacks_sub "a section with no normative language emits no SIGNAL" \
  "$(printf '%s\n' "$out" | grep '^SIGNAL' | grep "$(printf '\t5\t')" || true)" "SIGNAL"

sig="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$sig" init -q .
cat >"$sig/AGENTS.md" <<'EOF'
# Rules

You must do this. Never do that. Do not do the other.
Always prefer X over Y.
EOF
commit_all "$sig"
out_sig="$(run --root "$sig" -- AGENTS.md)"
markers="$(printf '%s\n' "$out_sig" | awk -F'\t' '$1=="SIGNAL"{print $5}')"
assert_eq "markers are emitted in deterministic sorted order" "always,do-not,must,never,prefer" "$markers"

fence="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$fence" init -q .
cat >"$fence/AGENTS.md" <<'EOF'
---
description: "must never always"
---

# Real

Prose here.

```markdown
You must never do this inside an example.
Files named *.fake should be ignored.
```

Closing prose.
EOF
commit_all "$fence"
out_f="$(run --root "$fence" -- AGENTS.md)"
assert_lacks_sub "frontmatter words do not count as normative signal" "$out_f" "$(printf 'SIGNAL\tAGENTS.md\t')"
assert_lacks_sub "an extension inside a fence is not a hint" "$out_f" ".fake"

hint="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$hint" init -q .
cat >"$hint/AGENTS.md" <<'EOF'
# Conventions

All `*.cs` files follow the naming rules.
Test files use the `*.test.ts` suffix.
Handlers live under `src/api/`.
We write C# for the backend and Python for tooling.
See corpus.md for details, e.g. the exclusions.
EOF
commit_all "$hint"
out_h="$(run --root "$hint" -- AGENTS.md)"
assert_has "a literal extension becomes an ext hint" "$out_h" "$(printf 'HINT\tAGENTS.md\t1\text\t.cs')"
assert_has "a dotted run emits its full form" "$out_h" "$(printf 'HINT\tAGENTS.md\t1\text\t.test.ts')"
assert_has "a dotted run also emits its final segment" "$out_h" "$(printf 'HINT\tAGENTS.md\t1\text\t.ts')"
assert_has "a quoted directory becomes a dir hint" "$out_h" "$(printf 'HINT\tAGENTS.md\t1\tdir\tsrc/api/')"
assert_has "a named language maps to its extension" "$out_h" "$(printf 'HINT\tAGENTS.md\t1\tlang\t.cs')"
assert_has "a second named language also maps" "$out_h" "$(printf 'HINT\tAGENTS.md\t1\tlang\t.py')"
assert_lacks_sub "a dot inside a word is not an extension" "$out_h" "$(printf 'ext\t.md')"
assert_lacks_sub "an abbreviation like e.g. is not an extension" "$out_h" "$(printf 'ext\t.g')"

rules="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$rules" init -q .
mkdir -p "$rules/.claude/rules" "$rules/pkg/.claude/rules" "$rules/ext"
printf 'class X {}\n' >"$rules/a.cs"
printf -- '---\npaths:\n  - "**/*.cs"\n---\n\n# Scoped\n' >"$rules/.claude/rules/scoped.md"
printf '# Unscoped rule\n\nAlways loaded.\n' >"$rules/.claude/rules/plain.md"
printf -- '---\npaths: ["pkg/**"]\n---\n\n# Nested\n' >"$rules/pkg/.claude/rules/nested.md"
printf -- '---\npaths: ["**/*.cs"]\n---\n\n# Linked\n' >"$rules/ext/linked.md"
ln -s "$rules/ext/linked.md" "$rules/.claude/rules/linked.md"
commit_all "$rules"

out_r="$(run --root "$rules")"
assert_has "a scoped rule is inventoried with its globs" "$out_r" "$(printf 'RULE\t.claude/rules/scoped.md\tscoped\t**/*.cs')"
assert_has "an unscoped rule is inventoried as unscoped" "$out_r" "$(printf 'RULE\t.claude/rules/plain.md\tunscoped\t-')"
assert_has "a nested rules tree is inventoried" "$out_r" "$(printf 'RULE\tpkg/.claude/rules/nested.md\tscoped\tpkg/**')"
assert_has "a symlinked rule is inventoried" "$out_r" "$(printf 'RULE\t.claude/rules/linked.md\tscoped\t**/*.cs')"

corp="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$corp" init -q .
mkdir -p "$corp/docs" "$corp/vendor/x" "$corp/node_modules/y" "$corp/skills/s/evals/fixtures"
printf '# Root\n' >"$corp/CLAUDE.md"
printf '# Changes\n' >"$corp/CHANGELOG.md"
printf '# Guide\n' >"$corp/docs/guide.md"
printf '# Contributing\n' >"$corp/CONTRIBUTING.md"
printf '# Vendored\n' >"$corp/vendor/x/AGENTS.md"
printf '# Dep\n' >"$corp/node_modules/y/CLAUDE.md"
printf '# Fixture\n' >"$corp/skills/s/evals/fixtures/bad.md"
commit_all "$corp"

out_c="$(run --root "$corp")"
assert_has "CHANGELOG.md is skipped by corpus rules" "$out_c" "$(printf 'SKIP\tCHANGELOG.md\texcluded by corpus rules')"
assert_has "an evals fixture is skipped" "$out_c" "$(printf 'SKIP\tskills/s/evals/fixtures/bad.md\texcluded by corpus rules')"
assert_has "a vendored tree is skipped" "$out_c" "$(printf 'SKIP\tvendor/x/AGENTS.md\texcluded by corpus rules')"
assert_has "node_modules is skipped" "$out_c" "$(printf 'SKIP\tnode_modules/y/CLAUDE.md\texcluded by corpus rules')"
assert_has "a named contributor surface is tiered" "$out_c" "$(printf 'FILE\tCONTRIBUTING.md\tnamed\t1')"
assert_has "a docs tree file is tiered" "$out_c" "$(printf 'FILE\tdocs/guide.md\tdocs\t1')"

excl="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$excl" init -q .
mkdir -p "$excl/vendor/pkg/.claude/rules"
printf -- '---\npaths:\n  - "**/*.cs"\n---\n\n# Vendored rule\n' \
  >"$excl/vendor/pkg/.claude/rules/v.md"
printf '# Root\n' >"$excl/CLAUDE.md"
commit_all "$excl"

out_x="$(run --root "$excl")"
assert_has "a rule inside an excluded tree is skipped" "$out_x" \
  "$(printf 'SKIP\tvendor/pkg/.claude/rules/v.md\texcluded by corpus rules')"
assert_lacks_sub "and the backfill does not re-admit it" "$out_x" \
  "$(printf 'FILE\tvendor/pkg/.claude/rules/v.md')"

out_core="$(run --root "$corp" --tier core)"
assert_has "core tier keeps the instruction layer" "$out_core" "$(printf 'FILE\tCLAUDE.md\tcore\t1')"
assert_has "core tier skips ordinary documentation" "$out_core" "$(printf 'SKIP\tdocs/guide.md\toutside the core tier')"
assert_lacks_sub "core tier emits no FILE row for docs" "$out_core" "$(printf 'FILE\tdocs/guide.md')"

a="$(run --root "$rules")"
b="$(run --root "$rules")"
assert_eq "output is byte-identical across runs" "$a" "$b"

assert_lacks_sub "no awk panic reaches the output" "$out" "panic"
assert_lacks_sub "no awk syntax error reaches the output" "$out" "syntax error"
sections="$(printf '%s\n' "$out" | grep -c '^SECTION' || true)"
assert_eq "a headed file yields a non-zero section count" "4" "$sections"

idr="$(mktemp -d "$TMP/x.XXXX")" || exit 2
mkdir -p "$idr/docs"
cat >"$idr/CLAUDE.md" <<'EOF'
## Test conventions

Name each test after the behavior it checks.
EOF
cat >"$idr/docs/deployment.md" <<'EOF'
## Deployment

### Release checklist

Tag the release.
EOF
cat >"$idr/skipped.md" <<'EOF'
# Top

### Deep

text

## Mid

### Under Mid

#### Four
EOF
ident() { bash "$SCRIPT" identity --root "$idr" "$@" 2>&1; }

out="$(ident --file CLAUDE.md --start 1 --direction demote --destination path-scoped-rule)"
assert_eq "identity: demote golden vector" \
  "$(printf 'IDENTITY\tCLAUDE.md\t1\tinstruction-placement/audit/demote\tnarrower-scope:path-scoped-rule\t958d10fb\t866c7f4e04652643\tTest conventions')" "$out"

out="$(ident --file docs/deployment.md --start 3 --direction promote --destination nested-agents-md)"
assert_eq "identity: nested promote golden vector" \
  "$(printf 'IDENTITY\tdocs/deployment.md\t3\tinstruction-placement/audit/promote\tunloaded-convention:nested-agents-md\tf2146d4b\t3f63ad6cc4466c0a\tDeployment > Release checklist')" "$out"

a="$(ident --file docs/deployment.md --start 3 --direction promote --destination nested-agents-md)"
b="$(ident --file docs/deployment.md --start 3 --direction promote --destination nested-agents-md)"
assert_eq "identity: output is byte-identical across runs" "$a" "$b"

cat >"$idr/CLAUDE.md" <<'EOF'
## Test conventions

Name each test after the behavior it checks, and a paragraph
was rewritten and lengthened inside the section.

Another paragraph appeared.
EOF
out="$(ident --file CLAUDE.md --start 1 --direction demote --destination path-scoped-rule)"
assert_eq "identity: editing a paragraph inside the section leaves the anchor and id unchanged" \
  "$(printf 'IDENTITY\tCLAUDE.md\t1\tinstruction-placement/audit/demote\tnarrower-scope:path-scoped-rule\t958d10fb\t866c7f4e04652643\tTest conventions')" "$out"

ident --file CLAUDE.md --start 1 --direction bogus --destination path-scoped-rule >/dev/null
assert_eq "identity: a bad direction is a usage error" "2" "$?"
ident --file CLAUDE.md --start 1 --direction demote --destination bogus >/dev/null
assert_eq "identity: a bad rung is a usage error" "2" "$?"
ident --file CLAUDE.md --start 2 --direction demote --destination skill >/dev/null
assert_eq "identity: a --start matching no section is a usage error" "2" "$?"
ident --file CLAUDE.md --start x --direction demote --destination skill >/dev/null
assert_eq "identity: a non-integer --start is a usage error" "2" "$?"
ident --file CLAUDE.md --direction demote --destination skill >/dev/null
assert_eq "identity: a missing --start is a usage error" "2" "$?"
ident --file CLAUDE.md --start 1 --direction demote >/dev/null
assert_eq "identity: a missing --destination is a usage error" "2" "$?"
ident --file "$idr/CLAUDE.md" --start 1 --direction demote --destination skill >/dev/null
assert_eq "identity: an absolute --file is a usage error" "2" "$?"
for bad in ./CLAUDE.md ././CLAUDE.md docs/../CLAUDE.md docs//x.md 'docs\x.md'; do
  ident --file "$bad" --start 1 --direction demote --destination skill >/dev/null
  assert_eq "identity: noncanonical --file '$bad' is a usage error" "2" "$?"
done
PATH=/nonexistent "$BASH" "$SCRIPT" identity --root "$idr" --file CLAUDE.md --start 1 --direction demote --destination skill >/dev/null 2>&1
assert_eq "identity: no sha256 utility is a usage error, not a bogus id" "2" "$?"
out="$(ident --file CLAUDE.md --start 1 --direction bogus --destination skill)"
assert_has "identity: a usage error prints usage text" "$out" "  detect.sh identity [--root <dir>] --file <path> --start <n>"

out="$(ident --file skipped.md --start 3 --direction demote --destination skill)"
assert_eq "identity: an H3 directly under an H1 takes the H1 as its parent" \
  "Top > Deep" "$(printf '%s' "$out" | cut -f8)"
out="$(ident --file skipped.md --start 11 --direction demote --destination skill)"
assert_eq "identity: the nearest preceding record at each lower level is taken" \
  "Top > Mid > Under Mid > Four" "$(printf '%s' "$out" | cut -f8)"
expect="$(printf '%s\037%s' 'Top' 'Deep' | sha256sum | cut -c1-8)"
assert_eq "identity: the anchor hashes the path elements joined by 0x1F" \
  "$expect" "$(ident --file skipped.md --start 3 --direction demote --destination skill | cut -f6)"

ho="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$ho" init -q .
mkdir -p "$ho/.claude/rules" "$ho/docs"
cat >"$ho/CLAUDE.md" <<'EOF'
# Project

## Build

Run make build.

## C# naming

Interfaces must be prefixed with I in every `*.cs` file.
EOF
printf '# General\n\nYou must keep commits small.\n' >"$ho/.claude/rules/general.md"
printf -- '---\npaths: ["**/*.ts"]\n---\n\n# TS\n\nAlways use strict mode in `*.ts` files.\n' >"$ho/.claude/rules/ts.md"
printf '# Guide\n\n## Reviews\n\nNever merge without a review.\n\n## History\n\nWe moved to git.\n' >"$ho/docs/guide.md"
printf '# Contributing\n\nThanks for helping.\n' >"$ho/CONTRIBUTING.md"
commit_all "$ho"

assert_eq "--repo reads the named directory, like --root" \
  "$(run --root "$ho")" "$(cd "$TMP" && run --repo "$ho")"
assert_eq "--unattended without --json leaves the TSV unchanged" \
  "$(run --root "$ho")" "$(run --repo "$ho" --unattended)"
run --repo "$TMP/nonexistent-xyz" --json >/dev/null 2>&1
assert_eq "an unusable --repo with --json is a usage error" "2" "$?"
assert_eq "an unusable --repo prints no envelope on stdout" "" \
  "$(bash "$SCRIPT" --repo "$TMP/nonexistent-xyz" --json 2>/dev/null)"

if ! command -v jq >/dev/null 2>&1; then
  printf 'skip: jq is not on PATH; the candidate-handoff cases did not run\n'
else
  _repo_root="$SCRIPT_DIR"
  while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
  SCHEMA="$_repo_root/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
  validator="${CHECK_JSONSCHEMA_BIN:-check-jsonschema}"
  assert_handoff_valid() {
    local file="$TMP/envelope-$CASE_NUM.json" verdict
    printf '%s\n' "$2" >"$file"
    if ! command -v "$validator" >/dev/null 2>&1 || [[ ! -f "$SCHEMA" ]]; then
      printf 'skip: %s (%s or the schema is missing)\n' "$1" "$validator"
      return
    fi
    verdict="$("$validator" --schemafile "$SCHEMA" "$file" 2>&1)" && verdict=valid
    assert_eq "$1" "valid" "$verdict"
  }
  assert_envelope_shape() {
    assert_eq "$1: envelope invariants hold" "true" "$(jq '
      (keys == ["candidates","elapsed_ms","gaps","producer","repo","schema_version","status"])
      and .schema_version == "candidate-handoff/v1"
      and (.elapsed_ms | type == "number" and . >= 0 and floor == .)
      and ((.status == "ok" and (.gaps | length) == 0)
        or (.status == "partial" and (.gaps | length) > 0)
        or (.status == "gap" and (.gaps | length) > 0 and (.candidates | length) == 0))
      and all(.candidates[]; .rung == 3
        and (.confidence | IN("medium-low", "low"))
        and (.locations | length) > 0
        and all(.locations[]; (.path | test("^/|\\\\|^[A-Za-z]:|(^|/)\\.\\.(/|$)") | not)))
      and all(.gaps[]; .code | test("^[a-z0-9][a-z0-9-]*$"))' <<<"$2")"
  }

  head_before="$(git -C "$ho" rev-parse HEAD)"
  git_before="$(cd "$ho/.git" && find . -type f -exec cksum {} + | LC_ALL=C sort)"
  json="$(cd "$TMP" && bash "$SCRIPT" --repo "$ho" --json --unattended 2>/dev/null)"
  assert_eq "--json --unattended exits 0" "0" "$?"
  assert_handoff_valid "the --json envelope validates against candidate-handoff/v1" "$json"
  assert_envelope_shape "ok envelope" "$json"
  assert_eq "--json prints exactly one JSON document" "1" "$(jq -s 'length' <<<"$json")"
  assert_eq "the envelope names its producer" "instruction-placement/audit/scripts/detect.sh" \
    "$(jq -r '.producer | "\(.plugin)/\(.skill)/\(.script)"' <<<"$json")"
  assert_eq "without an origin, repo is the read root's absolute path" "$(cd "$ho" && pwd -P)" \
    "$(jq -r '.repo' <<<"$json")"
  assert_eq "a clean run's status is ok" "ok" "$(jq -r '.status' <<<"$json")"
  assert_eq "candidates follow the stated rules, in a stable order" \
    "$(printf '%s\n' \
      'unscoped-rule:.claude/rules/general.md' \
      'demote-section:CLAUDE.md:7' \
      'promote-section:docs/guide.md:3')" \
    "$(jq -r '.candidates[].id' <<<"$json")"
  assert_eq "a demote candidate is located at its section and carries its range and hints" \
    "CLAUDE.md 7 7 9 C# naming .cs" \
    "$(jq -r '.candidates[] | select(.dimension == "demote-section") |
      "\(.locations[0].path) \(.locations[0].line) \(.metrics.start) \(.metrics.end) \(.metrics.heading) \(.metrics.hints | map(.value) | join(","))"' <<<"$json")"
  assert_eq "every candidate is human-gated and sized S" "true" \
    "$(jq '[.candidates[] | .human_gated == true and .size_hint == "S"] | all' <<<"$json")"
  assert_eq "a scoped rule is never an unscoped-rule candidate" "" \
    "$(jq -r '.candidates[] | select(.locations[0].path == ".claude/rules/ts.md") | .id' <<<"$json")"
  assert_eq "the tree is byte-identical after a --json --unattended run" "" "$(git -C "$ho" status --porcelain)"
  assert_eq "--json --unattended writes nothing under .git" "$git_before" \
    "$(cd "$ho/.git" && find . -type f -exec cksum {} + | LC_ALL=C sort)"
  assert_eq "--json --unattended moves no ref" "$head_before" "$(git -C "$ho" rev-parse HEAD)"
  again="$(bash "$SCRIPT" --repo "$ho" --json)"
  assert_eq "the envelope is deterministic but for elapsed_ms" \
    "$(jq -c 'del(.elapsed_ms)' <<<"$json")" "$(jq -c 'del(.elapsed_ms)' <<<"$again")"

  git -C "$ho" remote add origin https://example.com/acme/widgets.git
  assert_eq "repo is the origin identity when one resolves" "acme/widgets" \
    "$(bash "$SCRIPT" --repo "$ho" --json | jq -r '.repo')"

  json="$(bash "$SCRIPT" --repo "$ho" --json --unattended -- CLAUDE.md missing.md)"
  assert_handoff_valid "an envelope with a gap validates" "$json"
  assert_envelope_shape "partial envelope" "$json"
  assert_eq "an unreadable named file is a gap, not a silent skip" "partial file-unreadable missing.md" \
    "$(jq -r '"\(.status) \(.gaps[0].code) \(.gaps[0].surface)"' <<<"$json")"

  json="$(bash "$SCRIPT" --repo "$ho" --json -- "$ho/CLAUDE.md" ../escape.md)"
  assert_envelope_shape "outside-root envelope" "$json"
  assert_eq "a named path outside the read root is a gap, never an absolute location" \
    "gap outside-read-root,outside-read-root,no-markdown" \
    "$(jq -r '"\(.status) \([.gaps[].code] | join(","))"' <<<"$json")"

  plain="$(mktemp -d "$TMP/x.XXXX")" || exit 2
  printf '# Rules\n\nAlways run the linter on `*.sh` files.\n' >"$plain/AGENTS.md"
  json="$(bash "$SCRIPT" --repo "$plain" --json --unattended)"
  assert_handoff_valid "a non-repository envelope validates" "$json"
  assert_envelope_shape "non-repository envelope" "$json"
  assert_eq "a read root outside git fails open into a not-a-repository gap" \
    "partial not-a-repository demote-section:AGENTS.md:1" \
    "$(jq -r '"\(.status) \(.gaps[0].code) \(.candidates[0].id)"' <<<"$json")"

  empty="$(mktemp -d "$TMP/x.XXXX")" || exit 2
  git -C "$empty" init -q .
  json="$(bash "$SCRIPT" --repo "$empty" --json)"
  assert_handoff_valid "an empty-corpus envelope validates" "$json"
  assert_eq "a corpus with no markdown is a gap, not a clean result" "gap no-markdown" \
    "$(jq -r '"\(.status) \(.gaps[0].code)"' <<<"$json")"

  bash "$SCRIPT" identity --repo "$ho" --file CLAUDE.md --start 7 --direction demote --destination skill --json >/dev/null 2>&1
  assert_eq "identity takes no --json" "2" "$?"
  assert_eq "identity accepts --repo as --root" \
    "$(bash "$SCRIPT" identity --root "$ho" --file CLAUDE.md --start 7 --direction demote --destination skill)" \
    "$(bash "$SCRIPT" identity --repo "$ho" --file CLAUDE.md --start 7 --direction demote --destination skill)"
fi

multi="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$multi" init -q .
printf '# Open\n\n```sh\nmust stay inside the fence\n' >"$multi/a.md"
: >"$multi/b.md"
printf -- '---\npaths: x\n---\n# Second\n\nYou must run `*.py` checks.\n' >"$multi/c.md"
printf '# Tail\n\nNo trailing newline here' >"$multi/d.md"
out="$(run --root "$multi" -- a.md b.md c.md d.md)"
assert_has "an unterminated fence in the first file ends that file only" "$out" "$(printf 'SECTION\ta.md\t1\t4\t1\tOpen')"
assert_lacks_sub "fence state does not leak into the next file" "$(grep '^SIGNAL' <<<"$out" | grep -v 'c.md' || true)" "SIGNAL"
assert_has "an empty file between non-empty files still gets its FILE row" "$out" "$(printf 'FILE\tb.md\tother\t0')"
assert_lacks_sub "an empty file gets no SECTION row" "$out" "$(printf 'SECTION\tb.md')"
assert_has "frontmatter in a later file is skipped from that file's line 1" "$out" "$(printf 'SECTION\tc.md\t4\t6\t1\tSecond')"
assert_has "per-file line numbers restart in each file" "$out" "$(printf 'SIGNAL\tc.md\t4\t1\tmust')"
assert_has "per-file hints restart in each file" "$out" "$(printf 'HINT\tc.md\t4\text\t.py')"
assert_has "FILE total_lines counts newlines, like wc -l" "$out" "$(printf 'FILE\td.md\tother\t2')"
assert_has "a section still runs to an unterminated last line" "$out" "$(printf 'SECTION\td.md\t1\t3\t1\tTail')"
assert_has "the multi-file sweep counts every file" "$out" "$(printf 'SUMMARY\t4\t0\t3\t0')"

out="$(run --root "$multi" -- "$multi/c.md")"
assert_has "an absolute named path keeps its path in TSV mode" "$out" "$(printf 'FILE\t%s\tother\t6' "$multi/c.md")"
assert_has "an absolute named path gets its sections" "$out" "$(printf 'SECTION\t%s\t4\t6\t1\tSecond' "$multi/c.md")"

chmod 000 "$multi/b.md"
if [[ ! -r "$multi/b.md" ]]; then
  printf '# Again\n' >"$multi/e.md"
  out="$(run --root "$multi" -- a.md b.md e.md)"
  assert_has "an unreadable file still gets its FILE row" "$out" "$(printf 'FILE\tb.md\tother\t0')"
  assert_has "a file after an unreadable one is still read" "$out" "$(printf 'SECTION\te.md\t1\t1\t1\tAgain')"
else
  printf 'skip: an unreadable file in a multi-file sweep (running as root, so chmod 000 cannot make it unreadable)\n'
fi
chmod 644 "$multi/b.md"

codeonly="$(mktemp -d "$TMP/x.XXXX")" || exit 2
git -C "$codeonly" init -q .
printf 'x\n' >"$codeonly/main.sh"
commit_all "$codeonly"
printf '# Untracked\n\nYou must not see this.\n' >"$codeonly/NOTES.md"
out="$(run --root "$codeonly")"
assert_has "a repo with tracked files but no tracked markdown sweeps no untracked markdown" "$out" "$(printf 'SUMMARY\t0\t0\t0\t0')"

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
[[ $FAILED -eq 0 ]] || exit 1
exit 0
