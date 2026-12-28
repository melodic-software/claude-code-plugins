import assert from "node:assert/strict";
import { execFileSync, spawn, spawnSync } from "node:child_process";
import {
  copyFileSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, before, beforeEach, describe, it } from "node:test";
import { fileURLToPath } from "node:url";

import {
  declarationFailures,
  marketplaceFailures,
  modPlugins,
  readPluginTree,
} from "./mod-declarations.mjs";
import { loadPolicy } from "./mod-policy.mjs";

for (const name of ["GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG", "GIT_INDEX_FILE", "MOD_GATE_OFFLINE"])
  delete process.env[name];
process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const policyFile = fileURLToPath(new URL("./mod-policy.json", import.meta.url));
const repositoryRoot = fileURLToPath(new URL("../..", import.meta.url));
const CLI = "scripts/plugin-mod-gate/check-mod-declarations.mjs";
const cli = join(repositoryRoot, CLI);
const livePolicy = loadPolicy(policyFile);

const scratch = mkdtempSync(join(tmpdir(), "mod-declarations-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

const MANIFEST = ".claude-plugin/plugin.json";
const HOOKS = "hooks/hooks.json";
const MARKETPLACE = ".claude-plugin/marketplace.json";
const SECRET = "hunter2-do-not-print";
const MODULE = { modules: ["./register.ts"] };
const COMMAND = { type: "command", command: "guard.sh" };
const settingsHook = (event, handlers = [COMMAND]) => ({
  hooks: { [event]: [{ hooks: handlers }] },
});
const GUARD_HOOK = settingsHook("PreToolUse");

const policy = { ...livePolicy, guardPlugins: ["guardrails"], mods: {} };

let trees = 0;
function write(root, files) {
  for (const [file, content] of Object.entries(files)) {
    const target = join(root, file);
    mkdirSync(dirname(target), { recursive: true });
    writeFileSync(target, typeof content === "string" ? content : JSON.stringify(content));
  }
}
function treeOf(plugins, rootFiles = {}) {
  trees += 1;
  const root = join(scratch, String(trees));
  write(root, rootFiles);
  for (const [plugin, files] of Object.entries({
    guardrails: { [HOOKS]: GUARD_HOOK },
    ...plugins,
  })) {
    mkdirSync(join(root, "plugins", plugin), { recursive: true });
    write(join(root, "plugins", plugin), files);
  }
  return root;
}

const REPOSITORY = "https://github.com/melodic-software/claude-code-plugins";
const git = (root, ...args) =>
  execFileSync("git", ["-c", "user.name=test", "-c", "user.email=test@example.com", ...args], {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  }).trim();
function commit(root, message) {
  git(root, "add", "--all");
  git(root, "commit", "--quiet", "--allow-empty", "-m", message);
  return git(root, "rev-parse", "HEAD");
}
function gitTree() {
  const root = treeOf({ ui: { keep: "" } });
  git(root, "init", "--quiet", "--initial-branch=main");
  return { root, unreviewed: commit(root, "main") };
}
function releaseTree() {
  const { root, unreviewed } = gitTree();
  const ui = join(root, "plugins/ui");
  git(root, "checkout", "--quiet", "--orphan", "dist");
  const published = commit(root, "publish ui");
  rmSync(ui, { recursive: true });
  const withoutPlugin = commit(root, "drop ui");
  writeFileSync(ui, "");
  const withPluginFile = commit(root, "ui is a file");
  git(root, "checkout", "--quiet", "main");
  return { root, unreviewed, published, withoutPlugin, withPluginFile };
}
const release = releaseTree();
const pinTo = (sha) => ({
  source: "git-subdir",
  url: `${REPOSITORY}.git`,
  path: "plugins/ui",
  ref: "dist",
  sha,
});
function pinnedIn(root, sha) {
  write(root, { [MARKETPLACE]: { plugins: [{ name: "ui", source: pinTo(sha) }] } });
  return root;
}

function withPolicy(root) {
  const file = join(root, "mod-policy.json");
  write(root, { "mod-policy.json": policy });
  return [root, file];
}
const runOffline = (script, ...args) =>
  spawnSync(process.execPath, [script, ...args], {
    encoding: "utf8",
    env: { ...process.env, MOD_GATE_OFFLINE: "1" },
  });
function assertClean({ error, signal, status, stderr }) {
  assert.equal(error, undefined);
  assert.equal(signal, null);
  assert.equal(stderr, "");
  assert.equal(status, 0);
}
function assertOneViolation({ error, signal, status, stderr }, message) {
  assert.equal(error, undefined);
  assert.equal(signal, null);
  assertOneFailure(stderr.trimEnd().split("\n"), message);
  assert.equal(status, 1);
}

const failuresAt = (root, overrides = {}) =>
  declarationFailures(readPluginTree(root), { ...policy, ...overrides });
const failuresOf = (plugins, overrides) => failuresAt(treeOf(plugins), overrides);

const approval = (settingsGuards = []) => ({
  mods: { ui: { calls: [], hooks: [], hosts: [], settingsGuards, reason: "test" } },
});

function assertOneFailure(failures, message) {
  assert.equal(failures.length, 1, failures.join("\n"));
  assert.match(failures[0], message);
}

describe("guard plugins", () => {
  const forbidden = {
    "hooks/hooks.json": { [HOOKS]: { ...GUARD_HOOK, ...MODULE } },
    "an inline plugin.json object": {
      [HOOKS]: GUARD_HOOK,
      [MANIFEST]: { hooks: { modules: ["./hooks/register.ts"] } },
    },
    "an inline object in a plugin.json list": {
      [HOOKS]: GUARD_HOOK,
      [MANIFEST]: { hooks: [MODULE] },
    },
    "a hooks file plugin.json names": {
      [HOOKS]: GUARD_HOOK,
      [MANIFEST]: { hooks: "./hooks/extra.json" },
      "hooks/extra.json": MODULE,
    },
    "a hooks file plugin.json names through the plugin root": {
      [HOOKS]: GUARD_HOOK,
      [MANIFEST]: { hooks: [`\${CLAUDE_PLUGIN_ROOT}/hooks/extra.json`] },
      "hooks/extra.json": MODULE,
    },
  };
  for (const [label, files] of Object.entries(forbidden)) {
    it(`fails guardrails declaring modules in ${label}`, () => {
      assertOneFailure(
        failuresOf({ guardrails: files }),
        /guardrails: a guard plugin may not declare `modules`.*remove/,
      );
    });
  }

  it("passes guardrails with settings hooks only", () => {
    assert.deepEqual(failuresOf({}), []);
  });

  it("fails when a listed guard plugin no longer exists", () => {
    assertOneFailure(
      failuresOf({}, { guardPlugins: ["guardrails", "renamed"] }),
      /renamed: stale guardPlugins entry/,
    );
  });

  for (const plugin of livePolicy.guardPlugins) {
    it(`fails ${plugin} converted to a mod with its settings hook removed`, () => {
      const failures = failuresOf({ [plugin]: { [HOOKS]: MODULE } }, { guardPlugins: [plugin] });
      const own = failures.filter((line) => line.startsWith(`${plugin}: `));
      assert.match(own[0], /a guard plugin may not declare `modules`/);
      assert.match(own[1], /no settings hook on a guard event is left; restore the guard/);
    });
  }

  for (const event of livePolicy.settingsGuardEvents) {
    it(`fails an unlisted plugin with a ${event} hook, so a later conversion cannot escape`, () => {
      assertOneFailure(
        failuresOf({ gate: { [HOOKS]: settingsHook(event) } }),
        new RegExp(`gate: .*can refuse an action \\(${event}\\).*add gate to guardPlugins`),
      );
    });
  }

  it("leaves a plugin alone whose hooks cannot refuse anything", () => {
    assert.deepEqual(failuresOf({ format: { [HOOKS]: settingsHook("PostToolUse") } }), []);
  });
});

describe("empty and invalid handlers are no guard", () => {
  const empty = {
    "an empty event": { hooks: { PreToolUse: [] } },
    "an empty handler group": settingsHook("PreToolUse", []),
    "a group without hooks": { hooks: { PreToolUse: [{ matcher: "Bash" }] } },
    "a handler without a type": settingsHook("PreToolUse", [{ command: "guard.sh" }]),
    "a command handler without a command": settingsHook("PreToolUse", [{ type: "command" }]),
    "an event that is no list": { hooks: { PreToolUse: { hooks: [COMMAND] } } },
  };
  for (const [label, config] of Object.entries(empty)) {
    it(`calls the approval stale for ${label}`, () => {
      assertOneFailure(
        failuresOf({ ui: { [HOOKS]: { ...MODULE, ...config } } }, approval(["PreToolUse"])),
        /ui: stale approval: no PreToolUse settings hook is left; restore the guard, or remove it/,
      );
    });
    it(`fails a guard plugin left with ${label}`, () => {
      assertOneFailure(
        failuresOf({ guardrails: { [HOOKS]: config } }),
        /guardrails: no settings hook on a guard event is left/,
      );
    });
  }

  const left = (handler) =>
    failuresOf({ guardrails: { [HOOKS]: settingsHook("PreToolUse", [handler]) } });
  const NO_GUARD = /guardrails: no settings hook on a guard event is left/;

  for (const handler of [
    COMMAND,
    { type: "http", url: "https://example.com" },
    { type: "mcp_tool", server: "s", tool: "t" },
    { type: "prompt", prompt: "Is this safe?" },
    { type: "agent", prompt: "Check that the tests pass" },
  ]) {
    const { type, ...fields } = handler;
    it(`counts a complete ${type} handler as a guard`, () => {
      assert.deepEqual(left(handler), []);
    });
    for (const field of Object.keys(fields)) {
      for (const [label, value] of [
        ["no", undefined],
        ["a blank", " "],
        ["a non-text", ["x"]],
      ]) {
        it(`counts no ${type} handler with ${label} ${field}`, () => {
          assertOneFailure(left({ ...handler, [field]: value }), NO_GUARD);
        });
      }
    }
  }

  const everyField = { command: "x", url: "x", server: "x", tool: "x", prompt: "x" };
  for (const type of ["a-type-added-later", "statusLine", "Command", "constructor", ["command"]]) {
    it(`counts no handler of the undocumented type ${JSON.stringify(type)}`, () => {
      assertOneFailure(left({ type, ...everyField }), NO_GUARD);
    });
  }
});

describe("handler types that cannot refuse on an event are no guard", () => {
  const complete = {
    command: COMMAND,
    http: { type: "http", url: "https://example.com" },
    mcp_tool: { type: "mcp_tool", server: "s", tool: "t" },
    prompt: { type: "prompt", prompt: "Is this safe?" },
    agent: { type: "agent", prompt: "Check that the tests pass" },
  };
  const withoutModelHandlers = [
    "ConfigChange",
    "Elicitation",
    "ElicitationResult",
    "PermissionRequest",
    "PreCompact",
    "PreModelSwitch",
    "PreSkillShellCommand",
    "WorktreeCreate",
    "WorktreeRemove",
  ];
  const guardWith = (event, types) =>
    failuresOf({
      guardrails: {
        [HOOKS]: settingsHook(
          event,
          types.map((type) => complete[type]),
        ),
      },
    });

  for (const event of livePolicy.settingsGuardEvents) {
    const inert = withoutModelHandlers.includes(event) ? ["prompt", "agent"] : [];
    for (const type of inert) {
      it(`counts no ${type} handler on ${event}`, () => {
        assertOneFailure(
          guardWith(event, [type]),
          /guardrails: no settings hook on a guard event is left/,
        );
      });
    }
    for (const type of Object.keys(complete).filter((name) => !inert.includes(name))) {
      it(`counts a ${type} handler on ${event}`, () => {
        assert.deepEqual(guardWith(event, [type]), []);
      });
    }
  }

  it("calls an approval stale when only an unsupported handler is left", () => {
    const both = { ...MODULE, ...settingsHook("PreCompact", [complete.agent]) };
    assertOneFailure(
      failuresOf({ ui: { [HOOKS]: both } }, approval(["PreCompact"])),
      /ui: stale approval: no PreCompact settings hook is left/,
    );
  });

  it("counts a supported handler beside an unsupported one", () => {
    assert.deepEqual(guardWith("PreCompact", ["prompt", "command"]), []);
  });
});

describe("background command handlers are no guard", () => {
  const NO_GUARD = /guardrails: no settings hook on a guard event is left/;
  const guardedBy = (...handlers) =>
    failuresOf({ guardrails: { [HOOKS]: settingsHook("Stop", handlers) } });

  for (const field of ["async", "asyncRewake"]) {
    const background = { ...COMMAND, [field]: true };
    it(`counts no command handler with ${field}: true`, () => {
      assertOneFailure(guardedBy(background), NO_GUARD);
    });
    it(`counts a command handler with ${field}: false`, () => {
      assert.deepEqual(guardedBy({ ...COMMAND, [field]: false }), []);
    });
    it(`counts a blocking handler beside one with ${field}: true`, () => {
      assert.deepEqual(guardedBy(background, COMMAND), []);
    });
    it(`counts an http handler with ${field}: true, a field only command handlers have`, () => {
      assert.deepEqual(guardedBy({ type: "http", url: "https://example.com", [field]: true }), []);
    });
    it(`leaves an unlisted plugin alone whose only hook has ${field}: true`, () => {
      assert.deepEqual(failuresOf({ audit: { [HOOKS]: settingsHook("Stop", [background]) } }), []);
    });
    it(`calls an approval stale when the hook left has ${field}: true`, () => {
      const both = { ...MODULE, ...settingsHook("Stop", [background]) };
      assertOneFailure(
        failuresOf({ ui: { [HOOKS]: both } }, approval(["Stop"])),
        /ui: stale approval: no Stop settings hook is left/,
      );
    });
  }
});

describe("mods beside settings guards", () => {
  for (const event of ["PreToolUse", "Stop"]) {
    const both = { [HOOKS]: { ...MODULE, ...settingsHook(event) } };
    it(`fails a mod beside an unreviewed ${event} settings hook`, () => {
      assertOneFailure(
        failuresOf({ ui: both }),
        new RegExp(`add "${event}" to mods\\.ui\\.settingsGuards`),
      );
    });
    it(`passes a reviewed ${event}`, () => {
      assert.deepEqual(failuresOf({ ui: both }, approval([event])), []);
    });
  }
});

describe("bundled files", () => {
  const bundle = (entry) => ({
    "scripts/plugin-bundles.d/hooks.txt": `${entry}\n`,
    "lib/hooks.json": MODULE,
  });
  const plain = { [MANIFEST]: { name: "plain" } };

  it("finds a mod that only a bundle supplies", () => {
    const root = treeOf({ plain }, bundle("lib/hooks.json plugins/plain/hooks/hooks.json"));
    assert.deepEqual(modPlugins(readPluginTree(root)), ["plain"]);
  });

  it("fails a guard plugin that a bundle turns into a mod", () => {
    const guard = { [MANIFEST]: { hooks: "./hooks/extra.json" }, [HOOKS]: GUARD_HOOK };
    const root = treeOf(
      { guardrails: guard },
      bundle("lib/hooks.json plugins/guardrails/hooks/extra.json"),
    );
    assertOneFailure(failuresAt(root), /guardrails: a guard plugin may not declare `modules`/);
  });
});

describe("files the gate refuses to read", () => {
  const named = (hooks) => ({ ui: { [MANIFEST]: { hooks } } });
  const linked = (target, link, plugins = { ui: { "hooks/keep": "" } }) => {
    const root = treeOf(plugins, { "secret.json": SECRET, "outside/hooks.json": SECRET });
    symlinkSync(join(root, target), join(root, "plugins", link));
    return root;
  };
  const secretAt = (hooks) => treeOf(named(hooks), { "secret.json": SECRET });

  const refused = [
    ["a path above the plugin", secretAt("../../secret.json"), /lies outside the plugin directory/],
    [
      "a path that climbs out of a folder inside the plugin",
      secretAt(["./hooks", "..", "..", "..", "secret.json"].join("/")),
      /lies outside the plugin directory/,
    ],
    ["an absolute path", secretAt("/etc/passwd"), /lies outside the plugin directory/],
    ["a Windows drive path", secretAt("C:/secret.json"), /lies outside the plugin directory/],
    [
      "a Windows drive path with backslashes",
      secretAt("C:\\secret.json"),
      /lies outside the plugin directory/,
    ],
    [
      "a Windows share",
      secretAt("\\\\server\\share\\secret.json"),
      /lies outside the plugin directory/,
    ],
    [
      "a climb with backslashes",
      secretAt("..\\..\\secret.json"),
      /lies outside the plugin directory/,
    ],
    [
      "an escape spelled through the plugin root",
      secretAt(`\${CLAUDE_PLUGIN_ROOT}/../../secret.json`),
      /lies outside the plugin directory/,
    ],
    ["a linked hooks file", linked("secret.json", `ui/${HOOKS}`), /through a symbolic link/],
    ["a linked hooks folder", linked("outside", "ui/hooks", { ui: {} }), /through a symbolic link/],
    ["a dangling hooks link", linked("nowhere", `ui/${HOOKS}`), /through a symbolic link/],
    ["a linked plugin", linked("outside", "linked"), /plugins\/linked is a symbolic link/],
    ["a directory", treeOf({ ui: { [`${HOOKS}/keep`]: "" } }), /not a regular file/],
    ["a named file that is missing", treeOf(named("./hooks/missing.json")), /does not exist/],
    ["a file that is not JSON", treeOf({ ui: { [HOOKS]: SECRET } }), /it is not valid JSON; make/],
  ];
  for (const [label, root, reason] of refused) {
    it(`refuses ${label} and quotes none of its content`, () => {
      const failures = failuresAt(root);
      assert.equal(failures.length, 1, failures.join("\n"));
      assert.match(failures[0], reason);
      assert.equal(failures[0].includes(SECRET), false);
    });
  }
});

describe("declarations", () => {
  it("fails an approval for a plugin that ships no mod", () => {
    assertOneFailure(
      failuresOf({ ui: {} }, approval()),
      /ui: stale approval: the plugin declares no mod/,
    );
  });

  it("fails a hooks file whose modules is a string", () => {
    assertOneFailure(
      failuresOf({ ui: { [HOOKS]: { modules: "./register.ts" } } }),
      /`modules` is not a list of paths/,
    );
  });

  it("resolves module paths from the file that declares them", () => {
    const tree = readPluginTree(treeOf({ ui: { [HOOKS]: MODULE } }));
    assert.deepEqual(tree.get("ui").modules, [{ file: HOOKS, path: "hooks/register.ts" }]);
  });
});

describe("marketplace entries", () => {
  const entry = { name: "ui", source: "./plugins/ui" };
  const failuresWith = (marketplace) =>
    marketplaceFailures(treeOf({}, { [MARKETPLACE]: marketplace }));

  for (const [label, hooks] of [
    ["an inline hooks.modules object", MODULE],
    ["a hooks path string", "./hooks/extra.json"],
    ["an inline guard hook", GUARD_HOOK],
    ["a null hooks field", null],
  ]) {
    it(`fails an entry with ${label}`, () => {
      assertOneFailure(
        failuresWith({
          plugins: [
            { name: "clean", source: "./plugins/clean" },
            { ...entry, hooks },
          ],
        }),
        /marketplace\.json: entry "ui" has a `hooks` field.*move it to the plugin's hooks\/hooks\.json/,
      );
    });
  }

  it("names an entry without a name by its position", () => {
    const failures = failuresWith({ plugins: [entry, { hooks: MODULE }] });
    assert.equal(failures.length, 2, failures.join("\n"));
    assert.match(failures[0], /entry 1 has a `source`/);
    assert.match(failures[1], /entry 1 has a `hooks`/);
  });

  it("passes entries without a hooks field", () => {
    assert.deepEqual(failuresWith({ plugins: [entry] }), []);
  });

  const subdir = pinTo(release.published);
  for (const [label, source] of [
    ["its own directory", "./plugins/ui"],
    ["its own directory without ./", "plugins/ui"],
  ]) {
    it(`passes an entry whose source is ${label}`, () => {
      assert.deepEqual(failuresWith({ plugins: [{ name: "ui", source }] }), []);
    });
  }

  const foreign = [
    ["a directory outside plugins", "./extras/ui"],
    ["another plugin", "./plugins/guardrails"],
    ["a path that climbs", "./plugins/../extras/ui"],
    ["a path above the repository", "../plugins/ui"],
    ["the repository itself", "."],
    ["nothing", undefined],
    ["a git-subdir of another path", { ...subdir, path: "extras/ui" }],
    ["a git-subdir without a path", { ...subdir, path: undefined }],
    ["a git-subdir of another repository", { ...subdir, url: "https://example.com/x.git" }],
    ["a git-subdir at another ref", { ...subdir, ref: "main" }],
    ["an archive", { source: "archive", url: "https://example.com/ui.zip", path: "plugins/ui" }],
    ["another object type", { ...subdir, source: "github" }],
    ["a list", ["./plugins/ui"]],
  ];
  for (const [label, source] of foreign) {
    it(`fails an entry whose source is ${label}`, () => {
      assertOneFailure(
        failuresWith({ plugins: [{ name: "ui", source }] }),
        /entry "ui" has a `source` that does not resolve to plugins\/<its name>/,
      );
    });
  }

  it("fails an entry whose name climbs out of plugins, though its source matches", () => {
    assertOneFailure(
      failuresWith({ plugins: [{ name: "../extras", source: "./plugins/../extras" }] }),
      /does not resolve/,
    );
  });

  it("passes a repository without a marketplace", () => {
    assert.deepEqual(marketplaceFailures(treeOf({})), []);
  });

  for (const [label, marketplace] of [
    ["no plugins", {}],
    ["plugins that is no list", { plugins: { ui: { hooks: MODULE } } }],
    ["an entry that is no object", { plugins: [entry, "ui"] }],
    ["null as its content", "null"],
  ]) {
    it(`fails a marketplace with ${label}`, () => {
      assertOneFailure(failuresWith(marketplace), /`plugins` is not a list of objects/);
    });
  }

  const linked = (target, link) => {
    const root = treeOf({}, { "outside/marketplace.json": SECRET, "secret.json": SECRET });
    mkdirSync(dirname(join(root, link)), { recursive: true });
    symlinkSync(join(root, target), join(root, link));
    return root;
  };
  const escaping = () => {
    const root = treeOf({});
    symlinkSync(join(linked("secret.json", "link"), "outside"), join(root, ".claude-plugin"));
    return root;
  };
  for (const [label, root, reason] of [
    ["malformed JSON", treeOf({}, { [MARKETPLACE]: SECRET }), /it is not valid JSON/],
    ["a directory", treeOf({}, { [`${MARKETPLACE}/keep`]: "" }), /not a regular file/],
    ["a linked file", linked("secret.json", MARKETPLACE), /through a symbolic link/],
    ["a dangling link", linked("nowhere", MARKETPLACE), /through a symbolic link/],
    ["a linked folder", linked("outside", ".claude-plugin"), /through a symbolic link/],
    ["a folder linked from outside the repository", escaping(), /through a symbolic link/],
  ]) {
    it(`refuses ${label} and quotes none of its content`, () => {
      const failures = marketplaceFailures(root);
      assertOneFailure(failures, reason);
      assert.equal(failures[0].includes(SECRET), false);
    });
  }
});

describe("git-subdir pins", () => {
  const ABSENT = "0".repeat(40);
  const FETCH = /git fetch origin dist:refs\/remotes\/origin\/dist/;
  const failuresPinning = (root, sha) =>
    marketplaceFailures(pinnedIn(root, sha), { allowRemoteFetch: false });

  for (const [label, sha] of [
    ["no sha", undefined],
    ["a short sha", release.published.slice(0, 12)],
    ["an uppercase sha", "A".repeat(40)],
    ["a sha that is not hex", "g".repeat(40)],
    ["a sha with a trailing newline", `${release.published}\n`],
    ["a sha that is no string", [release.published]],
  ]) {
    it(`fails an entry with ${label}`, () => {
      assertOneFailure(
        failuresPinning(release.root, sha),
        /entry "ui" .*`sha`.*40-character lowercase hex .* on dist/,
      );
    });
  }

  it("passes a commit of the local dist branch that holds the plugin", () => {
    assert.deepEqual(failuresPinning(release.root, release.published), []);
  });

  it("passes a commit of the remote-tracking dist ref that holds the plugin", () => {
    const { root, published } = releaseTree();
    git(root, "update-ref", "refs/remotes/origin/dist", "refs/heads/dist");
    git(root, "update-ref", "-d", "refs/heads/dist");
    assert.deepEqual(failuresPinning(root, published), []);
  });

  describe("with both origin/dist and a local dist branch", () => {
    const diverged = (ahead, behind) => {
      const { root, published } = releaseTree();
      const newer = git(root, "commit-tree", `${published}^{tree}`, "-p", published, "-m", "newer");
      git(root, "update-ref", ahead, newer);
      git(root, "update-ref", behind, published);
      return failuresPinning(root, newer);
    };

    it("passes a commit only origin/dist holds", () => {
      assert.deepEqual(diverged("refs/remotes/origin/dist", "refs/heads/dist"), []);
    });

    it("fails a commit only the local branch holds, because origin/dist is read first", () => {
      assertOneFailure(
        diverged("refs/heads/dist", "refs/remotes/origin/dist"),
        /not reachable from dist/,
      );
    });
  });

  for (const [label, sha] of [
    ["of main", release.unreviewed],
    ["that does not exist", ABSENT],
  ]) {
    it(`fails a commit ${label}`, () => {
      const failures = failuresPinning(release.root, sha);
      assertOneFailure(failures, new RegExp(`entry "ui" .*${sha}.* not reachable from dist; pin`));
      assert.match(failures[0], FETCH);
    });
  }

  for (const [label, sha] of [
    ["without the plugin", release.withoutPlugin],
    ["where the plugin is a file", release.withPluginFile],
  ]) {
    it(`fails a dist commit ${label}`, () => {
      assertOneFailure(
        failuresPinning(release.root, sha),
        new RegExp(`entry "ui" .*${sha}.* no directory plugins/ui; pin`),
      );
    });
  }

  it("names the unshallow command when the local dist history is cut off", () => {
    const root = join(scratch, "shallow");
    git(scratch, "clone", "--quiet", "--depth=1", "--branch=dist", `file://${release.root}`, root);
    assertOneFailure(
      failuresPinning(root, release.published),
      /history is shallow.*git fetch --unshallow origin dist/,
    );
  });

  it("fails a repository without a dist ref and names the fetch", () => {
    const { root, unreviewed } = gitTree();
    assertOneFailure(marketplaceFailures(pinnedIn(root, unreviewed)), FETCH);
  });

  it("fetches from no origin but the marketplace repository", () => {
    const { root } = gitTree();
    git(root, "remote", "add", "origin", release.root);
    assertOneFailure(marketplaceFailures(pinnedIn(root, release.published)), FETCH);
  });

  it("reads no repository above the checked directory", () => {
    const nested = join(release.root, "nested");
    write(nested, { "plugins/ui/keep": "" });
    assertOneFailure(failuresPinning(nested, release.published), /not the top of .*git repository/);
  });

  it("reads no repository that an inherited GIT_DIR names", () => {
    process.env.GIT_DIR = join(release.root, ".git");
    try {
      const root = treeOf({});
      assertOneFailure(failuresPinning(root, release.published), /not the top of .*git repository/);
    } finally {
      delete process.env.GIT_DIR;
    }
  });

  for (const [label, script, cause] of [
    ["cannot start", undefined, /git could not inspect the checked directory: ENOENT;/],
    ["is killed", "kill -KILL $$", /: git terminated by signal SIGKILL;/],
  ]) {
    it(`names the cause when git ${label}, not a missing repository`, () => {
      const bin = mkdtempSync(join(scratch, "bin-"));
      if (script) writeFileSync(join(bin, "git"), `#!/bin/sh\n${script}\n`, { mode: 0o755 });
      const root = pinnedIn(treeOf({}), release.published);
      const { PATH } = process.env;
      process.env.PATH = bin;
      try {
        const failures = marketplaceFailures(root, { allowRemoteFetch: false });
        assertOneFailure(failures, cause);
        assert.doesNotMatch(failures[0], /not the top of/);
      } finally {
        process.env.PATH = PATH;
      }
    });
  }

  it("runs no git for a marketplace without pins", () => {
    const root = treeOf({}, { [MARKETPLACE]: { plugins: [{ name: "ui", source: "plugins/ui" }] } });
    const { PATH } = process.env;
    process.env.PATH = "";
    try {
      assert.deepEqual(marketplaceFailures(root), []);
    } finally {
      process.env.PATH = PATH;
    }
  });
});

describe("git-subdir pins in a check-affected.sh --uncommitted snapshot", () => {
  const RUNTIME_IMPORT =
    /^(?:import|export)\s+(?!type\b)(?:[^"';]*?\bfrom\s+)?["'](\.{1,2}\/[^"']+)["']/gm;
  const runtimeFilesOf = (entry) => {
    const files = new Set([entry]);
    for (const file of files) {
      const source = readFileSync(join(repositoryRoot, file), "utf8");
      for (const [, specifier] of source.matchAll(RUNTIME_IMPORT))
        files.add(join(dirname(file), specifier));
    }
    return files;
  };
  const gateFiles = runtimeFilesOf(CLI);
  const withGate = (checkout) => {
    for (const file of gateFiles) {
      const target = join(checkout, file);
      mkdirSync(dirname(target), { recursive: true });
      copyFileSync(join(repositoryRoot, file), target);
    }
  };
  const main = releaseTree();
  const worktree = join(scratch, "worktree");
  git(main.root, "worktree", "add", "--quiet", "--detach", worktree, "main");
  withGate(main.root);
  withGate(worktree);
  const other = releaseTree();

  const snapshotOf = ({ root, unreviewed }, sha) => {
    const snapshot = mkdtempSync(join(scratch, "snapshot-"));
    git(snapshot, "init", "--quiet", "--template=");
    write(snapshot, {
      ".git/objects/info/alternates": `${snapshot}/gone\n${join(root, ".git/objects")}\n`,
    });
    git(snapshot, "checkout", "--quiet", "--detach", unreviewed);
    return pinnedIn(snapshot, sha);
  };
  const check = (validator, snapshot) => runOffline(join(validator, CLI), ...withPolicy(snapshot));

  for (const [label, validator] of [
    ["the validator's checkout", main.root],
    ["the validator's linked worktree", worktree],
  ]) {
    it(`passes a published commit in a snapshot of ${label}`, () => {
      assertClean(check(validator, snapshotOf(main, main.published)));
    });

    it(`fails an unreviewed commit in a snapshot of ${label}`, () => {
      assertOneViolation(
        check(validator, snapshotOf(main, main.unreviewed)),
        /entry "ui" .* not reachable from dist/,
      );
    });
  }

  it("lends no dist to a snapshot of another repository", () => {
    assertOneViolation(
      check(main.root, snapshotOf(other, main.published)),
      /the checkout has no dist ref/,
    );
  });

  it("lends no dist to a repository without alternates", () => {
    const { root } = gitTree();
    assertOneViolation(
      check(main.root, pinnedIn(root, main.published)),
      /the checkout has no dist ref/,
    );
  });

  it("lends no dist to a snapshot that has its own origin", () => {
    const snapshot = snapshotOf(main, main.published);
    git(snapshot, "remote", "add", "origin", other.root);
    assertOneViolation(check(main.root, snapshot), /the checkout has no dist ref/);
  });
});

describe("git-subdir pins in a checkout without dist history", () => {
  const temp = join(scratch, "temp");
  let config;
  let server;
  let fetches;
  let outages;
  beforeEach(() => {
    fetches = 0;
    outages = 0;
  });

  before(async () => {
    git(release.root, "update-server-info");
    server = createServer(({ url }, response) => {
      if (url.includes("/info/refs")) {
        fetches += 1;
        if (fetches <= outages) return response.writeHead(503).end();
      }
      try {
        const { pathname } = new URL(url, "http://localhost");
        response.end(readFileSync(join(release.root, ".git", pathname)));
      } catch {
        response.writeHead(404).end();
      }
    });
    await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
    config = join(scratch, "gitconfig");
    writeFileSync(
      config,
      `[url "http://127.0.0.1:${server.address().port}/"]\n\tinsteadOf = ${REPOSITORY}.git\n`,
    );
    mkdirSync(temp);
  });
  after(() => server.close());

  const ownCheckout = () => {
    const { root } = gitTree();
    git(root, "remote", "add", "origin", REPOSITORY);
    return root;
  };
  const shallowCheckout = () => {
    const root = mkdtempSync(join(scratch, "shallow-"));
    git(root, "clone", "--quiet", "--depth=1", "--branch=dist", `file://${release.root}`, ".");
    git(root, "remote", "set-url", "origin", REPOSITORY);
    return root;
  };
  const envFor = ({ offline = false, gitConfig = config }) => {
    const env = {
      ...process.env,
      GIT_CONFIG_GLOBAL: gitConfig,
      NO_PROXY: "127.0.0.1",
      TMPDIR: temp,
    };
    delete env.MOD_GATE_OFFLINE;
    return offline ? { ...env, MOD_GATE_OFFLINE: "1" } : env;
  };
  const check = async (root, sha, options = {}) => {
    const refs = git(root, "for-each-ref");
    const child = spawn(process.execPath, [cli, ...withPolicy(pinnedIn(root, sha))], {
      env: envFor(options),
      timeout: 60_000,
    });
    const result = { stdout: "", stderr: "" };
    for (const stream of ["stdout", "stderr"])
      child[stream].setEncoding("utf8").on("data", (chunk) => {
        result[stream] += chunk;
      });
    child.on("error", (error) => {
      result.error = error;
    });
    await new Promise((resolve) => {
      child.on("close", (status, signal) => resolve(Object.assign(result, { status, signal })));
    });
    assert.equal(git(root, "for-each-ref"), refs);
    assert.deepEqual(readdirSync(temp), []);
    return result;
  };

  for (const [label, checkout] of [
    ["no dist ref", ownCheckout],
    ["a shallow dist", shallowCheckout],
  ]) {
    it(`passes a published commit with ${label}, leaving refs and temp files alone`, async () => {
      assertClean(await check(checkout(), release.published));
      assert.equal(fetches, 1);
    });

    it(`fails an unreviewed commit with ${label}`, async () => {
      const result = await check(checkout(), release.unreviewed);
      assertOneViolation(result, /not reachable from dist/);
      assert.doesNotMatch(result.stderr, /cannot be checked|fetching .* failed/);
      assert.equal(fetches, 1);
    });

    it(`fails with ${label} under MOD_GATE_OFFLINE=1`, async () => {
      assertOneViolation(
        await check(checkout(), release.published, { offline: true }),
        /git fetch (--unshallow )?origin dist/,
      );
      assert.equal(fetches, 0);
    });
  }

  it("passes when the second fetch succeeds", async () => {
    outages = 1;
    assertClean(await check(ownCheckout(), release.published));
    assert.equal(fetches, 2);
  });

  for (const [label, checkout] of [
    ["no dist ref", ownCheckout],
    ["a shallow dist", shallowCheckout],
  ]) {
    it(`fails with ${label} after two failed fetches and gives the cause`, async () => {
      outages = Number.POSITIVE_INFINITY;
      assertOneViolation(
        await check(checkout(), release.published),
        /git fetch (--unshallow )?origin dist.*fetching .* failed: fatal: .*503/,
      );
      assert.equal(fetches, 2);
    });
  }

  it("prints no secret of the URL a failed fetch used", async () => {
    const gitConfig = join(scratch, "gone");
    const url = `http://user:${SECRET}@127.0.0.1:1/${SECRET}/`;
    writeFileSync(gitConfig, `[url "${url}"]\n\tinsteadOf = ${REPOSITORY}.git\n`);
    const result = await check(ownCheckout(), release.published, { gitConfig });
    assertOneViolation(result, /failed: fatal: unable to access <url>/);
    assert.equal(result.stderr.includes(SECRET), false);
  });
});

describe("check-mod-declarations.mjs", () => {
  const run = (...args) => runOffline(cli, ...args);
  const revParse = (...args) =>
    spawnSync("git", ["-C", repositoryRoot, "rev-parse", ...args], { encoding: "utf8" });
  const hasDist =
    revParse("--is-shallow-repository").stdout?.trim() === "false" &&
    ["refs/remotes/origin/dist", "refs/heads/dist"].some(
      (ref) => revParse("--verify", "--quiet", ref).status === 0,
    );

  it("finds no declaration failure in this repository", () => {
    assert.deepEqual(declarationFailures(readPluginTree(repositoryRoot), livePolicy), []);
  });

  it("passes this repository", { skip: !hasDist && "no complete dist history here" }, () => {
    assertClean(run(repositoryRoot, policyFile));
  });

  it("passes a repository whose local dist holds the pinned commit", () => {
    const { root, published } = releaseTree();
    assertClean(run(...withPolicy(pinnedIn(root, published))));
  });

  it("exits 1 on a violation and still lists the mods", () => {
    const { status, stdout, stderr } = run(treeOf({ guardrails: { [HOOKS]: MODULE } }), policyFile);
    assert.equal(status, 1);
    assert.equal(stdout, "guardrails\n");
    assert.match(stderr, /guardrails: a guard plugin may not declare/);
  });

  it("exits 1 on a marketplace entry with hooks", () => {
    const entry = { name: "ui", source: "./plugins/ui", hooks: MODULE };
    const root = treeOf({}, { [MARKETPLACE]: { plugins: [entry] } });
    const { status, stderr } = run(root, policyFile);
    assert.equal(status, 1);
    assert.match(stderr, /entry "ui" has a `hooks` field/);
  });

  it("exits 2 when the policy cannot be read", () => {
    const root = treeOf({});
    assert.equal(run(root, join(root, "missing.json")).status, 2);
  });
});
