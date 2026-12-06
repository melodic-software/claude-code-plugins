import assert from "node:assert/strict";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../../../lib/test-tmp.mjs";

import { loadTrustedActors as statusList } from "../../actions/resolve-config/read-status.mjs";
import { loadTrustedActors, loadTrustedList as triggerList } from "../../actions/check-trusted-trigger/check-trusted-trigger.mjs";
import { LIST_FIXTURE, listCommits } from "./trusted-actors.fixtures.mjs";
import { listBlob, listChangedAt, loadTrustedList, readRawTrustedActors, STANDARDS_LIST_PATH, trustedListPath } from "./trusted-actors.mjs";

const ROOT = fileURLToPath(new URL("../../../", import.meta.url));

test("the list is read from the standards checkout STANDARDS_DIR names, else the path the workflow gives; with neither it throws", () => {
  assert.equal(STANDARDS_LIST_PATH, "components/trusted-actors/trusted-actors.json");
  assert.equal(trustedListPath({ STANDARDS_DIR: "/s" }, "/given"), "/s/components/trusted-actors/trusted-actors.json");
  assert.equal(trustedListPath({}, "/given"), "/given");
  for (const [env, given] of [[{}, undefined], [{ STANDARDS_DIR: "" }, ""], [{ BASE_PATH: "/b" }, undefined]]) {
    assert.throws(() => trustedListPath(env, given), /STANDARDS_DIR is unset/, JSON.stringify(env));
  }
});

test("read-status reads the list from STANDARDS_DIR, else TRUSTED_ACTORS_PATH, and never the BASE_PATH copy", () => {
  const standards = tempDir("trusted-actors-standards-");
  mkdirSync(dirname(join(standards, STANDARDS_LIST_PATH)), { recursive: true });
  writeFileSync(join(standards, STANDARDS_LIST_PATH), '{"marker":2}');
  assert.deepEqual(statusList({ STANDARDS_DIR: standards, TRUSTED_ACTORS_PATH: "/missing", BASE_PATH: "/missing" }), { marker: 2 });
  assert.deepEqual(statusList({ TRUSTED_ACTORS_PATH: join(standards, STANDARDS_LIST_PATH), BASE_PATH: "/missing" }), { marker: 2 });
  const copy = tempDir("trusted-actors-copy-");
  const legacy = join(copy, ".github/standards/trusted-actors/trusted-actors.json");
  mkdirSync(dirname(legacy), { recursive: true });
  writeFileSync(legacy, '{"marker":1}');
  assert.throws(() => statusList({ BASE_PATH: copy }), /STANDARDS_DIR is unset/);
  assert.throws(() => statusList({}), /STANDARDS_DIR is unset/, "the default .base copy is not read either");
});

test("resolve-config, which imports nothing from scripts/lib, names the same standards path", () => {
  const source = readFileSync(join(ROOT, ".github/actions/resolve-config/resolve-config.mjs"), "utf8");
  assert.match(source, new RegExp(`\\nconst STANDARDS_TRUSTED_ACTORS_PATH = "${STANDARDS_LIST_PATH.replaceAll(".", "\\.")}";\\n`));
});

test("check-trusted-trigger hands out this module's validated list", () => {
  assert.equal(triggerList, loadTrustedList);
});

const h = { id: 7, login: "Owner", kind: "human" };
const b = { id: 8, login: "claude[bot]", kind: "bot" };
const d = { id: 9, login: "dependabot[bot]", kind: "bot" };
const doc = (actors, extra = {}) => JSON.stringify({ version: 1, actors, ...extra });
const FIXTURES = {
  missing: null,
  "not-json": "{",
  null: "null",
  array: "[]",
  "empty-object": "{}",
  "no-actors": JSON.stringify({ version: 1 }),
  "actors-object": JSON.stringify({ version: 1, actors: {} }),
  "no-version": JSON.stringify({ actors: [h, b, d] }),
  "version-2": JSON.stringify({ version: 2, actors: [h, b, d] }),
  "extra-top-key": doc([h, b, d], { note: "x" }),
  empty: doc([]),
  "actor-extra-key": doc([{ ...h, note: "x" }, b, d]),
  "actor-null": doc([null, h]),
  "id-zero": doc([{ ...h, id: 0 }]),
  "id-negative": doc([{ ...h, id: -3 }]),
  "id-string": doc([{ ...h, id: "7" }, { ...b, id: "8" }, { ...d, id: "9" }]),
  "id-float": doc([{ ...h, id: 1.5 }]),
  "id-unsafe": doc([{ ...h, id: 2 ** 60 }]),
  "kind-unknown": doc([{ ...h, kind: "robot" }]),
  "login-number": doc([{ ...h, login: 5 }]),
  "login-case": doc([h, { id: 10, login: "OWNER", kind: "human" }]),
  "bot-as-human": doc([{ ...b, kind: "human" }, { ...d, kind: "human" }]),
  "no-bots": doc([h]),
};

