#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/real-tool.sh
source "$SCRIPT_DIR/../lib/real-tool.sh"
ZONE="$SCRIPT_DIR/context-zone.sh"
FIXTURE="$SCRIPT_DIR/context-zone.fixtures.mjs"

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

WORK="$(mktemp -d)"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

if ! command -v node >/dev/null 2>&1; then
  fail "node is needed to read $FIXTURE"
  echo
  echo "PASS=$PASS FAIL=$FAIL"
  exit 1
fi

# layout <root> <sid> <zone> <minutes-from-now> [dir]: one snapshot on the real clock.
# shellcheck disable=SC2016 # the script is node's, not the shell's
LAYOUT_ONE='
  import { mkdirSync, writeFileSync } from "node:fs";
  const [, root, sid, zone, minutes, dir] = process.argv;
  const iso = (ms) => new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");
  const at = `${root}/.claude/${dir || "context-usage"}/context`;
  mkdirSync(at, { recursive: true });
  writeFileSync(`${at}/${sid}.json`, JSON.stringify({
    captured_at: iso(Date.now()), valid_until: iso(Date.now() + Number(minutes) * 60000), session_id: sid, zone,
  }));
'
layout() { node --input-type=module -e "$LAYOUT_ONE" "$@"; }

resolve() { HOME="$1" bash "$ZONE" "$2"; }

expect() {
  local label="$1" want="$2" home="$3" sid="$4" got rc
  got="$(resolve "$home" "$sid" 2>"$WORK/stderr.log")"
  rc=$?
  if [[ "$got" == "$want" && $rc -eq 0 && ! -s "$WORK/stderr.log" ]]; then
    ok "$label → $want"
  else
    fail "$label: want '$want' rc 0 and no stderr, got '$got' rc $rc stderr '$(<"$WORK/stderr.log")'"
  fi
}

resolve_pinned() {
  local home="$1" sid="$2" now="$3"
  (
    # shellcheck disable=SC2329,SC2059,SC2154 # imported by the child bash, not called here; forwards the caller's format verbatim; PINNED_NOW is set on the child's command line
    printf() {
      if [[ "${1:-}" == "-v" && "${3:-}" == *'%('*')T'* ]]; then
        builtin printf -v "$2" '%s' "$PINNED_NOW"
        return
      fi
      builtin printf "$@"
    }
    export -f printf
    PINNED_NOW="$now" HOME="$home" bash "$ZONE" "$sid" 2>&1
  )
}

FX="$WORK/fixture"
# shellcheck disable=SC2016 # the script is node's, not the shell's
FX_LAYOUT='
  import { mkdirSync, writeFileSync } from "node:fs";
  import { pathToFileURL } from "node:url";
  const [, fixture, root] = process.argv;
  const cases = (await import(pathToFileURL(fixture).href)).default;
  const out = [];
  cases.forEach((c, i) => {
    const at = `${root}/${i}/.claude/${c.dir ?? "context-usage"}/context`;
    mkdirSync(at, { recursive: true });
    const body = (s) => ("raw" in s ? s.raw : JSON.stringify(s));
    if (c.snapshot !== null) writeFileSync(`${at}/${c.sid}.json`, body(c.snapshot));
    for (const [rel, s] of Object.entries(c.plant ?? {})) writeFileSync(`${root}/${i}/.claude/${rel}`, body(s));
    out.push([i, c.sid, c.now, c.expect, c.name].join("\x1f"));
  });
  process.stdout.write(out.join("\n") + "\n");
'
if FX_LIST=$(node --input-type=module -e "$FX_LAYOUT" "$FIXTURE" "$FX"); then
  fx_cases=0
  while IFS=$'\x1f' read -r fx_i fx_sid fx_now fx_want fx_name; do
    fx_cases=$((fx_cases + 1))
    fx_got=$(resolve_pinned "$FX/$fx_i" "$fx_sid" "$fx_now")
    if [[ "$fx_got" == "$fx_want" ]]; then
      ok "fixture '$fx_name' → $fx_want"
    else
      fail "fixture '$fx_name': want '$fx_want', got '$fx_got'"
    fi
  done <<<"$FX_LIST"
  ((fx_cases > 0)) || fail "fixture: read no cases from $FIXTURE"
else
  fail "fixture: node could not read $FIXTURE"
fi

H="$WORK/h-live"
layout "$H" live moderate 5
expect "live clock: valid_until 5 min ahead" moderate "$H" live
layout "$H" gone moderate -1
expect "live clock: valid_until 1 min behind" unknown "$H" gone

