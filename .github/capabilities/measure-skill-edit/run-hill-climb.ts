import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary, setOutputs } from "../../scripts/lib/step-runtime.mjs";

const KEBAB_RE = /^[a-z0-9]+(-[a-z0-9]+)*$/u;
const SHA256_RE = /^[0-9a-f]{64}$/u;

function sha256File(filePath: string): string {
  return crypto
    .createHash("sha256")
    .update(fs.readFileSync(filePath))
    .digest("hex");
}

function verifyManifest(
  dir: string,
  wantSha: string,
  mismatchMessage: string,
): boolean {
  const manifestPath = path.join(dir, "manifest.sha256");
  const actual = fs.existsSync(manifestPath) ? sha256File(manifestPath) : "";
  if (!SHA256_RE.test(wantSha) || actual !== wantSha) {
    process.stdout.write(`::error::${mismatchMessage}\n`);
    return false;
  }
  const check = spawnSync(
    "sha256sum",
    ["--check", "--strict", "--quiet", "manifest.sha256"],
    { cwd: dir, stdio: "inherit" },
  );
  return check.status === 0;
}

export function checkSpend(env: NodeJS.ProcessEnv): number {
  const stop = (gate: string, msg: string): number => {
    appendSummary(`gate: ${gate}: ${msg}\n`, env.GITHUB_STEP_SUMMARY);
    process.stdout.write(`::error::${gate}: ${msg}\n`);
    return 1;
  };
  if (env.KILL !== "true") {
    return stop(
      "kill-switch",
      `the lanes kill switch or the Anthropic provider switch is on (reason: ${env.KILL_REASON || "unreadable"})`,
    );
  }
  if (env.DEGRADED === "true") {
    return stop(
      "upstream-degraded",
      `${env.DEGRADED_REASON ?? ""}; dispatch again once it recovers`,
    );
  }
  return 0;
}

export function checkInputs(env: NodeJS.ProcessEnv): number {
  const stop = (msg: string): number => {
    appendSummary(`gate: inputs: ${msg}\n`, env.GITHUB_STEP_SUMMARY);
    process.stdout.write(`::error::${msg}\n`);
    return 1;
  };
  const plugin = env.PLUGIN ?? "";
  const skill = env.SKILL ?? "";
  const tag = env.TAG ?? "";
  const caseGlob = env.CASE ?? "";

  if (!KEBAB_RE.test(plugin)) {
    return stop("plugin must be a lowercase kebab-case plugin directory name");
  }
  if (!KEBAB_RE.test(skill)) {
    return stop("skill must be a lowercase kebab-case skill directory name");
  }
  if (!fs.existsSync(path.join(".base", "plugins", plugin, "skills", skill, "SKILL.md"))) {
    return stop(`plugins/${plugin}/skills/${skill}/SKILL.md does not exist`);
  }
  const rawTags = !tag && !caseGlob ? skill : tag;
  const words = rawTags.trim().split(/\s+/u).filter(Boolean);
  for (const val of [...words, caseGlob]) {
    if (val.startsWith("-")) return stop("a case or tag must not start with -");
    if (val.includes("\n")) return stop("a case or tag must be one line");
  }
  setOutputs(
    { plugin, skill, tags: words.join(" "), case: caseGlob },
    env.GITHUB_OUTPUT,
  );
  return 0;
}

export function checkSuite(env: NodeJS.ProcessEnv): number {
  const dir = env.DIR ?? "";
  const pluginJsonPath = path.join(dir, ".claude-plugin", "plugin.json");
  let evalDir = "evals";
  if (fs.existsSync(pluginJsonPath)) {
    try {
      const parsed = JSON.parse(fs.readFileSync(pluginJsonPath, "utf8")) as {
        experimental?: { evals?: string };
      };
      if (parsed.experimental?.evals) evalDir = parsed.experimental.evals;
    } catch {
      evalDir = "evals";
    }
  }
  const evalPath = path.join(dir, evalDir);
  const validateScript = ".base/plugins/evals/skills/validate/scripts/validate-cases.py";
  const valid =
    fs.existsSync(evalPath) &&
    spawnSync("python3", [validateScript, evalPath], { stdio: "inherit" }).status === 0;
  if (!valid) {
    appendSummary(
      "gate: suite: the plugin has no eval suite that passes validate-cases.py\n",
      env.GITHUB_STEP_SUMMARY,
    );
    return 1;
  }

  const pyCode = [
    "import importlib.util, os, sys",
    'spec = importlib.util.spec_from_file_location("validate_cases", sys.argv[1])',
    "module = importlib.util.module_from_spec(spec)",
    "spec.loader.exec_module(module)",
    'print(" ".join(os.path.basename(p) for p in module.sibling_plugins(sys.argv[2])))',
  ].join("\n");
  const sibRes = spawnSync("python3", ["-I", "-c", pyCode, validateScript, evalPath], {
    encoding: "utf8",
  });
  if (sibRes.status !== 0) return sibRes.status ?? 1;
  const siblings = (sibRes.stdout ?? "").trim();
  if (siblings) {
    appendSummary(
      `gate: suite: a case loads the sibling plugin ${siblings}, and the scan job's select-plugins.mjs refuses an edit to a plugin whose case loads another plugin\n`,
      env.GITHUB_STEP_SUMMARY,
    );
    return 1;
  }

  const detRaw = execFileSync(
    "node",
    [".base/.github/scripts/plugin-eval/deterministic-suite.mjs", dir, "evals-deterministic"],
    { encoding: "utf8" },
  );
  const kept = ((JSON.parse(detRaw) as { kept?: unknown[] }).kept ?? []).length;
  if (kept < 3) {
    appendSummary(
      `gate: cases: ${String(kept)} cases have deterministic graders only; 3 or more are needed\n`,
      env.GITHUB_STEP_SUMMARY,
    );
    return 1;
  }
  setOutputs({ go: "true" }, env.GITHUB_OUTPUT);
  return 0;
}

