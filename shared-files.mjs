import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync } from "node:fs";
import path from "node:path";
import process from "node:process";

// Why: this copied file only starts the tool, see https://github.com/melodic-software/standards/blob/main/components/shared-files/README.md
process.once("uncaughtException", ({ message }) => {
  console.error(message);
  process.exit(1);
});
const root = import.meta.dirname;
const { tool } = JSON.parse(readFileSync(path.join(root, "shared-files.json"), "utf8"));
const COMMIT = /^[0-9a-f]{40}$/u;
const address = URL.parse(tool.repository);
const isUsable =
  COMMIT.test(tool.commit) &&
  ["https:", "file:"].includes(address?.protocol) &&
  !address.username &&
  !address.password;
if (!isUsable) {
  throw new Error(`shared-files.json: tool needs a full commit ID and a repository address with
https and without a login.`);
}
const TOOL_FOLDER = ".shared-files/.tool";
const sources = path.join(root, TOOL_FOLDER, "source");
const unfinished = path.join(root, TOOL_FOLDER, "unfinished");
const store = path.join(sources, tool.commit);
const FETCH_TIMEOUT_MS = 5 * 60 * 1000;
const env = { ...process.env, GIT_TERMINAL_PROMPT: "0" };
const git = (folder, ...args) =>
  execFileSync("git", [`--git-dir=${folder}`, ...args], {
    encoding: "utf8",
    env,
    stdio: "pipe",
    timeout: FETCH_TIMEOUT_MS,
  });

const { error, status, stderr } = spawnSync(
  "git",
  ["-C", root, "check-ignore", "--quiet", `${TOOL_FOLDER}/`],
  { encoding: "utf8", env: { ...env, GIT_DIR: undefined, GIT_WORK_TREE: undefined } },
);
if (error) throw error;
const isIgnoredAndUntracked = status === 0;
if (!isIgnoredAndUntracked) {
  throw new Error(`Git must ignore ${TOOL_FOLDER} and track no file in it. Add this line to the
.gitignore beside shared-files.json, and remove tracked files: /.shared-files/
${stderr}`);
}

if (!existsSync(store)) {
  for (const folder of [sources, unfinished]) mkdirSync(folder, { recursive: true });
  const fetched = mkdtempSync(path.join(unfinished, "tool-"));
  git(fetched, "init", "--quiet", "--template=");
  git(fetched, "fetch", "--quiet", "--depth=1", tool.repository, tool.commit);
  try {
    renameSync(fetched, store);
  } catch (error) {
    if (!existsSync(store)) throw error;
  }
}
const source = git(store, "show", `${tool.commit}:${tool.path}`);
const { run } = await import(`data:text/javascript,${encodeURIComponent(source)}`);
process.exitCode = run(root, process.argv.slice(2));
