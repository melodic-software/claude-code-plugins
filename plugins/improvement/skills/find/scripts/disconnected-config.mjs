import { basenameLower, lineNumberAt } from "./stage1-lib.mjs";

export const KILL_SWITCH_COMMENT_RE =
  /\b(kill[-_ ]?switch|ops[-_ ]?switch|ops[-_ ]?kill[-_ ]?switch|circuit[-_ ]?breaker|emergency[-_ ]?(off|disable)|safety[-_ ]?switch|keep[-_ ]?flag|do[-_ ]?not[-_ ]?remove|permanent[-_ ]?ops)\b/i;

export const KILL_SWITCH_NAME_RE =
  /(kill[-_]?switch|killSwitch|circuit[-_]?breaker|circuitBreaker|emergency[-_]?disable|maintenance[-_]?mode|read[-_]?only[-_]?mode)/i;

export const FLAG_ENV_KEY_RE = /^(FEATURE|FLAG|FF|ENABLE|USE)_[A-Z0-9_]+$/;

export const IMPLICIT_ENV_KEYS = new Set([
  "NODE_ENV",
  "PATH",
  "HOME",
  "PORT",
  "HOST",
  "TZ",
  "LANG",
  "LC_ALL",
  "CI",
  "DEBUG",
  "PWD",
  "USER",
  "SHELL",
  "TERM",
  "NO_COLOR",
  "FORCE_COLOR",
  "HTTP_PROXY",
  "HTTPS_PROXY",
  "NO_PROXY",
  "RUST_LOG",
  "PYTHONPATH",
  "GOPATH",
  "VIRTUAL_ENV",
  "COMPOSE_PROJECT_NAME",
  "LOG_LEVEL",
]);

export const IMPLICIT_APPSETTINGS_KEYS = new Set([
  "Logging",
  "AllowedHosts",
  "ConnectionStrings",
  "Kestrel",
  "Urls",
  "DetailedErrors",
  "ApplicationName",
  "Environment",
  "ContentRoot",
]);

export function isSecretEnvFile(relPath) {
  const base = basenameLower(relPath);
  if (!base.startsWith(".env")) return false;
  return base !== ".env.example" && base !== ".env.sample" && base !== ".env.template" && base !== ".env.schema";
}

export function isExampleEnvFile(relPath) {
  const base = basenameLower(relPath);
  return base === ".env.example" || base === ".env.sample" || base === ".env.template";
}

export function isFlagConfigFile(relPath) {
  const base = basenameLower(relPath);
  if (/^(?:.*[-_])?(?:feature[-_]?)?flags?(?:\.[^/]+)?\.(json|ya?ml|js|mjs|ts)$/i.test(base)) {
    return true;
  }
  return base === "settings.json" || base === "config.json";
}

export function isConfigSchemaFile(relPath) {
  const base = basenameLower(relPath);
  return /(config|settings|env)[^/]*\.schema\.json$/i.test(base);
}

export function isConfigManifestFile(relPath) {
  const base = basenameLower(relPath);
  return (
    base === "config.example.json" ||
    base === "config.default.json" ||
    /^appsettings(\.[^/]+)?\.json$/i.test(base) ||
    /^(docker-)?compose(\.[^/]+)?\.ya?ml$/i.test(base)
  );
}

export function isNonCodeEnvReaderFile(relPath) {
  const base = basenameLower(relPath);
  if (base.startsWith(".env") || isConfigSchemaFile(relPath)) return false;
  if (base === "config.example.json" || base === "config.default.json") return false;
  return (
    /^(docker-)?compose(\.[^/]+)?\.ya?ml$/i.test(base) ||
    /^dockerfile(\..+)?$/i.test(base) ||
    /^containerfile(\..+)?$/i.test(base) ||
    /^\.github\/workflows\/[^/]+\.ya?ml$/i.test(relPath) ||
    base.endsWith(".prisma") ||
    base.endsWith(".tf") ||
    base.endsWith(".tfvars") ||
    base === "makefile" ||
    base === "procfile" ||
    base.endsWith(".toml")
  );
}

export function isReferencedInNonCodeText(key, text) {
  const esc = key.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const re = new RegExp(
    `\\$\\{${esc}(?=[}:?+-])|\\$${esc}\\b|\\b(?:env|vars|secrets)\\.${esc}\\b|\\benv\\(\\s*["']${esc}["']\\s*\\)|^\\s*(?:ARG|ENV)\\s+${esc}\\b`,
    "m",
  );
  return re.test(text);
}

