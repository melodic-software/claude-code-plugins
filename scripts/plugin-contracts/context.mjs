import { execFileSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, realpathSync, statSync } from "node:fs";
import { join, relative, sep } from "node:path";

export const ORG_AGNOSTICISM_CLASSES = Object.freeze([
  "fleet-id",
  "fleet-key",
  "setup",
  "autonomy",
  "github",
]);

export function emptyResult() {
  return { failures: [], warnings: [], advisories: [], notices: [] };
}

export function mergeResult(target, part) {
  if (!part) return target;
  if (part.failures?.length) target.failures.push(...part.failures);
  if (part.warnings?.length) target.warnings.push(...part.warnings);
  if (part.advisories?.length) target.advisories.push(...part.advisories);
  if (part.notices?.length) target.notices.push(...part.notices);
  return target;
}

export function escapeRegExp(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

export function frontmatterOf(content) {
  return content.match(/^---\r?\n([\s\S]*?)\r?\n---/)?.[1];
}

export function afterFrontmatter(content) {
  return content.slice(content.indexOf("---", 3) + 3);
}

export function disablesModelInvocation(frontmatter) {
  const raw = frontmatter.match(/^disable-model-invocation:(.*)$/m)?.[1];
  if (raw === undefined) return false;
  const value = raw
    .replace(/\s+#.*$/, "")
    .trim()
    .toLowerCase();
  return ["true", "yes", "on", "1"].includes(value);
}

export function frontmatterScalar(frontmatter, key) {
  const lines = frontmatter.split(/\r?\n/);
  const start = lines.findIndex((line) => line.startsWith(`${key}:`));
  if (start === -1) return undefined;
  const raw = lines[start].slice(key.length + 1).trim();
  const quoted = raw.match(/^("(?:[^"\\]|\\.)*"|'(?:[^']|'')*')(?:\s+#.*)?$/);
  const head = quoted ? quoted[1] : /^["']/.test(raw) ? raw : raw.replace(/(^|\s)#.*$/, "").trim();
  const rest = [];
  for (const line of lines.slice(start + 1)) {
    if (line !== "" && !/^\s/.test(line)) break;
    rest.push(line.trim());
  }
  if (/^[|>](?:[1-9][+-]?|[+-][1-9]?)?$/.test(head))
    return rest.join(head[0] === ">" ? " " : "\n").trim();
  const value = [head, ...rest].filter(Boolean).join(" ");
  if (/^".*"$/.test(value)) return JSON.parse(value);
  if (/^'.*'$/.test(value)) return value.slice(1, -1).replace(/''/g, "'");
  return value;
}

export function filesUnder(directory) {
  if (!existsSync(directory)) return [];
  const files = [];
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    if (entry.name === "node_modules" || entry.name === ".git") continue;
    const entryPath = join(directory, entry.name);
    if (entry.isSymbolicLink() ? statSync(entryPath).isDirectory() : entry.isDirectory()) {
      files.push(...filesUnder(entryPath));
    } else {
      files.push(entryPath);
    }
  }
  return files;
}

function gitFilesUnder(root, subdir, env) {
  if (env.VALIDATE_CONTRACTS_CLEAN_TREE !== "1") return null;
  try {
    const gitText = defaultGitText(root);
    const top = gitText(["rev-parse", "--show-toplevel"]).trim();
    if (!top || realpathSync(top) !== realpathSync(root)) return null;
    return gitText(["ls-files", "-z", "--", subdir])
      .split("\0")
      .filter(Boolean)
      .map((rel) => join(root, ...rel.split("/")));
  } catch {
    return null;
  }
}

export function defaultGitText(root) {
  return (args) =>
    execFileSync("git", args, {
      cwd: root,
      encoding: "utf8",
      maxBuffer: 64 * 1024 * 1024,
      stdio: ["ignore", "pipe", "ignore"],
    });
}

export function resolveBaseCommit({ root, requestedBaseRef, gitText = defaultGitText(root) }) {
  const notices = [];
  const failures = [];
  const trimmed = requestedBaseRef?.trim() || null;

  if (trimmed === null) {
    notices.push(
      "validate-plugin-contracts: VALIDATE_CONTRACTS_BASE_REF unset; retirements append-only check skipped",
    );
    return {
      requestedBaseRef: null,
      baseSha: null,
      baseRefLabel: null,
      notices,
      failures,
      readBaseFile: () => null,
      diffNameOnly: () => [],
    };
  }

  let baseSha = null;
  try {
    baseSha = gitText(["rev-parse", "--verify", "--quiet", `${trimmed}^{commit}`]).trim();
  } catch {
    failures.push(
      `VALIDATE_CONTRACTS_BASE_REF=${trimmed} does not resolve to a commit; the retirements append-only check cannot run`,
    );
    return {
      requestedBaseRef: trimmed,
      baseSha: null,
      baseRefLabel: trimmed,
      notices,
      failures,
      readBaseFile: () => null,
      diffNameOnly: () => [],
    };
  }

  let compareSha = baseSha;
  let baseRefLabel = trimmed;
  try {
    const mergeBase = gitText(["merge-base", baseSha, "HEAD"]).trim();
    if (mergeBase !== baseSha) {
      compareSha = mergeBase;
      baseRefLabel = `the merge-base of ${trimmed} and HEAD (${mergeBase.slice(0, 12)})`;
    }
  } catch {
    notices.push(
      `validate-plugin-contracts: no merge-base of ${trimmed} and HEAD (shallow or unrelated history); the retirements append-only check compares against ${trimmed} itself`,
    );
  }

  return {
    requestedBaseRef: trimmed,
    baseSha: compareSha,
    baseRefLabel,
    notices,
    failures,
    readBaseFile(repoRelPath) {
      try {
        return gitText(["show", `${compareSha}:${repoRelPath}`]);
      } catch {
        return null;
      }
    },
    diffNameOnly(pathspec) {
      try {
        const out = gitText([
          "diff",
          "--name-only",
          "--no-renames",
          "--diff-filter=DM",
          compareSha,
          "--",
          pathspec,
        ]);
        return out.split(/\r?\n/).filter(Boolean);
      } catch {
        return [];
      }
    },
  };
}

export function compareShrinkOnlyBaseline({
  baselinePath,
  currentEntries,
  base,
  parseBase,
  compareEntry,
}) {
  const failures = [];
  const notices = [];
  if (currentEntries.size === 0) return { failures, notices };
  if (base.baseSha === null) {
    notices.push(
      `validate-plugin-contracts: no base commit to read; ${baselinePath}'s shrink-only check against the base skipped`,
    );
    return { failures, notices };
  }
  const baseText = base.readBaseFile(baselinePath);
  if (baseText === null) {
    notices.push(
      `validate-plugin-contracts: ${baselinePath} has no copy at ${base.baseRefLabel}; its shrink-only check against the base skipped`,
    );
    return { failures, notices };
  }
  const baseParsed = parseBase(baseText);
  for (const [key, value] of currentEntries) {
    const message = compareEntry(key, value, baseParsed, base.baseRefLabel);
    if (message) failures.push(message);
  }
  return { failures, notices };
}

function orgAgnosticismRegex(pats) {
  if (pats.length === 0) return null;
  return new RegExp(pats.join("|"), "i");
}

function loadOrgAgnosticismTokens(root, read) {
  const byClass = Object.fromEntries(ORG_AGNOSTICISM_CLASSES.map((cls) => [cls, []]));
  const failures = [];
  const tokensPath = join(root, "scripts", "org-agnosticism-tokens.txt");
  if (!existsSync(tokensPath)) {
    failures.push("scripts/org-agnosticism-tokens.txt: missing (org-agnosticism SSOT)");
    return { byClass, failures };
  }
  for (const raw of read(tokensPath).split(/\r?\n/)) {
    if (!raw || raw.startsWith("#")) continue;
    const match = raw.match(/^(\S+)\s+(\S+)\s*$/);
    if (!match) {
      failures.push(`scripts/org-agnosticism-tokens.txt: malformed line: ${raw}`);
      continue;
    }
    const [, cls, ere] = match;
    if (!ORG_AGNOSTICISM_CLASSES.includes(cls)) {
      failures.push(
        `scripts/org-agnosticism-tokens.txt: unknown class ${cls} (want ${ORG_AGNOSTICISM_CLASSES.join(", ")})`,
      );
      continue;
    }
    byClass[cls].push(ere);
  }
  for (const cls of ORG_AGNOSTICISM_CLASSES) {
    if (byClass[cls].length === 0) {
      failures.push(`scripts/org-agnosticism-tokens.txt: no tokens for class ${cls}`);
    }
  }
  return { byClass, failures };
}

export function createContext({
  root,
  env = process.env,
  strictStale = false,
  tightenDocsAnchorBaseline = false,
  gitText,
}) {
  const readCache = new Map();
  const read = (filePath) => {
    let content = readCache.get(filePath);
    if (content === undefined) {
      content = readFileSync(filePath, "utf8");
      readCache.set(filePath, content);
    }
    return content;
  };

  const { byClass, failures: initFailures } = loadOrgAgnosticismTokens(root, read);
  const orgTokens = {
    fleetId: orgAgnosticismRegex(byClass["fleet-id"]),
    fleetKey: orgAgnosticismRegex(byClass["fleet-key"]),
    setup: orgAgnosticismRegex(byClass.setup),
    autonomy: orgAgnosticismRegex(byClass.autonomy),
    github: orgAgnosticismRegex(byClass.github),
  };

  const pluginRoot = join(root, "plugins");
  const pluginFiles = gitFilesUnder(root, "plugins", env) ?? filesUnder(pluginRoot);
  const pluginFileSet = new Set(pluginFiles);
  const pluginPrefix = pluginRoot + sep;
  const libReferencesRoot = join(root, "lib", "references");
  const libReferenceFiles = (
    gitFilesUnder(root, "lib/references", env) ?? filesUnder(libReferencesRoot)
  ).filter((filePath) => filePath.endsWith(".md"));

  const filesByPlugin = new Map();
  for (const filePath of pluginFiles) {
    const rel = filePath.startsWith(pluginPrefix)
      ? filePath.slice(pluginPrefix.length)
      : relative(pluginRoot, filePath);
    const slash = rel.indexOf(sep);
    if (slash === -1) continue;
    const plugin = rel.slice(0, slash);
    let bucket = filesByPlugin.get(plugin);
    if (!bucket) {
      bucket = [];
      filesByPlugin.set(plugin, bucket);
    }
    bucket.push(filePath);
  }

  const filesIn = (directory) => {
    if (!directory.startsWith(pluginPrefix)) return [];
    const rel = directory.slice(pluginPrefix.length);
    const slash = rel.indexOf(sep);
    const plugin = slash === -1 ? rel : rel.slice(0, slash);
    const bucket = filesByPlugin.get(plugin);
    if (!bucket) return [];
    if (slash === -1) return bucket;
    const prefix = directory + sep;
    return bucket.filter((filePath) => filePath.startsWith(prefix));
  };

  const pathParts = new Map();
  const pluginPathParts = (filePath) => {
    let parts = pathParts.get(filePath);
    if (!parts) {
      const rel = filePath.startsWith(pluginPrefix)
        ? filePath.slice(pluginPrefix.length)
        : relative(pluginRoot, filePath);
      parts = rel.split(sep);
      pathParts.set(filePath, parts);
    }
    return parts;
  };

  const setupSkills = pluginFiles.filter((filePath) =>
    /[\\/]skills[\\/]setup[\\/]SKILL\.md$/.test(filePath),
  );
  const pluginManifests = pluginFiles.filter((filePath) =>
    filePath.endsWith(`${sep}.claude-plugin${sep}plugin.json`),
  );
  const argumentSkills = pluginFiles.filter((filePath) =>
    /[\\/]skills[\\/][^\\/]+[\\/]SKILL\.md$/.test(filePath),
  );
  const retirementManifests = pluginFiles.filter((filePath) => {
    const parts = pluginPathParts(filePath);
    return parts.length === 2 && parts[1] === "retirements.yaml";
  });

  const marketplacePath = join(root, ".claude-plugin", "marketplace.json");
  const catalogEntries = existsSync(marketplacePath)
    ? [JSON.parse(read(marketplacePath)).plugins ?? []].flat()
    : null;

  const base = resolveBaseCommit({
    root,
    requestedBaseRef: env.VALIDATE_CONTRACTS_BASE_REF,
    gitText,
  });

  return {
    root,
    env,
    strictStale,
    tightenDocsAnchorBaseline,
    read,
    filesUnder,
    pluginRoot,
    pluginFiles,
    pluginFileSet,
    libReferenceFiles,
    filesIn,
    pluginPathParts,
    setupSkills,
    pluginManifests,
    argumentSkills,
    retirementManifests,
    marketplacePath,
    catalogEntries,
    orgTokens,
    initFailures,
    base,
    formatPath: (filePath, message) => `${relative(root, filePath)}: ${message}`,
  };
}
