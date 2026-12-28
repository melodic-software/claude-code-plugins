import { spawnSync } from "node:child_process";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";

const SHA40_RE = /^[0-9a-f]{40}$/u;
const RULE_BUNDLE_DIR = ".github/scripts/pr-merge";
const RULE_BUNDLE_MANIFEST = `${RULE_BUNDLE_DIR}/rule-bundle.json`;
const RULE_ENTRYPOINT = "merge-holds.mjs";
const RULE_MODULE_DIR = `${RULE_BUNDLE_DIR}/merge-holds`;
const RULE_FILE_RE = /^[\w-][\w.-]*(?:\/[\w-][\w.-]*)*$/u;
const PRE_MANIFEST_RULE_FILES: readonly string[] = [RULE_ENTRYPOINT, "hold-path-classes.json"];
const REGULAR_FILE_ENTRY_RE = /^100(?:644|755) blob ([0-9a-f]+)\t/u;

export interface ReadQueueRulesOptions {
  readonly baseSha: string;
  readonly runnerTemp: string;
  readonly githubOutput?: string | undefined;
  readonly cwd?: string | undefined;
  readonly log?: (line: string) => void;
}

export interface ReadQueueRulesResult {
  readonly ok: boolean;
  readonly dir: string;
}

interface BaseCommit {
  readonly cwd: string;
  readonly sha: string;
}

interface BaseRules {
  readonly ruleBundle: ReadonlyMap<string, string>;
  readonly apiBudget: string;
  readonly workItemsYaml: string | null;
  readonly pipelineYaml: string | null;
}

class UnreadableBaseError extends Error {}

function git(cwd: string, args: readonly string[]): string {
  const res = spawnSync("git", args, { cwd, encoding: "utf8", maxBuffer: 16 * 1024 * 1024 });
  if (res.status !== 0) {
    throw new UnreadableBaseError(`git ${args.join(" ")} failed: ${res.stderr}`);
  }
  return res.stdout;
}

function treeEntry(base: BaseCommit, path: string): string | null {
  return git(base.cwd, ["ls-tree", "--full-tree", base.sha, "--", path]) || null;
}

function readIfPresent(base: BaseCommit, path: string): string | null {
  const entry = treeEntry(base, path);
  if (entry === null) {
    return null;
  }
  const blob = REGULAR_FILE_ENTRY_RE.exec(entry)?.[1];
  if (blob === undefined) {
    throw new UnreadableBaseError(`${path} is not a regular file`);
  }
  return git(base.cwd, ["cat-file", "blob", blob]);
}

function readRequired(base: BaseCommit, path: string): string {
  const content = readIfPresent(base, path);
  if (content === null) {
    throw new UnreadableBaseError(`${path} is missing`);
  }
  return content;
}

function isRuleFileList(value: unknown): value is readonly string[] {
  return (
    Array.isArray(value) &&
    value.every((file) => typeof file === "string" && RULE_FILE_RE.test(file)) &&
    value.includes(RULE_ENTRYPOINT) &&
    new Set(value).size === value.length
  );
}

function parseRuleFiles(manifest: string): readonly string[] {
  let files: unknown;
  try {
    files = JSON.parse(manifest);
  } catch (cause) {
    throw new UnreadableBaseError(`${RULE_BUNDLE_MANIFEST} is not JSON`, { cause });
  }
  if (!isRuleFileList(files)) {
    throw new UnreadableBaseError(`${RULE_BUNDLE_MANIFEST} does not list the rule files`);
  }
  return files;
}

function listRuleFiles(base: BaseCommit): readonly string[] {
  const manifest = readIfPresent(base, RULE_BUNDLE_MANIFEST);
  if (manifest !== null) {
    return parseRuleFiles(manifest);
  }
  if (treeEntry(base, RULE_MODULE_DIR) !== null) {
    throw new UnreadableBaseError(`${RULE_MODULE_DIR} exists without ${RULE_BUNDLE_MANIFEST}`);
  }
  return PRE_MANIFEST_RULE_FILES;
}

function readBaseRules(base: BaseCommit): BaseRules {
  return {
    ruleBundle: new Map(
      listRuleFiles(base).map((file) => [file, readRequired(base, `${RULE_BUNDLE_DIR}/${file}`)]),
    ),
    apiBudget: readRequired(base, ".github/actions/log-api-budget/api-budget.bash"),
    workItemsYaml:
      readIfPresent(base, "config/work-items.yaml") ??
      readIfPresent(base, "docs/conventions/work-items.yaml"),
    pipelineYaml:
      readIfPresent(base, "config/pr-pipeline.yaml") ??
      readIfPresent(base, "docs/conventions/pr-pipeline.yaml"),
  };
}

