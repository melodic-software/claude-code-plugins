import { execFile } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { promisify } from "node:util";

const THIS_REPOSITORY = "melodic-software/claude-code-plugins";
const THIS_CHECK = "scripts/check-standards-readers.mjs";
const CI_WORKFLOWS_URL = "https://github.com/melodic-software/ci-workflows";
const SERVE_FILTERED = "git -c uploadpack.allowFilter=true upload-pack";
const PACKAGES = ["distribution", "components/pr-convention-policy"];
const ATTEMPTS = 3;
const RETRY_WAIT_MS = 5000;
const OUTPUT_LINES = 25;
const LISTED_FILES = 3;

const ECOSYSTEM_TEST = "docs/conventions/ecosystems/ecosystem-commands.test.mjs";
const GUIDANCE_CHECK = "plugins/engineering-guidance/scripts/check.mjs";
const COMMIT_TEST = "components/commit-convention/commit-convention.test.sh";
const READERS = [
  {
    name: ECOSYSTEM_TEST,
    file: ECOSYSTEM_TEST,
    start: () => [process.execPath, "--test", ECOSYSTEM_TEST],
  },
  {
    name: `guidance (with ${GUIDANCE_CHECK})`,
    start: (checkout) => [process.execPath, join(checkout, GUIDANCE_CHECK), "guidance"],
  },
  { name: COMMIT_TEST, file: COMMIT_TEST, start: () => ["bash", COMMIT_TEST], ownCheckout: true },
];

const run = promisify(execFile);
const report = (text) => process.stdout.write(`${text}\n`);
const reportError = (text) => process.stderr.write(`${text}\n`);
const runGit = async (folder, ...args) =>
  (await run("git", ["-C", folder, ...args], { maxBuffer: 2 ** 28 })).stdout.trim();

function findCheckoutSteps(node) {
  if (typeof node !== "object" || node === null) return [];
  const isOurs =
    String(node.uses).startsWith("actions/checkout@") && node.with?.repository === THIS_REPOSITORY;
  return isOurs ? [node.with] : Object.values(node).flatMap(findCheckoutSteps);
}

function loadYamlParser() {
  try {
    return createRequire(join(import.meta.dirname, "ci-deps/package.json"))("yaml").parse;
  } catch {
    throw new Error("the yaml package is not installed. Fix: run npm ci --prefix scripts/ci-deps.");
  }
}

function readSparseFolders(standards) {
  const parse = loadYamlParser();
  const workflows = join(standards, ".github/workflows");
  return readdirSync(workflows)
    .filter((name) => /\.ya?ml$/.test(name))
    .map((name) => readFileSync(join(workflows, name), "utf8"))
    .filter((text) => text.includes(THIS_REPOSITORY))
    .flatMap((text) => findCheckoutSteps(parse(text)))
    .filter((inputs) => inputs["sparse-checkout-cone-mode"] ?? true)
    .flatMap((inputs) => (inputs["sparse-checkout"] ?? "").split("\n"))
    .map((folder) => folder.trim())
    .filter(Boolean);
}

async function checkOut({ folder, url, uploadPack, sparseFolders = [] }) {
  await run("git", ["init", "--quiet", folder]);
  await runGit(folder, "config", "remote.origin.url", url);
  if (uploadPack) await runGit(folder, "config", "remote.origin.uploadpack", uploadPack);
  await runGit(
    folder,
    "fetch",
    "--quiet",
    "--depth=1",
    "--no-tags",
    "--filter=blob:none",
    "origin",
    "HEAD",
  );
  if (sparseFolders.length > 0) await runGit(folder, "sparse-checkout", "set", ...sparseFolders);
  await runGit(folder, "checkout", "--quiet", "--detach", "FETCH_HEAD");
  return folder;
}

async function retry(action, attempt = 1) {
  try {
    return await action();
  } catch (error) {
    if (attempt === ATTEMPTS) throw error;
    await sleep(RETRY_WAIT_MS);
    return retry(action, attempt + 1);
  }
}

