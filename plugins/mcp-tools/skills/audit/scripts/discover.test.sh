#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DISCOVER="$SCRIPT_DIR/discover.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
CASE=0

pass() {
  CASE=$((CASE + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE=$((CASE + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected to contain: %s\n' "$1" "$2" >&2
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "$3" ;;
  esac
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then
    pass "$1"
  else
    CASE=$((CASE + 1))
    FAILED=$((FAILED + 1))
    printf 'FAIL: %s\n  expected exit %s, got %s\n' "$1" "$2" "$3" >&2
  fi
}

proj="$TEST_TMPDIR/proj"
mkdir -p "$proj/payments/node/src" "$proj/reports/python" "$proj/inventory/dotnet"
git -C "$proj" init -q
git -C "$proj" config user.email t@t.t
git -C "$proj" config user.name t

cat >"$proj/payments/node/src/server.ts" <<'TS'
server.registerTool(
  "payments_charge_card",
  { description: "Charge a card." },
  async () => ({})
);
TS

mkdir -p "$proj/search/node/src"
cat >"$proj/search/node/src/server.ts" <<'TS'
// server.registerTool(
//   "commented_out_tool",
//   { description: "Disabled example." },
//   async () => ({})
// );
server.registerTool(
  'search_docs',
  { description: "Search docs." },
  async () => ({})
);
server.registerTool(
  "bad tool",
  { description: "Invalid name for C9." },
  async () => ({})
);
mcpServer.registerTool(
  "custom_variable_tool",
  { description: "Registered on a non-'server' variable." },
  async () => ({})
);
TS

cat >"$proj/reports/python/server.py" <<'PY'
@mcp.tool
def get_report(report_id: str) -> str:
    """Get a report."""
    return ""

# @mcp.tool
def disabled_example(x: str) -> str:
    """Commented-out decorator; NOT a registered tool."""
    return ""
PY

cat >"$proj/inventory/dotnet/Tools.cs" <<'CS'
[McpServerToolType]
public class InventoryTools
{
    [McpServerTool]
    public string ListItems(string boardId) => "";

    [McpServerTool, Description("Adds an item.")]
    public string AddItem(string boardId) => "";

    [McpServerTool]
    [Description("Removes an item.")]
    public string RemoveItem(string boardId) => "";

    [McpServerTool(Name = "inventory_rename_item")]
    public string RenameItem(string boardId) => "";

    // [McpServerTool]
    public string DisabledExample(string boardId) => "";
}
CS

deep="$proj/d1/d2/d3/d4/d5/d6/d7/d8/d9/d10/d11/d12/d13/d14"
mkdir -p "$deep"
cat >"$deep/server.py" <<'PY'
@mcp.tool
def deep_buried_tool() -> str:
    """Buried past the depth cap."""
    return ""
PY

assert_exit "--help exits 0" 0 "$(
  bash "$DISCOVER" --help >/dev/null 2>&1
  echo $?
)"

out="$(CLAUDE_PROJECT_DIR="$proj" bash "$DISCOVER" --path "$proj")"
assert_contains "server count present" "$out" "Server count:"
assert_contains "typescript tool discovered" "$out" "Tool: payments_charge_card"
case "$out" in
  *commented_out_tool*) fail "commented-out registration excluded" "no commented_out_tool" ;;
  *) pass "commented-out registration excluded" ;;
esac
assert_contains "invalid-name tool discovered for C9" "$out" 'Tool: bad tool'
assert_contains "single-quoted typescript tool discovered" "$out" "Tool: search_docs"
assert_contains "python tool discovered" "$out" "Tool: get_report"
assert_contains "dotnet tool discovered" "$out" "Tool: ListItems"
assert_contains "dotnet combined-attribute tool discovered" "$out" "Tool: AddItem"
assert_contains "dotnet separate-Description tool discovered" "$out" "Tool: RemoveItem"
assert_contains "dotnet attribute Name wins over method name" "$out" "Tool: inventory_rename_item"
assert_contains "typescript non-'server' variable discovered" "$out" "Tool: custom_variable_tool"
case "$out" in
  *disabled_example*) fail "commented-out python decorator excluded" "no disabled_example" ;;
  *) pass "commented-out python decorator excluded" ;;
