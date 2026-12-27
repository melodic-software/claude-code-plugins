import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, it } from "node:test";

import { checkCapabilities } from "./mod-capabilities.mjs";
import { loadPolicy, parsePolicy } from "./mod-policy.mjs";

const livePolicy = loadPolicy(new URL("./mod-policy.json", import.meta.url));
const { reports } = JSON.parse(
  readFileSync(new URL("../fixtures/plugin-mod-gate/shipped-mods.json", import.meta.url), "utf8"),
);

const DECLARED = {
  modules: [{ file: "hooks/hooks.json", path: "hooks/register.ts" }],
  settingsEvents: new Set(),
  problems: [],
};
const UNDECLARED = { modules: [], settingsEvents: new Set(), problems: [] };

function reportOf({ calls = [], events = ["session.start"] } = {}) {
  return {
    success: true,
    manifest: { file: "/checkout/plugins/probe/.claude-plugin/plugin.json", modules: [] },
    contents: [
      {
        file: "/checkout/plugins/probe/hooks/hooks.json",
        modules: [
          {
            module: "./register.ts",
            uses: { calls, events },
            hooks: events.map((pattern) => ({ pattern })),
          },
        ],
      },
    ],
    provides: { modules: [{ path: "hooks/register.ts" }] },
  };
}

function policyApproving(approval) {
  return parsePolicy(
    JSON.stringify({
      ...livePolicy,
      mods: { probe: { calls: [], hooks: [], settingsGuards: [], reason: "test", ...approval } },
    }),
  );
}

const check = (report, { policy = livePolicy, declared = DECLARED } = {}) =>
  checkCapabilities({ plugin: "probe", declared, report, policy });

describe("shipped mods", () => {
  it("covers the seven shipped mods", () => {
    assert.equal(Object.keys(reports).length, 7);
  });

  for (const [plugin, report] of Object.entries(reports)) {
    it(`${plugin} passes the live policy`, () => {
      const declared = {
        ...DECLARED,
        modules: report.provides.modules.map(({ path }) => ({ file: "hooks/hooks.json", path })),
      };
      const result = checkCapabilities({ plugin, declared, report, policy: livePolicy });
      assert.deepEqual(result.failures, []);
      assert.equal(result.isMod, true);
    });
  }
});

describe("unapproved capabilities", () => {
  const rejectedCalls = [
    ["http.fetch", "network egress"],
    ["http.stream", "network egress"],
    ["mcp.call", "network egress"],
    ["process.run", "subprocess execution"],
    ["process.spawn", "subprocess execution"],
    ["process.open", "subprocess execution"],
    ["tool.call", "tool-call or permission override"],
  ];
  for (const [name, capability] of rejectedCalls) {
    it(`rejects a $.${name} call and names the fix`, () => {
      const { failures } = check(reportOf({ calls: [name] }));
      assert.equal(failures.length, 1);
      assert.ok(failures[0].includes(`calls $.${name} (${capability})`), failures[0]);
      assert.ok(failures[0].includes(`add "${name}" to mods.probe.calls`), failures[0]);
    });
  }

  const rejectedHooks = [
    "tool.call",
    "tool.check",
    "tool.judge",
    "tool.run",
    "tool.*",
    "*",
    "!ui.*",
    "settings.read",
    "classic.PreToolUse",
    "classic.*",
    "http.fetch",
    "process.spawn",
  ];
  for (const name of rejectedHooks) {
    it(`rejects a hook on ${name}`, () => {
      const { failures } = check(reportOf({ events: [name] }));
      assert.equal(failures.length, 1);
      assert.ok(failures[0].includes(`add "${name}" to mods.probe.hooks`), failures[0]);
    });
  }

  it("passes calls and hooks that nothing restricts, with no policy entry", () => {
    const report = reportOf({
      calls: ["ui.toast", "tool.register", "tool.list", "settings.read"],
      events: ["ui.render", "session.start", "tool.describe"],
    });
    assert.deepEqual(check(report).failures, []);
  });
});