function commentPartOf(line) {
  const hashIdx = line.indexOf("#");
  const slashIdx = line.indexOf("//");
  if (hashIdx === -1 && slashIdx === -1) return "";
  if (hashIdx === -1) return line.slice(slashIdx);
  if (slashIdx === -1) return line.slice(hashIdx);
  return line.slice(Math.min(hashIdx, slashIdx));
}

export function classifyFlagEntry(name, value, line, rawLines) {
  const prevLine = line >= 2 ? rawLines[line - 2] ?? "" : "";
  const currLine = rawLines[line - 1] ?? "";
  const hasKillSwitchComment =
    KILL_SWITCH_COMMENT_RE.test(commentPartOf(prevLine)) || KILL_SWITCH_COMMENT_RE.test(commentPartOf(currLine));
  const hasKillSwitchName = KILL_SWITCH_NAME_RE.test(name);

  if (typeof value === "boolean") {
    return {
      name,
      state: value ? "on" : "off",
      isKillSwitch: hasKillSwitchComment || hasKillSwitchName,
      detailState: String(value),
      line,
    };
  }
  if (typeof value === "string") {
    const low = value.trim().toLowerCase();
    if (low === "false" || low === "off" || low === "disabled" || low === "0") {
      return { name, state: "off", isKillSwitch: false, detailState: low, line };
    }
    if (low === "true" || low === "on" || low === "enabled" || low === "1" || low === "100%") {
      return {
        name,
        state: "on",
        isKillSwitch: hasKillSwitchComment || hasKillSwitchName,
        detailState: low,
        line,
      };
    }
    return null;
  }
  if (value && typeof value === "object" && !Array.isArray(value)) {
    const objKillSwitch =
      Object.is(value.kill_switch, true) ||
      Object.is(value.killSwitch, true) ||
      Object.is(value.ops_kill_switch, true) ||
      Object.is(value.opsKillSwitch, true) ||
      Object.is(value.permanent, true) ||
      Object.is(value.keep, true) ||
      /^(kill[-_]?switch|ops|operational|circuit[-_]?breaker|safety)$/i.test(String(value.type ?? "")) ||
      /^(ops|operational|safety)$/i.test(String(value.category ?? "")) ||
      KILL_SWITCH_COMMENT_RE.test(String(value.description ?? "")) ||
      KILL_SWITCH_COMMENT_RE.test(String(value.notes ?? ""));

    const isKillSwitch = objKillSwitch || hasKillSwitchComment || hasKillSwitchName;
    const enabled = value.enabled ?? value.default;
    const rollout = value.rollout ?? value.rolloutPercentage ?? value.percentage;
    const status = typeof value.status === "string" ? value.status.toLowerCase() : "";

    const isDisabled = Object.is(enabled, false);
    const isEnabled = Object.is(enabled, true);

    if (isDisabled || rollout === 0 || status === "off" || status === "disabled") {
      return {
        name,
        state: "off",
        isKillSwitch,
        detailState: isDisabled ? "enabled=false" : rollout === 0 ? "rollout=0%" : `status=${status}`,
        line,
      };
    }
    if (isEnabled || rollout === 100 || status === "rolled_out" || status === "permanent") {
      return {
        name,
        state: "on",
        isKillSwitch,
        detailState: rollout === 100 ? "rollout=100%" : isEnabled ? "enabled=true" : `status=${status}`,
        line,
      };
    }
  }
  return null;
}

