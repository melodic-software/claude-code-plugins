import assert from "node:assert/strict";
import { test } from "node:test";
import { PlanError, plan } from "./plan.mjs";

const profile = (name, { plugins = [], optional = [], exclude = [], hideSkills = [], keepsAlwaysOn = true } = {}) => ({
  name,
  description: `${name} profile`,
  keepsAlwaysOn,
  plugins: new Set(plugins),
  optional: new Set(optional),
  exclude: new Set(exclude),
  hideSkills: new Set(hideSkills),
});

const NONE = { hooks: false, mod: false, mcp: false, lsp: false };
const installed = (...entries) =>
  new Map(
    entries.map((e) => (typeof e === "string" ? [e, { id: e, dependsOn: [], ships: NONE }] : [e.id, { dependsOn: [], ships: NONE, ...e }])),
  );

const catalog = (alwaysOn, ...profiles) => ({ alwaysOn, profiles: new Map(profiles.map((p) => [p.name, p])) });

const run = ({ always = profile("always-on"), build = profile("build"), inventory, layers = {}, target = "folder" }) =>
  plan({ catalog: catalog(always, build), profile: "build", inventory, layers, target });

test("AC1: the desired set is always-on plus members plus installed optional members, and every other governed plugin is written off", () => {
  const result = run({
    always: profile("always-on", { plugins: ["guard@m"], optional: ["fmt@m", "lint@m"] }),
    build: profile("build", { plugins: ["impl@m"] }),
    inventory: installed("guard@m", "impl@m", "fmt@m", "extra@m"),
  });
  assert.deepEqual(result.writes, { "guard@m": true, "impl@m": true, "fmt@m": true, "extra@m": false });
  assert.deepEqual(result.missing, [{ id: "lint@m", optional: true, install: "claude plugin install lint@m" }]);
});

test("AC1: a member that is not installed is named with its install command and not written", () => {
  const result = run({ build: profile("build", { plugins: ["impl@m", "gone@m"] }), inventory: installed("impl@m") });
  assert.deepEqual(result.writes, { "impl@m": true });
  assert.deepEqual(result.missing, [{ id: "gone@m", optional: false, install: "claude plugin install gone@m" }]);
});

test("AC1: a dependency of a desired plugin is desired too, through every level of dependency", () => {
  const result = run({
    build: profile("build", { plugins: ["impl@m"] }),
    inventory: installed({ id: "impl@m", dependsOn: ["lib@m"] }, { id: "lib@m", dependsOn: ["base@m"] }, "base@m", "other@m"),
  });
  assert.deepEqual(result.writes, { "impl@m": true, "lib@m": true, "base@m": true, "other@m": false });
  assert.deepEqual(result.dependenciesOff, [], "a dependency apply writes on is never reported as left off");
});

test("AC16: plugins of a marketplace the profile does not name are listed untouched and never written", () => {
  const result = run({ build: profile("build", { plugins: ["impl@m"] }), inventory: installed("impl@m", "third@vendor") });
  assert.deepEqual(result.writes, { "impl@m": true });
  assert.deepEqual(result.untouched, ["third@vendor"]);
});

test("a member's installed dependency from a marketplace the profile does not name is reported when it is off, and never written", () => {
  const inventory = installed({ id: "impl@m", dependsOn: ["dep@vendor"] }, "dep@vendor");
  const build = profile("build", { plugins: ["impl@m"] });
  const off = run({ build, inventory, layers: { user: { enabledPlugins: { "dep@vendor": false } } } });
  assert.deepEqual(off.dependenciesOff, [{ id: "dep@vendor", neededBy: ["impl@m"], offAt: "user" }]);
  assert.deepEqual(off.writes, { "impl@m": true });
  assert.deepEqual(off.untouched, ["dep@vendor"]);
  assert.deepEqual(run({ build, inventory }).dependenciesOff, [{ id: "dep@vendor", neededBy: ["impl@m"], offAt: null }], "no entry anywhere is off");
  const local = run({ build, inventory, layers: { user: { enabledPlugins: { "dep@vendor": true } }, local: { enabledPlugins: { "dep@vendor": false } } } });
  assert.deepEqual(local.dependenciesOff, [{ id: "dep@vendor", neededBy: ["impl@m"], offAt: "local" }], "the level that decides is named");
  const repository = run({ build, inventory, layers: { user: { enabledPlugins: { "dep@vendor": true } }, project: { enabledPlugins: { "dep@vendor": false } } } });
  assert.deepEqual(repository.dependenciesOff, [{ id: "dep@vendor", neededBy: ["impl@m"], offAt: "project" }]);
  const managed = run({ build, inventory, layers: { managed: { enabledPlugins: { "dep@vendor": false } }, local: { enabledPlugins: { "dep@vendor": true } } } });
  assert.deepEqual(managed.dependenciesOff, [{ id: "dep@vendor", neededBy: ["impl@m"], offAt: "managed" }]);
  const on = run({ build, inventory, layers: { user: { enabledPlugins: { "dep@vendor": true } } } });
  assert.deepEqual(on.dependenciesOff, []);
});