HB="$WORK/h-both"
layout "$HB" b1 light 5 context-guard
layout "$HB" b1 heavy 5
expect "snapshot under both directories: the new one wins" heavy "$HB" b1

for sid in live gone nosuchsession; do
  OUT="$(resolve "$H" "$sid" 2>/dev/null)"
  case "$OUT" in
    light | moderate | heavy | unknown) ok "single vocabulary word for '$sid' ($OUT)" ;;
    *) fail "stdout not one vocabulary word for '$sid': '$OUT'" ;;
  esac
done

FAKEBIN="$WORK/fakebin"
mkdir -p "$FAKEBIN"
# portability-ok: the word date names a tool to shim, not a date call
for t in bash sh cat date dirname basename mktemp mkdir rm mv sleep tr grep sed find wc tail printf env; do
  real_t="$(real_tool::path "$t" 2>/dev/null)" || continue
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$real_t" >"$FAKEBIN/$t"
  chmod +x "$FAKEBIN/$t"
done
GOT="$(HOME="$H" PATH="$FAKEBIN" bash "$ZONE" live 2>/dev/null)"
RC=$?
if [[ "$GOT" == "unknown" && $RC -eq 0 ]]; then ok "jq absent → unknown (fail-open)"; else fail "jq absent: got '$GOT' rc $RC"; fi

TRACE_PAT='^\++ (jq|git|date|mktemp|sed|grep|awk|cat|mkdir|mv|rm|tr|head|tail|cut|wc|uname|dirname|basename|readlink|sort|find|chmod|touch|sleep|expr|stat|cygpath|bash|node) '
# trace_count <ERE> <xtrace-log> -> the match count as a bare integer
# portability-ok: the command words inside the caller's ERE are grep patterns over an xtrace log, not calls; -cd is tr's flag
trace_count() {
  grep -cE "$1" "$2" 2>/dev/null | tr -cd '0-9'
}
TRACE_LOG="$WORK/zone-xtrace.log"
HOME="$H" BASH_XTRACEFD=9 bash -x "$ZONE" live >/dev/null 2>/dev/null 9>"$TRACE_LOG"
if [[ -s "$TRACE_LOG" ]]; then ok "trace: the read path was traced"; else fail "trace: no usable xtrace captured"; fi
T_ALL=$(trace_count "$TRACE_PAT" "$TRACE_LOG")
T_JQ=$(trace_count '^\++ jq ' "$TRACE_LOG")
if [[ "$T_ALL" == "1" && "$T_JQ" == "1" ]]; then
  ok "trace: a read spawns exactly one process, one jq pass"
else
  fail "trace: a read spawns $T_ALL processes ($T_JQ jq), budget is one jq"
fi

resolve_no_t() {
  local home="$1" sid="$2" log="$3"
  (
    # shellcheck disable=SC2329,SC2059 # imported by the child bash, not called here; forwards the caller's format verbatim
    printf() {
      if [[ "${1:-}" == "-v" && "${3:-}" == *'%('*')T'* ]]; then return 1; fi
      builtin printf "$@"
    }
    export -f printf
    HOME="$home" BASH_XTRACEFD=9 bash -x "$ZONE" "$sid" 2>/dev/null 9>"$log"
  )
}
FB_LOG="$WORK/zone-xtrace-fallback.log"
FB_OUT=$(resolve_no_t "$H" live "$FB_LOG")
if [[ "$FB_OUT" == "moderate" ]]; then
  ok "fallback: a fresh snapshot still reads when printf has no %()T"
else
  fail "fallback: want moderate without %()T, got '$FB_OUT'"
fi
FB_DATE=$(trace_count '^\++ date ' "$FB_LOG") # portability-ok: the word date is a grep pattern over an xtrace log, not a date call
if [[ "$FB_DATE" == "1" ]]; then
  ok "fallback: the clock comes from exactly one date process there"
else
  fail "fallback: $FB_DATE date process(es) without %()T, want exactly 1 (shim not imported?)"
fi
FB_OLD=$(resolve_no_t "$H" gone "$WORK/zone-xtrace-fallback-stale.log")
if [[ "$FB_OLD" == "unknown" ]]; then
  ok "fallback: valid_until still holds on the date clock"
else
  fail "fallback: expired snapshot want unknown without %()T, got '$FB_OLD'"
fi

echo
echo "PASS=$PASS FAIL=$FAIL"
[[ $FAIL -eq 0 ]]
