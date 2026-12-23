// test-scope: scripts/plugin-bundles/bundle-manifest.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  FALLBACK_MANIFEST_PATH,
  PRIMARY_MANIFEST_PATH,
  parseBundleManifest,
  renderPrintManifest,
  resolveManifestPath,
} from "./bundle-manifest.ts";

describe("resolveManifestPath", () => {
  it("prefers scripts/plugin-bundles.txt when present", () => {
    const resolved = resolveManifestPath((p) => p === PRIMARY_MANIFEST_PATH);
    assert.equal(resolved, PRIMARY_MANIFEST_PATH);
  });

  it("falls back to scripts/shared-copies.txt during Phase 2A transition", () => {
    const resolved = resolveManifestPath((p) => p === FALLBACK_MANIFEST_PATH);
    assert.equal(resolved, FALLBACK_MANIFEST_PATH);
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