function parseYamlFlags(relPath, rawLines, isNamedFlagsFile) {
  const flags = [];
  let inFlagsSection = isNamedFlagsFile;
  let sectionIndent = isNamedFlagsFile ? -1 : 0;
  let currentKey = null;
  let currentLine = 1;
  let currentIndent = -1;
  let currentObj = null;

  const flushObj = () => {
    if (currentKey && currentObj) {
      const classified = classifyFlagEntry(currentKey, currentObj, currentLine, rawLines);
      if (classified) flags.push({ ...classified, path: relPath });
    }
    currentKey = null;
    currentObj = null;
    currentIndent = -1;
  };

  const startOrEmitEntry = (key, rawVal, lineNo, indent) => {
    const val = rawVal.trim();
    if (val) {
      const classified = classifyFlagEntry(key, val.replace(/^["']|["']$/g, ""), lineNo, rawLines);
      if (classified) flags.push({ ...classified, path: relPath });
    } else {
      currentKey = key;
      currentLine = lineNo;
      currentIndent = indent;
      currentObj = {};
    }
  };

  for (let i = 0; i < rawLines.length; i += 1) {
    const noComment = rawLines[i].replace(/#.*$/, "");
    if (!noComment.trim()) continue;
    const indent = noComment.length - noComment.trimStart().length;

    if (currentObj !== null && indent <= currentIndent) {
      flushObj();
    }

    if (indent === 0) {
      flushObj();
      const topKey = /^([A-Za-z0-9_-]+):\s*(.*)$/.exec(noComment);
      if (!topKey) continue;
      const k = topKey[1];
      const v = topKey[2].trim();
      if ((k === "flags" || k === "features" || k === "featureFlags") && v === "") {
        inFlagsSection = true;
        sectionIndent = 0;
        continue;
      }
      if (isNamedFlagsFile) {
        inFlagsSection = true;
        sectionIndent = -1;
        startOrEmitEntry(k, v, i + 1, 0);
      } else {
        inFlagsSection = false;
      }
      continue;
    }

    if (!inFlagsSection || indent <= sectionIndent) continue;

    const m = /^\s*([A-Za-z0-9_-]+):\s*(.*)$/.exec(noComment);
    if (!m) continue;

    if (currentObj === null) {
      startOrEmitEntry(m[1], m[2], i + 1, indent);
    } else {
      const subVal = m[2].trim().replace(/^["']|["']$/g, "");
      if (subVal === "true") currentObj[m[1]] = true;
      else if (subVal === "false") currentObj[m[1]] = false;
      else if (/^\d+$/.test(subVal)) currentObj[m[1]] = Number(subVal);
      else currentObj[m[1]] = subVal;
    }
  }
  flushObj();
  return flags;
}

function hasClosingQuote(str, startIndex, quoteChar) {
  for (let i = startIndex; i < str.length; i += 1) {
    const ch = str[i];
    if (quoteChar === '"' && ch === "\\") {
      i += 1;
      continue;
    }
    if (ch === quoteChar) return true;
  }
  return false;
}

function nextEnvQuoteState(line, eqIndex, currentQuote) {
  if (currentQuote !== null) {
    return hasClosingQuote(line, 0, currentQuote) ? null : currentQuote;
  }
  if (eqIndex === -1) return null;
  const rhs = line.slice(eqIndex + 1).replace(/^[ \t]+/, "");
  if (rhs.startsWith('"') || rhs.startsWith("'") || rhs.startsWith("`")) {
    const q = rhs[0];
    return hasClosingQuote(rhs, 1, q) ? null : q;
  }
  return null;
}

export function extractFlagsFromFile(relPath, content) {
  const flags = [];
  const rawLines = content.split(/\r?\n/);
  const base = basenameLower(relPath);

  if (isExampleEnvFile(relPath)) {
    let inQuote = null;
    for (let i = 0; i < rawLines.length; i += 1) {
      const raw = rawLines[i];
      if (inQuote !== null) {
        inQuote = nextEnvQuoteState(raw, -1, inQuote);
        continue;
      }
      const trimmed = raw.trim();
      if (!trimmed || trimmed.startsWith("#")) continue;
      const eq = raw.indexOf("=");
      if (eq === -1) continue;
      inQuote = nextEnvQuoteState(raw, eq, null);
      if (inQuote !== null) continue;
      const key = raw.slice(0, eq).trim().replace(/^export\s+/, "");
      if (!FLAG_ENV_KEY_RE.test(key)) continue;
      const rawVal = raw.slice(eq + 1).replace(/#.*$/, "").trim().replace(/^["']|["']$/g, "");
      const classified = classifyFlagEntry(key, rawVal, i + 1, rawLines);
      if (classified) flags.push({ ...classified, path: relPath });
    }
    return flags;
  }

  if (base.endsWith(".json")) {
    let parsed;
    try {
      parsed = JSON.parse(content);
    } catch {
      return flags;
    }
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return flags;

    let container = parsed;
    if (base === "settings.json" || base === "config.json") {
      container = parsed.flags ?? parsed.features ?? parsed.featureFlags ?? null;
      if (!container || typeof container !== "object" || Array.isArray(container)) return flags;
    } else if (parsed.flags && typeof parsed.flags === "object" && !Array.isArray(parsed.flags)) {
      container = parsed.flags;
    }

    for (const [name, value] of Object.entries(container)) {
      if (name.startsWith("$") || name === "version" || name === "schema") continue;
      const keyPattern = new RegExp(`"${name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}"\\s*:`);
      const m = keyPattern.exec(content);
      const line = m ? lineNumberAt(content, m.index) : 1;
      const classified = classifyFlagEntry(name, value, line, rawLines);
      if (classified) flags.push({ ...classified, path: relPath });
    }
    return flags;
  }

  if (/\.ya?ml$/i.test(base)) {
    return parseYamlFlags(relPath, rawLines, /flag/i.test(base));
  }

  return flags;
}

/**
 * Extract declared config/env key names ONLY. Never reads, stores, or emits secret values from `.env*`.
 */
export function extractConfigKeysOnly(relPath, content) {
  const keys = [];
  const base = basenameLower(relPath);
  const lines = content.split(/\r?\n/);

  if (base.startsWith(".env")) {
    let inQuote = null;
    for (let i = 0; i < lines.length; i += 1) {
      const line = lines[i];
      if (inQuote !== null) {
        inQuote = nextEnvQuoteState(line, -1, inQuote);
        continue;
      }
      const eq = line.indexOf("=");
      if (eq === -1) continue;
      const keyPart = line.slice(0, eq).trim().replace(/^export\s+/, "");
      if (!keyPart || keyPart.startsWith("#")) continue;
      inQuote = nextEnvQuoteState(line, eq, null);
      if (/^[A-Za-z_][A-Za-z0-9_]{2,}$/.test(keyPart)) {
        keys.push({ key: keyPart, path: relPath, line: i + 1, sourceKind: "env" });
      }
    }
    return keys;
  }

  if (isConfigSchemaFile(relPath)) {
    let parsed;
    try {
      parsed = JSON.parse(content);
    } catch {
      return keys;
    }
    const props = parsed?.properties;
    if (props && typeof props === "object" && !Array.isArray(props)) {
      for (const key of Object.keys(props)) {
        if (key.length < 3 || key.startsWith("$")) continue;
        const m = new RegExp(`"${key.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}"\\s*:`).exec(content);
        keys.push({
          key,
          path: relPath,
          line: m ? lineNumberAt(content, m.index) : 1,
          sourceKind: "schema",
        });
      }
    }
    return keys;
  }

  const isAppSettings = /^appsettings(\.[^/]+)?\.json$/i.test(base);
  if (base === "config.example.json" || base === "config.default.json" || isAppSettings) {
    let parsed;
    try {
      parsed = JSON.parse(content);
    } catch {
      return keys;
    }
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
      for (const key of Object.keys(parsed)) {
        if (key.length < 3 || key.startsWith("$") || key === "flags" || key === "features") continue;
        if (isAppSettings && IMPLICIT_APPSETTINGS_KEYS.has(key)) continue;
        const m = new RegExp(`"${key.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}"\\s*:`).exec(content);
        keys.push({
          key,
          path: relPath,
          line: m ? lineNumberAt(content, m.index) : 1,
          sourceKind: "manifest",
        });
      }
    }
    return keys;
  }

  if (/^(docker-)?compose(\.[^/]+)?\.ya?ml$/i.test(base)) {
    let inServices = false;
    let servicesIndent = 0;
    let serviceIndent = -1;
    let hasImage = false;
    let hasBuild = false;
    let serviceEnvKeys = [];
    let inEnv = false;
    let envIndent = 0;

    const flushService = () => {
      if (serviceEnvKeys.length > 0 && (!hasImage || hasBuild)) {
        keys.push(...serviceEnvKeys);
      }
      serviceEnvKeys = [];
      hasImage = false;
      hasBuild = false;
      inEnv = false;
    };

    for (let i = 0; i < lines.length; i += 1) {
      const noComment = lines[i].replace(/#.*$/, "");
      if (!noComment.trim()) continue;
      const indent = noComment.length - noComment.trimStart().length;

      if (indent === 0) {
        flushService();
        serviceIndent = -1;
        inServices = /^services:\s*$/.test(noComment);
        servicesIndent = indent;
        continue;
      }

      if (!inServices || indent <= servicesIndent) continue;

      if (serviceIndent === -1 || indent <= serviceIndent) {
        flushService();
        serviceIndent = indent;
        continue;
      }

      if (inEnv && indent <= envIndent) {
        inEnv = false;
      }

      if (!inEnv) {
        if (/^\s*image:\s*\S+/.test(noComment)) {
          hasImage = true;
          continue;
        }
        if (/^\s*build:(?:\s|$)/.test(noComment)) {
          hasBuild = true;
          continue;
        }
        if (/^\s*environment:\s*$/.test(noComment)) {
          inEnv = true;
          envIndent = indent;
        }
        continue;
      }

      const listKey = /^\s*-\s*([A-Za-z_][A-Za-z0-9_]{2,})(?:=|$)/.exec(noComment);
      if (listKey) {
        serviceEnvKeys.push({ key: listKey[1], path: relPath, line: i + 1, sourceKind: "compose-env" });
        continue;
      }
      const mapKey = /^\s*([A-Za-z_][A-Za-z0-9_]{2,}):/.exec(noComment);
      if (mapKey) {
        serviceEnvKeys.push({ key: mapKey[1], path: relPath, line: i + 1, sourceKind: "compose-env" });
      }
    }
    flushService();
  }

  return keys;
}
