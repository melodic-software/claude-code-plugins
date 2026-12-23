// test-scope: .github/capabilities/plugin-release/dist-publisher.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import type {
  CommitDistTreeOptions,
  GitPublishPort,
  PushFastForwardOptions,
} from "./dist-publisher.ts";
import {
  buildAppendOnlyPushArgs,
  DEFAULT_DIST_AUTHOR_EMAIL,
  DEFAULT_DIST_AUTHOR_NAME,
  prependChangelogEntry,
  publishDistRelease,
  stampPluginVersion,
  validateNonForcePushArgs,
} from "./dist-publisher.ts";

const PRIOR_SHA = "1111111111111111111111111111111111111111";
const NEW_SHA = "2222222222222222222222222222222222222222";

class FakeGitPublishPort implements GitPublishPort {
  readonly files = new Map<string, string>();
  remoteSha: string | null = PRIOR_SHA;
  nextCommitSha = NEW_SHA;
  readonly commits: CommitDistTreeOptions[] = [];
  readonly pushes: PushFastForwardOptions[] = [];

  readTextFile(relPath: string): string {
    const content = this.files.get(relPath);
    if (content === undefined) {
      throw new Error(`ENOENT: ${relPath}`);
    }
    return content;
  }

  writeTextFile(relPath: string, content: string): void {
    this.files.set(relPath, content);
  }

  fileExists(relPath: string): boolean {
    return this.files.has(relPath);
  }

  getRemoteRefSha(_remote: string, _branch: string): string | null {
    return this.remoteSha;
  }

  commitDistTree(options: CommitDistTreeOptions): string {
    this.commits.push(options);
    return this.nextCommitSha;
  }

  pushFastForward(options: PushFastForwardOptions): void {
    this.pushes.push(options);
  }
}

describe("stampPluginVersion and prependChangelogEntry", () => {
  it("stamps version in place without collapsing line separation", () => {
    const raw = [
      "{",
      '  "name": "alpha",',
      '  "description": "desc",',
      '  "license": "MIT",',
      '  "version": "1.2.3"',
      "}",
      "",
    ].join("\n");
    const stamped = stampPluginVersion(raw, "1.2.3", "1.2.4");
    assert.match(stamped, /"version": "1\.2\.4"/u);
    assert.equal(stamped.split("\n").length, raw.split("\n").length);
  });

  it("prepends changelog entry before the newest version heading and rejects duplicates", () => {
    const raw = "# Changelog\n\n## [1.0.0] - 2026-12-01\n\n### Added\n\n- First.\n";
    const updated = prependChangelogEntry(
      raw,
      "1.0.1",
      "2026-12-23",
      "### Changed\n\n- Rebuilt for `lib/shared.sh`.",
    );
    assert.equal(
      updated,
      [
        "# Changelog",
        "",
        "## [1.0.1] - 2026-12-23",
        "",
        "### Changed",
        "",
        "- Rebuilt for `lib/shared.sh`.",
        "",
        "## [1.0.0] - 2026-12-01",
        "",
        "### Added",
        "",
        "- First.",
        "",
      ].join("\n"),
    );
    assert.throws(
      () => prependChangelogEntry(updated, "1.0.1", "2026-12-23", "dup"),
      /already contains/u,
    );
  });
});

describe("buildAppendOnlyPushArgs and validateNonForcePushArgs", () => {
  it("allows only exact append-only dist push tuple and refuses every destructive flag or refspec", () => {
    const built = buildAppendOnlyPushArgs("origin", NEW_SHA);
    assert.deepEqual(built, ["push", "origin", `${NEW_SHA}:refs/heads/dist`]);
    validateNonForcePushArgs(built);

    const rejected: readonly (readonly string[])[] = [
      ["push", "--force", "origin", `${NEW_SHA}:refs/heads/dist`],
      ["push", "-f", "origin", "dist"],
      ["push", "-fu", "origin", "dist"],
      ["push", "--force-with-lease=dist:abc", "origin", "dist"],
      ["push", "--mirror", "origin"],
      ["push", "--delete", "origin", "dist"],
      ["push", "origin", "+dist"],
      ["push", "origin", "+refs/heads/dist"],
      ["push", "origin", `+${NEW_SHA}:refs/heads/dist`],
      ["push", "origin", ":refs/heads/dist"],
      ["push", "origin", `${NEW_SHA}:refs/heads/main`],
      ["push", "-origin", `${NEW_SHA}:refs/heads/dist`],
    ];
    for (const bad of rejected) {
      assert.throws(() => validateNonForcePushArgs(bad), /Refusing/u);
    }
  });
});

