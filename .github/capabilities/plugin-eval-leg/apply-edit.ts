import { spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

export interface ApplyEditEnv {
  readonly PATCH?: string | undefined;
  readonly WANT?: string | undefined;
  readonly BASE_DIR?: string | undefined;
}

export interface ApplyEditResult {
  readonly ok: boolean;
  readonly message?: string;
}

const SHA256_HEX_RE = /^[0-9a-f]{64}$/u;

export function applyVerifiedEdit(
  env: ApplyEditEnv,
  runGit: (args: readonly string[]) => number = (args) =>
    spawnSync("git", args, { stdio: "inherit" }).status ?? 1,
): ApplyEditResult {
  const patchPath = env.PATCH ?? "";
  let stat: fs.Stats;
  try {
    stat = fs.lstatSync(patchPath);
  } catch {
    return { ok: false, message: "::error::the edit artifact holds no edit.patch" };
  }
  if (stat.isSymbolicLink() || !stat.isFile()) {
    return { ok: false, message: "::error::the edit artifact holds no edit.patch" };
  }

  const want = env.WANT ?? "";
  const actual = crypto
    .createHash("sha256")
    .update(fs.readFileSync(patchPath))
    .digest("hex");
  if (!SHA256_HEX_RE.test(want) || actual !== want) {
    return {
      ok: false,
      message:
        "::error::edit.patch does not match the SHA-256 the scan job recorded",
    };
  }

  const baseDir = env.BASE_DIR || ".base";
  const checkStatus = runGit(["-C", baseDir, "apply", "--check", patchPath]);
  if (checkStatus !== 0) {
    return { ok: false };
  }
  const applyStatus = runGit(["-C", baseDir, "apply", patchPath]);
  if (applyStatus !== 0) {
    return { ok: false };
  }
  return { ok: true };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = applyVerifiedEdit(process.env);
  if (!result.ok) {
    if (result.message) {
      process.stdout.write(`${result.message}\n`);
    }
    process.exitCode = 1;
  }
}
