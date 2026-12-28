// test-scope: .github/capabilities/plugin-release/dist-release-pipeline.ts .github/capabilities/plugin-release/dist-publisher.ts .github/capabilities/plugin-release/marketplace-projector.ts .github/capabilities/plugin-release/release-planner.ts .github/package.json .github/scripts/plugin-bundles.ts scripts/plugin-bundles/package.json scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/tree-digest.ts scripts/plugin-bundles/ports.ts scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, it } from "node:test";

import type { FileStat, FsPort, GitPort, GitTreeEntry } from "../../scripts/plugin-bundles.ts";
import type {
  CommitDistTreeOptions,
  GitPublishPort,
  PushFastForwardOptions,
} from "./dist-publisher.ts";
import { createRepoFileDeleter, runDistReleasePipeline } from "./dist-release-pipeline.ts";

const PRIOR_SHA = "1111111111111111111111111111111111111111";
const INTERMEDIATE_DIST_SHA = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
const NEW_SHA = "2222222222222222222222222222222222222222";

class InMemoryRepo implements FsPort, GitPort, GitPublishPort {
  readonly files = new Map<string, { content: Uint8Array; mode: number }>();
  readonly dirs = new Set<string>();
  readonly treesByRef = new Map<
    string,
    Map<string, { content: Uint8Array; mode: string; oid: string }>
  >();
  readonly blobsByOid = new Map<string, Uint8Array>();
  readonly fetchedRefs: { readonly sha: string; readonly distTip: string }[] = [];
  readonly deleted: string[] = [];
  readonly commits: CommitDistTreeOptions[] = [];
  readonly pushes: PushFastForwardOptions[] = [];
  remoteSha: string | null = PRIOR_SHA;
  nextSha = NEW_SHA;
  private oidCounter = 0;

  put(relPath: string, text: string, mode = 0o644): this {
    this.ensureParents(relPath);
    this.files.set(relPath, { content: new TextEncoder().encode(text), mode });
    return this;
  }

  putTreeFile(refSha: string, relPath: string, text: string, mode = "100644"): this {
    let tree = this.treesByRef.get(refSha);
    if (!tree) {
      tree = new Map();
      this.treesByRef.set(refSha, tree);
    }
    this.oidCounter += 1;
    const oid = this.oidCounter.toString(16).padStart(40, "0");
    const bytes = new TextEncoder().encode(text);
    tree.set(relPath, { content: bytes, mode, oid });
    this.blobsByOid.set(oid, bytes);
    return this;
  }

  putPrior(relPath: string, text: string, mode = "100644"): this {
    return this.putTreeFile(PRIOR_SHA, relPath, text, mode);
  }

  private ensureParents(relPath: string): void {
    const parts = relPath.split("/");
    let cur = "";
    for (let i = 0; i < parts.length - 1; i += 1) {
      const seg = parts[i];
      if (!seg) continue;
      cur = cur ? `${cur}/${seg}` : seg;
      this.dirs.add(cur);
    }
  }

  exists(relPath: string): boolean {
    return this.files.has(relPath) || this.dirs.has(relPath);
  }

  fileExists(relPath: string): boolean {
    return this.files.has(relPath);
  }

  lstat(relPath: string): FileStat | null {
    const file = this.files.get(relPath);
    if (file) {
      return { isFile: true, isDirectory: false, isSymbolicLink: false, mode: file.mode };
    }
    if (this.dirs.has(relPath)) {
      return { isFile: false, isDirectory: true, isSymbolicLink: false, mode: 0o755 };
    }
    return null;
  }

  readFile(relPath: string): Uint8Array {
    const entry = this.files.get(relPath);
    if (!entry) throw new Error(`ENOENT: ${relPath}`);
    return new Uint8Array(entry.content);
  }

  readTextFile(relPath: string): string {
    return new TextDecoder().decode(this.readFile(relPath));
  }

  writeFile(relPath: string, content: Uint8Array, mode = 0o644): void {
    this.ensureParents(relPath);
    this.files.set(relPath, { content: new Uint8Array(content), mode });
  }

  writeTextFile(relPath: string, content: string): void {
    this.writeFile(relPath, new TextEncoder().encode(content));
  }

  copyFile(srcRelPath: string, destRelPath: string, mode?: number): void {
    const src = this.files.get(srcRelPath);
    if (!src) throw new Error(`ENOENT: ${srcRelPath}`);
    this.writeFile(destRelPath, src.content, mode ?? src.mode);
  }

  mkdir(relPath: string): void {
    this.ensureParents(`${relPath}/_`);
  }

