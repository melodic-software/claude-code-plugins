import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import process from "node:process";

import type {
  CommitDistTreeOptions,
  GitPublishPort,
  PushFastForwardOptions,
} from "./dist-publisher.ts";
import { validateNonForcePushArgs } from "./dist-publisher.ts";

const SHA_40_HEX_RE = /^[0-9a-f]{40}$/u;
const SAFE_REPO_RE = /^[A-Za-z0-9._-]+\/[A-Za-z0-9._-]+$/u;

export interface DistGitAdapterOptions {
  readonly repoRoot: string;
  readonly token?: string | undefined;
  readonly repository?: string | undefined;
  readonly remoteUrl?: string | undefined;
  readonly env?: Readonly<Record<string, string | undefined>>;
}

interface GitRunResult {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
}

export const buildTransientAuthEnv = (
  baseEnv: Readonly<Record<string, string | undefined>>,
  token?: string,
): Record<string, string | undefined> => {
  const env: Record<string, string | undefined> = { ...baseEnv };
  env.GIT_TERMINAL_PROMPT = "0";
  if (token && token.trim().length > 0) {
    const encoded = Buffer.from(`x-access-token:${token}`, "utf8").toString("base64");
    env.GIT_CONFIG_COUNT = "1";
    env.GIT_CONFIG_KEY_0 = "http.https://github.com/.extraheader";
    env.GIT_CONFIG_VALUE_0 = `AUTHORIZATION: basic ${encoded}`;
  }
  return env;
};

export const redactSecret = (text: string, token?: string): string => {
  if (!token || token.length === 0) {
    return text;
  }
  const encoded = Buffer.from(`x-access-token:${token}`, "utf8").toString("base64");
  return text.split(token).join("[REDACTED]").split(encoded).join("[REDACTED]");
};

const lstatOrNull = (targetPath: string): fs.Stats | null => {
  try {
    return fs.lstatSync(targetPath);
  } catch (error) {
    if (error instanceof Error && "code" in error && error.code === "ENOENT") {
      return null;
    }
    throw error;
  }
};

const resolveConfinedPath = (repoRoot: string, relPath: string): string => {
  const normalizedRoot = path.resolve(repoRoot);
  if (relPath.startsWith("/") || /^[A-Za-z]:/u.test(relPath) || relPath.includes("\\")) {
    throw new Error(`Path must be relative POSIX inside repoRoot: ${relPath}`);
  }
  const absPath = path.resolve(normalizedRoot, relPath);
  const rel = path.relative(normalizedRoot, absPath);
  if (rel.startsWith("..") || path.isAbsolute(rel)) {
    throw new Error(`Path escapes repoRoot: ${relPath}`);
  }
  const realRoot = fs.existsSync(normalizedRoot) ? fs.realpathSync(normalizedRoot) : normalizedRoot;
  let current = normalizedRoot;
  for (const segment of rel.split(path.sep).filter(Boolean)) {
    current = path.join(current, segment);
    const stat = lstatOrNull(current);
    if (stat === null) {
      break;
    }
    if (stat.isSymbolicLink()) {
      throw new Error(`Refusing symlink segment in path: ${relPath}`);
    }
    const realRel = path.relative(realRoot, fs.realpathSync(current));
    if (realRel.startsWith("..") || path.isAbsolute(realRel)) {
      throw new Error(`Path resolves outside repoRoot: ${relPath}`);
    }
  }
  return absPath;
};

