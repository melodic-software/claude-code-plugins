import { readFileSync, statSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";
import { parseArgs } from "node:util";
import { apiLimits } from "../../actions/log-api-budget/rate-guard.mjs";
import { decide, LANE_LEVEL_DEFAULTS } from "./lane-level.mjs";

const HOUR = 3600;
const REPO = "melodic-software/claude-code-plugins";

const hourOf = (epoch) => Math.floor(epoch / HOUR) * HOUR;
const epochOf = (iso) => Math.floor(Date.parse(iso) / 1000);
const isoOf = (epoch) => new Date(epoch * 1000).toISOString().replace(".000Z", "Z");

function jsonl(path) {
  const rows = [];
  for (const line of readFileSync(path, "utf8").split("\n")) {
    if (line.trim() === "") continue;
    try {
      rows.push(JSON.parse(line));
    } catch {
    }
  }
  return rows;
}

const peak = (was, waiting, running) => ({ waiting: Math.max(was?.waiting ?? 0, waiting), running: Math.max(was?.running ?? 0, running) });

const tally = (counts, key) => {
  counts[key] = (counts[key] ?? 0) + 1;
};

export function datedEvents(text, endDate) {
  const lines = text.split("\n");
  const out = [];
  let day = Date.parse(`${endDate}T00:00:00Z`) / 1000;
  let next = null;
  for (let i = lines.length - 1; i >= 0; i -= 1) {
    const m = /^(\d{2}):(\d{2})Z (\S+)(.*)$/.exec(lines[i]);
    if (!m) continue;
    const minutes = Number(m[1]) * 60 + Number(m[2]);
    if (next !== null && minutes - next > 12 * 60) day -= 86400;
    next = minutes;
    out.push({ at: day + minutes * 60, kind: m[3], text: m[4].trim() });
  }
  return out.reverse();
}

export function anchorMisses(events) {
  let misses = 0;
  let checked = 0;
  for (const event of events) {
    if (event.kind !== "WORKFLOW-MERGE") continue;
    const when = /\s(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z)\s/.exec(` ${event.text} `)?.[1];
    if (!when) continue;
    checked += 1;
    const lag = event.at - epochOf(when);
    if (lag < -60 || lag > 86400) misses += 1;
  }
  return { checked, misses };
}

function resetOf(event) {
  const m = /reset=(\d{2}):(\d{2})Z/.exec(event.text);
  if (!m) return undefined;
  let reset = Math.floor(event.at / 86400) * 86400 + (Number(m[1]) * 60 + Number(m[2])) * 60;
  if (reset < event.at) reset += 86400;
  return reset;
}

function ingestWindowRows(windows, at) {
  for (const row of windows) {
    if (!Number.isFinite(row.used) || !Number.isFinite(row.limit) || row.limit <= 0) continue;
    const h = at(hourOf(epochOf(row.sampled_at)));
    if (!h.token || row.used / row.limit > h.token.used / h.token.limit) h.token = { used: row.used, limit: row.limit };
  }
}

function ingestAppRows(app, at) {
  for (const row of app) {
    const hour = epochOf(row.hour);
    if (!Number.isFinite(hour)) continue;
    const h = at(hour);
    if (Number.isFinite(row.min_remaining)) h.appRemaining = Math.min(h.appRemaining ?? Infinity, row.min_remaining);
    h.appLimited = Math.max(h.appLimited ?? 0, row.deny_by_reason?.["github-rate-limited"] ?? 0);
  }
}

function ingestBreakerEvents(events, breaker, at) {
  if (!breaker) return;
  for (const event of events) {
    if (event.kind !== "BREAKER-TRIP") continue;
    const h = at(hourOf(event.at));
    h.signals.push("breaker-trip");
    const reset = resetOf(event);
    if (reset !== undefined) h.reset = Math.max(h.reset ?? 0, reset);
  }
}

function ingestDemandRows(slots, concurrency, at) {
  for (const row of slots) {
    const h = at(hourOf(row.at));
    h.demand.slots = peak(h.demand.slots, row.waiting, row.running);
  }
  for (const row of concurrency) {
    const repo = row.repos?.[REPO];
    if (!repo || repo.partial) continue;
    const h = at(hourOf(epochOf(row.ts)));
    h.demand.proxy = peak(h.demand.proxy, (repo.queued_runs ?? 0) + (repo.waiting_runs ?? 0), repo.in_progress_runs ?? 0);
  }
}

function buildHourlyEntry(hour, h, appLimit) {
  const pools = {};
  if (h.appRemaining !== undefined) pools["lanes-app"] = { used: Math.max(0, appLimit - h.appRemaining), limit: appLimit };
  if (h.token) pools["github-token"] = h.token;
  const signals = [...h.signals];
  if (h.appLimited > 0) signals.push("app-rate-limited");
  if (h.appRemaining === 0) signals.push("app-remaining-0");
  const source = h.demand.slots ? "slots" : h.demand.proxy ? "proxy" : "none";
  return {
    readings: { at: hour + HOUR, pools, signals, ...(h.reset ? { reset: h.reset } : {}) },
    demand: h.demand.slots ?? h.demand.proxy ?? null,
    source,
  };
}

export function hourlyReadings({ windows = [], app = [], events = [], slots = [], concurrency = [], appLimit, breaker = false }) {
  const hours = new Map();
  const at = (hour) => {
    if (!hours.has(hour)) hours.set(hour, { signals: [], demand: {} });
    return hours.get(hour);
  };
  ingestWindowRows(windows, at);
  ingestAppRows(app, at);
  ingestBreakerEvents(events, breaker, at);
  ingestDemandRows(slots, concurrency, at);
  return new Map([...hours].map(([hour, h]) => [hour, buildHourlyEntry(hour, h, appLimit)]));
}

export function parseSlots(text) {
  const rows = [];
  for (const line of text.split("\n")) {
    const m = /^(\S+Z) (?:running|runs_in_progress)=(\d+) (?:waiting|runs_waiting)=(\d+)/.exec(line);
    if (m) rows.push({ at: epochOf(m[1]), running: Number(m[2]), waiting: Number(m[3]) });
  }
  return rows;
}

const quantile = (sorted, q) => (sorted.length === 0 ? null : sorted[Math.min(sorted.length - 1, Math.floor(q * sorted.length))]);
const pct = (x) => (x === null || x === undefined ? "-" : `${(x * 100).toFixed(1)}%`);

export function scaled(readings, level, actual) {
  const app = readings?.pools?.["lanes-app"];
  if (!actual || !app) return readings;
  const used = (app.used * level) / actual;
  const signals = used >= app.limit ? [...readings.signals, "modeled-app-exhausted"] : readings.signals;
  return { ...readings, pools: { ...readings.pools, "lanes-app": { ...app, used: Math.min(used, app.limit) } }, signals };
}

export function replay(byHour, { start, end, config, actual = 0 }) {
  const rows = [];
  let state = null;
  for (let hour = start; hour < end; hour += HOUR) {
    const recorded = byHour.get(hour) ?? { readings: null, demand: null, source: "none" };
    const before = state?.level ?? null;
    const entry = { ...recorded, readings: scaled(recorded.readings, before ?? config["lane-level"].default, actual) };
    state = decide(state, entry.readings, entry.demand, config);
    rows.push({ hour, before, ...state, source: entry.source, readings: entry.readings, demand: entry.demand });
  }
  return rows;
}

const busyLanesAppRatio = (row, config) => {
  const app = row.readings?.pools?.["lanes-app"];
  if (!app || !row.demand) return null;
  const active = row.demand.waiting > 0 || row.demand.running >= (row.before ?? config["lane-level"].default);
  return active ? app.used / app.limit : null;
};

export function summarize(rows, config) {
  const levels = {};
  const reasons = {};
  const sources = {};
  const raisedIntoTrip = [];
  const tripsPerDay = {};
  const signalKinds = {};
  const busyShares = [];
  for (const [i, row] of rows.entries()) {
    tally(levels, row.level);
    tally(reasons, row.reason);
    tally(sources, row.source);
    for (const kind of new Set(row.readings?.signals ?? [])) tally(signalKinds, kind);
    if (row.readings?.signals?.length) tally(tripsPerDay, isoOf(row.hour).slice(0, 10));
    if (row.reason === "step-up" && rows[i + 1]?.readings?.signals?.length) raisedIntoTrip.push(isoOf(rows[i + 1].hour));
    const ratio = busyLanesAppRatio(row, config);
    if (ratio !== null) busyShares.push(ratio);
  }
  busyShares.sort((a, b) => a - b);
  const stepUps = reasons["step-up"] ?? 0;
  return {
    hours: rows.length,
    levels,
    reasons,
    stepUps,
    stepDowns: rows.filter((r) => r.reason === "step-down" && r.before !== null && r.level < r.before).length,
    raisedIntoTrip,
    signalHoursPerDay: tripsPerDay,
    signalHoursByKind: signalKinds,
    demandSource: sources,
    busyLanesAppShare: { n: busyShares.length, p50: quantile(busyShares, 0.5), p90: quantile(busyShares, 0.9), max: busyShares.at(-1) ?? null },
  };
}

function line(row) {
  const app = row.readings?.pools?.["lanes-app"];
  const token = row.readings?.pools?.["github-token"];
  const d = row.demand ? `w${row.demand.waiting}/r${row.demand.running}(${row.source})` : "demand -";
  const sig = row.readings?.signals?.length ? ` signals=${row.readings.signals.join("+")}` : "";
  return `${isoOf(row.hour)} L=${row.level} ${row.reason} streak=${row.streak} app=${pct(app && app.used / app.limit)} token=${pct(token && token.used / token.limit)} ${d}${sig}`;
}

export function main(argv = process.argv.slice(2), log = (text) => console.log(text)) {
  const { values } = parseArgs({
    args: argv,
    options: {
      windows: { type: "string" },
      app: { type: "string" },
      events: { type: "string" },
      slots: { type: "string" },
      concurrency: { type: "string" },
      days: { type: "string", default: "14" },
      "app-limit": { type: "string", default: "5200" },
      end: { type: "string" },
      "events-end-date": { type: "string" },
      pools: { type: "string" },
      signals: { type: "string", default: "app" },
      "actual-level": { type: "string", default: "3" },
      ceiling: { type: "string" },
      "clean-windows": { type: "string" },
      quiet: { type: "boolean", default: false },
    },
  });
  for (const required of ["windows", "app", "events"]) {
    if (!values[required]) throw new Error(`--${required} is required`);
  }
  const eventsText = readFileSync(values.events, "utf8");
  const endDate = values["events-end-date"] ?? statSync(values.events).mtime.toISOString().slice(0, 10);
  const events = datedEvents(eventsText, endDate);
  const appLimit = Number(values["app-limit"]);
  const byHour = hourlyReadings({
    windows: jsonl(values.windows),
    app: jsonl(values.app),
    events,
    slots: values.slots ? parseSlots(readFileSync(values.slots, "utf8")) : [],
    concurrency: values.concurrency ? jsonl(values.concurrency) : [],
    appLimit,
    breaker: values.signals === "all",
  });
  const end = hourOf(values.end ? epochOf(values.end) : Math.floor(Date.now() / 1000));
  const start = end - Number(values.days) * 24 * HOUR;
  const laneLevel = {
    ...LANE_LEVEL_DEFAULTS,
    ...(values.pools ? { pools: values.pools.split(",") } : {}),
    ...(values.ceiling ? { ceiling: Number(values.ceiling) } : {}),
    ...(values["clean-windows"] ? { "clean-windows": Number(values["clean-windows"]) } : {}),
  };
  const config = { "lane-level": laneLevel, api: apiLimits({ resolvedPath: "" }) };
  const actual = Number(values["actual-level"]);
  const rows = replay(byHour, { start, end, config, actual });
  if (!values.quiet) {
    for (const row of rows) log(line(row));
  }
  const summary = summarize(rows, config);
  log(JSON.stringify({ from: isoOf(start), to: isoOf(end), appLimit, pools: laneLevel.pools, signals: values.signals, actualLevel: actual, eventsDating: anchorMisses(events), ...summary }, null, 2));
  return summary;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main();
}
