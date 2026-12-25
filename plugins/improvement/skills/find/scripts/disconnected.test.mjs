import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, realpathSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { readRecordedEcosystems, toRelPosixPath } from "./stage1-lib.mjs";
import {
  assertValidCandidateHandoff,
  createFixtureDir,
  scriptRunner,
  snapshotTree,
} from "./stage1-test-helpers.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const SCRIPT = fileURLToPath(new URL("./disconnected.mjs", import.meta.url));

const runCli = scriptRunner(SCRIPT);

test("disconnected exits 0 with status=gap on empty directory or unrecognized language files", () => {
  const fx = createFixtureDir("disconnected-gap-");
  try {
    fx.write("notes.unknownlang", "opaque content\n");
    const before = snapshotTree(fx.dir);
    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "gap");
    assert.equal(env.candidates.length, 0);
    assert.ok(env.gaps.some((g) => g.code === "language-unresolved"));
    assert.equal(snapshotTree(fx.dir), before, "must be strictly read-only");
  } finally {
    fx.cleanup();
  }
});

test("disconnected detects dark flags, permanently-on stale flags (excluding ops kill-switches), dead config/env keys, and leaks zero secret values", () => {
  const fx = createFixtureDir("disconnected-flags-env-");
  const SECRET_A = "FAKE_SECRET_VALUE_A_DO_NOT_LEAK_987654";
  const SECRET_B = "FAKE_SECRET_VALUE_B_NEVER_EMIT_XYZ123";
  try {
    fx.write(
      "config/flags.json",
      JSON.stringify(
        {
          newCheckout: false,
          legacyBannerRollout: { enabled: true, rollout: 100 },
          alwaysOnFlag: true,
          billingKillSwitch: { enabled: true, kill_switch: true },
          paymentsCircuit: { enabled: true, type: "kill-switch" },
          emergencyThrottle: { enabled: true, category: "ops" },
        },
        null,
        2,
      ),
    );
    fx.write(
      "config/flags.yaml",
      [
        "# ops kill-switch for webhook ingestion",
        "webhookIngestSafety: true",
        "oldWizardV1: true",
      ].join("\n"),
    );
    fx.write(
      ".env.example",
      [
        "ACTIVE_DB_URL=postgres://localhost/app",
        "DEAD_LEGACY_WEBHOOK_URL=https://example.invalid/hook",
        "FEATURE_DARK_EXPORT=false",
        "FEATURE_ROLLED_OUT_SEARCH=true",
        "# kill-switch for search indexing",
        "FEATURE_SEARCH_KILL_SWITCH=true",
      ].join("\n"),
    );
    fx.write(".env", [`ACTIVE_DB_URL=${SECRET_A}`, `DEAD_SECRET_TOKEN=${SECRET_B}`].join("\n"));
    fx.write(
      "config.schema.json",
      JSON.stringify(
        {
          type: "object",
          properties: {
            activeTimeoutMs: { type: "number" },
            unusedLegacyRetryLimit: { type: "number" },
          },
        },
        null,
        2,
      ),
    );
    fx.write(
      "src/app.js",
      [
        'import { formatInvoicePdf } from "./pdf.js";',
        'import { activeHelper } from "./helpers.js";',
        "",
        "export function startServer(flags, config) {",
        "  const db = process.env.ACTIVE_DB_URL;",
        "  const timeout = config.activeTimeoutMs;",
        "  if (flags.newCheckout) return 'v2';",
        "  if (flags.legacyBannerRollout) return 'banner';",
        "  if (flags.billingKillSwitch) return 'safe';",
        "  return activeHelper(db, timeout);",
        "}",
      ].join("\n"),
    );
    fx.write(
      "src/pdf.js",
      [
        "export function formatInvoicePdf(id) { return id; }",
        "export function orphanExporter(x) { return x * 2; }",
      ].join("\n"),
    );
    fx.write(
      "src/helpers.js",
      [
        "export function activeHelper(a, b) {",
        '  db.exec("INSERT INTO audit_log (msg) VALUES (?)");',
        '  db.exec("INSERT INTO active_events (msg) VALUES (?)");',
        '  db.exec("SELECT * FROM active_events");',
        "  return `${a}:${b}`;",
        "}",
        "export function testOnlyHelper() { return 42; }",
      ].join("\n"),
    );
    fx.write(
      "src/helpers.test.js",
      ['import { testOnlyHelper } from "./helpers.js";', "testOnlyHelper();"].join("\n"),
    );

    const before = snapshotTree(fx.dir);
    const startedMs = performance.now();
    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    const elapsedMs = performance.now() - startedMs;
    assert.equal(res.status, 0, res.stderr);
    assert.ok(
      elapsedMs < 5000,
      `disconnected CLI must complete in < 5s (took ${Math.round(elapsedMs)}ms)`,
    );

    assert.ok(!res.stdout.includes(SECRET_A), "must never leak secret value A");
    assert.ok(!res.stdout.includes(SECRET_B), "must never leak secret value B");
    assert.ok(!res.stderr.includes(SECRET_A), "must never leak secret value A on stderr");
    assert.ok(!res.stderr.includes(SECRET_B), "must never leak secret value B on stderr");

    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.ok(
      env.elapsed_ms < 5000,
      `disconnected envelope elapsed_ms must be < 5000 (got ${env.elapsed_ms})`,
    );
    assert.equal(env.status, "ok");

    const ids = new Set(env.candidates.map((c) => c.id));

    assert.ok(ids.has("disconnected:unused-import:src/app.js:formatInvoicePdf"));
    assert.ok(ids.has("disconnected:unreferenced-export:src/pdf.js:orphanExporter"));
    assert.ok(ids.has("disconnected:unreferenced-export:src/helpers.js:testOnlyHelper"));
    assert.ok(!ids.has("disconnected:unreferenced-export:src/helpers.js:activeHelper"));
    const testOnlyCand = env.candidates.find(
      (c) => c.id === "disconnected:unreferenced-export:src/helpers.js:testOnlyHelper",
    );
    assert.match(testOnlyCand.summary, /only referenced by tests/);

    assert.ok(ids.has("disconnected:unread-table:audit_log"));
    assert.ok(!ids.has("disconnected:unread-table:active_events"));

    assert.ok(ids.has("disconnected:dark-flag:newCheckout"));
    assert.ok(ids.has("disconnected:dark-flag:FEATURE_DARK_EXPORT"));

    assert.ok(ids.has("disconnected:stale-on-flag:legacyBannerRollout"));
    assert.ok(ids.has("disconnected:stale-on-flag:alwaysOnFlag"));
    assert.ok(ids.has("disconnected:stale-on-flag:oldWizardV1"));
    assert.ok(ids.has("disconnected:stale-on-flag:FEATURE_ROLLED_OUT_SEARCH"));

    assert.ok(!ids.has("disconnected:stale-on-flag:billingKillSwitch"));
    assert.ok(!ids.has("disconnected:stale-on-flag:paymentsCircuit"));
    assert.ok(!ids.has("disconnected:stale-on-flag:emergencyThrottle"));
    assert.ok(!ids.has("disconnected:stale-on-flag:webhookIngestSafety"));
    assert.ok(!ids.has("disconnected:stale-on-flag:FEATURE_SEARCH_KILL_SWITCH"));

    assert.ok(ids.has("disconnected:dead-config-key:DEAD_LEGACY_WEBHOOK_URL"));
    assert.ok(ids.has("disconnected:dead-config-key:DEAD_SECRET_TOKEN"));
    assert.ok(ids.has("disconnected:dead-config-key:unusedLegacyRetryLimit"));
    assert.ok(!ids.has("disconnected:dead-config-key:ACTIVE_DB_URL"));
    assert.ok(!ids.has("disconnected:dead-config-key:activeTimeoutMs"));

    assert.equal(snapshotTree(fx.dir), before, "must be strictly read-only");
  } finally {
    fx.cleanup();
  }
});

