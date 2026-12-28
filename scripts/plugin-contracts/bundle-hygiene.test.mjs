import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, relative } from "node:path";
import { describe, it } from "node:test";

import { checkBundleHygiene } from "./bundle-hygiene.mjs";

function makeFixture() {
  const root = mkdtempSync(join(tmpdir(), "bundle-hygiene-unit-"));
  const write = (rel, content) => {
    const full = join(root, ...rel.split("/"));
    mkdirSync(join(full, ".."), { recursive: true });
    writeFileSync(full, content, "utf8");
    return full;
  };
  return { root, write };
}

function buildCtx(root, pluginFiles = []) {
  const cache = new Map();
  return {
    root,
    pluginFileSet: new Set(pluginFiles),
    read: (p) => {
      if (!cache.has(p)) cache.set(p, readFileSync(p, "utf8"));
      return cache.get(p);
    },
    formatPath: (f, msg) => `${relative(root, f)}: ${msg}`,
  };
}

describe("checkBundleHygiene", () => {
  it("passes cleanly when scripts/plugin-bundles.txt is absent (Phase 2B-2A)", () => {
    const { root, write } = makeFixture();
    try {
      const copy = write("plugins/alpha/lib/shared.sh", "#!/usr/bin/env bash\n");
      const res = checkBundleHygiene(buildCtx(root, [copy]));
      assert.deepEqual(res.failures, []);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("passes when scripts/plugin-bundles.txt is active, canonicals exist, and zero copies are committed", () => {
    const { root, write } = makeFixture();
    try {
      write("lib/shared.sh", "#!/usr/bin/env bash\n");
      write("scripts/plugin-bundles.txt", "lib/shared.sh plugins/alpha/lib/shared.sh\n");
      const res = checkBundleHygiene(buildCtx(root, []));
      assert.deepEqual(res.failures, []);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("matches a shell helper's sibling program through its shared import", () => {
    const { root, write } = makeFixture();
    try {
      const alias = "lib/task.awk";
      const source = ".shared-files/home/parse.awk";
      const script = "lib/run.sh";
      const plugin = "plugins/alpha";
      write("package.json", JSON.stringify({ imports: { [`#${alias}`]: `./${source}` } }));
      write(script, "awk -f task.awk");
      write(source, "{print}");
      write(
        "scripts/plugin-bundles.txt",
        `${script} ${plugin}/${script}\n${alias} ${plugin}/${alias}`,
      );
      assert.deepEqual(checkBundleHygiene(buildCtx(root)).failures, []);
      write("scripts/plugin-bundles.txt", `${script} ${plugin}/${script}`);
      assert.equal(checkBundleHygiene(buildCtx(root)).failures.length, 1);

      const fetched = ".shared-files/other-folder/run.sh";
      const imports = { [`#${alias}`]: `./${source}`, [`#${script}`]: `./${fetched}` };
      write("package.json", JSON.stringify({ imports }));
      write(fetched, "awk -f task.awk");
      rmSync(join(root, script));
      assert.equal(checkBundleHygiene(buildCtx(root)).failures.length, 1);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("fails when a committed bundle copy exists or a canonical source is missing", () => {
    const { root, write } = makeFixture();
    try {
      write("lib/shared.sh", "#!/usr/bin/env bash\n");
      write(
        "scripts/plugin-bundles.txt",
        [
          "lib/shared.sh plugins/alpha/lib/shared.sh",
          "lib/missing.sh plugins/alpha/lib/missing.sh",
        ].join("\n"),
      );
      const committedCopy = write("plugins/alpha/lib/shared.sh", "#!/usr/bin/env bash\n");
      const res = checkBundleHygiene(buildCtx(root, [committedCopy]));
      assert.equal(res.failures.length, 2);
      assert.ok(
        res.failures.some((m) => m.includes("committed bundle copy exists under plugins/")),
      );
      assert.ok(res.failures.some((m) => m.includes('canonical source "lib/missing.sh"')));
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("reports parse errors in malformed scripts/plugin-bundles.txt", () => {
    const { root, write } = makeFixture();
    try {
      write("scripts/plugin-bundles.txt", "../escape.sh plugins/alpha/lib/escape.sh\n");
      const res = checkBundleHygiene(buildCtx(root, []));
      assert.equal(res.failures.length, 1);
      assert.match(res.failures[0], /scripts\/plugin-bundles\.txt:/u);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("checks expanded companion parts for missing canonicals and committed copies", () => {
    const { root, write } = makeFixture();
    try {
      write("lib/prerequisites.mjs", "export {};\n");
      write("lib/prerequisites-manifest.mjs", "export {};\n");
      write(
        "scripts/plugin-bundles.txt",
        "lib/prerequisites.mjs plugins/alpha/scripts/prerequisites.mjs\n",
      );
      write(
        "scripts/plugin-bundle-parts.txt",
        "lib/prerequisites.mjs lib/prerequisites-manifest.mjs\n",
      );

      const clean = checkBundleHygiene(buildCtx(root, []));
      assert.deepEqual(clean.failures, []);

      const committedPart = write(
        "plugins/alpha/scripts/prerequisites-manifest.mjs",
        "export {};\n",
      );
      const dirty = checkBundleHygiene(buildCtx(root, [committedPart]));
      assert.equal(dirty.failures.length, 1);
      assert.ok(dirty.failures[0].includes("plugins/alpha/scripts/prerequisites-manifest.mjs"));
      assert.ok(dirty.failures[0].includes('from "lib/prerequisites-manifest.mjs"'));
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("allows legacy shared-copies.txt entries while enforcing zero committed copies for plugin-bundles.txt", () => {
    const { root, write } = makeFixture();
    try {
      write("lib/a.sh", "#!/usr/bin/env bash\n");
      write("lib/b.sh", "#!/usr/bin/env bash\n");
      write("lib/b-part.sh", "#!/usr/bin/env bash\n");
      write("scripts/plugin-bundles.txt", "lib/a.sh plugins/alpha/lib/a.sh\n");
      write("scripts/shared-copies.txt", "lib/b.sh plugins/beta/lib/b.sh\n");
      write("scripts/shared-copy-parts.txt", "lib/b.sh lib/b-part.sh\n");
      const legacyCopy = write("plugins/beta/lib/b.sh", "#!/usr/bin/env bash\n");

      const res = checkBundleHygiene(buildCtx(root, [legacyCopy]));
      assert.deepEqual(res.failures, []);

      const badMigrated = write("plugins/alpha/lib/a.sh", "#!/usr/bin/env bash\n");
      const dirty = checkBundleHygiene(buildCtx(root, [legacyCopy, badMigrated]));
      assert.equal(dirty.failures.length, 1);
      assert.ok(dirty.failures[0].includes("plugins/alpha/lib/a.sh"));
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("fails when a plugin in plugin-bundles.txt still has a relative marketplace.json source and passes once pinned to git-subdir", () => {
    const { root, write } = makeFixture();
    try {
      write("lib/shared.sh", "#!/usr/bin/env bash\n");
      write("scripts/plugin-bundles.txt", "lib/shared.sh plugins/alpha/lib/shared.sh\n");
      write(
        ".claude-plugin/marketplace.json",
        JSON.stringify({
          plugins: [{ name: "alpha", source: "./plugins/alpha" }],
        }),
      );
      const unpinned = checkBundleHygiene(buildCtx(root, []));
      assert.equal(unpinned.failures.length, 1);
      assert.match(unpinned.failures[0], /not a git-subdir pin/u);

      write(
        ".claude-plugin/marketplace.json",
        JSON.stringify({
          plugins: [
            {
              name: "alpha",
              source: {
                source: "git-subdir",
                url: "https://github.com/melodic-software/claude-code-plugins.git",
                path: "plugins/alpha",
                ref: "dist",
                sha: "0123456789abcdef0123456789abcdef01234567",
              },
            },
          ],
        }),
      );
      const pinned = checkBundleHygiene(buildCtx(root, []));
      assert.deepEqual(pinned.failures, []);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("fails when a bundled .sh canonical references an unregistered sibling .awk/.jq program and passes once registered", () => {
    const { root, write } = makeFixture();
    try {
      write("lib/query.sh", '#!/usr/bin/env bash\njq -f "$(dirname "$0")/filter.jq"\n');
      write("lib/filter.jq", ".\n");
      write("scripts/plugin-bundles.txt", "lib/query.sh plugins/alpha/lib/query.sh\n");

      const missing = checkBundleHygiene(buildCtx(root, []));
      assert.equal(missing.failures.length, 1);
      assert.match(missing.failures[0], /reads lib\/filter\.jq, but no copy is registered/u);

      write("scripts/plugin-bundle-parts.txt", "lib/query.sh lib/filter.jq\n");
      const registered = checkBundleHygiene(buildCtx(root, []));
      assert.deepEqual(registered.failures, []);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("rejects registering a sibling program only under lib/ unless the canonical references lib/<program>", () => {
    const { root, write } = makeFixture();
    try {
      write("lib/query.sh", '#!/usr/bin/env bash\njq -f "$(dirname "$0")/filter.jq"\n');
      write("lib/filter.jq", ".\n");
      write(
        "scripts/plugin-bundles.txt",
        [
          "lib/query.sh plugins/alpha/scripts/query.sh",
          "lib/filter.jq plugins/alpha/lib/filter.jq",
        ].join("\n"),
      );
      const wrongPlace = checkBundleHygiene(buildCtx(root, []));
      assert.equal(wrongPlace.failures.length, 1);
      assert.match(wrongPlace.failures[0], /registered as plugins\/alpha\/scripts\/filter\.jq in/u);

      write("lib/query.sh", '#!/usr/bin/env bash\njq -f "$(dirname "$0")/../lib/filter.jq"\n');
      const explicitLib = checkBundleHygiene(buildCtx(root, []));
      assert.deepEqual(explicitLib.failures, []);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("reports missing canonical and unregistered sibling program against the exact plugin-bundles.d file", () => {
    const { root, write } = makeFixture();
    try {
      write("docs/contracts/ok.md", "# ok\n");
      write("lib/query.sh", '#!/usr/bin/env bash\njq -f "$(dirname "$0")/filter.jq"\n');
      write("lib/filter.jq", ".\n");
      write(
        "scripts/plugin-bundles.d/a-contracts.txt",
        "docs/contracts/ok.md plugins/alpha/ref/ok.md\n",
      );
      write(
        "scripts/plugin-bundles.d/b-shell.txt",
        [
          "lib/query.sh plugins/alpha/scripts/query.sh",
          "lib/missing.sh plugins/alpha/scripts/missing.sh",
        ].join("\n"),
      );
      const res = checkBundleHygiene(buildCtx(root, []));
      assert.equal(res.failures.length, 2);
      assert.ok(
        res.failures.some(
          (f) => f.includes("scripts/plugin-bundles.d/b-shell.txt") && f.includes("lib/filter.jq"),
        ),
      );
      assert.ok(
        res.failures.some(
          (f) => f.includes("scripts/plugin-bundles.d/b-shell.txt") && f.includes("lib/missing.sh"),
        ),
      );
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
});
