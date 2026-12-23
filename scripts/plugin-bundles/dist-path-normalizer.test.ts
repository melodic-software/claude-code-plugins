// test-scope: scripts/plugin-bundles/dist-path-normalizer.ts scripts/plugin-bundles/bundle-manifest.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  buildDestinationToCanonicalMap,
  normalizeDistPath,
  normalizeReadPaths,
  parsePrintManifestToDestMap,
} from "./dist-path-normalizer.ts";

describe("dist-path-normalizer", () => {
  it("maps .dist/ canonical copies back to canonical source and non-copy files back to plugins/<name>/", () => {
    const destMap = buildDestinationToCanonicalMap(
      [
        "# Bundle manifest",
        "lib/shared.sh plugins/alpha/lib/shared.sh",
        "lib/helper.mjs plugins/beta/hooks/helper.mjs",
      ].join("\n"),
    );

    assert.equal(normalizeDistPath(".dist/plugins/alpha/lib/shared.sh", destMap), "lib/shared.sh");
    assert.equal(normalizeDistPath(".dist/plugins/beta/hooks/helper.mjs", destMap), "lib/helper.mjs");
    assert.equal(
      normalizeDistPath(".dist/plugins/alpha/hooks/run.sh", destMap),
      "plugins/alpha/hooks/run.sh",
    );
    assert.equal(normalizeDistPath("plugins/alpha/hooks/run.sh", destMap), "plugins/alpha/hooks/run.sh");
    assert.equal(normalizeDistPath("scripts/affected-tests.sh", destMap), "scripts/affected-tests.sh");
  });

  it("parses --print-manifest TSV output and deduplicates/sorts normalized read paths", () => {
    const destMap = parsePrintManifestToDestMap(
      [
        "src\tlib/common.sh",
        "copy\tplugins/alpha/lib/common.sh",
        "copy\tplugins/beta/lib/common.sh",
        "src\tlib/json.mjs",
        "copy\tplugins/alpha/lib/json.mjs",
      ].join("\n"),
    );

    const normalized = normalizeReadPaths(
      [
        ".dist/plugins/alpha/lib/common.sh",
        ".dist/plugins/beta/lib/common.sh",
        "lib/common.sh",
        ".dist/plugins/alpha/hooks/check.sh",
        "plugins/alpha/hooks/check.sh",
        ".dist/plugins/alpha/lib/json.mjs",
      ],
      destMap,
    );

    assert.deepEqual(normalized, [
      "lib/common.sh",
      "lib/json.mjs",
      "plugins/alpha/hooks/check.sh",
    ]);
  });
});
