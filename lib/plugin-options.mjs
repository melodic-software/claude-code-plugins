import { closeSync, constants, fstatSync, openSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

const MANAGED_DIRS = {
  darwin: "/Library/Application Support/ClaudeCode",
  linux: "/etc/claude-code",
  win32: "C:\\Program Files\\ClaudeCode",
};

export class OptionsError extends Error {}

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);

export function managedSettingsFiles(platform = process.platform) {
  const dir = MANAGED_DIRS[platform];
  if (!dir) return [];
  const dropin = join(dir, "managed-settings.d");
  let names = [];
  try {
    names = readdirSync(dropin);
  } catch (error) {
    if (error.code !== "ENOENT" && error.code !== "ENOTDIR") {
      throw new OptionsError(
        `managed settings directory ${dropin} cannot be read (${error.code ?? error.message})`,
      );
    }
  }
  const dropins = names.filter((n) => n.endsWith(".json") && !n.startsWith(".")).sort();
  return [join(dir, "managed-settings.json"), ...dropins.map((name) => join(dropin, name))];
}

export function resolveInstall(pluginRoot) {
  const parts = pluginRoot.replaceAll("\\", "/").split("/");
  const at = parts.lastIndexOf("cache");
  if (
    at > 0 &&
    parts[at - 1] === "plugins" &&
    parts.length - at === 4 &&
    parts.slice(at + 1).every(Boolean)
  ) {
    const [marketplace, name] = parts.slice(at + 1, at + 3);
    const configRoot = parts.slice(0, at - 1).join("/") || "/";
    return {
      pluginId: `${name}@${marketplace}`,
      name,
      userSettings: join(configRoot, "settings.json"),
    };
  }
  let name = null;
  try {
    name = JSON.parse(readFileSync(join(pluginRoot, ".claude-plugin", "plugin.json"), "utf8")).name;
  } catch {}
  return {
    pluginId: null,
    name: typeof name === "string" && name ? name : null,
    userSettings: null,
  };
}

function readRegularTextOrNull(file) {
  let fd;
  try {
    fd = openSync(file, constants.O_RDONLY | (constants.O_NONBLOCK ?? 0));
    if (!fstatSync(fd).isFile())
      throw new OptionsError(`settings file ${file} is not a regular file`);
    return readFileSync(fd, "utf8");
  } catch (error) {
    if (error instanceof OptionsError) throw error;
    if (error.code === "ENOENT") return null;
    if (error.code === "EISDIR")
      throw new OptionsError(`settings file ${file} is not a regular file`);
    throw new OptionsError(`settings file ${file} cannot be read (${error.code ?? error.message})`);
  } finally {
    if (fd !== undefined) {
      try {
        closeSync(fd);
      } catch {}
    }
  }
}

function readSettingsObject(file) {
  const text = readRegularTextOrNull(file);
  if (text === null) return null;
  let settings;
  try {
    settings = JSON.parse(text);
  } catch (error) {
    throw new OptionsError(`settings file ${file} is not valid JSON (${error.message})`);
  }
  if (!isObject(settings)) throw new OptionsError(`settings file ${file} is not a JSON object`);
  return settings;
}

function takeConfigEntryOptions(configs, key, file) {
  const entry = configs[key];
  if (!isObject(entry))
    throw new OptionsError(`pluginConfigs["${key}"] in ${file} is not an object`);
  if (!Object.hasOwn(entry, "options")) return [];
  if (!isObject(entry.options))
    throw new OptionsError(`pluginConfigs["${key}"].options in ${file} is not an object`);
  return [entry.options];
}

function optionsIn(file, install) {
  const settings = readSettingsObject(file);
  if (settings === null || !Object.hasOwn(settings, "pluginConfigs")) return [];
  const configs = settings.pluginConfigs;
  if (!isObject(configs)) throw new OptionsError(`pluginConfigs in ${file} is not an object`);
  if (install.pluginId === null && install.name === null) return [];
  const matches = (key) =>
    install.pluginId === null
      ? key === install.name || key.startsWith(`${install.name}@`)
      : key === install.pluginId;
  return Object.keys(configs)
    .filter(matches)
    .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))
    .flatMap((key) => takeConfigEntryOptions(configs, key, file));
}

function collectScopedOptions(file, scope, install, keys, { booleans, into }) {
  for (const options of optionsIn(file, install)) {
    for (const key of keys) {
      if (!Object.hasOwn(options, key)) continue;
      const value =
        booleans && typeof options[key] === "boolean" ? String(options[key]) : options[key];
      if (typeof value !== "string") throw new OptionsError(`${key} in ${file} is not a string`);
      into[key] = { value, scope, file };
    }
  }
}

export function readOperatorOptions(install, managedFiles, keys, { booleans = false } = {}) {
  const user = {};
  const managed = {};
  if (install.userSettings !== null)
    collectScopedOptions(install.userSettings, "user", install, keys, { booleans, into: user });
  for (const file of managedFiles)
    collectScopedOptions(file, "managed", install, keys, { booleans, into: managed });
  return { ...user, ...managed };
}

const UNEXPANDED_USER_CONFIG_RE = /^\$\{user_config\./;

export function readBrandingOption(
  pluginRoot,
  explicitOption = null,
  {
    env = process.env,
    stderr = (msg) => process.stderr.write(msg),
    fallbackToConfigDir = false,
    platform = process.platform,
    managedFiles = null,
  } = {},
) {
  if (
    typeof explicitOption === "string" &&
    explicitOption !== "" &&
    !UNEXPANDED_USER_CONFIG_RE.test(explicitOption)
  ) {
    return explicitOption;
  }
  if (env.CLAUDE_PLUGIN_OPTION_BRANDING) {
    return env.CLAUDE_PLUGIN_OPTION_BRANDING;
  }
  try {
    const install = resolveInstall(pluginRoot);
    const userSettings =
      install.userSettings ??
      (fallbackToConfigDir && env.CLAUDE_CONFIG_DIR
        ? join(env.CLAUDE_CONFIG_DIR, "settings.json")
        : null);
    const files = managedFiles ?? managedSettingsFiles(platform);
    return (
      readOperatorOptions({ ...install, userSettings }, files, ["branding"]).branding?.value ?? null
    );
  } catch (err) {
    if (err instanceof OptionsError) {
      stderr(`notice: branding userConfig: ${err.message}\n`);
      return null;
    }
    throw err;
  }
}
