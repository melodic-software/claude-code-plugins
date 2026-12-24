import assert from "node:assert/strict";
import { chmodSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { tempDir, writeTree } from "../tests/temp.mjs";
import { missingRequired } from "./prerequisite-gate.mjs";

const requires = (id, min, below) => ({
  id,
  kind: "cli",
  need: "required",
  for: ["plugin"],
  detect: {
    any: [id],
    version: { args: ["--version"], pattern: "([0-9]+\\.[0-9]+)", min, ...(below && { below }) },
  },
  degrade: `No ${id}.`,
  install: { any: `get ${id}` },
});

test("reports an absent tool and one outside its version range for every plugin that requires it", {
  skip: process.platform === "win32",
}, () => {
  const root = tempDir();
  writeFileSync(join(root, "tool"), "#!/bin/sh\necho 1.5\n");
  chmodSync(join(root, "tool"), 0o755);
  const plugin = (name, entries) => {
    writeTree(join(root, name), { "prerequisites.json": JSON.stringify({ requires: entries }) });
    return { id: `${name}@m`, installPath: join(root, name) };
  };
  const plugins = [
    plugin("any", [requires("tool", "0"), requires("absent", "0")]),
    plugin("again", [requires("absent", "0"), requires("tool", "1.0")]),
    plugin("newer", [requires("tool", "2.0")]),
    plugin("older", [requires("tool", "0", "1.0")]),
  ];
  const found = missingRequired(plugins, {
    env: { PATH: root },
    platform: process.platform,
    cwd: root,
    dataDirOf: () => root,
  });
  const absent = {
    tool: "absent",
    detail: "absent was not found on PATH",
    degrade: "No absent.",
    install: ["any: get absent"],
  };
  const outdated = { tool: "tool", degrade: "No tool.", install: ["any: get tool"] };
  assert.deepEqual(found, [
    { plugin: "any@m", ...absent },
    { plugin: "again@m", ...absent },
    {
      plugin: "newer@m",
      ...outdated,
      detail: `${join(root, "tool")} is 1.5; 2.0 or newer is needed`,
    },
    {
      plugin: "older@m",
      ...outdated,
      detail: `${join(root, "tool")} is 1.5; the supported range is >= 0, < 1.0`,
    },
  ]);
});
