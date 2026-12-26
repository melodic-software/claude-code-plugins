import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

import type { FileStat, FsPort, GitPort, GitTreeEntry } from "./ports.ts";

const SKIPPED_DIRS = new Set([
  ".git",
  "node_modules",
  "__pycache__",
  ".venv",
  "venv",
  ".pytest_cache",
]);

function toPosix(relPath: string): string {
  return relPath.split(path.sep).join("/");
}

function compareCodePoints(a: string, b: string): number {
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
}

function resolveLexicalInsideRoot(rootDir: string, relPath: string): string {
  const normalizedRoot = path.resolve(rootDir);
  if (relPath === "" || relPath === ".") {
    return normalizedRoot;
  }
  if (relPath.startsWith("/") || /^[A-Za-z]:/u.test(relPath) || relPath.includes("\\")) {
    throw new Error(`Path must be relative POSIX inside root: ${relPath}`);
  }
  const resolved = path.resolve(normalizedRoot, relPath);
  const relative = path.relative(normalizedRoot, resolved);
  if (relative.startsWith("..") || path.isAbsolute(relative)) {
    throw new Error(`Path escapes repository root: ${relPath}`);
  }
  return resolved;
}

function isRealPathInside(realRoot: string, realCandidate: string): boolean {
  const rel = path.relative(realRoot, realCandidate);
  return rel === "" || (!rel.startsWith("..") && !path.isAbsolute(rel));
}

function assertNoSymlinkAncestors(rootDir: string, absPath: string, relLabel: string): void {
  const normalizedRoot = path.resolve(rootDir);
  const realRoot = fs.existsSync(normalizedRoot) ? fs.realpathSync(normalizedRoot) : normalizedRoot;
  const relFromRoot = path.relative(normalizedRoot, absPath);
  if (relFromRoot === "") {
    return;
  }
  const segments = relFromRoot.split(path.sep).filter(Boolean);
  let current = normalizedRoot;
  for (const segment of segments) {
    current = path.join(current, segment);
    let stat: fs.Stats;
    try {
      stat = fs.lstatSync(current);
    } catch (error) {
      if (error instanceof Error && "code" in error && error.code === "ENOENT") {
        return;
      }
      throw error;
    }
    if (stat.isSymbolicLink()) {
      throw new Error(`Refusing path with symbolic link segment: ${relLabel}`);
    }
    if (!isRealPathInside(realRoot, fs.realpathSync(current))) {
      throw new Error(`Path resolves outside repository root: ${relLabel}`);
    }
  }
}

function resolveConfinedPath(rootDir: string, relPath: string): string {
  const absPath = resolveLexicalInsideRoot(rootDir, relPath);
  assertNoSymlinkAncestors(rootDir, absPath, relPath);
  return absPath;
}

function resolveConfinedRemovalTarget(rootDir: string, relPath: string): string {
  const absPath = resolveLexicalInsideRoot(rootDir, relPath);
  assertNoSymlinkAncestors(rootDir, path.dirname(absPath), relPath);
  return absPath;
}

function walkDirEntries(currentAbs: string, currentRel: string, collected: string[]): void {
  const entries = fs.readdirSync(currentAbs, { withFileTypes: true });
  for (const entry of entries) {
    if (SKIPPED_DIRS.has(entry.name)) {
      continue;
    }
    const nextAbs = path.join(currentAbs, entry.name);
    const nextRel = currentRel ? `${currentRel}/${entry.name}` : entry.name;
    const stat = fs.lstatSync(nextAbs);
    if (stat.isDirectory()) {
      walkDirEntries(nextAbs, nextRel, collected);
    } else {
      collected.push(toPosix(nextRel));
    }
  }
}

