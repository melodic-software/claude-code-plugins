// test-scope: scripts/plugin-bundles/shellcheck-sources.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/adapters.ts .lefthook/shellcheck-sources.sh scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const program = fileURLToPath(new URL("./shellcheck-sources.ts", import.meta.url));

const writeFile = (root: string, relPath: string, text: string): void => {
  fs.mkdirSync(path.dirname(path.join(root, relPath)), { recursive: true });
  fs.writeFileSync(path.join(root, relPath), text);
};

const writeSources = (files: Readonly<Record<string, string>>): readonly string[] => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "shellcheck-sources-"));
  try {
    for (const [relPath, text] of Object.entries(files)) {
      writeFile(root, relPath, text);
    }
    execFileSync(process.execPath, [program, "out", "plugins/alpha/run.sh", "scripts/run.sh"], {
      cwd: root,
    });
    return fs
      .readdirSync(path.join(root, "out"), { recursive: true, withFileTypes: true })
      .filter((entry) => entry.isFile())
      .map((entry) => path.join(entry.parentPath, entry.name))
      .map(
        (file) =>
          `${path.relative(root, file).split(path.sep).join("/")}=${fs.readFileSync(file, "utf8")}`,
      )
      .sort();
  } finally {
    fs.rmSync(root, { recursive: true, force: true });
  }
};

test("writes the bundled files that the plugins of the scripts lack, with their parts, at the paths in the plugin", () => {
  assert.deepEqual(
    writeSources({
      "scripts/plugin-bundles.txt":
        "lib/a.sh plugins/alpha/hooks/a.sh\nlib/b.sh plugins/alpha/lib/b.sh\nlib/b.sh plugins/beta/b.sh\n",
      "scripts/plugin-bundle-parts.txt": "lib/a.sh lib/a-part.sh\n",
      "lib/a.sh": "a",
      "lib/a-part.sh": "part",
      "lib/b.sh": "b",
      "plugins/alpha/lib/b.sh": "held",
    }),
    ["out/plugins/alpha/hooks/a-part.sh=part", "out/plugins/alpha/hooks/a.sh=a"],
  );
});

test("fails without a folder to write to", () => {
  const result = spawnSync(process.execPath, [program], { encoding: "utf8" });
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /usage: shellcheck-sources\.ts/u);
});
