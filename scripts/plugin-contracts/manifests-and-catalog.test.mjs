// test-scope: scripts/plugin-contracts/manifests-and-catalog.mjs scripts/plugin-contracts/context.mjs
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  checkCatalogGitSubdirPins,
  checkManifestDefaultsAndCatalog,
} from "./manifests-and-catalog.mjs";

const VALID_SHA = "0123456789abcdef0123456789abcdef01234567";
const CANONICAL_URL = "https://github.com/melodic-software/claude-code-plugins.git";

function makeContext(catalogEntries) {
  return {
    marketplacePath: ".claude-plugin/marketplace.json",
    pluginManifests: [],
    catalogEntries,
    read: () => "{}",
    formatPath: (filePath, message) => `${filePath}: ${message}`,
  };
}

describe("checkCatalogGitSubdirPins", () => {
  it("ignores legacy string relative-path entries during Phase 2A transition", () => {
    const ctx = makeContext([
      { name: "alpha", source: "./plugins/alpha", category: "development", tags: ["a"] },
    ]);
    const res = checkManifestDefaultsAndCatalog(ctx);
    assert.deepEqual(res.failures, []);
  });

  it("accepts valid git-subdir entries with canonical HTTPS URL, dist ref, 40-hex sha, path, description, and version", () => {
    const ctx = makeContext([
      {
        name: "alpha",
        source: {
          source: "git-subdir",
          url: CANONICAL_URL,
          path: "plugins/alpha",
          ref: "dist",
          sha: VALID_SHA,
        },
        description: "Alpha plugin",
        version: "1.2.3",
      },
    ]);
    const res = checkManifestDefaultsAndCatalog(ctx);
    assert.deepEqual(res.failures, []);
  });

  it("reports shorthand URL, wrong ref, uppercase/short sha, mismatched path, and missing description/version", () => {
    const failures = [];
    const ctx = makeContext([
      {
        name: "broken",
        source: {
          source: "git-subdir",
          url: "melodic-software/claude-code-plugins",
          path: "plugins/other",
          ref: "main",
          sha: "ABCDEF0123456789ABCDEF0123456789ABCDEF01",
        },
        description: "",
        version: "latest",
      },
    ]);

    checkCatalogGitSubdirPins(ctx, (filePath, message) => failures.push(`${filePath}: ${message}`));
    assert.equal(failures.length, 6);
    assert.ok(failures.some((m) => m.includes(CANONICAL_URL)));
    assert.ok(failures.some((m) => m.includes('pin ref to "dist"')));
    assert.ok(failures.some((m) => m.includes("40-hex lowercase sha")));
    assert.ok(failures.some((m) => m.includes('set path to "plugins/broken"')));
    assert.ok(failures.some((m) => m.includes("non-empty description")));
    assert.ok(failures.some((m) => m.includes("valid semver version")));
  });

  it("rejects unsupported object source types such as github with a decoy path", () => {
    const failures = [];
    const ctx = makeContext([
      {
        name: "decoy",
        source: {
          source: "github",
          repo: "other/repo",
          path: "plugins/decoy",
        },
      },
    ]);
    checkCatalogGitSubdirPins(ctx, (filePath, message) => failures.push(`${filePath}: ${message}`));
    assert.equal(failures.length, 1);
    assert.ok(failures[0].includes('unsupported object source "github"'));
  });
});