export function createNodeFsPort(rootDir: string): FsPort {
  const normalizedRoot = path.resolve(rootDir);
  let atomicTmpSeq = 0;

  const writeAtomically = (
    destAbs: string,
    writeTmp: (tmpAbs: string) => void,
    mode?: number,
  ): void => {
    const dir = path.dirname(destAbs);
    fs.mkdirSync(dir, { recursive: true });
    const tmpAbs = path.join(
      dir,
      `.${path.basename(destAbs)}.tmp.${process.pid}.${atomicTmpSeq++}`,
    );
    try {
      writeTmp(tmpAbs);
      if (mode !== undefined) {
        fs.chmodSync(tmpAbs, mode & 0o777);
      }
      fs.renameSync(tmpAbs, destAbs);
    } catch (error) {
      fs.rmSync(tmpAbs, { force: true });
      throw error;
    }
  };

  const lstat = (relPath: string): FileStat | null => {
    const absPath = resolveLexicalInsideRoot(normalizedRoot, relPath);
    try {
      const stat = fs.lstatSync(absPath);
      return {
        isFile: stat.isFile(),
        isDirectory: stat.isDirectory(),
        isSymbolicLink: stat.isSymbolicLink(),
        mode: stat.mode,
      };
    } catch (error) {
      if (
        error instanceof Error &&
        "code" in error &&
        (error.code === "ENOENT" || error.code === "ENOTDIR")
      ) {
        return null;
      }
      throw error;
    }
  };

  const listFiles = (relDir: string): readonly string[] => {
    const startAbs = resolveConfinedPath(normalizedRoot, relDir);
    if (!fs.existsSync(startAbs)) {
      return [];
    }
    const collected: string[] = [];
    const baseRel = relDir === "" || relDir === "." ? "" : toPosix(relDir.replace(/\/+$/u, ""));
    walkDirEntries(startAbs, baseRel, collected);
    collected.sort(compareCodePoints);
    return collected;
  };

  const listDirs = (relDir: string): readonly string[] => {
    const absDir = resolveConfinedPath(normalizedRoot, relDir);
    if (!fs.existsSync(absDir)) {
      return [];
    }
    const dirs: string[] = [];
    for (const entry of fs.readdirSync(absDir, { withFileTypes: true })) {
      if (entry.isDirectory()) {
        dirs.push(entry.name);
      }
    }
    dirs.sort(compareCodePoints);
    return dirs;
  };

  const listEntries = (relDir: string): readonly string[] => {
    const absDir = resolveConfinedPath(normalizedRoot, relDir);
    if (!fs.existsSync(absDir)) {
      return [];
    }
    const names = fs.readdirSync(absDir);
    names.sort(compareCodePoints);
    return names;
  };

  return {
    exists(relPath: string): boolean {
      const absPath = resolveLexicalInsideRoot(normalizedRoot, relPath);
      return fs.existsSync(absPath);
    },
    lstat,
    readFile(relPath: string): Uint8Array {
      const absPath = resolveConfinedPath(normalizedRoot, relPath);
      return new Uint8Array(fs.readFileSync(absPath));
    },
    readTextFile(relPath: string): string {
      const absPath = resolveConfinedPath(normalizedRoot, relPath);
      return fs.readFileSync(absPath, "utf8");
    },
    writeFile(relPath: string, content: Uint8Array, mode?: number): void {
      const absPath = resolveConfinedPath(normalizedRoot, relPath);
      writeAtomically(absPath, (tmpAbs) => fs.writeFileSync(tmpAbs, content), mode);
    },
    copyFile(srcRelPath: string, destRelPath: string, mode?: number): void {
      const srcAbs = resolveConfinedPath(normalizedRoot, srcRelPath);
      const destAbs = resolveConfinedPath(normalizedRoot, destRelPath);
      const targetMode = mode ?? fs.lstatSync(srcAbs).mode;
      writeAtomically(destAbs, (tmpAbs) => fs.copyFileSync(srcAbs, tmpAbs), targetMode);
    },
    mkdir(relPath: string): void {
      const absPath = resolveConfinedPath(normalizedRoot, relPath);
      fs.mkdirSync(absPath, { recursive: true });
    },
    removeDir(relPath: string): void {
      const absPath = resolveConfinedRemovalTarget(normalizedRoot, relPath);
      fs.rmSync(absPath, { recursive: true, force: true });
    },
    listFiles,
    listDirs,
    listEntries,
  };
}

interface GitExecResult {
  readonly status: number;
  readonly stdout: Buffer;
  readonly stderr: string;
}

function execGit(rootDir: string, args: readonly string[], input?: string): GitExecResult {
  const result = spawnSync("git", [...args], {
    cwd: rootDir,
    input,
    maxBuffer: 256 * 1024 * 1024,
    stdio: [input === undefined ? "ignore" : "pipe", "pipe", "pipe"],
  });
  if (result.error) {
    throw new Error(`git ${args[0] ?? ""} failed to spawn: ${result.error.message}`);
  }
  return {
    status: result.status ?? 1,
    stdout: result.stdout ?? Buffer.alloc(0),
    stderr: (result.stderr ?? Buffer.alloc(0)).toString("utf8").trim(),
  };
}

