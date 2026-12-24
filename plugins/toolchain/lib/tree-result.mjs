import { execFileSync, spawn } from "node:child_process";
import {
  copyFileSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

export const SKILLS = ["check", "lint"];
const OVERALL = /^Overall: (PASS|FAIL|INCOMPLETE|STOPPED)(?![A-Za-z])/;
const MAX_LINE = 2000;

function git(dir, args, env, input) {
  return execFileSync("git", ["-C", dir, ...args], {
    encoding: "utf8",
    env: { ...process.env, GIT_OPTIONAL_LOCKS: "0", ...env },
    input,
    stdio: ["pipe", "pipe", "ignore"],
    maxBuffer: 64 * 1024 * 1024,
  });
}

export function verdictOf(line) {
  const match = typeof line === "string" ? OVERALL.exec(line) : null;
  return match ? match[1] : null;
}

export function repository(dir) {
  const [top, common, index] = git(dir, [
    "rev-parse",
    "--path-format=absolute",
    "--show-toplevel",
    "--git-common-dir",
    "--git-path",
    "index",
  ])
    .split("\n")
    .map((line) => line.replace(/\r$/, ""));
  if (!top || !common || !index) throw new Error(`not a git work tree: ${dir}`);
  return { top, store: join(common, "toolchain-results"), index };
}

function gitAsync(dir, args, env) {
  const child = spawn("git", ["-C", dir, ...args], {
    env: { ...process.env, GIT_OPTIONAL_LOCKS: "0", ...env },
    stdio: ["ignore", "pipe", "ignore"],
  });
  const chunks = [];
  child.stdout.on("data", (chunk) => chunks.push(chunk));
  const output = new Promise((resolve, reject) => {
    child.on("error", reject);
    child.on("close", (code, signal) =>
      code === 0
        ? resolve(Buffer.concat(chunks).toString("utf8"))
        : reject(new Error(`git ${args[0]} exited with ${code ?? signal}`)),
    );
  });
  return { child, output };
}

const STATUS = ["status", "--porcelain=v1", "-z", "--untracked-files=all"];
const LIST = ["ls-files", "-z", "--modified", "--deleted", "--others", "--exclude-standard"];

function updateIndex(top, flags, paths, env) {
  if (paths.length === 0) return;
  git(
    top,
    ["update-index", ...flags, "-z", "--stdin"],
    env,
    paths.map((path) => `${path}\0`).join(""),
  );
}

function scratchIndex(repo, scratch) {
  const index = join(scratch, "index");
  try {
    copyFileSync(repo.index, index);
    const { atime, mtime } = statSync(repo.index);
    utimesSync(index, atime, mtime);
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
  return { GIT_INDEX_FILE: index };
}

export function treeHash(repo) {
  const scratch = mkdtempSync(join(tmpdir(), "toolchain-tree-"));
  try {
    const env = scratchIndex(repo, scratch);
    return writeTree(repo, env, git(repo.top, LIST, env));
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
}

export async function changedTree(repo) {
  const scratch = mkdtempSync(join(tmpdir(), "toolchain-tree-"));
  let listing;
  try {
    const env = scratchIndex(repo, scratch);
    listing = gitAsync(repo.top, LIST, env);
    listing.output.catch(() => {});
    if ((await gitAsync(repo.top, STATUS).output) === "") return null;
    return writeTree(repo, env, await listing.output);
  } finally {
    if (listing && listing.child.exitCode === null && listing.child.signalCode === null) {
      listing.child.kill();
      await listing.output.catch(() => {});
    }
    rmSync(scratch, { recursive: true, force: true });
  }
}

function writeTree(repo, env, listing) {
  const listed = listing.split("\0").filter((path) => path !== "" && !path.endsWith("/"));
  const nowDirs = listed.filter((path) => {
    try {
      return lstatSync(join(repo.top, path)).isDirectory();
    } catch {
      return false;
    }
  });
  const removed = new Set();
  if (nowDirs.length > 0) {
    const dirSet = new Set(nowDirs);
    for (const line of git(repo.top, ["ls-files", "-z", "--stage", "--", ...nowDirs], {
      ...env,
      GIT_LITERAL_PATHSPECS: "1",
    }).split("\0")) {
      const match = /^(\d+) \S+ \d+\t(.*)$/s.exec(line);
      if (match && match[1] !== "160000" && dirSet.has(match[2])) removed.add(match[2]);
    }
    updateIndex(repo.top, ["--force-remove"], [...removed], env);
  }
  updateIndex(
    repo.top,
    ["--add", "--remove", "--replace", "--info-only"],
    listed.filter((path) => !removed.has(path)),
    env,
  );
  return git(repo.top, ["write-tree", "--missing-ok"], env).trim();
}

function sanitize(line) {
  return String(line)
    .replace(/[\u0000-\u001f\u007f]+/g, " ")
    .trim()
    .slice(0, MAX_LINE);
}

function writeAtomically(dir, name, text) {
  mkdirSync(dir, { recursive: true });
  const part = join(dir, `.${name}.${process.pid}`);
  writeFileSync(part, text);
  renameSync(part, join(dir, name));
}

const RETAIN_MS = 30 * 24 * 60 * 60 * 1000;

function olderThanRetention(path, now) {
  return now - lstatSync(path).mtimeMs > RETAIN_MS;
}

function prune(repo) {
  const now = Date.now();
  let entries;
  try {
    entries = readdirSync(repo.store, { withFileTypes: true });
  } catch {
    return;
  }
  for (const entry of entries) {
    if (!entry.isDirectory()) continue;
    const dir = join(repo.store, entry.name);
    try {
      if (entry.name === "sessions") {
        for (const name of readdirSync(dir)) {
          const file = join(dir, name);
          if (olderThanRetention(file, now)) rmSync(file, { force: true });
        }
      } else if (
        olderThanRetention(dir, now) &&
        !results(repo, entry.name).some((r) => r.verdict === "FAIL")
      ) {
        rmSync(dir, { recursive: true, force: true });
      }
    } catch {}
  }
}

export class UsageError extends Error {}

export function record(repo, tree, skill, line) {
  if (!SKILLS.includes(skill)) throw new UsageError(`skill must be one of ${SKILLS.join(", ")}`);
  const clean = sanitize(line);
  if (verdictOf(clean) === null) throw new UsageError(`not an Overall line: ${clean}`);
  writeAtomically(join(repo.store, tree), skill, `${clean}\n`);
  prune(repo);
  return clean;
}

const SESSION_ID = /^[A-Za-z0-9._-]{1,128}$/;
export function lastSeen(repo, session) {
  if (!SESSION_ID.test(session ?? "")) return "";
  try {
    return readFileSync(join(repo.store, "sessions", session), "utf8").trim();
  } catch {
    return "";
  }
}

export function remember(repo, session, seen) {
  if (!SESSION_ID.test(session ?? "")) return;
  try {
    writeAtomically(join(repo.store, "sessions"), session, `${seen}\n`);
  } catch {}
}

export function results(repo, tree) {
  const found = [];
  for (const skill of SKILLS) {
    let text;
    try {
      text = readFileSync(join(repo.store, tree, skill), "utf8");
    } catch (error) {
      if (error.code !== "ENOENT" && error.code !== "ENOTDIR")
        found.push({ skill, line: "", verdict: null });
      continue;
    }
    const line = sanitize(text.split("\n")[0]);
    found.push({ skill, line, verdict: verdictOf(line) });
  }
  return found;
}
