// test-scope: .github/workflows/*.yml .github/actions/*/action.yml .github/actions/*/*/action.yml
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const INLINE_APT = /apt-get[^\n]*install[^\n]*\b(bubblewrap|socat)\b/;

test("the inline-apt pattern matches a known inline install line", () => {
  assert.match(
    'timeout 180 sudo apt-get "${apt[@]}" install -y --no-install-recommends bubblewrap socat && break',
    INLINE_APT,
  );
  assert.match("sudo apt-get install -y socat", INLINE_APT);
});

test("no workflow or local action installs bubblewrap or socat with its own apt block", () => {
  const github = fileURLToPath(new URL("../../", import.meta.url));
  const actionsDir = path.join(github, "actions");
  const files = [
    ...readdirSync(path.join(github, "workflows"))
      .filter((f) => f.endsWith(".yml"))
      .map((f) => path.join(github, "workflows", f)),
    ...readdirSync(actionsDir, { recursive: true })
      .map((entry) => String(entry))
      .filter((entry) => path.basename(entry) === "action.yml")
      .map((entry) => path.join(actionsDir, entry)),
  ];
  assert.ok(
    files.some((f) =>
      f.endsWith(path.join("actions", "pr-require-checks", "test-bash", "action.yml")),
    ),
  );
  const inline = files.filter((f) => INLINE_APT.test(readFileSync(f, "utf8")));
  assert.deepEqual(
    inline.map((f) => path.relative(github, f)),
    [],
  );
});