export function checkBaseline(env: NodeJS.ProcessEnv): number {
  const dataDir = env.DATA ?? "";
  for (const [passName, want] of [
    ["a", env.A_SUM ?? ""],
    ["a2", env.A2_SUM ?? ""],
  ] as const) {
    const ok = verifyManifest(
      path.join(dataDir, passName),
      want,
      `pass ${passName}'s manifest does not match the SHA-256 its job recorded`,
    );
    if (!ok) return 1;
  }
  const winRes = spawnSync(
    "python3",
    [
      ".base/plugins/evals/skills/plugin-eval/scripts/win-test.py",
      "--a",
      path.join(dataDir, "a", "results.json"),
      "--a2",
      path.join(dataDir, "a2", "results.json"),
      "--health",
      path.join(dataDir, "a", "summary.md"),
      "--health",
      path.join(dataDir, "a2", "summary.md"),
      "--validity",
      path.join(dataDir, "a", "validity.txt"),
      "--validity",
      path.join(dataDir, "a2", "validity.txt"),
    ],
    { stdio: "inherit" },
  );
  if (winRes.status === 0) {
    setOutputs({ proceed: "true" }, env.GITHUB_OUTPUT);
    return 0;
  }
  if (winRes.status === 1) {
    setOutputs({ proceed: "false" }, env.GITHUB_OUTPUT);
    return 0;
  }
  return 1;
}