async function runReader(reader, { standards, ciWorkflows, checkout, url, uploadPack }) {
  const [command, ...args] = reader.start(checkout);
  const gitConfig = [
    [`url.${url}.insteadOf`, `https://github.com/${THIS_REPOSITORY}`],
    ...(uploadPack ? [["remote.origin.uploadpack", uploadPack]] : []),
  ];
  const env = {
    ...process.env,
    CI_WORKFLOWS_DIR: ciWorkflows,
    CLAUDE_CODE_PLUGINS_DIR: checkout,
    GIT_CONFIG_COUNT: String(gitConfig.length),
    ...Object.fromEntries(
      gitConfig.flatMap(([key, value], index) => [
        [`GIT_CONFIG_KEY_${index}`, key],
        [`GIT_CONFIG_VALUE_${index}`, value],
      ]),
    ),
  };
  try {
    await run(command, args, { cwd: standards, env, maxBuffer: 2 ** 26 });
    return { reader, passed: true };
  } catch (error) {
    if (typeof error.code !== "number") throw error;
    return { reader, passed: false, output: `${error.stdout}${error.stderr}` };
  }
}

async function readChanges(root, base) {
  const fields = (
    await runGit(root, "diff", "-z", "--name-status", "--find-renames=100%", `${base}...HEAD`)
  ).split("\0");
  const changes = [];
  while (fields.length > 1) {
    const [status, file] = fields.splice(0, 2);
    const target = status.startsWith("R") ? fields.shift() : undefined;
    changes.push({ file, target, gone: status === "D" || target !== undefined });
  }
  return changes;
}

function isPresent(standards, { file }) {
  if (!file || existsSync(join(standards, file))) return true;
  report(
    `::warning::${file} is no longer in melodic-software/standards, so it did not run here and this change is unchecked by it. Fix: in ${THIS_CHECK}, correct its path, or remove it if standards has no such check any more. Not a fix: removing it while standards still runs the check under another name.`,
  );
  return false;
}

function readFoldersOf(standards, { file, ownCheckout }, sparseFolders) {
  if (!ownCheckout) return sparseFolders;
  const text = readFileSync(join(standards, file), "utf8");
  return [...text.matchAll(/sparse-checkout set ([^;&\n]+)/g)].flatMap(([, folders]) =>
    folders.trim().split(/\s+/),
  );
}

const isInside = (folders, file) => folders.some((folder) => file?.startsWith(`${folder}/`));

function selectReaders(readers, changes) {
  if (changes.some(({ file }) => file === THIS_CHECK)) return readers;
  return readers.filter(
    ({ folders }) =>
      folders.length === 0 ||
      changes.some(({ file, target }) => isInside(folders, file) || isInside(folders, target)),
  );
}

async function installPackages(standards) {
  const present = PACKAGES.map((folder) => join(standards, folder)).filter((folder) =>
    existsSync(folder),
  );
  await Promise.all(
    present.map((folder) =>
      run("npm", ["ci", "--prefix", folder, "--ignore-scripts", "--no-audit", "--no-fund"]),
    ),
  );
}

function describeFile({ file, target, gone }) {
  if (target) return `${file} moved to ${target}`;
  return gone ? `${file} is gone` : `${file} changed`;
}

function describeChanges(changes) {
  if (changes.length === 0) return "No changed file in the folders that it reads is known";
  const listed = changes.slice(0, LISTED_FILES).map(describeFile);
  const rest = changes.length - listed.length;
  return [...listed, ...(rest > 0 ? [`${rest} more`] : [])].join(", ");
}

function findRelevantChanges(changes, folders) {
  const read = changes.filter(
    ({ file, target }) => isInside(folders, file) || isInside(folders, target),
  );
  const gone = read.filter((change) => change.gone && isInside(folders, change.file));
  return { described: describeChanges(gone.length > 0 ? gone : read), hasGone: gone.length > 0 };
}

async function isBehindMain({ root, base, mainCheckout, folders }) {
  if (!base) return false;
  const mainCommit = await runGit(mainCheckout, "rev-parse", "HEAD");
  if ((await runGit(root, "rev-list", "HEAD")).split("\n").includes(mainCommit)) return false;
  const start = await runGit(root, "merge-base", base, "HEAD");
  const [before, now] = await Promise.all([
    runGit(root, "ls-tree", start, "--", ...folders),
    runGit(mainCheckout, "ls-tree", "HEAD", "--", ...folders),
  ]);
  return before !== now;
}

