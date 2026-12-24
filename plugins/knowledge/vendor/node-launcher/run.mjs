import { spawnSync } from "node:child_process";
import path from "node:path";
import { pathToFileURL } from "node:url";

const registerHook = path.join(import.meta.dirname, "register-hook.mjs");

export function resolvePluginData(flagValue, env) {
  if (flagValue) {
    if (flagValue.includes("${") || flagValue.includes("<plugin-data>")) {
      throw new Error(`\`--data-dir\` got an unsubstituted placeholder: \`${flagValue}\``);
    }
    return flagValue;
  }
  // https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves
  const inherited = env.CLAUDE_PLUGIN_DATA;
  const lastSegment =
    inherited
      ?.replace(/[\\/]+$/, "")
      .split(/[\\/]/)
      .pop() ?? "";
  return /^knowledge(-|$)/.test(lastSegment) ? inherited : undefined;
}

export function takeDataDirFlag(argv) {
  if (argv[0] !== "--data-dir") {
    return { dataDir: undefined, rest: [...argv] };
  }
  if (argv.length < 2) {
    throw new Error("`--data-dir` requires a directory value");
  }
  return { dataDir: argv[1], rest: argv.slice(2) };
}

export function parseDataDirArgs(argv) {
  const { dataDir, rest } = takeDataDirFlag(argv);
  const [script, ...scriptArgs] = rest;
  return { dataDir, script, rest: scriptArgs };
}

export function dataDirEnv(inherited, parsed) {
  return parsed.dataDir ? { ...inherited, CLAUDE_PLUGIN_DATA: parsed.dataDir } : inherited;
}

export function launch({
  packageDir,
  argv,
  usage,
  parse = parseDataDirArgs,
  childEnv = dataDirEnv,
  env = process.env,
  stderr = process.stderr,
  spawn = spawnSync,
}) {
  const { CLAUDE_PLUGIN_DATA: _inherited, ...inherited } = env;
  let parsed;
  let child;
  try {
    parsed = parse(argv);
    parsed.dataDir = resolvePluginData(parsed.dataDir, env);
    child = childEnv(inherited, parsed, env);
  } catch (error) {
    stderr.write(`${error instanceof Error ? error.message : String(error)}\n${usage}`);
    return 2;
  }

  if (!parsed.script) {
    stderr.write(usage);
    return 2;
  }

  const target = path.resolve(packageDir, parsed.script);
  const rel = path.relative(packageDir, target);
  if (rel.startsWith("..") || path.isAbsolute(rel)) {
    stderr.write(`Refusing to run a script outside the extraction directory: ${parsed.script}\n`);
    return 2;
  }

  const result = spawn(
    process.execPath,
    ["--import", pathToFileURL(registerHook).href, target, ...parsed.rest],
    { stdio: "inherit", env: child },
  );
  return result.status ?? 1;
}
