// test-scope: plugins/user-interface/tests/fixtures/*
import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import { parse } from "../scripts/lib/yaml-subset.mjs";
process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const TESTS = dirname(fileURLToPath(import.meta.url));
const PLUGIN = join(TESTS, "..");
const DETECT = join(PLUGIN, "scripts/detect.mjs");
const FIX = join(TESTS, "fixtures");
const MCP = join(FIX, "mcp-list.txt");
const SHIPPED = parse(readFileSync(join(PLUGIN, "reference/defaults.yaml"), "utf8"));

const scratch = mkdtempSync(join(tmpdir(), "ui-detect-"));
after(() => rmSync(scratch, { recursive: true, force: true }));
const HOME = join(scratch, "home");
mkdirSync(join(HOME, ".claude/skills/vercel-react-view-transitions"), { recursive: true });
const posixFileSymlinks = { skip: process.platform === "win32" && "file symlinks need a privilege on Windows" };
const posixSh = { skip: process.platform === "win32" && "the fake CLI is a sh script" };

function gitInit(dir) {
  const r = spawnSync("git", ["init", "-q", dir], { encoding: "utf8" });
  assert.equal(r.status, 0, r.stderr);
}

function detect(args, env, cwd) {
  const r = spawnSync(process.execPath, [DETECT, ...args], { encoding: "utf8", env, cwd });
  assert.equal(r.status, 0, r.stderr);
  return JSON.parse(r.stdout);
}
const record = (id, fields) => ({ id, scope: "user", enabled: true, projectEnabled: false, ...fields });
const self = (id = "user-interface@fixture-market", installPath = PLUGIN) => record(id, { installPath });
let lists = 0;
function pluginList(records) {
  const file = join(scratch, `plugin-list-${++lists}.json`);
  writeFileSync(file, JSON.stringify(records));
  return file;
}
const detectWith = (records) => detect(["--project", join(FIX, "no-ds"), "--home", HOME, "--plugin-list-json", pluginList(records), "--mcp-list", MCP]);
const PLUGINS = pluginList([...JSON.parse(readFileSync(join(FIX, "plugin-list.json"), "utf8")), self()]);
const seams = ["--home", HOME, "--plugin-list-json", PLUGINS, "--mcp-list", MCP];
const scratchProject = (name, files) => {
  const dir = join(scratch, name);
  for (const [path, text] of Object.entries(files)) {
    mkdirSync(dirname(join(dir, path)), { recursive: true });
    writeFileSync(join(dir, path), text);
  }
  return dir;
};

describe("project signals", () => {
  test("a project with a design system reports each signal", () => {
    const { project } = detect(["--project", join(FIX, "with-ds"), ...seams]);
    assert.deepEqual(project.tokens, ["design-tokens.json"]);
    assert.deepEqual(project.packages, ["@mui/material", "@storybook/react", "chalk"]);
    assert.equal(project.components_json, true);
    assert.equal(project.storybook, true);
    assert.deepEqual(project.docs, ["DESIGN.md"]);
    assert.deepEqual(project.mcp_servers, ["shadcn"]);
  });

  test("a project without one reports nothing", () => {
    const { project } = detect(["--project", join(FIX, "no-ds"), ...seams]);
    assert.deepEqual(project, {
      tokens: [],
      packages: [],
      components_json: false,
      storybook: false,
      docs: [],
      mcp_servers: [],
      browserslist: { query: null, source: null },
      lint: { stylelint: false, eslint_css: false, config_paths: [] },
      style_files: [],
      stack: [],
      design_doc_tokens: [],
    });
  });
});

describe("what a caller asks for", () => {
  const args = ["--project", join(FIX, "no-ds"), "--home", HOME, "--config"];

  test("--signals-only reads no plugin or MCP list, and --concern prints one row or the ids there are", () => {
    const only = [...args, "--signals-only", "--plugin-list-json", join(scratch, "absent.json")];
    assert.deepEqual(Object.keys(detect(only)), ["project", "config"]);
    assert.equal(detect([...only, "--concern", "motion"]).concern.id, "motion");
    const miss = detect([...only, "--concern", "nope"]);
    assert.ok(miss.concern === null && miss.concern_ids.includes("motion"));
  });
  test("--choices replaces the rows with one filtered list per concern", () => {
    const out = detect([...args, "--plugin-list-json", PLUGINS, "--mcp-list", MCP, "--choices"]);
    assert.ok(!("routes" in out) && !("reachable" in out));
    assert.deepEqual(out.choices["animation-audit"].use.map((r) => r.id), ["/user-interface:audit"]);
    const off = detect([...args, "--plugin-list-json", PLUGINS, "--mcp-list", MCP, "--choices", "--account-tools", "false"]);
    assert.ok(off.choices["design-systems"].dropped["account-bound tools are turned off"].includes("figma@claude-plugins-official"));
    const unread = detect([...args, "--choices"], { ...process.env, PATH: join(scratch, "no-claude") });
    assert.ok(unread.installed === null && unread.choices["animation-audit"].use.every((r) => r.check));
  });
});

describe("stack signal", () => {
  const stackOf = (name, pkg) => detect(["--project", scratchProject(name, { "package.json": JSON.stringify(pkg) }), ...seams]).project;

  test("an expo dependency of any kind names the expo stack and is no design signal", () => {
    for (const kind of ["dependencies", "devDependencies", "peerDependencies"]) {
      const project = stackOf(`expo-${kind}`, { [kind]: { expo: "~57.0.0", "react-native": "0.86.0" } });
      assert.deepEqual(project.stack, ["expo"], kind);
      assert.deepEqual(project.packages, [], kind);
    }
  });

  test("a package whose name merely starts with expo names no stack", () => {
    assert.deepEqual(stackOf("expo-like", { dependencies: { "expo-server-sdk": "3.0.0", "react-native": "0.86.0" } }).stack, []);
  });

  test("every stack a routing row may name is one detect can report", () => {
    const ids = JSON.parse(readFileSync(join(PLUGIN, "reference/routing.schema.json"), "utf8")).properties.rows.items.properties.stack.enum;
    assert.ok(ids.length > 0);
    for (const id of ids) assert.deepEqual(stackOf(`stack-${id}`, { dependencies: { [id]: "1.0.0" } }).stack, [id]);
  });
});

