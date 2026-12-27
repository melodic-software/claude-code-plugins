import type { EngineInterface, PluginOptions } from "claude-code";

const PLUGIN_RE = /^[A-Za-z0-9][A-Za-z0-9._-]*$/;
const KEY_RE = /^[a-z][a-z0-9_]*_enabled$/;
const CONVENTION_HOME_BEGIN = "<!-- BEGIN GENERATED: convention-home -->";
const CONVENTION_HOME_END = "<!-- END GENERATED: convention-home -->";
const CONVENTION_HOME_MAX_LINE = 4096;
const CONVENTION_HOME_SEG_RE = /^[A-Za-z0-9._-]+$/;

export type ModHookEnablementSpec = {
  readonly plugin: string;
  readonly key: string;
  readonly defaultValue: boolean;
  readonly security?: boolean;
  readonly home?: string;
};

export type ParseResult =
  | { readonly status: "absent" }
  | { readonly status: "value"; readonly value: boolean }
  | { readonly status: "invalid"; readonly raw: string };

const toParseResult = (raw: string): ParseResult =>
  raw === "true" || raw === "false"
    ? { status: "value", value: raw === "true" }
    : { status: "invalid", raw };

export type ModEnablementLog = (message: string) => void;

export type ModEnablement = {
  readonly options: PluginOptions;
  readonly spec: ModHookEnablementSpec;
  readonly isDisabledAtLoad: () => boolean;
  readonly isEnabled: () => boolean;
  readonly setEnabled: (value: boolean) => void;
};

const isObject = (value: unknown): value is Record<string, unknown> =>
  value !== null && typeof value === "object" && !Array.isArray(value);

function toPosix(raw: string): string {
  let p = raw.replaceAll("\\", "/");
  const drive = /^([A-Za-z]):(\/.*)?$/.exec(p);
  if (drive && drive[1]) p = `/${drive[1].toLowerCase()}${drive[2] ?? ""}`;
  if (/^\/+$/.test(p)) return "/";
  return p.replace(/\/+$/, "");
}

export function isNoRepositoryLayer(root: string, homeDir: string): boolean {
  const normRoot = toPosix(root);
  const normHome = toPosix(homeDir);
  if (!normRoot) return true;
  if (!normHome) return false;
  if (normRoot === "/") return normHome.startsWith("/");
  return normRoot === normHome || `${normHome}/`.startsWith(`${normRoot}/`);
}

function droppedMessage(key: string, value: string, source: string): string {
  const shown = value.length <= 60 ? value : `${value.slice(0, 60)}...`;
  return `hook-enabled: ${key}: dropped "${shown}" from ${source}; only an unquoted true or false is read`;
}

