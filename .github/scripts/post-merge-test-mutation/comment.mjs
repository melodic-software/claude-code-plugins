import { readFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { createGitHub } from "../lib/github-client.mjs";
import { ownComment as ownMarked, upsert as upsertMarked } from "../lib/upsert-comment.mjs";
import { MARKER } from "./report.mjs";

export const ownComment = ({ github, repository, pull }) => ownMarked({ github, repository, pull, marker: MARKER });
export const upsert = ({ github, repository, pull, body }) => upsertMarked({ github, repository, pull, marker: MARKER, body });

export async function main(env = process.env, { github } = {}) {
  if (!/^[1-9][0-9]*(,[1-9][0-9]*)*$/.test(env.PULL ?? "")) {
    console.log("::notice::no merged pull request to comment on");
    return 0;
  }
  if (!/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(env.REPOSITORY ?? "")) {
    console.log("::error::REPOSITORY is not owner/name");
    return 1;
  }
  const pulls = env.PULL.split(",");
  const payloads = [];
  for (const pull of pulls) {
    const commentPath = pulls.length === 1 ? env.COMMENT_PATH : `${env.COMMENT_PATH}.${pull}`;
    let body;
    try {
      body = readFileSync(commentPath, "utf8");
    } catch {
      console.log("::error::report.mjs left no comment body");
      return 1;
    }
    if (!body.startsWith(`${MARKER}\n`)) {
      console.log("::error::the comment body does not start with the lane's marker");
      return 1;
    }
    payloads.push({ pull, body });
  }
  const client = github ?? createGitHub({ token: env.GITHUB_TOKEN });
  let failed = false;
  for (const { pull, body } of payloads) {
    try {
      const done = await upsert({ github: client, repository: env.REPOSITORY, pull, body });
      console.log(`::notice::${done} the mutation report on #${pull}`);
    } catch (error) {
      console.log(`::error::could not post the mutation report on #${pull}: ${error?.message ?? error}`);
      failed = true;
    }
  }
  return failed ? 1 : 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = await main();
}