test("disconnected skips generated files and resolves Python and Go exports", () => {
  const fx = createFixtureDir("disconnected-polyglot-");
  try {
    fx.write(
      "pkg/generated.py",
      "# GENERATED from source.py. DO NOT EDIT.\ndef generated_unused_fn():\n    return 1\n",
    );
    fx.write(
      "pkg/worker.py",
      "def orphan_python_fn():\n    return 1\n\ndef used_python_fn():\n    return 2\n",
    );
    fx.write("pkg/main.py", "from pkg.worker import used_python_fn\nprint(used_python_fn())\n");
    fx.write("internal/util.go", "package util\n\nfunc UnusedExportedGo() int { return 1 }\n");

    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    const ids = new Set(env.candidates.map((c) => c.id));
    assert.ok(!ids.has("disconnected:unreferenced-export:pkg/generated.py:generated_unused_fn"));
    assert.ok(ids.has("disconnected:unreferenced-export:pkg/worker.py:orphan_python_fn"));
    assert.ok(!ids.has("disconnected:unreferenced-export:pkg/worker.py:used_python_fn"));
    assert.ok(ids.has("disconnected:unreferenced-export:internal/util.go:UnusedExportedGo"));
  } finally {
    fx.cleanup();
  }
});

test("disconnected flushes multiple object-valued flags inside a flags: section of flags.yaml", () => {
  const fx = createFixtureDir("disconnected-yaml-section-");
  try {
    fx.write(
      "flags.yaml",
      [
        "flags:",
        "  first:",
        "    enabled: false",
        "  second:",
        "    enabled: true",
        "    kill_switch: true",
        "  third:",
        "    enabled: true",
        "    rollout: 100",
      ].join("\n"),
    );
    fx.write(
      "src/app.js",
      "export function run(flags) { return flags.first && flags.second && flags.third; }\n",
    );

    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    const ids = new Set(env.candidates.map((c) => c.id));
    assert.ok(ids.has("disconnected:dark-flag:first"), "expected dark-flag candidate for first");
    assert.ok(!ids.has("disconnected:stale-on-flag:second"), "kill_switch second must be excluded");
    assert.ok(
      ids.has("disconnected:stale-on-flag:third"),
      "expected stale-on-flag candidate for third",
    );
  } finally {
    fx.cleanup();
  }
});

