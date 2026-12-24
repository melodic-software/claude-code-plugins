import assert from "node:assert/strict";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { checkRuntimeFiles } from "./dependency-staleness.mjs";
import { EOL_TABLE_AS_OF, parseAuditJson } from "./dependency-staleness-parsers.mjs";
import {
  assertValidCandidateHandoff,
  createFixtureDir,
  scriptRunner,
  snapshotTree,
} from "./stage1-test-helpers.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const SCRIPT = fileURLToPath(new URL("./dependency-staleness.mjs", import.meta.url));

const runCli = scriptRunner(SCRIPT);

test("dependency-staleness exits 0 with status=gap when no manifests, runtimes, or workflows exist", () => {
  const fx = createFixtureDir("dep-stale-gap-");
  try {
    fx.write("README.md", "# empty\n");
    const before = snapshotTree(fx.dir);
    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "gap");
    assert.equal(env.candidates.length, 0);
    assert.ok(env.gaps.some((g) => g.code === "manifests-missing"));
    assert.equal(snapshotTree(fx.dir), before, "must be strictly read-only");
  } finally {
    fx.cleanup();
  }
});

test("dependency-staleness contract: valid candidate-handoff/v1, read-only, and completes in < 5s", () => {
  const fx = createFixtureDir("dep-stale-contract-");
  try {
    fx.write(".nvmrc", "18\n");
    fx.write(
      "package.json",
      JSON.stringify({ name: "contract-app", dependencies: { floatingPkg: "latest" } }),
    );
    const before = snapshotTree(fx.dir);
    const startedMs = performance.now();
    const res = runCli([
      "--repo",
      fx.dir,
      "--json",
      "--unattended",
      "--now",
      "2026-07-01T00:00:00Z",
    ]);
    const elapsedMs = performance.now() - startedMs;
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);

    assertValidCandidateHandoff(env);
    assert.ok(
      env.candidates.length > 0,
      "fixture must yield candidates so schema validation covers them",
    );
    assert.equal(snapshotTree(fx.dir), before, "must be strictly read-only");
    assert.ok(
      elapsedMs < 5000,
      `dependency-staleness CLI must complete in < 5s (took ${Math.round(elapsedMs)}ms)`,
    );
  } finally {
    fx.cleanup();
  }
});

test("dependency-staleness emits zero noise for minor/patch version differences and current runtimes", () => {
  const fx = createFixtureDir("dep-stale-clean-");
  try {
    fx.write(".nvmrc", "22\n");
    fx.write(
      "package.json",
      JSON.stringify(
        {
          name: "clean-app",
          engines: { node: ">=22" },
          dependencies: {
            express: "^4.19.2",
            zod: "^3.23.0",
          },
        },
        null,
        2,
      ),
    );
    fx.write(
      "outdated.json",
      JSON.stringify(
        {
          express: { current: "4.19.2", wanted: "4.21.1", latest: "4.21.1" },
          zod: { current: "3.23.0", wanted: "3.24.2", latest: "3.24.2" },
          oneMajorBehind: { current: "2.0.0", wanted: "2.5.0", latest: "3.1.0" },
        },
        null,
        2,
      ),
    );
    fx.write("npm-audit.json", JSON.stringify({ vulnerabilities: {} }));
    fx.write("Dockerfile", "FROM node:22-alpine\nWORKDIR /app\n");

    const before = snapshotTree(fx.dir);
    const res = runCli([
      "--repo",
      fx.dir,
      "--json",
      "--unattended",
      "--now",
      "2026-07-01T00:00:00Z",
    ]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "ok");
    assert.equal(
      env.candidates.length,
      0,
      "minor/patch differences and 1-major lag below default threshold must emit zero noise",
    );
    assert.equal(snapshotTree(fx.dir), before, "must be strictly read-only");
  } finally {
    fx.cleanup();
  }
});