function writeRuleBundle(dir: string, ruleBundle: ReadonlyMap<string, string>): void {
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });
  for (const [file, content] of ruleBundle) {
    const path = join(dir, file);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, content);
  }
}

function ruleBundleLoads(dir: string): boolean {
  const res = spawnSync(process.execPath, ["--import", `./${RULE_ENTRYPOINT}`, "--eval", ""], {
    cwd: dir,
    stdio: "ignore",
  });
  return res.status === 0;
}

function yqToJson(yamlPath: string, expr: string): string | null {
  const res = spawnSync("yq", ["-o=json", "-I=0", expr, yamlPath], {
    encoding: "utf8",
    maxBuffer: 16 * 1024 * 1024,
  });
  return res.status === 0 ? res.stdout : null;
}

function writePipelineSwitches(dir: string, pipelineYaml: string): void {
  const pipelinePath = join(dir, "pr-pipeline.yaml");
  writeFileSync(pipelinePath, pipelineYaml);
  const pipelineJson = yqToJson(pipelinePath, ".");
  if (pipelineJson === null) {
    return;
  }
  const pipelineJsonPath = join(dir, "pr-pipeline.json");
  writeFileSync(pipelineJsonPath, pipelineJson);
  const switchesRes = spawnSync(
    process.execPath,
    [join(dir, "merge-holds.mjs"), "switches", pipelineJsonPath],
    { encoding: "utf8", maxBuffer: 4 * 1024 * 1024 },
  );
  if (switchesRes.status !== 0) {
    return;
  }
  const switchesPath = join(dir, "hold-switches.json");
  writeFileSync(switchesPath, switchesRes.stdout);
  try {
    const parsed = JSON.parse(switchesRes.stdout) as Record<string, unknown>;
    const rawPinHold = parsed["merge.pin-hold"];
    const pinHold = typeof rawPinHold === "boolean" && rawPinHold;
    writeFileSync(join(dir, "pin-hold"), `${pinHold ? "true" : "false"}\n`);
  } catch {
    writeFileSync(join(dir, "pin-hold"), "false\n");
  }
}

export function readQueueRules(options: ReadQueueRulesOptions): ReadQueueRulesResult {
  const {
    baseSha,
    runnerTemp,
    githubOutput,
    cwd = process.cwd(),
    log = (line: string) => {
      process.stdout.write(`${line}\n`);
    },
  } = options;
  const dir = join(runnerTemp, "queue-rules");
  const unreadable = (): ReadQueueRulesResult => {
    log(`::warning::the base commit '${baseSha}' could not be read; ci-status judges the holds.`);
    return { ok: false, dir };
  };

  if (!SHA40_RE.test(baseSha)) {
    return unreadable();
  }

  const fetchRes = spawnSync("git", ["fetch", "--no-tags", "--depth=1", "origin", baseSha], {
    cwd,
    encoding: "utf8",
  });
  if (fetchRes.status !== 0) {
    return unreadable();
  }

  let rules: BaseRules;
  try {
    rules = readBaseRules({ cwd, sha: baseSha });
  } catch (error) {
    if (error instanceof UnreadableBaseError) {
      return unreadable();
    }
    throw error;
  }
  const { ruleBundle, apiBudget, workItemsYaml, pipelineYaml } = rules;

  writeRuleBundle(dir, ruleBundle);
  if (!ruleBundleLoads(dir)) {
    rmSync(dir, { recursive: true, force: true });
    return unreadable();
  }
  writeFileSync(join(dir, "api-budget.bash"), apiBudget);

  if (workItemsYaml !== null) {
    const workItemsPath = join(dir, "work-items.yaml");
    writeFileSync(workItemsPath, workItemsYaml);
    const trackerJson = yqToJson(workItemsPath, ".tracker");
    writeFileSync(join(dir, "tracker.json"), trackerJson ?? "unreadable\n");
  }

  if (pipelineYaml !== null) {
    writePipelineSwitches(dir, pipelineYaml);
  }

  setOutputs({ ok: "true" }, githubOutput);
  return { ok: true, dir };
}

export function main(): number {
  const baseSha = process.env.BASE_SHA ?? "";
  const runnerTemp = process.env.RUNNER_TEMP ?? "";
  if (!runnerTemp) {
    process.stderr.write("::error::RUNNER_TEMP is required\n");
    return 1;
  }
  readQueueRules({
    baseSha,
    runnerTemp,
    githubOutput: process.env.GITHUB_OUTPUT,
  });
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
