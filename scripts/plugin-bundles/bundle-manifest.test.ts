// test-scope: scripts/plugin-bundles/bundle-manifest.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  expandBundleManifestWithParts,
  FALLBACK_MANIFEST_PATH,
  LEGACY_PARTS_PATH,
  PRIMARY_MANIFEST_DIR,
  PRIMARY_MANIFEST_PATH,
  PRIMARY_PARTS_PATH,
  parseBundleManifest,
  parseBundleParts,
  renderPrintManifest,
  resolveManifestPath,
  resolveManifestPaths,
  resolvePartsPath,
  resolvePrimaryManifestPaths,
} from "./bundle-manifest.ts";

describe("resolveManifestPath and resolvePartsPath", () => {
  it("prefers scripts/plugin-bundles.txt when present", () => {
    const resolved = resolveManifestPath((p) => p === PRIMARY_MANIFEST_PATH);
    assert.equal(resolved, PRIMARY_MANIFEST_PATH);
  });

  it("falls back to scripts/shared-copies.txt during Phase 2A transition", () => {
    const resolved = resolveManifestPath((p) => p === FALLBACK_MANIFEST_PATH);
    assert.equal(resolved, FALLBACK_MANIFEST_PATH);
  });

  it("resolves plugin-bundle-parts.txt, else shared-copy-parts.txt, else null", () => {
    assert.equal(
      resolvePartsPath((p) => p === PRIMARY_PARTS_PATH || p === LEGACY_PARTS_PATH),
      PRIMARY_PARTS_PATH,
    );
    assert.equal(
      resolvePartsPath((p) => p === LEGACY_PARTS_PATH),
      LEGACY_PARTS_PATH,
    );
    assert.equal(
      resolvePartsPath(() => false),
      null,
    );
  });

  it("discovers sorted scripts/plugin-bundles.d/*.txt files and ignores non-txt or nested entries", () => {
    const dirFiles = [
      `${PRIMARY_MANIFEST_DIR}/z-shell.txt`,
      `${PRIMARY_MANIFEST_DIR}/a-contracts.txt`,
      `${PRIMARY_MANIFEST_DIR}/README.md`,
      `${PRIMARY_MANIFEST_DIR}/nested/sub.txt`,
    ];
    const exists = (p: string) => p === PRIMARY_MANIFEST_DIR || p === FALLBACK_MANIFEST_PATH;
    const listFiles = (dir: string) => (dir === PRIMARY_MANIFEST_DIR ? dirFiles : []);
    assert.deepEqual(resolvePrimaryManifestPaths(exists, listFiles), [
      `${PRIMARY_MANIFEST_DIR}/a-contracts.txt`,
      `${PRIMARY_MANIFEST_DIR}/z-shell.txt`,
    ]);
    assert.equal(resolveManifestPath(exists, listFiles), `${PRIMARY_MANIFEST_DIR}/a-contracts.txt`);
    assert.deepEqual(resolveManifestPaths(exists, listFiles), [
      `${PRIMARY_MANIFEST_DIR}/a-contracts.txt`,
      `${PRIMARY_MANIFEST_DIR}/z-shell.txt`,
      FALLBACK_MANIFEST_PATH,
    ]);

    const existsBoth = (p: string) =>
      p === PRIMARY_MANIFEST_PATH || p === PRIMARY_MANIFEST_DIR || p === FALLBACK_MANIFEST_PATH;
    assert.deepEqual(resolvePrimaryManifestPaths(existsBoth, listFiles), [
      PRIMARY_MANIFEST_PATH,
      `${PRIMARY_MANIFEST_DIR}/a-contracts.txt`,
      `${PRIMARY_MANIFEST_DIR}/z-shell.txt`,
    ]);
    assert.deepEqual(resolveManifestPaths(existsBoth, listFiles), [
      PRIMARY_MANIFEST_PATH,
      `${PRIMARY_MANIFEST_DIR}/a-contracts.txt`,
      `${PRIMARY_MANIFEST_DIR}/z-shell.txt`,
      FALLBACK_MANIFEST_PATH,
    ]);
  });
});

