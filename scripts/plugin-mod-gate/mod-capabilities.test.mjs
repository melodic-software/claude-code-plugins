import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  check,
  DECLARED,
  livePolicy,
  probeDir,
  probes,
  reportOf,
  shipped,
  UNDECLARED,
} from "../fixtures/plugin-mod-gate/reports.mjs";
import { checkCapabilities } from "./mod-capabilities.mjs";
import { parsePolicy } from "./mod-policy.mjs";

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

const recapture = (plugin, failures) =>
  `${failures.join("\n")}\nThis test reads a capture, not the plugin. If the uses of ${plugin} changed, first recapture reports.${plugin} in scripts/fixtures/plugin-mod-gate/shipped-mods.json with the "command" recorded in that file, keeping its /checkout paths.`;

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
      const result = checkCapabilities({
        plugin,
        pluginDir: `/checkout/plugins/${plugin}`,
        declared,
        report,
        policy: livePolicy,
      });
      assert.deepEqual(result.failures, [], recapture(plugin, result.failures));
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
    ["prompt.submit", "model turn"],
    ["command.run", "model turn"],
    ["session.compact", "model turn"],
    ["tool.call", "tool-call or policy decision override"],
    ["agent.call", "tool-call or policy decision override"],
    ["env.set", "tool-call or policy decision override"],
    ["env.delete", "tool-call or policy decision override"],
    ["config.set", "tool-call or policy decision override"],
    ["settings.write", "tool-call or policy decision override"],
    ["plugin.register", "tool-call or policy decision override"],
    ["vcs.isolate", "tool-call or policy decision override"],
    ["fs.write", "file mutation"],
    ["fs.rename", "file mutation"],
    ["fs.remove", "file mutation"],
    ["fs.copy", "file mutation"],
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
    "session.append",
    "session.compact",
    "engine.create",
    "plugin.register",
    "classic.PreToolUse",
    "classic.Stop",
    "classic.UserPromptSubmit",
    "classic.*",
    "audio.play",
    "model.complete",
    "http.fetch",
    "process.spawn",
    "fs.write",
    "fs.rename",
    "fs.remove",
    "fs.copy",
    "fs.*",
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
      calls: ["ui.toast", "tool.register", "tool.list", "settings.read", "fs.read", "fs.stat"],
      events: ["ui.render", "session.start", "turn.complete"],
    });
    assert.deepEqual(check(report).failures, []);
  });
});

describe("unclassified capabilities fail closed", () => {
  const FIX =
    "classify it under restricted or unrestricted in scripts/plugin-mod-gate/mod-policy.json";
  const only = (uses, policy) => {
    const { failures, approved } = check(reportOf(uses), { policy });
    assert.equal(failures.length, 1, failures.join("\n"));
    assert.deepEqual(approved, []);
    return failures[0];
  };

  for (const kind of ["calls", "hooks"]) {
    it(`passes every unrestricted name in ${kind} with no policy entry`, () => {
      const names = livePolicy.unrestricted[kind];
      const report = reportOf(kind === "calls" ? { calls: names } : { events: names });
      assert.deepEqual(check(report).failures, []);
    });
  }

  for (const name of ["future.exfiltrate", "ui.addedLater", "tool.describe"]) {
    it(`rejects an unknown $.${name} call`, () => {
      assert.ok(only({ calls: [name] }).includes(`unclassified call $.${name}: ${FIX}`));
    });
  }

  for (const name of [
    "future.override",
    "ui.addedLater",
    "tool.describe",
    "ui.*",
    "!*",
    "classic.PostToolUse",
  ]) {
    it(`rejects an unknown hook on ${name}`, () => {
      assert.ok(only({ events: [name] }).includes(`unclassified hook ${name}: ${FIX}`));
    });
  }

  it("rejects an unknown call beside an approved one", () => {
    const policy = policyApproving({ calls: ["process.run"] });
    assert.match(only({ calls: ["process.run", "future.exfiltrate"] }, policy), /future/);
  });

  it("lets a listed namespace cover its names", () => {
    const policy = structuredClone(livePolicy);
    policy.unrestricted.calls.push("future.*");
    const report = reportOf({ calls: ["future.read"] });
    assert.deepEqual(check(report, { policy: parsePolicy(JSON.stringify(policy)) }).failures, []);
  });
});

