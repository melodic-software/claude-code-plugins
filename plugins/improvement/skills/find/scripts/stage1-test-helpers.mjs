import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { repoPath } from "#lib/repo-root.mjs";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const SCHEMA_PATH = repoPath("docs/contracts/candidate-handoff/candidate-handoff.schema.json");
const SCHEMA = JSON.parse(readFileSync(SCHEMA_PATH, "utf8"));

const SEGMENT_RE = new RegExp(SCHEMA.$defs.segment.pattern);
const REL_PATH_RE = new RegExp(SCHEMA.$defs["relative-path"].pattern);
const REL_PATH_NOT_RE = new RegExp(SCHEMA.$defs["relative-path"].not.pattern);

const ALLOWED_CONFIDENCE_BY_LEVEL = Object.freeze({
  1: ["high", "medium-high", "medium-low", "low"],
  2: ["medium-high", "medium-low", "low"],
  3: ["medium-low", "low"],
  4: ["low"],
});

export function assertValidCandidateHandoff(envelope) {
  assert.equal(typeof envelope, "object");
  assert.notEqual(envelope, null);
  assert.ok(!Array.isArray(envelope));

  const allowedRoot = new Set(Object.keys(SCHEMA.properties));
  for (const key of Object.keys(envelope)) {
    assert.ok(allowedRoot.has(key), `unexpected top-level key: ${key}`);
  }
  for (const req of SCHEMA.required) {
    assert.ok(Object.hasOwn(envelope, req), `missing required top-level key: ${req}`);
  }

  assert.equal(envelope.schema_version, SCHEMA.properties.schema_version.const);

  const prod = envelope.producer;
  assert.equal(typeof prod, "object");
  assert.notEqual(prod, null);
  const allowedProd = new Set(Object.keys(SCHEMA.properties.producer.properties));
  for (const key of Object.keys(prod)) {
    assert.ok(allowedProd.has(key), `unexpected producer key: ${key}`);
  }
  for (const req of SCHEMA.properties.producer.required) {
    assert.ok(Object.hasOwn(prod, req), `missing producer.${req}`);
  }
  assert.match(prod.plugin, SEGMENT_RE);
  assert.match(prod.skill, SEGMENT_RE);
  if (Object.hasOwn(prod, "script")) {
    assert.equal(typeof prod.script, "string");
    assert.ok(prod.script.length >= 1);
    assert.match(prod.script, REL_PATH_RE);
    assert.doesNotMatch(prod.script, REL_PATH_NOT_RE);
  }

  assert.equal(typeof envelope.repo, "string");
  assert.ok(envelope.repo.length >= 1);
  assert.ok(SCHEMA.properties.status.enum.includes(envelope.status), `invalid status: ${envelope.status}`);
  assert.ok(Number.isInteger(envelope.elapsed_ms) && envelope.elapsed_ms >= 0, `invalid elapsed_ms: ${envelope.elapsed_ms}`);

  assert.ok(Array.isArray(envelope.candidates), "candidates must be an array");
  assert.ok(Array.isArray(envelope.gaps), "gaps must be an array");

  if (envelope.status === "ok") {
    assert.equal(envelope.gaps.length, 0, "status=ok requires empty gaps[]");
  } else if (envelope.status === "partial") {
    assert.ok(envelope.gaps.length >= 1, "status=partial requires >= 1 gap");
  } else if (envelope.status === "gap") {
    assert.equal(envelope.candidates.length, 0, "status=gap requires empty candidates[]");
    assert.ok(envelope.gaps.length >= 1, "status=gap requires >= 1 gap");
  }

  const candSchema = SCHEMA.$defs.candidate;
  const allowedCand = new Set(Object.keys(candSchema.properties));
  const locSchema = SCHEMA.$defs.location;
  const allowedLoc = new Set(Object.keys(locSchema.properties));

  for (const c of envelope.candidates) {
    assert.equal(typeof c, "object");
    assert.notEqual(c, null);
    for (const key of Object.keys(c)) {
      assert.ok(allowedCand.has(key), `unexpected candidate key: ${key}`);
    }
    for (const req of candSchema.required) {
      assert.ok(Object.hasOwn(c, req), `missing candidate.${req}`);
    }
    assert.equal(typeof c.id, "string");
    assert.ok(c.id.length >= 1);
    assert.match(c.dimension, SEGMENT_RE);
    assert.equal(typeof c.summary, "string");
    assert.ok(c.summary.length >= 1);
    assert.equal(typeof c.evidence, "string");
    assert.ok(c.evidence.length >= 1);
    assert.ok(Number.isInteger(c.rung) && c.rung >= 1 && c.rung <= 4, `invalid rung: ${c.rung}`);
    assert.ok(c.rung <= 3, `Stage 1 script must never emit rung 4 (got ${c.rung} on ${c.id})`);
    assert.ok(candSchema.properties.confidence.enum.includes(c.confidence), `invalid confidence: ${c.confidence}`);
    assert.ok(
      ALLOWED_CONFIDENCE_BY_LEVEL[c.rung].includes(c.confidence),
      `confidence ${c.confidence} exceeds cap for level ${c.rung}`,
    );
    assert.equal(typeof c.human_gated, "boolean");
    if (Object.hasOwn(c, "size_hint")) {
      assert.ok(candSchema.properties.size_hint.enum.includes(c.size_hint));
    }
    if (Object.hasOwn(c, "metrics")) {
      assert.equal(typeof c.metrics, "object");
      assert.notEqual(c.metrics, null);
      assert.ok(!Array.isArray(c.metrics));
    }
    assert.ok(Array.isArray(c.locations) && c.locations.length >= 1);
    for (const loc of c.locations) {
      for (const key of Object.keys(loc)) {
        assert.ok(allowedLoc.has(key), `unexpected location key: ${key}`);
      }
      assert.equal(typeof loc.path, "string");
      assert.ok(loc.path.length >= 1);
      assert.match(loc.path, REL_PATH_RE);
      assert.doesNotMatch(loc.path, REL_PATH_NOT_RE);
      if (Object.hasOwn(loc, "line")) {
        assert.ok(Number.isInteger(loc.line) && loc.line >= 1, `invalid line: ${loc.line}`);
      }
    }
  }

  const gapSchema = SCHEMA.$defs.gap;
  const allowedGap = new Set(Object.keys(gapSchema.properties));
  for (const g of envelope.gaps) {
    assert.equal(typeof g, "object");
    assert.notEqual(g, null);
    for (const key of Object.keys(g)) {
      assert.ok(allowedGap.has(key), `unexpected gap key: ${key}`);
    }
    for (const req of gapSchema.required) {
      assert.ok(Object.hasOwn(g, req), `missing gap.${req}`);
    }
    assert.match(g.code, SEGMENT_RE);
    assert.equal(typeof g.surface, "string");
    assert.ok(g.surface.length >= 1);
    assert.equal(typeof g.detail, "string");
    assert.ok(g.detail.length >= 1);
  }
}