export function collectProposal(env: NodeJS.ProcessEnv): number {
  execFileSync("bash", [".base/.github/scripts/read-patch/check-permission-mode.sh"], {
    stdio: "inherit",
    env,
  });
  const runnerTemp = env.RUNNER_TEMP || "/tmp";
  const propDir = path.join(runnerTemp, "proposal");
  fs.mkdirSync(propDir, { recursive: true });
  const raw = fs.readFileSync(env.OUTPUT_FILE ?? "", "utf8");
  const parsed: unknown = JSON.parse(raw);
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("the structured output is not an object");
  }
  const propPath = path.join(propDir, "proposal.json");
  fs.writeFileSync(propPath, `${JSON.stringify(parsed, null, 2)}\n`, "utf8");
  const stripControlChars = (value: string): string => {
    let out = "";
    for (let i = 0; i < value.length; i += 1) {
      const code = value.charCodeAt(i);
      out += code <= 0x1f || code === 0x7f ? " " : value[i];
    }
    return out;
  };
  const rawProblems = (parsed as { harnessProblems?: unknown }).harnessProblems;
  const harnessProblems = Array.isArray(rawProblems)
    ? rawProblems
        .filter((item): item is string => typeof item === "string")
        .map((item) =>
          stripControlChars(item)
            .replace(/\s+/gu, " ")
            .trim()
            .slice(0, 300),
        )
        .filter((item) => item !== "")
        .slice(0, 10)
    : [];
  if (harnessProblems.length > 0) {
    const escaped = harnessProblems.map((problem) =>
      problem.replace(/[&<>`*_[\]|\\]/gu, (ch) =>
        ch === "&" ? "&amp;" : ch === "<" ? "&lt;" : ch === ">" ? "&gt;" : `\\${ch}`,
      ),
    );
    appendSummary(
      `### Harness problems reported by \`measure-skill-edit\`\n\n${escaped.map((p) => `- ${p}`).join("\n")}\n\n`,
      env.GITHUB_STEP_SUMMARY,
    );
  }
  if ((parsed as { file?: unknown }).file === "none") {
    setOutputs({ declined: "true" }, env.GITHUB_OUTPUT);
    appendSummary(
      `gate: proposal: the model proposed no edit; its reason is in the eval-hill-climb-proposal-${env.GITHUB_RUN_ID ?? ""} artifact unless the credential scan held it back\n`,
      env.GITHUB_STEP_SUMMARY,
    );
  }
  setOutputs(
    {
      sha256: sha256File(propPath),
      "harness-problems": String(harnessProblems.length),
    },
    env.GITHUB_OUTPUT,
  );
  return 0;
}

export function stageWin(env: NodeJS.ProcessEnv): number {
  const winDir = env.WIN ?? "";
  const outDir = env.OUT ?? "";
  fs.mkdirSync(path.join(outDir, "a"), { recursive: true });
  fs.mkdirSync(path.join(outDir, "b"), { recursive: true });
  for (const file of ["edit.patch", "win-test.txt"]) {
    fs.copyFileSync(path.join(winDir, file), path.join(outDir, file));
  }
  for (const passName of ["a", "b"]) {
    for (const file of ["results.json", "summary.md", "validity.txt"]) {
      fs.copyFileSync(
        path.join(winDir, passName, file),
        path.join(outDir, passName, file),
      );
    }
  }
  const relFiles = [
    "./a/results.json",
    "./a/summary.md",
    "./a/validity.txt",
    "./b/results.json",
    "./b/summary.md",
    "./b/validity.txt",
    "./edit.patch",
    "./win-test.txt",
  ].sort((a, b) => a.localeCompare(b));
  const manifestLines = relFiles.map(
    (rel) => `${sha256File(path.join(outDir, rel))}  ${rel}`,
  );
  const manifestPath = path.join(outDir, "manifest.sha256");
  fs.writeFileSync(manifestPath, `${manifestLines.join("\n")}\n`, "utf8");
  setOutputs({ "manifest-sha256": sha256File(manifestPath) }, env.GITHUB_OUTPUT);
  return 0;
}

export function verifyWinAndBody(env: NodeJS.ProcessEnv): number {
  const winDir = env.WIN_DIR ?? "";
  const want = env.WANT ?? "";
  const ok = verifyManifest(
    winDir,
    want,
    "the win's manifest does not match the SHA-256 the compare-passes job recorded",
  );
  if (!ok) return 1;
  execFileSync(
    "node",
    [".base/.github/scripts/plugin-eval/hill-climb-publish.mjs", "body"],
    { stdio: "inherit", env },
  );
  return 0;
}

interface NeedSnapshot {
  result?: string;
  outputs?: Record<string, string | undefined>;
}

export function unpackPublishInputs(env: NodeJS.ProcessEnv): number {
  const needs = JSON.parse(env.NEEDS_JSON || "{}") as Record<
    string,
    NeedSnapshot | undefined
  >;
  const out = (job: string, key: string): string =>
    needs[job]?.outputs?.[key] ?? "";
  setOutputs(
    {
      "a-id": out("measure-baseline", "artifact-id"),
      "a-sum": out("measure-baseline", "manifest-sha256"),
      "a2-id": out("measure-baseline-again", "artifact-id"),
      "a2-sum": out("measure-baseline-again", "manifest-sha256"),
      "b-id": out("measure-edit", "artifact-id"),
      "b-sum": out("measure-edit", "manifest-sha256"),
      "propose-result": needs["generate-edit"]?.result ?? "",
      proceed: out("generate-edit", "proceed"),
      "proposal-id": out("generate-edit", "artifact-id"),
      "scan-result": needs.scan?.result ?? "",
      "edit-id": out("scan", "artifact-id"),
      "edit-sha256": out("scan", "sha256"),
    },
    env.GITHUB_OUTPUT,
  );
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const cmd = process.argv[2] ?? "";
  if (cmd === "check-spend") process.exitCode = checkSpend(process.env);
  else if (cmd === "check-inputs") process.exitCode = checkInputs(process.env);
  else if (cmd === "check-suite") process.exitCode = checkSuite(process.env);
  else if (cmd === "check-baseline") process.exitCode = checkBaseline(process.env);
  else if (cmd === "collect-proposal") process.exitCode = collectProposal(process.env);
  else if (cmd === "stage-win") process.exitCode = stageWin(process.env);
  else if (cmd === "verify-win-and-body") process.exitCode = verifyWinAndBody(process.env);
  else if (cmd === "unpack-publish-inputs") process.exitCode = unpackPublishInputs(process.env);
  else throw new Error(`Unknown run-hill-climb subcommand '${cmd}'`);
}
