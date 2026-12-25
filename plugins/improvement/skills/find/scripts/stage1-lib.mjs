import { execFile, spawnSync } from "node:child_process";
import { existsSync, lstatSync, readdirSync, readFileSync, realpathSync, statSync } from "node:fs";
import { basename, dirname, join, relative, resolve as resolvePath } from "node:path";
import { fileURLToPath } from "node:url";

export const SCHEMA_VERSION = "candidate-handoff/v1";

export const SKIP_DIRS = new Set([
  ".git",
  ".hg",
  ".svn",
  "node_modules",
  ".work",
  "vendor",
  "dist",
  "build",
  "target",
  "out",
  "__pycache__",
  ".venv",
  "venv",
  ".tox",
  ".mypy_cache",
  ".pytest_cache",
  ".ruff_cache",
  ".next",
  ".nuxt",
  "coverage",
  ".cache",
  ".terraform",
  ".gradle",
  "bin",
  "obj",
]);

export const FLOATING_ACTION_REFS = new Set([
  "main",
  "master",
  "head",
  "latest",
  "dev",
  "develop",
  "next",
  "nightly",
  "canary",
  "edge",
]);

const FLOATING_IMAGE_TAGS = new Set([
  "latest",
  "main",
  "master",
  "edge",
  "nightly",
  "dev",
  "canary",
]);

const RUNG_MAX_CONFIDENCE = {
  1: ["high", "medium-high", "medium-low", "low"],
  2: ["medium-high", "medium-low", "low"],
  3: ["medium-low", "low"],
  4: ["low"],
};

export const cmp = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

export class CliError extends Error {
  constructor(message) {
    super(message);
    this.name = "CliError";
  }
}

export function parseBoundedInt(flag, raw, max, requirement = `an integer between 1 and ${max}`) {
  const num = Number(raw);
  if (!/^[1-9]\d*$/.test(raw) || num > max) {
    throw new CliError(`${flag} ${JSON.stringify(raw)} must be ${requirement}`);
  }
  return num;
}

function parseIsoMs(flag, raw) {
  const ms = Date.parse(raw);
  if (Number.isNaN(ms))
    throw new CliError(`${flag} ${JSON.stringify(raw)} is not a valid ISO date`);
  return ms;
}

export function parseCommonArgs(argv, extraDefaults = {}, extraHandler = null) {
  const opts = {
    repo: ".",
    json: false,
    unattended: false,
    help: false,
    ...extraDefaults,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const flag = argv[i];
    const nextValue = () => {
      if (i + 1 >= argv.length) throw new CliError(`${flag} needs a value`);
      i += 1;
      return argv[i];
    };
    if (flag === "--help" || flag === "-h") opts.help = true;
    else if (flag === "--repo") opts.repo = nextValue();
    else if (flag === "--json") opts.json = true;
    else if (flag === "--unattended") opts.unattended = true;
    else if (flag === "--max-files") opts.maxFiles = parseBoundedInt(flag, nextValue(), 50000);
    else if (flag === "--now" && Object.hasOwn(opts, "now"))
      opts.now = parseIsoMs(flag, nextValue());
    else if (extraHandler && extraHandler(flag, nextValue, opts)) continue;
    else throw new CliError(`unknown argument ${JSON.stringify(flag)}`);
  }
  return opts;
}

export function isMainModule(moduleUrl) {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(process.argv[1]) === realpathSync(fileURLToPath(moduleUrl));
  } catch {
    return false;
  }
}

export async function runStage1Cli(argv, { parseArgs, usage, run }) {
  try {
    const opts = parseArgs(argv);
    if (opts.help) {
      process.stdout.write(`${usage()}\n`);
      return 0;
    }
    const envelope = await run(opts);
    process.stdout.write(
      opts.json ? `${JSON.stringify(envelope, null, 2)}\n` : formatEnvelopeText(envelope),
    );
    return 0;
  } catch (err) {
    if (err instanceof CliError) {
      process.stderr.write(`error: ${err.message}\n`);
      return 2;
    }
    throw err;
  }
}

export function resolveReadRoot(repoArg) {
  const target = resolvePath(repoArg);
  let st;
  try {
    st = statSync(target);
  } catch {
    throw new CliError(`--repo ${JSON.stringify(repoArg)} does not exist`);
  }
  if (!st.isDirectory()) {
    throw new CliError(`--repo ${JSON.stringify(repoArg)} is not a directory`);
  }
  return realpathSync(target);
}

