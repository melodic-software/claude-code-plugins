// test-scope: .github/workflows/*.yml .github/actions/*/action.yml
import assert from "node:assert/strict";
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { pathToFileURL } from "node:url";

const root = new URL("../../../", import.meta.url);
const workflowsDir = new URL(".github/workflows/", root);

const stepsIn = (text) => text.split(/\n(?=\s*- (?:name|uses|id|if|run|env|with|shell|continue-on-error|timeout-minutes):)/).slice(1);

const restoresOf = (stepTexts, seen = new Set(), base = root) =>
  stepTexts.flatMap((s) => {
    const uses = /^\s*(?:- )?uses: *['"]?([^\s'"#]+)/m.exec(s)?.[1] ?? "";
    if (/^actions\/cache(?:\/restore)?@/.test(uses)) return [{ uses, prefix: /\n\s*restore-keys:/.test(s) }];
    const setupNode = /^actions\/setup-node@/.test(uses) && !/\n\s*package-manager-cache: false\b/.test(s);
    if (setupNode || (/^actions\/setup-[a-z]+@/.test(uses) && /\n\s*cache: *\S/.test(s))) return [{ uses, prefix: false }];
    const local = /^\.\/(?:\.base\/)?(\.github\/actions\/[^@]+)$/.exec(uses)?.[1];
    if (!local || seen.has(local)) return [];
    seen.add(local);
    const action = ["action.yml", "action.yaml"].map((f) => new URL(`${local.replace(/\/$/, "")}/${f}`, base)).find((u) => existsSync(u));
    return action ? restoresOf(stepsIn(readFileSync(action, "utf8")), seen, base) : [];
  });

const grantsIdToken = (text) =>
  /^[ \t]*id-token:[ \t]*['"]?write['"]?[ \t]*(?:#.*)?$/m.test(text) || /^[ \t]*permissions:[ \t]*['"]?write-all\b/m.test(text);

function tokenJobRestores(text, base = root) {
  const at = text.search(/^jobs:[ \t]*$/m);
  const workflowGrant = grantsIdToken(text.slice(0, at));
  const body = text.slice(at).replace(/^jobs:.*\n/, "");
  const indent = /^([ \t]+)[A-Za-z0-9_-]+:/m.exec(body)?.[1] ?? "  ";
  return body
    .split(new RegExp(`\\n(?=${indent}[A-Za-z0-9_-]+:)`))
    .map((block) => ({ id: new RegExp(`^${indent}([A-Za-z0-9_-]+):`, "m").exec(block)?.[1], block }))
    .filter(({ id, block }) => id && (workflowGrant || grantsIdToken(block) || /request-lane-token|create-github-app-token/.test(block)))
    .flatMap(({ id, block }) => restoresOf(stepsIn(block), new Set(), base).map((r) => ({ job: id, ...r })));
}

test("no job holding id-token or a lanes App token restores a cache by a bare prefix", () => {
  const found = readdirSync(workflowsDir)
    .filter((f) => /\.ya?ml$/.test(f))
    .flatMap((f) => tokenJobRestores(readFileSync(new URL(f, workflowsDir), "utf8")).map((r) => ({ file: f, ...r })))
    .filter((r) => r.prefix);
  assert.deepEqual(found, []);
});

test("tokenJobRestores detects direct, setup-*, and composite-action cache restores", () => {
  const sample = [
    "on: workflow_dispatch",
    "jobs:",
    "  holder:",
    "    permissions:",
    "      id-token: write",
    "    steps:",
    "      - name: Run",
    "        run: echo ok",
    "  unprivileged:",
    "    permissions:",
    "      contents: read",
    "    steps:",
    "      - name: Run",
    "        run: echo ok",
    "",
  ].join("\n");
  const withStep = (job, step) => sample.replace(new RegExp(`(\\n  ${job}:\\n[\\s\\S]*?\\n    steps:\\n)`), `$1${step}`);
  const exact = "      - name: Restore\n        uses: actions/cache/restore@55cc8345863c7cc4c66a329aec7e433d2d1c52a9 # v6.1.0\n        with:\n          key: k\n";
  const fixture = mkdtempSync(join(tmpdir(), "workflow-cache-guard-"));
  try {
    mkdirSync(join(fixture, ".github/actions/restoring"), { recursive: true });
    writeFileSync(
      join(fixture, ".github/actions/restoring/action.yml"),
      `runs:\n  using: composite\n  steps:\n${exact.replace(/^ {6}/gm, "    ").replace("key: k\n", "key: k\n        restore-keys: k-\n")}`,
    );
    const base = pathToFileURL(`${fixture}/`);
    const composite = "      - name: Count\n        uses: ./.base/.github/actions/restoring # zizmor: ignore[self-repository]\n";
    const setupNode = "      - name: Node\n        uses: actions/setup-node@949feb2413d6458794dcd2491c4babbbce0c15c1 # v7.1.0\n        with:\n          node-version: 24\n";
    const setupPython = "      - name: Python\n        uses: actions/setup-python@v6\n        with:\n          cache: pip\n";
    for (const added of [exact, setupNode, setupPython]) {
      assert.deepEqual(
        tokenJobRestores(withStep("holder", added)).map((r) => [r.job, r.prefix]),
        [["holder", false]],
      );
    }
    assert.deepEqual(
      tokenJobRestores(withStep("holder", composite), base).map((r) => [r.job, r.prefix]),
      [["holder", true]],
    );
    assert.deepEqual(tokenJobRestores(withStep("unprivileged", exact)), []);
  } finally {
    rmSync(fixture, { recursive: true, force: true });
  }
});

test("a token grant is found at any indentation", () => {
  const restore = (pad) =>
    `${pad}- name: Restore\n${pad}  uses: actions/cache/restore@55cc8345863c7cc4c66a329aec7e433d2d1c52a9 # v6.1.0\n${pad}  with:\n${pad}    key: k\n${pad}    restore-keys: k-\n`;
  const wide = `on: push\njobs:\n    holder:\n        permissions:\n          id-token: write\n        steps:\n${restore("          ")}    other:\n        permissions:\n          contents: read\n        steps:\n${restore("          ")}`;
  assert.deepEqual(
    tokenJobRestores(wide).map((r) => [r.job, r.prefix]),
    [["holder", true]],
  );
  const deep = `on: push\njobs:\n  holder:\n    permissions:\n        id-token: 'write'\n    steps:\n${restore("      ")}`;
  assert.deepEqual(
    tokenJobRestores(deep).map((r) => r.job),
    ["holder"],
  );
  for (const grant of ["permissions:\n    id-token: write\n", "permissions: write-all\n"]) {
    const top = `on: push\n${grant}jobs:\n  plain:\n    steps:\n${restore("      ")}`;
    assert.deepEqual(
      tokenJobRestores(top).map((r) => r.job),
      ["plain"],
      grant,
    );
  }
});
