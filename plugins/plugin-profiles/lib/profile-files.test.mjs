import assert from "node:assert/strict";
import { join } from "node:path";
import { test } from "node:test";

import { tempDir, writeTree } from "../tests/temp.mjs";
import { ProfileError, parseProfile, profileText, readCatalog } from "./profile-files.mjs";

const levels = (root) => [
  { level: "shipped", dir: join(root, "shipped") },
  { level: "user", dir: join(root, "user") },
  { level: "repository", dir: join(root, "repo") },
];
const catalogOf = (files) => readCatalog(levels(writeTree(tempDir(), files)));

test("AC3: a user build.yaml with one plugins line and one remove line extends the shipped one", () => {
  const build = catalogOf({
    "shipped/build.yaml": "description: Build.\nplugins: [impl@m, evals@m]\nexclude: [toy@m]\n",
    "user/build.yaml": "plugins: [mine@m]\nremove: [evals@m]\n",
  }).profiles.get("build");
  assert.deepEqual([...build.plugins], ["impl@m", "mine@m"]);
  assert.deepEqual([...build.exclude], ["toy@m"]);
  assert.equal(build.description, "Build.");
});

test("AC3: a repository profile extends the user one, which extends the shipped one", () => {
  const build = catalogOf({
    "shipped/build.yaml": "plugins: [a@m, b@m]\n",
    "user/build.yaml": "plugins: [c@m]\nremove: [a@m]\n",
    "repo/build.yaml": "plugins:\n  - d@m\nremove: [c@m]\nhide_skills: [legacy]\n",
  }).profiles.get("build");
  assert.deepEqual([...build.plugins], ["b@m", "d@m"]);
  assert.deepEqual([...build.hideSkills], ["legacy"]);
});

test("AC3: a remove line drops an inherited optional member as it does a plugins member", () => {
  const catalog = catalogOf({
    "shipped/build.yaml": "plugins: [impl@m]\noptional: [fmt@m, lint@m]\n",
    "user/build.yaml": "remove: [fmt@m, impl@m]\n",
    "shipped/always-on.yaml": "plugins: [guard@m]\noptional: [spell@m]\n",
    "user/always-on.yaml": "remove: [spell@m]\n",
  });
  const build = catalog.profiles.get("build");
  assert.deepEqual([...build.plugins], []);
  assert.deepEqual([...build.optional], ["lint@m"]);
  assert.deepEqual([...catalog.alwaysOn.optional], []);
});

test("AC24: always-on members add up across levels and a remove line takes one out", () => {
  const catalog = catalogOf({
    "shipped/always-on.yaml": "plugins: [guard@m, flow@m]\noptional: [fmt@m]\n",
    "user/always-on.yaml": "plugins: [mine@m]\nremove: [flow@m]\n",
    "shipped/build.yaml": "plugins: [impl@m]\n",
  });
  assert.deepEqual([...catalog.alwaysOn.plugins], ["guard@m", "mine@m"]);
  assert.deepEqual([...catalog.alwaysOn.optional], ["fmt@m"]);
  assert.deepEqual([...catalog.profiles.keys()], ["build"]);
});

test("a profile only a user file defines is a profile of its own", () => {
  assert.deepEqual(
    [...catalogOf({ "user/notes.yaml": "plugins: [writing@m]\n" }).profiles.get("notes").plugins],
    ["writing@m"],
  );
});

test("#17038: always_on false holds at the level that sets it and above, and a repository file setting it is ignored and listed", () => {
  const root = writeTree(tempDir(), {
    "shipped/native.yaml": "always_on: false\nplugins: [switch@m]\n",
    "user/native.yaml": "plugins: [mine@m]\n",
    "repo/notes.yaml": "always_on: false\nplugins: [writing@m]\n",
  });
  const catalog = readCatalog(levels(root));
  assert.equal(catalog.profiles.get("native").keepsAlwaysOn, false);
  assert.equal(catalog.profiles.get("notes").keepsAlwaysOn, true);
  assert.deepEqual(catalog.profiles.get("notes").ignored, [
    { file: join(root, "repo", "notes.yaml"), key: "always_on", value: false },
  ]);
  assert.equal(catalog.alwaysOn.keepsAlwaysOn, true);
});

test("#17038: profileText writes always_on and parseProfile reads it back", () => {
  const def = parseProfile(
    "description: Bare.\nalways_on: false\nplugins: [switch@m]\n",
    "native.yaml",
  );
  assert.equal(def.alwaysOn, false);
  assert.deepEqual(parseProfile(profileText(def), "native.yaml"), def);
});

for (const [why, text] of [
  ["an always_on that is not true or false", "always_on: off\n"],
  ["a bare plugin name", "plugins: [impl]\n"],
  ["an unknown key", "plugin: [impl@m]\n"],
  ["a list that is not a list", "plugins: impl@m\n"],
  ["text that is not the YAML subset", "plugins: {a: b}\n"],
]) {
  test(`a profile file with ${why} is refused, naming the file`, () => {
    assert.throws(
      () => catalogOf({ "shipped/build.yaml": text }),
      (error) => error instanceof ProfileError && error.message.includes("build.yaml"),
    );
  });
}
