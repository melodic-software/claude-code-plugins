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
sleep "${sleeps[n - 1]:-0.1}"
EOF
chmod +x "$stubs/node" "$stubs/python3"
PATH="$stubs:$PATH"
export STUB_COUNTER="$TMP_ROOT/count" STUB_SLEEPS="1 0.1 0.1"
cache="$TMP_ROOT/cache"
here="${HOSTNAME:-}/${OSTYPE:-}"
runs() { cat "$STUB_COUNTER" 2>/dev/null || echo 0; }
reset() { rm -f "$cache" "$STUB_COUNTER"; }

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
read -r first _ 2>/dev/null <"$cache"
rc2=0
STUB_FAIL=1 host_reference::cached "$cache" >/dev/null || rc2=$?
if ((rc == 1 && rc2 == 2)) && [[ "${first:-}" == 0 && "$(runs)" == 1 ]]; then
  ok "a failed reference run is cached as a failure, so the next push neither runs it nor reports it again"
else
  fail "want rc 1 then 2, a cached 0 and one run, got rc $rc then $rc2, cache '${first:-}' and $(runs) run(s)"
fi

reset
printf '150 %s %s\n' "$EPOCHSECONDS" "$here" >"$cache"
ms="$(host_reference::cached "$cache")"
if [[ "$ms" == 150 && "$(runs)" == 0 ]]; then
  ok "a fresh reference cached by this host is reused without running the workload"
else
  fail "want the cached 150 ms and no run, got '$ms' over $(runs) run(s)"
fi

reset
printf '150 %s other-host/msys\n' "$EPOCHSECONDS" >"$cache"
ms="$(host_reference::cached "$cache")"
key=""
read -r _ _ key 2>/dev/null <"$cache"
if [[ "$ms" != 150 && "$(runs)" == 3 && "$key" == "$here" ]]; then
  ok "a reference another host cached is timed again and replaced with this host's"
else
  fail "want a new reference keyed '$here', got '$ms' over $(runs) run(s), key '$key'"
fi

reset
rc=0
host_reference::cached "$cache" read >/dev/null || rc=$?
if ((rc == 2)) && [[ ! -e "$cache" && "$(runs)" == 0 ]]; then
  ok "read mode with no cached reference runs nothing and writes nothing"
else
  fail "want rc 2, no cache and no run in read mode, got rc $rc and $(runs) run(s)"
fi

if [[ -z "$(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'host-reference.*' -newer "$TMP_ROOT/bin" 2>/dev/null)" ]]; then
  ok "timing the reference leaves no temp directory"
else
  fail "timing the reference left: $(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'host-reference.*' -newer "$TMP_ROOT/bin")"
fi

test_harness::report
