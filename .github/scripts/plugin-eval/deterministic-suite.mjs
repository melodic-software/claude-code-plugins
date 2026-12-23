#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { cpSync, existsSync, readFileSync, readdirSync, realpathSync, rmSync, statSync, writeFileSync } from "node:fs";
import { basename, join, relative, sep } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";
import { isDeepStrictEqual } from "node:util";
import { repoPath } from "../lib/github-repo-root.mjs";

const SKIP_DIRS = new Set(["results", "mocks", "graders", "node_modules", "__pycache__"]);
const PAID = /\btype["']?\s*:\s*["']?(?:llm|baseline)\b/i;
const NAME = /^[A-Za-z0-9][A-Za-z0-9._-]*$/;
const SIBLING = /((?:\.\.\/)+)([A-Za-z0-9][A-Za-z0-9._-]*(?:\/[A-Za-z0-9][A-Za-z0-9._-]*)*)/g;
const CASE_ONLY_FILES = ["prompt.md", "case.yaml", "graders", "samples", "covers.txt", "results"];
const USAGE = "usage: deterministic-suite.mjs <plugin-dir> <out-name> [--cases <names>] [--from <eval-dir-name>] [--keep-judged] [--read-only]";
const VALIDATOR = repoPath("plugins/evals/skills/validate/scripts/validate-cases.py");
const LOAD_VALIDATOR = `
import importlib.util, json, os, sys
spec = importlib.util.spec_from_file_location("validate_cases", sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
`;
const PARSE = `
print(json.dumps([module.parse_yaml(text) for text in json.load(sys.stdin)]))
`;
const UNGRANTED = `
def read_prompt(case_dir):
    prompt_path = os.path.join(case_dir, "prompt.md")
    if not os.path.isfile(prompt_path):
        return "", None
    try:
        block, body = module.split_markdown(module.read_text(prompt_path))
        front = module.parse_yaml(block) if block is not None else None
        return body.strip(), front if isinstance(front, dict) else None
    except (module.ParseError, OSError, ValueError):
        return "", None
def precomputed_skill(plugin_dir, data, prompt_body, front):
    # The skill a case names (slash prompt or tags, as validate-cases.py reads them) whose SKILL.md
    # has a pre-computed line: it runs through Bash, so the skill never loads without a Bash grant.
    prompt, tags = "", []
    if isinstance(data, dict):
        tags = data.get("tags") if isinstance(data.get("tags"), list) else []
        execution = data.get("execution")
        if isinstance(execution, dict) and isinstance(execution.get("prompt"), str):
            prompt = execution["prompt"].strip()
    if prompt_body:
        prompt = prompt_body
    if isinstance(front, dict) and isinstance(front.get("tags"), list):
        tags = front["tags"] + tags
    for skill in module.skills_named(prompt, tags):
        try:
            text = module.read_text(os.path.join(plugin_dir, "skills", skill, "SKILL.md"))
        except (OSError, ValueError):
            continue
        if module.PRECOMPUTED.search(text):
            return skill
    return None
def declared_ungranted(data, front):
    # allowed_tools in prompt.md frontmatter overrides case.yaml execution.allowed_tools, matching validate-cases.py.
    allowed = None
    if isinstance(data, dict):
        execution = data.get("execution")
        if isinstance(execution, dict) and "allowed_tools" in execution:
            allowed = execution["allowed_tools"]
    if isinstance(front, dict) and "allowed_tools" in front:
        allowed = front["allowed_tools"]
    if not isinstance(allowed, list):
        return set()
    out = set()
    for raw in allowed:
        if not isinstance(raw, str):
            continue
        tool = raw.split("(", 1)[0].strip()
        if not tool or tool in module.READ_ONLY_TOOLS or tool.startswith("mcp__"):
            continue
        out.add(tool)
    return out
def needs(case_dir, plugin_dir):
    path = os.path.join(case_dir, "case.yaml")
    data = None
    if os.path.isfile(path):
        text = module.read_text(path).lstrip()
        try:
            data = module.parse_yaml(text[3:] if text.startswith("---") else text)
        except module.ParseError:
            return {"tools": [], "skill": None, "graded": [], "declared": []}
    prompt_body, front = read_prompt(case_dir)
    skill = precomputed_skill(plugin_dir, data, prompt_body, front)
    graded = set()
    for _, options, _ in module.collect_graders(case_dir, case_dir, data if isinstance(data, dict) else None, []):
        tool = options.get("tool") if isinstance(options, dict) and options.get("type") == "tool_used" else None
        # A mocked MCP tool needs no grant.
        if not isinstance(tool, str) or tool in module.READ_ONLY_TOOLS or tool.startswith("mcp__"):
            continue
        try:
            if not module.grade_tool_used(options, [])[0]:
                graded.add(tool)
        except module.Unmirrored:
            pass
    declared = declared_ungranted(data, front)
    tools = ({"Bash"} if skill else set()) | graded | declared
    return {"tools": sorted(tools), "skill": skill, "graded": sorted(graded), "declared": sorted(declared)}
print(json.dumps([needs(case_dir, plugin_dir) for case_dir, plugin_dir in json.load(sys.stdin)]))
`;

export function evalDirOf(pluginDir) {
  try {
    const manifest = JSON.parse(readFileSync(join(pluginDir, ".claude-plugin", "plugin.json"), "utf8"));
    const named = manifest?.experimental?.evals;
    if (typeof named === "string" && NAME.test(named)) {
      return named;
    }
  } catch {
  }
  return "evals";
}

export function findCases(evalDir) {
  const cases = [];
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      if (!entry.isDirectory() || SKIP_DIRS.has(entry.name) || entry.name.startsWith(".")) {
        continue;
      }
      const path = join(dir, entry.name);
      if (existsSync(join(path, "prompt.md")) || existsSync(join(path, "case.yaml"))) {
        cases.push(path);
      } else {
        walk(path);
      }
    }
  };
  walk(evalDir);
  return cases;
}