describe("publishDistRelease", () => {
  it("stamps version and changelog into .dist, commits append-only on dist, and passes allowlisted pushArgs", () => {
    const port = new FakeGitPublishPort();
    port.files.set(
      ".dist/plugins/alpha/.claude-plugin/plugin.json",
      '{\n  "name": "alpha",\n  "version": "1.0.0"\n}\n',
    );
    port.files.set(
      ".dist/plugins/alpha/CHANGELOG.md",
      "# Changelog\n\n## [1.0.0] - 2026-12-01\n\n- Init.\n",
    );

    const result = publishDistRelease(port, {
      distDir: ".dist",
      date: "2026-12-23",
      releases: [
        {
          plugin: "alpha",
          oldVersion: "1.0.0",
          newVersion: "1.0.1",
          changelogBody: "### Changed\n\n- Rebuilt plugin bundle.",
        },
      ],
    });

    assert.equal(result.distSha, NEW_SHA);
    assert.equal(result.priorDistSha, PRIOR_SHA);
    assert.deepEqual(result.stampedPlugins, ["alpha"]);
    assert.deepEqual(result.pushArgs, ["push", "origin", `${NEW_SHA}:refs/heads/dist`]);

    assert.match(
      port.files.get(".dist/plugins/alpha/.claude-plugin/plugin.json") ?? "",
      /"version": "1\.0\.1"/u,
    );
    assert.match(
      port.files.get(".dist/plugins/alpha/CHANGELOG.md") ?? "",
      /## \[1\.0\.1\] - 2026-12-23/u,
    );

    assert.equal(port.commits.length, 1);
    assert.equal(port.commits[0]?.parentSha, PRIOR_SHA);
    assert.equal(port.commits[0]?.branch, "dist");
    assert.equal(port.commits[0]?.authorName, DEFAULT_DIST_AUTHOR_NAME);
    assert.equal(port.commits[0]?.authorEmail, DEFAULT_DIST_AUTHOR_EMAIL);

    assert.equal(port.pushes.length, 1);
    assert.deepEqual(port.pushes[0], {
      remote: "origin",
      branch: "dist",
      commitSha: NEW_SHA,
      expectedRemoteSha: PRIOR_SHA,
      pushArgs: ["push", "origin", `${NEW_SHA}:refs/heads/dist`],
    });
  });

  it("leaves .dist untouched on bootstrap refusal or later plugin failure so retries reuse the original spec", () => {
    const port = new FakeGitPublishPort();
    port.remoteSha = null;
    port.files.set(
      ".dist/plugins/alpha/.claude-plugin/plugin.json",
      '{\n  "name": "alpha",\n  "version": "1.0.0"\n}\n',
    );
    port.files.set(".dist/plugins/alpha/CHANGELOG.md", "# Changelog\n");

    const originalSpec = {
      plugin: "alpha",
      oldVersion: "1.0.0",
      newVersion: "1.0.1",
      changelogBody: "### Changed\n\n- Initial dist.",
    };

    assert.throws(
      () =>
        publishDistRelease(port, {
          distDir: ".dist",
          date: "2026-12-23",
          releases: [originalSpec],
        }),
      /allowBootstrap/u,
    );

    const bootstrapped = publishDistRelease(port, {
      distDir: ".dist",
      date: "2026-12-23",
      allowBootstrap: true,
      releases: [originalSpec],
    });
    assert.equal(bootstrapped.priorDistSha, null);
    assert.equal(bootstrapped.distSha, NEW_SHA);

    assert.throws(
      () =>
        publishDistRelease(port, {
          distDir: ".dist",
          branch: "main",
          date: "2026-12-23",
          releases: [
            {
              plugin: "alpha",
              oldVersion: "1.0.1",
              newVersion: "1.0.2",
              changelogBody: "x",
            },
          ],
        }),
      /non-dist branch/u,
    );

    assert.throws(
      () =>
        publishDistRelease(port, {
          distDir: ".dist",
          date: "2026-12-23",
          allowBootstrap: true,
          releases: [
            {
              plugin: "../escape",
              oldVersion: "1.0.0",
              newVersion: "1.0.1",
              changelogBody: "x",
            },
          ],
        }),
      /Invalid plugin name/u,
    );
  });

  it("supports empty-release bootstrap when dist does not exist yet and refuses it once dist exists", () => {
    const port = new FakeGitPublishPort();
    port.remoteSha = null;

    const bootstrapped = publishDistRelease(port, {
      distDir: ".dist",
      date: "2026-12-23",
      allowBootstrap: true,
      releases: [],
    });
    assert.equal(bootstrapped.priorDistSha, null);
    assert.equal(bootstrapped.distSha, NEW_SHA);
    assert.deepEqual(bootstrapped.stampedPlugins, []);
    assert.match(port.commits[0]?.message ?? "", /bootstrap assembled plugins/u);

    port.remoteSha = NEW_SHA;
    assert.throws(
      () =>
        publishDistRelease(port, {
          distDir: ".dist",
          date: "2026-12-23",
          allowBootstrap: true,
          releases: [],
        }),
      /Refusing empty dist publish/u,
    );
  });
});