test("disconnected honors non-code env readers, skips third-party compose image env vars, handles import type, @generated, and ..env paths", () => {
  const fx = createFixtureDir("disconnected-regressions-");
  const SECRET_DB = "FAKE_DB_PASSWORD_SECRET_VALUE_777";
  try {
    fx.write(
      "compose.yml",
      [
        "services:",
        "  db:",
        "    image: postgres:16",
        "    environment:",
        "      POSTGRES_PASSWORD: ${DB_PASSWORD}",
        "  app:",
        "    build: .",
        "    environment:",
        "      DEAD_APP_COMPOSE_KEY: 1",
      ].join("\n"),
    );
    fx.write("prisma/schema.prisma", 'datasource db {\n  url = env("DATABASE_URL")\n}\n');
    fx.write(".env", `DB_PASSWORD=${SECRET_DB}\n`);
    fx.write(".env.example", "DATABASE_URL=postgres://localhost/db\nTRULY_DEAD_ENV_KEY=1\n");
    fx.write("src/types.ts", "export interface Foo { id: string; }\n");
    fx.write(
      "src/consumer.ts",
      'import type { Foo } from "./types.ts";\nexport function useFoo(x: Foo) { return x.id; }\n',
    );
    fx.write("src/gen.ts", "// @generated\nexport const generatedUnusedValue = 1;\n");

    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    assert.ok(!res.stdout.includes(SECRET_DB), "must never leak secret value from .env");
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    const ids = new Set(env.candidates.map((c) => c.id));

    assert.ok(
      !ids.has("disconnected:dead-config-key:POSTGRES_PASSWORD"),
      "third-party image compose env must be skipped",
    );
    assert.ok(
      !ids.has("disconnected:dead-config-key:DB_PASSWORD"),
      "compose ${DB_PASSWORD} interpolation must count as read",
    );
    assert.ok(
      !ids.has("disconnected:dead-config-key:DATABASE_URL"),
      "prisma env() read must count as read",
    );
    assert.ok(ids.has("disconnected:dead-config-key:TRULY_DEAD_ENV_KEY"));
    assert.ok(ids.has("disconnected:dead-config-key:DEAD_APP_COMPOSE_KEY"));
    assert.ok(
      !ids.has("disconnected:unused-import:src/consumer.ts:type"),
      "import type must not treat type as identifier",
    );
    assert.ok(
      !ids.has("disconnected:unreferenced-export:src/gen.ts:generatedUnusedValue"),
      "// @generated file must be skipped",
    );

    assert.equal(toRelPosixPath(fx.dir, join(fx.dir, "..env")), "..env");
    assert.throws(() => toRelPosixPath(fx.dir, join(fx.dir, "..", "outside")));
  } finally {
    fx.cleanup();
  }
});

