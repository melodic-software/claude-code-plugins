import { createHash } from "node:crypto";

import { pipelineFile } from "./pipeline-libraries.mjs";

const { loadTrustedList, readRawTrustedActors, STANDARDS_LIST_PATH, trustedListPath } =
  await import(pipelineFile(".github/scripts/trusted-actors/trusted-actors-core.mjs"));

export const STANDARDS_REPOSITORY = "melodic-software/standards";
export { loadTrustedList, readRawTrustedActors, STANDARDS_LIST_PATH, trustedListPath };

export const listBlob = (bytes) =>
  createHash("sha1").update(`blob ${bytes.length}\0`).update(bytes).digest("hex");

export async function listChangedAt(github, sha) {
  if (!/^[0-9a-f]{40}$/.test(sha ?? "")) {
    throw new Error("the standards commit is not a full SHA");
  }
  const commits = await github(
    "GET",
    `/repos/${STANDARDS_REPOSITORY}/commits?path=${STANDARDS_LIST_PATH}&sha=${sha}&per_page=1`,
  );
  if (!Array.isArray(commits)) {
    throw new Error("the standards list's commits are not a list");
  }
  if (commits.length === 0) {
    return "";
  }
  const at = commits[0]?.commit?.committer?.date;
  if (Number.isNaN(Date.parse(at ?? ""))) {
    throw new Error("the standards list's last commit has no committer time");
  }
  return at;
}
