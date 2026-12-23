// test-scope: .github/capabilities/plugin-release/dist-publisher.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import type {
  CommitDistTreeOptions,
  GitPublishPort,
  PushFastForwardOptions,
} from "./dist-publisher.ts";
import {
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

describe("validateNonForcePushArgs", () => {
  it("allows fast-forward push arguments and refuses all force push flags and refspecs", () => {
    validateNonForcePushArgs(["push", "origin", `${NEW_SHA}:refs/heads/dist`]);

    assert.throws(
      () => validateNonForcePushArgs(["push", "--force", "origin", "dist"]),
      /Refusing non-append-only git push flag/u,
    );
    assert.throws(
      () => validateNonForcePushArgs(["push", "-f", "origin", "dist"]),
      /Refusing non-append-only git push flag/u,
    );
    assert.throws(
      () => validateNonForcePushArgs(["push", "--force-with-lease=dist:abc", "origin", "dist"]),
      /Refusing non-append-only git push flag/u,
    );
    assert.throws(
      () => validateNonForcePushArgs(["push", "origin", "+HEAD:refs/heads/dist"]),
      /Refusing force refspec/u,
    );
  });
});

describe("publishDistRelease", () => {
  it("stamps version and changelog into .dist, commits append-only on dist, and pushes fast-forward", () => {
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

    assert.equal(port.pushes.length, 1);
    assert.deepEqual(port.pushes[0], {
      remote: "origin",
      branch: "dist",
      commitSha: NEW_SHA,
      expectedRemoteSha: PRIOR_SHA,
    });
  });

  it("refuses orphan dist creation unless allowBootstrap is explicitly set, and refuses non-dist branches", () => {
    const port = new FakeGitPublishPort();
    port.remoteSha = null;
    port.files.set(
      ".dist/plugins/alpha/.claude-plugin/plugin.json",
      '{\n  "name": "alpha",\n  "version": "1.0.0"\n}\n',
    );
    port.files.set(".dist/plugins/alpha/CHANGELOG.md", "# Changelog\n");

    assert.throws(
      () =>
        publishDistRelease(port, {
          distDir: ".dist",
          date: "2026-12-23",
          releases: [
            {
              plugin: "alpha",
              oldVersion: "1.0.0",
              newVersion: "1.0.1",
              changelogBody: "### Changed\n\n- Initial dist.",
            },
          ],
        }),
      /allowBootstrap/u,
    );

    const bootstrapped = publishDistRelease(port, {
      distDir: ".dist",
      date: "2026-12-23",
      allowBootstrap: true,
      releases: [
        {
          plugin: "alpha",
          oldVersion: "1.0.1",
          newVersion: "1.0.2",
          changelogBody: "### Changed\n\n- Initial dist bootstrap.",
        },
      ],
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
              oldVersion: "1.0.2",
              newVersion: "1.0.3",
              changelogBody: "x",
            },
          ],
        }),
      /non-dist branch/u,
    );
  });
});