export function makeCleanEnv(extra = {}) {
  const env = { ...process.env };
  delete env.GIT_DIR;
  delete env.GIT_WORK_TREE;
  delete env.GIT_CONFIG;
  delete env.GIT_COMMON_DIR;
  delete env.GIT_INDEX_FILE;
  return {
    ...env,
    GIT_CONFIG_GLOBAL: "/dev/null",
    GIT_CONFIG_NOSYSTEM: "1",
    GIT_COMMITTER_NAME: "fixture",
    GIT_COMMITTER_EMAIL: "fixture@example.com",
    GIT_AUTHOR_NAME: "fixture",
    GIT_AUTHOR_EMAIL: "fixture@example.com",
    ...extra,
  };
}

export function createFixtureDir(prefix) {
  const dir = mkdtempSync(join(tmpdir(), prefix));
  const write = (rel, content) => {
    const full = join(dir, rel);
    mkdirSync(dirname(full), { recursive: true });
    writeFileSync(full, content);
    return full;
  };
  const git = (args) => {
    const res = spawnSync("git", ["-C", dir, ...args], {
      encoding: "utf8",
      env: makeCleanEnv({ GIT_CEILING_DIRECTORIES: dirname(dir) }),
    });
    assert.equal(res.status, 0, `git ${args.join(" ")} failed: ${res.stderr}`);
    return res.stdout;
  };
  const cleanup = () => rmSync(dir, { recursive: true, force: true });
  return { dir, write, git, cleanup };
}

export function snapshotTree(dir) {
  const entries = [];
  const walk = (cur, prefix) => {
    for (const name of readdirSync(cur).sort()) {
      const full = join(cur, name);
      const rel = prefix ? `${prefix}/${name}` : name;
      const st = statSync(full);
      if (st.isDirectory()) {
        entries.push(`D:${rel}`);
        walk(full, rel);
      } else {
        const hash = createHash("sha256").update(readFileSync(full)).digest("hex");
        entries.push(`F:${rel}:${st.size}:${hash}`);
      }
    }
  };
  walk(dir, "");
  return entries.join("\n");
}