test("dependency-staleness emits candidates for EOL runtimes, unpinned tags, active CVEs, and major-version lag", () => {
  const fx = createFixtureDir("dep-stale-rot-");
  try {
    fx.write(".nvmrc", "18\n");
    fx.write("go.mod", "module example.com/app\n\ngo 1.20\n");
    fx.write("pyproject.toml", '[project]\nname = "svc"\nrequires-python = "==3.8.*"\n');
    fx.write(
      "package.json",
      JSON.stringify(
        {
          name: "rot-app",
          dependencies: {
            floatingPkg: "latest",
            wildcardPkg: "*",
            cleanPkg: "^1.2.3",
          },
        },
        null,
        2,
      ),
    );
    fx.write(
      ".github/workflows/ci.yml",
      [
        "name: CI",
        "on: [push]",
        "jobs:",
        "  build:",
        "    runs-on: ubuntu-20.04",
        "    steps:",
        "      - uses: actions/checkout@main",
        "      - uses: actions/setup-node@v2",
      ].join("\n"),
    );
    fx.write(
      ".github/workflows/release.yml",
      [
        "name: Release",
        "on: [push]",
        "jobs:",
        "  rel:",
        "    runs-on: ubuntu-latest",
        "    steps:",
        "      - uses: actions/setup-node@v4",
      ].join("\n"),
    );
    fx.write("Dockerfile", "FROM ubuntu:20.04\nFROM node:latest\n");
    fx.write(
      "outdated.json",
      JSON.stringify(
        {
          ancientLib: { current: "1.4.0", latest: "4.0.0" },
          minorOnlyLib: { current: "5.1.0", latest: "5.8.9" },
        },
        null,
        2,
      ),
    );
    fx.write(
      "npm-audit.json",
      JSON.stringify({
        vulnerabilities: {
          vulnPkg: {
            severity: "critical",
            via: [{ source: "GHSA-xxxx-yyyy-zzzz", title: "Remote code execution in vulnPkg" }],
          },
          lowPkg: {
            severity: "low",
            via: [{ source: "GHSA-low", title: "Low severity note" }],
          },
        },
      }),
    );

    const before = snapshotTree(fx.dir);
    const startedMs = performance.now();
    const res = runCli([
      "--repo",
      fx.dir,
      "--json",
      "--unattended",
      "--now",
      "2026-07-01T00:00:00Z",
    ]);
    const elapsedMs = performance.now() - startedMs;
    assert.equal(res.status, 0, res.stderr);
    assert.ok(
      elapsedMs < 5000,
      `dependency-staleness CLI must complete in < 5s (took ${Math.round(elapsedMs)}ms)`,
    );
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.ok(
      env.elapsed_ms < 5000,
      `dependency-staleness envelope elapsed_ms must be < 5000 (got ${env.elapsed_ms})`,
    );
    assert.equal(env.status, "ok");

    const ids = new Set(env.candidates.map((c) => c.id));
    assert.ok(ids.has("dependency-staleness:eol-runtime:node-18:.nvmrc"));
    const nodeEolCand = env.candidates.find(
      (c) => c.id === "dependency-staleness:eol-runtime:node-18:.nvmrc",
    );
    assert.equal(nodeEolCand.metrics.eol_table_as_of, EOL_TABLE_AS_OF);
    assert.ok(ids.has("dependency-staleness:eol-runtime:go-1.20:go.mod"));
    assert.ok(ids.has("dependency-staleness:eol-runtime:python-3.8:pyproject.toml"));
    assert.ok(ids.has("dependency-staleness:eol-runtime:ubuntu:20.04-20.04:Dockerfile"));
    assert.ok(
      ids.has(
        "dependency-staleness:eol-runtime:runner:ubuntu-20.04-ubuntu-20.04:.github/workflows/ci.yml",
      ),
    );

    assert.ok(ids.has("dependency-staleness:unpinned:package.json"));
    assert.ok(ids.has("dependency-staleness:unpinned:.github/workflows/ci.yml"));
    assert.ok(ids.has("dependency-staleness:unpinned:Dockerfile"));

    assert.ok(ids.has("dependency-staleness:advisory:vulnPkg:GHSA-xxxx-yyyy-zzzz"));
    assert.ok(!ids.has("dependency-staleness:advisory:lowPkg:GHSA-low"));

    assert.ok(ids.has("dependency-staleness:major-lag:ancientLib"));
    assert.ok(!ids.has("dependency-staleness:major-lag:minorOnlyLib"));
    assert.ok(ids.has("dependency-staleness:major-lag:actions/setup-node"));

    assert.equal(snapshotTree(fx.dir), before, "must be strictly read-only");
  } finally {
    fx.cleanup();
  }
});

