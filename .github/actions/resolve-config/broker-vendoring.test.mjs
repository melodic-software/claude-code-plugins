import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { posix } from "node:path";
import { test } from "node:test";

import { loadConfig, resolveGrant } from "./resolve.mjs";

const here = (relative) => new URL(relative, import.meta.url);
const read = (relative) => readFileSync(here(relative), "utf8");
const LISTS = JSON.parse(read("./fixtures/broker-vendored-lists.json"));

function references(name) {
  const text = read(`./${name}`);
  const specifiers = [
    ...text.matchAll(/^\s*(?:import|export)\s[^;]*?from\s+["']([^"']+)["']/gms),
    ...text.matchAll(/^\s*import\s+["']([^"']+)["']/gm),
    ...text.matchAll(/\bimport\(\s*["']([^"']+)["']\s*\)/g),
  ].map((match) => match[1]);
  const reads = [...text.matchAll(/new URL\(\s*["'](\.[^"']+)["']\s*,\s*import\.meta\.url\s*\)/g)].map((match) => match[1]);
  const local = (specifier) => posix.normalize(posix.join(posix.dirname(name), specifier));
  return {
    local: [...specifiers.filter((s) => s.startsWith(".")), ...reads].map(local),
    bare: specifiers.filter((s) => !s.startsWith(".") && !s.startsWith("node:")),
  };
}

function closure() {
  const files = new Set();
  const packages = new Set();
  const visit = (name) => {
    if (files.has(name)) {
      return;
    }
    files.add(name);
    const { local, bare } = references(name);
    for (const specifier of bare) {
      packages.add(specifier.startsWith("@") ? specifier.split("/").slice(0, 2).join("/") : specifier.split("/")[0]);
    }
    for (const file of local) {
      if (file.endsWith(".mjs") || file.endsWith(".js")) {
        visit(file);
      } else {
        files.add(file);
      }
    }
  };
  visit("resolve.mjs");
  return { files: [...files], packages: [...packages] };
}

const ROOT = "../../../";
const STANDARDS = ".github/scripts/lib/fixtures/standards/";
const fileAt = (path) => (path.endsWith(".json") ? JSON.parse(read(`${ROOT}${path}`)) : read(`${ROOT}${path}`));

const brokerFiles = () => ({
  config: read(`${ROOT}${LISTS.binding.config}`),
  ...Object.fromEntries(Object.entries(LISTS.binding.trust_files).map(([key, path]) => [key, fileAt(path)])),
  ...Object.fromEntries(Object.entries(LISTS.binding.standards_lists.files).map(([key, path]) => [key, fileAt(`${STANDARDS}${path}`)])),
});

test("the copied lists name the azure-iac files and the commit they were read from", () => {
  assert.equal(LISTS.repository, "melodic-software/azure-iac");
  assert.match(LISTS.commit, /^[0-9a-f]{40}$/);
  assert.equal(LISTS.tests.path, "src/lanes-token-broker/test/helpers.mjs");
  assert.equal(LISTS.binding.standards_lists.repository, "melodic-software/standards");
  assert.equal(LISTS.loader.path, "src/lanes-token-broker/src/resolve-config-loader.mjs");
  assert.equal(LISTS.loader.entry, "resolve.mjs");
  assert.deepEqual(LISTS.calls.exports, ["loadConfig", "resolveGrant"]);
});

function loaderClosure() {
  const pattern = new RegExp(LISTS.loader.relative_import, "g");
  const seen = new Set();
  const queue = [LISTS.loader.entry];
  while (queue.length > 0) {
    const name = queue.shift();
    if (!seen.has(name)) {
      seen.add(name);
      queue.push(...[...read(`./${name}`).matchAll(pattern)].map((match) => match[1]));
    }
  }
  return [...seen].sort();
}

test("the broker's loader reaches every file resolve.mjs loads, and each is a sibling module", () => {
  const files = closure().files.sort();
  assert.deepEqual(files.filter((file) => !/^[A-Za-z0-9_.-]+\.mjs$/.test(file)), [], "the broker loads only sibling .mjs modules");
  assert.deepEqual(loaderClosure(), files, "resolve-config-loader.mjs's import pattern must reach every module resolve.mjs loads");
});

test("every package resolve.mjs loads is one the broker provides and package.json names", () => {
  const { dependencies = {} } = JSON.parse(read("./package.json"));
  const { packages } = closure();
  assert.deepEqual(packages.filter((name) => !LISTS.loader.packages.includes(name)), [], "the broker's loader links only its own ajv and yaml");
  assert.deepEqual(packages.filter((name) => !Object.hasOwn(dependencies, name)), [], "package.json dependencies must name every package");
});

test("the broker's calls resolve this tree's config from the TRUST_FILES it reads, and nothing more", () => {
  const files = brokerFiles();
  const doc = loadConfig(files, { configPath: LISTS.binding.config });
  assert.deepEqual(resolveGrant(files, { lane: "work-resolve-issue", activity: "apply-issue-patch", configPath: LISTS.binding.config }).effect, "mutate-branch");
  assert.ok(Object.keys(doc.lanes).length > 0);
});

