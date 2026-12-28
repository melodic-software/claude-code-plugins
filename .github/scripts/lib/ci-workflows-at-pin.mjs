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
const NAMED_REFS = Object.freeze({
  main: "refs/heads/main",
  v1: "refs/tags/v1",
});
const resolvedRefs = new Map();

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
  const gitRef = NAMED_REFS[ref];
  if (!gitRef)
    throw new Error(`ci-workflows ref is neither main, v1, nor a full commit sha: ${ref}`);
  if (!resolvedRefs.has(ref)) {
    const targets = gitRef.startsWith("refs/tags/") ? [gitRef, `${gitRef}^{}`] : [gitRef];
    const sha = retried(`git ls-remote of ci-workflows ${ref}`, () => {
      const lines = execFileSync("git", ["ls-remote", REMOTE, ...targets], {
        encoding: "utf8",
        env: ENV,
        stdio: ["ignore", "pipe", "pipe"],
      })
        .trim()
        .split("\n")
        .filter(Boolean);
      const peeled = lines.find((line) => line.endsWith(`${gitRef}^{}`));
      const selected = (peeled ?? lines[0] ?? "").split("\t")[0];
      if (!PIN.test(selected)) throw new Error(`no ${ref} tip in: ${selected}`);
      return selected;
    });
    resolvedRefs.set(ref, sha);
  }
  return resolvedRefs.get(ref);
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
