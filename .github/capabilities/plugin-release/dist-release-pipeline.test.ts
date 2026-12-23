// test-scope: .github/capabilities/plugin-release/dist-release-pipeline.ts .github/capabilities/plugin-release/dist-publisher.ts .github/capabilities/plugin-release/marketplace-projector.ts .github/capabilities/plugin-release/release-planner.ts scripts/plugin-bundles/package.json scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/tree-digest.ts scripts/plugin-bundles/ports.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import type { FileStat, FsPort, GitPort, GitTreeEntry } from "../../../scripts/plugin-bundles/ports.ts";
import type { CommitDistTreeOptions, GitPublishPort, PushFastForwardOptions } from "./dist-publisher.ts";
import { createRepoFileDeleter, runDistReleasePipeline } from "./dist-release-pipeline.ts";

const PRIOR_SHA = "1111111111111111111111111111111111111111";
const INTERMEDIATE_DIST_SHA = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
const NEW_SHA = "2222222222222222222222222222222222222222";

class InMemoryRepo implements FsPort, GitPort, GitPublishPort {
  readonly files = new Map<string, { content: Uint8Array; mode: number }>();
  readonly dirs = new Set<string>();
  readonly treesByRef = new Map<string, Map<string, { content: Uint8Array; mode: string }>>();
  readonly fetchedRefs: string[] = [];
  readonly deleted: string[] = [];
  readonly commits: CommitDistTreeOptions[] = [];
  readonly pushes: PushFastForwardOptions[] = [];
  remoteSha: string | null = PRIOR_SHA;
  nextSha = NEW_SHA;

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
    tree.set(relPath, { content: new TextEncoder().encode(text), mode });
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
      .map(([relPath, item]) => ({ relPath, mode: item.mode, oid: "0".repeat(40) }));
  }

  readBlobAtRef(ref: string, relPath: string): Uint8Array | null {
    const entry = this.treesByRef.get(ref)?.get(relPath);
    return entry ? new Uint8Array(entry.content) : null;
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
  it("falls back cleanly when origin/dist does not exist and bootstrapDist is false, and bootstraps when true", () => {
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
    assert.match(res.stdout, /alpha: 1\.0\.0 -> 1\.0\.1 \(patch\) from 0 fragment\(s\): lib\/shared\.sh/u);

    const alphaManifest = JSON.parse(repo.readTextFile("plugins/alpha/.claude-plugin/plugin.json")) as {
      version: string;
    };
    assert.equal(alphaManifest.version, "1.0.1");

    const catalog = JSON.parse(repo.readTextFile(".claude-plugin/marketplace.json")) as {
      plugins: { name: string; version: string; defaultEnabled?: boolean; source: { sha: string } }[];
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
        ensureRefFetched: (_remote, sha) => repo.fetchedRefs.push(sha),
      },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: false },
    );

    assert.equal(res.mode, "released");
    assert.equal(res.releasedCount, 1);
    assert.deepEqual(repo.fetchedRefs, [PRIOR_SHA]);
    assert.equal(repo.commits[0]?.parentSha, INTERMEDIATE_DIST_SHA);
    assert.match(res.stdout, /alpha: 1\.0\.0 -> 1\.0\.1 \(patch\) from 0 fragment\(s\): lib\/shared\.sh/u);
  });

  it("skips bootstrap-only runs when origin/dist already exists and confines repo file deletion inside repoRoot", () => {
    const repo = seedRepo();
    const skipped = runDistReleasePipeline(
      { fsPort: repo, gitPort: repo, publishPort: repo, deleteFile: (p) => repo.deleted.push(p) },
      { distDir: ".dist", date: "2026-12-23", bootstrapDist: true, bootstrapOnly: true },
    );
    assert.equal(skipped.mode, "no-changes");
    assert.equal(skipped.releasedCount, 0);
    assert.equal(skipped.distSha, PRIOR_SHA);
    assert.equal(repo.commits.length, 0);

    const deleter = createRepoFileDeleter("/tmp/fake-repo-root");
    assert.throws(() => deleter("../outside.txt"), /outside repoRoot/u);
    assert.throws(() => deleter("/etc/passwd"), /non-relative deletion path/u);
  });
});
