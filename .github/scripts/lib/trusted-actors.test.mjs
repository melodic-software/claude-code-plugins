// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import test from "node:test";

import { tempDir } from "./github-test-helpers.mjs";
import { LIST_FIXTURE, listCommits } from "./trusted-actors.fixtures.mjs";
import {
  listBlob,
  listChangedAt,
  loadTrustedList,
  STANDARDS_LIST_PATH,
  trustedListPath,
} from "./trusted-actors.mjs";

test("the list is read from the standards checkout STANDARDS_DIR names, else the path the workflow gives; with neither it throws", () => {
  assert.equal(STANDARDS_LIST_PATH, "components/trusted-actors/trusted-actors.json");
  assert.equal(
    trustedListPath({ STANDARDS_DIR: "/s" }, "/given"),
    "/s/components/trusted-actors/trusted-actors.json",
  );
  assert.equal(trustedListPath({}, "/given"), "/given");
  for (const [env, given] of [
    [{}, undefined],
    [{ STANDARDS_DIR: "" }, ""],
    [{ BASE_PATH: "/b" }, undefined],
  ]) {
    assert.throws(() => trustedListPath(env, given), /STANDARDS_DIR is unset/, JSON.stringify(env));
  }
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
  "id-string": doc([
    { ...h, id: "7" },
    { ...b, id: "8" },
    { ...d, id: "9" },
  ]),
  "id-float": doc([{ ...h, id: 1.5 }]),
  "id-unsafe": doc([{ ...h, id: 2 ** 60 }]),
  "kind-unknown": doc([{ ...h, kind: "robot" }]),
  "login-number": doc([{ ...h, login: 5 }]),
  "login-case": doc([h, { id: 10, login: "OWNER", kind: "human" }]),
  "bot-as-human": doc([
    { ...b, kind: "human" },
    { ...d, kind: "human" },
  ]),
  "no-bots": doc([h]),
};

const COLUMNS = ["loadTrustedList"];
const U = 2 ** 60;
const RECORDED_ON_MAIN = {
  missing: ["!Error"],
  "not-json": ["!SyntaxError"],
  null: ["!Error"],
  array: ["!Error"],
  "empty-object": ["!Error"],
  "no-actors": ["!Error"],
  "actors-object": ["!Error"],
  "no-version": ["!Error"],
  "version-2": ["!Error"],
  "extra-top-key": ["!Error"],
  empty: [{ ids: [], humans: [], logins: [] }],
  "actor-extra-key": ["!Error"],
  "actor-null": ["!Error"],
  "id-zero": ["!Error"],
  "id-negative": ["!Error"],
  "id-string": ["!Error"],
  "id-float": ["!Error"],
  "id-unsafe": [{ ids: [U], humans: [U], logins: [["owner", U]] }],
  "kind-unknown": ["!Error"],
  "login-number": ["!Error"],
  "login-case": [{ ids: [7, 10], humans: [7, 10], logins: [["owner", 10]] }],
  "bot-as-human": [
    {
      ids: [8, 9],
      humans: [8, 9],
      logins: [
        ["claude[bot]", 8],
        ["dependabot[bot]", 9],
      ],
    },
  ],
  "no-bots": [{ ids: [7], humans: [7], logins: [["owner", 7]] }],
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

function readers(path) {
  return [cell(() => view(loadTrustedList(path)))];
}

test("every reader returns what main returned on each malformed list", () => {
  const dir = tempDir("trusted-actors-fixtures-");
  for (const [name, text] of Object.entries(FIXTURES)) {
    const path = join(dir, `${name}.json`);
    if (text !== null) {
      writeFileSync(path, text);
    }
    const got = readers(path);
    RECORDED_ON_MAIN[name].forEach((want, i) => {
      assert.deepEqual(
        got[i],
        want,
        `${COLUMNS[i]} on the ${name} list returns what main returned ("!Name" is a throw)`,
      );
    });
  }
});

test("on the captured standards list loadTrustedList matches the fixture JSON independently", () => {
  const path = LIST_FIXTURE;
  const raw = JSON.parse(readFileSync(path, "utf8"));
  const expectedIds = raw.actors.map((actor) => actor.id).sort((a, b) => a - b);
  const expectedHumans = raw.actors
    .filter((actor) => actor.kind === "human")
    .map((actor) => actor.id)
    .sort((a, b) => a - b);
  const list = loadTrustedList(path);
  assert.ok(expectedHumans.length > 0, "the fixture names a person");
  assert.deepEqual(
    [...list.ids].sort((a, b) => a - b),
    expectedIds,
  );
  assert.deepEqual(
    [...list.humans].sort((a, b) => a - b),
    expectedHumans,
  );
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
  assert.deepEqual(reads, [
    `GET /repos/melodic-software/standards/commits?path=${STANDARDS_LIST_PATH}&sha=${sha}&per_page=1`,
  ]);
  assert.equal(await listChangedAt(answering([]), sha), "", "no commit touches the list");
  for (const answer of [null, {}, [{ commit: {} }], listCommits("not a time")]) {
    await assert.rejects(listChangedAt(answering(answer), sha), undefined, JSON.stringify(answer));
  }
  for (const bad of [undefined, "", "5".repeat(39), "main"]) {
    await assert.rejects(listChangedAt(answering([]), bad), /full SHA/, String(bad));
  }
});
