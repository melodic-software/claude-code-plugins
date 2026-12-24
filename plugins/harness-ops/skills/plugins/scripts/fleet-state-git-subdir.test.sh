#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/plugins/scripts/fleet-state.sh plugins/harness-ops/skills/plugins/scripts/version.jq
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/fleet-state.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
CASE_NUM=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected: $2, actual: $3"; fi
}

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed" >&2
  exit 0
fi

case_dir="$TEST_TMPDIR/git-subdir"
mkdir -p "$case_dir/catalog/market1/plugins/local-win/.claude-plugin" "$case_dir/home"
printf '{"version":"3.0.0"}\n' >"$case_dir/catalog/market1/plugins/local-win/.claude-plugin/plugin.json"
cat >"$case_dir/catalog/market1.json" <<'EOF'
{
  "plugins": [
    {
      "name": "local-win",
      "version": "2.0.0",
      "source": {
        "source": "git-subdir",
        "url": "https://github.com/example/market1.git",
        "path": "plugins/local-win",
        "ref": "dist",
        "sha": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
      }
    },
    {
      "name": "entry-only",
      "version": "2.5.0",
      "source": {
        "source": "git-subdir",
        "url": "https://github.com/example/market1.git",
        "path": "plugins/entry-only",
        "ref": "dist",
        "sha": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
      }
    },
    {
      "name": "neither",
      "source": {
        "source": "git-subdir",
        "url": "https://github.com/example/market1.git",
        "path": "plugins/neither",
        "ref": "dist",
        "sha": "cccccccccccccccccccccccccccccccccccccccc"
      }
    },
    {
      "name": "foreign-colliding",
      "version": "9.9.9",
      "source": {
        "source": "git-subdir",
        "url": "https://github.com/other-org/foreign-repo.git",
        "path": "plugins/local-win",
        "ref": "dist",
        "sha": "dddddddddddddddddddddddddddddddddddddddd"
      }
    }
  ]
}
EOF
printf '{"market1":{"source":{"source":"github","repo":"example/market1"},"installLocation":"z","lastUpdated":"2026-01-01T00:00:00Z"}}\n' >"$case_dir/known_marketplaces.json"
printf '{"enabledPlugins":{"local-win@market1":true,"entry-only@market1":true,"neither@market1":true}}\n' >"$case_dir/user_settings.json"
cat >"$case_dir/installed_plugins.json" <<'EOF'
{
  "version": 2,
  "plugins": {
    "local-win@market1": [{"scope": "user", "installPath": "u1", "version": "2.0.0"}],
    "entry-only@market1": [{"scope": "user", "installPath": "u2", "version": "2.5.0"}],
    "neither@market1": [{"scope": "user", "installPath": "u3", "version": "1.0.0"}]
  }
}
EOF

run_fleet() {
  env \
    FLEET_STATE_INSTALLED_JSON="$case_dir/installed_plugins.json" \
    FLEET_STATE_MARKETPLACES_JSON="$case_dir/known_marketplaces.json" \
    FLEET_STATE_USER_SETTINGS="$case_dir/user_settings.json" \
    FLEET_STATE_CATALOG_DIR="$case_dir/catalog" \
    HOME="$case_dir/home" \
    bash "$SCRIPT" "$@" 2>&1
}

CASE_NUM=$((CASE_NUM + 1))
out="$(run_fleet --marketplace market1)"
rc=$?
assert_eq "git-subdir report exits 0" "0" "$rc"
assert_eq "git-subdir local manifest version wins over entry version" "3.0.0" \
  "$(jq -r '.catalog_versions["local-win@market1"]' <<<"$out")"
assert_eq "git-subdir falls back to entry version when local manifest absent" "2.5.0" \
  "$(jq -r '.catalog_versions["entry-only@market1"]' <<<"$out")"
assert_eq "git-subdir yields null when neither local manifest nor entry version exists" "null" \
  "$(jq -r '.catalog_versions["neither@market1"]' <<<"$out")"
assert_eq "foreign-repo git-subdir ignores colliding local path and unproven entry version" "null" \
  "$(jq -r '.catalog_versions["foreign-colliding@market1"] // "null"' <<<"$out")"

CASE_NUM=$((CASE_NUM + 1))
ids="$(run_fleet --marketplace market1 --ids update-candidates-user)"
rc=$?
assert_eq "update-candidates-user exits 0" "0" "$rc"
assert_eq "update-candidates-user withholds entry-only at catalog version and emits local-win and neither" \
  $'local-win@market1\t2.0.0\nneither@market1\t1.0.0' "$ids"

printf '\n%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
((FAILED == 0))