test("an off dependency reached through a left-alone plugin that is on is reported with the plugin that needs it", () => {
  const result = run({
    build: profile("build", { plugins: ["impl@m"] }),
    inventory: installed({ id: "impl@m", dependsOn: ["mid@vendor"] }, { id: "mid@vendor", dependsOn: ["leaf@vendor"] }, "leaf@vendor"),
    layers: { user: { enabledPlugins: { "mid@vendor": true, "leaf@vendor": false } } },
  });
  assert.deepEqual(result.dependenciesOff, [{ id: "leaf@vendor", neededBy: ["mid@vendor"], offAt: "user" }]);
});

test("an off left-alone dependency and the off dependency it needs are both reported, since turning on the first needs the second", () => {
  const result = run({
    build: profile("build", { plugins: ["impl@m"] }),
    inventory: installed({ id: "impl@m", dependsOn: ["mid@vendor"] }, { id: "mid@vendor", dependsOn: ["leaf@vendor"] }, "leaf@vendor"),
    layers: { user: { enabledPlugins: { "mid@vendor": false, "leaf@vendor": false } } },
  });
  assert.deepEqual(result.dependenciesOff, [
    { id: "mid@vendor", neededBy: ["impl@m"], offAt: "user" },
    { id: "leaf@vendor", neededBy: ["mid@vendor"], offAt: "user" },
  ]);
});

test("an off dependency several members need is reported once, naming each of them in order", () => {
  const result = run({
    build: profile("build", { plugins: ["a@m", "b@m"] }),
    inventory: installed({ id: "a@m", dependsOn: ["dep@vendor"] }, { id: "b@m", dependsOn: ["dep@vendor"] }, "dep@vendor"),
    layers: { user: { enabledPlugins: { "dep@vendor": false } } },
  });
  assert.deepEqual(result.dependenciesOff, [{ id: "dep@vendor", neededBy: ["a@m", "b@m"], offAt: "user" }]);
});

test("an off dependency of a member that stays off is not reported", () => {
  const result = run({
    build: profile("build", { plugins: ["impl@m", "held@m"] }),
    inventory: installed({ id: "impl@m", dependsOn: ["dep@vendor"] }, { id: "held@m", dependsOn: ["dep@vendor"] }, "dep@vendor"),
    layers: { project: { enabledPlugins: { "held@m": false } }, user: { enabledPlugins: { "dep@vendor": false } } },
  });
  assert.deepEqual(result.pinned, [{ id: "held@m", by: "repository", value: false }]);
  assert.deepEqual(result.dependenciesOff, [{ id: "dep@vendor", neededBy: ["impl@m"], offAt: "user" }]);
});

test("a member's dependency that is not installed is reported only as missing", () => {
  const result = run({ build: profile("build", { plugins: ["impl@m"] }), inventory: installed({ id: "impl@m", dependsOn: ["dep@vendor"] }) });
  assert.deepEqual(result.dependenciesOff, []);
  assert.deepEqual(result.missing, [{ id: "dep@vendor", optional: false, install: "claude plugin install dep@vendor" }]);
});

