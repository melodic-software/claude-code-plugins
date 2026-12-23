// test-scope: .github/capabilities/plugin-release/marketplace-projector.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import type { PluginManifestForProjection } from "./marketplace-projector.ts";
import {
  CANONICAL_DIST_REF,
  CANONICAL_MARKETPLACE_REPO_URL,
  projectMarketplaceCatalog,
  projectMarketplaceEntry,
} from "./marketplace-projector.ts";

const VALID_SHA = "0123456789abcdef0123456789abcdef01234567";

const baseManifest = (
  overrides: Partial<PluginManifestForProjection> = {},
): PluginManifestForProjection => ({
  name: "guardrails",
  description: "Toggleable safety guards.",
  displayName: "Guardrails",
  author: { name: "Melodic Software", email: "info@melodicsoftware.com" },
  homepage: "https://github.com/melodic-software/claude-code-plugins",
  repository: "https://github.com/melodic-software/claude-code-plugins.git",
  license: "MIT",
  keywords: ["guard", "security"],
  version: "10.2.1",
  metadata: { category: "security" },
  ...overrides,
});

describe("projectMarketplaceEntry", () => {
  it("projects pre-install metadata and canonical git-subdir pin while preserving defaultEnabled and relevance", () => {
    const relevance = { topic: "safety", signals: { cli: ["git"] } };
    const projected = projectMarketplaceEntry(baseManifest(), {
      sha: VALID_SHA,
      existingEntry: { name: "guardrails", defaultEnabled: false, relevance },
    });

    assert.deepEqual(projected, {
      name: "guardrails",
      source: {
        source: "git-subdir",
        url: CANONICAL_MARKETPLACE_REPO_URL,
        path: "plugins/guardrails",
        ref: CANONICAL_DIST_REF,
        sha: VALID_SHA,
      },
      description: "Toggleable safety guards.",
      displayName: "Guardrails",
      author: { name: "Melodic Software", email: "info@melodicsoftware.com" },
      homepage: "https://github.com/melodic-software/claude-code-plugins",
      repository: "https://github.com/melodic-software/claude-code-plugins.git",
      license: "MIT",
      keywords: ["guard", "security"],
      version: "10.2.1",
      category: "security",
      tags: ["guard", "security"],
      defaultEnabled: false,
      relevance,
    });
  });

  it("omits absent optional metadata fields instead of emitting undefined", () => {
    const projected = projectMarketplaceEntry(
      {
        name: "minimal",
        description: "Minimal plugin.",
        version: "1.0.0",
        keywords: ["core"],
        metadata: { category: "development" },
      },
      { sha: VALID_SHA },
    );

    assert.equal("displayName" in projected, false);
    assert.equal("homepage" in projected, false);
    assert.equal("license" in projected, false);
    assert.equal("relevance" in projected, false);
  });

  it("rejects owner/repo shorthand URLs, SSH URLs, non-40-hex SHAs, and missing metadata", () => {
    assert.throws(
      () =>
        projectMarketplaceEntry(baseManifest(), {
          sha: VALID_SHA,
          repoUrl: "melodic-software/claude-code-plugins",
        }),
      /full HTTPS \.git URL/u,
    );
    assert.throws(
      () =>
        projectMarketplaceEntry(baseManifest(), {
          sha: VALID_SHA,
          repoUrl: "git@github.com:melodic-software/claude-code-plugins.git",
        }),
      /full HTTPS \.git URL/u,
    );
    assert.throws(
      () =>
        projectMarketplaceEntry(baseManifest(), {
          sha: "ABCDEF0123456789ABCDEF0123456789ABCDEF01",
        }),
      /40 lowercase hex/u,
    );
    assert.throws(
      () =>
        projectMarketplaceEntry(baseManifest({ description: "   " }), {
          sha: VALID_SHA,
        }),
      /manifest\.description must be a non-empty string/u,
    );
    assert.throws(
      () =>
        projectMarketplaceEntry(baseManifest({ keywords: [] }), {
          sha: VALID_SHA,
        }),
      /manifest\.keywords must be a non-empty array/u,
    );
  });
});

describe("projectMarketplaceCatalog", () => {
  it("updates only entries present in pluginShas and keeps untouched entries intact", () => {
    const unchangedEntry = {
      name: "beta",
      source: {
        source: "git-subdir",
        url: CANONICAL_MARKETPLACE_REPO_URL,
        path: "plugins/beta",
        ref: "dist",
        sha: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      },
      description: "Old beta",
      version: "1.0.0",
      category: "development",
      tags: ["beta"],
    };

    const result = projectMarketplaceCatalog(
      {
        name: "melodic-software",
        plugins: [{ name: "guardrails", source: "./plugins/guardrails" }, unchangedEntry],
      },
      new Map([["guardrails", baseManifest()]]),
      new Map([["guardrails", VALID_SHA]]),
    );

    assert.equal(result.name, "melodic-software");
    assert.equal(result.plugins.length, 2);
    assert.deepEqual(result.plugins[1], unchangedEntry);
    const first = result.plugins[0] as { source: { sha: string } };
    assert.equal(first.source.sha, VALID_SHA);
  });
});