describe("approvals", () => {
  it("passes exactly the approved capabilities", () => {
    const policy = policyApproving({ calls: ["process.run"], hooks: ["tool.call"] });
    const report = reportOf({ calls: ["process.run"], events: ["tool.call"] });
    const { failures, approved } = check(report, { policy });
    assert.deepEqual(failures, []);
    assert.deepEqual(
      approved.map(({ name }) => name),
      ["process.run", "tool.call"],
    );
  });

  it("rejects a new capability in the same namespace as an approved one", () => {
    const policy = policyApproving({ calls: ["process.run"] });
    const { failures } = check(reportOf({ calls: ["process.run", "process.spawn"] }), { policy });
    assert.equal(failures.length, 1);
    assert.match(failures[0], /process\.spawn/);
  });

  it("does not let an approved call cover a hook of the same name", () => {
    const policy = policyApproving({ calls: ["tool.call"] });
    const report = reportOf({ calls: ["tool.call"], events: ["tool.call"] });
    const { failures } = check(report, { policy });
    assert.equal(failures.length, 1);
    assert.match(failures[0], /mods\.probe\.hooks/);
  });

  it("rejects a stale approval", () => {
    const policy = policyApproving({ calls: ["process.run"] });
    const { failures } = check(reportOf(), { policy });
    assert.equal(failures.length, 1);
    assert.match(failures[0], /stale approval.*process\.run/);
  });
});

describe("reports the gate cannot read", () => {
  const withModule = (edit) => {
    const report = reportOf();
    edit(report.contents[0].modules[0]);
    return report;
  };
  const unreadable = [
    ["no JSON", null, /returned no JSON report/],
    ["a JSON array", [], /returned no JSON report/],
    ["an empty object", {}, /lists no capabilities for hooks\/register\.ts/],
    [
      "a module that failed to load",
      {
        ...reportOf(),
        contents: [{ file: "/checkout/plugins/probe/hooks/hooks.json", modules: null }],
      },
      /lists no capabilities for hooks\/register\.ts/,
    ],
    ["no uses", withModule((entry) => delete entry.uses), /lacks uses\.calls/],
    ["no uses.calls", withModule((entry) => delete entry.uses.calls), /lacks uses\.calls/],
    ["no uses.events", withModule((entry) => delete entry.uses.events), /lacks uses\.calls/],
    ["no hooks", withModule((entry) => delete entry.hooks), /lacks uses\.calls/],
    [
      "calls of another shape",
      withModule((entry) => {
        entry.uses.calls = [{ name: "http.fetch" }];
      }),
      /lacks uses\.calls/,
    ],
  ];
  for (const [label, report, message] of unreadable) {
    it(`fails a mod plugin on ${label}`, () => {
      const { failures } = check(report);
      assert.ok(failures.length > 0);
      assert.match(failures.join("\n"), message);
    });
  }

  it("fails a mod plugin whose hooks file cannot be read", () => {
    const declared = { ...UNDECLARED, problems: ["hooks/hooks.json cannot be read"] };
    assert.equal(check(null, { declared }).failures.length, 1);
  });

  it("checks a module the report lists though no file declares it", () => {
    const { failures } = check(reportOf({ calls: ["http.fetch"] }), { declared: UNDECLARED });
    assert.equal(failures.length, 1);
  });

  it("leaves a plugin without a mod to the ordinary validate path", () => {
    assert.deepEqual(check(null, { declared: UNDECLARED }), {
      isMod: false,
      failures: [],
      approved: [],
    });
  });
});

describe("parsePolicy", () => {
  const invalid = [
    [
      "an approval of something nothing restricts",
      (policy) => policy.mods.themes.calls.push("ui.toast"),
      /nothing restricts/,
    ],
    [
      "an approval for a guard plugin",
      (policy) => {
        policy.mods.guardrails = policy.mods.themes;
      },
      /guardPlugins bars/,
    ],
    [
      "an approval without a reason",
      (policy) => {
        policy.mods.themes.reason = " ";
      },
      /reason must say why/,
    ],
    [
      "an unknown key",
      (policy) => {
        policy.mods.themes.call = [];
      },
      /unknown key/,
    ],
    [
      "a policy that restricts nothing",
      (policy) => {
        policy.restricted = [];
      },
      /at least one capability/,
    ],
  ];
  for (const [label, edit, message] of invalid) {
    it(`rejects ${label}`, () => {
      const policy = structuredClone(livePolicy);
      edit(policy);
      assert.throws(() => parsePolicy(JSON.stringify(policy)), message);
    });
  }
});
