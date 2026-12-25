import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, relative, sep } from "node:path";
import { describe, it } from "node:test";

import { checkRetirements } from "./retirements.mjs";
import {
  badRepoRelativePath,
  ereProblem,
  isRealDate,
  parseRetirementsManifest,
  validateRetirementRecords,
} from "./retirements-parser.mjs";

const VALID_RECORD = [
  "id: demo-r001",
  "retired: 2026-04-01",
  "plugin_version: 1.2.3",
  "kind: file",
  "path: .claude/old.json",
  "action: delete",
  "note: replaced by new config",
].join("\n");

function makeRetirementsFixture({ manifest = VALID_RECORD, evalText = "covers demo-r001" } = {}) {
  const root = mkdtempSync(join(tmpdir(), "retirements-unit-"));
  const write = (rel, content) => {
    const full = join(root, ...rel.split("/"));
    mkdirSync(join(full, ".."), { recursive: true });
    writeFileSync(full, content, "utf8");
    return full;
  };
  const files = [];
  files.push(write("plugins/harness-config/lib/check-retirements.sh", "#!/usr/bin/env bash\n"));
  if (manifest !== null) {
    files.push(write("plugins/demo/retirements.yaml", `${manifest}\n`));
    files.push(write("plugins/demo/lib/check-retirements.sh", "#!/usr/bin/env bash\n"));
    files.push(
      write("plugins/demo/skills/setup/SKILL.md", "---\n---\nRuns check-retirements.sh\n"),
    );
    if (evalText !== null) {
      files.push(
        write(
          "plugins/demo/skills/setup/evals/evals.json",
          JSON.stringify({ evals: [{ name: "retire", prompt: evalText }] }),
        ),
      );
    }
  }
  return { root, files, write };
}

function buildContext(root, files, base) {
  const pluginRoot = join(root, "plugins");
  const cache = new Map();
  return {
    root,
    pluginRoot,
    pluginFiles: files,
    pluginFileSet: new Set(files),
    retirementManifests: files.filter(
      (f) =>
        relative(pluginRoot, f).split(sep).length === 2 && f.endsWith(`${sep}retirements.yaml`),
    ),
    read: (p) => {
      if (!cache.has(p)) cache.set(p, readFileSync(p, "utf8"));
      return cache.get(p);
    },
    filesIn: (dir) => files.filter((f) => f.startsWith(dir + sep)),
    pluginPathParts: (f) => relative(pluginRoot, f).split(sep),
    formatPath: (f, msg) => `${relative(root, f)}: ${msg}`,
    base: base ?? {
      baseSha: null,
      baseRefLabel: null,
      notices: [],
      failures: [],
      readBaseFile: () => null,
      diffNameOnly: () => [],
    },
  };
}

