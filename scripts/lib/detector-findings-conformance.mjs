import { spawnSync } from "node:child_process";
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import {
  buildMergeSet,
  cells,
  frontmatter,
} from "../../plugins/review/skills/fanout/scripts/fix-pass-merge-set.mjs";

const SELF_DIR = dirname(fileURLToPath(import.meta.url));
export const DEFAULT_REPO_ROOT = resolve(SELF_DIR, "../..");
export const DEFAULT_CROSSWALK_DOC = join(DEFAULT_REPO_ROOT, "lib/references/detector-findings.md");
export const QUOTE_BRANCH = '"quoted/branch';

const PRODUCER_MARKER = "type: review-findings";
const VALID_TIERS = new Set(["CRITICAL", "IMPORTANT", "SUGGESTION"]);
const REQUIRED_HEADERS = [
  "Rank",
  "Tier",
  "Confidence",
  "Location",
  "Surface(s)",
  "Finding",
  "Action",
];
const RULE_ID_RE = /^([a-z0-9-]+\/[a-z0-9-]+\/rule-[a-z0-9-]+)(?:[:\s]|$)/;
const SKIP_DIRS = new Set(["evals", "fixtures", "samples", "node_modules", ".git"]);
const SCRIPT_EXTS = new Set([".sh", ".awk", ".py", ".mjs", ".js", ".cjs", ".ts", ".ps1"]);
const cmp = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

function makeTierResolver(ruleId, tierCell) {
  if (VALID_TIERS.has(tierCell)) return () => tierCell;
  if (ruleId === "harness-config/audit-instructions/rule-route-to-absent-skill") {
    const market = /\b(CRITICAL|IMPORTANT|SUGGESTION)\b\s+on\s+the\s+marketplace\s+arm/i.exec(
      tierCell,
    )?.[1];
    const userProj =
      /\b(CRITICAL|IMPORTANT|SUGGESTION)\b\s+on\s+the\s+user\s+and\s+project\s+arm/i.exec(
        tierCell,
      )?.[1];
    if (market && userProj) {
      return (location) =>
        String(location).startsWith("plugins/") ? market.toUpperCase() : userProj.toUpperCase();
    }
  }
  return () => null;
}

export function parseCrosswalk(markdownText) {
  const map = new Map();
  let inTable = false;
  for (const rawLine of markdownText.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!inTable) {
      inTable = line.startsWith("| Rule id |") && line.includes("| Tier or disposition |");
      continue;
    }
    if (!line.startsWith("|")) break;
    const cols = cells(line).map((c) => c.trim());
    if (cols.length < 4 || cols.every((c) => /^:?-+:?$/.test(c))) continue;
    const [ruleId, , , tierCell] = cols;
    if (!ruleId.includes("/rule-")) continue;
    map.set(ruleId, { tierCell, expectedTier: makeTierResolver(ruleId, tierCell) });
  }
  return map;
}

function normalizeProducerId(relPath) {
  const posix = relPath.replaceAll("\\", "/");
  if (posix.endsWith("/emit-findings.awk") || posix.endsWith("/findings-file.awk")) {
    return `${posix.slice(0, posix.lastIndexOf("/"))}/emit-findings.sh`;
  }
  return posix;
}

function isProducerCandidate(entry) {
  if (!entry.isFile()) return false;
  if (entry.name.includes(".test.") || entry.name.endsWith(".md") || entry.name.endsWith(".json"))
    return false;
  const dot = entry.name.lastIndexOf(".");
  return dot >= 0 && SCRIPT_EXTS.has(entry.name.slice(dot));
}

function walkPluginProducers(dir, repoRoot, found) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    if (entry.isDirectory()) {
      if (!SKIP_DIRS.has(entry.name)) walkPluginProducers(join(dir, entry.name), repoRoot, found);
      continue;
    }
    if (!isProducerCandidate(entry)) continue;
    const full = join(dir, entry.name);
    if (readFileSync(full, "utf8").includes(PRODUCER_MARKER)) {
      found.add(normalizeProducerId(relative(repoRoot, full)));
    }
  }
}

export function discoverScriptedProducers(repoRoot) {
  const pluginsDir = join(repoRoot, "plugins");
  if (!existsSync(pluginsDir)) return [];
  const found = new Set();
  walkPluginProducers(pluginsDir, repoRoot, found);
  return [...found].sort(cmp);
}