const casePath = (root, dir) => relative(root, dir).split(sep).join("/");

/** Runs `program` under python3 with the validator's path as argv[1], JSON in and out. */
export function runValidator(program, input) {
  const run = spawnSync("python3", ["-I", "-c", LOAD_VALIDATOR + program, VALIDATOR], { input: JSON.stringify(input), encoding: "utf8" });
  if (run.error || run.status !== 0) {
    throw new Error(run.error?.message ?? (run.stderr.trim().split("\n").at(-1) || `python3 exit ${run.status}`));
  }
  return JSON.parse(run.stdout);
}

const parseYaml = (texts) => runValidator(PARSE, texts);

/**
 * Per case dir, the tools outside the read-only set that a tool_used grader fails without, that
 * allowed_tools declares, plus Bash when the skill the case names has a pre-computed line (`skill`).
 */
export const ungrantedTools = (caseDirs, pluginDir) =>
  caseDirs.length ? runValidator(UNGRANTED, caseDirs.map((dir) => [dir, pluginDir])) : [];

export function graderItems(lines) {
  const header = lines.findIndex((line) => /^graders[ \t]*:[ \t]*(?:#.*)?\r?$/.test(line));
  const body = (line) => line.trim() !== "" && !line.trim().startsWith("#");
  const indent = (line) => line.length - line.trimStart().length;
  const first = lines.findIndex((line, index) => index > header && body(line));
  if (header === -1 || first === -1 || !lines[first].trimStart().startsWith("-")) {
    return null;
  }
  const dash = indent(lines[first]);
  const items = [];
  for (let index = first; index < lines.length; index++) {
    const line = lines[index];
    if (!body(line)) {
      continue;
    }
    if (indent(line) < dash || (indent(line) === dash && !line.slice(dash).startsWith("-"))) {
      break;
    }
    if (indent(line) === dash) {
      items.push([index, index + 1]);
    } else {
      items.at(-1)[1] = index + 1;
    }
  }
  return { header, items };
}

function cutPaidGraders(text) {
  const lines = text.split("\n");
  const shape = graderItems(lines);
  const paid = shape ? shape.items.map(([start, end]) => PAID.test(lines.slice(start, end).join("\n"))) : [];
  if (!paid.includes(true)) {
    if (PAID.test(text)) {
      throw new Error("a paid grader outside a block graders list");
    }
    return { shape, paid, stripped: null };
  }
  const cuts = paid.includes(false) ? shape.items.filter((_, index) => paid[index]) : [[shape.header, shape.items.at(-1)[1]]];
  const stripped = lines.filter((_, index) => !cuts.some(([start, end]) => index >= start && index < end)).join("\n");
  if (PAID.test(stripped)) {
    throw new Error("a paid line is left after the cut");
  }
  return { shape, paid, stripped };
}

export function stripCaseYaml(text, parse = parseYaml) {
  const { shape, paid, stripped } = cutPaidGraders(text);
  if (stripped === null) {
    return { text, names: [], left: shape?.items.length ?? null };
  }
  const [before, after] = parse([text, stripped]);
  const graders = before?.graders;
  if (!Array.isArray(graders) || graders.length !== shape.items.length) {
    throw new Error("the graders list does not match its lines");
  }
  const expected = { ...before, graders: graders.filter((_, index) => !paid[index]) };
  if (expected.graders.length === 0) {
    delete expected.graders;
  }
  if (!isDeepStrictEqual(after, expected)) {
    throw new Error("the cut changed more than the paid graders");
  }
  const names = graders.filter((_, index) => paid[index]).map((grader) => String(grader?.name));
  const bad = names.find((name) => !NAME.test(name));
  if (bad !== undefined) {
    throw new Error(`the paid grader name ${JSON.stringify(bad)} is not a plain file name`);
  }
  return { text: stripped, names, left: expected.graders?.length ?? 0 };
}

export function planCase(caseDir, parse = parseYaml) {
  const graderDir = join(caseDir, "graders");
  const files = existsSync(graderDir) ? readdirSync(graderDir).filter((name) => name.endsWith(".md")).sort() : [];
  const paidFiles = files.filter((name) => PAID.test(readFileSync(join(graderDir, name), "utf8")));
  const yamlPath = join(caseDir, "case.yaml");
  const original = existsSync(yamlPath) ? readFileSync(yamlPath, "utf8") : null;
  if (paidFiles.length === 0 && (original === null || !PAID.test(original))) {
    return { yaml: null, files: [], names: [] };
  }
  const yaml = original === null ? { text: null, names: [], left: 0 } : stripCaseYaml(original, parse);
  if (yaml.left === null) {
    yaml.left = parse([original])[0]?.graders?.length ?? 0;
  }
  if (yaml.left + files.length - paidFiles.length === 0) {
    return null;
  }
  return {
    yaml: yaml.text === original ? null : yaml.text,
    files: paidFiles,
    names: [...paidFiles.map((name) => name.slice(0, -3)), ...yaml.names],
  };
}

/**
 * Left-out case dirs that a kept case's shell scripts reach through a `../` path, followed transitively.
 * Each is staged without its case files, so its scripts run while it is no case of the staged suite.
 */
export function supportDirs(keptDirs, leftOut) {
  const found = [];
  const queue = [...keptDirs];
  while (queue.length > 0) {
    const dir = queue.shift();
    const scripts = readdirSync(dir, { withFileTypes: true }).filter((entry) => entry.isFile() && entry.name.endsWith(".sh"));
    for (const script of scripts) {
      for (const match of readFileSync(join(dir, script.name), "utf8").matchAll(SIBLING)) {
        const target = join(dir, match[1], match[2]);
        const sibling = [...leftOut].find((other) => target === other || target.startsWith(other + sep));
        if (sibling !== undefined && !found.includes(sibling)) {
          found.push(sibling);
          queue.push(sibling);
        }
      }
    }
  }
  return found.sort((a, b) => a.localeCompare(b));
}

function caseNames(caseDirs) {
  const withYaml = caseDirs.filter((dir) => existsSync(join(dir, "case.yaml")));
  const texts = withYaml.map((dir) => readFileSync(join(dir, "case.yaml"), "utf8").trimStart());
  const docs = texts.length ? parseYaml(texts.map((text) => (text.startsWith("---") ? text.slice(3) : text))) : [];
  const named = new Map(withYaml.map((dir, i) => [dir, docs[i]?.name]));
  return caseDirs.map((dir) => {
    const name = named.get(dir);
    return typeof name === "string" && name !== "" ? name : basename(dir);
  });
}

function parseCaseList(raw) {
  const items = [...new Set(String(raw ?? "").trim().split(/\s+/).filter(Boolean))];
  const bad = items.find((item) => !NAME.test(item));
  if (bad !== undefined) {
    throw new Error(`case name ${JSON.stringify(bad)} is not a valid name`);
  }
  return items.length ? items : null;
}

function partitionSelectedCases(allCases, selected) {
  if (selected === null) return { chosenCases: allCases, excluded: [] };
  const wanted = new Set(selected);
  const matched = new Set();
  const names = caseNames(allCases);
  const chosenCases = [];
  const excluded = [];
  for (let i = 0; i < allCases.length; i++) {
    if (wanted.has(names[i])) {
      matched.add(names[i]);
      chosenCases.push(allCases[i]);
    } else {
      excluded.push(allCases[i]);
    }
  }
  const missing = selected.filter((item) => !matched.has(item));
  if (missing.length > 0) {
    throw new Error(`unknown case${missing.length === 1 ? "" : "s"}: ${missing.join(", ")}`);
  }
  return { chosenCases, excluded };
}

function ungrantedReason(need) {
  const graded = need.graded.filter((tool) => !need.skill || tool !== "Bash");
  const explained = new Set([...(need.skill ? ["Bash"] : []), ...graded]);
  const declared = need.declared.filter((tool) => !explained.has(tool));
  return [
    ...(need.skill ? [`skills/${need.skill}/SKILL.md has a pre-computed line, which loads only with Bash`] : []),
    ...(graded.length ? [`a tool_used grader needs ${graded.join(", ")}`] : []),
    ...(declared.length ? [`allowed_tools declares ${declared.join(", ")}`] : []),
  ].join(", and ");
}

function parsedTexts(caseDir) {
  try {
    const text = readFileSync(join(caseDir, "case.yaml"), "utf8");
    const { shape, stripped } = cutPaidGraders(text);
    if (stripped !== null) return [text, stripped];
    return shape === null && existsSync(join(caseDir, "graders")) ? [text] : [];
  } catch {
    return [];
  }
}

function batchedParse(caseDirs) {
  const texts = [...new Set(caseDirs.flatMap(parsedTexts))];
  if (texts.length === 0) return parseYaml;
  try {
    const docs = parseYaml(texts);
    const parsed = new Map(texts.map((text, i) => [text, docs[i]]));
    return (wanted) => (wanted.every((text) => parsed.has(text)) ? wanted.map((text) => parsed.get(text)) : parseYaml(wanted));
  } catch {
    return parseYaml;
  }
}

function planSelectedCases({ evalDir, chosenCases, needs, keepJudged, warn }) {
  const kept = [];
  const dropped = [];
  const stripped = {};
  const ungranted = {};
  const plans = new Map();
  const parse = keepJudged ? parseYaml : batchedParse(chosenCases.filter((_, index) => !needs[index]?.tools.length));
  for (const [index, caseDir] of chosenCases.entries()) {
    const path = casePath(evalDir, caseDir);
    const need = needs[index];
    if (need?.tools.length) {
      warn(`deterministic-suite: ${path} dropped: ${ungrantedReason(need)}, which a run with no --allow-tools grant never offers, so the case cannot pass`);
      ungranted[path] = need.tools;
      dropped.push(path);
      continue;
    }
    if (keepJudged) {
      kept.push(path);
      continue;
    }
    let plan = null;
    try {
      plan = planCase(caseDir, parse);
    } catch (error) {
      warn(`deterministic-suite: ${path} dropped: ${error.message}`);
    }
    if (plan === null) {
      dropped.push(path);
      continue;
    }
    kept.push(path);
    if (plan.names.length > 0) {
      stripped[path] = plan.names;
      plans.set(path, plan);
    }
  }
  return { kept, dropped, stripped, ungranted, plans };
}

function applyStrippedPlans(out, plans) {
  for (const [path, plan] of plans) {
    const copy = join(out, path);
    if (plan.yaml !== null) writeFileSync(join(copy, "case.yaml"), plan.yaml);
    for (const file of plan.files) rmSync(join(copy, "graders", file));
    for (const grader of plan.names) rmSync(join(copy, "samples", `${grader}.json`), { force: true });
  }
}

export function deterministicSuite(pluginDir, outName, warnOrOptions = {}) {
  const options = typeof warnOrOptions === "function" ? { warn: warnOrOptions } : warnOrOptions;
  const warn = options.warn ?? ((line) => console.error(line));
  const keepJudged = Boolean(options.keepJudged);
  const readOnly = Boolean(options.readOnly);
  const selected = parseCaseList(options.cases);
  const name = options.from ?? evalDirOf(pluginDir);
  const evalDir = join(pluginDir, name);
  const out = join(pluginDir, outName);
  const { chosenCases, excluded } = partitionSelectedCases(findCases(evalDir), selected);
  const needs = readOnly ? ungrantedTools(chosenCases, pluginDir) : [];
  const { kept, dropped, stripped, ungranted, plans } = planSelectedCases({ evalDir, chosenCases, needs, keepJudged, warn });
  const left = new Set([...excluded, ...dropped.map((path) => join(evalDir, path))]);
  const support = supportDirs(kept.map((path) => join(evalDir, path)), left);
  const skip = new Set([join(evalDir, "results"), ...[...left].filter((dir) => !support.includes(dir))]);
  const caseFiles = new Set(support.flatMap((dir) => CASE_ONLY_FILES.map((file) => join(dir, file))));
  rmSync(out, { recursive: true, force: true });
  cpSync(evalDir, out, { recursive: true, filter: (source) => !skip.has(source) && !caseFiles.has(source) });
  const staged = findCases(out).map((dir) => casePath(out, dir));
  if (staged.length !== kept.length || !staged.every((stagedName) => kept.includes(stagedName))) {
    rmSync(out, { recursive: true, force: true });
    throw new Error(`the staged cases (${staged.join(", ")}) are not the kept ones; a support dir may hold a nested case`);
  }
  applyStrippedPlans(out, plans);
  const result = { evalDir: name, kept, dropped, stripped };
  if (support.length > 0) result.support = support.map((dir) => casePath(evalDir, dir));
  if (readOnly) result.ungranted = ungranted;
  if (selected !== null) result.selected = selected;
  return result;
}

function consumeSuiteCliFlag(argv, i, state) {
  const arg = argv[i];
  if (arg === "--cases") {
    if (state.cases !== null || i + 1 >= argv.length) return -1;
    state.cases = argv[i + 1];
    return i + 1;
  }
  if (arg === "--from") {
    if (state.from !== null || !NAME.test(argv[i + 1] ?? "")) return -1;
    state.from = argv[i + 1];
    return i + 1;
  }
  if (arg === "--keep-judged") {
    state.keepJudged = true;
    return i;
  }
  if (arg === "--read-only") {
    state.readOnly = true;
    return i;
  }
  if (arg.startsWith("-")) return -1;
  state.positional.push(arg);
  return i;
}

function parseSuiteCliArgs(argv) {
  const state = { positional: [], cases: null, from: null, keepJudged: false, readOnly: false };
  for (let i = 0; i < argv.length; i++) {
    i = consumeSuiteCliFlag(argv, i, state);
    if (i === -1) return null;
  }
  return state;
}

export function main(argv = process.argv.slice(2)) {
  const parsed = parseSuiteCliArgs(argv);
  if (!parsed || parsed.positional.length !== 2 || !NAME.test(parsed.positional[1] ?? "")) {
    console.error(USAGE);
    return 2;
  }
  const [pluginDir, outName] = parsed.positional;
  const { cases, from, keepJudged, readOnly } = parsed;
  const name = from ?? evalDirOf(pluginDir);
  const evalDir = join(pluginDir, name);
  if (!existsSync(evalDir) || !statSync(evalDir).isDirectory()) {
    console.error(`deterministic-suite: ${evalDir} is not a directory`);
    return 2;
  }
  if (name === outName) {
    console.error("deterministic-suite: the output would replace the eval dir");
    return 2;
  }
  try {
    console.log(JSON.stringify(deterministicSuite(pluginDir, outName, { cases, from, keepJudged, readOnly })));
  } catch (error) {
    console.error(`deterministic-suite: ${error.message}`);
    return 2;
  }
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(realpathSync(process.argv[1])).href) {
  process.exitCode = main();
}