describe("retirements parser & record validation", () => {
  it("parses flat multi-record manifests and rejects indentation, lists, and duplicate keys", () => {
    const ok = parseRetirementsManifest(
      `${VALID_RECORD}\n---\n${VALID_RECORD.replace("demo-r001", "demo-r002")}`,
    );
    assert.equal(ok.errors.length, 0);
    assert.equal(ok.records.length, 2);

    const bad = parseRetirementsManifest(
      '  indented: yes\n- list: no\nid: demo-r001\nid: demo-r002\nnote: "unterminated\n',
    );
    assert.equal(bad.errors.length, 4);
    assert.match(bad.errors[0], /indented lines are not allowed/);
    assert.match(bad.errors[1], /lists are not allowed/);
    assert.match(bad.errors[2], /duplicate key "id"/);
    assert.match(bad.errors[3], /unterminated or malformed double-quoted/);
  });

  it("validates dates, repo-relative paths, and ERE syntax", () => {
    assert.equal(isRealDate("2026-02-28"), true);
    assert.equal(isRealDate("2026-02-29"), false);
    assert.equal(badRepoRelativePath(".claude/foo.json"), false);
    assert.equal(badRepoRelativePath("../escape"), true);
    assert.equal(badRepoRelativePath("/abs/path"), true);
    assert.equal(ereProblem("^foo[[:alpha:]]+(bar)$"), null);
    assert.equal(ereProblem("(unclosed"), "unbalanced parentheses");
    assert.equal(ereProblem("[unterminated"), "unterminated bracket expression");
  });

  it("flags invalid record fields, scope constraints, and migrate without successor", () => {
    const { records } = parseRetirementsManifest(
      [
        "id: wrong-r001",
        "retired: 2026-02-30",
        "plugin_version: not-semver",
        "scope: plugin-data",
        "kind: line",
        "path: illegal-entry",
        "action: migrate",
        "note: missing match and successor",
        "extra_key: nope",
      ].join("\n"),
    );
    const failures = [];
    validateRetirementRecords({
      manifestPath: "plugins/demo/retirements.yaml",
      plugin: "demo",
      records,
      fail: (_path, msg) => failures.push(msg),
    });
    assert.ok(failures.some((m) => m.includes('unknown key "extra_key"')));
    assert.ok(failures.some((m) => m.includes('"id" must match')));
    assert.ok(failures.some((m) => m.includes("real YYYY-MM-DD date")));
    assert.ok(failures.some((m) => m.includes("must be semver")));
    assert.ok(failures.some((m) => m.includes("must be file or dir for scope plugin-data")));
    assert.ok(failures.some((m) => m.includes("declared allowlist")));
    assert.ok(failures.some((m) => m.includes('"match" is required when kind is line')));
    assert.ok(failures.some((m) => m.includes('action migrate requires "successor"')));
  });
});

