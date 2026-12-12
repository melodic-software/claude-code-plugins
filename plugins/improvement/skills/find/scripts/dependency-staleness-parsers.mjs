import { cmp } from "./stage1-lib.mjs";

export const DEFAULT_MAJOR_LAG = 2;

export const EOL_TABLE_AS_OF = "2026-12-02";

export const EOL_RUNTIMES = {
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
    "9.0": "2026-11-10",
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

function parseVersionTuple(raw) {
  const m = /^(\d+)(?:\.(\d+))?$/.exec(String(raw).trim());
  if (!m) return null;
  return [Number(m[1]), m[2] !== undefined ? Number(m[2]) : 0];
}

function compareTuples(a, b) {
  return a[0] !== b[0] ? a[0] - b[0] : a[1] - b[1];
}

function findFloorEolDate(runtime, versionKey, table) {
  let prefix = "";
  let verStr = String(versionKey).trim();
  if (runtime === "os") {
    const colon = verStr.indexOf(":");
    if (colon === -1) return null;
    prefix = verStr.slice(0, colon + 1);
    verStr = verStr.slice(colon + 1);
  }
  const target = parseVersionTuple(verStr);
  if (!target) return null;

  const entries = [];
  for (const [k, date] of Object.entries(table)) {
    if (prefix && !k.startsWith(prefix)) continue;
    const rawPart = prefix ? k.slice(prefix.length) : k;
    const tuple = parseVersionTuple(rawPart);
    if (tuple) entries.push({ tuple, date });
  }
  if (entries.length === 0) return null;

  const hasMinor = /^\d+\.\d+$/.test(verStr);
  const sameMajor = entries.filter((e) => e.tuple[0] === target[0]);
  if (sameMajor.length > 0 && !hasMinor) return null;
  const pool = sameMajor.length > 0 ? sameMajor : entries;
  pool.sort((a, b) => compareTuples(a.tuple, b.tuple));
  const lowest = pool[0];
  return compareTuples(target, lowest.tuple) < 0 ? lowest.date : null;
}

export function isEol(runtime, versionKey, nowMs) {
  const table = EOL_RUNTIMES[runtime];
  if (!table) return null;
  const eolDate = table[String(versionKey)] ?? findFloorEolDate(runtime, versionKey, table);
  if (!eolDate) return null;
  const eolMs = Date.parse(`${eolDate}T00:00:00Z`);
  if (Number.isNaN(eolMs)) return null;
  return nowMs >= eolMs ? eolDate : null;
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
  } catch (err) {
    return { ok: false, entries: [], error: `invalid JSON: ${err.message}` };
  }
  if (parsed === null || typeof parsed !== "object") {
    return { ok: false, entries: [], error: "expected JSON object or array" };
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
  } else {
    for (const [pkg, info] of Object.entries(parsed)) {
      if (!info || typeof info !== "object") continue;
      if (info.current && info.latest) {
        entries.push({ pkg, current: String(info.current), latest: String(info.latest), path: sourceRelPath });
      }
    }
  }
  return { ok: true, entries, error: null };
}

export function parseAuditJson(rawText, sourceRelPath) {
  let parsed;
  try {
    parsed = JSON.parse(rawText);
  } catch (err) {
    return { ok: false, advisories: [], error: `invalid JSON: ${err.message}` };
  }
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    return { ok: false, advisories: [], error: "expected top-level JSON object" };
  }
  const advisories = [];
  let recognized = false;

  if (parsed?.vulnerabilities && typeof parsed.vulnerabilities === "object" && !Array.isArray(parsed.vulnerabilities)) {
    recognized = true;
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
        const viaList = Array.isArray(info?.via) ? info.via : [];
        const advObjs = viaList.filter((v) => v && typeof v === "object");
        if (advObjs.length === 0) continue;
        for (const advObj of advObjs) {
          const sev = String(advObj.severity ?? info?.severity ?? "").toLowerCase();
          if (sev !== "high" && sev !== "critical" && sev !== "moderate") continue;
          advisories.push({
            id: String(advObj.source ?? advObj.url ?? advObj.name ?? `${pkg}-${sev}`),
            pkg,
            severity: sev,
            title: String(advObj.title ?? `${sev} vulnerability in ${pkg}`),
            path: sourceRelPath,
          });
        }
      }
    }
  }

  if (parsed?.advisories && typeof parsed.advisories === "object" && !Array.isArray(parsed.advisories)) {
    recognized = true;
    for (const [advKey, adv] of Object.entries(parsed.advisories)) {
      if (!adv || typeof adv !== "object") continue;
      const sev = String(adv.severity ?? "").toLowerCase();
      if (sev !== "high" && sev !== "critical" && sev !== "moderate") continue;
      const pkg = String(adv.module_name ?? adv.package ?? "unknown");
      advisories.push({
        id: String(adv.github_advisory_id ?? adv.id ?? adv.url ?? advKey),
        pkg,
        severity: sev,
        title: String(adv.title ?? `${sev} vulnerability in ${pkg}`),
        path: sourceRelPath,
      });
    }
  }

  if (Array.isArray(parsed?.dependencies)) {
    recognized = true;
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
    recognized = true;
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
    recognized = true;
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

  if (Array.isArray(parsed?.matches)) {
    recognized = true;
    for (const m of parsed.matches) {
      const v = m?.vulnerability;
      if (!v) continue;
      const sev = String(v.severity ?? "").toLowerCase();
      if (sev !== "high" && sev !== "critical" && sev !== "medium") continue;
      advisories.push({
        id: String(v.id ?? "advisory"),
        pkg: String(m?.artifact?.name ?? "unknown"),
        severity: sev,
        title: String(v.description ?? v.id ?? "vulnerability").slice(0, 120),
        path: sourceRelPath,
      });
    }
  }

  if (!recognized) {
    return { ok: false, advisories: [], error: "unrecognized audit format" };
  }

  return { ok: true, advisories, error: null };
}
