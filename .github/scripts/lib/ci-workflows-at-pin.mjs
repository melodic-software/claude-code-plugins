import { execFileSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  renameSync,
  rmSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const LOCK = ".github/workflows/actions.lock";
const LOCKED_COMMIT =
  /^ {4}'melodic-software\/ci-workflows@main':\n(?: {8}.*\n)*? {8}commit: 'sha1-([0-9a-f]{40})'$/m;

export function lockedCommit(lock) {
  const [, commit] = LOCKED_COMMIT.exec(lock) ?? [];
  if (commit) return commit;
  throw new Error(
    `${LOCK} names no commit for melodic-software/ci-workflows@main, so this suite cannot load the code it takes from there. Fix: run \`git checkout origin/main -- ${LOCK}\`, then \`gh actions-lock --no-narrow --no-interactive\`, and commit the lock file. Not a fix: a commit written into this script, or a copy of that code.`,
  );
}

const CONTRACT = ".github/actions/run-automation-core/handoff-contract.cjs";
const CONTRACT_SOURCES = [
  "package.json",
  "packages/automation-core",
  ".github/actions",
  ".github/scripts",
];

function loadContract(root) {
  return createRequire(join(root, "package.json"))(`./${CONTRACT}`);
}

const REMOTE = "https://github.com/melodic-software/ci-workflows.git";
const CACHE = join(tmpdir(), "ci-workflows-at-pin");
const ATTEMPTS = 3;
const PIN = /^[0-9a-f]{40}$/;
let mainTip;

const LOCAL = new Set(
  execFileSync("git", ["rev-parse", "--local-env-vars"], { encoding: "utf8" })
    .split("\n")
    .filter(Boolean),
);
const ENV = {
  ...Object.fromEntries(Object.entries(process.env).filter(([name]) => !LOCAL.has(name))),
  GIT_TERMINAL_PROMPT: "0",
};

const git = (dir, ...args) =>
  execFileSync("git", ["-C", dir, ...args], {
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
    env: ENV,
    stdio: ["ignore", "pipe", "pipe"],
  });

const pause = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);

function retried(what, run) {
  for (let attempt = 1; ; attempt += 1) {
    try {
      return run();
    } catch (error) {
      if (attempt === ATTEMPTS)
        throw new Error(`${what} failed: ${String(error.stderr || error.message).trim()}`);
      pause(2000 * attempt);
    }
  }
}

function commitOf(ref) {
  if (PIN.test(ref)) return ref;
  if (ref !== "main")
    throw new Error(`ci-workflows ref is neither main nor a full commit sha: ${ref}`);
  mainTip ??= retried("git ls-remote of ci-workflows main", () => {
    const sha = execFileSync("git", ["ls-remote", REMOTE, "refs/heads/main"], {
      encoding: "utf8",
      env: ENV,
      stdio: ["ignore", "pipe", "pipe"],
    }).split("\t")[0];
    if (!PIN.test(sha)) throw new Error(`no main tip in: ${sha}`);
    return sha;
  });
  return mainTip;
}

function pinned(pin) {
  if (!PIN.test(pin)) throw new Error(`ci-workflows pin is not a full commit sha: ${pin}`);
  const dir = join(CACHE, pin);
  if (existsSync(join(dir, "ready"))) {
    const now = new Date();
    utimesSync(dir, now, now);
    return dir;
  }
  mkdirSync(CACHE, { recursive: true });
  const work = mkdtempSync(join(CACHE, `${pin}-`));
  try {
    git(work, "init", "-q");
    retried(`git fetch of ci-workflows ${pin}`, () =>
      git(work, "fetch", "-q", "--depth", "1", "--no-tags", REMOTE, pin),
    );
    writeFileSync(join(work, "ready"), "");
    try {
      renameSync(work, dir);
    } catch (error) {
      if (!existsSync(join(dir, "ready"))) throw error;
      rmSync(work, { recursive: true, force: true });
    }
    return dir;
  } catch (error) {
    rmSync(work, { recursive: true, force: true });
    throw error;
  }
}

export async function fetchAtPin(ref, path) {
  const sha = commitOf(ref);
  return git(pinned(sha), "show", `${sha}:${path}`);
}

export async function importAtPin(ref, path, sources = CONTRACT_SOURCES) {
  const sha = commitOf(ref);
  const root = mkdtempSync(join(tmpdir(), "ci-workflows-module-"));
  process.once("exit", () => rmSync(root, { recursive: true, force: true }));
  const archive = join(root, "actions.tar");
  git(pinned(sha), "archive", "--format=tar", `--output=${archive}`, sha, ...sources);
  execFileSync("tar", ["-xf", archive, "-C", root]);
  return import(pathToFileURL(join(root, path)).href);
}

export async function contractAtPin(pin) {
  const sha = commitOf(pin);
  const root = mkdtempSync(join(tmpdir(), "ci-workflows-at-pin-"));
  try {
    const archive = join(root, "contract.tar");
    git(pinned(sha), "archive", "--format=tar", `--output=${archive}`, sha, ...CONTRACT_SOURCES);
    execFileSync("tar", ["-xf", archive, "-C", root]);
    return loadContract(root);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}