const runGit = (
  cwd: string,
  args: readonly string[],
  env: Readonly<Record<string, string | undefined>>,
  token?: string,
): GitRunResult => {
  const result = spawnSync("git", [...args], {
    cwd,
    env,
    maxBuffer: 64 * 1024 * 1024,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.error) {
    throw new Error(
      redactSecret(`git ${args[0] ?? ""} failed to spawn: ${result.error.message}`, token),
    );
  }
  return {
    status: result.status ?? 1,
    stdout: result.stdout ?? "",
    stderr: redactSecret((result.stderr ?? "").trim(), token),
  };
};

const resolveRemoteTarget = (remote: string, options: DistGitAdapterOptions): string => {
  if (options.remoteUrl && options.remoteUrl.trim().length > 0) {
    return options.remoteUrl;
  }
  if (options.repository && SAFE_REPO_RE.test(options.repository)) {
    return `https://github.com/${options.repository}.git`;
  }
  return remote;
};

const ensureParentCommitPresent = (
  repoRoot: string,
  remoteTarget: string,
  parentSha: string,
  env: Readonly<Record<string, string | undefined>>,
  token?: string,
): void => {
  const verify = runGit(repoRoot, ["cat-file", "-e", `${parentSha}^{commit}`], env, token);
  if (verify.status === 0) {
    return;
  }
  const fetched = runGit(
    repoRoot,
    ["fetch", "--no-tags", "--depth=1", remoteTarget, parentSha],
    env,
    token,
  );
  if (fetched.status !== 0) {
    throw new Error(`Failed to fetch prior dist commit ${parentSha}: ${fetched.stderr}`);
  }
};

const writeDistTreeOid = (
  repoRoot: string,
  absSourceDir: string,
  env: Readonly<Record<string, string | undefined>>,
  token?: string,
): string => {
  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), "dist-index-"));
  const indexPath = path.join(tempDir, "index");
  const indexEnv = { ...env, GIT_INDEX_FILE: indexPath };
  try {
    const added = runGit(repoRoot, [`--work-tree=${absSourceDir}`, "add", "-A"], indexEnv, token);
    if (added.status !== 0) {
      throw new Error(`Failed to stage assembled tree from ${absSourceDir}: ${added.stderr}`);
    }
    const written = runGit(repoRoot, ["write-tree"], indexEnv, token);
    if (written.status !== 0) {
      throw new Error(`Failed to write assembled git tree: ${written.stderr}`);
    }
    const treeOid = written.stdout.trim();
    if (!SHA_40_HEX_RE.test(treeOid)) {
      throw new Error(`git write-tree returned invalid OID: "${treeOid}"`);
    }
    return treeOid;
  } finally {
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
};

interface DistAncestryCheck {
  readonly repoRoot: string;
  readonly remoteTarget: string;
  readonly commitSha: string;
  readonly distTipSha: string;
  readonly env: Readonly<Record<string, string | undefined>>;
  readonly token?: string | undefined;
}

const verifyDistAncestry = (check: DistAncestryCheck): void => {
  if (check.commitSha === check.distTipSha) {
    return;
  }
  const initialCheck = runGit(
    check.repoRoot,
    ["merge-base", "--is-ancestor", check.commitSha, check.distTipSha],
    check.env,
    check.token,
  );
  if (initialCheck.status === 0) {
    return;
  }
  const fetchedHistory = runGit(
    check.repoRoot,
    ["fetch", "--no-tags", check.remoteTarget, "refs/heads/dist"],
    check.env,
    check.token,
  );
  if (fetchedHistory.status !== 0) {
    throw new Error(
      `Failed to fetch dist history for ancestry verification: ${fetchedHistory.stderr}`,
    );
  }
  const verified = runGit(
    check.repoRoot,
    ["merge-base", "--is-ancestor", check.commitSha, check.distTipSha],
    check.env,
    check.token,
  );
  if (verified.status !== 0) {
    throw new Error(
      `Refusing unverified pinned SHA ${check.commitSha}: commit is not an ancestor of dist tip ${check.distTipSha}`,
    );
  }
};

export const fetchDistCommit = (
  options: DistGitAdapterOptions,
  remote: string,
  commitSha: string,
  distTipSha?: string,
): void => {
  if (!SHA_40_HEX_RE.test(commitSha)) {
    throw new Error(`Invalid commit SHA for dist fetch: "${commitSha}"`);
  }
  if (distTipSha !== undefined && !SHA_40_HEX_RE.test(distTipSha)) {
    throw new Error(`Invalid dist tip SHA for ancestry check: "${distTipSha}"`);
  }
  const repoRoot = path.resolve(options.repoRoot);
  const authEnv = buildTransientAuthEnv(options.env ?? process.env, options.token);
  const target = resolveRemoteTarget(remote, options);
  ensureParentCommitPresent(repoRoot, target, commitSha, authEnv, options.token);
  if (distTipSha !== undefined) {
    ensureParentCommitPresent(repoRoot, target, distTipSha, authEnv, options.token);
    verifyDistAncestry({
      repoRoot,
      remoteTarget: target,
      commitSha,
      distTipSha,
      env: authEnv,
      token: options.token,
    });
  }
};