export function resolveInstallId(pluginRoot: string): string | null {
  const norm = pluginRoot.replaceAll("\\", "/");
  if (!norm.startsWith("/") && !/^[A-Za-z]:\//.test(norm)) return null;
  const marker = "/plugins/cache/";
  const idx = norm.lastIndexOf(marker);
  if (idx < 0) return null;
  const rest = norm.slice(idx + marker.length).split("/");
  if (rest.length < 3 || !rest[0] || !rest[1] || !rest[2]) return null;
  return `${rest[1]}@${rest[0]}`;
}

export function parseRepoBoolean(text: string, key: string): ParseResult {
  const body = text.startsWith("\uFEFF") ? text.slice(1) : text;
  const prefix = `${key}:`;
  for (const rawLine of body.split("\n")) {
    if (!rawLine.startsWith(prefix)) continue;
    let val = rawLine.slice(prefix.length);
    if (val.endsWith("\r")) val = val.slice(0, -1);
    const hashIdx = val.indexOf("#");
    if (hashIdx >= 0) val = val.slice(0, hashIdx);
    return toParseResult(val.trim());
  }
  return { status: "absent" };
}

export interface ExtractPluginOptionParams {
  readonly plugin: string;
  readonly key: string;
  readonly installId: string | null;
  readonly sourceLabel: string;
  readonly log: ModEnablementLog;
}

function stringifyPluginOption(raw: unknown): string {
  if (typeof raw === "boolean") return String(raw);
  if (typeof raw === "string") return raw;
  return JSON.stringify(raw);
}

function collectPluginOptionValues(
  pluginConfigs: Record<string, unknown>,
  { plugin, key, installId }: Pick<ExtractPluginOptionParams, "plugin" | "key" | "installId">,
): Set<string> {
  const values = new Set<string>();
  for (const [entryKey, entry] of Object.entries(pluginConfigs)) {
    const match =
      installId === null
        ? entryKey === plugin || entryKey.startsWith(`${plugin}@`)
        : entryKey === installId;
    if (
      !match ||
      !isObject(entry) ||
      !isObject(entry.options) ||
      !Object.hasOwn(entry.options, key)
    )
      continue;
    const raw = entry.options[key];
    if (raw !== null && raw !== undefined) values.add(stringifyPluginOption(raw));
  }
  return values;
}

export function extractPluginOption(
  settings: unknown,
  params: ExtractPluginOptionParams,
): ParseResult {
  const { key, sourceLabel, log } = params;
  if (!isObject(settings) || !isObject(settings.pluginConfigs)) return { status: "absent" };
  const values = collectPluginOptionValues(settings.pluginConfigs, params);
  if (values.size === 0) return { status: "absent" };
  if (values.size > 1) {
    log(
      `hook-enabled: ${key}: skipped ${sourceLabel}; entries for more than one marketplace set different values`,
    );
    return { status: "absent" };
  }
  const [only] = values;
  return only === undefined ? { status: "absent" } : toParseResult(only);
}

function validateSpec(spec: ModHookEnablementSpec): string | null {
  if (typeof spec.plugin !== "string" || !PLUGIN_RE.test(spec.plugin)) {
    return `hook-enabled: plugin name "${String(spec.plugin)}" is not a plain name`;
  }
  if (typeof spec.key !== "string" || !KEY_RE.test(spec.key)) {
    return `hook-enabled: key "${String(spec.key)}" is not a snake_case <name>_enabled key`;
  }
  if (typeof spec.defaultValue !== "boolean") {
    return `hook-enabled: ${spec.key}: plugin default "${String(spec.defaultValue)}" is not true or false`;
  }
  return null;
}

function debugLog($: EngineInterface, message: string): void {
  try {
    $.ui.log(message, { to: "debug" });
  } catch {}
}

function trimConventionLine(raw: string): string {
  let s = raw.endsWith("\r") ? raw.slice(0, -1) : raw;
  if (s.length > CONVENTION_HOME_MAX_LINE) s = s.slice(0, CONVENTION_HOME_MAX_LINE);
  if (s.startsWith("\uFEFF")) s = s.slice(1);
  return s.trim();
}

export function isPureAgentsShim(text: string): boolean {
  let seen = false;
  for (const rawLine of text.split("\n")) {
    const trimmed = trimConventionLine(rawLine);
    if (!trimmed) continue;
    if (trimmed !== "@AGENTS.md") return false;
    seen = true;
  }
  return seen;
}

interface ConventionScanState {
  inRegion: boolean;
  regions: number;
  pointers: number;
  declined: boolean;
  token: string;
}

function scanConventionLine(rawLine: string, state: ConventionScanState): boolean {
  let line = rawLine.endsWith("\r") ? rawLine.slice(0, -1) : rawLine;
  if (line.length > CONVENTION_HOME_MAX_LINE) line = line.slice(0, CONVENTION_HOME_MAX_LINE);
  const trimmed = trimConventionLine(line);
  if (trimmed === CONVENTION_HOME_BEGIN) {
    if (state.inRegion) return true;
    state.inRegion = true;
    state.regions += 1;
    return false;
  }
  if (trimmed === CONVENTION_HOME_END) {
    state.inRegion = false;
    return false;
  }
  if (!state.inRegion) return false;
  if (trimmed === "declined") {
    state.declined = true;
    return false;
  }
  const firstTick = line.indexOf("`");
  const secondTick = firstTick >= 0 ? line.indexOf("`", firstTick + 1) : -1;
  if (secondTick > firstTick) {
    state.pointers += 1;
    if (state.pointers === 1) state.token = line.slice(firstTick + 1, secondTick);
  }
  return false;
}

function classifyConventionScan(state: ConventionScanState): {
  readonly state: string;
  readonly token: string;
} {
  if (state.inRegion) return { state: "unterminated", token: "" };
  if (state.regions === 0) return { state: "none", token: "" };
  if (state.declined && state.pointers > 0) return { state: "mixed", token: "" };
  if (state.declined) return { state: "declined", token: "" };
  if (state.pointers === 0) return { state: "empty", token: "" };
  if (state.pointers === 1) return { state: "one", token: state.token };
  return { state: "many", token: "" };
}

export function scanConventionHome(text: string): {
  readonly state: string;
  readonly token: string;
} {
  const state = { inRegion: false, regions: 0, pointers: 0, declined: false, token: "" };
  for (const rawLine of text.split("\n")) {
    if (scanConventionLine(rawLine, state)) return { state: "nested", token: "" };
  }
  return classifyConventionScan(state);
}

export function isValidConventionHome(token: string): boolean {
  if (
    !token ||
    token.startsWith("/") ||
    token.startsWith("~") ||
    token.includes("\\") ||
    token.includes(":")
  ) {
    return false;
  }
  const stripped = token.replace(/\/+$/, "");
  if (!stripped) return false;
  for (const seg of stripped.split("/")) {
    if (!seg || seg === "." || seg === ".." || !CONVENTION_HOME_SEG_RE.test(seg)) return false;
    const bare = seg.replace(/\.+$/, "");
    if (bare.toLowerCase() === ".git") return false;
  }
  return true;
}

async function safeStat($: EngineInterface, path: string, resolve = false) {
  try {
    return resolve ? await $.fs.stat(path, { resolve: true }) : await $.fs.stat(path);
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    return msg.includes("no implementation") ? ("unstubbed" as const) : undefined;
  }
}

async function readRootFile(
  $: EngineInterface,
  path: string,
): Promise<{ readonly text: string; readonly realPath?: string } | null> {
  const st = await safeStat($, path, true);
  if (st === undefined) return null;
  if (st !== "unstubbed" && st.kind !== "file") return null;
  const text = await $.fs.read(path).catch(() => undefined);
  if (typeof text !== "string") return null;
  return { text, realPath: st === "unstubbed" ? undefined : st.realPath };
}

async function verifyConventionHomeDir(
  $: EngineInterface,
  cleanRoot: string,
  homeDir: string,
): Promise<string | null> {
  const target = `${cleanRoot}/${homeDir}`;
  const [rootStat, targetStat] = await Promise.all([
    safeStat($, cleanRoot, true),
    safeStat($, target, true),
  ]);
  if (targetStat === "unstubbed") return homeDir;
  if (targetStat === undefined || targetStat.kind !== "dir" || targetStat.isLink) return null;
  if (!rootStat || rootStat === "unstubbed" || !rootStat.realPath || !targetStat.realPath) {
    return null;
  }
  const physRoot = toPosix(rootStat.realPath);
  const physTarget = toPosix(targetStat.realPath);
  const expected = physRoot === "/" ? `/${homeDir}` : `${physRoot}/${homeDir}`;
  return physTarget === expected ? homeDir : null;
}

function isSamePhysicalFile(
  a: { readonly realPath?: string } | null,
  b: { readonly realPath?: string } | null,
): boolean {
  return Boolean(
    a !== null &&
      b !== null &&
      a.realPath !== undefined &&
      b.realPath !== undefined &&
      toPosix(a.realPath) === toPosix(b.realPath),
  );
}

async function readAutomationConventionHome(
  $: EngineInterface,
  cleanRoot: string,
): Promise<{ readonly state: string; readonly token: string }> {
  const autoPath = `${cleanRoot}/automation.json`;
  const st = await safeStat($, autoPath);
  if (st === undefined) return { state: "none", token: "" };
  if (st !== "unstubbed" && (st.isLink || st.kind !== "file")) return { state: "none", token: "" };
  const text = await $.fs.read(autoPath).catch(() => undefined);
  if (typeof text !== "string") return { state: "none", token: "" };
  let doc: unknown;
  try {
    doc = JSON.parse(text.replace(/^\uFEFF/, ""));
  } catch {
    return { state: "none", token: "" };
  }
  if (
    !isObject(doc) ||
    !isObject(doc.conventions) ||
    !Object.hasOwn(doc.conventions, "home") ||
    doc.conventions.home === null
  ) {
    return { state: "none", token: "" };
  }
  if (typeof doc.conventions.home !== "string") return { state: "invalid", token: "" };
  return { state: "one", token: doc.conventions.home };
}

export async function resolveConventionHome(
  $: EngineInterface,
  root: string,
): Promise<string | null> {
  const cleanRoot = root.replace(/[\\/]+$/, "");
  if (!cleanRoot) return "docs/conventions";
  const autoScan = await readAutomationConventionHome($, cleanRoot);
  if (autoScan.state !== "none") {
    if (autoScan.state !== "one" || !isValidConventionHome(autoScan.token)) return null;
    return verifyConventionHomeDir($, cleanRoot, autoScan.token.replace(/\/+$/, ""));
  }
  const [agentsFile, claudeFileRaw] = await Promise.all([
    readRootFile($, `${cleanRoot}/AGENTS.md`),
    readRootFile($, `${cleanRoot}/CLAUDE.md`),
  ]);
  const claudeFile = isSamePhysicalFile(agentsFile, claudeFileRaw) ? null : claudeFileRaw;
  const agentsScan = scanConventionHome(agentsFile?.text ?? "");
  const claudeText = claudeFile?.text ?? "";
  const claudeScan = scanConventionHome(isPureAgentsShim(claudeText) ? "" : claudeText);
  const chosen = agentsScan.state === "none" ? claudeScan : agentsScan;
  if (chosen.state === "none" || chosen.state === "empty") return "docs/conventions";
  if (chosen.state !== "one" || !isValidConventionHome(chosen.token)) return null;
  return verifyConventionHomeDir($, cleanRoot, chosen.token.replace(/\/+$/, ""));
}

async function resolveSettingsLayers(
  $: EngineInterface,
  spec: ModHookEnablementSpec,
  installId: string | null,
  emit: ModEnablementLog,
): Promise<boolean | null> {
  const entryLabel = installId ?? `${spec.plugin}@*`;
  const [policy, flag, user] = await Promise.all([
    $.settings.read({ source: "policy" }).catch(() => undefined),
    $.settings.read({ source: "flag" }).catch(() => undefined),
    $.settings.read({ source: "user" }).catch(() => undefined),
  ]);
  for (const [source, settings] of [
    ["policy", policy],
    ["flag", flag],
    ["user", user],
  ] as const) {
    if (settings === undefined) continue;
    const label = `pluginConfigs["${entryLabel}"] in ${source} settings`;
    const parsed = extractPluginOption(settings, {
      plugin: spec.plugin,
      key: spec.key,
      installId,
      sourceLabel: label,
      log: emit,
    });
    if (parsed.status === "value") return parsed.value;
    if (parsed.status === "invalid") emit(droppedMessage(spec.key, parsed.raw, label));
  }
  return null;
}

async function readRegularRepoText(
  $: EngineInterface,
  file: string,
  key: string,
  emit: ModEnablementLog,
): Promise<string | null> {
  const st = await safeStat($, file);
  if (st === undefined) return null;
  if (st !== "unstubbed") {
    if (st.isLink) {
      emit(
        `hook-enabled: ${key}: skipped ${file}; a symlink, and the repository layer reads only regular files`,
      );
      return null;
    }
    if (st.kind !== "file") return null;
  }
  const text = await $.fs.read(file).catch(() => undefined);
  return typeof text === "string" ? text : null;
}

async function resolveRepoLayer(
  $: EngineInterface,
  spec: ModHookEnablementSpec,
  projectDir: string | undefined,
  emit: ModEnablementLog,
): Promise<boolean | null> {
  const [sessionRoot, homeEnv, userProfile] = await Promise.all([
    $.session.root().catch(() => undefined),
    $.env.get("HOME").catch(() => undefined),
    $.env.get("USERPROFILE").catch(() => undefined),
  ]);
  const root = sessionRoot || projectDir || "";
  const homeDir = homeEnv || userProfile || "";
  if (isNoRepositoryLayer(root, homeDir)) return null;
  const resolvedHome =
    spec.home === undefined
      ? await resolveConventionHome($, root)
      : spec.home.replace(/^[\\/]+|[\\/]+$/g, "");
  if (resolvedHome === null) return null;
  const file = `${root.replace(/[\\/]+$/, "")}/${resolvedHome}/${spec.plugin}.yaml`;
  const text = await readRegularRepoText($, file, spec.key, emit);
  if (text === null) return null;
  const parsed = parseRepoBoolean(text, spec.key);
  if (parsed.status === "value") return parsed.value || !spec.security ? parsed.value : null;
  if (parsed.status === "invalid") emit(droppedMessage(spec.key, parsed.raw, file));
  return null;
}

export async function resolveModHookEnabled(
  $: EngineInterface,
  options: PluginOptions,
  spec: ModHookEnablementSpec,
  projectDir?: string,
  log?: ModEnablementLog,
): Promise<boolean> {
  const emit: ModEnablementLog = log ?? ((message) => debugLog($, message));
  const usageError = validateSpec(spec);
  if (usageError !== null) {
    emit(usageError);
    return true;
  }

  const fromSettings = await resolveSettingsLayers($, spec, resolveInstallId($.plugin.root), emit);
  if (fromSettings !== null) return fromSettings;

  const rawOpt = options[spec.key];
  if (typeof rawOpt === "boolean") {
    if (rawOpt !== spec.defaultValue) return rawOpt;
  } else if (rawOpt !== undefined) {
    emit(droppedMessage(spec.key, String(rawOpt), `options.${spec.key}`));
  }

  const fromRepo = await resolveRepoLayer($, spec, projectDir, emit);
  if (fromRepo !== null) return fromRepo;

  return spec.defaultValue;
}

export function createModEnablement(
  options: PluginOptions,
  spec: ModHookEnablementSpec,
): ModEnablement {
  const usageError = validateSpec(spec);
  const raw = options[spec.key];
  let enabled = usageError === null ? (typeof raw === "boolean" ? raw : spec.defaultValue) : true;
  const disabledAtLoad =
    usageError === null && !spec.security && spec.defaultValue && Object.is(raw, false);

  return {
    options,
    spec,
    isDisabledAtLoad: () => disabledAtLoad,
    isEnabled: () => enabled,
    setEnabled: (value: boolean) => {
      enabled = value;
    },
  };
}

export async function refreshModEnablement(
  $: EngineInterface,
  gate: ModEnablement,
  projectDir?: string,
): Promise<boolean> {
  const next = await resolveModHookEnabled($, gate.options, gate.spec, projectDir);
  gate.setEnabled(next);
  return next;
}