const COLUMNS = ["loadTrustedList", "loadTrustedActors", "read-status loadTrustedActors"];
const RAW = "raw";
const U = 2 ** 60;
const RECORDED_ON_MAIN = {
  missing: ["!Error", "!Error", "!Error"],
  "not-json": ["!SyntaxError", "!SyntaxError", "!SyntaxError"],
  null: ["!Error", "!Error", RAW],
  array: ["!Error", "!Error", RAW],
  "empty-object": ["!Error", "!Error", RAW],
  "no-actors": ["!Error", "!Error", RAW],
  "actors-object": ["!Error", "!Error", RAW],
  "no-version": ["!Error", "!Error", RAW],
  "version-2": ["!Error", "!Error", RAW],
  "extra-top-key": ["!Error", "!Error", RAW],
  empty: [{ ids: [], humans: [], logins: [] }, [], RAW],
  "actor-extra-key": ["!Error", "!Error", RAW],
  "actor-null": ["!Error", "!Error", RAW],
  "id-zero": ["!Error", "!Error", RAW],
  "id-negative": ["!Error", "!Error", RAW],
  "id-string": ["!Error", "!Error", RAW],
  "id-float": ["!Error", "!Error", RAW],
  "id-unsafe": [{ ids: [U], humans: [U], logins: [["owner", U]] }, [U], RAW],
  "kind-unknown": ["!Error", "!Error", RAW],
  "login-number": ["!Error", "!Error", RAW],
  "login-case": [{ ids: [7, 10], humans: [7, 10], logins: [["owner", 10]] }, [7, 10], RAW],
  "bot-as-human": [{ ids: [8, 9], humans: [8, 9], logins: [["claude[bot]", 8], ["dependabot[bot]", 9]] }, [8, 9], RAW],
  "no-bots": [{ ids: [7], humans: [7], logins: [["owner", 7]] }, [7], RAW],
};

const cell = (fn) => {
  try {
    const value = fn();
    return value instanceof Set ? [...value] : value;
  } catch (error) {
    return `!${error.constructor.name}`;
  }
};
const view = (list) => ({ ids: [...list.ids], humans: [...list.humans], logins: [...list.logins] });

function standardsTreeForFixture() {
  const tree = tempDir("trusted-actors-tree-");
  mkdirSync(dirname(join(tree, STANDARDS_LIST_PATH)), { recursive: true });
  return tree;
}

function readers(path, text, tree) {
  if (text === null) {
    rmSync(join(tree, STANDARDS_LIST_PATH), { force: true });
  } else {
    writeFileSync(join(tree, STANDARDS_LIST_PATH), text);
  }
  return [
    cell(() => view(loadTrustedList(path))),
    cell(() => loadTrustedActors(path)),
    cell(() => statusList({ STANDARDS_DIR: tree })),
  ];
}

test("every reader, permissive ones included, returns what main returned on each malformed list", () => {
  const dir = tempDir("trusted-actors-fixtures-");
  const tree = standardsTreeForFixture();
  for (const [name, text] of Object.entries(FIXTURES)) {
    const path = join(dir, `${name}.json`);
    if (text !== null) {
      writeFileSync(path, text);
    }
    const got = readers(path, text, tree);
    RECORDED_ON_MAIN[name].forEach((want, i) => {
      assert.deepEqual(got[i], want === RAW ? JSON.parse(text) : want, `${COLUMNS[i]} on the ${name} list returns what main returned ("!Name" is a throw)`);
    });
  }
});

test("on the captured standards list every reader agrees with the validated view", () => {
  const path = LIST_FIXTURE;
  const text = readFileSync(path, "utf8");
  const tree = standardsTreeForFixture();
  const list = loadTrustedList(path);
  const humans = [...list.humans];
  assert.ok(humans.length > 0, "the list names a person");
  assert.deepEqual(readers(path, text, tree), [
    view(list),
    [...list.ids],
    readRawTrustedActors(path),
  ]);
});

test("listBlob is git's blob id of the bytes", () => {
  assert.equal(listBlob(Buffer.from("")), "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391");
  assert.equal(listBlob(Buffer.from("hello\n")), "ce013625030ba8dba906f756967f9e9ca394464a");
});

test("listChangedAt reads the newest commit touching the list at the standards commit", async () => {
  const sha = "5".repeat(40);
  const reads = [];
  const answering = (answer) => async (method, apiPath) => {
    reads.push(`${method} ${apiPath}`);
    return answer;
  };
  assert.equal(await listChangedAt(answering(listCommits()), sha), "2026-11-21T21:52:10Z");
  assert.deepEqual(reads, [`GET /repos/melodic-software/standards/commits?path=${STANDARDS_LIST_PATH}&sha=${sha}&per_page=1`]);
  assert.equal(await listChangedAt(answering([]), sha), "", "no commit touches the list");
  for (const answer of [null, {}, [{ commit: {} }], listCommits("not a time")]) {
    await assert.rejects(listChangedAt(answering(answer), sha), undefined, JSON.stringify(answer));
  }
  for (const bad of [undefined, "", "5".repeat(39), "main"]) {
    await assert.rejects(listChangedAt(answering([]), bad), /full SHA/, String(bad));
  }
});
