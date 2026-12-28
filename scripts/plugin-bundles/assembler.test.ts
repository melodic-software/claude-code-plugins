// test-scope: scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/ports.ts scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts
import assert from "node:assert/strict";
import fsNode from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, it } from "node:test";

import { createNodeFsPort } from "./adapters.ts";
import { assemblePlugins, checkBundles } from "./assembler.ts";
import type { FileStat, FsPort } from "./ports.ts";
import { sharedSources } from "./shared-sources.ts";

interface MemEntry {
  readonly kind: "file" | "symlink";
  readonly content: Uint8Array;
  readonly mode: number;
}

class MemoryFsPort implements FsPort {
  readonly files = new Map<string, MemEntry>();
  readonly dirs = new Set<string>();

  addFile(relPath: string, text: string, mode = 0o644): this {
    this.ensureParents(relPath);
    this.files.set(relPath, {
      kind: "file",
      content: new TextEncoder().encode(text),
      mode,
    });
    return this;
  }

  addSymlink(relPath: string): this {
    this.ensureParents(relPath);
    this.files.set(relPath, {
      kind: "symlink",
      content: new Uint8Array(),
      mode: 0o777,
    });
    return this;
  }

  private ensureParents(relPath: string): void {
    const parts = relPath.split("/");
    let cur = "";
    for (let i = 0; i < parts.length - 1; i += 1) {
      const segment = parts[i];
      if (!segment) continue;
      cur = cur ? `${cur}/${segment}` : segment;
      this.dirs.add(cur);
    }
  }

  exists(relPath: string): boolean {
    return this.files.has(relPath) || this.dirs.has(relPath);
  }

  lstat(relPath: string): FileStat | null {
    const entry = this.files.get(relPath);
    if (entry) {
      return {
        isFile: entry.kind === "file",
        isDirectory: false,
        isSymbolicLink: entry.kind === "symlink",
        mode: entry.mode,
      };
    }
    if (this.dirs.has(relPath)) {
      return {
        isFile: false,
        isDirectory: true,
        isSymbolicLink: false,
        mode: 0o755,
      };
    }
    return null;
  }

  readFile(relPath: string): Uint8Array {
    const entry = this.files.get(relPath);
    if (!entry) {
      throw new Error(`ENOENT: ${relPath}`);
    }
    return new Uint8Array(entry.content);
  }

  readTextFile(relPath: string): string {
    return new TextDecoder().decode(this.readFile(relPath));
  }

  writeFile(relPath: string, content: Uint8Array, mode = 0o644): void {
    this.ensureParents(relPath);
    this.files.set(relPath, {
      kind: "file",
      content: new Uint8Array(content),
      mode,
    });
  }

  copyFile(srcRelPath: string, destRelPath: string, mode?: number): void {
    const src = this.files.get(srcRelPath);
    if (!src) {
      throw new Error(`ENOENT: ${srcRelPath}`);
    }
    this.writeFile(destRelPath, src.content, mode ?? src.mode);
  }

  mkdir(relPath: string): void {
    const parts = relPath.split("/");
    let cur = "";
    for (const part of parts) {
      if (!part) continue;
      cur = cur ? `${cur}/${part}` : part;
      this.dirs.add(cur);
    }
  }

  removeDir(relPath: string): void {
    const prefix = `${relPath}/`;
    for (const key of [...this.files.keys()]) {
      if (key === relPath || key.startsWith(prefix)) {
        this.files.delete(key);
      }
    }
    for (const dir of [...this.dirs]) {
      if (dir === relPath || dir.startsWith(prefix)) {
        this.dirs.delete(dir);
      }
    }
  }

  listFiles(relDir: string): readonly string[] {
    const prefix = `${relDir}/`;
    const out: string[] = [];
    for (const key of this.files.keys()) {
      if (key.startsWith(prefix)) {
        out.push(key);
      }
    }
    return out.sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  }

  listDirs(relDir: string): readonly string[] {
    const prefix = `${relDir}/`;
    const out = new Set<string>();
    for (const dir of this.dirs) {
      if (dir.startsWith(prefix)) {
        const rest = dir.slice(prefix.length);
        const child = rest.split("/")[0];
        if (child) out.add(child);
      }
    }
    return [...out].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  }
}

