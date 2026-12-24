#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT_SRC="$SCRIPT_DIR/check-plugin-manifest-presence.sh"

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SCRIPT_DIR/lib/fixture-tree.sh"

TMP=""

fixture_tree::build TMP --sut "$SUT_SRC"
mkdir -p "$TMP/.claude-plugin"
SUT="$TMP/scripts/check-plugin-manifest-presence.sh"
MARKETPLACE="$TMP/.claude-plugin/marketplace.json"

make_plugin() {
  local plugin="$1" manifest_name="${2:-$1}"
  mkdir -p "$TMP/plugins/$plugin/.claude-plugin"
  printf '{"name": "%s", "version": "0.1.0", "description": "fixture"}\n' "$manifest_name" \
    >"$TMP/plugins/$plugin/.claude-plugin/plugin.json"
}

write_marketplace() {
  {
    echo '{'
    echo '  "name": "fixture-marketplace",'
    echo '  "owner": {"name": "fixture"},'
    echo '  "plugins": ['
    local first=1 name source
    while IFS=$'\t' read -r name source; do
      [[ -n "$name" ]] || continue
      if ((first)); then first=0; else echo ','; fi
      printf '    {"name": "%s", "source": "%s", "category": "development"}' "$name" "$source"
    done
    echo
    echo '  ]'
    echo '}'
  } >"$MARKETPLACE"
}

