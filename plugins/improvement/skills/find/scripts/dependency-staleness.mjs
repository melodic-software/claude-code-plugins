#!/usr/bin/env node
import { realpathSync } from "node:fs";
import { isAbsolute, relative, resolve as resolvePath } from "node:path";
import { fileURLToPath } from "node:url";
import {
  basenameLower,
  buildEnvelope,
  classifyRepoFiles,
  CliError,
  cmp,
  formatEnvelopeText,
  lineNumberAt,
  makeCandidate,
  makeGap,
  parseCommonArgs,
  readRecordedEcosystems,
  readTextSafe,
  resolveGitRemoteInfo,
  resolveReadRoot,
  resolveRepoIdentity,
  toRelPosixPath,
  walkRepoFiles,
} from "./stage1-lib.mjs";

const SCRIPT_REL = "skills/find/scripts/dependency-staleness.mjs";
const DIMENSION = "dependency-staleness";
const DEFAULT_MAJOR_LAG = 2;

const FLOATING_ACTION_REFS = new Set([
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

const FLOATING_IMAGE_TAGS = new Set(["latest", "main", "master", "edge", "nightly", "dev", "canary"]);

const EOL_RUNTIMES = {
  node: {
    12: "2022-04-30",
    14: "2023-04-30",
    15: "2021-06-01",
    16: "2023-09-11",
    17: "2022-06-01",
    18: "2025-04-30",
    19: "2023-06-01",
    20: "2026-04-30",
    21: "2024-06-01",
    22: "2027-04-30",
    23: "2025-06-01",
    24: "2028-04-30",
  },
  python: {
    "2.7": "2020-01-01",
    "3.6": "2021-12-23",
    "3.7": "2023-06-27",
    "3.8": "2024-10-07",
    "3.9": "2025-10-31",
    "3.10": "2026-10-31",
    "3.11": "2027-10-31",
    "3.12": "2028-10-31",
    "3.13": "2029-10-31",
  },
  go: {
    "1.17": "2022-08-02",
    "1.18": "2023-02-01",
    "1.19": "2023-08-08",
    "1.20": "2024-02-06",
    "1.21": "2024-08-13",
    "1.22": "2025-02-11",
    "1.23": "2025-08-12",
    "1.24": "2026-02-10",
    "1.25": "2026-08-11",
  },
  ruby: {
    "2.7": "2023-03-31",
    "3.0": "2024-04-23",
    "3.1": "2025-03-31",
    "3.2": "2026-03-31",
    "3.3": "2027-03-31",
  },
  dotnet: {
    "5.0": "2022-05-10",
    "6.0": "2024-11-12",
    "7.0": "2024-05-14",
    "8.0": "2026-11-10",
    "9.0": "2026-05-12",
    "10.0": "2028-11-14",
  },
  os: {
    "ubuntu:18.04": "2023-05-31",
    "ubuntu:20.04": "2025-05-31",
    "debian:buster": "2022-09-10",
    "debian:10": "2022-09-10",
    "debian:bullseye": "2024-08-14",
    "debian:11": "2024-08-14",
    "alpine:3.16": "2024-05-23",
    "alpine:3.17": "2024-11-22",
    "alpine:3.18": "2025-05-09",
    "alpine:3.19": "2025-11-01",
  },
  runner: {
    "ubuntu-18.04": "2023-04-01",
    "ubuntu-20.04": "2025-04-15",
    "windows-2019": "2025-06-30",
    "macos-11": "2024-06-28",
    "macos-12": "2024-12-03",
    "macos-13": "2025-12-04",
  },
};

const AUDIT_FILE_NAMES = new Set([
  "audit-report.json",
  "npm-audit.json",
  "pip-audit.json",
  "osv-report.json",
  "trivy-results.json",
  "cargo-audit.json",
  "govulncheck.json",
]);

const OUTDATED_FILE_NAMES = new Set([
  "outdated.json",
  "npm-outdated.json",
  "pnpm-outdated.json",
  "pip-outdated.json",
]);

function usage() {
  return [
    "Usage: node dependency-staleness.mjs [options]",
    "",
    "Read-only Stage 1 high-signal dependency and EOL staleness probe emitting candidate-handoff/v1.",
    "",
    "Options:",
    "  --repo <path>          Target repository path (default: .)",
    "  --json                 Emit candidate-handoff/v1 JSON on stdout",
    "  --unattended           Run strictly non-interactively (missing prerequisites become gaps)",
    `  --major-lag <n>        Minimum major-version lag to report (default: ${DEFAULT_MAJOR_LAG})`,
    "  --audit-file <path>    Local vulnerability audit JSON report to evaluate",
    "  --outdated-file <path> Local outdated-versions JSON snapshot to evaluate",
    "  --now <iso>            Override current UTC clock for deterministic EOL checks",
    "  --help, -h             Print this help",
  ].join("\n");
}

export function parseArgs(argv) {
  return parseCommonArgs(
    argv,
    {
      majorLag: DEFAULT_MAJOR_LAG,
      auditFile: null,
      outdatedFile: null,
      now: null,
    },
    (flag, nextValue, opts) => {
      if (flag === "--major-lag") {
        const raw = nextValue();
        const num = Number(raw);
        if (!/^[1-9]\d*$/.test(raw) || num > 50) {
          throw new CliError(`--major-lag ${JSON.stringify(raw)} must be a positive integer <= 50`);
        }
        opts.majorLag = num;
        return true;
      }
      if (flag === "--audit-file") {
        opts.auditFile = nextValue();
        return true;
      }
      if (flag === "--outdated-file") {
        opts.outdatedFile = nextValue();
        return true;
      }
      if (flag === "--now") {
        const raw = nextValue();
        const ms = Date.parse(raw);
        if (Number.isNaN(ms)) throw new CliError(`--now ${JSON.stringify(raw)} is not a valid ISO date`);
        opts.now = ms;
        return true;
      }
      return false;
    },
  );
}

export function parseSemver(raw) {
  if (typeof raw !== "string") return null;
  const cleaned = raw.trim().replace(/^[v=^~<>!*\s]+/, "");
  const m = /^(\d+)(?:\.(\d+))?(?:\.(\d+))?/.exec(cleaned);
  if (!m) return null;
  return {
    major: Number(m[1]),
    minor: m[2] !== undefined ? Number(m[2]) : 0,
    patch: m[3] !== undefined ? Number(m[3]) : 0,
  };
}

export function isEol(runtime, versionKey, nowMs) {
  const table = EOL_RUNTIMES[runtime];
  if (!table) return null;
  const eolDate = table[String(versionKey)];
  if (!eolDate) return null;
  const eolMs = Date.parse(`${eolDate}T00:00:00Z`);
  if (Number.isNaN(eolMs)) return null;
  return nowMs >= eolMs ? eolDate : null;
}

function checkImageFloatingOrEol(rawImage, nowMs) {
  const cleaned = rawImage.trim().replace(/^["']|["']$/g, "");
  if (!cleaned || cleaned.startsWith("$") || cleaned.includes("${{")) return { unpinned: null, eol: null };
  const withoutArgs = cleaned.split(/\s+/)[0];
  if (/@sha256:[0-9a-f]{64}$/i.test(withoutArgs)) return { unpinned: null, eol: null };

  const lastSlash = withoutArgs.lastIndexOf("/");
  const lastColon = withoutArgs.lastIndexOf(":");
  if (lastColon <= lastSlash) {
    return { unpinned: { ref: withoutArgs, reason: "untagged (implicit :latest)" }, eol: null };
  }
  const repoPart = withoutArgs.slice(0, lastColon).toLowerCase();
  const baseName = repoPart.slice(repoPart.lastIndexOf("/") + 1);
  const tag = withoutArgs.slice(lastColon + 1).toLowerCase();

  if (FLOATING_IMAGE_TAGS.has(tag)) {
    return { unpinned: { ref: withoutArgs, reason: `floating :${tag} tag` }, eol: null };
  }

  let eol = null;
  const osKey = `${baseName}:${tag.split("-")[0]}`;
  const osEol = isEol("os", osKey, nowMs);
  if (osEol) {
    eol = { runtime: osKey, version: tag, eolDate: osEol };
  } else if (baseName === "node") {
    const m = /^(\d+)/.exec(tag);
    const d = m ? isEol("node", m[1], nowMs) : null;
    if (d) eol = { runtime: "node", version: m[1], eolDate: d };
  } else if (baseName === "python") {
    const m = /^(\d+\.\d+)/.exec(tag);
    const d = m ? isEol("python", m[1], nowMs) : null;
    if (d) eol = { runtime: "python", version: m[1], eolDate: d };
  } else if (baseName === "golang" || baseName === "go") {
    const m = /^(\d+\.\d+)/.exec(tag);
    const d = m ? isEol("go", m[1], nowMs) : null;
    if (d) eol = { runtime: "go", version: m[1], eolDate: d };
  } else if (baseName === "ruby") {
    const m = /^(\d+\.\d+)/.exec(tag);
    const d = m ? isEol("ruby", m[1], nowMs) : null;
    if (d) eol = { runtime: "ruby", version: m[1], eolDate: d };
  }

  return { unpinned: null, eol };
}

export function checkRuntimeFiles(runtimeFiles, manifests, nowMs) {
  const eolFindings = [];
  const addEol = (runtime, version, eolDate, path, line) => {
    eolFindings.push({ runtime, version: String(version), eolDate, path, line });
  };

  for (const rf of runtimeFiles) {
    const content = readTextSafe(rf.full);
    if (content === null) continue;
    const base = basenameLower(rf.rel);

    if (base === ".nvmrc" || base === ".node-version") {
      const m = /v?(\d+)/.exec(content.trim());
      if (m) {
        const d = isEol("node", m[1], nowMs);
        if (d) addEol("node", m[1], d, rf.rel, 1);
      }
    } else if (base === ".python-version" || base === "runtime.txt") {
      const m = /(\d+\.\d+)/.exec(content.trim());
      if (m) {
        const d = isEol("python", m[1], nowMs);
        if (d) addEol("python", m[1], d, rf.rel, 1);
      }
    } else if (base === ".ruby-version") {
      const m = /(\d+\.\d+)/.exec(content.trim());
      if (m) {
        const d = isEol("ruby", m[1], nowMs);
        if (d) addEol("ruby", m[1], d, rf.rel, 1);
      }
    } else if (base === "global.json") {
      try {
        const parsed = JSON.parse(content);
        const m = /^(\d+\.\d+)/.exec(String(parsed?.sdk?.version ?? ""));
        if (m) {
          const d = isEol("dotnet", m[1], nowMs);
          if (d) addEol("dotnet", m[1], d, rf.rel, 1);
        }
      } catch {
      }
    } else if (base === ".tool-versions" || base === "mise.toml" || base === ".mise.toml") {
      const lines = content.split(/\r?\n/);
      for (let i = 0; i < lines.length; i += 1) {
        const line = lines[i].replace(/#.*$/, "").trim();
        if (!line) continue;
        const m = /^(nodejs|node|python|go|golang|ruby|dotnet)\s*[=\s]\s*["']?v?(\d+(?:\.\d+)?)/i.exec(line);
        if (!m) continue;
        const tool = m[1].toLowerCase() === "nodejs" ? "node" : m[1].toLowerCase() === "golang" ? "go" : m[1].toLowerCase();
        const key = tool === "node" ? m[2].split(".")[0] : m[2];
        const d = isEol(tool, key, nowMs);
        if (d) addEol(tool, key, d, rf.rel, i + 1);
      }
    }
  }

  for (const mf of manifests) {
    const content = readTextSafe(mf.full);
    if (content === null) continue;
    const base = basenameLower(mf.rel);

    if (base === "package.json") {
      try {
        const parsed = JSON.parse(content);
        const nodeEngine = parsed?.engines?.node;
        if (typeof nodeEngine === "string") {
          const trimmed = nodeEngine.trim();
          const pinnedMatch = /^(?:v|=|\^|~)?(\d+)(?:\.\d+|\.x|\.\*)*$/.exec(trimmed);
          const upperMatch = /<=?\s*v?(\d+)/.exec(trimmed);
          let targetMajor = null;
          if (pinnedMatch) {
            targetMajor = Number(pinnedMatch[1]);
          } else if (upperMatch) {
            targetMajor = trimmed.includes("<=") ? Number(upperMatch[1]) : Number(upperMatch[1]) - 1;
          }
          if (targetMajor !== null) {
            const d = isEol("node", String(targetMajor), nowMs);
            if (d) {
              const idx = content.indexOf('"node"');
              addEol("node", targetMajor, d, mf.rel, idx >= 0 ? lineNumberAt(content, idx) : 1);
            }
          }
        }
      } catch {
      }
    } else if (base === "go.mod") {
      const m = /^go\s+(\d+\.\d+)/m.exec(content);
      if (m) {
        const d = isEol("go", m[1], nowMs);
        if (d) addEol("go", m[1], d, mf.rel, lineNumberAt(content, m.index));
      }
    } else if (base === "pyproject.toml") {
      const m = /requires-python\s*=\s*["']([^"']+)["']/.exec(content);
      if (m) {
        const spec = m[1].trim();
        const pinned = /^==\s*(\d+\.\d+)/.exec(spec);
        const upper = /<\s*(\d+)\.(\d+)/.exec(spec);
        let targetPy = null;
        if (pinned) targetPy = pinned[1];
        else if (upper && Number(upper[2]) > 0) targetPy = `${upper[1]}.${Number(upper[2]) - 1}`;
        if (targetPy) {
          const d = isEol("python", targetPy, nowMs);
          if (d) addEol("python", targetPy, d, mf.rel, lineNumberAt(content, m.index));
        }
      }
    } else if (base.endsWith(".csproj") || base.endsWith(".fsproj")) {
      for (const m of content.matchAll(/<TargetFrameworks?>([^<]+)<\/TargetFrameworks?>/gi)) {
        for (const tfm of m[1].split(";")) {
          const net = /^net(\d+\.\d+)$/i.exec(tfm.trim());
          if (net) {
            const d = isEol("dotnet", net[1], nowMs);
            if (d) addEol("dotnet", net[1], d, mf.rel, lineNumberAt(content, m.index));
          } else if (/^netcoreapp\d+\.\d+$/i.test(tfm.trim())) {
            addEol("dotnet", tfm.trim(), "2022-12-13", mf.rel, lineNumberAt(content, m.index));
          }
        }
      }
    }
  }

  return eolFindings;
}

export function checkManifestUnpinned(manifests) {
  const unpinned = [];
  for (const mf of manifests) {
    const content = readTextSafe(mf.full);
    if (content === null) continue;
    const base = basenameLower(mf.rel);

    if (base === "package.json") {
      let parsed;
      try {
        parsed = JSON.parse(content);
      } catch {
        continue;
      }
      for (const section of ["dependencies", "devDependencies", "peerDependencies", "optionalDependencies"]) {
        const deps = parsed?.[section];
        if (!deps || typeof deps !== "object") continue;
        for (const [pkg, rawSpec] of Object.entries(deps)) {
          if (typeof rawSpec !== "string") continue;
          const spec = rawSpec.trim();
          const low = spec.toLowerCase();
          let reason = null;
          if (low === "*" || low === "latest" || low === "next" || low === "canary") {
            reason = `floating version spec ${JSON.stringify(spec)}`;
          } else if (/^(?:git\+)?https?:\/\/.+$/i.test(spec) && !/#[0-9a-f]{7,40}$/i.test(spec) && !/#semver:/i.test(spec)) {
            reason = "unpinned git dependency URL (no commit SHA or semver tag)";
          }
          if (reason) {
            const m = new RegExp(`"${pkg.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}"\\s*:`).exec(content);
            unpinned.push({
              path: mf.rel,
              line: m ? lineNumberAt(content, m.index) : 1,
              ref: `${pkg}@${spec}`,
              reason,
            });
          }
        }
      }
    } else if (/^requirements[^/]*\.txt$/i.test(base)) {
      const lines = content.split(/\r?\n/);
      for (let i = 0; i < lines.length; i += 1) {
        const line = lines[i].replace(/#.*$/, "").trim();
        if (!line || line.startsWith("-")) continue;
        if (/^git\+https?:\/\/.+@(main|master|head|dev|develop)$/i.test(line)) {
          unpinned.push({
            path: mf.rel,
            line: i + 1,
            ref: line,
            reason: "floating git branch reference in requirements",
          });
        }
      }
    }
  }
  return unpinned;
}

export function checkWorkflowsAndContainers(workflows, containers, nowMs) {
  const unpinnedByFile = new Map();
  const eolFindings = [];
  const actionVersions = new Map();

  const addUnpinned = (path, item) => {
    if (!unpinnedByFile.has(path)) unpinnedByFile.set(path, []);
    unpinnedByFile.get(path).push(item);
  };

  for (const wf of workflows) {
    const content = readTextSafe(wf.full);
    if (content === null) continue;
    const lines = content.split(/\r?\n/);
    for (let i = 0; i < lines.length; i += 1) {
      const stripped = lines[i].replace(/#.*$/, "");
      const lineNo = i + 1;

      const usesMatch = /^\s*-?\s*uses:\s*["']?([^\s"']+)["']?/.exec(stripped);
      if (usesMatch) {
        const target = usesMatch[1];
        if (target.startsWith("docker://")) {
          const check = checkImageFloatingOrEol(target.slice("docker://".length), nowMs);
          if (check.unpinned) addUnpinned(wf.rel, { line: lineNo, ...check.unpinned });
          if (check.eol) eolFindings.push({ ...check.eol, path: wf.rel, line: lineNo });
        } else if (!target.startsWith("./") && !target.startsWith("../")) {
          const atIdx = target.lastIndexOf("@");
          if (atIdx !== -1) {
            const actionName = target.slice(0, atIdx).toLowerCase();
            const ref = target.slice(atIdx + 1);
            if (FLOATING_ACTION_REFS.has(ref.toLowerCase())) {
              addUnpinned(wf.rel, { line: lineNo, ref: target, reason: `floating @${ref} branch/tag` });
            } else {
              const vm = /^v(\d+)/i.exec(ref);
              if (vm) {
                const major = Number(vm[1]);
                if (!actionVersions.has(actionName)) actionVersions.set(actionName, []);
                actionVersions.get(actionName).push({ major, path: wf.rel, line: lineNo, ref: target });
              }
            }
          }
        }
      }

      const imageMatch = /^\s*-?\s*image:\s*["']?([^\s"']+)["']?/.exec(stripped);
      if (imageMatch) {
        const check = checkImageFloatingOrEol(imageMatch[1], nowMs);
        if (check.unpinned) addUnpinned(wf.rel, { line: lineNo, ...check.unpinned });
        if (check.eol) eolFindings.push({ ...check.eol, path: wf.rel, line: lineNo });
      }

      const runnerMatch = /^\s*runs-on:\s*["']?([a-z0-9._-]+)["']?/i.exec(stripped);
      if (runnerMatch) {
        const r = runnerMatch[1].toLowerCase();
        const d = isEol("runner", r, nowMs);
        if (d) eolFindings.push({ runtime: `runner:${r}`, version: r, eolDate: d, path: wf.rel, line: lineNo });
      }

      const rtMatch = /^\s*(node|python|go|ruby)-version:\s*["']?v?(\d+(?:\.\d+)?)["']?/i.exec(stripped);
      if (rtMatch) {
        const rt = rtMatch[1].toLowerCase();
        const key = rt === "node" ? rtMatch[2].split(".")[0] : rtMatch[2];
        const d = isEol(rt, key, nowMs);
        if (d) eolFindings.push({ runtime: rt, version: key, eolDate: d, path: wf.rel, line: lineNo });
      }
    }
  }

  for (const cf of containers) {
    const content = readTextSafe(cf.full);
    if (content === null) continue;
    const lines = content.split(/\r?\n/);
    const isCompose = /\.ya?ml$/i.test(cf.rel);
    const stageAliases = new Set();

    for (let i = 0; i < lines.length; i += 1) {
      const stripped = lines[i].replace(/#.*$/, "").trim();
      const lineNo = i + 1;
      if (isCompose) {
        const m = /^-?\s*image:\s*["']?([^\s"']+)["']?/.exec(stripped);
        if (!m) continue;
        const check = checkImageFloatingOrEol(m[1], nowMs);
        if (check.unpinned) addUnpinned(cf.rel, { line: lineNo, ...check.unpinned });
        if (check.eol) eolFindings.push({ ...check.eol, path: cf.rel, line: lineNo });
      } else {
        const m = /^FROM\s+(?:--platform=\S+\s+)?(\S+)(?:\s+AS\s+(\S+))?/i.exec(stripped);
        if (!m) continue;
        const img = m[1];
        if (m[2]) stageAliases.add(m[2].toLowerCase());
        if (img.toLowerCase() === "scratch" || stageAliases.has(img.toLowerCase())) continue;
        const check = checkImageFloatingOrEol(img, nowMs);
        if (check.unpinned) addUnpinned(cf.rel, { line: lineNo, ...check.unpinned });
        if (check.eol) eolFindings.push({ ...check.eol, path: cf.rel, line: lineNo });
      }
    }
  }

  return { unpinnedByFile, eolFindings, actionVersions };
}

/**
 * Compare current vs latest version pairs and return ONLY packages whose major lag >= majorLag.
 * Minor and patch differences always return zero findings.
 */
export function evaluateOutdatedEntries(entries, majorLag = DEFAULT_MAJOR_LAG) {
  const lagged = [];
  for (const entry of entries) {
    const cur = parseSemver(entry.current);
    const lat = parseSemver(entry.latest);
    if (!cur || !lat) continue;
    const delta = lat.major - cur.major;
    if (delta >= majorLag) {
      lagged.push({
        pkg: entry.pkg,
        current: entry.current,
        latest: entry.latest,
        majorLag: delta,
        path: entry.path,
        line: entry.line,
      });
    }
  }
  return lagged.sort((a, b) => b.majorLag - a.majorLag || cmp(a.pkg, b.pkg));
}

export function parseOutdatedJson(rawText, sourceRelPath) {
  let parsed;
  try {
    parsed = JSON.parse(rawText);
  } catch {
    return [];
  }
  const entries = [];
  if (Array.isArray(parsed)) {
    for (const item of parsed) {
      const pkg = item?.name ?? item?.package;
      const current = item?.version ?? item?.current;
      const latest = item?.latest_version ?? item?.latest;
      if (pkg && current && latest) {
        entries.push({ pkg: String(pkg), current: String(current), latest: String(latest), path: sourceRelPath });
      }
    }
  } else if (parsed && typeof parsed === "object") {
    for (const [pkg, info] of Object.entries(parsed)) {
      if (!info || typeof info !== "object") continue;
      if (info.current && info.latest) {
        entries.push({ pkg, current: String(info.current), latest: String(info.latest), path: sourceRelPath });
      }
    }
  }
  return entries;
}

export function parseAuditJson(rawText, sourceRelPath) {
  let parsed;
  try {
    parsed = JSON.parse(rawText);
  } catch {
    return [];
  }
  const advisories = [];

  if (parsed?.vulnerabilities && typeof parsed.vulnerabilities === "object" && !Array.isArray(parsed.vulnerabilities)) {
    if (Array.isArray(parsed.vulnerabilities.list)) {
      for (const item of parsed.vulnerabilities.list) {
        const adv = item?.advisory;
        if (!adv) continue;
        advisories.push({
          id: String(adv.id ?? "advisory"),
          pkg: String(adv.package ?? item?.package?.name ?? "unknown"),
          severity: String(adv.cvss ?? "high").toLowerCase(),
          title: String(adv.title ?? adv.id ?? "security advisory"),
          path: sourceRelPath,
        });
      }
    } else {
      for (const [pkg, info] of Object.entries(parsed.vulnerabilities)) {
        const sev = String(info?.severity ?? "").toLowerCase();
        if (sev !== "high" && sev !== "critical" && sev !== "moderate") continue;
        const viaList = Array.isArray(info?.via) ? info.via : [];
        const advObj = viaList.find((v) => v && typeof v === "object");
        advisories.push({
          id: String(advObj?.source ?? advObj?.url ?? `${pkg}-${sev}`),
          pkg,
          severity: sev,
          title: String(advObj?.title ?? `${sev} vulnerability in ${pkg}`),
          path: sourceRelPath,
        });
      }
    }
  }

  if (Array.isArray(parsed?.dependencies)) {
    for (const dep of parsed.dependencies) {
      if (!Array.isArray(dep?.vulns)) continue;
      for (const v of dep.vulns) {
        advisories.push({
          id: String(v.id ?? "advisory"),
          pkg: String(dep.name ?? "unknown"),
          severity: "high",
          title: String(v.description ?? v.id ?? "vulnerability").slice(0, 120),
          path: sourceRelPath,
        });
      }
    }
  }

  if (Array.isArray(parsed?.results)) {
    for (const res of parsed.results) {
      for (const p of res?.packages ?? []) {
        for (const v of p?.vulnerabilities ?? []) {
          advisories.push({
            id: String(v.id ?? "OSV"),
            pkg: String(p?.package?.name ?? "unknown"),
            severity: "high",
            title: String(v.summary ?? v.id ?? "OSV advisory"),
            path: sourceRelPath,
          });
        }
      }
    }
  }

  if (Array.isArray(parsed?.Results)) {
    for (const res of parsed.Results) {
      for (const v of res?.Vulnerabilities ?? []) {
        const sev = String(v?.Severity ?? "").toLowerCase();
        if (sev !== "high" && sev !== "critical" && sev !== "medium") continue;
        advisories.push({
          id: String(v.VulnerabilityID ?? "CVE"),
          pkg: String(v.PkgName ?? "unknown"),
          severity: sev,
          title: String(v.Title ?? v.VulnerabilityID ?? "vulnerability"),
          path: sourceRelPath,
        });
      }
    }
  }

  return advisories;
}

export function runDependencyStaleness(opts) {
  const startedMs = Date.now();
  const root = resolveReadRoot(opts.repo);
  const remoteInfo = resolveGitRemoteInfo(root);
  const repoId = resolveRepoIdentity(root, remoteInfo);
  const nowMs = opts.now ?? Date.now();

  const candidates = [];
  const gaps = [];

  const { files } = walkRepoFiles(root);
  const classified = classifyRepoFiles(files);
  const recordedEcosystems = readRecordedEcosystems(root);

  const localAuditFiles = files.filter((f) => AUDIT_FILE_NAMES.has(basenameLower(f.rel)));
  const localOutdatedFiles = files.filter((f) => OUTDATED_FILE_NAMES.has(basenameLower(f.rel)));

  const safeRelOrDot = (absPath) => {
    const relPath = relative(root, absPath).replaceAll("\\", "/");
    if (!relPath || relPath === "." || relPath.startsWith("..") || isAbsolute(relPath)) return ".";
    return toRelPosixPath(root, absPath);
  };

  if (opts.auditFile) {
    const abs = resolvePath(root, opts.auditFile);
    localAuditFiles.push({ full: abs, rel: safeRelOrDot(abs), name: basenameLower(abs) });
  }
  if (opts.outdatedFile) {
    const abs = resolvePath(root, opts.outdatedFile);
    localOutdatedFiles.push({ full: abs, rel: safeRelOrDot(abs), name: basenameLower(abs) });
  }

  const hasAnySurface =
    classified.manifests.length > 0 ||
    classified.lockfiles.length > 0 ||
    classified.runtimeFiles.length > 0 ||
    classified.workflows.length > 0 ||
    classified.containers.length > 0 ||
    localAuditFiles.length > 0 ||
    localOutdatedFiles.length > 0;

  if (!hasAnySurface) {
    gaps.push(
      makeGap(
        "manifests-missing",
        "dependency manifests",
        "no dependency manifests, lockfiles, runtime pins, workflows, container files, or audit reports found",
      ),
    );
    return buildEnvelope({
      script: SCRIPT_REL,
      repo: repoId,
      startedMs,
      candidates: [],
      gaps,
      ranAnyCheck: false,
    });
  }

  const runtimeEols = checkRuntimeFiles(classified.runtimeFiles, classified.manifests, nowMs);
  const wfContainer = checkWorkflowsAndContainers(classified.workflows, classified.containers, nowMs);
  const allEols = [...runtimeEols, ...wfContainer.eolFindings];
  const seenEol = new Set();

  for (const item of allEols) {
    const key = `${item.runtime}:${item.version}:${item.path}`;
    if (seenEol.has(key)) continue;
    seenEol.add(key);
    candidates.push(
      makeCandidate({
        id: `${DIMENSION}:eol-runtime:${item.runtime}-${item.version}:${item.path}`,
        dimension: DIMENSION,
        summary: `EOL runtime ${item.runtime} ${item.version} pinned in ${item.path} (EOL ${item.eolDate})`,
        locations: [{ path: item.path, line: item.line }],
        evidence: `${item.runtime} ${item.version} reached end-of-life on ${item.eolDate} (declared in ${item.path}:${item.line}) - rung 2`,
        rung: 2,
        confidence: "medium-high",
        metrics: {
          kind: "eol-runtime",
          runtime: item.runtime,
          version: item.version,
          eol_date: item.eolDate,
          recorded_ecosystems: recordedEcosystems.map((e) => e.ecosystem),
        },
        size_hint: "M",
        human_gated: false,
      }),
    );
  }

  const manifestUnpinned = checkManifestUnpinned(classified.manifests);
  for (const item of manifestUnpinned) {
    if (!wfContainer.unpinnedByFile.has(item.path)) wfContainer.unpinnedByFile.set(item.path, []);
    wfContainer.unpinnedByFile.get(item.path).push({ line: item.line, ref: item.ref, reason: item.reason });
  }

  for (const [relPath, items] of [...wfContainer.unpinnedByFile.entries()].sort((a, b) => cmp(a[0], b[0]))) {
    candidates.push(
      makeCandidate({
        id: `${DIMENSION}:unpinned:${relPath}`,
        dimension: DIMENSION,
        summary: `${relPath} has ${items.length} floating or unpinned dependency/action/image reference(s)`,
        locations: items.map((u) => ({ path: relPath, line: u.line })),
        evidence: `unpinned references in ${relPath}: ${items.map((u) => `${u.ref} (${u.reason})`).join(", ")} - rung 3`,
        rung: 3,
        confidence: "medium-low",
        metrics: {
          kind: "unpinned",
          count: items.length,
          refs: items,
        },
        size_hint: "S",
        human_gated: false,
      }),
    );
  }

  if (localAuditFiles.length > 0) {
    const seenAdv = new Set();
    for (const af of localAuditFiles) {
      const text = readTextSafe(af.full);
      if (text === null) {
        gaps.push(makeGap("audit-file-unreadable", af.rel, `could not read local audit report ${af.rel}`));
        continue;
      }
      const advisories = parseAuditJson(text, af.rel);
      for (const adv of advisories) {
        const k = `${adv.pkg}:${adv.id}`;
        if (seenAdv.has(k)) continue;
        seenAdv.add(k);
        candidates.push(
          makeCandidate({
            id: `${DIMENSION}:advisory:${adv.pkg}:${adv.id}`,
            dimension: DIMENSION,
            summary: `active ${adv.severity} advisory ${adv.id} affects ${adv.pkg}`,
            locations: [{ path: adv.path }],
            evidence: `${adv.id} (${adv.severity}) on ${adv.pkg}: ${adv.title} (from ${adv.path}) - rung 2`,
            rung: 2,
            confidence: "medium-high",
            metrics: {
              kind: "advisory",
              advisory_id: adv.id,
              package: adv.pkg,
              severity: adv.severity,
            },
            size_hint: "S",
            human_gated: false,
          }),
        );
      }
    }
  } else if (classified.manifests.length > 0) {
    gaps.push(
      makeGap(
        "advisory-data-missing",
        "vulnerability advisories",
        "no local audit report present; offline Stage 1 skips network CVE queries (supply --audit-file to evaluate advisories)",
      ),
    );
  }

  const outdatedInputs = [];
  for (const ofile of localOutdatedFiles) {
    const text = readTextSafe(ofile.full);
    if (text === null) {
      gaps.push(makeGap("outdated-file-unreadable", ofile.rel, `could not read outdated snapshot ${ofile.rel}`));
      continue;
    }
    outdatedInputs.push(...parseOutdatedJson(text, ofile.rel));
  }

  for (const [actionName, uses] of wfContainer.actionVersions.entries()) {
    const maxMajor = Math.max(...uses.map((u) => u.major));
    for (const u of uses) {
      if (maxMajor - u.major >= opts.majorLag) {
        outdatedInputs.push({
          pkg: actionName,
          current: `${u.major}.0.0`,
          latest: `${maxMajor}.0.0`,
          path: u.path,
          line: u.line,
        });
      }
    }
  }

  const rootPkg = classified.manifests.find((m) => m.rel === "package.json");
  const rootLock = classified.lockfiles.find((l) => l.rel === "package-lock.json");
  if (rootPkg && rootLock) {
    const pkgText = readTextSafe(rootPkg.full);
    const lockText = readTextSafe(rootLock.full, 10 * 1024 * 1024);
    if (pkgText && lockText) {
      try {
        const pkgJson = JSON.parse(pkgText);
        const lockJson = JSON.parse(lockText);
        const lockPackages = lockJson?.packages ?? {};
        for (const section of ["dependencies", "devDependencies"]) {
          for (const [dep, spec] of Object.entries(pkgJson?.[section] ?? {})) {
            const locked = lockPackages[`node_modules/${dep}`]?.version ?? lockJson?.dependencies?.[dep]?.version;
            if (typeof spec === "string" && typeof locked === "string") {
              const s = parseSemver(spec);
              const l = parseSemver(locked);
              if (s && l && Math.abs(s.major - l.major) >= opts.majorLag) {
                const lowVer = s.major < l.major ? spec : locked;
                const highVer = s.major < l.major ? locked : spec;
                outdatedInputs.push({
                  pkg: dep,
                  current: lowVer,
                  latest: highVer,
                  path: rootLock.rel,
                });
              }
            }
          }
        }
      } catch {
      }
    }
  }

  const majorLagged = evaluateOutdatedEntries(outdatedInputs, opts.majorLag);
  const seenLag = new Set();
  for (const item of majorLagged) {
    const k = `${item.pkg}:${item.current}:${item.latest}`;
    if (seenLag.has(k)) continue;
    seenLag.add(k);
    const loc = item.line ? { path: item.path, line: item.line } : { path: item.path };
    candidates.push(
      makeCandidate({
        id: `${DIMENSION}:major-lag:${item.pkg}`,
        dimension: DIMENSION,
        summary: `${item.pkg} lags by ${item.majorLag} major versions (${item.current} vs ${item.latest})`,
        locations: [loc],
        evidence: `${item.pkg} is at ${item.current} while ${item.latest} is available (${item.majorLag} major versions behind, threshold >= ${opts.majorLag}) - rung 2`,
        rung: 2,
        confidence: "medium-high",
        metrics: {
          kind: "major-lag",
          package: item.pkg,
          current: item.current,
          latest: item.latest,
          major_lag: item.majorLag,
          threshold: opts.majorLag,
        },
        size_hint: "M",
        human_gated: false,
      }),
    );
  }

  return buildEnvelope({
    script: SCRIPT_REL,
    repo: repoId,
    startedMs,
    candidates,
    gaps,
    ranAnyCheck: true,
  });
}

function main(argv) {
  let opts;
  try {
    opts = parseArgs(argv);
    if (opts.help) {
      process.stdout.write(`${usage()}\n`);
      return 0;
    }
    const envelope = runDependencyStaleness(opts);
    process.stdout.write(opts.json ? `${JSON.stringify(envelope, null, 2)}\n` : formatEnvelopeText(envelope));
    return 0;
  } catch (err) {
    if (err instanceof CliError) {
      process.stderr.write(`error: ${err.message}\n`);
      return 2;
    }
    throw err;
  }
}

const isEntry = (() => {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
})();

if (isEntry) {
  process.exitCode = main(process.argv.slice(2));
}
