import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

import type { FileStat, FsPort, GitPort, GitTreeEntry } from "./ports.ts";

const SKIPPED_DIRS = new Set([".git", "node_modules"]);

function toPosix(relPath: string): string {
  return relPath.split(path.sep).join("/");
}

function resolveInsideRoot(rootDir: string, relPath: string): string {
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

function compareCodePoints(a: string, b: string): number {
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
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

  const lstat = (relPath: string): FileStat | null => {
    const absPath = resolveInsideRoot(normalizedRoot, relPath);
    try {
      const stat = fs.lstatSync(absPath);
      return {
        isFile: stat.isFile(),
        isDirectory: stat.isDirectory(),
        isSymbolicLink: stat.isSymbolicLink(),
        mode: stat.mode,
      };
    } catch (error) {
      if (error instanceof Error && "code" in error && error.code === "ENOENT") {
        return null;
      }
      throw error;
    }
  };

  const listFiles = (relDir: string): readonly string[] => {
    const startAbs = resolveInsideRoot(normalizedRoot, relDir);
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
    const absDir = resolveInsideRoot(normalizedRoot, relDir);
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

  return {
    exists(relPath: string): boolean {
      const absPath = resolveInsideRoot(normalizedRoot, relPath);
      return fs.existsSync(absPath);
    },
    lstat,
    readFile(relPath: string): Uint8Array {
      const absPath = resolveInsideRoot(normalizedRoot, relPath);
      return new Uint8Array(fs.readFileSync(absPath));
    },
    readTextFile(relPath: string): string {
      const absPath = resolveInsideRoot(normalizedRoot, relPath);
      return fs.readFileSync(absPath, "utf8");
    },
    writeFile(relPath: string, content: Uint8Array, mode?: number): void {
      const absPath = resolveInsideRoot(normalizedRoot, relPath);
      fs.mkdirSync(path.dirname(absPath), { recursive: true });
      fs.writeFileSync(absPath, content);
      if (mode !== undefined) {
        fs.chmodSync(absPath, mode & 0o777);
      }
    },
    copyFile(srcRelPath: string, destRelPath: string, mode?: number): void {
      const srcAbs = resolveInsideRoot(normalizedRoot, srcRelPath);
      const destAbs = resolveInsideRoot(normalizedRoot, destRelPath);
      fs.mkdirSync(path.dirname(destAbs), { recursive: true });
      fs.copyFileSync(srcAbs, destAbs);
      const targetMode = mode ?? fs.lstatSync(srcAbs).mode;
      fs.chmodSync(destAbs, targetMode & 0o777);
    },
    mkdir(relPath: string): void {
      const absPath = resolveInsideRoot(normalizedRoot, relPath);
      fs.mkdirSync(absPath, { recursive: true });
    },
    removeDir(relPath: string): void {
      const absPath = resolveInsideRoot(normalizedRoot, relPath);
      fs.rmSync(absPath, { recursive: true, force: true });
    },
    listFiles,
    listDirs,
  };
}

export function createNodeGitPort(rootDir: string): GitPort {
  const normalizedRoot = path.resolve(rootDir);

  const runGit = (args: readonly string[]): Buffer | null => {
    try {
      return execFileSync("git", [...args], {
        cwd: normalizedRoot,
        maxBuffer: 64 * 1024 * 1024,
        stdio: ["ignore", "pipe", "pipe"],
      });
    } catch {
      return null;
    }
  };

  return {
    refExists(ref: string): boolean {
      const out = runGit(["rev-parse", "--verify", "--quiet", `${ref}^{commit}`]);
      return out !== null;
    },
    revParse(ref: string): string | null {
      const out = runGit(["rev-parse", "--verify", "--quiet", `${ref}^{commit}`]);
      if (out === null) {
        return null;
      }
      const trimmed = out.toString("utf8").trim();
      return trimmed.length > 0 ? trimmed : null;
    },
    listTreeAtRef(ref: string, subPath: string): readonly GitTreeEntry[] {
      const args = ["ls-tree", "-r", "-z", ref];
      if (subPath.length > 0) {
        args.push("--", subPath);
      }
      const out = runGit(args);
      if (out === null) {
        return [];
      }
      const entries: GitTreeEntry[] = [];
      for (const record of out.toString("utf8").split("\0")) {
        if (record.length === 0) {
          continue;
        }
        const tabIndex = record.indexOf("\t");
        if (tabIndex === -1) {
          continue;
        }
        const meta = record.slice(0, tabIndex).split(" ");
        const relPath = record.slice(tabIndex + 1);
        const mode = meta[0] ?? "";
        const oid = meta[2] ?? "";
        entries.push({ relPath, mode, oid });
      }
      return entries;
    },
    readBlobAtRef(ref: string, relPath: string): Uint8Array | null {
      const out = runGit(["cat-file", "-p", `${ref}:${relPath}`]);
      return out === null ? null : new Uint8Array(out);
    },
  };
}
