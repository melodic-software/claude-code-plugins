// test-scope: scripts/plugin-bundles/dist-path-normalizer.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/ports.ts scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  buildDestinationToCanonicalMap,
  normalizeDistPath,
  normalizeReadPaths,
  parseDestMapTsv,
  parsePrintManifestToDestMap,
} from "./dist-path-normalizer.ts";

describe("dist-path-normalizer", () => {
  it("attributes fetched programs to the tracked pin", () => {
    const destination = "plugins/alpha/lib/run.sh";
    const map = new Map([[destination, ".shared-files/home/run.sh"]]);
    assert.equal(normalizeDistPath(`.dist/${destination}`, map), "shared-files.json");
  });

  it("maps .dist/ and .dist/test-root/ canonical copies back to canonical source and non-copy files back to plugins/<name>/", () => {
    const destMap = buildDestinationToCanonicalMap(
      [
        "# Bundle manifest",
        "lib/shared.sh plugins/alpha/lib/shared.sh",
        "lib/helper.mjs plugins/beta/hooks/helper.mjs",
      ].join("\n"),
    );

    assert.equal(normalizeDistPath(".dist/plugins/alpha/lib/shared.sh", destMap), "lib/shared.sh");
    assert.equal(
      normalizeDistPath(".dist/test-root/plugins/alpha/lib/shared.sh", destMap),
      "lib/shared.sh",
    );
    assert.equal(
      normalizeDistPath(".dist/test-root/plugins/beta/hooks/helper.mjs", destMap),
      "lib/helper.mjs",
    );
    assert.equal(
      normalizeDistPath(".dist/test-root/plugins/alpha/hooks/run.sh", destMap),
      "plugins/alpha/hooks/run.sh",
    );
    assert.equal(
      normalizeDistPath("plugins/alpha/hooks/run.sh", destMap),
      "plugins/alpha/hooks/run.sh",
    );
    assert.equal(
      normalizeDistPath("scripts/affected-tests.sh", destMap),
      "scripts/affected-tests.sh",
    );
  });

  it("parses --print-manifest and TSV maps and deduplicates/sorts normalized read paths", () => {
    const destMap = parsePrintManifestToDestMap(
      [
        "src\tlib/common.sh",
        "copy\tplugins/alpha/lib/common.sh",
        "copy\tplugins/beta/lib/common.sh",
        "src\tlib/json.mjs",
        "copy\tplugins/alpha/lib/json.mjs",
      ].join("\n"),
    );
    const tsvMap = parseDestMapTsv(
      "plugins/alpha/lib/common.sh\tlib/common.sh\nplugins/alpha/lib/json.mjs\tlib/json.mjs\n",
    );
    assert.equal(tsvMap.get("plugins/alpha/lib/common.sh"), "lib/common.sh");

    const normalized = normalizeReadPaths(
      [
        ".dist/test-root/plugins/alpha/lib/common.sh",
        ".dist/plugins/beta/lib/common.sh",
        "lib/common.sh",
        ".dist/test-root/plugins/alpha/hooks/check.sh",
        "plugins/alpha/hooks/check.sh",
        ".dist/plugins/alpha/lib/json.mjs",
      ],
      destMap,
    );

    assert.deepEqual(normalized, ["lib/common.sh", "lib/json.mjs", "plugins/alpha/hooks/check.sh"]);
  });

  it("normalizes expanded companion part paths back to their canonical sources", () => {
    const destMap = buildDestinationToCanonicalMap(
      "lib/prerequisites.mjs plugins/actionlint/scripts/prerequisites.mjs\n",
      "scripts/plugin-bundles.txt",
      "lib/prerequisites.mjs lib/prerequisites-manifest.mjs\n",
      "scripts/plugin-bundle-parts.txt",
    );

    assert.equal(
      normalizeDistPath(
        ".dist/test-root/plugins/actionlint/scripts/prerequisites-manifest.mjs",
        destMap,
      ),
      "lib/prerequisites-manifest.mjs",
    );
    assert.equal(
      normalizeDistPath(".dist/plugins/actionlint/scripts/prerequisites-manifest.mjs", destMap),
      "lib/prerequisites-manifest.mjs",
    );
  });
});
