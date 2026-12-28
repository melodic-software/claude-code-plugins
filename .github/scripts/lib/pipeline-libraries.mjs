import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, realpathSync } from "node:fs";
import { dirname, isAbsolute, join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const PIN = "shared-files.json";
const checkout = findCheckout(import.meta.dirname);
const starter = join(checkout, "shared-files.mjs");
const manifest = JSON.parse(readFileSync(join(checkout, PIN), "utf8"));
const FETCH_ATTEMPTS = 3;
const FETCH_TIMEOUT_MS = 60_000;
const RETRY_PAUSE_MS = 2000;
const BUDGET_SCRIPT = "/.github/actions/setup-api-budget/api-budget.bash";
const home = manifest.homes.find(({ to }) => to === ".shared-files/ci-workflows");
if (!/^sha256:[a-f0-9]{64}$/u.test(home?.digest) || !/^[a-f0-9]{40}$/u.test(home.commit)) {
  throw new Error("shared-files.json needs a pinned ci-workflows home with a digest");
}

function findCheckout(directory) {
  if (existsSync(join(directory, PIN))) return directory;
  const parent = dirname(directory);
  if (parent === directory) throw new Error(`No ${PIN} above ${import.meta.dirname}`);
  return findCheckout(parent);
}

// Invariant: the base checkout decides which bytes may run, even when the action pin differs.
function matchesPin(root) {
  const hash = createHash("sha256");
  try {
    for (const name of home.paths.toSorted()) {
      const file = join(root, name);
      if (realpathSync(file) !== file) return false;
      const digest = createHash("sha256").update(readFileSync(file)).digest("hex");
      hash.update(`${digest}  ${name}\n`);
    }
    return `sha256:${hash.digest("hex")}` === home.digest;
  } catch (error) {
    if (error.code === "ENOENT") return false;
    throw error;
  }
}

const pause = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);

function prepare(script) {
  if (script && isAbsolute(script) && script.endsWith(BUDGET_SCRIPT)) {
    const action = resolve(script.slice(0, -BUDGET_SCRIPT.length));
    if (matchesPin(action)) return action;
  }
  const root = join(checkout, home.to);
  if (matchesPin(root)) return root;
  for (let attempt = 1; attempt <= FETCH_ATTEMPTS; attempt += 1) {
    const { status } = spawnSync(process.execPath, [starter], {
      cwd: checkout,
      stdio: ["ignore", "ignore", "inherit"],
      timeout: FETCH_TIMEOUT_MS,
    });
    if (status === 0 && matchesPin(root)) return root;
    if (attempt < FETCH_ATTEMPTS) pause(RETRY_PAUSE_MS * attempt);
  }
  throw new Error(`Could not prepare ci-workflows at ${home.commit} from shared-files.json`);
}

const root = prepare(process.env.API_BUDGET_SCRIPT);
export function pipelineFile(name) {
  if (!home.paths.includes(name)) throw new Error(`Unpinned ci-workflows file: ${name}`);
  return pathToFileURL(join(root, name));
}

export const budgetFile = (name) => pipelineFile(`.github/actions/setup-api-budget/${name}`);