function parseCatFileBatchOutput(buf: Buffer, target: Map<string, Uint8Array>): void {
  let offset = 0;
  while (offset < buf.length) {
    const nl = buf.indexOf(0x0a, offset);
    if (nl === -1) {
      break;
    }
    const header = buf.subarray(offset, nl).toString("utf8");
    offset = nl + 1;
    if (header.endsWith(" missing")) {
      continue;
    }
    const parts = header.split(" ");
    const oid = parts[0] ?? "";
    const size = Number.parseInt(parts[2] ?? "", 10);
    if (!oid || Number.isNaN(size) || size < 0 || offset + size > buf.length) {
      throw new Error(`Unexpected git cat-file --batch header: "${header}"`);
    }
    target.set(oid, new Uint8Array(buf.subarray(offset, offset + size)));
    offset += size + 1;
  }
}

function parseLsTreeOutput(raw: Buffer): readonly GitTreeEntry[] {
  const entries: GitTreeEntry[] = [];
  for (const record of raw.toString("utf8").split("\0")) {
    if (record.length === 0) {
      continue;
    }
    const tabIndex = record.indexOf("\t");
    if (tabIndex === -1) {
      continue;
    }
    const meta = record.slice(0, tabIndex).split(" ");
    entries.push({
      relPath: record.slice(tabIndex + 1),
      mode: meta[0] ?? "",
      oid: meta[2] ?? "",
    });
  }
  return entries;
}

export function createNodeGitPort(rootDir: string): GitPort {
  const normalizedRoot = path.resolve(rootDir);

  return {
    isGitRepo(): boolean {
      const res = execGit(normalizedRoot, ["rev-parse", "--is-inside-work-tree"]);
      return res.status === 0 && res.stdout.toString("utf8").trim() === "true";
    },
    refExists(ref: string): boolean {
      const res = execGit(normalizedRoot, ["rev-parse", "--verify", "--quiet", `${ref}^{commit}`]);
      return res.status === 0;
    },
    revParse(ref: string): string | null {
      const res = execGit(normalizedRoot, ["rev-parse", "--verify", "--quiet", `${ref}^{commit}`]);
      if (res.status !== 0) {
        return null;
      }
      const trimmed = res.stdout.toString("utf8").trim();
      return trimmed.length > 0 ? trimmed : null;
    },
    listTrackedFiles(relDir: string): readonly string[] {
      const args = ["ls-files", "-z"];
      if (relDir.length > 0 && relDir !== ".") {
        args.push("--", relDir);
      }
      const res = execGit(normalizedRoot, args);
      if (res.status !== 0) {
        throw new Error(`git ls-files failed for "${relDir}": ${res.stderr}`);
      }
      const files = res.stdout
        .toString("utf8")
        .split("\0")
        .filter((entry) => entry.length > 0);
      files.sort(compareCodePoints);
      return files;
    },
    listTreeAtRef(ref: string, subPath: string): readonly GitTreeEntry[] {
      const args = ["ls-tree", "-r", "-z", ref];
      if (subPath.length > 0) {
        args.push("--", subPath);
      }
      const res = execGit(normalizedRoot, args);
      if (res.status !== 0) {
        throw new Error(`git ls-tree failed for ref "${ref}": ${res.stderr}`);
      }
      return parseLsTreeOutput(res.stdout);
    },
    readBlobAtRef(ref: string, relPath: string): Uint8Array | null {
      const check = execGit(normalizedRoot, ["cat-file", "-e", `${ref}:${relPath}`]);
      if (check.status !== 0) {
        return null;
      }
      const res = execGit(normalizedRoot, ["cat-file", "-p", `${ref}:${relPath}`]);
      if (res.status !== 0) {
        throw new Error(`git cat-file failed for "${ref}:${relPath}": ${res.stderr}`);
      }
      return new Uint8Array(res.stdout);
    },
    readBlobsByOid(oids: readonly string[]): ReadonlyMap<string, Uint8Array> {
      const unique = [...new Set(oids.filter((oid) => oid.length > 0))];
      const blobs = new Map<string, Uint8Array>();
      const chunkSize = 2000;
      for (let i = 0; i < unique.length; i += chunkSize) {
        const chunk = unique.slice(i, i + chunkSize);
        const res = execGit(normalizedRoot, ["cat-file", "--batch"], `${chunk.join("\n")}\n`);
        if (res.status !== 0) {
          throw new Error(`git cat-file --batch failed: ${res.stderr}`);
        }
        parseCatFileBatchOutput(res.stdout, blobs);
      }
      return blobs;
    },
  };
}