describe("checkRetirements", () => {
  it("passes on a valid plugin with synced helper, setup ref, and eval coverage", () => {
    const { root, files } = makeRetirementsFixture();
    try {
      const res = checkRetirements(buildContext(root, files));
      assert.deepEqual(res.failures, []);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("enforces append-only rules against base while allowing status, note, and successor changes", () => {
    const updatedManifest = `${VALID_RECORD.replace("replaced by new config", "updated note")}\nstatus: report-only`;
    const { root, files } = makeRetirementsFixture({ manifest: updatedManifest });
    try {
      const baseAllow = {
        baseSha: "1111111111111111111111111111111111111111",
        baseRefLabel: "origin/main",
        notices: [],
        failures: [],
        diffNameOnly: () => ["plugins/demo/retirements.yaml"],
        readBaseFile: () => `${VALID_RECORD}\n`,
      };
      const okRes = checkRetirements(buildContext(root, files, baseAllow));
      assert.deepEqual(okRes.failures, []);

      const mutatedBase = {
        ...baseAllow,
        readBaseFile: () =>
          `${VALID_RECORD.replace(".claude/old.json", ".claude/different.json")}\n---\n${VALID_RECORD.replace("demo-r001", "demo-r002")}\n`,
      };
      const badRes = checkRetirements(buildContext(root, files, mutatedBase));
      assert.ok(badRes.failures.some((m) => m.includes('"path" changed since origin/main')));
      assert.ok(
        badRes.failures.some((m) => m.includes('record "demo-r002" was present at origin/main')),
      );
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("flags missing eval coverage and orphan helper copies", () => {
    const { root, files, write } = makeRetirementsFixture({ evalText: "unrelated eval" });
    try {
      const orphan = write("plugins/other/lib/check-retirements.sh", "#!/usr/bin/env bash\n");
      const res = checkRetirements(buildContext(root, [...files, orphan]));
      assert.ok(
        res.failures.some((m) => m.includes('no eval covers retirement record "demo-r001"')),
      );
      assert.ok(
        res.failures.some((m) => m.includes("carried but the plugin ships no retirements.yaml")),
      );
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("reads canonical lib/check-retirements.sh directly and validates scripts/plugin-bundles.txt entries without committed copies", () => {
    const root = mkdtempSync(join(tmpdir(), "retirements-canonical-"));
    const write = (rel, content) => {
      const full = join(root, ...rel.split("/"));
      mkdirSync(join(full, ".."), { recursive: true });
      writeFileSync(full, content, "utf8");
      return full;
    };
    try {
      write("lib/check-retirements.sh", "#!/usr/bin/env bash\necho canonical\n");
      const files = [
        write("plugins/demo/retirements.yaml", `${VALID_RECORD}\n`),
        write("plugins/demo/skills/setup/SKILL.md", "---\n---\nRuns check-retirements.sh\n"),
        write(
          "plugins/demo/skills/setup/evals/evals.json",
          JSON.stringify({ evals: [{ name: "retire", prompt: "covers demo-r001" }] }),
        ),
      ];
      write(
        "scripts/plugin-bundles.txt",
        "lib/check-retirements.sh plugins/demo/lib/check-retirements.sh\n",
      );
      const okRes = checkRetirements(buildContext(root, files));
      assert.deepEqual(okRes.failures, []);

      write(
        "scripts/plugin-bundles.txt",
        "lib/check-retirements.sh plugins/other/lib/check-retirements.sh\n",
      );
      const badRes = checkRetirements(buildContext(root, files));
      assert.ok(badRes.failures.some((m) => m.includes("missing bundle entry")));
      assert.ok(badRes.failures.some((m) => m.includes("ships no retirements.yaml")));
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("accepts a byte-identical committed helper during dual-manifest migration when plugin-bundles.txt exists", () => {
    const root = mkdtempSync(join(tmpdir(), "retirements-dual-"));
    const write = (rel, content) => {
      const full = join(root, ...rel.split("/"));
      mkdirSync(join(full, ".."), { recursive: true });
      writeFileSync(full, content, "utf8");
      return full;
    };
    try {
      const canonical = "#!/usr/bin/env bash\necho canonical\n";
      write("lib/check-retirements.sh", canonical);
      write("scripts/plugin-bundles.txt", "lib/hook-git.sh plugins/demo/hooks/hook-git.sh\n");
      const files = [
        write("plugins/demo/retirements.yaml", `${VALID_RECORD}\n`),
        write("plugins/demo/lib/check-retirements.sh", canonical),
        write("plugins/demo/skills/setup/SKILL.md", "---\n---\nRuns check-retirements.sh\n"),
        write(
          "plugins/demo/skills/setup/evals/evals.json",
          JSON.stringify({ evals: [{ name: "retire", prompt: "covers demo-r001" }] }),
        ),
      ];
      const okRes = checkRetirements(buildContext(root, files));
      assert.deepEqual(okRes.failures, []);

      write("plugins/demo/lib/check-retirements.sh", "#!/usr/bin/env bash\necho drifted\n");
      const driftedRes = checkRetirements(buildContext(root, files));
      assert.ok(driftedRes.failures.some((m) => m.includes("must remain byte-identical")));
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("discovers bundled check-retirements.sh across multiple scripts/plugin-bundles.d/*.txt files", () => {
    const root = mkdtempSync(join(tmpdir(), "retirements-dir-unit-"));
    const write = (rel, content) => {
      const full = join(root, ...rel.split("/"));
      mkdirSync(dirname(full), { recursive: true });
      writeFileSync(full, content);
      return full;
    };
    try {
      write("lib/check-retirements.sh", "#!/usr/bin/env bash\necho canonical\n");
      write(
        "scripts/plugin-bundles.d/a-contracts.txt",
        "docs/contracts/x.md plugins/other/ref/x.md\n",
      );
      write(
        "scripts/plugin-bundles.d/b-shell.txt",
        "lib/check-retirements.sh plugins/demo/lib/check-retirements.sh\n",
      );
      const files = [
        write("plugins/demo/retirements.yaml", `${VALID_RECORD}\n`),
        write("plugins/demo/skills/setup/SKILL.md", "---\n---\nRuns check-retirements.sh\n"),
        write(
          "plugins/demo/skills/setup/evals/evals.json",
          JSON.stringify({ evals: [{ name: "retire", prompt: "covers demo-r001" }] }),
        ),
      ];
      const res = checkRetirements(buildContext(root, files));
      assert.deepEqual(res.failures, []);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
});
