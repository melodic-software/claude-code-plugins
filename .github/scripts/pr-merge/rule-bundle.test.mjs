// test-scope: .github/scripts/pr-merge/rule-bundle.json .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/merge-holds/*.mjs .github/scripts/pr-merge/hold-path-classes.json scripts/plugin-bundles.d/*.txt plugins/source-control/lib/hold-path-classes.json scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/package.json package.json
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { isBuiltin } from "node:module";
import { join, posix } from "node:path";
import { test } from "node:test";
import { pathToFileURL } from "node:url";

import {
  isCallExpression,
  isExportDeclaration,
  isImportDeclaration,
  isNewExpression,
  isStringLiteralLikeNode,
} from "typescript/ast/is";
import { API } from "typescript/sync";

import { REPO_ROOT, repoPath } from "../lib/github-repo-root.mjs";
import { tempDir } from "../lib/github-test-helpers.mjs";
import { CARRY_REFUSES, HOLD_PATH_CLASSES, matchesHoldPath } from "./merge-holds.mjs";
import {
  copyRuleBundle,
  RULE_BUNDLE_DIR,
  RULE_BUNDLE_FILES,
  RULE_BUNDLE_MANIFEST,
} from "./rule-bundle.fixture.mjs";

const importScript = (file) => import(pathToFileURL(repoPath("scripts/plugin-bundles", file)).href);
const { expandBundleManifestWithParts, parseBundleManifest } =
  await importScript("bundle-manifest.ts");
const { listAllBundleManifestFiles } = await importScript("manifest-files.ts");

const ENTRYPOINT = "merge-holds.mjs";
const PLUGIN_LIB = "plugins/source-control/lib";
const CROSS_PLUGIN_MANIFEST = "scripts/plugin-bundles.d/cross-plugin.txt";
const SCRIPT_FILE = /\.[cm]?js$/;
const RELATIVE_SPECIFIER = /^\.{1,2}\//;
const MODULE_URL = "import.meta.url";
const LOAD_CALLS = new Set([
  "import",
  "import.defer",
  "import.source",
  "import.meta.resolve",
  "require",
  "require.resolve",
]);

const readRule = (file) => readFileSync(repoPath(`${RULE_BUNDLE_DIR}/${file}`), "utf8");

function loadArgument(node, source) {
  if (isImportDeclaration(node) || isExportDeclaration(node)) return node.moduleSpecifier;
  if (isCallExpression(node)) {
    return LOAD_CALLS.has(node.expression.getText(source)) ? node.arguments[0] : undefined;
  }
  const readsModuleUrl =
    isNewExpression(node) &&
    node.expression.getText(source) === "URL" &&
    node.arguments?.[1]?.getText(source) === MODULE_URL;
  return readsModuleUrl ? node.arguments[0] : undefined;
}

function specifiersIn(source, declared) {
  const specifiers = [];
  const visit = (node) => {
    const argument = loadArgument(node, source);
    if (argument !== undefined) {
      const targets = isStringLiteralLikeNode(argument)
        ? [argument.text]
        : declared[argument.getText(source)];
      assert.ok(
        targets,
        `${source.fileName} loads ${argument.getText(source)}, which only runs can resolve: load a literal path or declare its targets`,
      );
      specifiers.push(...targets);
    }
    node.forEachChild(visit);
  };
  visit(source);
  return specifiers;
}

function loadedBy(entrypoint, read, declared = {}) {
  const parser = new API();
  try {
    const loaded = new Set([entrypoint]);
    for (const file of loaded) {
      if (!SCRIPT_FILE.test(file)) continue;
      const { sourceFile } = parser.createSourceFile(`/${file}`, read(file));
      for (const specifier of specifiersIn(sourceFile, declared[file] ?? {})) {
        if (isBuiltin(specifier)) continue;
        assert.match(specifier, RELATIVE_SPECIFIER, `${file} loads a package a copy cannot reach`);
        loaded.add(posix.join(posix.dirname(file), specifier));
      }
    }
    return [...loaded];
  } finally {
    parser.close();
  }
}

const omitted = (loaded, held) => loaded.filter((file) => !held(file));

const pluginPair = (file) => `${RULE_BUNDLE_DIR}/${file} ${PLUGIN_LIB}/${file}`;

function notMapped(files, manifests) {
  const entries = Object.entries(manifests).flatMap(
    ([path, text]) => parseBundleManifest(text, path).entries,
  );
  const { canonicalByDestination } = expandBundleManifestWithParts(entries, []);
  return files.filter(
    (file) => canonicalByDestination.get(`${PLUGIN_LIB}/${file}`) !== `${RULE_BUNDLE_DIR}/${file}`,
  );
}

