import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

import { LIST_FIXTURE, listCommits } from "./trusted-actors.fixtures.mjs";
import {
  listBlob,
  listChangedAt,
  loadTrustedList,
  STANDARDS_LIST_PATH,
} from "./trusted-actors.mjs";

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
