#!/usr/bin/env bash
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$DIR/../../.." && pwd)" || exit 2
SCHEMA="$ROOT/docs/contracts/ecosystem-commands/ecosystem.schema.json"
OVERRIDE_SCHEMA="$ROOT/docs/contracts/ecosystem-commands/ecosystem-override.schema.json"
EXAMPLES=(
  docs/contracts/ecosystem-commands/examples/bash.yaml
  docs/contracts/ecosystem-commands/examples/dotnet.yaml
  docs/contracts/ecosystem-commands/examples/go.yaml
  docs/contracts/ecosystem-commands/examples/python.yaml
)
validator="${CHECK_JSONSCHEMA_BIN:-check-jsonschema}"
if ! command -v "$validator" >/dev/null 2>&1; then
  printf 'skip: %s not on PATH; the ecosystem example cases did not run\n' "$validator"
  exit 0
fi

pass=0 fail=0
ok() {
  pass=$((pass + 1))
  printf 'ok: %s\n' "$1"
}
bad() {
  fail=$((fail + 1))
  printf 'FAIL: %s\n' "$1"
}
# shellcheck source=scripts/lib/schema-examples.sh
source "$ROOT/scripts/lib/schema-examples.sh" || exit 2

accept_all "$ROOT/" "" "${EXAMPLES[@]}"

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
grep -v '^globs:' "$ROOT/${EXAMPLES[0]}" >"$tmp/no-globs.yaml"
rejects "an example without globs" "$tmp/no-globs.yaml"

write_requires() {
  cases+=("$3")
  printf 'globs: ["*.yml"]\ncheck-cmd: "node tools/policy.mjs"\nrequires:\n  %s:\n    - name: ajv\n%b' "$1" "$2" >"$tmp/$3.yaml"
}
probe='      probe: "test -d tools/node_modules/ajv"\n'

cases=()
write_requires check-cmd '      probe: "test -d tools/node_modules/ajv"\n      hint: "npm ci in tools/"\n' requires-ok
printf 'globs: ["*.yml"]\ngates:\n  - name: policy\n    cmd: "node tools/policy.mjs"\n    requires:\n      - name: ajv\n        probe: "test -d tools/node_modules/ajv"\n        run-from: ecosystem\n' >"$tmp/requires-gate-ok.yaml"
cases+=(requires-gate-ok)
write_requires check-cmd "$probe"'      install:\n        manager: npm\n        lockfile: tools/package-lock.json\n' install-ok
accept_all "$tmp/" .yaml "${cases[@]}"

cases=()
write_requires check-cmd '      hint: "npm ci in tools/"\n' requires-no-probe
write_requires lint-cmd '      probe: "test -d tools/node_modules/ajv"\n' requires-bad-key
write_requires check-cmd '      probe: "test -d tools/node_modules/ajv"\n      run-from: elsewhere\n' requires-bad-run-from
write_requires check-cmd "$probe"'      install:\n        manager: npm\n        lockfile: tools/package-lock.json\n        command: "npm install"\n' install-extra-key
write_requires check-cmd "$probe"'      install:\n        manager: uv\n        lockfile: uv.lock\n' install-bad-manager
write_requires check-cmd "$probe"'      install:\n        manager: npm\n' install-no-lockfile
write_requires check-cmd "$probe"'      install:\n        manager: npm\n        lockfile: ../package-lock.json\n' install-escapes
write_requires check-cmd "$probe"'      install:\n        manager: npm\n        lockfile: /package-lock.json\n' install-absolute
reject_all "$tmp/" .yaml "${cases[@]}"

grep -v '^globs:' "$tmp/requires-ok.yaml" >"$tmp/override-ok.yaml"
printf 'test-cmd: "bats tests"\nrequires:\n  check-cmd: null\n' >"$tmp/override-clears-requires.yaml"
printf 'test-cmd: ["bats", "tests"]\n' >"$tmp/override-bad-type.yaml"
write_requires check-cmd '      hint: "npm ci in tools/"\n' override-no-probe
SCHEMA="$OVERRIDE_SCHEMA" accept_all "$tmp/" .yaml override-ok override-clears-requires requires-ok
SCHEMA="$OVERRIDE_SCHEMA" reject_all "$tmp/" .yaml override-bad-type override-no-probe
if "$validator" --schemafile "$SCHEMA" "$tmp/override-clears-requires.yaml" >/dev/null 2>&1; then
  bad "a file with no globs validates as a complete record"
else
  ok "a file with no globs is rejected as a complete record"
fi

cat >"$tmp/strict.schema.json" <<EOF
{
  "\$schema": "https://json-schema.org/draft/2020-12/schema",
  "\$ref": "file://$OVERRIDE_SCHEMA",
  "unevaluatedProperties": false
}
EOF
printf 'test_cmd: "bats tests"\n' >"$tmp/misspelled-key.yaml"
if out="$("$validator" --schemafile "$tmp/strict.schema.json" "$tmp/override-ok.yaml" 2>&1)"; then
  ok "a schema that closes the unknown keys accepts the known ones"
else
  bad "a schema that closes the unknown keys refuses the known ones: $out"
fi
if "$validator" --schemafile "$tmp/strict.schema.json" "$tmp/misspelled-key.yaml" >/dev/null 2>&1; then
  bad "a schema that closes the unknown keys accepts a misspelled one"
else
  ok "a schema that closes the unknown keys refuses a misspelled one"
fi

printf 'PASS=%d FAIL=%d\n' "$pass" "$fail"
((fail == 0))
