#!/usr/bin/env bash
# test-scope: .github/scripts/release/resolve-main-tip.sh .github/workflows/release-generate-dependabot-changelog-fragments.yml .github/workflows/release-publish-plugins.yml
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/release/resolve-main-tip.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
http_pid=""
cleanup() {
  if [[ -n "$http_pid" ]]; then kill "$http_pid" 2>/dev/null || true; fi
  rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

real_git="$(command -v git)"
BIN="$TMP_ROOT/bin"
RUNNER="$TMP_ROOT/runner"
REMOTE="$TMP_ROOT/remote.git"
SEED="$TMP_ROOT/seed"
EMPTY_REMOTE="$TMP_ROOT/empty.git"
mkdir -p "$BIN" "$RUNNER"

"$real_git" init -q --bare "$REMOTE"
"$real_git" init -q "$SEED"
"$real_git" -C "$SEED" config user.name test
"$real_git" -C "$SEED" config user.email test@example.com
printf 'one\n' >"$SEED/a.txt"
"$real_git" -C "$SEED" add a.txt
"$real_git" -C "$SEED" commit -qm main-commit
main_sha="$("$real_git" -C "$SEED" rev-parse HEAD)"
"$real_git" -C "$SEED" push -q "$REMOTE" HEAD:refs/heads/main
printf 'two\n' >"$SEED/a.txt"
"$real_git" -C "$SEED" commit -qam other-commit
"$real_git" -C "$SEED" push -q "$REMOTE" HEAD:refs/heads/other/main

"$real_git" init -q --bare "$EMPTY_REMOTE"

cat >"$BIN/git" <<'SH'
#!/usr/bin/env bash
args=()
for a in "$@"; do
  if [[ "$a" == "https://github.com/o/r.git" ]]; then
    args+=("$FAKE_REMOTE_URL")
  else
    args+=("$a")
  fi
done
exec "$REAL_GIT" "${args[@]}"
SH
chmod +x "$BIN/git"

gh_out="$TMP_ROOT/out"
: >"$gh_out"
out="$(PATH="$BIN:$PATH" REAL_GIT="$real_git" FAKE_REMOTE_URL="$REMOTE" TIP_BRANCH=main TIP_TOKEN=secret-tok \
  GITHUB_REPOSITORY=o/r RUNNER_TEMP="$RUNNER" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$gh_out")" == "sha=$main_sha" && "$out" == *"::add-mask::"* ]]; then
  ok "resolves exact refs/heads/main SHA from real git ls-remote and masks authorization header"
else
  fail "exact tip resolution failed: rc=$rc out='$out' gh_out='$(cat "$gh_out")'"
fi

: >"$gh_out"
out="$(PATH="$BIN:$PATH" REAL_GIT="$real_git" FAKE_REMOTE_URL="$EMPTY_REMOTE" TIP_BRANCH=main TIP_TOKEN=secret-tok \
  GITHUB_REPOSITORY=o/r RUNNER_TEMP="$RUNNER" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::o/r has no branch main"* ]]; then
  ok "fails closed when branch is missing from real git ls-remote output"
else
  fail "missing branch handling failed: rc=$rc out='$out'"
fi

port_file="$TMP_ROOT/port"
python3 - "$port_file" <<'PY' &
import http.server, sys

class Deny(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(403)
        self.end_headers()
    def log_message(self, *args):
        pass

srv = http.server.HTTPServer(("127.0.0.1", 0), Deny)
with open(sys.argv[1], "w") as fh:
    fh.write(str(srv.server_address[1]))
srv.serve_forever()
PY
http_pid=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do
  [[ -s "$port_file" ]] && break
  sleep 0.1
done
port="$(cat "$port_file")"

: >"$gh_out"
out="$(env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY -u all_proxy -u ALL_PROXY \
  PATH="$BIN:$PATH" REAL_GIT="$real_git" FAKE_REMOTE_URL="http://127.0.0.1:$port/o/r.git" TIP_BRANCH=main TIP_TOKEN=secret-tok \
  GITHUB_REPOSITORY=o/r RUNNER_TEMP="$RUNNER" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
kill "$http_pid" 2>/dev/null || true
wait "$http_pid" 2>/dev/null || true
http_pid=""
if [[ $rc -ne 0 && "$out" == *"::error::GitHub refused the token (HTTP 401/403)"* ]]; then
  ok "fails immediately on real git HTTP 403 stderr without retrying"
else
  fail "403 handling failed: rc=$rc out='$out'"
fi

test_harness::report