export function runReadOnlyCmd(bin, args, options = {}) {
  const { env: extraEnv, ...restOptions } = options ?? {};
  return spawnSync(bin, args, {
    encoding: "utf8",
    maxBuffer: 32 * 1024 * 1024,
    ...restOptions,
    env: { ...process.env, GIT_TERMINAL_PROMPT: "0", ...(extraEnv ?? {}) },
  });
}

export function runReadOnlyCmdAsync(bin, args) {
  return new Promise((resolve) => {
    const child = execFile(
      bin,
      args,
      {
        encoding: "utf8",
        maxBuffer: 32 * 1024 * 1024,
        env: { ...process.env, GIT_TERMINAL_PROMPT: "0" },
      },
      (error, stdout, stderr) => {
        const exited = !error || typeof error.code === "number";
        resolve({
          status: error ? (exited ? error.code : null) : 0,
          stdout,
          stderr,
          error: exited ? undefined : error,
        });
      },
    );
    child.stdin?.end();
  });
}

export function runGitReadOnly(root, args) {
  return runReadOnlyCmd("git", ["-C", root, ...args]);
}

function remoteInfoOf(rawHost, rawPath) {
  const host = rawHost.toLowerCase();
  const pathPart = rawPath.replace(/^\/+/, "").replace(/\.git$/i, "");
  const parts = pathPart.split("/").filter(Boolean);
  if (parts.length < 2)
    return { host, owner: null, repoName: null, identity: `${host}/${pathPart}` };
  return {
    host,
    owner: parts[0],
    repoName: parts.slice(1).join("/"),
    identity: `${host}/${parts.join("/")}`,
  };
}

export function parseGitRemoteUrl(raw) {
  if (typeof raw !== "string") return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;

  const scp = trimmed.includes("://")
    ? null
    : /^(?:[^@\s/]+@)?([A-Za-z0-9.-]+):([^\s]+)$/.exec(trimmed);
  if (scp) return remoteInfoOf(scp[1], scp[2]);
  try {
    const parsed = new URL(trimmed);
    const info = remoteInfoOf(parsed.hostname, parsed.pathname);
    return info.host || info.owner ? info : null;
  } catch {
    return null;
  }
}

export function resolveGitRemoteInfo(root) {
  const check = runGitReadOnly(root, ["rev-parse", "--is-inside-work-tree"]);
  if (check.error || check.status !== 0 || check.stdout.trim() !== "true") {
    return { isGitRepo: false, parsed: null, isGitHub: false };
  }
  let urlRun = runGitReadOnly(root, ["remote", "get-url", "origin"]);
  if (urlRun.status !== 0 || !urlRun.stdout.trim()) {
    const listRun = runGitReadOnly(root, ["remote"]);
    const first =
      listRun.status === 0
        ? listRun.stdout
            .split(/\r?\n/)
            .map((s) => s.trim())
            .find(Boolean)
        : null;
    if (!first) {
      return { isGitRepo: true, parsed: null, isGitHub: false };
    }
    urlRun = runGitReadOnly(root, ["remote", "get-url", first]);
    if (urlRun.status !== 0 || !urlRun.stdout.trim()) {
      return { isGitRepo: true, parsed: null, isGitHub: false };
    }
  }
  const parsed = parseGitRemoteUrl(urlRun.stdout);
  const host = parsed?.host ?? "";
  const isGitHub = host === "github.com" || host.endsWith(".github.com");
  return { isGitRepo: true, parsed, isGitHub };
}

export function resolveRepoIdentity(root, remoteInfo = null) {
  const info = remoteInfo ?? resolveGitRemoteInfo(root);
  if (info.parsed?.identity) return info.parsed.identity;
  return root;
}

export function toRelPosixPath(root, fullPath) {
  const rel = relative(root, fullPath).replaceAll("\\", "/");
  if (!rel || rel === ".") return ".";
  if (rel.startsWith("/") || rel === ".." || rel.startsWith("../") || /^[A-Za-z]:/.test(rel)) {
    throw new Error(`path ${JSON.stringify(fullPath)} escapes read root ${JSON.stringify(root)}`);
  }
  return rel;
}

export function clampConfidence(rung, confidence) {
  const allowed = RUNG_MAX_CONFIDENCE[rung] ?? ["low"];
  if (allowed.includes(confidence)) return confidence;
  return allowed[0];
}

