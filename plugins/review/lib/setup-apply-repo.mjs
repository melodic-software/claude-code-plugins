// GENERATED from lib/setup-apply-repo.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { spawnSync } from "node:child_process";
import {
  closeSync,
  constants,
  lstatSync,
  mkdirSync,
  openSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
  writeSync,
} from "node:fs";
import { homedir } from "node:os";
import { dirname, join, sep } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));

export class Refusal extends Error {
  constructor(message, code = 1) {
    super(message);
    this.code = code;
  }
}
export const why = (e) => e?.code ?? e?.message ?? String(e);
export const printable = (s) =>
  [...String(s)]
    .map((c) => {
      const n = c.codePointAt(0);
      return (n < 0x20 && c !== "\n") || (n >= 0x7f && n <= 0x9f)
        ? `\\x${n.toString(16).padStart(2, "0")}`
        : c;
    })
    .join("");
export const refuse = (message, code = 1) => {
  throw new Refusal(message, code);
};

export function lstatOrNull(p, what = p) {
  try {
    return lstatSync(p);
  } catch (e) {
    if (e.code === "ENOENT") return null;
    refuse(`${what}: ${why(e)}; nothing written`);
  }
}
export function real(p, what = p) {
  try {
    return realpathSync(p);
  } catch (e) {
    refuse(`${what}: could not resolve it (${why(e)}); nothing written`);
  }
}

const dirPrefixes = (relPath) => {
  const segments = relPath.split("/").slice(0, -1);
  return segments.map((_, i) => segments.slice(0, i + 1).join("/"));
};

function checkRepoRoot(root) {
  const realRoot = real(root, "root");
  const userHome = process.env.HOME || homedir();
  if (userHome) {
    let realHome = userHome;
    try {
      realHome = realpathSync(userHome);
    } catch {}
    if (
      realHome === realRoot ||
      realHome.startsWith(realRoot.endsWith(sep) ? realRoot : realRoot + sep)
    ) {
      refuse(`the root ${root} is $HOME or an ancestor of it, not a repository; nothing written`);
    }
  }
  return realRoot;
}

function checkParentDirs(root, realRoot, relPath) {
  for (const part of dirPrefixes(relPath)) {
    const st = lstatOrNull(join(root, part), part);
    if (!st) return false;
    if (st.isSymbolicLink()) refuse(`${part} is a symlink; refusing to write through it`);
    if (!st.isDirectory()) refuse(`${part} exists and is not a directory; nothing written`);
    if (real(join(root, part), part) !== join(realRoot, part))
      refuse(`${part} resolves outside the repository; nothing written`);
  }
  return true;
}

function checkTargetFile(root, relPath) {
  const realRoot = checkRepoRoot(root);
  if (!checkParentDirs(root, realRoot, relPath)) return false;
  const st = lstatOrNull(join(root, relPath), relPath);
  if (!st) return false;
  if (st.isSymbolicLink()) refuse(`${relPath} is a symlink; refusing to write through it`);
  if (st.isDirectory()) refuse(`${relPath} is a directory where a file belongs; nothing written`);
  if (!st.isFile()) refuse(`${relPath} exists and is not a regular file; nothing written`);
  if (st.nlink > 1) refuse(`${relPath} has ${st.nlink} hard links; refusing to write through it`);
  return true;
}

export function isPlainFile(root, relPath) {
  for (const part of dirPrefixes(relPath)) {
    const st = lstatOrNull(join(root, part), part);
    if (!st?.isDirectory() || st.isSymbolicLink()) return false;
  }
  const st = lstatOrNull(join(root, relPath), relPath);
  if (!st) return false;
  return st.isFile() && st.nlink === 1;
}

export function readRepoFile(root, relPath) {
  if (!checkTargetFile(root, relPath)) return null;
  try {
    return readFileSync(join(root, relPath), "utf8");
  } catch (e) {
    refuse(`${relPath}: could not read it (${why(e)}); nothing written`);
  }
}