test("dependency-staleness reports partial with advisory-data-missing gap when manifests exist without local audit report", () => {
  const fx = createFixtureDir("dep-stale-partial-");
  try {
    fx.write("package.json", JSON.stringify({ name: "app", dependencies: { a: "^1.0.0" } }));
    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "partial");
    assert.equal(env.candidates.length, 0);
    assert.ok(env.gaps.some((g) => g.code === "advisory-data-missing"));
  } finally {
    fx.cleanup();
  }
});

test("dependency-staleness emits audit-file-invalid gap and status=partial on malformed or truncated audit JSON", () => {
  const fx = createFixtureDir("dep-stale-bad-audit-");
  try {
    fx.write("package.json", JSON.stringify({ name: "app", dependencies: { a: "^1.0.0" } }));
    fx.write("npm-audit.json", '{"vulnerabilities": {"broken":');
    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "partial");
    assert.ok(
      env.gaps.some((g) => g.code === "audit-file-invalid" && g.surface === "npm-audit.json"),
    );
  } finally {
    fx.cleanup();
  }
});

test("dependency-staleness emits file-limit-reached gap and status=partial when repo walk truncates", () => {
  const fx = createFixtureDir("dep-stale-trunc-");
  try {
    fx.write("Dockerfile", "FROM node:22-alpine\n");
    fx.write("a.txt", "1\n");
    fx.write("b.txt", "2\n");
    fx.write("c.txt", "3\n");
    fx.write("d.txt", "4\n");
    const res = runCli(["--repo", fx.dir, "--json", "--unattended", "--max-files", "2"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "partial");
    assert.ok(env.gaps.some((g) => g.code === "file-limit-reached"));
  } finally {
    fx.cleanup();
  }
});

test("dependency-staleness ignores open semver range specs vs higher lockfile major and deduplicates multi-file major-lag", () => {
  const fx = createFixtureDir("dep-stale-range-dedup-");
  try {
    fx.write(
      "package.json",
      JSON.stringify({
        name: "range-app",
        dependencies: {
          openRange: ">=1.0.0",
          unionRange: "^1.0.0 || ^5.0.0",
        },
      }),
    );
    fx.write(
      "package-lock.json",
      JSON.stringify({
        lockfileVersion: 3,
        packages: {
          "node_modules/openRange": { version: "5.1.0" },
          "node_modules/unionRange": { version: "5.2.0" },
        },
      }),
    );
    fx.write("npm-audit.json", JSON.stringify({ vulnerabilities: {} }));
    fx.write(
      ".github/workflows/a.yml",
      "name: A\non: [push]\njobs:\n  j:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@v1\n",
    );
    fx.write(
      ".github/workflows/b.yml",
      "name: B\non: [push]\njobs:\n  j:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@v2\n",
    );
    fx.write(
      ".github/workflows/c.yml",
      "name: C\non: [push]\njobs:\n  j:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@v4\n",
    );

    const res = runCli([
      "--repo",
      fx.dir,
      "--json",
      "--unattended",
      "--now",
      "2026-07-01T00:00:00Z",
    ]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);

    assert.ok(!env.candidates.some((c) => c.id === "dependency-staleness:major-lag:openRange"));
    assert.ok(!env.candidates.some((c) => c.id === "dependency-staleness:major-lag:unionRange"));

    const checkoutCands = env.candidates.filter(
      (c) => c.id === "dependency-staleness:major-lag:actions/checkout",
    );
    assert.equal(checkoutCands.length, 1, "must emit exactly one candidate per lagging package");
    const locPaths = checkoutCands[0].locations.map((l) => l.path).sort();
    assert.deepEqual(locPaths, [".github/workflows/a.yml", ".github/workflows/b.yml"]);
    assert.equal(checkoutCands[0].metrics.major_lag, 3);
    assert.equal(checkoutCands[0].metrics.occurrences.length, 2);
  } finally {
    fx.cleanup();
  }
});

test("dependency-staleness reflects .NET 9.0 extended 2026-11-10 EOL date", () => {
  const fx = createFixtureDir("dep-stale-dotnet9-");
  try {
    fx.write(
      "App.csproj",
      "<Project><PropertyGroup><TargetFramework>net9.0</TargetFramework></PropertyGroup></Project>\n",
    );
    fx.write("npm-audit.json", JSON.stringify({ vulnerabilities: {} }));

    const beforeEol = runCli([
      "--repo",
      fx.dir,
      "--json",
      "--unattended",
      "--now",
      "2026-07-01T00:00:00Z",
    ]);
    assert.equal(beforeEol.status, 0, beforeEol.stderr);
    const beforeEnv = JSON.parse(beforeEol.stdout);
    assertValidCandidateHandoff(beforeEnv);
    assert.equal(beforeEnv.candidates.length, 0, "net9.0 must not be EOL in July 2026");

    const afterEol = runCli([
      "--repo",
      fx.dir,
      "--json",
      "--unattended",
      "--now",
      "2026-11-15T00:00:00Z",
    ]);
    assert.equal(afterEol.status, 0, afterEol.stderr);
    const afterEnv = JSON.parse(afterEol.stdout);
    assertValidCandidateHandoff(afterEnv);
    assert.ok(
      afterEnv.candidates.some(
        (c) => c.id === "dependency-staleness:eol-runtime:dotnet-9.0:App.csproj",
      ),
    );
  } finally {
    fx.cleanup();
  }
});

test("dependency-staleness flags runtimes older than EOL table floor and handles npm v6 advisories, npm v7 transitive via chains, and unrecognized audit JSON", () => {
  const fx = createFixtureDir("dep-stale-edge-");
  try {
    fx.write(".nvmrc", "10\n");
    fx.write("go.mod", "module example.com/old\n\ngo 1.16\n");
    fx.write("pyproject.toml", '[project]\nname = "old"\nrequires-python = "==3.5.*"\n');
    fx.write(
      "npm-audit.json",
      JSON.stringify({
        vulnerabilities: {
          "nth-check": {
            severity: "high",
            via: [
              { source: "GHSA-first", severity: "high", title: "ReDoS in nth-check" },
              { source: "GHSA-second", severity: "moderate", title: "Second issue in nth-check" },
            ],
          },
          "css-select": { severity: "high", via: ["nth-check"] },
          svgo: { severity: "high", via: ["css-select"] },
        },
      }),
    );
    fx.write(
      "audit-report.json",
      JSON.stringify({
        advisories: {
          1001: {
            id: 1001,
            module_name: "legacy-pnpm-pkg",
            severity: "high",
            title: "Legacy advisories map finding",
          },
        },
      }),
    );

    const res = runCli([
      "--repo",
      fx.dir,
      "--json",
      "--unattended",
      "--now",
      "2026-07-01T00:00:00Z",
    ]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "ok");

    const ids = new Set(env.candidates.map((c) => c.id));
    assert.ok(ids.has("dependency-staleness:eol-runtime:node-10:.nvmrc"));
    assert.ok(ids.has("dependency-staleness:eol-runtime:go-1.16:go.mod"));
    assert.ok(ids.has("dependency-staleness:eol-runtime:python-3.5:pyproject.toml"));
    assert.ok(ids.has("dependency-staleness:advisory:nth-check:GHSA-first"));
    assert.ok(ids.has("dependency-staleness:advisory:nth-check:GHSA-second"));
    assert.ok(
      !env.candidates.some((c) => c.id.startsWith("dependency-staleness:advisory:css-select:")),
    );
    assert.ok(!env.candidates.some((c) => c.id.startsWith("dependency-staleness:advisory:svgo:")));
    assert.ok(ids.has("dependency-staleness:advisory:legacy-pnpm-pkg:1001"));
  } finally {
    fx.cleanup();
  }

  const fxBad = createFixtureDir("dep-stale-unknown-audit-");
  try {
    fxBad.write("package.json", JSON.stringify({ name: "app", dependencies: { a: "^1.0.0" } }));
    fxBad.write("npm-audit.json", JSON.stringify({ unexpected: true }));
    const res = runCli(["--repo", fxBad.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "partial");
    assert.ok(
      env.gaps.some((g) => g.code === "audit-file-invalid" && g.surface === "npm-audit.json"),
    );
  } finally {
    fxBad.cleanup();
  }

  const fxFloatingMajor = createFixtureDir("dep-stale-floating-major-");
  try {
    fxFloatingMajor.write(
      ".github/workflows/ci.yml",
      [
        "name: ci",
        "on: [push]",
        "jobs:",
        "  test:",
        "    runs-on: ubuntu-24.04",
        "    steps:",
        "      - uses: actions/setup-python@v5",
        "        with:",
        "          python-version: '3.x'",
        "      - uses: actions/setup-go@v5",
        "        with:",
        "          go-version: '1.x'",
      ].join("\n") + "\n",
    );
    fxFloatingMajor.write("Dockerfile", "FROM alpine:3\nRUN true\n");
    const res = runCli([
      "--repo",
      fxFloatingMajor.dir,
      "--json",
      "--unattended",
      "--now",
      "2026-07-01T00:00:00Z",
    ]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    const eolIds = env.candidates
      .filter((c) => c.id.startsWith("dependency-staleness:eol-runtime:"))
      .map((c) => c.id);
    assert.deepEqual(
      eolIds,
      [],
      `major-only floating pins must not emit eol-runtime candidates: ${eolIds.join(", ")}`,
    );
  } finally {
    fxFloatingMajor.cleanup();
  }
});

test("dependency-staleness reads each known base image runtime and keeps its option error text", () => {
  const fx = createFixtureDir("dep-stale-pins-");
  try {
    fx.write(
      "Dockerfile",
      "FROM node:12-slim\nFROM python:3.7\nFROM acme/golang:1.18-alpine\nFROM go:1.17\nFROM ruby:3.0\nFROM debian:10-slim\nFROM constructor:1.0\n",
    );
    const res = runCli(["--repo", fx.dir, "--json", "--now", "2026-07-01T00:00:00Z"]);
    assert.equal(res.status, 0, res.stderr);
    const eol = JSON.parse(res.stdout)
      .candidates.filter((c) => c.metrics.kind === "eol-runtime")
      .map(
        (c) =>
          `${c.locations[0].path}:${c.locations[0].line} ${c.metrics.runtime} ${c.metrics.version} ${c.metrics.eol_date}`,
      )
      .sort();
    assert.deepEqual(eol, [
      "Dockerfile:1 node 12 2022-04-30",
      "Dockerfile:2 python 3.7 2023-06-27",
      "Dockerfile:3 go 1.18 2023-02-01",
      "Dockerfile:4 go 1.17 2022-08-02",
      "Dockerfile:5 ruby 3.0 2024-04-23",
      "Dockerfile:6 debian:10 10-slim 2022-09-10",
    ]);
  } finally {
    fx.cleanup();
  }

  const cases = [
    ["--major-lag", "51", 'error: --major-lag "51" must be a positive integer <= 50\n'],
    ["--max-files", "x", 'error: --max-files "x" must be an integer between 1 and 50000\n'],
    ["--now", "soon", 'error: --now "soon" is not a valid ISO date\n'],
  ];
  for (const [flag, value, message] of cases) {
    const res = runCli([flag, value]);
    assert.deepEqual([res.status, res.stdout, res.stderr], [2, "", message]);
  }
});

test("a cargo-audit advisory with a CVSS vector gets a severity word", () => {
  const report = {
    vulnerabilities: {
      list: [
        { advisory: { id: "RUSTSEC-1", package: "crate", title: "t", cvss: "CVSS:3.1/AV:N/AC:L" } },
      ],
    },
  };
  assert.deepEqual(parseAuditJson(JSON.stringify(report), "cargo-audit.json").advisories, [
    { id: "RUSTSEC-1", pkg: "crate", severity: "high", title: "t", path: "cargo-audit.json" },
  ]);
});

test("an exclusive engines.node limit above a major version still allows that major", () => {
  const fx = createFixtureDir("dep-stale-engines-");
  try {
    const at = Date.parse("2026-12-01T00:00:00Z");
    for (const [range, major] of [
      ["<20.5", "20"],
      ["<20.0.0", "19"],
      [">=16 <20", "19"],
      ["<=20", "20"],
    ]) {
      fx.write("package.json", JSON.stringify({ engines: { node: range } }));
      const manifest = { full: `${fx.dir}/package.json`, rel: "package.json" };
      assert.deepEqual(
        checkRuntimeFiles([], [manifest], at).map((f) => f.version),
        [major],
        range,
      );
    }
  } finally {
    fx.cleanup();
  }
});