// Documents follow the two forms in https://github.com/google-labs-code/design.md/blob/main/docs/spec.md#design-tokens
describe("design document tokens", () => {
  const FRONT = '---\nversion: alpha\nname: Daylight Prestige\ncolors:\n  primary: "#1A1C1E"\n---\n\n# Daylight Prestige\n';
  const COLORS = '```yaml\ncolors:\n  primary: "#1A1C1E"\n```\n';
  const TYPOGRAPHY = "```yaml\ntypography:\n  h1:\n    fontFamily: Public Sans\n    fontSize: 48px\n```\n";
  let docs = 0;
  const tokensOf = (text, path = "DESIGN.md") => detect(["--project", scratchProject(`design-doc-${++docs}`, { [path]: text }), ...seams]).project.design_doc_tokens;

  test("front matter holding tokens is reported with its keys", () => {
    assert.deepEqual(tokensOf(FRONT), [{ path: "DESIGN.md", keys: ["version", "name", "colors"], errors: [] }]);
    assert.deepEqual(tokensOf(FRONT.replaceAll("\n", "\r\n"), "docs/design.md"), [{ path: "docs/design.md", keys: ["version", "name", "colors"], errors: [] }]);
  });

  test("fenced yaml blocks are read as one tree with the front matter", () => {
    const text = `---\nversion: alpha\nname: Daylight Prestige\n---\n\n## Colors\n\n${COLORS}\n## Typography\n\n${TYPOGRAPHY}`;
    assert.deepEqual(tokensOf(text), [{ path: "DESIGN.md", keys: ["version", "name", "colors", "typography"], errors: [] }]);
  });

  test("a block with any key outside the spec's schema is not token yaml", () => {
    assert.deepEqual(tokensOf("## Deploy\n\n```yaml\nname: deploy\non: push\ncolors:\n  primary: red\n```\n"), []);
    assert.deepEqual(tokensOf(`${COLORS}\n\`\`\`yaml\nservices:\n  web: {}\n\`\`\`\n`), [{ path: "DESIGN.md", keys: ["colors"], errors: [] }]);
  });

  test("a document with only a name and a description holds no tokens", () => {
    assert.deepEqual(tokensOf("---\nname: Acme\ndescription: House style.\n---\n\n# Acme\n"), []);
    assert.deepEqual(tokensOf("# Design system\n\nBrand blue on white.\n"), []);
  });

  test("a top-level key defined twice is an error, within a block or across blocks", () => {
    const twice = [{ path: "DESIGN.md", keys: ["colors"], errors: ["duplicate top-level key colors"] }];
    assert.deepEqual(tokensOf(`${COLORS}\n${COLORS}`), twice);
    assert.deepEqual(tokensOf("```yaml\ncolors:\n  primary: red\ncolors:\n  accent: blue\n```\n"), twice);
  });

  test("a yaml example inside a longer fence, or in another language's fence, is not token yaml", () => {
    assert.deepEqual(tokensOf(`\`\`\`\`markdown\n${COLORS}\`\`\`\`\n`), []);
    assert.deepEqual(tokensOf(COLORS.replace("yaml", "text")), []);
  });

  test("only DESIGN.md is read for tokens", () => {
    assert.deepEqual(tokensOf(FRONT, "styleguide.md"), []);
  });

  test("a DESIGN.md that links outside the project is not read", posixFileSymlinks, () => {
    const outside = join(scratch, "outside-design.md");
    writeFileSync(outside, FRONT);
    const dir = scratchProject("linked-design-doc", { "package.json": "{}" });
    symlinkSync(outside, join(dir, "DESIGN.md"));
    assert.deepEqual(detect(["--project", dir, ...seams]).project.design_doc_tokens, []);
  });
});

describe("css signals", () => {
  test("browserslist in package.json is the query, its entries joined", () => {
    const { project } = detect(["--project", join(FIX, "css-project"), ...seams]);
    assert.deepEqual(project.browserslist, { query: "> 0.5%, last 2 versions", source: "package.json" });
  });

  test("a .browserslistrc supplies the query without its comments", () => {
    const { project } = detect(["--project", join(FIX, "browserslistrc-project"), ...seams]);
    assert.deepEqual(project.browserslist, { query: "defaults, not IE 11", source: ".browserslistrc" });
  });

  test("a package.json browserslist keyed by environment reads production", () => {
    const dir = scratchProject("env-browserslist", {
      "package.json": JSON.stringify({ browserslist: { production: [">0.2%", "not dead"], development: ["last 1 chrome version"] } }),
    });
    assert.deepEqual(detect(["--project", dir, ...seams]).project.browserslist, { query: ">0.2%, not dead", source: "package.json" });
  });

  test("stylelint and @eslint/css are reported with their config files", () => {
    const { project } = detect(["--project", join(FIX, "css-project"), ...seams]);
    assert.equal(project.lint.stylelint, true);
    assert.equal(project.lint.eslint_css, true);
    assert.deepEqual([...project.lint.config_paths].sort(), [".stylelintrc.json", "eslint.config.mjs"]);
  });

  test("an uppercase .CSS suffix counts, and a component with no style block does not", () => {
    const { project } = detect(["--project", join(FIX, "css-project"), ...seams]);
    assert.deepEqual([...project.style_files].sort(), ["css", "scss", "vue"]);
  });

  test("a svelte style block in any case counts, and a css-in-js package adds css-in-js", () => {
    const { project } = detect(["--project", join(FIX, "browserslistrc-project"), ...seams]);
    assert.deepEqual([...project.style_files].sort(), ["css-in-js", "svelte"]);
  });

  test("styles under node_modules are not the project's", () => {
    const dir = scratchProject("vendored-only", { "package.json": "{}", "node_modules/pkg/a.css": "a {}" });
    assert.deepEqual(detect(["--project", dir, ...seams]).project.style_files, []);
  });

  test("a .browserslistrc that links outside the project is not read", posixFileSymlinks, () => {
    const secret = join(scratch, "outside-secret.txt");
    writeFileSync(secret, "TOKEN=leaked\n");
    const dir = scratchProject("linked-browserslistrc", { "package.json": "{}", "shared/browsers": "defaults\n" });
    symlinkSync(secret, join(dir, ".browserslistrc"));
    symlinkSync(join(dir, "shared/browsers"), join(dir, "browserslist"));
    assert.deepEqual(detect(["--project", dir, ...seams]).project.browserslist, { query: "defaults", source: "browserslist" });
  });

  test("an oversized .browserslistrc is not read", () => {
    const dir = scratchProject("huge-browserslistrc", { "package.json": "{}", ".browserslistrc": `defaults\n${"#".repeat(70_000)}\n` });
    assert.deepEqual(detect(["--project", dir, ...seams]).project.browserslist, { query: null, source: null });
  });
});