describe("captured probe mods", () => {
  const checkProbe = (name, policy) => check(probes[name], { policy, pluginDir: probeDir(name) });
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
      const { failures } = checkProbe(name);
      assert.equal(failures.length, fixes.length, failures.join("\n"));
      for (const [index, fix] of fixes.entries())
        assert.ok(failures[index].includes(fix), failures[index]);
    });
  }

  it("passes audio.play of the plugin's own file", () => {
    assert.deepEqual(checkProbe("audio-own-file").failures, []);
  });

  it("rejects a module that validate could not load", () => {
    const { failures } = checkProbe("broken-import");
    assert.match(failures.join("\n"), /no valid provides\.modules/);
  });

  it("passes an approved host and rejects one nothing reaches any more", () => {
    const policy = policyApproving({ hosts: ["sounds.example.com"] });
    assert.deepEqual(checkProbe("audio-named-host", policy).failures, []);
    const { failures } = checkProbe("audio-own-file", policy);
    assert.equal(failures.length, 1);
    assert.match(failures[0], /stale approval.*sounds\.example\.com.*mods\.probe\.hosts/);
  });
});

describe("model turns: a call starts one, a hook only hears it", () => {
  const MODEL_TURN = "model turn";

  it("pins the shipped mods that can start one", () => {
    const { calls } = livePolicy.restricted.find(({ capability }) => capability === MODEL_TURN);
    const starting = Object.entries(livePolicy.mods).map(([plugin, approval]) => [
      plugin,
      approval.calls.filter((name) => calls.includes(name)),
    ]);
    assert.deepEqual(Object.fromEntries(starting.filter(([, names]) => names.length)), {
      "context-usage": ["command.run"],
      "rate-limits": ["command.run"],
      "session-flow": ["prompt.submit"],
    });
  });

  for (const [plugin, name] of [
    ["session-flow", "prompt.submit"],
    ["context-usage", "command.run"],
    ["rate-limits", "command.run"],
  ]) {
    it(`rejects the ${name} call of ${plugin} without its approval, though its hooks are approved`, () => {
      const policy = structuredClone(livePolicy);
      policy.mods[plugin].calls = policy.mods[plugin].calls.filter((call) => call !== name);
      const report = shipped[plugin];
      const { failures } = checkCapabilities({
        plugin,
        pluginDir: `/checkout/plugins/${plugin}`,
        declared: UNDECLARED,
        report,
        policy,
      });
      assert.equal(failures.length, 1, failures.join("\n"));
      assert.ok(failures[0].includes(`calls $.${name} (${MODEL_TURN})`), failures[0]);
    });
  }

  it("does not let an approved prompt.submit hook cover the call", () => {
    const policy = policyApproving({ hooks: ["prompt.submit"] });
    const hookOnly = reportOf({ events: ["prompt.submit"] });
    assert.deepEqual(check(hookOnly, { policy }).failures, []);
    const both = reportOf({ calls: ["prompt.submit"], events: ["prompt.submit"] });
    const { failures } = check(both, { policy });
    assert.equal(failures.length, 1);
    assert.match(failures[0], /add "prompt\.submit" to mods\.probe\.calls/);
  });

  it("does not let an approved prompt.submit call cover the hook", () => {
    const policy = policyApproving({ calls: ["prompt.submit"] });
    assert.deepEqual(check(reportOf({ calls: ["prompt.submit"] }), { policy }).failures, []);
    const both = reportOf({ calls: ["prompt.submit"], events: ["prompt.submit"] });
    const { failures } = check(both, { policy });
    assert.equal(failures.length, 1);
    assert.match(failures[0], /add "prompt\.submit" to mods\.probe\.hooks/);
  });

  it("restricts the command.run call but not the hook that answers a mod's own command", () => {
    assert.deepEqual(check(reportOf({ events: ["command.run"] })).failures, []);
    const { failures } = check(reportOf({ calls: ["command.run"], events: ["command.run"] }));
    assert.equal(failures.length, 1);
    assert.match(failures[0], /add "command\.run" to mods\.probe\.calls/);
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
    ["no unrestricted", (policy) => delete policy.unrestricted, /unrestricted must be an object/],
    ...["calls", "hooks"].flatMap((kind) => {
      const set = (value) => (policy) => {
        policy.unrestricted[kind] = value;
      };
      return [
        [`no unrestricted ${kind}`, set(undefined), /must be a list of names/],
        [`empty unrestricted ${kind}`, set([]), /must list at least one name/],
        [`an unrestricted * in ${kind}`, set(["*"]), /neither noun\.method nor noun\.\*/],
        [`a negated unrestricted name in ${kind}`, set(["!ui.*"]), /neither noun\.method/],
        [`a restricted name in unrestricted ${kind}`, set(["http.fetch"]), /also restricted/],
        [`a partly restricted namespace in ${kind}`, set(["fs.*"]), /also restricted/],
      ];
    }),
    [
      "an unrestricted hook on a settings guard event",
      (policy) => policy.unrestricted.hooks.push("classic.Stop"),
      /also restricted/,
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