catalog() {
  {
    printf 'alpha\t./plugins/alpha\nbeta\t./plugins/beta\n'
    (($# == 0)) || printf '%s\t%s\n' "$@"
  } | write_marketplace
}

run() { (cd "$TMP" && bash "$SUT" 2>&1); }

expect_gate() {
  local want="$1" label="$2" out rc needle
  shift 2
  out="$(run)"
  rc=$?
  if [[ $rc -ne $want ]]; then
    fail "$label: want rc=$want, got rc=$rc: $out"
    return
  fi
  for needle in "$@"; do
    if [[ "$out" != *"$needle"* ]]; then
      fail "$label: '$needle' not named in output: $out"
      return
    fi
  done
  ok "$label"
}

rm -rf "$TMP/plugins"
make_plugin alpha
make_plugin beta
catalog
expect_gate 0 "happy path (manifests present, names match, no orphans) passes" 'no unregistered plugin directories'

rm -rf "$TMP/plugins/alpha/.claude-plugin"
expect_gate 1 "a plugin directory losing its .claude-plugin/plugin.json fails the gate" 'MISSING MANIFEST' "'alpha'"
make_plugin alpha

rm -rf "$TMP/plugins/beta"
expect_gate 1 "a catalog entry pointing at a vanished directory fails the gate" 'MISSING PLUGIN DIRECTORY' "'beta'"
make_plugin beta

make_plugin beta "not-beta"
expect_gate 1 "a manifest name/catalog key mismatch fails the gate" 'NAME MISMATCH' "'beta'" 'not-beta'
make_plugin beta

mkdir -p "$TMP/plugins/beta/.claude-plugin"
echo '{"version": "0.1.0"}' >"$TMP/plugins/beta/.claude-plugin/plugin.json"
expect_gate 1 "a manifest with no name field fails the gate" 'MALFORMED MANIFEST'
make_plugin beta

make_plugin gamma
expect_gate 1 "a plugin directory with no catalog entry fails the gate" 'UNREGISTERED PLUGIN DIRECTORY' 'gamma'
rm -rf "$TMP/plugins/gamma"

catalog evil ../../etc
expect_gate 1 "a catalog source escaping the repo root fails the gate" 'UNSAFE CATALOG SOURCE' 'evil'
catalog

OUTSIDE="$(mktemp -d)" || exit 2
mkdir -p "$OUTSIDE/.claude-plugin"
printf '{"name":"evil"}\n' >"$OUTSIDE/.claude-plugin/plugin.json"
for src in "$OUTSIDE" 'C:/outside'; do
  catalog evil "$src"
  expect_gate 1 "an absolute catalog source ($src) fails the gate without being probed" 'UNSAFE CATALOG SOURCE' 'evil'
done
rm -rf "$OUTSIDE"
catalog

printf 'alpha\t./plugins/alpha/\nbeta\tplugins/./beta\n' | write_marketplace
expect_gate 0 "trailing-slash and dot-segment spellings of a registered directory stay green"
catalog

catalog evil ./plugins/.//../../etc/
expect_gate 1 "dot segments around a '..' do not launder a path-escaping source" 'UNSAFE CATALOG SOURCE' 'evil'
catalog

mkdir -p "$TMP/plugins/alpha/bin"
expect_gate 0 "an empty top-level bin/ directory passes"
printf '#!/usr/bin/env bash\n' >"$TMP/plugins/alpha/bin/tool"
expect_gate 1 "a plugin with a populated top-level bin/ fails the gate" 'TOP-LEVEL BIN DIRECTORY' 'plugins/alpha/bin'
rm -rf "$TMP/plugins/alpha/bin"
mkdir -p "$TMP/plugins/alpha/scripts/bin"
printf 'x\n' >"$TMP/plugins/alpha/scripts/bin/tool"
expect_gate 0 "a bin/ below the plugin root does not trip the gate"
rm -rf "$TMP/plugins/alpha/scripts"

make_plugin external-agents
catalog external-agents ./plugins/external-agents
mkdir -p "$TMP/plugins/external-agents/bin"
printf '#!/usr/bin/env node\n' >"$TMP/plugins/external-agents/bin/external-agents"
expect_gate 0 "external-agents' populated top-level bin/ passes (the one exemption)"
mkdir -p "$TMP/plugins/beta/bin"
printf 'x\n' >"$TMP/plugins/beta/bin/tool"
out="$(run)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q 'plugins/beta/bin' <<<"$out" && ! grep -q 'plugins/external-agents/bin' <<<"$out"; then
  ok "the exemption names one plugin: another plugin's bin/ still fails"
else
  fail "beta bin/ should fail and external-agents should not be named (rc=$rc): $out"
fi
rm -rf "$TMP/plugins/beta/bin"
printf 'x\n' >"$TMP/plugins/external-agents/bin/extra"
expect_gate 1 "the exemption covers one file: anything else in external-agents' bin/ fails" 'plugins/external-agents/bin'
rm -rf "$TMP/plugins/external-agents"
catalog

expect_gate 0 "gate returns to green once every fixture is restored"

cat >"$MARKETPLACE" <<'EOF'
{
  "name": "fixture-marketplace",
  "owner": {"name": "fixture"},
  "plugins": [
    {
      "name": "alpha",
      "source": {
        "source": "git-subdir",
        "url": "https://github.com/melodic-software/claude-code-plugins.git",
        "path": "plugins/alpha",
        "ref": "dist",
        "sha": "0123456789abcdef0123456789abcdef01234567"
      },
      "description": "alpha plugin",
      "version": "0.1.0",
      "category": "development"
    },
    {
      "name": "beta",
      "source": "./plugins/beta",
      "category": "development"
    }
  ]
}
EOF
expect_gate 0 "git-subdir object source entries pass alongside relative string entries"

cat >"$MARKETPLACE" <<'EOF'
{
  "name": "fixture-marketplace",
  "owner": {"name": "fixture"},
  "plugins": [
    {
      "name": "alpha",
      "source": {
        "source": "git-subdir",
        "url": "https://github.com/melodic-software/claude-code-plugins.git",
        "path": "../../etc",
        "ref": "dist",
        "sha": "0123456789abcdef0123456789abcdef01234567"
      },
      "description": "alpha plugin",
      "version": "0.1.0",
      "category": "development"
    },
    {
      "name": "beta",
      "source": "./plugins/beta",
      "category": "development"
    }
  ]
}
EOF
expect_gate 1 "git-subdir object source escaping the repo root fails as unsafe" 'UNSAFE CATALOG SOURCE' 'alpha'

cat >"$MARKETPLACE" <<'EOF'
{
  "name": "fixture-marketplace",
  "owner": {"name": "fixture"},
  "plugins": [
    {
      "name": "alpha",
      "source": {
        "source": "github",
        "repo": "other/repo",
        "path": "plugins/alpha"
      },
      "category": "development"
    },
    {
      "name": "beta",
      "source": "./plugins/beta",
      "category": "development"
    }
  ]
}
EOF
expect_gate 1 "non-git-subdir object source with decoy path fails as unsupported" 'UNSUPPORTED CATALOG SOURCE' 'alpha'

rm -f "$MARKETPLACE"
expect_gate 2 "missing marketplace.json exits 2"

test_harness::report
