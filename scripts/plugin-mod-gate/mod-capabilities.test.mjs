import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, it } from "node:test";

import { checkCapabilities } from "./mod-capabilities.mjs";
import { loadPolicy, parsePolicy } from "./mod-policy.mjs";

const livePolicy = loadPolicy(new URL("./mod-policy.json", import.meta.url));
const readReports = (name) =>
  JSON.parse(
    readFileSync(new URL(`../fixtures/plugin-mod-gate/${name}.json`, import.meta.url), "utf8"),
  ).reports;
const shipped = readReports("shipped-mods");
const probes = readReports("probe-mods");

const DECLARED = {
  modules: [{ file: "hooks/hooks.json", path: "hooks/register.ts" }],
  settingsEvents: new Set(),
  problems: [],
};
const UNDECLARED = { modules: [], settingsEvents: new Set(), problems: [] };

const NO_HOSTS = { named: [], unread: [] };

function reportOf({ calls = [], events = ["session.start"], hosts = NO_HOSTS } = {}) {
  return {
    success: true,
    manifest: {
      file: "/checkout/plugins/probe/.claude-plugin/plugin.json",
      errors: [],
      warnings: [],
      modules: [],
    },
    contents: [
      {
        file: "/checkout/plugins/probe/hooks/hooks.json",
        errors: [],
        warnings: [],
        modules: [
          {
            module: "./register.ts",
            uses: { calls, events, hosts },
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
      mods: {
        probe: { calls: [], hooks: [], hosts: [], settingsGuards: [], reason: "test", ...approval },
      },
    }),
  );
}

const check = (report, { policy = livePolicy, declared = DECLARED } = {}) =>
  checkCapabilities({ plugin: "probe", declared, report, policy });

describe("shipped mods", () => {
  it("covers the seven shipped mods", () => {
    assert.equal(Object.keys(shipped).length, 7);
  });

  for (const [plugin, report] of Object.entries(shipped)) {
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
    ["model.complete", "network egress"],
    ["model.fork", "network egress"],
    ["agent.spawn", "network egress"],
    ["session.send", "network egress"],
    ["telemetry.log", "network egress"],
    ["tool.call", "tool-call or policy decision override"],
    ["agent.call", "tool-call or policy decision override"],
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
    "config.set",
    "prompt.submit",
    "session.compact",
    "plugin.register",
    "classic.PreToolUse",
    "classic.Stop",
    "classic.UserPromptSubmit",
    "classic.*",
    "audio.play",
    "model.complete",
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

describe("captured probe mods", () => {
  const rejected = {
    "audio-named-host": ['add "sounds.example.com" to mods.probe.hosts'],
    "audio-unresolved-host": ['add "unresolved:audio.play" to mods.probe.hosts'],
    "http-fetch": [
      'add "http.fetch" to mods.probe.calls',
      'add "api.example.com" to mods.probe.hosts',
    ],
    "model-complete": ['add "model.complete" to mods.probe.calls'],
    "stop-guard": ['add "classic.Stop" to mods.probe.hooks'],
  };
  for (const [name, fixes] of Object.entries(rejected)) {
    it(`rejects ${name} and names each fix`, () => {
      const { failures } = check(probes[name]);
      assert.equal(failures.length, fixes.length, failures.join("\n"));
      for (const [index, fix] of fixes.entries())
        assert.ok(failures[index].includes(fix), failures[index]);
    });
  }

  it("passes audio.play of the plugin's own file", () => {
    assert.deepEqual(check(probes["audio-own-file"]).failures, []);
  });

  it("rejects a module that validate could not load", () => {
    const { failures } = check(probes["broken-import"]);
    assert.match(failures.join("\n"), /no valid provides\.modules/);
  });

  it("passes an approved host and rejects one nothing reaches any more", () => {
    const policy = policyApproving({ hosts: ["sounds.example.com"] });
    assert.deepEqual(check(probes["audio-named-host"], { policy }).failures, []);
    const { failures } = check(probes["audio-own-file"], { policy });
    assert.equal(failures.length, 1);
    assert.match(failures[0], /stale approval.*sounds\.example\.com.*mods\.probe\.hosts/);
  });
});

describe("guard plugins", () => {
  for (const plugin of livePolicy.guardPlugins) {
    it(`rejects a mod only the report shows in ${plugin}, though it uses nothing restricted`, () => {
      const { isMod, failures } = checkCapabilities({
        plugin,
        declared: UNDECLARED,
        report: probes["audio-own-file"],
        policy: livePolicy,
      });
      assert.equal(isMod, true);
      assert.equal(failures.length, 1);
      assert.match(failures[0], /a guard plugin may not ship a mod; remove the module/);
    });
  }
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
  const UNREADABLE_USES = /lacks a readable uses\.calls/;
  const edited = (edit) => {
    const report = reportOf();
    edit(report);
    return report;
  };
  const withModule = (edit) => edited((report) => edit(report.contents[0].modules[0]));
  const unreadable = [
    ["no JSON", null, /returned no JSON report/],
    ["a JSON array", [], /returned no JSON report/],
    ["an empty object", {}, /no valid success/],
    ["no success", edited((report) => delete report.success), /no valid success/],
    ["a success that is not a boolean", { ...reportOf(), success: "true" }, /no valid success/],
    ["success false with nothing listed", { ...reportOf(), success: false }, /did not succeed/],
    [
      "success false with an error listed",
      edited((report) => {
        report.success = false;
        report.contents[0].errors = [{ path: "modules", message: "bad" }];
        report.contents[0].warnings = [{ path: "icon", message: "none" }];
      }),
      /did not succeed; fix the errors/,
    ],
    ["provides null", { ...reportOf(), provides: null }, /no valid provides\.modules/],
    [
      "a provided module without a path",
      { ...reportOf(), provides: { modules: [{}] } },
      /no valid provides\.modules/,
    ],
    [
      "a module provides leaves out",
      { ...reportOf(), provides: { modules: [] } },
      /leaves it out of provides\.modules/,
    ],
    [
      "contents of another shape",
      { ...reportOf(), contents: {} },
      /no valid manifest and contents/,
    ],
    [
      "a file entry without errors",
      edited((report) => delete report.contents[0].errors),
      /no valid manifest and contents/,
    ],
    [
      "a module that failed to load",
      edited((report) => {
        report.contents[0].modules = null;
      }),
      /lists no capabilities for hooks\/register\.ts/,
    ],
    ["no uses", withModule((entry) => delete entry.uses), UNREADABLE_USES],
    ["no uses.calls", withModule((entry) => delete entry.uses.calls), UNREADABLE_USES],
    ["no uses.events", withModule((entry) => delete entry.uses.events), UNREADABLE_USES],
    ["no uses.hosts", withModule((entry) => delete entry.uses.hosts), UNREADABLE_USES],
    ["no hooks", withModule((entry) => delete entry.hooks), UNREADABLE_USES],
    [
      "calls of another shape",
      withModule((entry) => {
        entry.uses.calls = [{ name: "http.fetch" }];
      }),
      UNREADABLE_USES,
    ],
    ...["$.process.run", "process", "process.run()", "process run", "process.run.now"].map(
      (name) => [`the malformed call name ${name}`, reportOf({ calls: [name] }), UNREADABLE_USES],
    ),
    ...["$.tool.call", "tool", "tool.c*", "!!tool.call"].map((name) => [
      `the malformed event name ${name}`,
      reportOf({ events: [name] }),
      UNREADABLE_USES,
    ]),
  ];
  for (const [label, report, message] of unreadable) {
    it(`fails a mod plugin on ${label}`, () => {
      const { failures } = check(report);
      assert.ok(failures.length > 0);
      assert.match(failures.join("\n"), message);
    });
  }

  it("leaves a run that failed on warnings alone to the exemption check", () => {
    const report = edited((draft) => {
      draft.success = false;
      draft.contents[0].warnings = [{ path: "icon", message: "none" }];
    });
    assert.deepEqual(check(report).failures, []);
  });

  it("tells how to get a report when there is none", () => {
    assert.match(
      check(null).failures.join("\n"),
      /run `claude plugin validate --json --strict plugins\/probe`, then fix what it prints or update/,
    );
  });

  it("fails a mod plugin whose hooks file cannot be read", () => {
    const declared = { ...UNDECLARED, problems: ["hooks/hooks.json cannot be read"] };
    assert.match(check(null, { declared }).failures[0], /hooks\/hooks\.json cannot be read/);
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
