// GENERATED from lib/open-file.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { spawn, spawnSync } from "node:child_process";
import { accessSync, constants, readFileSync, statSync } from "node:fs";
import { delimiter, join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const USAGE = "usage: node open-file.mjs [--editor] <path>";
const LAUNCH_WAIT_MS = 5000;
const WSLPATH_TIMEOUT_MS = 10000;

function isWsl(host) {
  return (
    host.platform === "linux" &&
    (Boolean(host.env.WSL_DISTRO_NAME) || /microsoft/i.test(host.procVersion))
  );
}

function viaCmd(host, line) {
  const cmd = host.find("cmd");
  return cmd && { command: cmd, args: ["/d", "/v:off", "/s", "/c", `"${line}"`], verbatim: true };
}

const holdsNoCmdQuoteOrVariable = (text) => !/["%]/.test(text);

function tool(host, name, file) {
  const command = host.find(name);
  return command && { command, args: [file] };
}

const OPENERS = [
  {
    name: "editor",
    applies: (host) => host.editor,
    build: (host, file) => {
      const code = host.find("code");
      if (!code) return null;
      if (host.platform === "win32")
        return (
          holdsNoCmdQuoteOrVariable(code) &&
          holdsNoCmdQuoteOrVariable(file) &&
          viaCmd(host, `"${code}" "${file}"`)
        );
      return { command: code, args: [file] };
    },
  },
  {
    name: "wsl",
    applies: isWsl,
    build: (host, file) => {
      const explorer = host.find("explorer.exe");
      if (!explorer || !host.find("wslpath")) return null;
      const windowsPath = host.winPath(file);
      return windowsPath && { command: explorer, args: [windowsPath], successCodes: [0, 1] };
    },
  },
  {
    name: "macos",
    applies: (host) => host.platform === "darwin",
    build: (host, file) => tool(host, "open", file),
  },
  {
    name: "windows",
    applies: (host) => host.platform === "win32",
    build: (host, file) => holdsNoCmdQuoteOrVariable(file) && viaCmd(host, `start "" "${file}"`),
  },
  {
    name: "linux",
    applies: (host) => host.platform === "linux",
    build: (host, file) => tool(host, "xdg-open", file),
  },
];

export function openerPlans(file, host) {
  const plans = [];
  for (const row of OPENERS) {
    if (!row.applies(host)) continue;
    const plan = row.build(host, file);
    if (plan) plans.push({ name: row.name, successCodes: [0], verbatim: false, ...plan });
  }
  return plans;
}

function isExecutableFile(candidate) {
  try {
    accessSync(candidate, constants.X_OK);
    return statSync(candidate).isFile();
  } catch {
    return false;
  }
}

function findOnPath(name, env, platform) {
  const exts =
    platform === "win32"
      ? [...(env.PATHEXT ?? ".COM;.EXE;.BAT;.CMD").split(";").filter(Boolean), ""]
      : [""];
  for (const dir of (env.PATH ?? env.Path ?? "").split(delimiter)) {
    if (!dir) continue;
    for (const ext of exts) {
      const candidate = join(dir, name + ext);
      if (isExecutableFile(candidate)) return candidate;
    }
  }
  return null;
}

function readProcVersion() {
  try {
    return readFileSync("/proc/version", "utf8");
  } catch {
    return "";
  }
}

function wslWindowsPath(file, find) {
  const out = spawnSync(find("wslpath"), ["-w", file], {
    encoding: "utf8",
    timeout: WSLPATH_TIMEOUT_MS,
  });
  return out.status === 0 ? out.stdout.trim() || null : null;
}

function launch(plan) {
  return new Promise((done) => {
    let child;
    try {
      child = spawn(plan.command, plan.args, {
        detached: true,
        stdio: "ignore",
        windowsVerbatimArguments: plan.verbatim,
        windowsHide: true,
      });
    } catch (error) {
      done({ code: null, error });
      return;
    }
    const timer = setTimeout(() => {
      child.unref();
      done({ code: null, running: true });
    }, LAUNCH_WAIT_MS);
    timer.unref();
    child.once("error", (error) => {
      clearTimeout(timer);
      done({ code: null, error });
    });
    child.once("exit", (code) => {
      clearTimeout(timer);
      done({ code });
    });
  });
}

export function defaultHost({
  editor = false,
  env = process.env,
  platform = process.platform,
} = {}) {
  const find = (name) => findOnPath(name, env, platform);
  return {
    editor,
    env,
    platform,
    procVersion: platform === "linux" ? readProcVersion() : "",
    find,
    winPath: (file) => wslWindowsPath(file, find),
    run: launch,
  };
}

export async function openFile(file, host = defaultHost()) {
  const absolute = resolve(file);
  const failures = [];
  for (const plan of openerPlans(absolute, host)) {
    const result = await host.run(plan);
    if (result.running || plan.successCodes.includes(result.code))
      return { path: absolute, opened: true, via: plan.name, failures };
    failures.push({
      via: plan.name,
      command: plan.command,
      code: result.code,
      error: result.error?.message,
    });
  }
  return { path: absolute, opened: false, via: null, failures };
}

export function wslLink(absolute, distro) {
  return `file://wsl.localhost/${encodeURIComponent(distro)}${pathToFileURL(absolute).pathname}`;
}

async function main(argv) {
  const editor = argv[0] === "--editor";
  const rest = editor ? argv.slice(1) : argv;
  if (rest.length !== 1 || rest[0].startsWith("--")) {
    process.stderr.write(`${USAGE}\n`);
    return 2;
  }
  const absolute = resolve(rest[0]);
  if (!statSync(absolute, { throwIfNoEntry: false })?.isFile()) {
    process.stderr.write(`open-file: not a file: ${absolute}\n`);
    return 2;
  }
  const host = defaultHost({ editor });
  process.stdout.write(`${absolute}\n`);
  if (isWsl(host) && host.env.WSL_DISTRO_NAME)
    process.stdout.write(`${wslLink(absolute, host.env.WSL_DISTRO_NAME)}\n`);
  const result = await openFile(absolute, host);
  for (const failure of result.failures) {
    process.stderr.write(
      `open-file: ${failure.via} opener ${failure.command} failed (${failure.error ?? `exit ${failure.code}`})\n`,
    );
  }
  if (!result.opened)
    process.stderr.write(
      "open-file: no opener could open the file on this host; open the path above yourself.\n",
    );
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main(process.argv.slice(2)).then(
    (code) => process.exit(code),
    (err) => {
      process.stderr.write(`open-file: ${err.stack ?? err.message}\n`);
      process.exit(2);
    },
  );
}