const readManifests = (paths) =>
  Object.fromEntries(paths.map((path) => [path, readFileSync(repoPath(path), "utf8")]));

const LOADED = loadedBy(ENTRYPOINT, readRule);
const LOADED_SCRIPTS = LOADED.filter((file) => SCRIPT_FILE.test(file));

test("the load scan follows every relative module, however deep and however it is loaded", () => {
  const files = {
    "a.mjs": 'export { b } from "./rules/b.mjs";\nimport "node:fs";\n',
    "rules/b.mjs": 'import {\n  c,\n} from "./c.mjs";\nnew URL("../data.json", import.meta.url);\n',
    "rules/c.mjs": 'import "./d.mjs";\nawait import("../e.mjs");\n',
    "rules/d.mjs": "",
    "e.mjs": 'import { b } from "./rules/b.mjs";\n',
  };
  const loaded = loadedBy("a.mjs", (file) => files[file]);
  assert.deepEqual(loaded, [
    "a.mjs",
    "rules/b.mjs",
    "rules/c.mjs",
    "data.json",
    "rules/d.mjs",
    "e.mjs",
  ]);
  assert.deepEqual(
    omitted(loaded, (file) => file !== "rules/d.mjs"),
    ["rules/d.mjs"],
  );
});

for (const [name, source, target] of [
  ["a template-literal import", "await import(`./b.mjs`);", "b.mjs"],
  ["an import behind a comment", 'await import(/* lazy */ "./b.mjs");', "b.mjs"],
  ["a deferred import", "const later = () => import('./b.mjs');", "b.mjs"],
  ["a namespace re-export", 'export * as b from/* all */"./b.mjs";', "b.mjs"],
  ["a string-named re-export", 'export { "b c" as d } from\n// next\n"./b.mjs";', "b.mjs"],
  ["an escaped specifier", 'import "./\\u0062.mjs";', "b.mjs"],
  ["an attributed import", 'import b from "./b.json" with { type: "json" };', "b.json"],
  ["a template-literal file URL", "new URL(`./b.json`, import.meta.url);", "b.json"],
  ["a phased import", 'import.defer("./b.mjs");', "b.mjs"],
  ["a resolved path", 'import.meta.resolve("./b.mjs");', "b.mjs"],
]) {
  test(`the load scan finds ${name}`, () => {
    const files = { "a.mjs": source, "b.mjs": "" };
    assert.deepEqual(
      loadedBy("a.mjs", (file) => files[file]),
      ["a.mjs", target],
    );
  });
}

test("the load scan follows .js and .cjs files", () => {
  const files = {
    "a.mjs": 'import "./b.js";',
    "b.js": 'import "./c.cjs";',
    "c.cjs": 'require("./d.cjs");\nrequire("node:fs");\n',
    "d.cjs": "",
  };
  assert.deepEqual(
    loadedBy("a.mjs", (file) => files[file]),
    ["a.mjs", "b.js", "c.cjs", "d.cjs"],
  );
});

test("the load scan ignores imports inside comments and strings", () => {
  const source = `// import "./b.mjs";
/** @type {import("./c.mjs").C} */
const text = 'import "./d.mjs"';
`;
  assert.deepEqual(
    loadedBy("a.mjs", () => source),
    ["a.mjs"],
  );
});

for (const [name, expression] of [
  ["a variable", "name"],
  ["a template with a substitution", `\`./\${name}.mjs\``],
  ["a concatenation", '"./" + name'],
]) {
  test(`the load scan rejects an import of ${name} unless its targets are declared`, () => {
    const files = { "a.mjs": `await import(${expression});`, "b.mjs": "" };
    const read = (file) => files[file];
    assert.throws(() => loadedBy("a.mjs", read), /declare its targets/);
    assert.deepEqual(loadedBy("a.mjs", read, { "a.mjs": { [expression]: ["./b.mjs"] } }), [
      "a.mjs",
      "b.mjs",
    ]);
  });
}

test("the load scan rejects a package import", () => {
  assert.throws(
    () => loadedBy("a.mjs", () => 'const yaml = () => import("yaml");'),
    /a copy cannot reach/,
  );
});