test("disconnected ignores inner lines of multi-line quoted .env values and leaks zero secret fragments", () => {
  const fx = createFixtureDir("disconnected-multiline-env-");
  const BASE64_TAIL = "QUJDREVGR0hJSktMTU5PUA";
  const SHORT_ENTRY_TAIL = "MULTILINE_TAIL_TOKEN";
  const DOTTED_INNER_NAME = "INNER_DECLARED_NAME";
  const BACKTICK_TAIL = "BACKTICK_TAIL_LINE";
  const BACKTICK_INNER = "BACKTICK_INNER_ITEM";
  const INNER_SECRET_KEY = "INNER_FAKE_KEY";
  const INNER_SECRET_VAL = "fake_multiline_secret_payload_999";
  const SINGLE_TAIL = "WXYZABCD12345678";
  try {
    fx.write(
      ".env",
      [
        'ACTIVE_SIGNING_KEY="-----BEGIN FAKE KEY-----',
        `${INNER_SECRET_KEY}=${INNER_SECRET_VAL}`,
        `${BASE64_TAIL}==`,
        '-----END FAKE KEY-----"',
        "ACTIVE_SINGLE_CERT='first line",
        `${SINGLE_TAIL}=='`,
        'AB="first line under short name',
        `${SHORT_ENTRY_TAIL}==`,
        'last line"',
        'app.note="first line under dotted name',
        `${DOTTED_INNER_NAME}=value`,
        'last line"',
        "ACTIVE_BACKTICK_VAL=`first line under backtick",
        `${BACKTICK_TAIL}==`,
        `${BACKTICK_INNER}=value`,
        "last line`",
        "DEAD_TRAILING_KEY=placeholder",
      ].join("\n"),
    );
    fx.write(
      "src/auth.js",
      "export function loadKeys() { return [process.env.ACTIVE_SIGNING_KEY, process.env.ACTIVE_SINGLE_CERT, process.env.ACTIVE_BACKTICK_VAL]; }\n",
    );

    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const combined = `${res.stdout}\n${res.stderr}`;
    assert.ok(
      !combined.includes(BASE64_TAIL),
      "must never leak base64 tail from multi-line double-quoted .env value",
    );
    assert.ok(
      !combined.includes(SHORT_ENTRY_TAIL),
      "must never leak padded tail under short key AB",
    );
    assert.ok(
      !combined.includes(DOTTED_INNER_NAME),
      "must never leak inner declaration under dotted key app.note",
    );
    assert.ok(
      !combined.includes(BACKTICK_TAIL),
      "must never leak padded tail from backtick-quoted .env value",
    );
    assert.ok(
      !combined.includes(BACKTICK_INNER),
      "must never leak inner KEY= from backtick-quoted .env value",
    );
    assert.ok(
      !combined.includes(INNER_SECRET_KEY),
      "must never emit inner KEY= inside multi-line quoted .env value",
    );
    assert.ok(
      !combined.includes(INNER_SECRET_VAL),
      "must never leak inner value from multi-line quoted .env value",
    );
    assert.ok(
      !combined.includes(SINGLE_TAIL),
      "must never leak tail from multi-line single-quoted .env value",
    );

    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    const ids = new Set(env.candidates.map((c) => c.id));
    assert.ok(!ids.has(`disconnected:dead-config-key:${BASE64_TAIL}`));
    assert.ok(!ids.has(`disconnected:dead-config-key:${SHORT_ENTRY_TAIL}`));
    assert.ok(!ids.has(`disconnected:dead-config-key:${DOTTED_INNER_NAME}`));
    assert.ok(!ids.has(`disconnected:dead-config-key:${BACKTICK_TAIL}`));
    assert.ok(!ids.has(`disconnected:dead-config-key:${BACKTICK_INNER}`));
    assert.ok(!ids.has(`disconnected:dead-config-key:${INNER_SECRET_KEY}`));
    assert.ok(!ids.has(`disconnected:dead-config-key:${SINGLE_TAIL}`));
    assert.ok(!ids.has("disconnected:dead-config-key:ACTIVE_SIGNING_KEY"));
    assert.ok(!ids.has("disconnected:dead-config-key:ACTIVE_SINGLE_CERT"));
    assert.ok(!ids.has("disconnected:dead-config-key:ACTIVE_BACKTICK_VAL"));
    assert.ok(ids.has("disconnected:dead-config-key:DEAD_TRAILING_KEY"));
  } finally {
    fx.cleanup();
  }
});