describe("parseBundleManifest", () => {
  it("parses space- and tab-delimited entries, strips comments, and builds forward/reverse indices", () => {
    const raw = [
      "# Header comment",
      "",
      "lib/html-escape.mjs plugins/alpha/lib/html-escape.mjs",
      "lib/html-escape.mjs\tplugins/beta/lib/html-escape.mjs # inline note",
      "lib/fetch-docs.sh plugins/alpha/scripts/fetch-docs.sh",
      "lib/fetch-docs.sh plugins/gamma/scripts/fetch-docs.sh",
    ].join("\r\n");

    const manifest = parseBundleManifest(raw, "scripts/plugin-bundles.txt");
    assert.equal(manifest.entries.length, 4);
    assert.deepEqual(manifest.canonicals, ["lib/html-escape.mjs", "lib/fetch-docs.sh"]);

    assert.deepEqual(
      manifest.byPlugin.get("alpha")?.map((e) => e.pluginRelPath),
      ["lib/html-escape.mjs", "scripts/fetch-docs.sh"],
    );
    assert.deepEqual(manifest.pluginsByCanonical.get("lib/html-escape.mjs"), ["alpha", "beta"]);
    assert.deepEqual(manifest.pluginsByCanonical.get("lib/fetch-docs.sh"), ["alpha", "gamma"]);
    assert.equal(
      manifest.canonicalByDestination.get("plugins/beta/lib/html-escape.mjs"),
      "lib/html-escape.mjs",
    );
  });

  it("rejects path traversal, absolute paths, and Windows separators", () => {
    assert.throws(
      () => parseBundleManifest("../etc/passwd plugins/alpha/lib/a.sh"),
      /invalid segment/u,
    );
    assert.throws(
      () => parseBundleManifest("lib/a.sh plugins/alpha/../beta/a.sh"),
      /invalid segment/u,
    );
    assert.throws(
      () => parseBundleManifest("/abs/path.sh plugins/alpha/lib/a.sh"),
      /without leading or trailing slash/u,
    );
    assert.throws(
      () => parseBundleManifest("lib\\a.sh plugins/alpha/lib/a.sh"),
      /POSIX separators/u,
    );
    assert.throws(
      () => parseBundleManifest("C:/lib/a.sh plugins/alpha/lib/a.sh"),
      /POSIX separators/u,
    );
  });

  it("rejects invalid plugin targets, duplicate destinations, self-mappings, and canonical/copy cycles", () => {
    assert.throws(
      () => parseBundleManifest("lib/a.sh scripts/a.sh"),
      /must target plugins\/<plugin>\/<path>/u,
    );
    assert.throws(
      () => parseBundleManifest("lib/a.sh plugins/Bad_Name/lib/a.sh"),
      /invalid plugin name/u,
    );
    assert.throws(
      () =>
        parseBundleManifest(
          "lib/a.sh plugins/alpha/lib/a.sh\nlib/b.sh plugins/alpha/lib/a.sh\n",
        ),
      /duplicate destination/u,
    );
    assert.throws(
      () =>
        parseBundleManifest(
          "plugins/alpha/lib/a.sh plugins/alpha/lib/a.sh\n",
        ),
      /canonical and destination must differ/u,
    );
    assert.throws(
      () =>
        parseBundleManifest(
          "lib/a.sh plugins/alpha/lib/a.sh\nplugins/alpha/lib/a.sh plugins/beta/lib/a.sh\n",
        ),
      /cannot be both a canonical source and a bundle destination/u,
    );
    assert.throws(
      () => parseBundleManifest("lib/a.sh plugins/alpha/lib/a.sh extra-token"),
      /expected "<canonical> <destination>"/u,
    );
  });
});

describe("renderPrintManifest", () => {
  it("renders src/copy TSV blocks compatible with scripts/affected-tests.sh", () => {
    const manifest = parseBundleManifest(
      [
        "lib/a.sh plugins/alpha/lib/a.sh",
        "lib/b.sh plugins/beta/lib/b.sh",
        "lib/a.sh plugins/gamma/lib/a.sh",
      ].join("\n"),
    );

    const rendered = renderPrintManifest(manifest);
    assert.equal(
      rendered,
      [
        "src\tlib/a.sh",
        "copy\tplugins/alpha/lib/a.sh",
        "copy\tplugins/gamma/lib/a.sh",
        "src\tlib/b.sh",
        "copy\tplugins/beta/lib/b.sh",
        "",
      ].join("\n"),
    );
  });

  it("returns empty string for an empty manifest", () => {
    const manifest = parseBundleManifest("# empty\n\n");
    assert.equal(renderPrintManifest(manifest), "");
  });
});

