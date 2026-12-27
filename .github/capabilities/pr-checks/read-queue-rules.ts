import { spawnSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";

const SHA40_RE = /^[0-9a-f]{40}$/u;
const RULE_BUNDLE_DIR = ".github/scripts/pr-merge";
const RULE_BUNDLE_MANIFEST = `${RULE_BUNDLE_DIR}/rule-bundle.json`;
const RULE_FILE_RE = /^[\w-][\w.-]*(?:\/[\w-][\w.-]*)*$/u;
const PRE_MANIFEST_RULE_FILES: readonly string[] = ["merge-holds.mjs", "hold-path-classes.json"];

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

function gitShow(cwd: string, spec: string): string | null {
  const res = spawnSync("git", ["show", spec], {
    cwd,
    encoding: "utf8",
    maxBuffer: 16 * 1024 * 1024,
  });
  return res.status === 0 ? res.stdout : null;
}

function parseRuleFiles(manifest: string): readonly string[] | null {
  try {
    const files: unknown = JSON.parse(manifest);
    const listed =
      Array.isArray(files) &&
      files.length > 0 &&
      files.every((file) => typeof file === "string" && RULE_FILE_RE.test(file));
    return listed ? files : null;
  } catch {
    return null;
  }
}

function readRuleBundle(cwd: string, baseSha: string): ReadonlyMap<string, string> | null {
  const manifest = gitShow(cwd, `${baseSha}:${RULE_BUNDLE_MANIFEST}`);
  const files = manifest === null ? PRE_MANIFEST_RULE_FILES : parseRuleFiles(manifest);
  if (files === null) {
    return null;
  }
  const bundle = new Map<string, string>();
  for (const file of files) {
    const content = gitShow(cwd, `${baseSha}:${RULE_BUNDLE_DIR}/${file}`);
    if (content === null) {
      return null;
    }
    bundle.set(file, content);
  }
  return bundle;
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

  const ruleBundle = readRuleBundle(cwd, baseSha);
  const apiBudget = gitShow(cwd, `${baseSha}:.github/actions/log-api-budget/api-budget.bash`);
  if (ruleBundle === null || apiBudget === null) {
    return unreadable();
  }

  mkdirSync(dir, { recursive: true });
  for (const [file, content] of ruleBundle) {
    const path = join(dir, file);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, content);
  }
  writeFileSync(join(dir, "api-budget.bash"), apiBudget);

  const workItemsYaml =
    gitShow(cwd, `${baseSha}:config/work-items.yaml`) ??
    gitShow(cwd, `${baseSha}:docs/conventions/work-items.yaml`);
  if (workItemsYaml !== null) {
    const workItemsPath = join(dir, "work-items.yaml");
    writeFileSync(workItemsPath, workItemsYaml);
    const trackerJson = yqToJson(workItemsPath, ".tracker");
    writeFileSync(join(dir, "tracker.json"), trackerJson ?? "unreadable\n");
  }

  const pipelineYaml =
    gitShow(cwd, `${baseSha}:config/pr-pipeline.yaml`) ??
    gitShow(cwd, `${baseSha}:docs/conventions/pr-pipeline.yaml`);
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