export const createDistGitPublishPort = (options: DistGitAdapterOptions): GitPublishPort => {
  const repoRoot = path.resolve(options.repoRoot);
  const baseEnv = options.env ?? process.env;
  const authEnv = buildTransientAuthEnv(baseEnv, options.token);

  return {
    readTextFile(relPath: string): string {
      return fs.readFileSync(resolveConfinedPath(repoRoot, relPath), "utf8");
    },
    writeTextFile(relPath: string, content: string): void {
      const absPath = resolveConfinedPath(repoRoot, relPath);
      fs.mkdirSync(path.dirname(absPath), { recursive: true });
      fs.writeFileSync(absPath, content, "utf8");
    },
    fileExists(relPath: string): boolean {
      return fs.existsSync(resolveConfinedPath(repoRoot, relPath));
    },
    getRemoteRefSha(remote: string, branch: string): string | null {
      const target = resolveRemoteTarget(remote, options);
      const refName = `refs/heads/${branch}`;
      const res = runGit(
        repoRoot,
        ["ls-remote", "--heads", target, refName],
        authEnv,
        options.token,
      );
      if (res.status !== 0) {
        throw new Error(`git ls-remote failed for ${branch}: ${res.stderr}`);
      }
      const line = res.stdout
        .split(/\r?\n/u)
        .map((entry) => entry.trim())
        .find((entry) => entry.endsWith(`\t${refName}`));
      if (line === undefined) {
        return null;
      }
      const sha = line.split("\t")[0] ?? "";
      if (!SHA_40_HEX_RE.test(sha)) {
        throw new Error(`git ls-remote returned malformed SHA "${sha}" for ${refName}`);
      }
      return sha;
    },
    commitDistTree(commitOptions: CommitDistTreeOptions): string {
      const absSourceDir = resolveConfinedPath(repoRoot, commitOptions.sourceDir);
      if (!fs.existsSync(absSourceDir) || !fs.lstatSync(absSourceDir).isDirectory()) {
        throw new Error(`Assembled dist directory does not exist: ${commitOptions.sourceDir}`);
      }
      if (commitOptions.parentSha !== null) {
        const target = resolveRemoteTarget("origin", options);
        ensureParentCommitPresent(
          repoRoot,
          target,
          commitOptions.parentSha,
          authEnv,
          options.token,
        );
      }
      const treeOid = writeDistTreeOid(repoRoot, absSourceDir, authEnv, options.token);
      const commitArgs = ["commit-tree", treeOid];
      if (commitOptions.parentSha !== null) {
        commitArgs.push("-p", commitOptions.parentSha);
      }
      commitArgs.push("-m", commitOptions.message);
      const commitEnv = {
        ...authEnv,
        GIT_AUTHOR_NAME: commitOptions.authorName,
        GIT_AUTHOR_EMAIL: commitOptions.authorEmail,
        GIT_COMMITTER_NAME: commitOptions.authorName,
        GIT_COMMITTER_EMAIL: commitOptions.authorEmail,
      };
      const committed = runGit(repoRoot, commitArgs, commitEnv, options.token);
      if (committed.status !== 0) {
        throw new Error(`git commit-tree failed: ${committed.stderr}`);
      }
      const commitSha = committed.stdout.trim();
      if (!SHA_40_HEX_RE.test(commitSha)) {
        throw new Error(`git commit-tree returned invalid SHA: "${commitSha}"`);
      }
      return commitSha;
    },
    pushFastForward(pushOptions: PushFastForwardOptions): void {
      validateNonForcePushArgs(pushOptions.pushArgs);
      if (pushOptions.branch !== "dist") {
        throw new Error(`Refusing push to non-dist branch "${pushOptions.branch}"`);
      }
      const expectedRefspec = `${pushOptions.commitSha}:refs/heads/dist`;
      if (
        pushOptions.pushArgs[1] !== pushOptions.remote ||
        pushOptions.pushArgs[2] !== expectedRefspec
      ) {
        throw new Error("Push arguments do not match expected append-only dist refspec");
      }
      const target = resolveRemoteTarget(pushOptions.remote, options);
      const pushed = runGit(repoRoot, ["push", target, expectedRefspec], authEnv, options.token);
      if (pushed.status !== 0) {
        throw new Error(`Append-only git push to dist failed: ${pushed.stderr}`);
      }
    },
  };
};