  removeDir(relPath: string): void {
    const prefix = `${relPath}/`;
    for (const key of [...this.files.keys()]) {
      if (key === relPath || key.startsWith(prefix)) this.files.delete(key);
    }
    for (const dir of [...this.dirs]) {
      if (dir === relPath || dir.startsWith(prefix)) this.dirs.delete(dir);
    }
  }

  listFiles(relDir: string): readonly string[] {
    const prefix = `${relDir}/`;
    return [...this.files.keys()]
      .filter((k) => k.startsWith(prefix))
      .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  }

  listDirs(relDir: string): readonly string[] {
    const prefix = `${relDir}/`;
    const out = new Set<string>();
    for (const dir of this.dirs) {
      if (dir.startsWith(prefix)) {
        const child = dir.slice(prefix.length).split("/")[0];
        if (child) out.add(child);
      }
    }
    return [...out].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  }

  isGitRepo(): boolean {
    return false;
  }

  refExists(_ref: string): boolean {
    return this.remoteSha !== null;
  }

  revParse(_ref: string): string | null {
    return this.remoteSha;
  }

  listTrackedFiles(relDir: string): readonly string[] {
    return this.listFiles(relDir);
  }

  listTreeAtRef(ref: string, subPath: string): readonly GitTreeEntry[] {
    const tree = this.treesByRef.get(ref);
    if (!tree) {
      return [];
    }
    const prefix = `${subPath}/`;
    return [...tree.entries()]
      .filter(([rel]) => rel.startsWith(prefix))
      .map(([relPath, item]) => ({ relPath, mode: item.mode, oid: item.oid }));
  }

  readBlobAtRef(ref: string, relPath: string): Uint8Array | null {
    const entry = this.treesByRef.get(ref)?.get(relPath);
    return entry ? new Uint8Array(entry.content) : null;
  }

  readBlobsByOid(oids: readonly string[]): ReadonlyMap<string, Uint8Array> {
    const out = new Map<string, Uint8Array>();
    for (const oid of oids) {
      const content = this.blobsByOid.get(oid);
      if (content) {
        out.set(oid, new Uint8Array(content));
      }
    }
    return out;
  }

  getRemoteRefSha(_remote: string, _branch: string): string | null {
    return this.remoteSha;
  }

  commitDistTree(options: CommitDistTreeOptions): string {
    this.commits.push(options);
    return this.nextSha;
  }

  pushFastForward(options: PushFastForwardOptions): void {
    this.pushes.push(options);
  }
}

const seedRepo = (): InMemoryRepo => {
  const repo = new InMemoryRepo();
  repo
    .put("lib/shared.sh", "#!/usr/bin/env bash\necho v2\n", 0o755)
    .put("scripts/plugin-bundles.txt", "lib/shared.sh plugins/alpha/lib/shared.sh\n")
    .put(
      "plugins/alpha/.claude-plugin/plugin.json",
      '{\n  "name": "alpha",\n  "description": "Alpha plugin",\n  "keywords": ["alpha"],\n  "metadata": { "category": "development" },\n  "version": "1.0.0"\n}\n',
    )
    .put("plugins/alpha/CHANGELOG.md", "# Changelog\n\n## [1.0.0] - 2026-12-01\n\n- Init.\n")
    .put(
      "plugins/beta/.claude-plugin/plugin.json",
      '{\n  "name": "beta",\n  "description": "Beta plugin",\n  "keywords": ["beta"],\n  "metadata": { "category": "development" },\n  "version": "2.0.0"\n}\n',
    )
    .put("plugins/beta/CHANGELOG.md", "# Changelog\n\n## [2.0.0] - 2026-12-01\n\n- Init.\n")
    .put(
      ".claude-plugin/marketplace.json",
      JSON.stringify(
        {
          name: "melodic-software",
          plugins: [
            {
              name: "alpha",
              source: {
                source: "git-subdir",
                url: "https://github.com/melodic-software/claude-code-plugins.git",
                path: "plugins/alpha",
                ref: "dist",
                sha: PRIOR_SHA,
              },
              description: "Alpha plugin",
              version: "1.0.0",
              category: "development",
              tags: ["alpha"],
              defaultEnabled: false,
            },
            {
              name: "beta",
              source: {
                source: "git-subdir",
                url: "https://github.com/melodic-software/claude-code-plugins.git",
                path: "plugins/beta",
                ref: "dist",
                sha: PRIOR_SHA,
              },
              description: "Beta plugin",
              version: "2.0.0",
              category: "development",
              tags: ["beta"],
            },
          ],
        },
        null,
        2,
      ),
    )
    .putPrior(
      "plugins/alpha/.claude-plugin/plugin.json",
      '{\n  "name": "alpha",\n  "description": "Alpha plugin",\n  "keywords": ["alpha"],\n  "metadata": { "category": "development" },\n  "version": "1.0.0"\n}\n',
    )
    .putPrior("plugins/alpha/lib/shared.sh", "#!/usr/bin/env bash\necho v1\n", "100755")
    .putPrior(
      "plugins/beta/.claude-plugin/plugin.json",
      '{\n  "name": "beta",\n  "description": "Beta plugin",\n  "keywords": ["beta"],\n  "metadata": { "category": "development" },\n  "version": "2.0.0"\n}\n',
    );
  return repo;
};

