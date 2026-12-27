#!/usr/bin/env bash
# test-scope: scripts/check-claude-config-dir.py
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
CHECKER="$SELF_DIR/check-claude-config-dir.py"

fails=0
ok() { printf 'ok   - %s\n' "$1"; }
fail() {
  printf 'FAIL - %s\n' "$1" >&2
  fails=$((fails + 1))
}

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/plugins/demo/scripts"
cat >"$TMP/plugins/demo/scripts/bad.sh" <<'EOF'
#!/usr/bin/env bash
DATA="$HOME/.claude/demo/state.json"
EOF
out="$(python3 -I "$CHECKER" --root "$TMP" plugins/demo/scripts/bad.sh 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"RAW_CLAUDE_DIR: plugins/demo/scripts/bad.sh:2:"* ]]; then
  ok "flags unexempted raw \$HOME/.claude in shell script"
else
  fail "expected failure on bad.sh (rc=$rc): $out"
fi

cat >"$TMP/plugins/demo/scripts/bad.py" <<'EOF'
from pathlib import Path
STATE = Path.home() / ".claude" / "demo"
EOF
out="$(python3 -I "$CHECKER" --root "$TMP" plugins/demo/scripts/bad.py 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"RAW_CLAUDE_DIR: plugins/demo/scripts/bad.py:2:"* ]]; then
  ok "flags unexempted Path.home() / '.claude' in Python script"
else
  fail "expected failure on bad.py (rc=$rc): $out"
fi

cat >"$TMP/plugins/demo/scripts/bad.mjs" <<'EOF'
import { homedir } from "node:os";
import { join } from "node:path";
const dir = join(homedir(), ".claude", "demo");
EOF
out="$(python3 -I "$CHECKER" --root "$TMP" plugins/demo/scripts/bad.mjs 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"RAW_CLAUDE_DIR: plugins/demo/scripts/bad.mjs:3:"* ]]; then
  ok "flags unexempted join(homedir(), '.claude') in JS script"
else
  fail "expected failure on bad.mjs (rc=$rc): $out"
fi

cat >"$TMP/plugins/demo/scripts/good.sh" <<'EOF'
#!/usr/bin/env bash
DATA="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/demo/state.json"
EOF
out="$(python3 -I "$CHECKER" --root "$TMP" plugins/demo/scripts/good.sh 2>&1)"
rc=$?
if ((rc == 0)); then
  ok "passes CLAUDE_CONFIG_DIR-aware script"
else
  fail "expected pass on good.sh (rc=$rc): $out"
fi

cat >"$TMP/plugins/demo/scripts/exempt.sh" <<'EOF'
#!/usr/bin/env bash
# claude-config-dir-ok: retired legacy notice
[[ -f "$HOME/.claude/old-config.md" ]] && echo "retired"
EOF
out="$(python3 -I "$CHECKER" --root "$TMP" plugins/demo/scripts/exempt.sh 2>&1)"
rc=$?
if ((rc == 0)); then
  ok "passes script with inline claude-config-dir-ok exemption"
else
  fail "expected pass on exempt.sh (rc=$rc): $out"
fi

cat >"$TMP/plugins/demo/scripts/bad.test.sh" <<'EOF'
#!/usr/bin/env bash
DATA="$HOME/.claude/demo/state.json"
EOF
out="$(python3 -I "$CHECKER" --root "$TMP" plugins/demo/scripts/bad.test.sh 2>&1)"
rc=$?
if ((rc == 0)); then
  ok "ignores test files"
else
  fail "expected test file to be ignored (rc=$rc): $out"
fi

((fails == 0))
