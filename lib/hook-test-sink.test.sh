#!/usr/bin/env bash

set -uo pipefail

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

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

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT

# shellcheck source=hook-test-sink.sh
source "$LIB_DIR/hook-test-sink.sh"
# shellcheck source=hook-telemetry.sh
source "$LIB_DIR/hook-telemetry.sh"
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

emit_with_sink() {
  local rc_file="$WORK/emit.rc"
  EMIT_OUT=$(
    export HOOK_TELEMETRY_SINK="$1"
    hook::emit_telemetry t-hook PostToolUse ok "$EPOCHREALTIME" '{"tool":"Write"}' "${2:-}"
    echo $? >"$rc_file"
    wait
  )
  EMIT_RC=$(<"$rc_file")
}

: >"$WORK/plain-file"
errf="$WORK/guard.err"
for guard_case in "unset|-u WORK" "a file|WORK=$WORK/plain-file" "a missing path|WORK=$WORK/missing-dir"; do
  guard_label=${guard_case%%|*}
  guard_env=${guard_case#*|}
  read -ra guard_args <<<"$guard_env"
  out=$(env "${guard_args[@]}" "$BASH" -c 'source "$1" && make_sink :' _ "$LIB_DIR/hook-test-sink.sh" 2>"$errf")
  rc=$?
  if [[ $rc -eq 2 && -z "$out" ]] && grep -q 'WORK' "$errf"; then
    ok "make_sink: WORK $guard_label -> status 2, message on stderr, no path"
  else
    fail "make_sink: WORK $guard_label: expected status 2, a message and no path; got status $rc, out [$out], err [$(<"$errf")]"
  fi
done
unset guard_case guard_label guard_env guard_args out rc

CAP_B="$WORK/cap-b"
: >"$CAP_B"
if ! wait_for_sink "$CAP_B" 5; then
  ok "wait_for_sink: an existing but empty file does not count as delivered"
else
  fail "wait_for_sink: returned 0 for an empty file"
fi

CAP_C="$WORK/cap-c"
TEE=$(command -v tee)
for args_sink in "$TEE $CAP_C" "tee $CAP_C"; do
  rm -f "$CAP_C"
  emit_with_sink "$args_sink" "$WORK"
  if [[ ! -e "$CAP_C" ]]; then
    ok "command-with-args sink [${args_sink%% *}...]: nothing is delivered"
  else
    fail "command-with-args sink [$args_sink] delivered: $(<"$CAP_C")"
  fi
  if [[ $EMIT_RC -eq 0 && -z "$EMIT_OUT" ]]; then
    ok "command-with-args sink [${args_sink%% *}...]: fail-open, status 0, silent stdout"
  else
    fail "command-with-args sink [$args_sink]: status $EMIT_RC, stdout [$EMIT_OUT]"
  fi
done
unset args_sink
rm -f "$CAP_C"
sink_c=$(make_sink "cat >\"$CAP_C\"")
emit_with_sink "$sink_c" "$WORK"
if wait_for_sink "$CAP_C"; then
  ok "single-path stub: the envelope is delivered"
else
  fail "single-path stub: nothing was delivered"
fi
if grep -q '"hook":"t-hook"' "$CAP_C" 2>/dev/null; then
  ok "single-path stub: the delivered document is the telemetry envelope"
else
  fail "single-path stub: unexpected capture: $(cat "$CAP_C" 2>/dev/null)"
fi

SCHEMA="$LIB_DIR/../schemas/hook-telemetry/envelope.schema.json"
[[ -s "$SCHEMA" ]] || SCHEMA="$LIB_DIR/../docs/conventions/hook-telemetry/envelope.schema.json"
CAP_E="$WORK/cap-e"
sink_e=$(make_sink "cat >\"$CAP_E\"")
emit_with_sink "$sink_e" "$WORK"
if ! wait_for_sink "$CAP_E"; then
  fail "check_envelope: the real hook::emit_telemetry envelope never arrived"
fi
ENV_GOOD="$WORK/env-good.json"
cp "$CAP_E" "$ENV_GOOD"

expect_envelope() {
  local want="$1" label="$2" err="$WORK/env.err" rc
  check_envelope "${@:3}" 2>"$err"
  rc=$?
  if [[ $want == pass && $rc -eq 0 && ! -s "$err" ]]; then
    ok "check_envelope: $label passes"
  elif [[ $want == fail && $rc -ne 0 && $(wc -l <"$err") -eq 1 ]]; then
    ok "check_envelope: $label fails ($(<"$err"))"
  else
    fail "check_envelope: $label: wanted $want, got status $rc, stderr [$(<"$err")]"
  fi
}

mutate() {
  jq -c "$2" "$ENV_GOOD" >"$WORK/$1.json"
  printf '%s' "$WORK/$1.json"
}
schema_with() {
  jq "$2" "$SCHEMA" >"$WORK/$1.schema.json"
  printf '%s' "$WORK/$1.schema.json"
}

expect_envelope pass "the real hook::emit_telemetry envelope against the real schema" "$ENV_GOOD"
expect_envelope pass "an explicit schema-file argument" "$ENV_GOOD" "$SCHEMA"
HOOK_ENVELOPE_SCHEMA="$SCHEMA" expect_envelope pass "the HOOK_ENVELOPE_SCHEMA override" "$ENV_GOOD"

home_case() {
  local label="$1" repo="$WORK/home-${RANDOM}" home
  shift
  mkdir -p "$repo/lib"
  cp "$LIB_DIR/hook-test-sink.sh" "$repo/lib/"
  for home in "$@"; do
    if [[ "$home" == schemas ]]; then
      mkdir -p "$repo/schemas/hook-telemetry"
      cp "$SCHEMA" "$repo/schemas/hook-telemetry/envelope.schema.json"
    else
      mkdir -p "$repo/docs/$home/hook-telemetry"
      cp "$SCHEMA" "$repo/docs/$home/hook-telemetry/envelope.schema.json"
    fi
  done
  if (
    unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
    git init -q "$repo" &&
      . "$repo/lib/hook-test-sink.sh" &&
      check_envelope "$ENV_GOOD" 2>"$WORK/home.err"
  ); then
    ok "check_envelope: the default schema resolves $label"
  else
    fail "check_envelope: the default schema should resolve $label: $(<"$WORK/home.err")"
  fi
}
home_case "under schemas/" schemas

mapfile -t REQUIRED < <(jq -r '.required[]' "$SCHEMA")
if ((${#REQUIRED[@]} > 0)); then
  ok "the real schema lists ${#REQUIRED[@]} required fields"
else
  fail "the real schema lists no required fields"
fi
for field in "${REQUIRED[@]}"; do
  expect_envelope fail "missing $field" "$(mutate "no-$field" "del(.$field)")"
done
expect_envelope fail "duration_ms as a string" "$(mutate dur-str '.duration_ms = "12"')"
expect_envelope fail "duration_ms negative" "$(mutate dur-neg '.duration_ms = -1')"
expect_envelope fail "duration_ms a float" "$(mutate dur-float '.duration_ms = 1.5')"
expect_envelope pass "duration_ms a whole number written as a float" "$(mutate dur-whole '.duration_ms = 3.0')"
expect_envelope fail "status as a number" "$(mutate status-num '.status = 1')"
expect_envelope fail "data as an array" "$(mutate data-arr '.data = []')"
expect_envelope fail "an optional property with the wrong type" "$(mutate sid-num '.session_id = 5')"
expect_envelope pass "an unknown extra property" "$(mutate extra '.extra = true')"
printf 'not json\n' >"$WORK/env-text.json"
expect_envelope fail "non-JSON text" "$WORK/env-text.json"
printf '[]\n' >"$WORK/env-array.json"
expect_envelope fail "a JSON array" "$WORK/env-array.json"
: >"$WORK/env-empty.json"
expect_envelope fail "an empty envelope file" "$WORK/env-empty.json"
expect_envelope fail "a missing envelope file" "$WORK/env-absent.json"
expect_envelope fail "no envelope argument"

expect_envelope fail "a missing schema path" "$ENV_GOOD" "$WORK/no-such.schema.json"
: >"$WORK/empty.schema.json"
expect_envelope fail "an empty schema file" "$ENV_GOOD" "$WORK/empty.schema.json"
expect_envelope fail "a schema with an empty required list" "$ENV_GOOD" "$(schema_with norequired '.required = []')"
expect_envelope fail "a schema with no required list" "$ENV_GOOD" "$(schema_with nokey 'del(.required)')"

expect_envelope fail "the good envelope against a schema copy that requires a new field" "$ENV_GOOD" "$(schema_with added '.required += ["added_field"] | .properties.added_field = {type: "string"}')"
expect_envelope fail "the good envelope against a schema copy that retypes hook" "$ENV_GOOD" "$(schema_with retyped '.properties.hook.type = "integer"')"
expect_envelope fail "the good envelope against a schema copy that raises the duration_ms minimum" "$ENV_GOOD" "$(schema_with minimum '.properties.duration_ms.minimum = 1000000')"
expect_envelope pass "an envelope without data against a schema copy that no longer requires it" "$(mutate no-data-relaxed 'del(.data)')" "$(schema_with relaxed 'del(.required[] | select(. == "data"))')"

echo
echo "PASS=$PASS FAIL=$FAIL"
[[ $FAIL -eq 0 ]]