const TREE_FILES = Object.freeze({
  schema: "docs/conventions/pr-pipeline/pr-pipeline.schema.json",
  vocabulary: `${STANDARDS}components/github-actions-conventions/vocabulary.json`,
  codeowners: ".github/CODEOWNERS",
  trustedActors: `${STANDARDS}components/trusted-actors/trusted-actors.json`,
  laneRules: ".github/actions/resolve-config/lane-rules.json",
  effectGrants: ".github/actions/resolve-config/effect-grants.json",
  activityRules: ".github/actions/resolve-config/activity-rules.json",
  patchRules: ".github/actions/resolve-config/patch-rules.json",
  patchRulesSchema: ".github/actions/resolve-config/patch-rules.schema.json",
});

const neededKeys = () => {
  const all = {
    config: read(`${ROOT}${LISTS.binding.config}`),
    ...Object.fromEntries(Object.entries(TREE_FILES).map(([key, path]) => [key, fileAt(path)])),
  };
  loadConfig(all, { configPath: LISTS.binding.config });
  return Object.keys(all).filter((key) => {
    const { [key]: _dropped, ...rest } = all;
    try {
      loadConfig(rest, { configPath: LISTS.binding.config });
      return false;
    } catch {
      return true;
    }
  });
};

function brokerGaps(needed, { trust_files: trustFiles, standards_lists: { files: standardsFiles } }, served) {
  return needed
    .filter((key) => key !== "config")
    .flatMap((key) => {
      const fromTip = Object.hasOwn(trustFiles, key);
      const fromStandards = Object.hasOwn(standardsFiles, key);
      if (fromTip === fromStandards) {
        return [`binding.mjs must read ${key} (${TREE_FILES[key]}) from exactly one of TRUST_FILES and STANDARDS_LISTS, or every broker request fails`];
      }
      const read = fromTip ? trustFiles[key] : `${STANDARDS}${standardsFiles[key]}`;
      if (read !== TREE_FILES[key]) {
        return [`the broker reads ${key} from ${read}, but this tree keeps it at ${TREE_FILES[key]}`];
      }
      return Object.hasOwn(served, key) ? [] : [`azure-iac's test helpers must serve ${key}`];
    });
}

test("every file loadConfig needs is one the broker reads where this tree keeps it, and serves its tests", () => {
  assert.deepEqual(brokerGaps(neededKeys(), LISTS.binding, LISTS.tests.served), []);
});

test("a needed file the broker does not read, reads elsewhere, or does not serve is named by its key", () => {
  const { activityRules: _dropped, ...trustFiles } = LISTS.binding.trust_files;
  assert.deepEqual(brokerGaps(neededKeys(), { ...LISTS.binding, trust_files: trustFiles }, LISTS.tests.served), [
    "binding.mjs must read activityRules (.github/actions/resolve-config/activity-rules.json) from exactly one of TRUST_FILES and STANDARDS_LISTS, or every broker request fails",
  ]);
  const { vocabulary: _vocabulary, ...standardsFiles } = LISTS.binding.standards_lists.files;
  assert.deepEqual(brokerGaps(neededKeys(), { ...LISTS.binding, standards_lists: { files: standardsFiles } }, LISTS.tests.served), [
    `binding.mjs must read vocabulary (${STANDARDS}components/github-actions-conventions/vocabulary.json) from exactly one of TRUST_FILES and STANDARDS_LISTS, or every broker request fails`,
  ]);
  const moved = { ...LISTS.binding.standards_lists.files, vocabulary: "vocabulary.json" };
  assert.deepEqual(brokerGaps(neededKeys(), { ...LISTS.binding, standards_lists: { files: moved } }, LISTS.tests.served), [
    `the broker reads vocabulary from ${STANDARDS}vocabulary.json, but this tree keeps it at ${STANDARDS}components/github-actions-conventions/vocabulary.json`,
  ]);
  const { laneRules: _laneRules, ...served } = LISTS.tests.served;
  assert.deepEqual(brokerGaps(neededKeys(), LISTS.binding, served), ["azure-iac's test helpers must serve laneRules"]);
});

test("the patch rules are read by lane runs only, never by the broker's loadConfig", () => {
  const needed = neededKeys();
  assert.equal(needed.includes("patchRules") || needed.includes("patchRulesSchema"), false);
});

test("every listed file exists", () => {
  for (const file of [LISTS.loader.entry, ...LISTS.loader.dependency_files]) {
    assert.ok(existsSync(here(`./${file}`)), `the loader names ${file}, which does not exist`);
  }
  for (const file of [...Object.values(LISTS.binding.trust_files), ...Object.values(LISTS.binding.standards_lists.files).map((path) => `${STANDARDS}${path}`)]) {
    assert.ok(existsSync(here(`${ROOT}${file}`)), `the lists name ${file}, which does not exist`);
  }
});