function describeFix({ behindMain, hasGone }) {
  const update = behindMain
    ? "main changed these folders after this branch started, so first update this branch from main and let this check run again. If it still fails: "
    : "";
  const repair = hasGone
    ? "first merge a pull request in melodic-software/standards that works with the old and the new files, in the check and in the sparse-checkout list of its workflow, then re-run all jobs here."
    : "correct the files here so that the check above passes. Only if the new behavior is intended, first merge a pull request in melodic-software/standards that accepts the old and the new behavior, then re-run all jobs here.";
  return `Fix: ${update}${repair}`;
}

const readEnd = (output) => output.trimEnd().split("\n").slice(-OUTPUT_LINES).join("\n");

async function checkReaders({ root, base, standards, scratch }) {
  const sparseFolders = readSparseFolders(standards);
  const present = READERS.filter((reader) => isPresent(standards, reader)).map((reader) => ({
    ...reader,
    folders: readFoldersOf(standards, reader, sparseFolders),
  }));
  const changes = base ? await readChanges(root, base) : [];
  const readers = base ? selectReaders(present, changes) : present;
  if (readers.length === 0) {
    report("No file changed that a check of melodic-software/standards reads.");
    return 0;
  }
  await installPackages(standards);
  const change = { url: `file://${root}`, uploadPack: SERVE_FILTERED };
  const [ciWorkflows, changeCheckout] = await Promise.all([
    retry(() => checkOut({ folder: join(scratch, "ci-workflows"), url: CI_WORKFLOWS_URL })),
    checkOut({ ...change, folder: join(scratch, "change"), sparseFolders }),
  ]);
  const shared = { standards, ciWorkflows };
  const results = await Promise.all(
    readers.map((reader) => runReader(reader, { ...shared, ...change, checkout: changeCheckout })),
  );
  const failed = results.filter(({ passed }) => !passed);
  if (failed.length === 0) {
    report(
      `These checks of melodic-software/standards pass with this change: ${readers.map(({ name }) => name).join(", ")}.`,
    );
    return 0;
  }

  const main = { url: await runGit(root, "remote", "get-url", "origin") };
  const mainCheckout = await retry(() =>
    checkOut({ ...main, folder: join(scratch, "main"), sparseFolders }),
  );
  const broken = await Promise.all(
    failed.map(async ({ reader, output }) => {
      const { folders, name } = reader;
      const { described, hasGone } = findRelevantChanges(changes, folders);
      const { passed } = await runReader(reader, { ...shared, ...main, checkout: mainCheckout });
      if (!passed) {
        report(readEnd(output));
        report(
          `::warning::${name} in melodic-software/standards also fails with the main branch of this repository, so this change is unchecked by it. ${described}. Fix: repair the cause that the output above names, most likely in melodic-software/standards, then re-run all jobs here. Not a fix: removing this check or the one in standards.`,
        );
        return false;
      }
      const behindMain = await isBehindMain({ root, base, mainCheckout, folders });
      reportError(readEnd(output));
      reportError(
        `::error::${described}. ${name} in melodic-software/standards reads these files from the main branch of this repository: it passes with main and fails with this change, so merging it would fail every pull request there. ${describeFix({ behindMain, hasGone })} Not a fix: merging this first, or removing this check or the one in standards.`,
      );
      return true;
    }),
  );
  return broken.includes(true) ? 1 : 0;
}

const scratch = mkdtempSync(join(tmpdir(), "standards-readers-"));
try {
  const [base] = process.argv.slice(2);
  const { STANDARDS_DIR: standards } = process.env;
  if (!standards)
    throw new Error(
      "STANDARDS_DIR is not set. Fix: set it to a checkout of melodic-software/standards at main.",
    );
  process.exitCode = await checkReaders({
    root: await runGit(".", "rev-parse", "--show-toplevel"),
    base,
    standards,
    scratch,
  });
} catch (error) {
  reportError(
    `::error::check-standards-readers could not run, so nothing was checked: ${error.stderr || error.message}`,
  );
  process.exitCode = 2;
} finally {
  rmSync(scratch, { recursive: true, force: true });
}
