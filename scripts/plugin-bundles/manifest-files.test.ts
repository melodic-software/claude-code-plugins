// test-scope: scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { describe, it } from "node:test";

import { hasPrimaryBundleManifests, listAllBundleManifestFiles } from "./manifest-files.ts";

function makeTempRepo() {
  const root = mkdtempSync(path.join(tmpdir(), "manifest-files-unit-"));
  const write = (rel: string, content: string) => {
    const full = path.join(root, ...rel.split("/"));
    mkdirSync(path.dirname(full), { recursive: true });
    writeFileSync(full, content, "utf8");
  };
  return { root, write };
}

describe("manifest-files", () => {
  it("lists root plugin-bundles.txt first, then sorted plugin-bundles.d/*.txt, then shared-copies.txt", () => {
    const { root, write } = makeTempRepo();
    try {
      assert.equal(hasPrimaryBundleManifests(root), false);
      assert.equal(hasPrimaryBundleManifests(root, { requireActive: true }), false);

      write("scripts/plugin-bundles.txt", "lib/root.sh plugins/root/lib/root.sh\n");
      write("scripts/plugin-bundles.d/b-lib.txt", "# comment only\n");
      write(
        "scripts/plugin-bundles.d/a-contracts.txt",
        "docs/contracts/x.md plugins/alpha/ref/x.md\n",
      );
      write("scripts/plugin-bundles.d/notes.md", "ignored\n");
      write("scripts/shared-copies.txt", "lib/old.sh plugins/beta/lib/old.sh\n");

      assert.deepEqual(listAllBundleManifestFiles(root, { includeLegacy: false }), [
        "scripts/plugin-bundles.txt",
        "scripts/plugin-bundles.d/a-contracts.txt",
        "scripts/plugin-bundles.d/b-lib.txt",
      ]);
      assert.deepEqual(listAllBundleManifestFiles(root), [
        "scripts/plugin-bundles.txt",
        "scripts/plugin-bundles.d/a-contracts.txt",
        "scripts/plugin-bundles.d/b-lib.txt",
        "scripts/shared-copies.txt",
      ]);
      assert.equal(hasPrimaryBundleManifests(root), true);
      assert.equal(hasPrimaryBundleManifests(root, { requireActive: true }), true);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("reports inactive when manifests contain only comments and blank lines", () => {
    const { root, write } = makeTempRepo();
    try {
      write("scripts/plugin-bundles.d/empty.txt", "# only a comment\n\n");
      assert.equal(hasPrimaryBundleManifests(root), true);
      assert.equal(hasPrimaryBundleManifests(root, { requireActive: true }), false);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
});