test("AC17: a plugin the repository enables stays on and unmentioned; one the profile excludes is written off", () => {
  const result = run({
    build: profile("build", { plugins: ["impl@m"], exclude: ["toy@m"] }),
    inventory: installed("impl@m", "repo@m", "toy@m"),
    layers: { project: { enabledPlugins: { "repo@m": true, "toy@m": true } } },
  });
  assert.deepEqual(result.writes, { "impl@m": true, "toy@m": false });
});

test("a committed false wins over a member and is reported", () => {
  const result = run({
    build: profile("build", { plugins: ["impl@m", "held@m"] }),
    inventory: installed("impl@m", "held@m"),
    layers: { project: { enabledPlugins: { "held@m": false } } },
  });
  assert.deepEqual(result.writes, { "impl@m": true });
  assert.deepEqual(result.pinned, [{ id: "held@m", by: "repository", value: false }]);
});

test("AC18: a managed entry pins its plugin, which is reported and left alone", () => {
  const result = run({
    build: profile("build", { plugins: ["impl@m"] }),
    inventory: installed("impl@m", "forced@m"),
    layers: { managed: { enabledPlugins: { "forced@m": true } } },
  });
  assert.deepEqual(result.writes, { "impl@m": true });
  assert.deepEqual(result.pinned, [{ id: "forced@m", by: "managed", value: true }]);
});

test("AC18: for the initial profile the folder's own entries pin their plugins", () => {
  const result = run({
    target: "initial",
    build: profile("build", { plugins: ["impl@m"] }),
    inventory: installed("impl@m", "local@m"),
    layers: { local: { enabledPlugins: { "local@m": true } } },
  });
  assert.deepEqual(result.writes, { "impl@m": true });
  assert.deepEqual(result.pinned, [{ id: "local@m", by: "folder", value: true }]);
});

test("AC18: a folder entry is no pin when the target is the folder itself", () => {
  const result = run({
    build: profile("build", { plugins: ["impl@m"] }),
    inventory: installed("impl@m", "old@m"),
    layers: { local: { enabledPlugins: { "old@m": true } } },
  });
  assert.deepEqual(result.writes, { "impl@m": true, "old@m": false });
  assert.deepEqual(result.pinned, []);
});

test("AC23: hidden skills from always-on and the profile are written as skillOverrides off", () => {
  const result = run({
    always: profile("always-on", { hideSkills: ["legacy"] }),
    build: profile("build", { hideSkills: ["deploy"] }),
    inventory: installed(),
  });
  assert.deepEqual(result.skillWrites, { legacy: "off", deploy: "off" });
});

test("AC24: a profile that excludes an always-on member is rejected", () => {
  assert.throws(
    () =>
      run({
        always: profile("always-on", { plugins: ["guard@m"] }),
        build: profile("build", { exclude: ["guard@m"] }),
        inventory: installed("guard@m"),
      }),
    PlanError,
  );
});

test("AC24: a profile that excludes an always-on optional member is rejected", () => {
  assert.throws(
    () =>
      run({
        always: profile("always-on", { plugins: ["guard@m"], optional: ["spell@m"] }),
        build: profile("build", { exclude: ["spell@m"] }),
        inventory: installed("guard@m", "spell@m"),
      }),
    PlanError,
  );
});

test("#17038: a profile with always_on false plans its own plugins alone and names the always-on members it writes off", () => {
  const result = run({
    always: profile("always-on", { plugins: ["guard@m", "switch@m"], optional: ["fmt@m"], hideSkills: ["legacy"] }),
    build: profile("build", { plugins: ["switch@m"], keepsAlwaysOn: false }),
    inventory: installed("guard@m", "switch@m", "fmt@m", "extra@m"),
  });
  assert.deepEqual(result.writes, { "guard@m": false, "switch@m": true, "fmt@m": false, "extra@m": false });
  assert.deepEqual(result.alwaysOnOff, ["guard@m", "fmt@m"]);
  assert.deepEqual(result.skillWrites, {});
});

test("#17038: a profile with always_on false may exclude an always-on member", () => {
  const result = run({
    always: profile("always-on", { plugins: ["guard@m"] }),
    build: profile("build", { plugins: ["impl@m"], exclude: ["guard@m"], keepsAlwaysOn: false }),
    inventory: installed("guard@m", "impl@m"),
  });
  assert.deepEqual(result.writes, { "guard@m": false, "impl@m": true });
});