function seedFixture(): MemoryFsPort {
  return new MemoryFsPort()
    .addFile("lib/helper.sh", "#!/usr/bin/env bash\necho canonical\n", 0o755)
    .addFile("lib/util.mjs", "export const x = 1;\n", 0o644)
    .addFile(
      "scripts/plugin-bundles.txt",
      [
        "lib/helper.sh plugins/alpha/scripts/helper.sh",
        "lib/util.mjs plugins/alpha/lib/util.mjs",
        "lib/util.mjs plugins/beta/lib/util.mjs",
      ].join("\n"),
    )
    .addFile("plugins/alpha/.claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0"}')
    .addFile("plugins/alpha/hooks/run.sh", "#!/usr/bin/env bash\necho run\n", 0o755)
    .addFile("plugins/beta/.claude-plugin/plugin.json", '{"name":"beta","version":"2.0.0"}')
    .addFile("plugins/beta/README.md", "# Beta\n");
}

describe("checkBundles", () => {
  it("passes when manifest, canonicals, and target plugins exist", () => {
    const fs = seedFixture();
    const result = checkBundles(fs);
    assert.equal(result.ok, true);
    assert.equal(result.entryCount, 3);
    assert.deepEqual(result.errors, []);
  });

  it("reports missing canonicals and missing target plugin manifests", () => {
    const fs = seedFixture();
    fs.files.delete("lib/helper.sh");
    fs.files.delete("plugins/beta/.claude-plugin/plugin.json");
    const result = checkBundles(fs);
    assert.equal(result.ok, false);
    assert.ok(result.errors.some((e) => e.includes("missing canonical source: lib/helper.sh")));
    assert.ok(result.errors.some((e) => e.includes('target plugin "beta" is missing')));
  });

  it("enforces --strict-no-committed-copies when enabled", () => {
    const fs = seedFixture();
    fs.addFile("plugins/alpha/lib/util.mjs", "stale committed copy");

    const phase2a = checkBundles(fs, { strictNoCommittedCopies: false });
    assert.equal(phase2a.ok, true);

    const phase2b = checkBundles(fs, { strictNoCommittedCopies: true });
    assert.equal(phase2b.ok, false);
    assert.ok(
      phase2b.errors.some((e) => e.includes("committed bundle copy must not exist on main")),
    );
  });
});

describe("sharedSources", () => {
  const read = (imports: Record<string, string>) =>
    sharedSources(new MemoryFsPort().addFile("package.json", JSON.stringify({ imports })));

  it("lists only library aliases that lead to a fetched file", () => {
    const listed = read({
      "#lib/gh.sh": "./.shared-files/home/gh.sh",
      "#lib/*": "./lib/*",
      "#scripts/run.sh": "./.shared-files/home/run.sh",
    });
    assert.deepEqual([...listed], [["lib/gh.sh", ".shared-files/home/gh.sh"]]);
  });

  it("refuses an alias or a source that leaves its folder", () => {
    assert.throws(() => read({ "#lib/../gh.sh": "./.shared-files/home/gh.sh" }));
    assert.throws(() => read({ "#lib/gh.sh": "./.shared-files/../gh.sh" }));
  });
});

