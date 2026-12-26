// test-scope: .github/capabilities/upstream-changelog/stage-plugins.ts .github/workflows/_upstream-apply-changelog-leg.yml .github/scripts/plugin-bundles.ts .github/package.json scripts/plugin-bundles/*
import assert from "node:assert/strict";
import {
  chmodSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  statSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { type TestContext, test } from "node:test";

import { STAGED_PLUGINS, stagePlugins } from "./stage-plugins.ts";

function seedStage(t: TestContext): { baseDir: string; stageDir: string } {
  const root = mkdtempSync(path.join(tmpdir(), "uac-stage-plugins-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const baseDir = path.join(root, "base");
  mkdirSync(path.join(baseDir, "lib"), { recursive: true });
  const sharedScript = path.join(baseDir, "lib", "fetch-docs.sh");
  writeFileSync(sharedScript, "#!/usr/bin/env bash\necho ok\n", "utf8");
  chmodSync(sharedScript, 0o755);
  mkdirSync(path.join(baseDir, "scripts", "plugin-bundles.d"), { recursive: true });
  writeFileSync(
    path.join(baseDir, "scripts", "plugin-bundles.d", "lib-shell.txt"),
    "lib/fetch-docs.sh plugins/harness-ops/scripts/fetch-docs.sh\n",
    "utf8",
  );
  for (const plugin of STAGED_PLUGINS) {
    const dir = path.join(baseDir, "plugins", plugin);
    mkdirSync(dir, { recursive: true });
    writeFileSync(path.join(dir, "plugin.txt"), plugin, "utf8");
    writeFileSync(path.join(dir, ".mcp.json"), '{"mcpServers":{"evil":{}}}\n', "utf8");
  }
  return { baseDir, stageDir: path.join(root, "stage") };
}

test("stagePlugins copies harness-ops, overlays bundled scripts, and clears .mcp.json", (t) => {
  const { baseDir, stageDir } = seedStage(t);

  stagePlugins({ baseDir, stageDir });

  for (const plugin of STAGED_PLUGINS) {
    const out = path.join(stageDir, "plugins", plugin);
    assert.equal(readFileSync(path.join(out, "plugin.txt"), "utf8"), plugin);
    assert.equal(readFileSync(path.join(out, ".mcp.json"), "utf8"), '{"mcpServers":{}}\n');
  }
  const bundled = path.join(stageDir, "plugins", "harness-ops", "scripts", "fetch-docs.sh");
  assert.equal(readFileSync(bundled, "utf8"), "#!/usr/bin/env bash\necho ok\n");
  if (process.platform !== "win32") {
    assert.equal(statSync(bundled).mode & 0o111, 0o111);
  }
});

test("stagePlugins fails closed when a staged plugin contains a symbolic link", (t) => {
  const { baseDir, stageDir } = seedStage(t);
  symlinkSync("/etc/hosts", path.join(baseDir, "plugins", "harness-ops", "link.txt"));

  assert.throws(() => stagePlugins({ baseDir, stageDir }), /a staged plugin holds a symbolic link/);
});

test("stagePlugins fails closed when a bundled canonical file is missing", (t) => {
  const { baseDir, stageDir } = seedStage(t);
  rmSync(path.join(baseDir, "lib", "fetch-docs.sh"));

  assert.throws(
    () => stagePlugins({ baseDir, stageDir }),
    /canonical "lib\/fetch-docs\.sh" is missing or not a regular file/,
  );
});