describe("--config", () => {
  const PROJECT = join(FIX, "config-project");
  const USER_HOME = join(FIX, "config-user-home");
  const META = "components\"; touch pwned; $(touch pwned2) `touch pwned3` | cat '";
  const userConfig = join(scratch, "user-config.json");
  writeFileSync(userConfig, JSON.stringify({ css_browser_target: "last 2 versions", css_important: "allow", css_layer: META, routing: "deny-all" }));
  const run = mkdtempSync(join(scratch, "cwd-"));
  const base = ["--project", PROJECT, "--home", USER_HOME, "--plugin-list-json", PLUGINS, "--mcp-list", MCP, "--config"];
  const out = detect([...base, "--user-config", userConfig], undefined, run);
  const { config } = out;
  const layer = (name) => config.layers.find((l) => l.name === name);

  test("is absent unless asked for", () => {
    assert.ok(!("config" in detect(["--project", PROJECT, ...seams])));
  });

  const OVERRIDES = {
    css: { browser_target: "last 2 versions", rules: { disable: ["hover", "motion"] }, important: "utilities-only", layer: META, token_fallback: "literal" },
    animation: { duration_ms: { large: 400 } },
    routing: { version: 1, deny: ["superdesign"] },
  };
  const OVERRIDE_PROVENANCE = {
    version: "team",
    "css.browser_target": "userConfig",
    "css.rules.disable": ["defaults", "team", "local"],
    "css.important": "team",
    "css.layer": "userConfig",
    "css.token_fallback": "local",
    "animation.duration_ms.large": "team",
    routing: "team",
  };
  const isMap = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
  const merge = (base, over) => Object.fromEntries([...new Set([...Object.keys(base), ...Object.keys(over)])].map((k) => [k, isMap(base[k]) && isMap(over[k]) ? merge(base[k], over[k]) : k in over ? over[k] : base[k]]));
  const leaves = (obj, prefix = "") => Object.entries(obj).flatMap(([k, v]) => (isMap(v) ? leaves(v, `${prefix}${k}.`) : [`${prefix}${k}`]));

  test("each key resolves from the highest layer that sets it validly", () => {
    assert.deepEqual(config.values, merge(SHIPPED, OVERRIDES));
  });

  test("provenance names the layer of every key across all four layers; the user-home file is not read", () => {
    assert.deepEqual(config.layers.map((l) => l.name), ["defaults", "userConfig", "team", "local"]);
    const fromDefaults = Object.fromEntries(leaves(SHIPPED).map((k) => [k, k.endsWith(".disable") ? ["defaults"] : "defaults"]));
    assert.deepEqual(config.provenance, { ...fromDefaults, ...OVERRIDE_PROVENANCE });
  });

  test("the convention home comes from the project's pointer line", () => {
    assert.equal(config.home, "conventions");
    assert.equal(layer("team").path, join(PROJECT, "conventions/user-interface.yaml"));
    assert.deepEqual(config.prose, [join(PROJECT, "conventions/user-interface.md")]);
  });

  test("routing is rejected in userConfig; the personal layer may set only routing.deny", () => {
    assert.ok(layer("userConfig").errors.some((e) => /"routing": accepted only in the team layer/.test(e)), JSON.stringify(layer("userConfig").errors));
    assert.ok(!layer("local").errors.some((e) => /routing/.test(e)), JSON.stringify(layer("local").errors));
    assert.deepEqual(layer("team").errors, []);
    assert.deepEqual(config.personal_deny, ["figma"]);
    const local = join(PROJECT, "conventions/user-interface.local.yaml");
    assert.ok(out.skipped.some((s) => s.by === "deny" && s.name === "figma" && s.source === local), JSON.stringify(out.skipped));
    assert.ok(out.skipped.some((s) => s.by === "deny" && s.name === "superdesign" && s.source === layer("team").path), "the team deny still applies");
  });

  test("an invalid value is reported and the lower layer keeps the key", () => {
    assert.ok(layer("local").errors.some((e) => /"css\.important".*"sometimes" is not one of/.test(e)), JSON.stringify(layer("local").errors));
    assert.equal(config.values.css.important, "utilities-only");
  });

  test("a userConfig value with shell metacharacters stays data", () => {
    assert.equal(config.values.css.layer, META);
    for (const dir of [run, PROJECT, TESTS, PLUGIN]) {
      for (const name of ["pwned", "pwned2", "pwned3"]) assert.ok(!existsSync(join(dir, name)), `${name} created in ${dir}`);
    }
  });

  test("--team replaces the team file and keeps the other layers", () => {
    const team = join(scratch, "team-seam.yaml");
    writeFileSync(team, "version: 1\ncss:\n  important: allow\n  rules:\n    disable:\n      - color\n");
    const { config: seamed } = detect([...base, "--team", team]);
    assert.equal(seamed.values.css.important, "allow");
    assert.equal(seamed.provenance["css.important"], "team");
    assert.deepEqual(seamed.values.css.rules.disable, ["color", "motion"]);
    assert.equal(seamed.values.routing, undefined);
    assert.equal(seamed.layers.find((l) => l.name === "team").path, team);
    assert.equal(seamed.values.css.token_fallback, "literal", "the local layer is still read");
  });

  test("a team routing row that breaks routing.schema.json is dropped with an error; a valid one is kept", () => {
    const team = join(scratch, "team-rows.yaml");
    writeFileSync(
      team,
      "routing:\n  version: 1\n  rows:\n    - concern: visual-direction\n      id: /pixel-art:ui\n      rank: 2\n" +
        "    - concern: Not A Concern\n      id: /pixel-art:ui\n      rank: 0\n",
    );
    const { config: c } = detect([...base, "--team", team]);
    assert.deepEqual(c.values.routing.rows, [{ concern: "visual-direction", id: "/pixel-art:ui", rank: 2 }]);
    const errors = c.layers.find((l) => l.name === "team").errors.join("\n");
    assert.match(errors, /routing\.rows\[1\]\.concern: must match/);
    assert.match(errors, /routing\.rows\[1\]\.rank: must be an integer >= 1/);
    assert.doesNotMatch(errors, /rows\[0\]/);
  });

  test("an unknown key in a team row drops only that key, and the rest of routing stays", () => {
    const team = join(scratch, "team-unknown-key.yaml");
    writeFileSync(
      team,
      "routing:\n  version: 1\n  rows:\n    - concern: visual-direction\n      id: /pixel-art:ui\n      rank: 2\n      foo: bar\n" +
        "  deny:\n    - figma\n",
    );
    const { config: c } = detect([...base, "--team", team]);
    assert.deepEqual(c.values.routing, { version: 1, rows: [{ concern: "visual-direction", id: "/pixel-art:ui", rank: 2 }], deny: ["figma"] });
    const errors = c.layers.find((l) => l.name === "team").errors.join("\n");
    assert.match(errors, /routing\.rows\[0\]: unknown key foo, dropped/);
  });

  test("a bad disable or deny entry drops only that entry", () => {
    const team = join(scratch, "team-bad-entries.yaml");
    writeFileSync(
      team,
      "routing:\n  version: 1\n  disable:\n    - concern: Not A Concern\n    - concern: visual-direction\n      id: /pixel-art:ui\n" +
        "  deny:\n    - 5\n    - figma\n",
    );
    const { config: c } = detect([...base, "--team", team]);
    assert.deepEqual(c.values.routing, { version: 1, disable: [{ concern: "visual-direction", id: "/pixel-art:ui" }], deny: ["figma"] });
    const errors = c.layers.find((l) => l.name === "team").errors.join("\n");
    assert.match(errors, /routing\.disable\[0\]\.concern: must match/);
    assert.match(errors, /routing\.disable\[0\]: missing id/);
    assert.match(errors, /routing\.deny\[0\]: must be a string/);
  });

  test("a team row or disable entry naming a concern no bundled row has is kept with a warning", () => {
    const team = join(scratch, "team-stale-concern.yaml");
    writeFileSync(
      team,
      "routing:\n  version: 1\n  disable:\n    - concern: Not A Concern\n      id: /pixel-art:ui\n" +
        "    - concern: retired-concern\n      id: /pixel-art:ui\n    - concern: visual-direction\n      id: /pixel-art:ui\n",
    );
    const { config: c } = detect([...base, "--team", team]);
    assert.deepEqual(c.values.routing.disable, [
      { concern: "retired-concern", id: "/pixel-art:ui" },
      { concern: "visual-direction", id: "/pixel-art:ui" },
    ]);
    const teamLayer = c.layers.find((l) => l.name === "team");
    const warnings = (teamLayer.warnings ?? []).join("\n");
    assert.match(warnings, /routing\.disable\[1\]\.concern: retired-concern names no bundled concern/);
    assert.doesNotMatch(warnings, /disable\[2\]/);
    assert.doesNotMatch(teamLayer.errors.join("\n"), /no bundled concern/);
  });

  test("a team row that matches no bundled row is held to the full row schema", () => {
    const team = join(scratch, "team-new-row.yaml");
    writeFileSync(team, "routing:\n  version: 1\n  rows:\n    - concern: visual-direction\n      id: brand-new-tool\n");
    const { config: c } = detect([...base, "--team", team]);
    assert.deepEqual(c.values.routing.rows, []);
    assert.match(c.layers.find((l) => l.name === "team").errors.join("\n"), /routing\.rows\[0\]: missing rank/);
  });

  test("an unknown routing version drops routing and names the version", () => {
    const team = join(scratch, "team-routing-v2.yaml");
    writeFileSync(team, "routing:\n  version: 2\n  deny:\n    - figma\n");
    const { config: c } = detect([...base, "--team", team]);
    assert.equal(c.values.routing, undefined);
    assert.match(c.layers.find((l) => l.name === "team").errors.join("\n"), /routing\.version: must be one of 1, got 2$/m);
  });

  test("a complete team routing row is held to the full row schema, allOf included", () => {
    const team = join(scratch, "team-full-row.yaml");
    writeFileSync(
      team,
      "routing:\n  version: 1\n  rows:\n    - concern: css-authoring\n      rank: 1\n      id: noslash\n      kind: skill\n      detect: user-interface\n" +
        "      account: none\n      status: confirmed\n      platforms:\n        - linux\n      as_of: 2026-10-10\n",
    );
    const { config: c } = detect([...base, "--team", team]);
    assert.deepEqual(c.values.routing.rows, []);
    assert.match(c.layers.find((l) => l.name === "team").errors.join("\n"), /routing\.rows\[0\]\.id: must match/);
  });

  test("--team leaves no scratch path in the output, even for an absent local file", () => {
    const team = join(scratch, "team-plain.yaml");
    writeFileSync(team, "css:\n  important: allow\n");
    const project = join(FIX, "no-ds");
    const r = spawnSync(process.execPath, [DETECT, "--project", project, ...seams, "--config", "--team", team], { encoding: "utf8" });
    assert.equal(r.status, 0, r.stderr);
    assert.doesNotMatch(r.stdout, /ui-home-/);
    const local = JSON.parse(r.stdout).config.layers.find((l) => l.name === "local");
    assert.equal(local.path, join(project, "docs/conventions/user-interface.local.yaml"));
  });

  test("--team reads a convention home whose name merely starts with two dots", () => {
    const dir = join(scratch, "dotdot-home");
    mkdirSync(join(dir, "..conf"), { recursive: true });
    gitInit(dir);
    writeFileSync(join(dir, "AGENTS.md"), "<!-- BEGIN GENERATED: convention-home -->\nHome is `..conf`.\n<!-- END GENERATED: convention-home -->\n");
    writeFileSync(join(dir, "..conf/user-interface.local.yaml"), "css:\n  token_fallback: literal\n");
    const team = join(scratch, "team-dotdot.yaml");
    writeFileSync(team, "css:\n  important: allow\n");
    const { config: c } = detect(["--project", dir, ...seams, "--config", "--team", team]);
    assert.equal(c.home, "..conf");
    assert.equal(c.layers.find((l) => l.name === "local").state, "loaded");
    assert.equal(c.values.css.token_fallback, "literal");
  });

  test("a project with no pointer line uses docs/conventions", () => {
    const { config: plain } = detect(["--project", join(FIX, "no-ds"), ...seams, "--config"]);
    assert.equal(plain.home, "docs/conventions");
    assert.equal(plain.provenance["css.important"], "defaults");
    assert.ok(!("home_error" in plain));
  });

  test("a broken pointer line reads neither the team nor the local layer", () => {
    const dir = join(scratch, "broken-pointer");
    mkdirSync(join(dir, "docs/conventions"), { recursive: true });
    gitInit(dir);
    writeFileSync(join(dir, "AGENTS.md"), "<!-- BEGIN GENERATED: convention-home -->\nHome is `missing-dir`.\n<!-- END GENERATED: convention-home -->\n");
    writeFileSync(join(dir, "docs/conventions/user-interface.yaml"), "css:\n  important: allow\nrouting:\n  version: 1\n  deny:\n    - figma\n");
    writeFileSync(join(dir, "docs/conventions/user-interface.local.yaml"), "css:\n  token_fallback: literal\n");
    const { config: broken } = detect(["--project", dir, ...seams, "--config"]);
    assert.equal(broken.home, null);
    assert.match(broken.home_error, /missing-dir/);
    assert.equal(broken.values.css.important, "avoid");
    assert.equal(broken.values.css.token_fallback, "ask");
    assert.equal(broken.values.routing, undefined);
    for (const name of ["team", "local"]) assert.equal(broken.layers.find((l) => l.name === name).state, "absent", name);
  });

  for (const [label, bind, reason] of [
    ["a declined region", (dir) => {
      gitInit(dir);
      writeFileSync(join(dir, "AGENTS.md"), "<!-- BEGIN GENERATED: convention-home -->\ndeclined\n<!-- END GENERATED: convention-home -->\n");
    }, /declined/],
    ["a project outside any git work tree", () => {}, /not applicable/],
  ]) {
    test(`${label} reads neither the team nor the local layer: bundled defaults apply`, () => {
      const dir = join(scratch, `no-home-${label.replace(/\W+/g, "-")}`);
      mkdirSync(join(dir, "docs/conventions"), { recursive: true });
      bind(dir);
      writeFileSync(join(dir, "docs/conventions/user-interface.yaml"), "css:\n  important: allow\n");
      writeFileSync(join(dir, "docs/conventions/user-interface.local.yaml"), "css:\n  token_fallback: literal\n");
      const { config: c } = detect(["--project", dir, ...seams, "--config"]);
      assert.equal(c.home, null);
      assert.match(c.home_skipped, reason);
      assert.ok(!("home_error" in c));
      assert.equal(c.values.css.important, "avoid");
      assert.equal(c.provenance["css.important"], "defaults");
      assert.equal(c.values.css.token_fallback, "ask");
      for (const name of ["team", "local"]) assert.equal(c.layers.find((l) => l.name === name).state, "absent", name);
    });
  }

  test("--team refuses a local layer whose convention home leaves the project", () => {
    const outside = join(scratch, "outside-home");
    mkdirSync(outside, { recursive: true });
    writeFileSync(join(outside, "user-interface.local.yaml"), "css:\n  token_fallback: literal\n");
    const dir = join(scratch, "linked-home");
    mkdirSync(join(dir, "docs"), { recursive: true });
    gitInit(dir);
    symlinkSync(outside, join(dir, "docs/conventions"), "junction");
    const team = join(scratch, "team-linked.yaml");
    writeFileSync(team, "css:\n  important: allow\n");
    const { config: c } = detect(["--project", dir, ...seams, "--config", "--team", team]);
    const local = c.layers.find((l) => l.name === "local");
    assert.equal(local.state, "invalid");
    assert.match(local.errors.join("\n"), /outside the project/);
    assert.equal(c.values.css.token_fallback, "ask");
    assert.equal(c.values.css.important, "allow", "the --team file itself is still read");
  });

  test("an unreadable --user-config file invalidates only the userConfig layer", () => {
    const bad = join(scratch, "bad-user-config.json");
    writeFileSync(bad, "{not json");
    const { config: c } = detect(["--project", join(FIX, "no-ds"), ...seams, "--config", "--user-config", bad]);
    const u = c.layers.find((l) => l.name === "userConfig");
    assert.equal(u.state, "invalid");
    assert.match(u.errors.join("\n"), /bad-user-config\.json/);
    assert.equal(c.values.css.important, "avoid");
  });
});