test("#17038: a profile with always_on false writes off an always-on member of a marketplace only always-on names", () => {
  const result = run({
    always: profile("always-on", { plugins: ["switch@m"], optional: ["fmt@other"] }),
    build: profile("build", { plugins: ["switch@m"], keepsAlwaysOn: false }),
    inventory: installed("switch@m", "fmt@other", "third@vendor"),
  });
  assert.deepEqual(result.writes, { "switch@m": true, "fmt@other": false });
  assert.deepEqual(result.alwaysOnOff, ["fmt@other"]);
  assert.deepEqual(result.untouched, ["third@vendor"]);
});

test("#17038: an always-on member that stays on under always_on false is named with why: the profile, a managed pin, or the repository", () => {
  const always = profile("always-on", { plugins: ["guard@m", "listed@m", "pinned@m", "repo@m", "off@m"] });
  const build = profile("build", { plugins: ["listed@m"], keepsAlwaysOn: false });
  const result = run({
    always,
    build,
    inventory: installed("guard@m", "listed@m", "pinned@m", "repo@m", "off@m"),
    layers: { managed: { enabledPlugins: { "pinned@m": true } }, project: { enabledPlugins: { "repo@m": true } } },
  });
  assert.deepEqual(result.alwaysOnOff, ["guard@m", "off@m"]);
  assert.deepEqual(result.alwaysOnKept, [
    { id: "listed@m", by: "profile" },
    { id: "pinned@m", by: "managed" },
    { id: "repo@m", by: "repository" },
  ]);
});

test("a profile that keeps always-on names no always-on member as written off", () => {
  const result = run({ always: profile("always-on", { plugins: ["guard@m"] }), inventory: installed("guard@m") });
  assert.deepEqual(result.alwaysOnOff, []);
});

test("an unknown profile name is rejected", () => {
  assert.throws(() => plan({ catalog: catalog(profile("always-on")), profile: "nope", inventory: installed(), layers: {}, target: "folder" }), PlanError);
});

test("enabled and disabled name only the plugins whose effective state changes, with the hook and server plugins among them", () => {
  const result = run({
    build: profile("build", { plugins: ["impl@m", "srv@m", "on@m"] }),
    inventory: installed(
      "impl@m",
      { id: "srv@m", ships: { ...NONE, mcp: true } },
      "on@m",
      { id: "hooky@m", ships: { ...NONE, hooks: true } },
      "idle@m",
    ),
    layers: { user: { enabledPlugins: { "on@m": true, "hooky@m": true } } },
  });
  assert.deepEqual(result.enabled, ["impl@m", "srv@m"]);
  assert.deepEqual(result.disabled, ["hooky@m"]);
  assert.deepEqual(result.mcpOrLspOn, ["srv@m"]);
  assert.deepEqual(result.hookPluginsOff, ["hooky@m"]);
});

test("#18314: an added plugin and its dependencies are switched on, even when the profile excludes it or names no plugin of its marketplace, and nothing else changes", () => {
  const inventory = installed("impl@m", "off@m", "toy@m", { id: "gadget@vendor", dependsOn: ["gizmo@vendor"] }, "gizmo@vendor", "third@vendor");
  const build = profile("build", { plugins: ["impl@m"], exclude: ["toy@m"] });
  const without = plan({ catalog: catalog(profile("always-on"), build), profile: "build", inventory, layers: {}, target: "session" });
  const added = plan({ catalog: catalog(profile("always-on"), build), profile: "build", inventory, layers: {}, target: "session", add: ["gadget@vendor", "toy@m"] });
  assert.deepEqual(without.writes, { "impl@m": true, "off@m": false, "toy@m": false });
  assert.deepEqual(added.writes, { "impl@m": true, "off@m": false, "toy@m": true, "gadget@vendor": true, "gizmo@vendor": true });
  assert.deepEqual(added.untouched, ["third@vendor"]);
  assert.deepEqual(added.dependenciesOff, [], "an added plugin's dependency is written on, not reported as left off");
});
