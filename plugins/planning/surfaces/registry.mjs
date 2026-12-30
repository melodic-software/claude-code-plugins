#!/usr/bin/env node
import { accessSync, constants, readdirSync, readFileSync, realpathSync, statSync } from "node:fs";
import { delimiter, dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import { sessionAttended } from "../lib/session-attended.mjs";
import { findOffers, installedPlugins } from "../offers/offer-source.mjs";

const here = dirname(fileURLToPath(import.meta.url));
export const PLUGIN_ROOT = join(here, "..");
export const ENTRIES_DIR = join(here, "entries");

const isUnset = (v) =>
  v === undefined ||
  v === null ||
  String(v).trim() === "" ||
  /^\$\{user_config\.\w+\}$/.test(String(v).trim());

export async function loadEntries(dir = ENTRIES_DIR) {
  const entries = [];
  for (const file of readdirSync(dir)
    .filter((f) => f.endsWith(".mjs"))
    .sort()) {
    const { default: e } = await import(pathToFileURL(join(dir, file)).href);
    const bad =
      !e ||
      typeof e.id !== "string" ||
      typeof e.reportName !== "string" ||
      typeof e.available !== "function" ||
      typeof e.start !== "function";
    if (bad) throw new Error(`${file}: not a SurfaceEntry {id, reportName, available, start}`);
    if (entries.some((x) => x.id === e.id))
      throw new Error(`${file}: duplicate surface id ${e.id}`);
    entries.push(e);
  }
  return entries;
}

export function pluginDefault(root = PLUGIN_ROOT) {
  const manifest = JSON.parse(readFileSync(join(root, ".claude-plugin", "plugin.json"), "utf8"));
  return manifest.userConfig.surface.default;
}

function onPath(name, env) {
  const exts = process.platform === "win32" ? ["", ".exe", ".cmd", ".bat"] : [""];
  for (const dir of (env.PATH || "").split(delimiter).filter(Boolean)) {
    for (const ext of exts) {
      const p = join(dir, name + ext);
      try {
        accessSync(p, constants.X_OK);
        const st = statSync(p);
        if (st.isFile() && st.size > 0) return true;
      } catch {}
    }
  }
  return false;
}

export function probeContext(env = process.env) {
  const found = new Map();
  const has = (name) => {
    if (!found.has(name)) found.set(name, onPath(name, env));
    return found.get(name);
  };
  return { has, env };
}

export function offersAllowed(opts = {}, env = process.env) {
  return !opts.unattended && sessionAttended(env);
}

export async function resolveSurface(request = {}) {
  const env = request.env ?? process.env;
  const entries = request.entries ?? (await loadEntries());
  const context = request.context ?? probeContext(env);
  const notices = [];
  const norm = (s) =>
    String(s)
      .trim()
      .toLowerCase()
      .replace(/[\s_-]+/g, " ");
  const match = (word) =>
    entries.find((e) =>
      [e.id, e.reportName, ...(e.aliases ?? [])].some((n) => norm(n) === norm(word)),
    );
  const sources = [
    ["argument", request.argument],
    ["userConfig", request.userConfig?.surface],
  ];
  const defaultEntry = match(request.default ?? pluginDefault());
  let entry;
  let decidedBy = "default";
  for (const [source, value] of sources) {
    if (isUnset(value) || (source === "userConfig" && match(value) === defaultEntry)) continue;
    entry = match(value);
    if (entry) {
      decidedBy = source;
      break;
    }
    notices.push(
      `surface ${JSON.stringify(value)} from ${source} is not registered (${entries.map((e) => e.id).join(", ")}); ignored`,
    );
  }
  if (!entry) entry = defaultEntry;
  if (!entry) throw new Error("the plugin default surface has no registered entry");

  const available = entry.available(context);
  if (!available.ok) notices.push(`${entry.reportName} unavailable: ${available.reason}`);
  const alternatives = entries.filter(
    (e) => e !== entry && !e.onRequest && e.available(context).ok,
  );
  const planners = request.planners ?? [];
  const offers = request.offers ?? [];
  const names = alternatives.map((e) => `a ${e.offerName ?? e.reportName}`);
  const either =
    names.length > 1 ? `${names.slice(0, -1).join(", ")} or ${names.at(-1)}` : names[0];
  const unit = request.pacing === "single" ? "question" : "round";
  const where = `Asking ${entry.where ?? `on the ${entry.reportName}`}, one ${unit} at a time.`;
  const extras = [
    ...planners.map(
      (p) => `Optional: the ${p.name} planner is installed; run ${p.invoke} to use it.`,
    ),
    ...offers.map((o) => `Optional: ${o.text}.`),
  ];
  const lines = [
    either
      ? `${where} ${either[0].toUpperCase()}${either.slice(1)} is also available; say which to switch.`
      : where,
    !isUnset(request.ledger) && `Questions are saved to ${request.ledger}.`,
    ...extras,
  ].filter(Boolean);
  const line =
    decidedBy === "default" && (alternatives.length > 0 || extras.length > 0)
      ? lines.join("\n")
      : null;
  const handle = entry.start({ decidedBy, available });
  return {
    surface: entry.id,
    reportName: entry.reportName,
    decidedBy,
    available,
    alternatives: alternatives.map((e) => e.id),
    read: handle.read ?? [],
    handle,
    line,
    planners,
    offers,
    notices,
  };
}

async function main(argv) {
  const [cmd, ...rest] = argv;
  const opts = {};
  for (let i = 0; i < rest.length; i++) {
    if (rest[i] === "--unattended") {
      opts.unattended = true;
      continue;
    }
    const key = {
      "--surface": "surface",
      "--argument": "argument",
      "--data-dir": "dataDir",
      "--pacing": "pacing",
      "--ledger": "ledger",
    }[rest[i]];
    if (!key || rest[i + 1] === undefined)
      throw new Error(`unknown or incomplete option ${rest[i]}`);
    opts[key] = rest[++i];
  }
  if (cmd === "list") {
    const entries = await loadEntries();
    const list = entries.map((e) => ({
      id: e.id,
      reportName: e.reportName,
      aliases: e.aliases ?? [],
      onRequest: !!e.onRequest,
    }));
    process.stdout.write(`${JSON.stringify(list)}\n`);
    return;
  }
  if (cmd !== "resolve") {
    throw new Error(
      "usage: registry.mjs resolve|list [--surface v] [--argument w] [--pacing p] [--ledger l] [--data-dir d] [--unattended]",
    );
  }
  const request = {
    argument: opts.argument,
    userConfig: { surface: opts.surface },
    pacing: opts.pacing,
    ledger: opts.ledger,
    entries: await loadEntries(),
    context: probeContext(),
  };
  let out = await resolveSurface(request);
  if (out.decidedBy === "default") {
    const found = await findOffers({
      installed: installedPlugins(),
      unattended: !offersAllowed(opts, process.env),
      dataDir: opts.dataDir,
    });
    out = await resolveSurface({ ...request, ...found });
  }
  process.stdout.write(`${JSON.stringify(out)}\n`);
}

if (
  process.argv[1] &&
  realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))
) {
  main(process.argv.slice(2)).catch((e) => {
    console.error(`surface registry: ${e.message}`);
    process.exit(2);
  });
}