export function makeCandidate({
  id,
  dimension,
  summary,
  locations,
  evidence,
  rung,
  confidence,
  metrics,
  size_hint,
  human_gated = false,
}) {
  const cleanLocations = locations.map((loc) => {
    const out = { path: loc.path };
    if (Number.isInteger(loc.line) && loc.line >= 1) out.line = loc.line;
    return out;
  });
  const item = {
    id,
    dimension,
    summary,
    locations: cleanLocations,
    evidence,
    rung,
    confidence: clampConfidence(rung, confidence),
    human_gated: Boolean(human_gated),
  };
  if (metrics !== undefined) item.metrics = metrics;
  if (size_hint !== undefined) item.size_hint = size_hint;
  return item;
}

export function makeGap(code, surface, detail) {
  return { code, surface, detail };
}

export function buildEnvelope({
  script,
  repo,
  startedMs,
  candidates = [],
  gaps = [],
  ranAnyCheck = true,
}) {
  const sortedGaps = [...gaps].sort(
    (a, b) => cmp(a.code, b.code) || cmp(a.surface, b.surface) || cmp(a.detail, b.detail),
  );
  const sortedCandidates = ranAnyCheck
    ? [...candidates].sort((a, b) => a.rung - b.rung || cmp(a.id, b.id))
    : [];

  let status;
  if (!ranAnyCheck) {
    if (sortedGaps.length === 0) {
      sortedGaps.push(
        makeGap("no-checks-ran", "target", "no applicable checks could run against the target"),
      );
    }
    status = "gap";
  } else if (sortedGaps.length > 0) {
    status = "partial";
  } else {
    status = "ok";
  }

  return {
    schema_version: SCHEMA_VERSION,
    producer: { plugin: "improvement", skill: "find", script },
    repo,
    status,
    elapsed_ms: Math.max(0, Math.round(Date.now() - startedMs)),
    candidates: sortedCandidates,
    gaps: sortedGaps,
  };
}

export function formatEnvelopeText(envelope) {
  const lines = [
    `status: ${envelope.status} | repo: ${envelope.repo} | candidates: ${envelope.candidates.length} | gaps: ${envelope.gaps.length} | elapsed: ${envelope.elapsed_ms}ms`,
  ];
  for (const c of envelope.candidates) {
    const loc = c.locations[0];
    const where = loc.line ? `${loc.path}:${loc.line}` : loc.path;
    lines.push(`- [${c.dimension} rung ${c.rung} ${c.confidence}] ${c.summary} (${where})`);
    lines.push(`  evidence: ${c.evidence}`);
  }
  for (const g of envelope.gaps) {
    lines.push(`gap: ${g.code} (${g.surface}) - ${g.detail}`);
  }
  return `${lines.join("\n")}\n`;
}

export function isBinaryBuffer(buf) {
  const len = Math.min(buf.length, 4096);
  for (let i = 0; i < len; i += 1) {
    if (buf[i] === 0) return true;
  }
  return false;
}

export function readTextSafe(fullPath, maxBytes = 1024 * 1024) {
  try {
    const st = lstatSync(fullPath);
    if (st.isSymbolicLink() || !st.isFile() || st.size > maxBytes) return null;
    const buf = readFileSync(fullPath);
    if (isBinaryBuffer(buf)) return null;
    return buf.toString("utf8");
  } catch {
    return null;
  }
}

export function walkRepoFiles(root, { maxFiles = 5000 } = {}) {
  const files = [];
  let truncated = false;

  const visit = (dir) => {
    let entries;
    try {
      entries = readdirSync(dir, { withFileTypes: true });
    } catch {
      return;
    }
    entries.sort((a, b) => cmp(a.name, b.name));
    for (const entry of entries) {
      if (files.length >= maxFiles) {
        truncated = true;
        return;
      }
      if (entry.isSymbolicLink()) continue;
      const full = join(dir, entry.name);
      if (entry.isDirectory()) {
        if (SKIP_DIRS.has(entry.name)) continue;
        visit(full);
        if (truncated) return;
      } else if (entry.isFile()) {
        files.push({ full, rel: toRelPosixPath(root, full), name: entry.name });
      }
    }
  };

  visit(root);
  return { files, truncated };
}

export function walkRepoFilesWithGap(root, maxFiles, gaps) {
  const { files, truncated } = walkRepoFiles(root, { maxFiles });
  if (truncated) {
    gaps.push(
      makeGap(
        "file-limit-reached",
        "source tree",
        `stopped after ${maxFiles} files; pass --max-files to widen coverage`,
      ),
    );
  }
  return files;
}

export function isComposeFileName(name) {
  return /^(docker-)?compose(\.[^/]+)?\.ya?ml$/i.test(name);
}