describe("runDistReleasePipeline", () => {
  it("falls back cleanly when origin/dist is absent or catalog entries are still unpinned, and bootstraps when requested", () => {
    const repo = seedRepo();
    repo.remoteSha = null;

    const fallback = runDistReleasePipeline(
      { fsPort: repo, gitPort: repo, publishPort: repo, deleteFile: (p) => repo.deleted.push(p) },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: false },
    );
    assert.equal(fallback.mode, "fallback-no-dist");
    assert.equal(repo.commits.length, 0);

    const bootstrapped = runDistReleasePipeline(
      { fsPort: repo, gitPort: repo, publishPort: repo, deleteFile: (p) => repo.deleted.push(p) },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: true },
    );
    assert.equal(bootstrapped.mode, "bootstrapped");
    assert.equal(bootstrapped.distSha, NEW_SHA);
    assert.equal(repo.commits.length, 1);

    repo.remoteSha = INTERMEDIATE_DIST_SHA;
    repo.put(
      ".claude-plugin/marketplace.json",
      JSON.stringify(
        {
          name: "melodic-software",
          plugins: [
            { name: "alpha", source: "./plugins/alpha", category: "development", tags: ["alpha"] },
            { name: "beta", source: "./plugins/beta", category: "development", tags: ["beta"] },
          ],
        },
        null,
        2,
      ),
    );
    const unpinned = runDistReleasePipeline(
      { fsPort: repo, gitPort: repo, publishPort: repo, deleteFile: (p) => repo.deleted.push(p) },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: false },
    );
    assert.equal(unpinned.mode, "fallback-unpinned");
    assert.equal(repo.commits.length, 1);

    const refreshed = runDistReleasePipeline(
      { fsPort: repo, gitPort: repo, publishPort: repo, deleteFile: (p) => repo.deleted.push(p) },
      { distDir: ".dist", date: "2026-12-24", bootstrapDist: true, bootstrapOnly: true },
    );
    assert.equal(refreshed.mode, "bootstrapped");
    assert.equal(refreshed.distSha, NEW_SHA);
    assert.equal(refreshed.releasedCount, 0);
    assert.match(refreshed.stdout, /^Refreshed refs\/heads\/dist at /u);
    assert.equal(repo.commits.length, 2);
    assert.equal(repo.commits[1]?.parentSha, INTERMEDIATE_DIST_SHA);
    assert.match(repo.commits[1]?.message ?? "", /refresh pre-cutover assembled plugins/u);
    assert.equal(repo.pushes.length, 2);
    assert.equal(repo.pushes[1]?.expectedRemoteSha, INTERMEDIATE_DIST_SHA);
  });

  it("auto-patches changed shared canonical, keeps unchanged beta pinned, and preserves defaultEnabled in marketplace.json", () => {
    const repo = seedRepo();
    const res = runDistReleasePipeline(
      { fsPort: repo, gitPort: repo, publishPort: repo, deleteFile: (p) => repo.deleted.push(p) },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: false },
    );

    assert.equal(res.mode, "released");
    assert.equal(res.releasedCount, 1);
    assert.equal(res.distSha, NEW_SHA);
    assert.match(
      res.stdout,
      /alpha: 1\.0\.0 -> 1\.0\.1 \(patch\) from 0 fragment\(s\): lib\/shared\.sh/u,
    );

    const alphaManifest = JSON.parse(
      repo.readTextFile("plugins/alpha/.claude-plugin/plugin.json"),
    ) as {
      version: string;
    };
    assert.equal(alphaManifest.version, "1.0.1");

    const catalog = JSON.parse(repo.readTextFile(".claude-plugin/marketplace.json")) as {
      plugins: {
        name: string;
        version: string;
        defaultEnabled?: boolean;
        source: { sha: string };
      }[];
    };
    const alphaEntry = catalog.plugins.find((p) => p.name === "alpha");
    const betaEntry = catalog.plugins.find((p) => p.name === "beta");
    assert.equal(alphaEntry?.version, "1.0.1");
    assert.equal(alphaEntry?.source.sha, NEW_SHA);
    assert.equal(alphaEntry?.defaultEnabled, false);
    assert.equal(betaEntry?.version, "2.0.0");
    assert.equal(betaEntry?.source.sha, PRIOR_SHA);
  });

  it("diffs against each plugin's main-pinned SHA during rebuild even when origin/dist tip already has the new bytes", () => {
    const repo = seedRepo();
    repo.remoteSha = INTERMEDIATE_DIST_SHA;
    repo
      .putTreeFile(
        INTERMEDIATE_DIST_SHA,
        "plugins/alpha/.claude-plugin/plugin.json",
        '{\n  "name": "alpha",\n  "description": "Alpha plugin",\n  "keywords": ["alpha"],\n  "metadata": { "category": "development" },\n  "version": "1.0.1"\n}\n',
      )
      .putTreeFile(
        INTERMEDIATE_DIST_SHA,
        "plugins/alpha/lib/shared.sh",
        "#!/usr/bin/env bash\necho v2\n",
        "100755",
      )
      .putTreeFile(
        INTERMEDIATE_DIST_SHA,
        "plugins/beta/.claude-plugin/plugin.json",
        '{\n  "name": "beta",\n  "description": "Beta plugin",\n  "keywords": ["beta"],\n  "metadata": { "category": "development" },\n  "version": "2.0.0"\n}\n',
      );

    const res = runDistReleasePipeline(
      {
        fsPort: repo,
        gitPort: repo,
        publishPort: repo,
        deleteFile: (p) => repo.deleted.push(p),
        ensureRefFetched: (_remote, sha, distTip) => repo.fetchedRefs.push({ sha, distTip }),
      },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: false },
    );

    assert.equal(res.mode, "released");
    assert.equal(res.releasedCount, 1);
    assert.deepEqual(repo.fetchedRefs, [{ sha: PRIOR_SHA, distTip: INTERMEDIATE_DIST_SHA }]);
    assert.equal(repo.commits[0]?.parentSha, INTERMEDIATE_DIST_SHA);
    assert.match(
      res.stdout,
      /alpha: 1\.0\.0 -> 1\.0\.1 \(patch\) from 0 fragment\(s\): lib\/shared\.sh/u,
    );
  });

  it("preserves docs convention releases without pushing dist when no plugin changed and publishes fragment-released plugins", () => {
    const repo = seedRepo();
    repo.put("lib/shared.sh", "#!/usr/bin/env bash\necho v1\n", 0o755);

    const docsOnly = runDistReleasePipeline(
      {
        fsPort: repo,
        gitPort: repo,
        publishPort: repo,
        deleteFile: (p) => repo.deleted.push(p),
        runFragmentReleaser: () => ({
          status: 0,
          stdout:
            "pr-pipeline: 1.2.0 -> 1.2.1 (patch) from 1 fragment(s): .changes/pr-pipeline/fix-12345678.md\n",
          stderr: "",
        }),
      },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: false },
    );
    assert.equal(docsOnly.mode, "released");
    assert.equal(docsOnly.releasedCount, 1);
    assert.equal(docsOnly.distSha, PRIOR_SHA);
    assert.equal(repo.commits.length, 0);
    assert.match(docsOnly.stdout, /pr-pipeline: 1\.2\.0 -> 1\.2\.1 \(patch\)/u);

    const pluginAndDocs = runDistReleasePipeline(
      {
        fsPort: repo,
        gitPort: repo,
        publishPort: repo,
        deleteFile: (p) => repo.deleted.push(p),
        runFragmentReleaser: () => {
          repo.put(
            "plugins/beta/.claude-plugin/plugin.json",
            '{\n  "name": "beta",\n  "description": "Beta plugin",\n  "keywords": ["beta"],\n  "metadata": { "category": "development" },\n  "version": "2.1.0"\n}\n',
          );
          return {
            status: 0,
            stdout: [
              "beta: 2.0.0 -> 2.1.0 (minor) from 2 fragment(s): .changes/beta/a-11111111.md .changes/beta/b-22222222.md",
              "pr-pipeline: 1.2.0 -> 1.2.1 (patch) from 1 fragment(s): .changes/pr-pipeline/fix-12345678.md",
            ].join("\n"),
            stderr: "",
          };
        },
      },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: false },
    );
    assert.equal(pluginAndDocs.mode, "released");
    assert.equal(pluginAndDocs.releasedCount, 2);
    assert.equal(pluginAndDocs.distSha, NEW_SHA);
    assert.equal(repo.commits.length, 1);
    const catalog = JSON.parse(repo.readTextFile(".claude-plugin/marketplace.json")) as {
      plugins: { name: string; version: string; source: { sha: string } }[];
    };
    const betaEntry = catalog.plugins.find((p) => p.name === "beta");
    assert.equal(betaEntry?.version, "2.1.0");
    assert.equal(betaEntry?.source.sha, NEW_SHA);
  });

  it("excludes skipped plugins from auto-patch release planning and restores their prior dist files", () => {
    const repo = seedRepo();
    const res = runDistReleasePipeline(
      {
        fsPort: repo,
        gitPort: repo,
        publishPort: repo,
        deleteFile: (p) => repo.deleted.push(p),
        runFragmentReleaser: () => ({
          status: 0,
          stdout: "No valid pending changelog fragments.\n",
          stderr: [
            "FRAGMENT FRONT MATTER: .changes/alpha/bad-12345678.md: bad bump.",
            "release-plugins.sh: skipped alpha: a fragment under .changes/alpha failed validation (above); its fragments stay until fixed.",
            "",
          ].join("\n"),
        }),
      },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: false },
    );

    assert.equal(res.mode, "no-changes");
    assert.equal(res.releasedCount, 0);
    assert.equal(repo.commits.length, 0);
    assert.match(res.stderr, /FRAGMENT FRONT MATTER:/u);
    assert.match(res.stderr, /skipped alpha:/u);
    const alphaManifest = JSON.parse(
      repo.readTextFile("plugins/alpha/.claude-plugin/plugin.json"),
    ) as {
      version: string;
    };
    assert.equal(alphaManifest.version, "1.0.0");
    assert.equal(
      repo.readTextFile(".dist/plugins/alpha/lib/shared.sh"),
      "#!/usr/bin/env bash\necho v1\n",
    );
  });

  it("skips bootstrap-only runs when origin/dist exists and confines deletion including dangling symlinks", () => {
    const repo = seedRepo();
    const skipped = runDistReleasePipeline(
      { fsPort: repo, gitPort: repo, publishPort: repo, deleteFile: (p) => repo.deleted.push(p) },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: true, bootstrapOnly: true },
    );
    assert.equal(skipped.mode, "no-changes");
    assert.equal(skipped.releasedCount, 0);
    assert.equal(skipped.distSha, PRIOR_SHA);
    assert.equal(repo.commits.length, 0);

    const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "deleter-confine-"));
    try {
      const deleter = createRepoFileDeleter(tempRoot);
      assert.throws(() => deleter("../outside.txt"), /outside repoRoot/u);
      assert.throws(() => deleter("/etc/passwd"), /non-relative deletion path/u);
      const danglingLink = path.join(tempRoot, "dangling");
      fs.symlinkSync(path.join(tempRoot, "does-not-exist-outside"), danglingLink);
      assert.throws(() => deleter("dangling/file.txt"), /symbolic link segment/u);
    } finally {
      fs.rmSync(tempRoot, { recursive: true, force: true });
    }
  });

  it("materializes companion parts into dist and attributes changed part files in auto-patch releases", () => {
    const repo = seedRepo()
      .put("lib/shared.sh", "#!/usr/bin/env bash\necho v1\n", 0o755)
      .put("lib/shared-part.sh", "#!/usr/bin/env bash\necho part-v2\n", 0o755)
      .put("scripts/plugin-bundle-parts.txt", "lib/shared.sh lib/shared-part.sh\n")
      .putPrior(
        "plugins/alpha/lib/shared-part.sh",
        "#!/usr/bin/env bash\necho part-v1\n",
        "100755",
      );

    const res = runDistReleasePipeline(
      { fsPort: repo, gitPort: repo, publishPort: repo, deleteFile: (p) => repo.deleted.push(p) },
      { distDir: ".dist", date: "2026-12-24", bootstrapDist: false },
    );

    assert.equal(res.mode, "released");
    assert.equal(res.releasedCount, 1);
    assert.match(
      res.stdout,
      /alpha: 1\.0\.0 -> 1\.0\.1 \(patch\) from 0 fragment\(s\): lib\/shared-part\.sh/u,
    );
    assert.equal(
      repo.readTextFile(".dist/plugins/alpha/lib/shared-part.sh"),
      "#!/usr/bin/env bash\necho part-v2\n",
    );
    assert.equal(repo.lstat(".dist/plugins/alpha/lib/shared-part.sh")?.mode, 0o755);
  });
});
