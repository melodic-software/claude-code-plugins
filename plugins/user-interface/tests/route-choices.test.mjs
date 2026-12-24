import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { routeChoices } from "../scripts/lib/route-choices.mjs";

const row = (id, rank, more = {}) => ({
  concern: "c",
  id,
  rank,
  kind: "plugin",
  detect: id,
  account: "none",
  status: "confirmed",
  platforms: ["linux"],
  pointer: `https://example.com/${rank}`,
  ...more,
});
const run = (rows, ctx = {}) =>
  routeChoices(rows, {
    bundled: rows,
    installed: [],
    stack: [],
    accountTools: true,
    platform: "linux",
    ...ctx,
  }).c;
const ids = (list) => list.map((r) => r.id);

test("rows come back in rank order, installed ones to use and the rest to offer", () => {
  const c = run([row("late", 3), row("have", 2), row("early", 1)], { installed: ["have", "late"] });
  assert.deepEqual(ids(c.use), ["have", "late"]);
  assert.deepEqual(c.offer, [
    { id: "early", rank: 1, kind: "plugin", pointer: "https://example.com/1" },
  ]);
  assert.deepEqual(c.dropped, {});
});

test("each mechanical test drops a row from use and offer alike, with its reason", () => {
  const rows = [
    row("deferred", 1, { status: "deferred" }),
    row("stacked", 2, { stack: "expo" }),
    row("login", 3, { account: "login" }),
  ];
  for (const installed of [[], ids(rows)]) {
    const c = run(rows, { installed, accountTools: false });
    assert.deepEqual([c.use, c.offer], [[], []]);
    assert.deepEqual(c.dropped, {
      deferred: ["deferred"],
      "project is not on the expo stack": ["stacked"],
      "account-bound tools are turned off": ["login"],
    });
  }
  assert.deepEqual(ids(run(rows, { installed: ids(rows), stack: ["expo"] }).use), [
    "stacked",
    "login",
  ]);
});

test("an installed row that is not connected is neither used nor offered", () => {
  const c = run([row("down", 1, { kind: "mcp" })], {
    installed: ["down"],
    reachable: { down: false },
  });
  assert.deepEqual(c, { use: [], offer: [], dropped: { "installed, not connected": ["down"] } });
});

test("an account-bound row whose sign-in state is unknown says so", () => {
  const c = run([row("figma", 1, { account: "login" })], {
    installed: ["figma"],
    reachable: { figma: null },
  });
  assert.deepEqual(c.use, [
    { id: "figma", rank: 1, kind: "plugin", account: "login", may_need_sign_in: true },
  ]);
});

test("an offer needs an install page, this operating system and no namesake from another marketplace", () => {
  const rows = [
    row("own", 1, { pointer: undefined }),
    row("mac", 2, { platforms: ["macos"] }),
    row("namesake", 3),
    row("ok", 4),
  ];
  assert.deepEqual(ids(run(rows, { uncertain: { namesake: "elsewhere" } }).offer), ["ok"]);
  assert.deepEqual(
    ids(run(rows, { uncertain: { namesake: "elsewhere" }, platform: "darwin" }).offer),
    ["mac"],
  );
});

test("what only the session can settle is left as a check", () => {
  const c = run(
    [
      row("styled", 1, { style: "pixel-art" }),
      row("frontend-design@m", 2),
      row("bought", 3, { account: "paid" }),
      row("Artifact", 4, { kind: "tool" }),
    ],
    { installed: ["styled", "frontend-design@m", "bought"] },
  );
  assert.match(c.use[0].check[0], /pixel-art style/);
  assert.match(c.use[1].check[0], /Project first/);
  assert.match(c.use[2].check[0], /no free row/);
  assert.match(c.use[3].check[0], /tool and skill listing/);
  assert.deepEqual(c.offer, [], "a tool row is never offered");
});

test("with no readable plugin list every row is checked against the session, for use and for offer", () => {
  const c = run([row("a", 1), row("b", 2, { status: "deferred" })], { installed: null });
  assert.deepEqual([ids(c.use), ids(c.offer)], [["a"], ["a"]]);
  assert.match(c.use[0].check[0], /has it$/);
  assert.match(c.offer[0].check[0], /does not have it$/);
});

test("a row the team file added or repointed names its source, and an unconfirmed one its status", () => {
  const c = run([row("team", 1), row("shipped", 2, { status: "unconfirmed" })], {
    bundled: [row("shipped", 2)],
  });
  assert.deepEqual(
    c.offer.map((r) => [r.id, r.source, r.status]),
    [
      ["team", "team file", undefined],
      ["shipped", undefined, "unconfirmed"],
    ],
  );
});

test("detect reports a plugin installed here but turned off, and offers one installed only for another project", () => {
  const dir = mkdtempSync(join(tmpdir(), "route-choices-"));
  try {
    const list = (record) => {
      writeFileSync(
        join(dir, "plugins.json"),
        JSON.stringify([
          {
            id: "frontend-design@claude-plugins-official",
            enabled: false,
            projectEnabled: false,
            ...record,
          },
        ]),
      );
      writeFileSync(join(dir, "mcp.txt"), "");
      const script = join(dirname(fileURLToPath(import.meta.url)), "../scripts/detect.mjs");
      const r = spawnSync(
        process.execPath,
        [
          script,
          "--config",
          "--choices",
          "--project",
          dir,
          "--home",
          join(dir, "home"),
          "--plugin-list-json",
          join(dir, "plugins.json"),
          "--mcp-list",
          join(dir, "mcp.txt"),
        ],
        { encoding: "utf8" },
      );
      assert.equal(r.status, 0, r.stderr);
      return JSON.parse(r.stdout).choices["visual-direction"];
    };
    const id = "frontend-design@claude-plugins-official";
    for (const record of [{ scope: "user" }, { scope: "local", projectPath: dir }]) {
      const c = list(record);
      assert.deepEqual(
        [c.dropped["installed, turned off"], ids(c.offer).includes(id)],
        [[id], false],
        record.scope,
      );
    }
    assert.ok(
      ids(list({ scope: "project", projectPath: join(dir, "elsewhere") }).offer).includes(id),
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
