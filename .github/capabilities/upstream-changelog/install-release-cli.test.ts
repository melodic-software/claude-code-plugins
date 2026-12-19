// test-scope: .github/capabilities/upstream-changelog/install-release-cli.ts .github/workflows/_upstream-apply-changelog-native.yml
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import {
  installReleaseCli,
  type RunNpmCommand,
} from "./install-release-cli.ts";

test("installReleaseCli writes allowScripts package.json, installs exact version, and audits signatures", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-install-cli-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const prefixDir = path.join(dir, "claude-cli");
  const commands: RunNpmCommand[] = [];

  installReleaseCli(
    { release: "2.1.346", prefixDir },
    {
      runNpm: (command) => {
        commands.push(command);
      },
    },
  );

  assert.equal(
    readFileSync(path.join(prefixDir, "package.json"), "utf8"),
    '{"allowScripts":{"@anthropic-ai/claude-code@2.1.346":true}}\n',
  );
  assert.deepEqual(commands, [
    {
      args: [
        "install",
        "--registry=https://registry.npmjs.org/",
        "--save-exact",
        "--no-audit",
        "--no-fund",
        "--prefix",
        prefixDir,
        "@anthropic-ai/claude-code@2.1.346",
      ],
      timeoutMs: 240_000,
    },
    {
      args: [
        "audit",
        "signatures",
        "--registry=https://registry.npmjs.org/",
        "--prefix",
        prefixDir,
      ],
      timeoutMs: 120_000,
    },
  ]);
});

test("installReleaseCli rejects non-semver release strings before touching disk", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-install-bad-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  assert.throws(
    () =>
      installReleaseCli(
        { release: "2.1.346; rm -rf /", prefixDir: path.join(dir, "cli") },
        {
          runNpm: () => {
            throw new Error("should not run");
          },
        },
      ),
    /invalid release version/,
  );
});
