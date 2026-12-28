import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, describe, it } from "node:test";

import {
  check,
  probeDir,
  probes,
  reportOf,
  UNDECLARED,
} from "../fixtures/plugin-mod-gate/reports.mjs";

describe("reports the gate cannot read", () => {
  const UNREADABLE_USES = /lacks a readable uses\.calls/;
  const OTHER_PATH = /about another path than probe's \.claude-plugin\/plugin\.json/;
  const PLUGIN_MANIFEST = ".claude-plugin/plugin.json";
  const otherManifest = `${probeDir("stop-guard")}/${PLUGIN_MANIFEST}`;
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
    ["no strict", edited((report) => delete report.strict), /no valid strict: true/],
    ["strict false", { ...reportOf(), strict: false }, /no valid strict: true/],
    ["a strict that is not a boolean", { ...reportOf(), strict: "true" }, /no valid strict: true/],
    ["no target", edited((report) => delete report.target), /no valid target/],
    ["a target that is no path", { ...reportOf(), target: null }, /no valid target/],
    ["the target of another plugin", { ...reportOf(), target: otherManifest }, OTHER_PATH],
    ["a relative target", { ...reportOf(), target: PLUGIN_MANIFEST }, OTHER_PATH],
    [
      "the manifest of another plugin",
      edited((report) => {
        report.manifest.file = otherManifest;
      }),
      OTHER_PATH,
    ],
    ["the whole report of another plugin", probes["stop-guard"], OTHER_PATH],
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

describe("the plugin a report is about", () => {
  const scratch = mkdtempSync(join(tmpdir(), "mod-report-"));
  after(() => rmSync(scratch, { recursive: true, force: true }));
  const real = join(scratch, "real");
  for (const plugin of ["ui", "other"]) {
    mkdirSync(join(real, plugin, ".claude-plugin"), { recursive: true });
    writeFileSync(join(real, plugin, ".claude-plugin", "plugin.json"), "{}");
  }
  symlinkSync(real, join(scratch, "link"));
  const reportAt = (dir) => {
    const report = reportOf();
    report.target = report.manifest.file = join(dir, ".claude-plugin", "plugin.json");
    report.contents[0].file = join(dir, "hooks", "hooks.json");
    return report;
  };

  it("passes the checked directory reached by another spelling", () => {
    const pluginDir = `${join(scratch, "link", "ui")}/`;
    assert.deepEqual(check(reportAt(join(real, "ui")), { pluginDir }).failures, []);
  });

  it("fails a sibling directory", () => {
    const { failures } = check(reportAt(join(real, "other")), { pluginDir: join(real, "ui") });
    assert.equal(failures.length, 1);
    assert.match(failures[0], /about another path/);
  });
});