test("disconnected ignores ASP.NET framework appsettings sections, supports $ imports, and preserves strings during comment stripping", () => {
  const fx = createFixtureDir("disconnected-edge-cases-");
  try {
    fx.write(
      "appsettings.json",
      JSON.stringify(
        {
          Logging: { LogLevel: { Default: "Information" } },
          AllowedHosts: "*",
          ConnectionStrings: { Default: "Server=localhost;" },
          UnusedCustomFeatureOption: "abc",
        },
        null,
        2,
      ),
    );
    fx.write(
      "src/s.js",
      "export const user$ = { id: 1 };\nexport function handler() { return 1; }\n",
    );
    fx.write(
      "src/routes.js",
      [
        'import $ from "jquery";',
        'import { user$, handler } from "./s.js";',
        "export function wire(app) {",
        '  app.get("/api/*", handler); /** route docs */',
        '  const cdn = "//cdn.example.com/";',
        "  return $(user$) + cdn;",
        "}",
      ].join("\n"),
    );
    fx.write("pkg/util.py", "def py_helper(x):\n    return x\n");
    fx.write(
      "pkg/use_util.py",
      'from pkg.util import py_helper\nval = "# not a comment"\nres = py_helper(val)\n',
    );

    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    const ids = new Set(env.candidates.map((c) => c.id));

    assert.ok(!ids.has("disconnected:dead-config-key:Logging"));
    assert.ok(!ids.has("disconnected:dead-config-key:AllowedHosts"));
    assert.ok(!ids.has("disconnected:dead-config-key:ConnectionStrings"));
    assert.ok(ids.has("disconnected:dead-config-key:UnusedCustomFeatureOption"));
    assert.ok(!ids.has("disconnected:unused-import:src/routes.js:$"));
    assert.ok(!ids.has("disconnected:unused-import:src/routes.js:user$"));
    assert.ok(!ids.has("disconnected:unused-import:src/routes.js:handler"));
    assert.ok(!ids.has("disconnected:unused-import:pkg/use_util.py:py_helper"));
  } finally {
    fx.cleanup();
  }
});

test("disconnected resolves non-identifier config keys and imports used on either side, and skips a kill switch", () => {
  const fx = createFixtureDir("disconnected-reads-");
  try {
    fx.write(
      "config.example.json",
      '{\n  "read-key": 1,\n  "dead-key": 2,\n  "test-key": 3,\n  "plainDead": 4\n}\n',
    );
    fx.write(
      "src/index.js",
      'const early = before;\nimport { before, after, never } from "./x.js";\nuse(after, cfg["read-key"]);\n',
    );
    fx.write("src/index.test.js", 'cfg["test-key"];\n');
    fx.write("tool.py", "early = first\nfrom m import first, second, unused\nprint(second)\n");
    fx.write("flags.json", '{\n  "opsKillSwitch": true,\n  "oldFlag": true\n}\n');
    const res = runCli(["--repo", fx.dir, "--json"]);
    assert.equal(res.status, 0, res.stderr);
    const ids = JSON.parse(res.stdout).candidates.map((c) => c.id);
    assert.deepEqual(ids, [
      "disconnected:dead-config-key:dead-key",
      "disconnected:dead-config-key:plainDead",
      "disconnected:dead-config-key:test-key",
      "disconnected:stale-on-flag:oldFlag",
      "disconnected:unused-import:src/index.js:never",
      "disconnected:unused-import:tool.py:unused",
    ]);
  } finally {
    fx.cleanup();
  }

  const badMax = runCli(["--max-files", "0"]);
  assert.deepEqual(
    [badMax.status, badMax.stderr],
    [2, 'error: --max-files "0" must be an integer between 1 and 50000\n'],
  );
  const noNow = runCli(["--now", "2026-01-01"]);
  assert.deepEqual([noNow.status, noNow.stderr], [2, 'error: unknown argument "--now"\n']);
});

