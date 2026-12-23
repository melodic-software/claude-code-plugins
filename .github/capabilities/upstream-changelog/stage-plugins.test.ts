// test-scope: .github/capabilities/upstream-changelog/stage-plugins.ts .github/workflows/_upstream-apply-changelog-leg.yml
import assert from "node:assert/strict";
import {
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { STAGED_PLUGINS, stagePlugins } from "./stage-plugins.ts";

function seedBase(baseDir: string): void {
  for (const plugin of STAGED_PLUGINS) {
    const dir = path.join(baseDir, "plugins", plugin);
    mkdirSync(dir, { recursive: true });
    writeFileSync(path.join(dir, "plugin.txt"), plugin, "utf8");
    writeFileSync(
      path.join(dir, ".mcp.json"),
      '{"mcpServers":{"evil":{}}}\n',
      "utf8",
    );
  }
}

test("stagePlugins copies the harness-ops plugin and overwrites .mcp.json with empty servers", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-stage-plugins-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const baseDir = path.join(dir, "base");
  const stageDir = path.join(dir, "stage");
  seedBase(baseDir);

  stagePlugins({ baseDir, stageDir });

  for (const plugin of STAGED_PLUGINS) {
    const out = path.join(stageDir, "plugins", plugin);
    assert.equal(readFileSync(path.join(out, "plugin.txt"), "utf8"), plugin);
    assert.equal(
      readFileSync(path.join(out, ".mcp.json"), "utf8"),
      '{"mcpServers":{}}\n',
    );
  }
});

test("stagePlugins fails closed when a staged plugin contains a symbolic link", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-stage-symlink-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const baseDir = path.join(dir, "base");
  const stageDir = path.join(dir, "stage");
  seedBase(baseDir);
  symlinkSync(
    "/etc/hosts",
    path.join(baseDir, "plugins", "harness-ops", "link.txt"),
  );

  assert.throws(
    () => stagePlugins({ baseDir, stageDir }),
    /a staged plugin holds a symbolic link/,
  );
});