esac
case "$out" in
  *"Tool: RenameItem"*) fail "attribute-named dotnet tool not duplicated under method name" "no RenameItem" ;;
  *) pass "attribute-named dotnet tool not duplicated under method name" ;;
esac
case "$out" in
  *DisabledExample*) fail "commented-out dotnet attribute excluded" "no DisabledExample" ;;
  *) pass "commented-out dotnet attribute excluded" ;;
esac
assert_contains "dotnet class attribute does not duplicate tool" "$out" "Tool: ListItems"
case "$out" in
  *"Tool: ListItems"*)
    tool_count="$(printf '%s' "$out" | grep -c 'Tool: ListItems' || true)"
    if [[ "$tool_count" -eq 1 ]]; then
      pass "dotnet ListItems appears exactly once"
    else
      fail "dotnet ListItems appears exactly once" "count=1"
    fi
    ;;
  *) fail "dotnet ListItems appears exactly once" "Tool: ListItems" ;;
esac
assert_contains "server label derived (payments)" "$out" "Server: payments"
assert_contains "runtime tagged (python)" "$out" "Runtime: python"
case "$out" in
  *deep_buried_tool*) fail "depth cap excludes buried tool" "no deep_buried_tool" ;;
  *) pass "depth cap excludes buried tool" ;;
esac

scoped="$(CLAUDE_PROJECT_DIR="$proj" bash "$DISCOVER" --path "$proj/reports")"
assert_contains "scoped run finds in-scope tool" "$scoped" "Tool: get_report"
case "$scoped" in
  *payments_charge_card*) fail "scoped run excludes out-of-scope tool" "no payments_charge_card" ;;
  *) pass "scoped run excludes out-of-scope tool" ;;
esac

unscoped="$(cd "$proj/payments/node/src" && CLAUDE_PROJECT_DIR="$proj" bash "$DISCOVER")"
assert_contains "unscoped CLAUDE_PROJECT_DIR scan finds sibling server" "$unscoped" "Tool: get_report"

odd="$TEST_TMPDIR/odd"
newline_dir="$odd/new"$'\n'"./cards/node/src"
mkdir -p "$odd/my cards/node/src" "$odd/cards/node/src" "$odd/[ab]/node/src" "$odd/a" "$newline_dir"
for dir in "my cards" cards "[ab]"; do
  cp "$proj/payments/node/src/server.ts" "$odd/$dir/node/src/server.ts"
done
cp "$proj/payments/node/src/server.ts" "$newline_dir/server.ts"
odd_out="$(CLAUDE_PROJECT_DIR="$odd" bash "$DISCOVER")"
assert_contains "server names with spaces and shared words count once each" "$odd_out" "Server count: 3"
assert_contains "a bracketed directory name stays literal" "$odd_out" "Server: [ab]"
assert_exit "a path with a newline does not repeat another file's records" 1 \
  "$(grep -c '^Tool file: cards/node/src/server.ts$' <<<"$odd_out")"

outside="$(mktemp -d)" || exit 2
assert_exit "--path outside project refused (exit 3)" 3 "$(
  CLAUDE_PROJECT_DIR="$proj" bash "$DISCOVER" --path "$outside" 2>/dev/null
  echo $?
)"
rm -rf "$outside"

assert_exit "unknown arg exits 2" 2 "$(
  bash "$DISCOVER" --unknown 2>/dev/null
  echo $?
)"
assert_exit "--path without value exits 2" 2 "$(
  bash "$DISCOVER" --path 2>/dev/null
  echo $?
)"

if [[ $FAILED -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$CASE"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE" >&2
exit 1
