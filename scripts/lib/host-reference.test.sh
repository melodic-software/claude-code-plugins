#!/usr/bin/env bash
set -uo pipefail

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "${TMP_ROOT:?}"' EXIT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=host-reference.sh
. "$SELF_DIR/host-reference.sh"
# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh"

stubs="$TMP_ROOT/bin"
mkdir -p "$stubs"
printf '#!/usr/bin/env bash\nexit 0\n' >"$stubs/node"
cat >"$stubs/python3" <<'EOF'
#!/usr/bin/env bash
n=$(($(cat "$STUB_COUNTER" 2>/dev/null || echo 0) + 1))
echo "$n" >"$STUB_COUNTER"
[[ -z "${STUB_FAIL:-}" ]] || exit 1
read -r -a sleeps <<<"$STUB_SLEEPS"
[[ -z "${STUB_PIDS:-}" ]] || echo "$$" >>"$STUB_PIDS"
exec sleep "${sleeps[n - 1]:-0.1}"
EOF
chmod +x "$stubs/node" "$stubs/python3"
PATH="$stubs:$PATH"
export TMPDIR="$TMP_ROOT/tmp"
mkdir -p "$TMPDIR"
export STUB_COUNTER="$TMP_ROOT/count" STUB_SLEEPS="1 0.1 0.1"
cache="$TMP_ROOT/cache"
here="${HOSTNAME:-}/${OSTYPE:-}"
runs() { cat "$STUB_COUNTER" 2>/dev/null || echo 0; }
own="$cache.${here//[^A-Za-z0-9._-]/_}"
reset() { rm -f "$cache".* "$STUB_COUNTER"; }

reset
ms="$(host_reference::cached "$cache")"
if [[ "$ms" =~ ^[0-9]+$ ]] && ((ms >= 90 && ms < 500)) && [[ "$(runs)" == 3 ]]; then
  ok "a cold 1 s first run among 0.1 s runs caches the median of three (${ms} ms)"
else
  fail "want the median of three runs near 100 ms after a cold 1 s run, got '${ms}' ms over $(runs) run(s)"
fi

if [[ "$(host_reference::scale 3000 333)" == 9990 && "$(host_reference::scale 3000 5000)" == 30000 ]]; then
  ok "the budget scales by the reference and stops at ten times the desk budget"
else
  fail "want 9990 for a 333 ms reference and 30000 for 5000 ms, got $(host_reference::scale 3000 333) and $(host_reference::scale 3000 5000)"
fi

reset
rc=0
STUB_FAIL=1 host_reference::cached "$cache" >/dev/null || rc=$?
read -r first _ 2>/dev/null <"$own"
rc2=0
STUB_FAIL=1 host_reference::cached "$cache" >/dev/null || rc2=$?
if ((rc == 1 && rc2 == 3)) && [[ "${first:-}" == 0 && "$(runs)" == 1 ]]; then
  ok "a failed reference run is cached as a failure, so the next push neither runs it nor reports it again"
else
  fail "want rc 1 then 3, a cached 0 and one run, got rc $rc then $rc2, cache '${first:-}' and $(runs) run(s)"
fi

reset
printf '150 %s %s\n' "$EPOCHSECONDS" "$here" >"$own"
ms="$(host_reference::cached "$cache")"
if [[ "$ms" == 150 && "$(runs)" == 0 ]]; then
  ok "a fresh reference cached by this host is reused without running the workload"
else
  fail "want the cached 150 ms and no run, got '$ms' over $(runs) run(s)"
fi

reset
printf '150 %s other-host/msys\n' "$EPOCHSECONDS" >"$own"
ms="$(host_reference::cached "$cache")"
key=""
read -r _ _ key 2>/dev/null <"$own"
if [[ "$ms" != 150 && "$(runs)" == 3 && "$key" == "$here" ]]; then
  ok "a reference another host cached is timed again and replaced with this host's"
else
  fail "want a new reference keyed '$here', got '$ms' over $(runs) run(s), key '$key'"
fi

reset
rc=0
host_reference::cached "$cache" read >/dev/null || rc=$?
if ((rc == 2)) && [[ ! -e "$own" && "$(runs)" == 0 ]]; then
  ok "read mode with no cached reference runs nothing and writes nothing"
else
  fail "want rc 2, no cache and no run in read mode, got rc $rc and $(runs) run(s)"
fi

reset
printf '0150 %s %s\n' "$EPOCHSECONDS" "$here" >"$own"
ms="$(host_reference::cached "$cache" 2>&1)"
if [[ "$ms" == 150 && "$(runs)" == 0 ]]; then
  ok "a cached reference with a leading zero reads as decimal 150 ms"
else
  fail "want 150 from a cached 0150, got '$ms' over $(runs) run(s)"
fi

reset
for h in host-a host-b host-a; do
  (HOSTNAME=$h && host_reference::cached "$cache" >/dev/null)
done
if [[ "$(runs)" == 6 && -e "$cache.host-a_${OSTYPE:-}" && -e "$cache.host-b_${OSTYPE:-}" ]]; then
  ok "two hosts sharing a clone keep one cached reference each, so neither times it again"
else
  fail "want 6 runs and one cache file per host after host-a, host-b, host-a, got $(runs) run(s) and: $(ls "$TMP_ROOT")"
fi

reset
export STUB_PIDS="$TMP_ROOT/pids" STUB_SLEEPS="5 5 5"
set -m
bash -c '. "$1" && host_reference::cached "$2"' _ "$SELF_DIR/host-reference.sh" "$cache" >/dev/null 2>&1 &
group=$!
set +m
for _ in {1..50}; do
  [[ -s "$STUB_PIDS" ]] && break
  sleep 0.1
done
kill -INT -- "-$group" 2>/dev/null
wait "$group"
alive=""
while IFS= read -r p; do
  kill -0 "$p" 2>/dev/null && alive+=" $p"
done <"$STUB_PIDS"
if [[ ! -e "$own" && -z "$alive" ]]; then
  ok "Ctrl-C while the reference is timed caches nothing and stops the workload"
else
  fail "Ctrl-C while timing left the cache as '$(cat "$own" 2>&1)' and the workload running:${alive:- none}"
  for p in $alive; do kill "$p" 2>/dev/null; done
fi
unset STUB_PIDS
STUB_SLEEPS="1 0.1 0.1"

if [[ -z "$(ls -A "$TMPDIR")" ]]; then
  ok "timing the reference, finished or interrupted, leaves no temp directory"
else
  fail "timing the reference left: $(ls -A "$TMPDIR")"
fi

test_harness::report