export function isContainerFileName(name) {
  return /^(docker|container)file(\..+)?$/i.test(name) || isComposeFileName(name);
}

function shippedFile(rel) {
  let dir = import.meta.dirname;
  while (!existsSync(join(dir, rel)) && dirname(dir) !== dir) dir = dirname(dir);
  return join(dir, rel);
}

const ORG_RECORD_SCRIPT = shippedFile("reference/ecosystem-org-record.sh");
const NO_STANDARDS_REPOSITORY = 3;
const NAMED_BUT_UNREADABLE = 4;
const shellQuoted = (word) =>
  /^[A-Za-z0-9._:@/-]+$/.test(word) ? word : `'${word.replaceAll("'", "'\\''")}'`;

function organizationRecordsFailure(found, args) {
  if (found.status === NAMED_BUT_UNREADABLE) return found.stderr.trim();
  const cause =
    found.error?.message ??
    `bash ended with ${found.status ?? found.signal}: ${found.stderr.trim()}`;
  return `the organization's records were not read, so this report lacks them: ${cause}. Fix: make this command exit 0 or 3: bash ${args.map(shellQuoted).join(" ")}`;
}

function organizationRecords(root) {
  const args = [ORG_RECORD_SCRIPT, "--root", root];
  const found = spawnSync("bash", args, { encoding: "utf8" });
  if (found.status !== 0) {
    if (found.status !== NO_STANDARDS_REPOSITORY)
      process.stderr.write(`note: ${organizationRecordsFailure(found, args)}\n`);
    return [];
  }
  return found.stdout
    .split("\n")
    .filter(Boolean)
    .map((row) => {
      const [ecosystem, , rel] = row.split("\t");
      return [ecosystem, rel];
    });
}

export function readRecordedEcosystems(root) {
  const dir = join(root, "docs", "conventions", "ecosystems");
  const relByEcosystem = new Map(organizationRecords(root));
  try {
    const names = readdirSync(dir, { withFileTypes: true })
      .filter((entry) => entry.isFile() && /(?<!\.org)\.ya?ml$/i.test(entry.name))
      .map((entry) => entry.name)
      .sort(cmp);
    for (const name of names) {
      const ecosystem = name.replace(/(?:\.local)?\.ya?ml$/i, "").toLowerCase();
      relByEcosystem.set(ecosystem, `docs/conventions/ecosystems/${name}`);
    }
  } catch {}
  try {
    const parsed = JSON.parse(readFileSync(join(root, "automation.json"), "utf8"));
    const ecosystems = parsed?.conventions?.ecosystems;
    if (ecosystems && typeof ecosystems === "object" && !Array.isArray(ecosystems)) {
      for (const name of Object.keys(ecosystems).sort(cmp)) {
        relByEcosystem.set(name.toLowerCase(), `automation.json#conventions.ecosystems.${name}`);
      }
    }
  } catch {}
  return [...relByEcosystem]
    .map(([ecosystem, rel]) => ({ ecosystem, rel }))
    .sort((a, b) => cmp(a.ecosystem, b.ecosystem));
}

export function classifyRepoFiles(files) {
  const workflows = [];
  const containers = [];
  const manifests = [];
  const lockfiles = [];
  const runtimeFiles = [];

  for (const f of files) {
    const lower = f.name.toLowerCase();

    if (/^\.github\/workflows\/[^/]+\.ya?ml$/i.test(f.rel)) {
      workflows.push(f);
    }
    if (isContainerFileName(f.name)) containers.push(f);
    if (
      lower === "package.json" ||
      lower === "pyproject.toml" ||
      lower === "go.mod" ||
      lower === "cargo.toml" ||
      lower === "gemfile" ||
      lower === "pipfile" ||
      lower === "pom.xml" ||
      lower === "build.gradle" ||
      lower === "build.gradle.kts" ||
      lower === "composer.json" ||
      /^requirements[^/]*\.txt$/i.test(f.name) ||
      /\.csproj$/i.test(f.name) ||
      /\.fsproj$/i.test(f.name)
    ) {
      manifests.push(f);
    }
    if (
      lower === "package-lock.json" ||
      lower === "pnpm-lock.yaml" ||
      lower === "yarn.lock" ||
      lower === "poetry.lock" ||
      lower === "uv.lock" ||
      lower === "pipfile.lock" ||
      lower === "go.sum" ||
      lower === "cargo.lock" ||
      lower === "gemfile.lock" ||
      lower === "composer.lock"
    ) {
      lockfiles.push(f);
    }
    if (
      lower === ".nvmrc" ||
      lower === ".node-version" ||
      lower === ".python-version" ||
      lower === ".ruby-version" ||
      lower === ".java-version" ||
      lower === ".tool-versions" ||
      lower === "mise.toml" ||
      lower === ".mise.toml" ||
      lower === "rust-toolchain" ||
      lower === "rust-toolchain.toml" ||
      lower === "runtime.txt" ||
      lower === "global.json"
    ) {
      runtimeFiles.push(f);
    }
  }

  return { workflows, containers, manifests, lockfiles, runtimeFiles };
}

