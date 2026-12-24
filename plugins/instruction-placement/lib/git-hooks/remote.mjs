// GENERATED from lib/git-hooks/remote.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { existsSync, readdirSync } from "node:fs";
import path from "node:path";

import { lefthookFile, readText } from "./common.mjs";
import { loadPlugin, marketplaceClone } from "./manifest.mjs";

const repoName = (url) =>
  path.posix.basename(url.slice(0, url.length - path.posix.extname(url).length));

export function remoteSnippet(remote) {
  const lines = [
    "remotes:",
    `  - git_url: ${remote.git_url}`,
    `    ref: ${remote.ref}`,
    "    refetch_frequency: 1h",
  ];
  return [...lines, "    configs:", `      - ${remote.aggregate ?? remote.config}`].join("\n");
}

export function lefthookRemotes(file, text) {
  const unquote = (s) =>
    s
      .replace(/[ \t]+#.*$/, "")
      .trim()
      .replace(/^(["'])(.*)\1$/, "$2");
  if (/\.jsonc?$/.test(file)) {
    try {
      const remotes = JSON.parse(text.replace(/^[ \t]*\/\/.*$/gm, "")).remotes;
      return Array.isArray(remotes) ? remotes : [];
    } catch {
      return [];
    }
  }
  if (file.endsWith(".toml")) {
    return text
      .split(/^[ \t]*\[\[remotes\]\][ \t]*$/m)
      .slice(1)
      .map((table) => {
        const body = table.split(/^[ \t]*\[/m)[0];
        const val = (key) => new RegExp(`^[ \\t]*${key}[ \\t]*=(.*)$`, "m").exec(body)?.[1];
        const list = /^[ \t]*configs[ \t]*=[ \t]*\[([^\]]*)\]/m.exec(body)?.[1] ?? "";
        const ref = val("ref");
        return {
          git_url: unquote(val("git_url") ?? ""),
          ref: ref && unquote(ref),
          configs: [...list.matchAll(/["']([^"']+)["']/g)].map((m) => m[1]),
        };
      });
  }
  const block = /^remotes:[ \t]*(?:#.*)?\n((?:[ \t#-].*(?:\n|$)|\n)*)/m.exec(text)?.[1] ?? "";
  const indent = /^([ \t]*)-/m.exec(block)?.[1] ?? "";
  return block
    .split(new RegExp(`^${indent}-[ \\t]+`, "m"))
    .slice(1)
    .map((raw) => {
      const item = raw.replace(/^[ \t]*#.*$/gm, "").replace(/[ \t]+#.*$/gm, "");
      const val = (key) => {
        const v = new RegExp(`(?:^|[\\s{,])${key}:[ \\t]*([^\\n,}]*)`).exec(item)?.[1];
        return v === undefined ? undefined : unquote(v);
      };
      const flow = /(?:^|[\s{,])configs:[ \t]*\[([^\]]*)\]/.exec(item)?.[1].split(",") ?? [];
      const listed = item
        .split("\n")
        .map((l) => /^[ \t]*-[ \t]+(.*)$/.exec(l)?.[1])
        .filter((v) => v !== undefined);
      return {
        git_url: val("git_url"),
        ref: val("ref"),
        configs: [...flow, ...listed].map(unquote).filter(Boolean),
      };
    });
}

export function remoteEntry(info, plugin) {
  const { git_url: url, config, aggregate } = plugin.remote;
  const file = lefthookFile(info, "shared");
  return lefthookRemotes(file, readText(path.join(info.top, file)) ?? "").find(
    (r) =>
      r?.git_url === url &&
      Array.isArray(r.configs) &&
      (r.configs.includes(config) || (aggregate !== undefined && r.configs.includes(aggregate))),
  );
}

export function remoteRef(info, plugin) {
  const entry = remoteEntry(info, plugin);
  return entry ? String(entry.ref ?? "") : null;
}

export function remoteCaches(info, plugin) {
  const { git_url: url, ref } = plugin.remote;
  const names = [ref.replaceAll("-", "--").replaceAll("/", "-"), ref];
  const root = path.join(path.dirname(info.excludeFile), "lefthook-remotes");
  const prefixes = names.map((name) => `${repoName(url)}-${name}`);
  const dirs = existsSync(root)
    ? readdirSync(root).filter((d) => prefixes.some((p) => d === p || d.startsWith(`${p}-`)))
    : [];
  return dirs.map((d) => path.join(root, d));
}

export function remoteFetched(info, plugin) {
  const { config, aggregate } = plugin.remote;
  const named = remoteEntry(info, plugin)?.configs ?? [];
  const needed =
    aggregate !== undefined && named.includes(aggregate) ? [aggregate, config] : [config];
  return remoteCaches(info, plugin).some((d) =>
    needed.every((f) => readText(path.join(d, f)) !== null),
  );
}

function globRegex(glob) {
  const escaped = glob.replace(/[.+^${}()|[\]\\]/g, "\\$&");
  return new RegExp(
    `^${escaped.replace(/\*\*/g, "\0").replace(/\*/g, "[^/]*").replace(/\?/g, "[^/]").replace(/\0/g, ".*")}$`,
  );
}

export function aggregatePlugins(info, plugin, consumerNamesAggregate) {
  const { git_url: url, aggregate } = plugin.remote;
  if (aggregate === undefined || !consumerNamesAggregate) return [plugin];
  const tops = [
    ...remoteCaches(info, plugin),
    path.resolve(plugin.root, "..", ".."),
    ...marketplaceClone(plugin),
  ];
  const top = tops.find((t) => readText(path.join(t, aggregate)) !== null);
  if (top === undefined) return [plugin];
  const block =
    /^extends:[ \t]*\n((?:[ \t]+-.*(?:\n|$))*)/m.exec(readText(path.join(top, aggregate)))?.[1] ??
    "";
  const globs = [...block.matchAll(/^[ \t]+-[ \t]+["']?([^"'\s#]+)/gm)].map((m) => globRegex(m[1]));
  const dir = path.join(top, "plugins");
  const others = [];
  const names = existsSync(dir)
    ? readdirSync(dir).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))
    : [];
  for (const name of names) {
    let other;
    try {
      other = loadPlugin(path.join(dir, name));
    } catch {
      continue;
    }
    const r = other.remote;
    if (
      other.name === plugin.name ||
      ![url, plugin.remoteDefault].includes(r?.git_url) ||
      r.aggregate !== aggregate
    )
      continue;
    if (globs.some((g) => g.test(r.config)) && readText(path.join(top, r.config)) !== null)
      others.push(other);
  }
  return [plugin, ...others];
}
