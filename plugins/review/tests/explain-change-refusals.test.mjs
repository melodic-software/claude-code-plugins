import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  realpathSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const SCRIPTS = join(dirname(fileURLToPath(import.meta.url)), "../skills/explain-change/scripts");
const BUILDER = join(SCRIPTS, "build-digest.mjs");
const { effectiveVisibility } = await import(
  pathToFileURL(join(SCRIPTS, "repo-visibility.mjs")).href
);

const scratch = mkdtempSync(join(tmpdir(), "explain-change-refusals-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

describe("source visibility", () => {
  test("a PRIVATE source outranks an unresolved one, and an unknown answer never lowers a known one", () => {
    const facts = join(scratch, "facts.json");
    const target = { host: "github.com", repo: "acme/public-ui", pr: "11" };
    writeFileSync(
      facts,
      JSON.stringify({
        url: "https://github.com/acme/public-ui/pull/11",
        body: "See https://other.example/acme/doc/issues/2 for context.\nFixes https://ghe.example.com/acme/sec/issues/5",
      }),
    );
    assert.equal(
      effectiveVisibility(target, facts, { extraRepos: ["../unsafe"], lookup: () => "PRIVATE" }),
      "PRIVATE",
    );
    assert.equal(
      effectiveVisibility(target, facts, {
        lookup: (host) => (host === "github.com" ? "INTERNAL" : "odd"),
      }),
      "INTERNAL",
    );
  });
});

describe("builder", () => {
  test("a plugin data dir inside a working tree is refused before the view dir is created, through a link too", () => {
    const repo = realpathSync(mkdtempSync(join(scratch, "view-tree-")));
    mkdirSync(join(repo, ".git"));
    const link = join(realpathSync(scratch), "view-tree-link");
    symlinkSync(repo, link);
    const views = join(repo, "views");
    const refused = (data) => {
      const env = { ...process.env, CLAUDE_PLUGIN_DATA: data };
      const out = spawnSync(process.execPath, [BUILDER], {
        input: '{"title":"t"}',
        encoding: "utf8",
        env,
      });
      assert.equal(out.status, 2);
      assert.equal(
        out.stderr.trimEnd().split("\n").at(-1),
        `build-digest: refused: the view dir ${views} is inside the working tree ${repo}; write the view outside it`,
      );
    };
    refused(repo);
    assert.ok(!existsSync(views));
    refused(link);
  });
});
