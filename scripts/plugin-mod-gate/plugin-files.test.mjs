import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, posix, win32 } from "node:path";
import { after, describe, it } from "node:test";

import { bundledPlugins, isInside, pluginFiles } from "./plugin-files.mjs";

const scratch = mkdtempSync(join(tmpdir(), "plugin-files-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

describe("isInside", () => {
  const ROOT = String.raw`C:\repo\plugins\ui`;
  const windows = [
    [String.raw`C:\repo\plugins\ui\hooks\hooks.json`, true],
    [String.raw`c:\Repo\plugins\UI\hooks\hooks.json`, true],
    ["C:/repo/plugins/ui/hooks/hooks.json", true],
    [String.raw`C:\repo\plugins\ui\..hidden\hooks.json`, true],
    [ROOT, false],
    [String.raw`C:\repo\plugins`, false],
    [String.raw`C:\repo\plugins\ui-other\hooks.json`, false],
    [String.raw`C:\repo\plugins\ui\..\other\hooks.json`, false],
    [String.raw`D:\repo\plugins\ui\hooks\hooks.json`, false],
    [String.raw`\\server\share\hooks.json`, false],
  ];
  for (const [target, expected] of windows) {
    it(`says ${expected} for ${target} under Windows rules`, () => {
      assert.equal(isInside(ROOT, target, win32), expected);
    });
  }

  it("does not take a longer sibling name for the root under POSIX rules", () => {
    assert.equal(isInside("/repo/ui", "/repo/ui-other/hooks.json", posix), false);
    assert.equal(isInside("/repo/ui", "/repo/ui/hooks/hooks.json", posix), true);
  });
});

describe("readJson", () => {
  const plugin = join(scratch, "ui");
  mkdirSync(join(plugin, "hooks"), { recursive: true });
  mkdirSync(join(scratch, "outside"));
  writeFileSync(join(plugin, "hooks", "hooks.json"), "{}");
  writeFileSync(join(scratch, "outside", "hooks.json"), "{}");
  symlinkSync(join(scratch, "outside"), join(plugin, "out"));
  symlinkSync(join(plugin, "hooks"), join(plugin, "in"));

  for (const file of [
    "C:/hooks/hooks.json",
    "C:hooks.json",
    String.raw`C:\hooks\hooks.json`,
    String.raw`\\server\share\hooks.json`,
    "//server/share/hooks.json",
    String.raw`hooks\hooks.json`,
    String.raw`..\..\hooks.json`,
    "../outside/hooks.json",
  ]) {
    it(`refuses ${file} before it reaches the disk, on every platform`, () => {
      assert.throws(() => pluginFiles(plugin).readJson(file), /lies outside the plugin directory/);
    });
  }

  it("says when a linked folder leaves the plugin", () => {
    assert.throws(
      () => pluginFiles(plugin).readJson("out/hooks.json"),
      /symbolic link that leaves the plugin directory/,
    );
  });

  it("refuses a linked folder that stays inside too", () => {
    assert.throws(() => pluginFiles(plugin).readJson("in/hooks.json"), /symbolic link$/);
  });

  it("reads a file of a plugin whose own path runs through a link", () => {
    symlinkSync(scratch, join(scratch, "link"));
    assert.deepEqual(pluginFiles(join(scratch, "link", "ui")).readJson("hooks/hooks.json"), {});
  });
});

describe("bundledPlugins", () => {
  for (const manifest of [
    "plugin-bundles.txt",
    "plugin-bundles.d/hooks.txt",
    "shared-copies.txt",
  ]) {
    it(`names the plugins ${manifest} supplies files to`, () => {
      const root = mkdtempSync(join(scratch, "bundles-"));
      mkdirSync(join(root, "scripts", "plugin-bundles.d"), { recursive: true });
      const file = join(root, "scripts", manifest);
      writeFileSync(file, "# none\n");
      assert.deepEqual(bundledPlugins(root), []);
      writeFileSync(file, "lib/hooks.json plugins/ui/hooks/hooks.json\n");
      assert.deepEqual(bundledPlugins(root), ["ui"]);
    });
  }
});