test("the rule-bundle manifest lists exactly what merge-holds.mjs loads", () => {
  assert.deepEqual(
    omitted(LOADED, (file) => RULE_BUNDLE_FILES.includes(file)),
    [],
    `add each file to ${RULE_BUNDLE_MANIFEST}: a base-commit copy without it cannot run`,
  );
  assert.deepEqual(
    omitted(RULE_BUNDLE_FILES, (file) => LOADED.includes(file)),
    [],
    `drop each file from ${RULE_BUNDLE_MANIFEST}: merge-holds.mjs does not load it`,
  );
});

const ENTRYPOINT_PAIR = pluginPair(ENTRYPOINT);
const CONFLICTING_PAIR = `${RULE_BUNDLE_DIR}/rotation.mjs ${PLUGIN_LIB}/${ENTRYPOINT}`;

test("the plugin map check wants each script mapped to its own plugin copy", () => {
  const elsewhere = `${RULE_BUNDLE_DIR}/${ENTRYPOINT} plugins/review/lib/${ENTRYPOINT}`;
  const missing = (manifest) => notMapped([ENTRYPOINT], { [CROSS_PLUGIN_MANIFEST]: manifest });
  assert.deepEqual(missing(`# rules\n${ENTRYPOINT_PAIR} # entrypoint\n`), []);
  for (const manifest of ["", `# ${ENTRYPOINT_PAIR}\n`, `${elsewhere}\n`]) {
    assert.deepEqual(missing(manifest), [ENTRYPOINT], manifest);
  }
});

for (const [name, manifests] of [
  ["repeats a pair", { [CROSS_PLUGIN_MANIFEST]: `${ENTRYPOINT_PAIR}\n${ENTRYPOINT_PAIR}\n` }],
  [
    "maps a second source onto a rule script",
    { [CROSS_PLUGIN_MANIFEST]: `${ENTRYPOINT_PAIR}\n${CONFLICTING_PAIR}\n` },
  ],
  [
    "shares a rule script's destination with another manifest",
    {
      [CROSS_PLUGIN_MANIFEST]: ENTRYPOINT_PAIR,
      "scripts/plugin-bundles.d/a.txt": CONFLICTING_PAIR,
    },
  ],
]) {
  test(`the plugin map check rejects a manifest that ${name}`, () => {
    assert.throws(() => notMapped([ENTRYPOINT], manifests), /duplicate destination/);
  });
}

test("cross-plugin.txt maps every script merge-holds.mjs loads into source-control", () => {
  assert.deepEqual(
    notMapped(LOADED_SCRIPTS, readManifests([CROSS_PLUGIN_MANIFEST])),
    [],
    `map each file into ${PLUGIN_LIB} in ${CROSS_PLUGIN_MANIFEST}`,
  );
});

test("the bundle manifests together map one source onto each source-control rule script", () => {
  const paths = listAllBundleManifestFiles(REPO_ROOT);
  assert.ok(paths.includes(CROSS_PLUGIN_MANIFEST));
  assert.deepEqual(notMapped(LOADED_SCRIPTS, readManifests(paths)), []);
});

test("source-control ships the data files merge-holds.mjs loads", () => {
  const data = LOADED.filter((file) => !SCRIPT_FILE.test(file));
  assert.deepEqual(
    omitted(data, (file) => existsSync(repoPath(`${PLUGIN_LIB}/${file}`))),
    [],
  );
});

test("every rule file, its manifest and its plugin copy is as strictly held as merge-holds.mjs", () => {
  const classesOf = (path) =>
    HOLD_PATH_CLASSES.filter(([glob]) => matchesHoldPath(path, glob)).map(([, kind]) => kind);
  const entrypointClasses = classesOf(`${RULE_BUNDLE_DIR}/${ENTRYPOINT}`);
  assert.deepEqual(entrypointClasses, ["trust"]);
  for (const path of [
    RULE_BUNDLE_MANIFEST,
    ...RULE_BUNDLE_FILES.flatMap((file) => [`${RULE_BUNDLE_DIR}/${file}`, `${PLUGIN_LIB}/${file}`]),
  ]) {
    assert.deepEqual(classesOf(path), entrypointClasses, path);
    assert.ok(
      CARRY_REFUSES.some((glob) => matchesHoldPath(path, glob)),
      `an approval must not carry over a change to ${path}`,
    );
  }
});

test("a copy of the listed files alone exports what the repository's module does", async () => {
  const dir = tempDir("rule-bundle-");
  copyRuleBundle(dir);
  const copied = await import(join(dir, ENTRYPOINT));
  const live = await import("./merge-holds.mjs");
  assert.deepEqual(Object.keys(copied), Object.keys(live));
});