describe("assemblePlugins", () => {
  it("resolves a shared source and its renamed companion before copying into a standalone plugin", () => {
    const fs = seedFixture();
    const source = ".shared-files/home/hooks";
    const helper = "lib/helper.sh";
    const part = "lib/renamed.sh";
    const output = ".dist/plugins/alpha/scripts";
    const imports = { [`#${helper}`]: `./${source}/entry.sh`, [`#${part}`]: `./${source}/part.sh` };
    fs.addFile("package.json", JSON.stringify({ imports }))
      .addFile("scripts/plugin-bundle-parts.txt", `${helper} ${part}`)
      .addFile(`${source}/entry.sh`, "from home", 0o755)
      .addFile(`${source}/part.sh`, "companion");
    fs.files.delete(helper);
    assemblePlugins(fs);
    assert.equal(fs.readTextFile(`${output}/helper.sh`), "from home");
    assert.equal(fs.readTextFile(`${output}/renamed.sh`), "companion");
    assert.equal(fs.lstat(`${output}/helper.sh`)?.mode, 0o755);
  });

  it("materializes source + mapped canonicals into .dist/plugins/<name>/ preserving +x bits", () => {
    const fs = seedFixture();
    const result = assemblePlugins(fs);

    assert.equal(result.plugins.length, 2);
    assert.equal(
      fs.readTextFile(".dist/plugins/alpha/scripts/helper.sh"),
      "#!/usr/bin/env bash\necho canonical\n",
    );
    assert.equal(fs.lstat(".dist/plugins/alpha/scripts/helper.sh")?.mode, 0o755);
    assert.equal(fs.lstat(".dist/plugins/alpha/hooks/run.sh")?.mode, 0o755);
    assert.equal(fs.lstat(".dist/plugins/alpha/lib/util.mjs")?.mode, 0o644);
    assert.equal(fs.readTextFile(".dist/plugins/beta/lib/util.mjs"), "export const x = 1;\n");
  });

  it("supports assembling a single named plugin and cleans stale files in .dist/", () => {
    const fs = seedFixture();
    fs.addFile(".dist/plugins/alpha/stale.txt", "old");
    const result = assemblePlugins(fs, { plugins: ["alpha"] });

    assert.deepEqual(
      result.plugins.map((p) => p.plugin),
      ["alpha"],
    );
    assert.equal(fs.exists(".dist/plugins/alpha/stale.txt"), false);
    assert.equal(fs.exists(".dist/plugins/beta/.claude-plugin/plugin.json"), false);
  });

  it("refuses symlinks in plugin source trees", () => {
    const fs = seedFixture();
    fs.addSymlink("plugins/alpha/link.sh");
    assert.throws(
      () => assemblePlugins(fs, { plugins: ["alpha"] }),
      /refusing to assemble symbolic link/u,
    );
  });

  it("rejects outDir values overlapping source plugins/ and leaves sources untouched", () => {
    const fs = seedFixture();
    for (const badOut of [".", "./", "build/..", "plugins", "plugins/alpha"]) {
      assert.throws(
        () => assemblePlugins(fs, { outDir: badOut }),
        /dedicated subdirectory|overlaps source tree/u,
      );
    }
    assert.equal(fs.exists("plugins/alpha/.claude-plugin/plugin.json"), true);
    assert.equal(fs.exists("plugins/beta/.claude-plugin/plugin.json"), true);
  });

  it("rejects invalid plugin names such as trailing slash and symlinked outDir ancestors", () => {
    const fs = seedFixture();
    assert.throws(() => assemblePlugins(fs, { plugins: ["alpha/"] }), /invalid plugin name/u);
    fs.addSymlink(".dist");
    assert.throws(() => assemblePlugins(fs), /symbolic link segment/u);
  });

  it("prunes removed plugins from .dist/plugins/ during --all while keeping --plugin selective", () => {
    const fs = seedFixture();
    assemblePlugins(fs);
    assert.equal(fs.exists(".dist/plugins/beta/.claude-plugin/plugin.json"), true);

    fs.removeDir("plugins/beta");
    fs.addFile(
      "scripts/plugin-bundles.txt",
      [
        "lib/helper.sh plugins/alpha/scripts/helper.sh",
        "lib/util.mjs plugins/alpha/lib/util.mjs",
      ].join("\n"),
    );

    assemblePlugins(fs, { plugins: ["alpha"] });
    assert.equal(fs.exists(".dist/plugins/beta/.claude-plugin/plugin.json"), true);

    assemblePlugins(fs);
    assert.equal(fs.exists(".dist/plugins/beta/.claude-plugin/plugin.json"), false);
    assert.equal(fs.exists(".dist/plugins/alpha/.claude-plugin/plugin.json"), true);
  });

  it("expands companion parts from plugin-bundle-parts.txt and legacy shared-copy-parts.txt", () => {
    const fs = seedFixture()
      .addFile("lib/helper-part.sh", "#!/usr/bin/env bash\necho part\n", 0o755)
      .addFile("lib/util-schema.mjs", "export const schema = 1;\n", 0o644)
      .addFile(
        "scripts/shared-copy-parts.txt",
        ["lib/helper.sh lib/helper-part.sh", "lib/util.mjs lib/util-schema.mjs"].join("\n"),
      );

    const check = checkBundles(fs);
    assert.equal(check.ok, true);
    assert.equal(check.entryCount, 6);

    const assembled = assemblePlugins(fs);
    assert.equal(assembled.plugins.length, 2);
    assert.equal(
      fs.readTextFile(".dist/plugins/alpha/scripts/helper-part.sh"),
      "#!/usr/bin/env bash\necho part\n",
    );
    assert.equal(fs.lstat(".dist/plugins/alpha/scripts/helper-part.sh")?.mode, 0o755);
    assert.equal(
      fs.readTextFile(".dist/plugins/alpha/lib/util-schema.mjs"),
      "export const schema = 1;\n",
    );
    assert.equal(
      fs.readTextFile(".dist/plugins/beta/lib/util-schema.mjs"),
      "export const schema = 1;\n",
    );

    fs.addFile("plugins/beta/lib/util-schema.mjs", "stale committed part copy");
    const strictCheck = checkBundles(fs, { strictNoCommittedCopies: true });
    assert.equal(strictCheck.ok, false);
    assert.ok(strictCheck.errors.some((e) => e.includes("plugins/beta/lib/util-schema.mjs")));
  });

  it("prefers plugin-bundle-parts.txt over shared-copy-parts.txt and rejects symlinked or missing parts", () => {
    const fs = seedFixture()
      .addFile("lib/util-schema.mjs", "export const schema = 1;\n", 0o644)
      .addFile("scripts/plugin-bundle-parts.txt", "lib/util.mjs lib/util-schema.mjs\n")
      .addFile("scripts/shared-copy-parts.txt", "lib/helper.sh lib/missing-legacy-part.sh\n");

    const okCheck = checkBundles(fs);
    assert.equal(okCheck.ok, true);
    assert.equal(okCheck.entryCount, 5);

    fs.files.delete("lib/util-schema.mjs");
    const missingPart = checkBundles(fs);
    assert.equal(missingPart.ok, false);
    assert.ok(
      missingPart.errors.some((e) => e.includes("missing canonical source: lib/util-schema.mjs")),
    );

    fs.files.delete("scripts/plugin-bundle-parts.txt");
    fs.addSymlink("scripts/plugin-bundle-parts.txt");
    const symlinkParts = checkBundles(fs);
    assert.equal(symlinkParts.ok, false);
    assert.ok(symlinkParts.errors.some((e) => e.includes("not a regular file")));
  });

  it("unions plugin-bundles.txt and shared-copies.txt during dual-manifest cutover, rejects cross-file duplicates, and scopes strict hygiene to plugin-bundles.txt", () => {
    const fs = new MemoryFsPort()
      .addFile("plugins/alpha/.claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0"}\n')
      .addFile("plugins/beta/.claude-plugin/plugin.json", '{"name":"beta","version":"1.0.0"}\n')
      .addFile("lib/helper.sh", "#!/usr/bin/env bash\necho ok\n", 0o755)
      .addFile("lib/helper-part.sh", "#!/usr/bin/env bash\necho part\n", 0o755)
      .addFile("lib/util.mjs", "export const ok = 1;\n", 0o644)
      .addFile("scripts/plugin-bundles.txt", "lib/helper.sh plugins/alpha/scripts/helper.sh\n")
      .addFile("scripts/shared-copies.txt", "lib/util.mjs plugins/beta/lib/util.mjs\n")
      .addFile("scripts/shared-copy-parts.txt", "lib/helper.sh lib/helper-part.sh\n")
      .addFile("plugins/beta/lib/util.mjs", "export const ok = 1;\n");

    const check = checkBundles(fs, { strictNoCommittedCopies: true });
    assert.equal(check.ok, true);
    assert.equal(check.entryCount, 3);
    assert.equal(check.manifestPath, "scripts/plugin-bundles.txt + scripts/shared-copies.txt");

    const assembled = assemblePlugins(fs);
    assert.equal(assembled.plugins.length, 2);
    assert.equal(fs.exists(".dist/plugins/alpha/scripts/helper.sh"), true);
    assert.equal(fs.exists(".dist/plugins/alpha/scripts/helper-part.sh"), true);
    assert.equal(fs.exists(".dist/plugins/beta/lib/util.mjs"), true);

    fs.addFile("plugins/alpha/scripts/helper.sh", "committed bundle copy");
    const strictFail = checkBundles(fs, { strictNoCommittedCopies: true });
    assert.equal(strictFail.ok, false);
    assert.ok(strictFail.errors.some((e) => e.includes("plugins/alpha/scripts/helper.sh")));
    assert.ok(!strictFail.errors.some((e) => e.includes("plugins/beta/lib/util.mjs")));

    fs.files.delete("plugins/alpha/scripts/helper.sh");
    fs.addFile(
      "scripts/shared-copies.txt",
      [
        "lib/util.mjs plugins/beta/lib/util.mjs",
        "lib/helper.sh plugins/alpha/scripts/helper.sh",
      ].join("\n"),
    );
    const dupFail = checkBundles(fs);
    assert.equal(dupFail.ok, false);
    assert.ok(dupFail.errors.some((e) => e.includes("duplicate destination")));
  });

  it("loads split scripts/plugin-bundles.d/*.txt manifests and blames the declaring file on duplicates", () => {
    const fs = new MemoryFsPort();
    fs.addFile("docs/contracts/a.md", "# contract\n");
    fs.addFile("lib/helper.sh", "#!/usr/bin/env bash\necho ok\n", 0o755);
    fs.addFile("plugins/alpha/.claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0"}');
    fs.addFile("plugins/beta/.claude-plugin/plugin.json", '{"name":"beta","version":"1.0.0"}');
    fs.addFile(
      "scripts/plugin-bundles.d/a-contracts.txt",
      "docs/contracts/a.md plugins/alpha/ref/a.md\n",
    );
    fs.addFile(
      "scripts/plugin-bundles.d/b-shell.txt",
      "lib/helper.sh plugins/beta/lib/helper.sh\n",
    );

    const okCheck = checkBundles(fs, { strictNoCommittedCopies: true });
    assert.equal(okCheck.ok, true);
    assert.equal(okCheck.entryCount, 2);

    const assembled = assemblePlugins(fs);
    assert.equal(assembled.plugins.length, 2);
    assert.equal(fs.exists(".dist/plugins/alpha/ref/a.md"), true);
    assert.equal(fs.exists(".dist/plugins/beta/lib/helper.sh"), true);

    fs.addFile(
      "scripts/plugin-bundles.d/b-shell.txt",
      ["lib/helper.sh plugins/beta/lib/helper.sh", "lib/helper.sh plugins/alpha/ref/a.md"].join(
        "\n",
      ),
    );
    const dupCheck = checkBundles(fs);
    assert.equal(dupCheck.ok, false);
    assert.ok(
      dupCheck.errors.some((e) =>
        e.includes(
          'scripts/plugin-bundles.d/b-shell.txt:2: duplicate destination "plugins/alpha/ref/a.md"',
        ),
      ),
    );
  });

  it("skips rewriting unchanged plugins and updates changed plugins without deleting output directories", () => {
    const fs = seedFixture();
    let copyCount = 0;
    let removeDirCalls: string[] = [];
    const origCopy = fs.copyFile.bind(fs);
    const origRemoveDir = fs.removeDir.bind(fs);
    fs.copyFile = (src, dest, mode) => {
      copyCount += 1;
      origCopy(src, dest, mode);
    };
    fs.removeDir = (rel) => {
      removeDirCalls.push(rel);
      origRemoveDir(rel);
    };

    assemblePlugins(fs, { plugins: ["alpha"] });
    const firstCopies = copyCount;
    assert.ok(firstCopies > 0);
    assert.equal(removeDirCalls.includes(".dist/plugins/alpha"), false);

    copyCount = 0;
    removeDirCalls = [];
    assemblePlugins(fs, { plugins: ["alpha"] });
    assert.equal(copyCount, 0, "unchanged plugin assembly should skip copying");
    assert.equal(removeDirCalls.length, 0, "unchanged plugin assembly should delete nothing");

    fs.addFile("plugins/alpha/hooks/run.sh", "#!/usr/bin/env bash\necho updated\n", 0o755);
    assemblePlugins(fs, { plugins: ["alpha"] });
    assert.equal(copyCount, 1, "changed plugin should rewrite only the modified file");
    assert.equal(
      removeDirCalls.includes(".dist/plugins/alpha"),
      false,
      "updating a plugin must never delete its output folder",
    );
    assert.equal(
      fs.readTextFile(".dist/plugins/alpha/hooks/run.sh"),
      "#!/usr/bin/env bash\necho updated\n",
    );
    assert.deepEqual(fs.listDirs(".dist"), ["plugins"]);
  });

  it("handles file/directory transitions, restores deleted output files, and prunes empty or stray directories on the real filesystem", () => {
    const tmpRoot = fsNode.mkdtempSync(path.join(os.tmpdir(), "plugin-bundles-real-"));
    try {
      const write = (rel: string, text: string, mode = 0o644) => {
        const abs = path.join(tmpRoot, rel);
        fsNode.mkdirSync(path.dirname(abs), { recursive: true });
        fsNode.writeFileSync(abs, text, "utf8");
        fsNode.chmodSync(abs, mode);
      };
      write("lib/shared.sh", "#!/usr/bin/env bash\necho shared\n", 0o755);
      write("scripts/plugin-bundles.txt", "lib/shared.sh plugins/alpha/lib/shared.sh\n");
      write("plugins/alpha/.claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0"}\n');
      write("plugins/alpha/hooks/tool", "file-version\n");
      write("plugins/alpha/skills/old-skill/SKILL.md", "# Old\n");

      const nodeFs = createNodeFsPort(tmpRoot);
      assemblePlugins(nodeFs);
      assert.deepEqual(nodeFs.listDirs(".dist"), ["plugins"]);
      assert.equal(nodeFs.readTextFile(".dist/plugins/alpha/hooks/tool"), "file-version\n");

      fsNode.rmSync(path.join(tmpRoot, ".dist/plugins/alpha/lib/shared.sh"));
      fsNode.mkdirSync(path.join(tmpRoot, ".dist/plugins/alpha/node_modules/pkg"), {
        recursive: true,
      });
      fsNode.writeFileSync(
        path.join(tmpRoot, ".dist/plugins/alpha/node_modules/pkg/index.js"),
        "stale\n",
      );
      assemblePlugins(nodeFs);
      assert.equal(
        nodeFs.exists(".dist/plugins/alpha/lib/shared.sh"),
        true,
        "deleted output file should be restored",
      );
      assert.equal(
        nodeFs.exists(".dist/plugins/alpha/node_modules"),
        false,
        "stray skipped-name directory should be pruned",
      );

      fsNode.rmSync(path.join(tmpRoot, "plugins/alpha/hooks/tool"));
      write("plugins/alpha/hooks/tool/run.sh", "dir-version\n", 0o755);
      fsNode.rmSync(path.join(tmpRoot, "plugins/alpha/skills/old-skill"), { recursive: true });
      assemblePlugins(nodeFs);
      assert.equal(nodeFs.readTextFile(".dist/plugins/alpha/hooks/tool/run.sh"), "dir-version\n");
      assert.equal(
        nodeFs.exists(".dist/plugins/alpha/skills/old-skill"),
        false,
        "removed skill directory should be pruned",
      );

      fsNode.rmSync(path.join(tmpRoot, "plugins/alpha/hooks/tool"), { recursive: true });
      write("plugins/alpha/hooks/tool", "back-to-file\n");
      assemblePlugins(nodeFs);
      assert.equal(nodeFs.readTextFile(".dist/plugins/alpha/hooks/tool"), "back-to-file\n");

      const outTool = path.join(tmpRoot, ".dist/plugins/alpha/hooks/tool");
      const strayLink = path.join(tmpRoot, ".dist/plugins/alpha/hooks/stray-link");
      const strayNodeModulesLink = path.join(tmpRoot, ".dist/plugins/alpha/node_modules");
      const strayRootFile = path.join(tmpRoot, ".dist/plugins/stray.txt");
      const orphanTmp = path.join(tmpRoot, ".dist/plugins/alpha/hooks/.tool.tmp.99999.0");
      fsNode.rmSync(outTool);
      fsNode.symlinkSync(path.join(tmpRoot, "plugins/alpha/hooks/tool"), outTool);
      fsNode.symlinkSync(path.join(tmpRoot, "plugins/alpha/hooks/tool"), strayLink);
      fsNode.symlinkSync(path.join(tmpRoot, "plugins/alpha/hooks"), strayNodeModulesLink);
      fsNode.writeFileSync(strayRootFile, "stray\n");
      fsNode.writeFileSync(orphanTmp, "orphan\n");
      assemblePlugins(nodeFs);
      assert.equal(fsNode.lstatSync(outTool).isSymbolicLink(), false);
      assert.equal(fsNode.existsSync(strayLink), false, "stray output symlink should be pruned");
      assert.equal(
        fsNode.existsSync(strayNodeModulesLink),
        false,
        "stale skipped-name symlink should be pruned",
      );
      assert.equal(
        fsNode.existsSync(strayRootFile),
        false,
        "stray file directly under .dist/plugins should be pruned",
      );
      assert.equal(fsNode.existsSync(orphanTmp), false, "orphan temp file should be pruned");
      assert.equal(nodeFs.readTextFile(".dist/plugins/alpha/hooks/tool"), "back-to-file\n");
    } finally {
      fsNode.rmSync(tmpRoot, { recursive: true, force: true });
    }
  });
});
