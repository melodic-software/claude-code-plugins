# shellcheck shell=bash
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$DIR/../../.." && pwd)" || exit 2
SCHEMA="$DIR/candidate-handoff.schema.json"
EXAMPLES=(
  docs/contracts/candidate-handoff/examples/ok.json
  docs/contracts/candidate-handoff/examples/partial.json
  docs/contracts/candidate-handoff/examples/gap.json
)
validator="${CHECK_JSONSCHEMA_BIN:-check-jsonschema}"
if ! command -v "$validator" >/dev/null 2>&1; then
  printf 'skip: %s not on PATH; the candidate-handoff example cases did not run\n' "$validator"
  exit 0
fi
unset CH_VERSION CH_STATUS CH_ELAPSED CH_TOP_EXTRA CH_PRODUCER_EXTRA CH_PATH CH_LINE CH_STEP CH_CONF CH_CAND_EXTRA

pass=0 fail=0
ok() {
  pass=$((pass + 1))
  printf 'ok: %s\n' "$1"
}
bad() {
  fail=$((fail + 1))
  printf 'FAIL: %s\n' "$1"
}
accepts() {
  local out
  if out="$("$validator" --schemafile "$SCHEMA" "$2" 2>&1)"; then
    ok "$1 validates"
  else
    bad "$1 does not validate: $out"
  fi
}
rejects() {
  if "$validator" --schemafile "$SCHEMA" "$2" >/dev/null 2>&1; then
    bad "$1 validates"
  else
    ok "$1 is rejected"
  fi
}

for f in "${EXAMPLES[@]}"; do
  accepts "$f" "$ROOT/$f"
done

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT

candidate() {
  printf '{"id":"d:a","dimension":"d","summary":"s","locations":[{"path":"%s"%s}],"evidence":"e","rung":%s,"confidence":"%s","human_gated":false%s}' \
    "${CH_PATH:-a.txt}" "${CH_LINE:-}" "${CH_STEP:-2}" "${CH_CONF:-medium-high}" "${CH_CAND_EXTRA:-}"
}
write_case() (
  name="$1" candidates="$2" gaps="$3"
  shift 3
  for assignment in "$@"; do
    export "${assignment?}"
  done
  [[ "$candidates" == default ]] && candidates="$(candidate)"
  printf '{"schema_version":"%s","producer":{"plugin":"p","skill":"s"%s},"repo":"/r","status":"%s","elapsed_ms":%s,"candidates":[%s],"gaps":[%s]%s}\n' \
    "${CH_VERSION:-candidate-handoff/v1}" "${CH_PRODUCER_EXTRA:-}" "${CH_STATUS:-ok}" "${CH_ELAPSED:-1}" \
    "$candidates" "$gaps" "${CH_TOP_EXTRA:-}" >"$tmp/$name.json"
)
GAP='{"code":"tool-missing","surface":"t","detail":"d"}'

write_case open-metrics default "" 'CH_CAND_EXTRA=,"metrics":{"any":{"nested":[1,2]}},"size_hint":"M"'
write_case repo-wide-path default "" CH_PATH=.
write_case with-line default "" 'CH_LINE=,"line":7'
write_case lower-confidence default "" CH_STEP=2 CH_CONF=low
write_case partial-generated default "$GAP" CH_STATUS=partial
write_case gap-generated "" "$GAP" CH_STATUS=gap
for good_case in open-metrics repo-wide-path with-line lower-confidence partial-generated gap-generated; do
  accepts "$good_case" "$tmp/$good_case.json"
done

write_case unknown-top-level default "" 'CH_TOP_EXTRA=,"extra":1'
write_case unknown-producer-key default "" 'CH_PRODUCER_EXTRA=,"extra":1'
write_case unknown-candidate-key default "" 'CH_CAND_EXTRA=,"extra":1'
write_case unknown-location-key default "" 'CH_LINE=,"column":3'
write_case unknown-gap-key default '{"code":"c","surface":"s","detail":"d","extra":1}' CH_STATUS=partial
write_case missing-gaps-field default ""
sed 's/,"gaps":\[\]//' "$tmp/missing-gaps-field.json" >"$tmp/missing-gaps-field.tmp"
mv "$tmp/missing-gaps-field.tmp" "$tmp/missing-gaps-field.json"
write_case wrong-version default "" CH_VERSION=candidate-handoff/v2
write_case negative-elapsed default "" CH_ELAPSED=-1
write_case step-out-of-range default "" CH_STEP=5 CH_CONF=low
write_case confidence-above-step default "" CH_STEP=4 CH_CONF=high
write_case unknown-confidence default "" CH_CONF=medium
write_case unknown-size-hint default "" 'CH_CAND_EXTRA=,"size_hint":"XL"'
write_case line-zero default "" 'CH_LINE=,"line":0'
write_case absolute-path default "" CH_PATH=/etc/passwd
write_case parent-path default "" CH_PATH=src/../../x
write_case drive-letter-path default "" CH_PATH=C:/x
write_case backslash-path default "" 'CH_PATH=src\\main'
write_case ok-with-gap default "$GAP"
write_case partial-without-gap default "" CH_STATUS=partial
write_case gap-with-candidate default "$GAP" CH_STATUS=gap
write_case gap-without-gap "" "" CH_STATUS=gap
write_case unknown-status "" "" CH_STATUS=finished
for bad_case in unknown-top-level unknown-producer-key unknown-candidate-key unknown-location-key \
  unknown-gap-key missing-gaps-field wrong-version negative-elapsed step-out-of-range \
  confidence-above-step unknown-confidence unknown-size-hint line-zero absolute-path parent-path \
  drive-letter-path backslash-path ok-with-gap partial-without-gap gap-with-candidate \
  gap-without-gap unknown-status; do
  rejects "$bad_case" "$tmp/$bad_case.json"
done

printf 'PASS=%d FAIL=%d\n' "$pass" "$fail"
((fail == 0))
