import { appendFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { createGitHub } from "../lib/github-client.mjs";
import { checkFiles, COMMENT_MARKER, LANE, MAX_TOTAL_BYTES, SAFE_PATH } from "./lane.mjs";

const SHA = /^[0-9a-f]{40}$/;
const SKILLS = new Set(["explore-directions", "pressure-test"]);
const SUMMARY_MAX = 2000;
const SAFE_REF = /^[A-Za-z0-9._/-]+$/;

export function checkPrototype(value) {
  if (value === null || typeof value !== "object" || Array.isArray(value)) return ["the prototype is not a JSON object"];
  const problems = [];
  const extra = Object.keys(value).filter((key) => !["skill", "summary", "files"].includes(key));
  if (extra.length > 0) problems.push(`unknown fields: ${extra.join(", ")}`);
  if (!SKILLS.has(value.skill)) problems.push("skill is neither explore-directions nor pressure-test");
  if (typeof value.summary !== "string" || value.summary.trim() === "" || value.summary.length > SUMMARY_MAX) {
    problems.push(`summary is not text of 1 to ${SUMMARY_MAX} characters`);
  }
  const serialized = Buffer.byteLength(JSON.stringify(value));
  if (serialized > MAX_TOTAL_BYTES) problems.push(`the prototype is ${serialized} bytes as JSON, over ${MAX_TOTAL_BYTES}`);
  return [...problems, ...checkFiles(value.files)];
}

export const plainSummary = (text) =>
  String(text)
    .replaceAll(/<!--|-->/g, "")
    .replaceAll(/(^|[^A-Za-z0-9`/])@(?=[A-Za-z0-9])/g, "$1@​")
    .trim()
    .slice(0, SUMMARY_MAX);

function checkTarget(branch, folder) {
  if (!SAFE_REF.test(branch ?? "") || branch.includes("..") || !SAFE_PATH.test(folder ?? "")) {
    throw new Error(`the branch ${JSON.stringify(branch)} or folder ${JSON.stringify(folder)} the gate named is unsafe`);
  }
}

export async function writePrototype({ github, repository, branch, folder, baseSha, prototype, number, attempts = 2 }) {
  checkTarget(branch, folder);
  if (!SHA.test(baseSha ?? "")) throw new Error("BASE_SHA is not a commit id");
  const refPath = branch.split("/").map(encodeURIComponent).join("/");
  for (let attempt = 1; ; attempt += 1) {
    const ref = await github("GET", `/repos/${repository}/git/ref/heads/${refPath}`).catch((error) => {
      if (error?.status === 404) return null;
      throw error;
    });
    const tip = ref?.object?.sha ?? baseSha;
    const commit = await github("GET", `/repos/${repository}/git/commits/${tip}`);
    const tree = await github("GET", `/repos/${repository}/git/trees/${commit.tree.sha}?recursive=1`);
    if (tree.truncated) throw new Error(`${branch}'s tree is too large to read in one call`);
    const wanted = new Set(prototype.files.map(({ path }) => `${folder}/${path}`));
    const entries = (tree.tree ?? [])
      .filter((entry) => entry.type === "blob" && entry.path.startsWith(`${folder}/`) && !wanted.has(entry.path))
      .map((entry) => ({ path: entry.path, mode: "100644", type: "blob", sha: null }));
    for (const { path, content } of prototype.files) {
      const blob = await github("POST", `/repos/${repository}/git/blobs`, { content: Buffer.from(content).toString("base64"), encoding: "base64" });
      entries.push({ path: `${folder}/${path}`, mode: "100644", type: "blob", sha: blob.sha });
    }
    const built = await github("POST", `/repos/${repository}/git/trees`, { base_tree: commit.tree.sha, tree: entries });
    if (built.sha === commit.tree.sha && ref) return { head: tip, changed: false };
    const message = `docs(prototype): ${ref ? "update" : "add"} the prototype for #${number}\n\nWritten by the ${LANE} lane.`;
    const made = await github("POST", `/repos/${repository}/git/commits`, { message, tree: built.sha, parents: [tip] });
    try {
      if (ref) {
        await github("PATCH", `/repos/${repository}/git/refs/heads/${refPath}`, { sha: made.sha, force: false });
      } else {
        await github("POST", `/repos/${repository}/git/refs`, { ref: `refs/heads/${branch}`, sha: made.sha });
      }
    } catch (error) {
      if (attempt < attempts && (error?.status === 422 || error?.status === 409)) continue;
      throw error;
    }
    const after = await github("GET", `/repos/${repository}/git/ref/heads/${refPath}`);
    if (after?.object?.sha !== made.sha) throw new Error(`${branch} reads ${after?.object?.sha} after the write of ${made.sha}`);
    return { head: made.sha, changed: true };
  }
}

export function commentBody({ repository, branch, folder, head, round, summary }) {
  const url = `https://github.com/${repository}/tree/${branch.split("/").map(encodeURIComponent).join("/")}/${folder}`;
  return [
    COMMENT_MARKER,
    `### ${LANE} / post-prototype-comment`,
    "",
    `${round === "update" ? "Updated" : "Built"}: the prototype is in [\`${folder}\`](${url}) on the dossier branch, commit ${head.slice(0, 12)}.`,
    "",
    "- Open it locally from the branch; its `README.md` holds the check list. Nothing deploys it.",
    "- Setting the Work status to `needs-prototype` again starts the next round, which reads this prototype and every listed person's comment so far.",
    "",
    "<details><summary>What this round built</summary>",
    "",
    plainSummary(summary),
    "",
    "</details>",
  ].join("\n");
}

export async function postComment({ github, repository, number, branch, folder, head, round, summary }) {
  checkTarget(branch, folder);
  if (!SHA.test(head ?? "")) throw new Error("HEAD is not a commit id");
  const refPath = branch.split("/").map(encodeURIComponent).join("/");
  const tip = await github("GET", `/repos/${repository}/git/ref/heads/${refPath}`);
  if (tip?.object?.sha !== head) throw new Error(`${branch} is not at ${head}; no comment links files that may not be there`);
  const commit = await github("GET", `/repos/${repository}/git/commits/${head}`);
  const tree = await github("GET", `/repos/${repository}/git/trees/${commit.tree.sha}?recursive=1`);
  if (!(tree.tree ?? []).some((entry) => entry.type === "blob" && entry.path.startsWith(`${folder}/`))) {
    throw new Error(`${branch} holds no file under ${folder}; no comment is posted`);
  }
  await github("POST", `/repos/${repository}/issues/${number}/comments`, { body: commentBody({ repository, branch, folder, head, round, summary }) });
}

const output = (env, name, value) => env.GITHUB_OUTPUT && appendFileSync(env.GITHUB_OUTPUT, `${name}=${value}\n`);

async function main(argv, env) {
  const [command] = argv;
  if (command === "check") {
    const problems = checkPrototype(JSON.parse(readFileSync(env.PROTOTYPE_FILE, "utf8")));
    if (problems.length > 0) {
      for (const problem of problems) console.log(`::error::${problem}`);
      return 1;
    }
    mkdirSync(dirname(env.CHECKED_FILE), { recursive: true });
    writeFileSync(env.CHECKED_FILE, readFileSync(env.PROTOTYPE_FILE));
    return 0;
  }
  const github = createGitHub({ token: env.GITHUB_TOKEN, apiUrl: env.GITHUB_API_URL });
  const prototype = JSON.parse(readFileSync(env.PROTOTYPE_FILE, "utf8"));
  const problems = checkPrototype(prototype);
  if (problems.length > 0) throw new Error(`the prototype fails its check: ${problems.join("; ")}`);
  const target = { github, repository: env.REPOSITORY, number: Number(env.ISSUE_NUMBER), branch: env.BRANCH, folder: env.FOLDER };
  if (command === "push") {
    const { head, changed } = await writePrototype({ ...target, baseSha: env.BASE_SHA, prototype });
    console.log(`::notice::${changed ? "wrote" : "kept"} the prototype at ${env.BRANCH} ${head}`);
    output(env, "head", head);
    return 0;
  }
  if (command === "comment") {
    await postComment({ ...target, head: env.HEAD, round: env.ROUND, summary: prototype.summary });
    console.log(`::notice::commented on #${env.ISSUE_NUMBER} with the prototype link`);
    return 0;
  }
  console.error("usage: publish.mjs check | push | comment");
  return 2;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2), process.env).then(
    (code) => {
      process.exitCode = code;
    },
    (error) => {
      console.log(`::error::${LANE} publish: ${String(error.message).split("\n")[0]}`);
      process.exitCode = 1;
    },
  );
}