describe("parseBundleParts and expandBundleManifestWithParts", () => {
  it("parses companion parts and expands them beside each parent copy, allowing direct registration in other plugins", () => {
    const base = parseBundleManifest(
      [
        "lib/prerequisites.mjs plugins/actionlint/scripts/prerequisites.mjs",
        "lib/prerequisites.mjs plugins/spelling/scripts/prerequisites.mjs",
        "docs/contracts/ecosystem-resolution/generic-resolution.md plugins/actionlint/reference/ecosystem-resolution.md",
        "docs/contracts/ecosystem-resolution/ecosystem-org-record.sh plugins/source-control/reference/ecosystem-org-record.sh",
      ].join("\n"),
    );
    const parts = parseBundleParts(
      [
        "# Companion parts",
        "lib/prerequisites.mjs lib/prerequisites-manifest.mjs # inline note",
        "docs/contracts/ecosystem-resolution/generic-resolution.md\tdocs/contracts/ecosystem-resolution/ecosystem-org-record.sh",
      ].join("\r\n"),
      PRIMARY_PARTS_PATH,
    );

    const expanded = expandBundleManifestWithParts(base.entries, parts);
    assert.equal(expanded.entries.length, 7);
    assert.deepEqual(expanded.pluginsByCanonical.get("lib/prerequisites-manifest.mjs"), [
      "actionlint",
      "spelling",
    ]);
    assert.deepEqual(
      expanded.pluginsByCanonical.get("docs/contracts/ecosystem-resolution/ecosystem-org-record.sh"),
      ["actionlint", "source-control"],
    );
    assert.equal(
      expanded.canonicalByDestination.get("plugins/actionlint/scripts/prerequisites-manifest.mjs"),
      "lib/prerequisites-manifest.mjs",
    );
    assert.equal(
      expanded.canonicalByDestination.get("plugins/actionlint/reference/ecosystem-org-record.sh"),
      "docs/contracts/ecosystem-resolution/ecosystem-org-record.sh",
    );
    assert.equal(
      expanded.byPlugin
        .get("actionlint")
        ?.find((e) => e.canonical === "lib/prerequisites-manifest.mjs")?.pluginRelPath,
      "scripts/prerequisites-manifest.mjs",
    );
    assert.equal(
      renderPrintManifest(expanded),
      [
        "src\tlib/prerequisites.mjs",
        "copy\tplugins/actionlint/scripts/prerequisites.mjs",
        "copy\tplugins/spelling/scripts/prerequisites.mjs",
        "src\tlib/prerequisites-manifest.mjs",
        "copy\tplugins/actionlint/scripts/prerequisites-manifest.mjs",
        "copy\tplugins/spelling/scripts/prerequisites-manifest.mjs",
        "src\tdocs/contracts/ecosystem-resolution/generic-resolution.md",
        "copy\tplugins/actionlint/reference/ecosystem-resolution.md",
        "src\tdocs/contracts/ecosystem-resolution/ecosystem-org-record.sh",
        "copy\tplugins/actionlint/reference/ecosystem-org-record.sh",
        "copy\tplugins/source-control/reference/ecosystem-org-record.sh",
        "",
      ].join("\n"),
    );
  });

  it("rejects traversal, cross-folder parts, duplicates, self-parts, and part-of-a-part chaining", () => {
    assert.throws(() => parseBundleParts("../a.mjs ../b.mjs"), /invalid segment/u);
    assert.throws(() => parseBundleParts("lib/a.mjs lib/a.mjs"), /canonical and part must differ/u);
    assert.throws(() => parseBundleParts("lib/a.mjs docs/b.mjs"), /same folder/u);
    assert.throws(
      () => parseBundleParts("lib/a.mjs lib/part.mjs\nlib/b.mjs lib/part.mjs\n"),
      /duplicate part/u,
    );
    assert.throws(
      () => parseBundleParts("lib/a.mjs lib/b.mjs\nlib/b.mjs lib/c.mjs\n"),
      /is itself a part of/u,
    );
    assert.throws(() => parseBundleParts("lib/a.mjs"), /expected "<canonical> <part>"/u);
  });

  it("rejects orphan part canonicals and destination collisions during expansion", () => {
    const base = parseBundleManifest("lib/a.mjs plugins/alpha/lib/a.mjs\n");
    const orphanParts = parseBundleParts("lib/orphan.mjs lib/orphan-part.mjs\n");
    assert.throws(
      () => expandBundleManifestWithParts(base.entries, orphanParts),
      /has no copy in/u,
    );

    const collidingBase = parseBundleManifest(
      "lib/a.mjs plugins/alpha/lib/a.mjs\nlib/part.mjs plugins/alpha/lib/part.mjs\n",
    );
    const parts = parseBundleParts("lib/a.mjs lib/part.mjs\n");
    assert.throws(
      () => expandBundleManifestWithParts(collidingBase.entries, parts),
      /duplicate destination/u,
    );
  });
});
