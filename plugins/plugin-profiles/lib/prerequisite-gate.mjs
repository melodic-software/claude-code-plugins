import { detectEntry, loadManifest } from "./prerequisites.mjs";

const FAILED = new Set(["missing", "outdated"]);
const PATH_KINDS = new Set(["cli", "runtime"]);

/** Skips the version call when every version passes: only a missing or outdated tool is reported. */
function toProbe(entry) {
  const { version, ...detect } = entry.detect;
  return version?.min === "0" && version.below === undefined ? { ...entry, detect } : entry;
}

/** Runs each command probe once: its result depends only on what stays the same within one missingRequired call. */
function detector() {
  const seen = new Map();
  return (entry, ctx) => {
    if (!PATH_KINDS.has(entry.kind)) return detectEntry(entry, ctx);
    const key = JSON.stringify(entry.detect);
    if (!seen.has(key)) seen.set(key, detectEntry(toProbe(entry), ctx));
    return seen.get(key);
  };
}

export function missingRequired(plugins, { env, platform, cwd, dataDirOf }) {
  const out = [];
  const detect = detector();
  for (const { id, installPath } of plugins) {
    if (!installPath) continue;
    const { manifest, errors, absent } = loadManifest(installPath);
    if (absent) continue;
    if (errors.length) {
      out.push({ plugin: id, tool: null, detail: `prerequisites.json fails the schema: ${errors.join("; ")}`, degrade: null, install: [] });
      continue;
    }
    const ctx = { env, platform, cwd, root: installPath, dataDir: dataDirOf(id) };
    for (const entry of manifest.requires.filter((e) => e.need === "required")) {
      const { status, detail } = detect(entry, ctx);
      if (!FAILED.has(status)) continue;
      const install = Object.entries(entry.install).map(([manager, hint]) => `${manager}: ${hint}`);
      out.push({ plugin: id, tool: entry.id, detail, degrade: entry.degrade, install });
    }
  }
  return out;
}