function extractFindingsTable(text) {
  let header = null;
  const rows = [];
  let inFindings = false;
  for (const rawLine of text.split(/\r?\n/)) {
    const trimmed = rawLine.trim();
    if (/^##\s+Findings\s*$/.test(trimmed)) {
      inFindings = true;
      continue;
    }
    if (inFindings && /^##\s+/.test(trimmed)) break;
    if (!inFindings || !trimmed.startsWith("|")) continue;
    const cols = cells(trimmed);
    if (!header) {
      header = cols.map((c) => c.trim());
      continue;
    }
    if (!cols.every((c) => /^:?-+:?$/.test(c.trim()))) rows.push({ line: trimmed, cols });
  }
  return { header, rows };
}

function validateRawTable(table, crosswalk, producerId) {
  const errors = [];
  if (!table.header) return [`${producerId}: missing Findings table header`];
  const badHeaders =
    table.header.length !== REQUIRED_HEADERS.length ||
    REQUIRED_HEADERS.some((want, i) => table.header[i] !== want);
  if (badHeaders) {
    errors.push(
      `${producerId}: Findings table header ${JSON.stringify(table.header)} does not match required ${JSON.stringify(REQUIRED_HEADERS)}`,
    );
    return errors;
  }
  for (const [idx, raw] of table.rows.entries()) {
    if (raw.cols.length !== REQUIRED_HEADERS.length) {
      errors.push(
        `${producerId}: table row ${idx + 1} parsed to ${raw.cols.length} columns (expected 7): ${raw.line}`,
      );
      continue;
    }
    const rowObj = {
      tier: raw.cols[1].trim(),
      confidence: raw.cols[2].trim(),
      location: raw.cols[3].trim(),
      finding: raw.cols[5],
    };
    errors.push(...validateMergeRow(rowObj, idx, crosswalk, producerId));
  }
  return errors;
}

function validateMergeRow(row, idx, crosswalk, producerId) {
  const errors = [];
  if (row.confidence !== "high" && row.confidence !== "") {
    errors.push(
      `${producerId}: row ${idx + 1} invalid Confidence ${JSON.stringify(row.confidence)} (must be "high" or empty)`,
    );
  }
  const match = RULE_ID_RE.exec(row.finding.trim());
  if (!match) {
    errors.push(
      `${producerId}: row ${idx + 1} finding does not start with a qualified rule id: ${JSON.stringify(row.finding)}`,
    );
    return errors;
  }
  const ruleId = match[1];
  const entry = crosswalk.get(ruleId);
  if (!entry) {
    errors.push(
      `${producerId}: row ${idx + 1} rule id ${JSON.stringify(ruleId)} has no crosswalk row`,
    );
    return errors;
  }
  const wantTier = entry.expectedTier(row.location);
  if (!wantTier) {
    errors.push(
      `${producerId}: row ${idx + 1} rule id ${JSON.stringify(ruleId)} has unparsed crosswalk tier ${JSON.stringify(entry.tierCell)}`,
    );
  } else if (row.tier !== wantTier) {
    errors.push(
      `${producerId}: row ${idx + 1} rule ${ruleId} at ${row.location} emitted tier ${JSON.stringify(row.tier)}, crosswalk requires ${JSON.stringify(wantTier)}`,
    );
  }
  return errors;
}

function validateAdmittedSet(
  mergeSet,
  expectedBranch,
  crosswalk,
  producerId,
  expectedCellSubstrings,
) {
  const errors = [];
  if (mergeSet.unadmitted.length > 0) {
    errors.push(
      `${producerId}: fix-pass-merge-set refused admission: ${JSON.stringify(mergeSet.unadmitted)}`,
    );
  }
  if (mergeSet.set.length !== 1) {
    errors.push(
      `${producerId}: expected 1 admitted file for branch ${JSON.stringify(expectedBranch)}, got ${mergeSet.set.length}`,
    );
  }
  if (mergeSet.rows.length === 0) {
    errors.push(`${producerId}: emitted 0 findings rows`);
  }
  for (const [idx, row] of mergeSet.rows.entries()) {
    errors.push(...validateMergeRow(row, idx, crosswalk, producerId));
  }
  const allCells = mergeSet.rows.flatMap((r) => [r.location, r.finding, r.action]).join("\n");
  for (const sub of expectedCellSubstrings) {
    if (!allCells.includes(sub)) {
      errors.push(
        `${producerId}: expected decoded cell text ${JSON.stringify(sub)} was not preserved by cells()`,
      );
    }
  }
  return errors;
}

export function validateFindingsFile({
  text,
  expectedBranch,
  crosswalk,
  producerId,
  expectedCellSubstrings = [],
}) {
  const fm = frontmatter(text);
  if (!fm) return [`${producerId}: missing or malformed YAML frontmatter`];
  const errors = [];
  if (fm.type !== "review-findings") {
    errors.push(
      `${producerId}: frontmatter type=${JSON.stringify(fm.type)}, expected "review-findings"`,
    );
  }
  if (fm.branch !== expectedBranch) {
    errors.push(
      `${producerId}: frontmatter branch round-trip mismatch: got ${JSON.stringify(fm.branch)}, expected ${JSON.stringify(expectedBranch)}`,
    );
  }
  errors.push(...validateRawTable(extractFindingsTable(text), crosswalk, producerId));
  const stage = mkdtempSync(join(tmpdir(), "df-conformance-parse-"));
  try {
    writeFileSync(join(stage, "findings.md"), text, "utf8");
    const mergeSet = buildMergeSet(stage, expectedBranch);
    errors.push(
      ...validateAdmittedSet(
        mergeSet,
        expectedBranch,
        crosswalk,
        producerId,
        expectedCellSubstrings,
      ),
    );
  } finally {
    rmSync(stage, { recursive: true, force: true });
  }
  return errors;
}

function runCommand(cmd, args, opts = {}) {
  const res = spawnSync(cmd, args, { encoding: "utf8", ...opts });
  if (res.status !== 0) {
    throw new Error(
      `${cmd} ${args.join(" ")} failed (exit ${res.status}): ${(res.stderr || res.stdout || "").trim()}`,
    );
  }
  return res;
}

function gitInit(dir, branch) {
  const gitEnv = { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };
  for (const k of ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR"])
    delete gitEnv[k];
  const run = (...args) =>
    runCommand(
      "git",
      [
        "-C",
        dir,
        "-c",
        "user.name=t",
        "-c",
        "user.email=t@example.invalid",
        "-c",
        "commit.gpgsign=false",
        ...args,
      ],
      { env: gitEnv },
    );
  run("init", "-q");
  run("add", "-A");
  run("commit", "-q", "-m", "fixture");
  const co = spawnSync("git", ["-C", dir, "checkout", "-q", "-b", branch], {
    encoding: "utf8",
    env: gitEnv,
  });
  if (co.status === 0) return branch;
  run("checkout", "-q", "-b", "conformance-branch");
  return "conformance-branch";
}

function resolveScript(assembledRoot, repoRoot, relPath) {
  const assembled = assembledRoot ? resolve(repoRoot, assembledRoot, relPath) : null;
  if (assembled && existsSync(assembled)) return assembled;
  return resolve(repoRoot, relPath);
}

export const PRODUCER_FIXTURES = {
  "plugins/ai-slop/skills/audit/scripts/emit-findings.sh": ({
    repoRoot,
    assembledRoot,
    workDir,
  }) => {
    const out = join(workDir, "ai-slop.md");
    const script = resolveScript(
      assembledRoot,
      repoRoot,
      "plugins/ai-slop/skills/audit/scripts/emit-findings.sh",
    );
    runCommand(
      "bash",
      [
        script,
        "--from",
        join(repoRoot, "scripts/fixtures/detector-findings/ai-slop.txt"),
        "--out",
        out,
        "--branch",
        QUOTE_BRANCH,
      ],
      { cwd: workDir },
    );
    return {
      text: readFileSync(out, "utf8"),
      expectedBranch: QUOTE_BRANCH,
      expectedCellSubstrings: ["a|b", "a\\\\|b"],
    };
  },
  "plugins/attribution/skills/audit/scripts/emit-findings.sh": ({
    repoRoot,
    assembledRoot,
    workDir,
  }) => {
    const repo = join(workDir, "attr-repo");
    mkdirSync(join(repo, "docs"), { recursive: true });
    writeFileSync(join(repo, "docs/page.md"), "# Doc\n", "utf8");
    gitInit(repo, "fixture-base");
    const out = join(workDir, "attribution.md");
    const script = resolveScript(
      assembledRoot,
      repoRoot,
      "plugins/attribution/skills/audit/scripts/emit-findings.sh",
    );
    runCommand(
      "bash",
      [
        script,
        "--report",
        join(repoRoot, "scripts/fixtures/detector-findings/attribution.json"),
        "--out",
        out,
        "--branch",
        QUOTE_BRANCH,
      ],
      { cwd: repo },
    );
    return {
      text: readFileSync(out, "utf8"),
      expectedBranch: QUOTE_BRANCH,
      expectedCellSubstrings: [],
    };
  },
  "plugins/code-metrics/skills/audit-suppressions/scripts/suppression_findings.py": ({
    repoRoot,
    assembledRoot,
    workDir,
  }) => {
    const root = join(workDir, "cm-repo");
    mkdirSync(root, { recursive: true });
    cpSync(
      join(repoRoot, "scripts/fixtures/detector-findings/code-metrics-src.py.fixture"),
      join(root, "code-metrics-src.py"),
    );
    const script = resolveScript(
      assembledRoot,
      repoRoot,
      "plugins/code-metrics/skills/audit-suppressions/scripts/suppression_findings.py",
    );
    const env = {
      ...process.env,
      PYTHONPATH: `${join(repoRoot, "lib")}${process.env.PYTHONPATH ? `:${process.env.PYTHONPATH}` : ""}`,
    };
    const res = runCommand(
      "python3",
      [
        "-B",
        script,
        join(repoRoot, "scripts/fixtures/detector-findings/code-metrics.json"),
        QUOTE_BRANCH,
        root,
        ".work",
      ],
      { cwd: root, env },
    );
    const filePath = /Findings file:\s*(.+)/.exec(res.stdout)?.[1]?.trim();
    if (!filePath)
      throw new Error(`suppression_findings.py did not print Findings file path: ${res.stdout}`);
    return {
      text: readFileSync(filePath, "utf8"),
      expectedBranch: QUOTE_BRANCH,
      expectedCellSubstrings: ["a|b", "a\\\\|b"],
    };
  },
  "plugins/docs-hygiene/skills/audit-noise/scripts/emit-findings.sh": ({
    repoRoot,
    assembledRoot,
    workDir,
  }) => {
    const repo = join(workDir, "dh-repo");
    mkdirSync(join(repo, "docs"), { recursive: true });
    writeFileSync(
      join(repo, "docs/guide.md"),
      "# Guide\n\n\n\nDo not mix a\\|b and a\\\\|b in one table row\n",
      "utf8",
    );
    gitInit(repo, "fixture-base");
    const out = join(workDir, "docs-hygiene.md");
    const script = resolveScript(
      assembledRoot,
      repoRoot,
      "plugins/docs-hygiene/skills/audit-noise/scripts/emit-findings.sh",
    );
    runCommand(
      "bash",
      [
        script,
        "--from",
        join(repoRoot, "scripts/fixtures/detector-findings/docs-hygiene.txt"),
        "--out",
        out,
        "--branch",
        QUOTE_BRANCH,
      ],
      { cwd: repo },
    );
    return {
      text: readFileSync(out, "utf8"),
      expectedBranch: QUOTE_BRANCH,
      expectedCellSubstrings: ["a|b", "a\\\\|b"],
    };
  },
  "plugins/harness-config/skills/audit-instructions/scripts/emit-findings.sh": ({
    repoRoot,
    assembledRoot,
    workDir,
  }) => {
    const repo = join(workDir, "hc-repo");
    mkdirSync(join(repo, "plugins/demo/skills/s"), { recursive: true });
    cpSync(
      join(repoRoot, "scripts/fixtures/detector-findings/harness-config-skill.md"),
      join(repo, "plugins/demo/skills/s/SKILL.md"),
    );
    cpSync(
      join(repoRoot, "scripts/fixtures/detector-findings/harness-config-claude.md"),
      join(repo, "CLAUDE.md"),
    );
    gitInit(repo, "fixture-base");
    const out = join(workDir, "harness-config.md");
    const script = resolveScript(
      assembledRoot,
      repoRoot,
      "plugins/harness-config/skills/audit-instructions/scripts/emit-findings.sh",
    );
    runCommand(
      "bash",
      [
        script,
        "--from",
        join(repoRoot, "scripts/fixtures/detector-findings/harness-config-scan.txt"),
        "--from-lane",
        join(repoRoot, "scripts/fixtures/detector-findings/harness-config-lane.txt"),
        "--out",
        out,
        "--branch",
        QUOTE_BRANCH,
      ],
      { cwd: repo },
    );
    return {
      text: readFileSync(out, "utf8"),
      expectedBranch: QUOTE_BRANCH,
      expectedCellSubstrings: ["a|b", "a\\\\|b"],
    };
  },
  "plugins/testing/skills/audit/scripts/cant-fail-scan.sh": ({
    repoRoot,
    assembledRoot,
    workDir,
  }) => {
    const repo = join(workDir, "testing-repo");
    mkdirSync(repo, { recursive: true });
    cpSync(
      join(repoRoot, "scripts/fixtures/detector-findings/testing-sample.test.js.fixture"),
      join(repo, "testing-sample.test.js"),
    );
    const branch = gitInit(repo, QUOTE_BRANCH);
    const script = resolveScript(
      assembledRoot,
      repoRoot,
      "plugins/testing/skills/audit/scripts/cant-fail-scan.sh",
    );
    const res = runCommand("bash", [script, "--repo", repo, "--findings"], { cwd: repo });
    return { text: res.stdout, expectedBranch: branch, expectedCellSubstrings: ["a|b", "a\\\\|b"] };
  },
};

export function runConformanceGate({
  repoRoot = DEFAULT_REPO_ROOT,
  crosswalkPath = DEFAULT_CROSSWALK_DOC,
  assembledRoot = join(repoRoot, ".dist/test-root"),
  fixtures = PRODUCER_FIXTURES,
  discover = true,
} = {}) {
  const crosswalk = parseCrosswalk(readFileSync(crosswalkPath, "utf8"));
  const errors = [];
  const discovered = discover
    ? discoverScriptedProducers(repoRoot)
    : Object.keys(fixtures).sort(cmp);
  for (const prod of discovered) {
    if (!(prod in fixtures)) {
      errors.push(
        `UNREGISTERED PRODUCER: ${prod} emits type: review-findings but has no conformance fixture in scripts/lib/detector-findings-conformance.mjs`,
      );
    }
  }
  const checked = [];
  const workDir = mkdtempSync(join(tmpdir(), "df-conformance-run-"));
  try {
    for (const [producerId, runner] of Object.entries(fixtures)) {
      if (!existsSync(join(repoRoot, producerId))) {
        errors.push(`STALE FIXTURE: ${producerId} does not exist in repository`);
        continue;
      }
      try {
        const result = runner({ repoRoot, assembledRoot, workDir });
        errors.push(...validateFindingsFile({ ...result, crosswalk, producerId }));
        checked.push(producerId);
      } catch (err) {
        errors.push(`${producerId}: execution failed: ${err.message}`);
      }
    }
  } finally {
    rmSync(workDir, { recursive: true, force: true });
  }
  return { ok: errors.length === 0, checked, discovered, errors };
}

function parseCliArgs(argv) {
  let doc = DEFAULT_CROSSWALK_DOC;
  let assembledRoot = join(DEFAULT_REPO_ROOT, ".dist/test-root");
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--doc" && i + 1 < argv.length) doc = resolve(argv[++i]);
    else if (argv[i] === "--assembled-root" && i + 1 < argv.length)
      assembledRoot = resolve(argv[++i]);
  }
  return { doc, assembledRoot };
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const { doc, assembledRoot } = parseCliArgs(process.argv.slice(2));
  const result = runConformanceGate({ crosswalkPath: doc, assembledRoot });
  if (!result.ok) {
    for (const err of result.errors) process.stderr.write(`CONFORMANCE FAIL: ${err}\n`);
    process.exit(1);
  }
  process.stdout.write(
    `Conformance OK: ${result.checked.length} scripted producer(s) verified against fix-pass-merge-set.mjs and the crosswalk.\n`,
  );
}