function ensureParentDirs(root, relPath) {
  for (const part of dirPrefixes(relPath)) {
    checkTargetFile(root, relPath);
    if (lstatOrNull(join(root, part), part)) continue;
    try {
      mkdirSync(join(root, part));
    } catch (e) {
      refuse(`${part}: could not create it (${why(e)}); nothing written`);
    }
  }
}

function openExclusiveTemp(tmp, tmpRel, mode) {
  const flags =
    constants.O_WRONLY | constants.O_CREAT | constants.O_EXCL | (constants.O_NOFOLLOW ?? 0);
  try {
    return openSync(tmp, flags, mode);
  } catch (e) {
    if (e.code === "EEXIST" || e.code === "ELOOP") {
      refuse(
        `${tmpRel} already exists (another run, or one that stopped early); remove it and run again; nothing written`,
      );
    }
    refuse(`${tmpRel}: could not create it (${why(e)}); nothing written`);
  }
}

export function writeRepoFile(config, root, relPath, text, expected) {
  ensureParentDirs(root, relPath);
  if (readRepoFile(root, relPath) !== expected)
    refuse(`${relPath} changed while this ran; nothing written, run again`);
  const slash = relPath.lastIndexOf("/") + 1;
  const tmpRel = `${relPath.slice(0, slash)}.${relPath.slice(slash)}.${config.fixedTemp ? "" : `${process.pid}.`}tmp`;
  const tmp = join(root, tmpRel);
  const target = join(root, relPath);
  const mode = expected === null ? 0o644 : lstatSync(target).mode & 0o777;
  let fd = openExclusiveTemp(tmp, tmpRel, mode);
  try {
    writeSync(fd, text);
    const open = fd;
    fd = -1;
    closeSync(open);
    checkTargetFile(root, relPath);
    renameSync(tmp, target);
  } catch (e) {
    try {
      if (fd >= 0) closeSync(fd);
    } catch {}
    try {
      rmSync(tmp, { force: true });
    } catch {}
    if (e instanceof Refusal) throw e;
    refuse(`${relPath}: could not write it (${why(e)}); nothing written`);
  }
}

export const gitIn = (root, ...a) =>
  spawnSync("git", ["-C", root, ...a], { cwd: HERE, encoding: "utf8" });

export function resolveGitRef(root, ref) {
  checkRepoRoot(root);
  let commitish = ref;
  if (ref.startsWith("origin/")) {
    const shown = gitIn(
      root,
      "show-ref",
      "--verify",
      "--hash",
      "--end-of-options",
      `refs/remotes/${ref}`,
    );
    commitish = shown.status === 0 ? shown.stdout.trim() : "";
    if (!/^[0-9a-f]{40}$/.test(commitish))
      refuse(`--ref ${ref}: refs/remotes/${ref} does not exist`, 2);
  }
  const rev = gitIn(
    root,
    "rev-parse",
    "--verify",
    "--quiet",
    "--end-of-options",
    `${commitish}^{commit}`,
  );
  const sha = rev.status === 0 ? rev.stdout.trim() : "";
  if (!/^[0-9a-f]{40}$/.test(sha)) refuse(`--ref ${ref} does not resolve to a commit`, 2);
  return sha;
}

export function readFileAtRef(root, rel, ref, sha) {
  const tree = gitIn(root, "ls-tree", "-z", "--full-tree", sha, "--", rel);
  if (tree.status !== 0) refuse(`${rel} at ${ref} (${sha}): could not list it`);
  const entry = tree.stdout.split("\0").find(Boolean);
  if (!entry) return { text: null };
  const [mode, type, oid] = entry.split("\t")[0].split(" ");
  if (type !== "blob" || !/^1006[0-7]{2}$/.test(mode)) return { mode };
  const blob = gitIn(root, "cat-file", "blob", oid);
  if (blob.status !== 0) refuse(`${rel} at ${ref} (${sha}): could not read it`);
  return { text: blob.stdout };
}
