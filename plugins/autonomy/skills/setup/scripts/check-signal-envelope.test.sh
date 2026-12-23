#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$SELF_DIR/check-signal-envelope.mjs"

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}

if ! command -v node >/dev/null 2>&1; then
  echo "SKIP: node not installed" >&2
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/binding.json" <<'JSON'
{
  "triggers": {
    "surfaces": {
      "detector": { "class": "temporal", "scheduler_class": "ci-cron" },
      "twice": { "class": "temporal", "scheduler_class": "ci-cron" },
      "events": { "class": "tracker-vcs-event" }
    }
  },
  "routines": {
    "surfaces": {
      "cron": { "class": "temporal", "scheduler_class": "ci-cron" },
      "local": { "class": "temporal", "scheduler_class": "local-scheduler", "artifact_schemes": ["artifact"] },
      "twice": { "class": "temporal", "scheduler_class": "ci-cron" }
    },
    "enabled": {
      "sweep": { "source_surface": "cron", "enabled": true },
      "stopped": { "source_surface": "local", "enabled": false }
    }
  }
}
JSON
cat >"$tmp/security.json" <<'JSON'
{
  "admission": {
    "classification": {
      "temporal": {
        "sweep": {
          "class": "C1",
          "source_surface": "cron",
          "run_link_prefix": "https://ci.example/o/r/runs",
          "producer_identity": "workflow://sweep.yml"
        }
      }
    }
  }
}
JSON

expect() {
  local name="$1" want_code="$2" want="$3" extra="$4" out code
  shift 4
  # shellcheck disable=SC2016 # JS template literals stay literal in single-quoted -e
  node -e '
    const base = {
      "schema_version": "1.0",
      "signal.class": "temporal",
      "signal.transport": "poll",
      "signal.provenance": "system",
      "signal.identity": "autonomy:envelope-test",
      "signal.raw_link": "https://ci.example/o/r/runs/1",
      "signal.traceparent": "00-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-bbbbbbbbbbbbbbbb-01",
      "signal.source_surface": "cron",
      "signal.routine": "sweep",
      "signal.producer_identity": "workflow://sweep.yml",
    };
    const extra = JSON.parse(process.argv[1]);
    for (const [key, value] of Object.entries(extra)) {
      if (value === null) delete base[`signal.${key}`];
      else base[`signal.${key}`] = value;
    }
    const fence = "`".repeat(3);
    console.log(`<!-- autonomy:signal:v1 -->\n${fence}json\n${JSON.stringify(base)}\n${fence}`);
  ' "$extra" >"$tmp/envelope.md"
  out="$(node "$CHECK" "$tmp/envelope.md" --binding "$tmp/binding.json" "$@" 2>&1)"
  code=$?
  out="$(sed -e "s#^- $tmp/envelope.md: ##" -e 's/ — .*//' <<<"$out")"
  if [[ $code -ne $want_code ]]; then
    fail "$name: exit $code, want $want_code; output: $out"
  elif [[ "$out" != "$want" ]]; then
    fail "$name: got: $out; want: $want"
  else
    ok "$name"
  fi
}
FAILED="Signal-envelope conformance FAILED:"
PASSED="Signal-envelope conformance OK: 1 envelope(s) checked."
SEC=(--security-binding "$tmp/security.json")

expect "ratified_routine" 0 "$PASSED" '{"work_class":"C1"}' "${SEC[@]}"
expect "class_without_security_binding" 1 "$FAILED
signal.work_class \"C1\" cannot be verified without --security-binding" '{"work_class":"C1"}'
expect "ratified_entry_mismatches_in_order" 1 "$FAILED
signal.source_surface \"local\" is not the surface the binding's routines.enabled entry records for \"sweep\" (\"cron\")
signal.source_surface \"local\" is not the emitting surface the security binding ratifies for routine \"sweep\" (\"cron\")
signal.work_class \"C2\" does not match the class the security binding ratifies for routine \"sweep\" (\"C1\")
signal.raw_link \"https://other.example/1\" is outside the run-link namespace the security binding ratifies for routine \"sweep\" (\"https://ci.example/o/r/runs\")
signal.producer_identity \"workflow://x.yml\" does not match the producer the security binding ratifies for routine \"sweep\" (\"workflow://sweep.yml\")" \
  '{"work_class":"C2","source_surface":"local","raw_link":"https://other.example/1","producer_identity":"workflow://x.yml"}' "${SEC[@]}"
expect "class_never_ratified" 1 "$FAILED
signal.routine \"stopped\" is not enabled in the binding's routines.enabled entry
signal.work_class \"C1\" has no admission.classification.temporal object entry for routine \"stopped\" in the security binding" \
  '{"work_class":"C1","source_surface":"local","routine":"stopped"}' "${SEC[@]}"
expect "routine_not_recorded" 1 "$FAILED
signal.routine \"constructor\" has no routines.enabled entry in the autonomy binding" '{"routine":"constructor"}'
expect "routine_not_an_identity" 1 "$FAILED
signal.routine \"Bad Name\" is not a routine identity" '{"routine":"Bad Name"}'
expect "routine_empty" 1 "$FAILED
signal.routine must be a nonempty routine identity when the key is present" '{"routine":""}'
expect "routine_missing_on_routines_surface" 1 "$FAILED
signal.routine missing (required for temporal signals from a routines-section surface)" '{"routine":null}'
expect "detector_surface" 0 "$PASSED" '{"routine":null,"producer_identity":null,"source_surface":"detector"}'
expect "detector_with_class_and_producer" 1 "$FAILED
signal.work_class \"C1\" is stamped on a detector-fired temporal signal (no routine identity claimed)
signal.producer_identity is stamped on a detector-fired temporal signal (no routine identity claimed)" \
  '{"routine":null,"work_class":"C1","source_surface":"detector"}'
expect "surface_in_two_sections" 1 "$FAILED
signal.source_surface \"twice\" is recorded by more than one binding section" '{"source_surface":"twice"}'
expect "surface_not_temporal" 1 "$FAILED
signal.source_surface \"events\" resolves to a \"tracker-vcs-event\" surface" '{"source_surface":"events"}'
expect "local_scheduler_link" 1 "$FAILED
signal.routine \"stopped\" is not enabled in the binding's routines.enabled entry" \
  '{"source_surface":"local","routine":"stopped","raw_link":"artifact://run/1"}'
expect "ci_cron_link" 1 "$FAILED
signal.raw_link \"artifact://run/1\" is not a durable absolute reference (this origin requires an absolute https URL)" \
  '{"raw_link":"artifact://run/1"}'

echo
echo "Passed: $PASS  Failed: $FAIL"
((FAIL == 0))