test("readRecordedEcosystems names each ecosystem once, whichever layers record it", () => {
  const fx = createFixtureDir("recorded-ecosystems-");
  const standards = createFixtureDir("standards-");
  try {
    for (const name of ["python.yaml", "python.local.yaml", "bash.yaml", "copied.org.yaml"]) {
      fx.write(`docs/conventions/ecosystems/${name}`, 'globs: ["*"]\n');
    }
    for (const [name, glob] of [
      ["python", "*.py"],
      ["go", "*.go"],
      ["rust", "*.rs"],
    ]) {
      standards.write(`docs/conventions/ecosystems/${name}.org.yaml`, `globs: ["${glob}"]\n`);
    }
    fx.write("docs/conventions/source-control.yaml", "standards_repository: acme/standards\n");
    fx.write("main.go", "package main\n");
    const git = (dir, ...args) => {
      const done = spawnSync(
        "git",
        ["-C", dir, "-c", "user.name=t", "-c", "user.email=t@example.invalid", ...args],
        { encoding: "utf8" },
      );
      assert.equal(done.status, 0, done.stderr);
    };
    for (const dir of [fx.dir, standards.dir]) {
      git(dir, "init", "-q");
      git(dir, "add", "-A");
      git(dir, "commit", "-q", "--no-gpg-sign", "-m", "base");
      git(dir, "update-ref", "refs/remotes/origin/main", "HEAD");
    }
    process.env.STANDARDS_DIR = standards.dir;
    assert.deepEqual(readRecordedEcosystems(fx.dir), [
      { ecosystem: "bash", rel: "docs/conventions/ecosystems/bash.yaml" },
      { ecosystem: "go", rel: "acme/standards:docs/conventions/ecosystems/go.org.yaml" },
      { ecosystem: "python", rel: "docs/conventions/ecosystems/python.yaml" },
    ]);
    fx.write(
      "automation.json",
      JSON.stringify({
        conventions: {
          ecosystems: {
            python: { "check-cmd": "ruff check" },
            rust: { "check-cmd": "cargo clippy" },
          },
        },
      }),
    );
    assert.deepEqual(readRecordedEcosystems(fx.dir), [
      { ecosystem: "bash", rel: "docs/conventions/ecosystems/bash.yaml" },
      { ecosystem: "go", rel: "acme/standards:docs/conventions/ecosystems/go.org.yaml" },
      { ecosystem: "python", rel: "automation.json#conventions.ecosystems.python" },
      { ecosystem: "rust", rel: "automation.json#conventions.ecosystems.rust" },
    ]);
  } finally {
    delete process.env.STANDARDS_DIR;
    fx.cleanup();
    standards.cleanup();
  }
});

test("each ending of the organization record reader but 0 and 3 is named, with the fix", {
  skip: process.platform === "win32" && "a stub needs a POSIX PATH",
}, () => {
  const fx = createFixtureDir("reader's endings-");
  const stub = createFixtureDir("stub-bash-");
  const { PATH } = process.env;
  try {
    stub.write("bash", '#!/bin/sh\necho stub >&2\neval "$STUB_ENDING"\n');
    chmodSync(join(stub.dir, "bash"), 0o755);
    process.env.PATH = `${stub.dir}:${PATH}`;
    const cause = (name) =>
      `note: the organization's records were not read, so this report lacks them: bash ended with ${name}: stub. Fix: make this command exit 0 or 3: bash `;
    const endings = {
      "exit 0": "",
      "exit 3": "",
      "exit 4": "note: stub\n",
      "exit 1": cause(1),
      "exit 2": cause(2),
      "exit 127": cause(127),
      "kill -9 $$": cause("SIGKILL"),
    };
    for (const [ending, note] of Object.entries(endings)) {
      process.env.STUB_ENDING = ending;
      const { status, stderr } = runCli(["--repo", fx.dir, "--json", "--unattended"]);
      assert.equal(status, 0, stderr);
      assert.ok(note ? stderr.includes(note) : stderr === "", `${ending}: ${stderr}`);
      if (note.includes("make this command"))
        assert.ok(
          stderr.includes(` --root '${realpathSync(fx.dir).replaceAll("'", "'\\''")}'`),
          stderr,
        );
    }
  } finally {
    process.env.PATH = PATH;
    delete process.env.STUB_ENDING;
    fx.cleanup();
    stub.cleanup();
  }
});