export function parseImageRef(rawImage) {
  const cleaned = rawImage.trim().replace(/^["']|["']$/g, "");
  if (!cleaned || cleaned.startsWith("$") || cleaned.includes("${{")) return null;
  const ref = cleaned.split(/\s+/)[0];
  if (/@sha256:[0-9a-f]{64}$/i.test(ref)) return null;
  const lastSlash = ref.lastIndexOf("/");
  const lastColon = ref.lastIndexOf(":");
  if (lastColon <= lastSlash) return { ref, floatingReason: "untagged (implicit :latest)" };
  const tag = ref.slice(lastColon + 1).toLowerCase();
  return {
    ref,
    baseName: ref.slice(lastSlash + 1, lastColon).toLowerCase(),
    tag,
    floatingReason: FLOATING_IMAGE_TAGS.has(tag) ? `floating :${tag} tag` : null,
  };
}

export function listContainerImages(relPath, content) {
  const images = [];
  const isCompose = /\.ya?ml$/i.test(relPath);
  const stageAliases = new Set();
  for (const [idx, rawLine] of content.split(/\r?\n/).entries()) {
    const stripped = rawLine.replace(/#.*$/, "").trim();
    if (isCompose) {
      const m = /^-?\s*image:\s*["']?([^\s"']+)["']?/.exec(stripped);
      if (m) images.push({ image: m[1], line: idx + 1 });
      continue;
    }
    const m = /^FROM\s+(?:--platform=\S+\s+)?(\S+)(?:\s+AS\s+(\S+))?/i.exec(stripped);
    if (!m) continue;
    const image = m[1];
    if (image.toLowerCase() !== "scratch" && !stageAliases.has(image.toLowerCase()))
      images.push({ image, line: idx + 1 });
    if (m[2]) stageAliases.add(m[2].toLowerCase());
  }
  return images;
}

export function isGeneratedFile(text, relPath) {
  if (!text) return false;
  if (/(^|\/)(generated|__generated__)\//i.test(relPath)) return true;
  const head = text.split(/\r?\n/, 6).join("\n");
  return /(?:\b(?:GENERATED from |DO NOT EDIT|Code generated by )|@generated\b)/.test(head);
}

export function checkGitGenerated(root, relPaths) {
  const excluded = new Set();
  if (relPaths.length === 0) return excluded;
  const run = runReadOnlyCmd(
    "git",
    ["-C", root, "check-attr", "--stdin", "-z", "linguist-generated", "linguist-vendored"],
    { input: `${relPaths.join("\0")}\0` },
  );
  if (run.error || run.status !== 0) return excluded;
  const parts = run.stdout.split("\0");
  for (let i = 0; i + 2 < parts.length; i += 3) {
    const file = parts[i];
    const value = parts[i + 2];
    if (value === "set" || value === "true") excluded.add(file);
  }
  return excluded;
}

export function escapeRegExp(text) {
  return text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

export function jsonKeyLine(content, key) {
  const m = new RegExp(`"${escapeRegExp(key)}"\\s*:`).exec(content);
  return m ? lineNumberAt(content, m.index) : 1;
}

export function lineNumberAt(text, index) {
  let line = 1;
  for (let i = text.indexOf("\n"); i !== -1 && i < index; i = text.indexOf("\n", i + 1)) line += 1;
  return line;
}

export function lowerMedian(values) {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.floor((sorted.length - 1) / 2)];
}

export function isTestFilePath(relPath) {
  return (
    /(^|\/)(tests?|__tests__|spec|specs|fixtures|__fixtures__|evals)\//i.test(relPath) ||
    /\.(test|spec)\.[^/]+$/i.test(relPath) ||
    /(^|\/)test_[^/]+\.py$/i.test(relPath) ||
    /_test\.(go|py|rb|rs|sh)$/i.test(relPath)
  );
}

export function basenameLower(relPath) {
  return basename(relPath).toLowerCase();
}
