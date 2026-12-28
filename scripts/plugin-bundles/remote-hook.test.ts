import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

test("a published hook fetches before assembly, preserves stdin and reuses its assembled script", (t) => {
  const consumer = fs.mkdtempSync(path.join(os.tmpdir(), "remote-hook-"));
  t.after(() => fs.rmSync(consumer, { recursive: true, force: true }));
  const root = path.join(consumer, ".git/info/lefthook-remotes/plugins");
  const checkout = path.resolve(import.meta.dirname, "../..");
  const wrapper = ".lefthook/commit-msg/guardrails-commit-msg-convention.sh";
  const hooks = "plugins/guardrails/git-hooks";
  const entry = "commit-msg-convention.sh";
  const source = ".shared-files/home";
  const alias = "lib/check.sh";
  const write = (name: string, text: string) => {
    const file = path.join(root, name);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, text);
  };
  for (const file of [
    wrapper,
    ".lefthook/remote-entry.sh",
    "scripts/prepare-shared-files.sh",
    "scripts/plugin-bundles",
  ]) {
    fs.cpSync(path.join(checkout, file), path.join(root, file), { recursive: true });
  }
  write(".git/HEAD", "1234567890abcdef1234567890abcdef12345678\n");
  write(`${hooks}/entries.json`, "{}");
  write("package.json", JSON.stringify({ imports: { [`#${alias}`]: `./${source}/check.sh` } }));
  write(
    "scripts/plugin-bundles.txt",
    `${source}/entry.sh ${hooks}/${entry}\n${alias} ${hooks}/check.sh\n`,
  );
  const launcher = "shared-files.mjs";
  const message = "hook input";
  const run = () =>
    spawnSync("sh", [path.join(root, wrapper)], {
      cwd: consumer,
      env: {
        ...process.env,
        GIT_DIR: ".git",
        GIT_INDEX_FILE: "consumer-index",
        CHECKS_NO_BYPASS: "1",
      },
      input: message,
      encoding: "utf8",
    });
  const fail = "process.exit(1);";
  write(launcher, fail);
  const blocked = run();
  assert.equal(blocked.status, 1);
  assert.match(blocked.stderr, /Could not fetch shared plugin files/u);
  write(
    launcher,
    `
    import fs from "node:fs";
    if (process.env.GIT_DIR || process.env.GIT_INDEX_FILE) process.exit(2);
    fs.mkdirSync("${source}", { recursive: true });
    fs.writeFileSync("${source}/entry.sh", 'sh "$(dirname "$0")/check.sh"');
    fs.writeFileSync("${source}/check.sh", "cat");
  `,
  );
  const cold = run();
  assert.equal(cold.status, 0, cold.stderr);
  assert.equal(cold.stdout, message);
  write(launcher, fail);
  const warm = run();
  assert.equal(warm.status, 0, warm.stderr);
  assert.equal(warm.stdout, message);
});

test("a changed import replaces the link this repository made, but no other file", (t) => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "link-library-"));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const alias = "lib/check.sh";
  const link = (source: string) => {
    const file = path.join(root, ".shared-files", source);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, source);
    const imports = { [`#${alias}`]: `./.shared-files/${source}` };
    fs.writeFileSync(path.join(root, "package.json"), JSON.stringify({ imports }));
    const script = path.join(import.meta.dirname, "link-library.ts");
    return spawnSync(process.execPath, [script], { cwd: root, encoding: "utf8" });
  };
  spawnSync("git", ["init", "-q", root]);
  fs.writeFileSync(path.join(root, ".gitignore"), `/${alias}\n`);
  for (const source of ["old/check.sh", "new/check.sh", "new/check.sh"]) {
    const { status, stderr } = link(source);
    assert.equal(status, 0, stderr);
    assert.equal(fs.readFileSync(path.join(root, alias), "utf8"), source);
  }
  fs.rmSync(path.join(root, alias));
  fs.writeFileSync(path.join(root, ".gitignore"), "");
  fs.writeFileSync(path.join(root, alias), "mine");
  const refused = link("new/check.sh");
  assert.equal(refused.status, 1);
  assert.match(refused.stderr, /Move the existing file aside/u);
  assert.equal(fs.readFileSync(path.join(root, alias), "utf8"), "mine");
});