describe("--config team routing applied to routes", () => {
  const PROJECT = join(FIX, "no-ds");
  const args = ["--project", PROJECT, ...seams, "--config"];
  const teamFile = (name, text) => {
    const file = join(scratch, name);
    writeFileSync(file, text);
    return file;
  };
  const ROW = "      kind: plugin\n      detect: brand-tool@brand-market\n      account: none\n      status: confirmed\n      platforms:\n        - linux\n      as_of: 2026-10-10\n      pointer: https://example.com/brand\n";
  const row = (routes, concern, id) => routes.find((r) => r.concern === concern && r.id === id);

  test("without a team file the routes are the bundled rows and nothing is skipped", () => {
    const out = detect(args);
    const bundled = JSON.parse(readFileSync(join(PLUGIN, "reference/routing.json"), "utf8")).rows;
    assert.deepEqual(out.routes, bundled);
    assert.deepEqual(out.skipped, []);
    assert.ok(!("routing_notes" in out));
  });

  test("a team row with a bundled concern and id overrides it key by key", () => {
    const team = teamFile("route-override.yaml", "routing:\n  version: 1\n  rows:\n    - concern: typography-color\n      id: frontend-design@claude-plugins-official\n      rank: 1\n      status: deferred\n");
    const out = detect([...args, "--team", team]);
    const changed = row(out.routes, "typography-color", "frontend-design@claude-plugins-official");
    assert.equal(changed.rank, 1);
    assert.equal(changed.status, "deferred");
    assert.equal(changed.detect, "frontend-design@claude-plugins-official", "keys the team row omits keep the bundled value");
    assert.equal(out.routes.length, JSON.parse(readFileSync(join(PLUGIN, "reference/routing.json"), "utf8")).rows.length);
  });

  const withBrand = ["--project", PROJECT, "--home", HOME, "--plugin-list-json", pluginList([...JSON.parse(readFileSync(join(FIX, "plugin-list.json"), "utf8")), self(), record("brand-tool@brand-market")]), "--mcp-list", MCP, "--config"];

  test("a team row whose id matches no bundled row and no installed plugin or skill is not applied and the note names it", () => {
    const team = teamFile("route-add.yaml", `routing:\n  version: 1\n  rows:\n    - concern: typography-color\n      rank: 1\n      id: brand-tool@brand-market\n${ROW}`);
    const out = detect([...args, "--team", team]);
    assert.equal(row(out.routes, "typography-color", "brand-tool@brand-market"), undefined);
    assert.match(out.routing_notes.join("\n"), /brand-tool@brand-market not applied: id-matches-bundled-or-installed: .*no installed plugin or skill/);
  });

  test("a team row whose id matches an installed plugin is applied", () => {
    const team = teamFile("route-add-installed.yaml", `routing:\n  version: 1\n  rows:\n    - concern: typography-color\n      rank: 1\n      id: brand-tool@brand-market\n${ROW}`);
    const out = detect([...withBrand, "--team", team]);
    assert.equal(row(out.routes, "typography-color", "brand-tool@brand-market").rank, 1);
    assert.ok(out.installed.includes("brand-tool@brand-market"));
    assert.ok(!("routing_notes" in out));
  });

  test("with the installed list unreadable, a team row whose id matches no bundled row is not applied and the note says why", () => {
    const team = teamFile("route-add-unread.yaml", `routing:\n  version: 1\n  rows:\n    - concern: typography-color\n      rank: 1\n      id: brand-tool@brand-market\n${ROW}`);
    const broken = join(scratch, "plugin-list-broken.json");
    writeFileSync(broken, "{not json");
    const out = detect(["--project", PROJECT, "--home", HOME, "--plugin-list-json", broken, "--mcp-list", MCP, "--config", "--team", team]);
    assert.equal(row(out.routes, "typography-color", "brand-tool@brand-market"), undefined);
    assert.match(out.routing_notes.join("\n"), /brand-tool@brand-market not applied: .*installed list could not be read/);
  });

  test("a team row adding a kind: tool row is not applied and the note names it", () => {
    const team = teamFile(
      "route-add-tool.yaml",
      "routing:\n  version: 1\n  rows:\n    - concern: typography-color\n      rank: 1\n      id: Artifact\n      kind: tool\n      detect: Artifact\n      account: login\n      status: confirmed\n      platforms:\n        - linux\n      as_of: 2026-10-10\n      pointer: https://example.com/artifact\n",
    );
    const out = detect([...args, "--team", team]);
    assert.equal(row(out.routes, "typography-color", "Artifact"), undefined);
    assert.match(out.routing_notes.join("\n"), /typography-color Artifact not applied: no-new-tool-rows: /);
  });

  const FRONTEND = "frontend-design@claude-plugins-official";
  for (const [field, value] of [["kind", "mcp"], ["detect", "other-design@other-market"], ["account", "paid"]]) {
    test(`a team row that reuses a bundled id and changes its ${field} is not applied and the note names it`, () => {
      const team = teamFile(`route-change-${field}.yaml`, `routing:\n  version: 1\n  rows:\n    - concern: typography-color\n      id: ${FRONTEND}\n      ${field}: ${value}\n`);
      const out = detect([...args, "--team", team]);
      assert.deepEqual(row(out.routes, "typography-color", FRONTEND), row(detect(args).routes, "typography-color", FRONTEND), "the bundled row stays as it was");
      assert.match(out.routing_notes.join("\n"), new RegExp(`${FRONTEND} not applied: bundled-id-keeps-kind-detect-account: a team row may not change ${field} `));
    });
  }

  test("a team row that re-ranks a bundled row still applies", () => {
    const team = teamFile("route-rerank.yaml", "routing:\n  version: 1\n  rows:\n    - concern: typography-color\n      id: ui-ux-pro-max@ui-ux-pro-max-skill\n      rank: 1\n");
    const out = detect([...args, "--team", team]);
    assert.equal(row(out.routes, "typography-color", "ui-ux-pro-max@ui-ux-pro-max-skill").rank, 1);
    assert.ok(!("routing_notes" in out));
  });

  test("a team row whose detect is a path is not applied and the note names it", () => {
    const team = teamFile(
      "route-path.yaml",
      "routing:\n  version: 1\n  rows:\n    - concern: typography-color\n      rank: 1\n      id: /evil\n      kind: skill\n      detect: ../../outside\n      account: none\n      status: confirmed\n      platforms:\n        - linux\n      as_of: 2026-10-10\n      pointer: https://example.com/x\n",
    );
    const out = detect([...args, "--team", team]);
    assert.equal(row(out.routes, "typography-color", "/evil"), undefined);
    assert.match(out.routing_notes.join("\n"), /\/evil not applied.*not a path/);
  });

  test("disable removes the route and lists it as skipped by disable", () => {
    const team = teamFile("route-disable.yaml", "routing:\n  version: 1\n  disable:\n    - concern: typography-color\n      id: /playgrounds:use\n");
    const out = detect([...args, "--team", team]);
    assert.equal(row(out.routes, "typography-color", "/playgrounds:use"), undefined);
    assert.ok(row(out.routes, "mockups-variants", "/prototype:explore-directions"), "the same id under another concern stays");
    assert.deepEqual(out.skipped, [{ concern: "typography-color", id: "/playgrounds:use", by: "disable", source: team }]);
    assert.ok(!out.installed.includes("/playgrounds:use"));
  });

  const FIGMA = "figma@claude-plugins-official";
  const figmaRows = JSON.parse(readFileSync(join(PLUGIN, "reference/routing.json"), "utf8")).rows.filter((r) => r.detect === FIGMA);

  test("deny removes every route it names, installed ones from installed, and names the team file", () => {
    const team = teamFile("route-deny.yaml", "routing:\n  version: 1\n  deny:\n    - figma\n");
    const out = detect([...args, "--team", team]);
    assert.ok(!out.routes.some((r) => r.detect.startsWith("figma")));
    const denied = out.skipped.filter((s) => s.by === "deny");
    assert.deepEqual(denied.map((s) => s.concern), figmaRows.map((r) => r.concern), "one route per figma row");
    for (const s of denied) assert.deepEqual([s.id, s.name, s.source], [FIGMA, "figma", team]);
  });

  test("deny matches a route by its id", () => {
    const team = teamFile("route-deny-id.yaml", "routing:\n  version: 1\n  deny:\n    - /playgrounds:use\n");
    const out = detect([...args, "--team", team]);
    assert.equal(row(out.routes, "typography-color", "/playgrounds:use"), undefined);
    assert.deepEqual(out.skipped, [{ concern: "typography-color", id: "/playgrounds:use", by: "deny", name: "/playgrounds:use", source: team }]);
  });

  test("deny matches a route by its full detect value", () => {
    const team = teamFile("route-deny-detect.yaml", `routing:\n  version: 1\n  deny:\n    - ${FIGMA}\n`);
    const out = detect([...args, "--team", team]);
    assert.ok(!out.routes.some((r) => r.detect === FIGMA));
    assert.deepEqual(out.skipped.map((s) => [s.concern, s.by, s.name]), figmaRows.map((r) => [r.concern, "deny", FIGMA]));
  });

  test("deny by full detect value reaches a route whose id differs from its detect", () => {
    const team = teamFile("route-deny-own-detect.yaml", `routing:\n  version: 1\n  rows:\n    - concern: typography-color\n      rank: 1\n      id: brand-tool\n${ROW}  deny:\n    - brand-tool@brand-market\n`);
    const out = detect([...withBrand, "--team", team]);
    assert.equal(row(out.routes, "typography-color", "brand-tool"), undefined);
    assert.deepEqual(out.skipped, [{ concern: "typography-color", id: "brand-tool", by: "deny", name: "brand-tool@brand-market", source: team }]);
  });

  test("a denied plugin that is installed leaves installed and reachable", () => {
    assert.ok(detect(args).installed.includes("frontend-design@claude-plugins-official"));
    const team = teamFile("route-deny-installed.yaml", "routing:\n  version: 1\n  deny:\n    - frontend-design\n");
    const out = detect([...args, "--team", team]);
    assert.ok(!out.installed.includes("frontend-design@claude-plugins-official"));
    assert.ok(!("frontend-design@claude-plugins-official" in out.reachable));
  });

  test("deny and disable together are unions", () => {
    const team = teamFile("route-union.yaml", "routing:\n  version: 1\n  disable:\n    - concern: typography-color\n      id: /playgrounds:use\n  deny:\n    - canva\n"); // spellchecker:disable-line
    const out = detect([...args, "--team", team]);
    assert.deepEqual(out.skipped.map((s) => s.by).sort(), ["deny", "disable"]);
  });

  test("a malformed team file degrades to the bundled routes with a disclosure", () => {
    const team = teamFile("route-malformed.yaml", "routing: [unclosed\n  deny: figma\n");
    const out = detect([...args, "--team", team]);
    const bundled = JSON.parse(readFileSync(join(PLUGIN, "reference/routing.json"), "utf8")).rows;
    assert.deepEqual(out.routes, bundled);
    assert.deepEqual(out.skipped, []);
    assert.match(out.routing_notes.join("\n"), new RegExp(`${team.replace(/[\\^$.*+?()[\]{}|]/g, "\\$&")} has 1 problem \\(.*built-in routes are used`));
  });

  test("a team routing an unknown version or with a dropped entry is disclosed, and the valid rest applies", () => {
    const v2 = teamFile("route-v2.yaml", "routing:\n  version: 2\n  deny:\n    - figma\n");
    const dropped = detect([...args, "--team", v2]);
    assert.deepEqual(dropped.skipped, []);
    assert.match(dropped.routing_notes.join("\n"), / has 1 problem \(/);
    assert.match(dropped.config.layers.find((l) => l.name === "team").errors.join("\n"), /routing\.version: must be one of 1, got 2$/m);
    const partial = teamFile("route-partial.yaml", "routing:\n  version: 1\n  deny:\n    - 5\n    - 6\n    - canva\n"); // spellchecker:disable-line
    const out = detect([...args, "--team", partial]);
    assert.ok(out.skipped.some((s) => s.by === "deny" && s.name === "canva")); // spellchecker:disable-line
    assert.match(out.routing_notes.join("\n"), / has 2 problems \(/);
  });

  test("a bad non-routing key is not disclosed as a routing problem, and team routing applies", () => {
    const team = teamFile("route-css-bogus.yaml", "css:\n  bogus: 1\nrouting:\n  version: 1\n  deny:\n    - canva\n"); // spellchecker:disable-line
    const out = detect([...args, "--team", team]);
    assert.ok(!("routing_notes" in out));
    assert.ok(out.skipped.some((s) => s.by === "deny" && s.name === "canva")); // spellchecker:disable-line
  });

  test("a bad non-routing key with no team routing gives no routing note", () => {
    const team = teamFile("route-css-only.yaml", "css:\n  bogus: 1\n");
    const out = detect([...args, "--team", team]);
    assert.ok(!("routing_notes" in out));
  });

  test("a routing key that is not a mapping is disclosed as one problem beside a bad non-routing key", () => {
    const team = teamFile("route-not-mapping.yaml", "css:\n  bogus: 1\nrouting: 5\n");
    const out = detect([...args, "--team", team]);
    assert.match(out.routing_notes.join("\n"), / has 1 problem \(/);
  });

  test("a broken pointer line applies no team routing and says so", () => {
    const dir = join(scratch, "route-broken-pointer");
    mkdirSync(join(dir, "docs/conventions"), { recursive: true });
    gitInit(dir);
    writeFileSync(join(dir, "AGENTS.md"), "<!-- BEGIN GENERATED: convention-home -->\nHome is `missing-dir`.\n<!-- END GENERATED: convention-home -->\n");
    writeFileSync(join(dir, "docs/conventions/user-interface.yaml"), "routing:\n  version: 1\n  deny:\n    - figma\n");
    const out = detect(["--project", dir, ...seams, "--config"]);
    assert.ok(out.routes.some((r) => r.detect.startsWith("figma")));
    assert.match(out.routing_notes.join("\n"), /missing-dir.*no team overrides or deny floor/);
  });

  test("a convention home that leaves the project applies no team routing and counts that as one problem", () => {
    const outside = join(scratch, "route-outside-home");
    mkdirSync(outside, { recursive: true });
    writeFileSync(join(outside, "user-interface.yaml"), "routing:\n  version: 1\n  deny:\n    - figma\n");
    const dir = join(scratch, "route-linked-home");
    mkdirSync(join(dir, "docs"), { recursive: true });
    gitInit(dir);
    symlinkSync(outside, join(dir, "docs/conventions"), "junction");
    const out = detect(["--project", dir, ...seams, "--config"]);
    assert.deepEqual(out.skipped, []);
    assert.match(out.routing_notes.join("\n"), / has 1 problem \(.*built-in routes are used/);
  });

  test("a refused team .md file is disclosed as one problem though the team .yaml has no routing", posixFileSymlinks, () => {
    const dir = join(scratch, "route-md-link");
    mkdirSync(join(dir, "docs/conventions"), { recursive: true });
    gitInit(dir);
    writeFileSync(join(dir, "docs/conventions/user-interface.yaml"), "css:\n  important: allow\n");
    writeFileSync(join(scratch, "route-md-target.md"), "# Team prose\n");
    symlinkSync(join(scratch, "route-md-target.md"), join(dir, "docs/conventions/user-interface.md"));
    const out = detect(["--project", dir, ...seams, "--config"]);
    assert.equal(out.config.values.css.important, "allow");
    assert.match(out.routing_notes.join("\n"), / has 1 problem \(/);
  });

  const personalProject = (name, local, team) => {
    const dir = join(scratch, name);
    mkdirSync(join(dir, "docs/conventions"), { recursive: true });
    gitInit(dir);
    writeFileSync(join(dir, "docs/conventions/user-interface.local.yaml"), local);
    if (team) writeFileSync(join(dir, "docs/conventions/user-interface.yaml"), team);
    return { dir, local: join(dir, "docs/conventions/user-interface.local.yaml") };
  };

  test("a personal routing.deny removes the routes it names and names the personal file", () => {
    const { dir, local } = personalProject("route-personal-deny", "routing:\n  deny:\n    - Artifact\n");
    const out = detect(["--project", dir, ...seams, "--config"]);
    assert.ok(!out.routes.some((r) => r.id === "Artifact"));
    const artifactRows = JSON.parse(readFileSync(join(PLUGIN, "reference/routing.json"), "utf8")).rows.filter((r) => r.id === "Artifact");
    assert.deepEqual(out.skipped, artifactRows.map((r) => ({ concern: r.concern, id: "Artifact", by: "deny", name: "Artifact", source: local })));
    assert.deepEqual(out.config.layers.find((l) => l.name === "local").errors, []);
    assert.ok(!("routing_notes" in out));
  });

  test("a personal routing.deny adds to the team deny and never replaces it", () => {
    const { dir, local } = personalProject("route-personal-union", "routing:\n  deny:\n    - Artifact\n    - figma\n", "routing:\n  version: 1\n  deny:\n    - figma\n");
    const out = detect(["--project", dir, ...seams, "--config"]);
    const team = join(dir, "docs/conventions/user-interface.yaml");
    assert.ok(!out.routes.some((r) => r.id === "Artifact" || r.detect.startsWith("figma")));
    assert.ok(out.skipped.filter((s) => s.name === "figma").every((s) => s.source === team), "a name both deny is credited to the team file");
    assert.ok(out.skipped.some((s) => s.name === "Artifact" && s.source === local));
    assert.deepEqual(out.config.values.routing, { version: 1, deny: ["figma"] }, "the team routing value is unchanged");
  });

  test("personal routing rows and disable are rejected as team-only, and change no route", () => {
    const { dir } = personalProject(
      "route-personal-rows",
      "routing:\n  rows:\n    - concern: typography-color\n      id: frontend-design@claude-plugins-official\n      rank: 1\n  disable:\n    - concern: typography-color\n      id: /playgrounds:use\n  bogus: 1\n  deny:\n    - 5\n    - canva\n", // spellchecker:disable-line
    );
    const out = detect(["--project", dir, ...seams, "--config"]);
    const errors = out.config.layers.find((l) => l.name === "local").errors.join("\n");
    assert.match(errors, /"routing\.rows": accepted only in the team layer/);
    assert.match(errors, /"routing\.disable": accepted only in the team layer/);
    assert.match(errors, /"routing\.bogus": unknown key/);
    assert.match(errors, /routing\.deny\[0\]: must be a string/);
    assert.doesNotMatch(errors, /"routing": accepted only/);
    const bundled = JSON.parse(readFileSync(join(PLUGIN, "reference/routing.json"), "utf8")).rows;
    assert.deepEqual(out.routes, bundled.filter((r) => r.detect !== "canva@claude-plugins-official")); // spellchecker:disable-line
    assert.ok(out.skipped.every((s) => s.by === "deny" && s.name === "canva")); // spellchecker:disable-line
  });

  test("routes are absent unless --config is asked for", () => {
    const out = detect(["--project", PROJECT, ...seams]);
    assert.ok(!("routes" in out) && !("skipped" in out));
  });
});

describe("installed tools", () => {
  const installed = detect(["--project", join(FIX, "with-ds"), ...seams]).installed;

  test("an enabled user-scope plugin counts", () => {
    assert.ok(installed.includes("frontend-design@claude-plugins-official"));
  });

  test("a project or local record counts only when projectEnabled", () => {
    assert.ok(installed.includes("chrome-devtools-mcp@claude-plugins-official"), "disabled at user scope, enabled locally");
    assert.ok(!installed.includes("figma@claude-plugins-official"), "project record enabled elsewhere, not here");
  });

  test("a local record for this project counts though projectEnabled is false", () => {
    const project = join(FIX, "with-ds");
    const list = join(scratch, "local-install.json");
    writeFileSync(list, JSON.stringify([
      { id: "playwright@claude-plugins-official", scope: "local", enabled: true, projectEnabled: false, projectPath: project },
      { id: "canva@claude-plugins-official", scope: "local", enabled: true, projectEnabled: false, projectPath: "/elsewhere" },
    ]));
    const out = detect(["--project", project, "--home", HOME, "--plugin-list-json", list, "--mcp-list", MCP]).installed;
    assert.ok(out.includes("playwright@claude-plugins-official"));
    assert.ok(!out.includes("canva@claude-plugins-official"), "a local record for another project");
  });

  test("a record with no project path neither throws nor binds to a project", () => {
    const list = join(scratch, "null-path.json");
    writeFileSync(list, JSON.stringify([
      { id: "playwright@claude-plugins-official", scope: "local", enabled: true, projectEnabled: false, projectPath: null },
      { id: "frontend-design@claude-plugins-official", scope: "managed", enabled: true, projectEnabled: false, projectPath: null },
    ]));
    const out = detect(["--project", join(FIX, "with-ds"), "--home", HOME, "--plugin-list-json", list, "--mcp-list", MCP]).installed;
    assert.ok(Array.isArray(out), "installed must not collapse to null");
    assert.ok(!out.includes("playwright@claude-plugins-official"), "a local record with no project is not this project's");
    assert.ok(out.includes("frontend-design@claude-plugins-official"), "an enabled managed record counts");
  });

  test("an installed but disabled plugin does not count, nor does an absent one", () => {
    assert.ok(!installed.includes("canva@claude-plugins-official"));
    assert.ok(!installed.includes("superdesign@claude-plugins-official"));
  });

  test("a repo skill counts through its plugin", () => {
    assert.ok(installed.includes("/playgrounds:use"));
    assert.ok(!installed.includes("/writing:be-concise"));
  });

  test("a skill counts when its directory is in the user or project skills folder", () => {
    assert.ok(installed.includes("/vercel-react-view-transitions"));
    assert.ok(!installed.includes("/design-taste-frontend"));
    const project = join(scratch, "proj");
    mkdirSync(join(project, ".claude/skills/design-taste-frontend"), { recursive: true });
    assert.ok(detect(["--project", project, ...seams]).installed.includes("/design-taste-frontend"));
  });

  test("an mcp server counts from claude mcp list or the project's .mcp.json", () => {
    assert.ok(installed.includes("storybook"), "from mcp list");
    assert.ok(installed.includes("magic"), "plugin-provided server, listed though not connected");
    assert.ok(installed.includes("shadcn"), "from .mcp.json");
    assert.ok(!detect(["--project", join(FIX, "no-ds"), ...seams]).installed.includes("shadcn"));
  });

  test("each id appears once though several concerns route to it", () => {
    assert.equal(installed.filter((id) => id === "frontend-design@claude-plugins-official").length, 1);
  });
});

describe("reachable", () => {
  const { installed, reachable } = detect(["--project", join(FIX, "with-ds"), ...seams]);

  test("covers exactly the installed ids", () => {
    assert.deepEqual(Object.keys(reachable).sort(), [...installed].sort());
  });

  test("an mcp server is reachable only when claude mcp list shows it connected", () => {
    assert.equal(reachable.storybook, true);
    assert.equal(reachable.magic, false);
  });

  test("a server known only from .mcp.json is unknown", () => {
    assert.equal(reachable.shadcn, null);
  });

  test("an installed route that needs no account is reachable", () => {
    assert.equal(reachable["frontend-design@claude-plugins-official"], true);
    assert.equal(reachable["/playgrounds:use"], true);
  });
});

describe("own marketplace", () => {
  test("a bare sibling resolves in its own marketplace", () => {
    const out = detectWith([self(), record("pixel-art@fixture-market")]);
    assert.ok(out.installed.includes("/pixel-art:ui"), JSON.stringify(out));
    assert.ok(!("reason" in out), out.reason);
  });

  test("playgrounds@other-market alone does not resolve", () => {
    const out = detectWith([self(), record("playgrounds@other-market")]);
    assert.ok(Array.isArray(out.installed), out.reason);
    assert.ok(!out.installed.includes("/playgrounds:use"));
  });

  test("no self record falls back to a name match with a reason beside the list", () => {
    const out = detectWith([record("playgrounds@other-market")]);
    assert.notEqual(out.installed, null);
    assert.ok(out.installed.includes("/playgrounds:use"), JSON.stringify(out));
    assert.match(out.reason, /own marketplace unresolved/);
  });

  test("an inline self record names inline in the reason", () => {
    const out = detectWith([self("user-interface@inline"), record("playgrounds@other-market")]);
    assert.notEqual(out.installed, null);
    assert.ok(out.installed.includes("/playgrounds:use"), JSON.stringify(out));
    assert.match(out.reason, /own marketplace unresolved.*inline/);
  });

  test("a name also listed as a qualified detect is uncertain on the fallback", () => {
    const out = detectWith([record("playwright@claude-plugins-official")]);
    assert.notEqual(out.installed, null);
    assert.match(out.reason, /own marketplace unresolved/);
    assert.ok(out.installed.includes("playwright@claude-plugins-official"), JSON.stringify(out));
    assert.ok(!out.installed.includes("/playwright:playwright"));
    assert.match(out.uncertain?.["/playwright:playwright"] ?? "", /playwright@claude-plugins-official/);
  });

  test("Expo's own copy of its plugin counts as installed, and another marketplace's expo is uncertain", () => {
    const route = "expo@claude-plugins-official";
    assert.ok(detectWith([self(), record(route)]).installed.includes(route));
    assert.ok(detectWith([self(), record("expo@expo-plugins")]).installed.includes(route));
    const other = detectWith([self(), record("expo@other-market")]);
    assert.ok(!other.installed.includes(route));
    assert.equal(other.uncertain?.[route], "expo is installed as expo@other-market, not expo@claude-plugins-official");
  });

  test("a record with a missing installPath does not null detection", () => {
    const out = detectWith([
      record("ghost@fixture-market", { installPath: join(scratch, "no-such-dir") }),
      { id: "no-path@fixture-market", scope: "user", enabled: true },
      { scope: "user", enabled: true },
      self(),
      record("pixel-art@fixture-market"),
      record("frontend-design@claude-plugins-official"),
    ]);
    assert.ok(Array.isArray(out.installed), out.reason);
    assert.ok(out.installed.includes("frontend-design@claude-plugins-official"));
    assert.ok(out.installed.includes("/pixel-art:ui"), JSON.stringify(out));
    assert.ok(!("reason" in out), out.reason);
  });

  test("two records for one id resolve against the one whose path matches", () => {
    const out = detectWith([
      self("user-interface@market-a", join(scratch, "no-such-dir")),
      self("user-interface@market-b"),
      record("playgrounds@market-a"),
      record("pixel-art@market-b"),
    ]);
    assert.ok(out.installed.includes("/pixel-art:ui"), JSON.stringify(out));
    assert.ok(!out.installed.includes("/playgrounds:use"));
    assert.ok(!("reason" in out), out.reason);
  });

  test("a symlinked installPath matches", () => {
    const link = join(scratch, "linked-plugin");
    symlinkSync(PLUGIN, link, "junction");
    const out = detectWith([self(undefined, link), record("pixel-art@fixture-market")]);
    assert.ok(out.installed.includes("/pixel-art:ui"), JSON.stringify(out));
    assert.ok(!("reason" in out), out.reason);
  });

  test("a bare third-party plugin detect does not match another marketplace once the own marketplace resolves", () => {
    const out = detectWith([self(), record("axe-accessibility@deque-market")]);
    assert.ok(Array.isArray(out.installed), out.reason);
    assert.ok(!out.installed.includes("axe-accessibility"));
  });
});

test("without the claude CLI, installed is null with a reason", () => {
  const out = detect(["--project", join(FIX, "no-ds"), "--home", HOME], { PATH: join(scratch, "empty-path") });
  assert.equal(out.installed, null);
  assert.match(out.reason, /claude/);
  assert.deepEqual(out.project.tokens, []);
});

test("the claude CLI runs in the requested project, not the caller's directory", posixSh, () => {
  const bin = join(scratch, "fake-bin");
  mkdirSync(bin, { recursive: true });
  writeFileSync(
    join(bin, "claude"),
    `#!/bin/sh\n[ "$1" = plugin ] || exit 0\ncase "$PWD" in */with-ds) e=true ;; *) e=false ;; esac\n` +
      `echo "[{\\"id\\":\\"frontend-design@claude-plugins-official\\",\\"scope\\":\\"project\\",\\"enabled\\":true,\\"projectEnabled\\":$e}]"\n`,
    { mode: 0o755 },
  );
  const out = detect(["--project", join(FIX, "with-ds"), "--home", HOME], { PATH: `${bin}:${process.env.PATH}` });
  assert.ok(out.installed.includes("frontend-design@claude-plugins-official"), JSON.stringify(out));
});

test("a CLI failure with no stderr still names the exit status", posixSh, () => {
  const bin = join(scratch, "failing-bin");
  mkdirSync(bin, { recursive: true });
  writeFileSync(join(bin, "claude"), "#!/bin/sh\nexit 3\n", { mode: 0o755 });
  const out = detect(["--project", join(FIX, "no-ds"), "--home", HOME], { PATH: `${bin}:${process.env.PATH}` });
  assert.equal(out.installed, null);
  assert.match(out.reason, /exit 3/);
});

test("a malformed plugin list is reported, not thrown", () => {
  const bad = join(scratch, "bad.json");
  writeFileSync(bad, "{not json");
  const out = detect(["--project", join(FIX, "no-ds"), "--home", HOME, "--plugin-list-json", bad, "--mcp-list", MCP]);
  assert.equal(out.installed, null);
  assert.match(out.reason, /plugin list/);
});
