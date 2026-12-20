#!/usr/bin/env node
import { readFileSync, realpathSync } from "node:fs";
import { basename, join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";
import { findCases, runValidator } from "./deterministic-suite.mjs";

const USAGE = "usage: suite-grant.mjs [--case <glob>] [--tags <tags>] [--grant <tools>] [--env-scrub true|false] [--dispatcher <login>] < suites (<plugin-dir>\\t<eval-dir> lines)";
const DECLARED = `
import importlib.util, json, os, sys
spec = importlib.util.spec_from_file_location("validate_cases", sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
def declared(case_dir):
    fields = {}
    path = os.path.join(case_dir, "case.yaml")
    if os.path.isfile(path):
        text = module.read_text(path).lstrip()
        data = module.parse_yaml(text[3:] if text.startswith("---") else text)
        if isinstance(data, dict):
            fields.update({key: data[key] for key in ("name", "tags") if key in data})
            execution = data.get("execution")
            if isinstance(execution, dict) and "allowed_tools" in execution:
                fields["allowed_tools"] = execution["allowed_tools"]
    path = os.path.join(case_dir, "prompt.md")
    if os.path.isfile(path):
        block = module.split_frontmatter(module.read_text(path))
        data = module.parse_yaml(block) if block is not None else None
        if isinstance(data, dict):
            fields.update({key: data[key] for key in ("name", "allowed_tools") if key in data})
            if isinstance(data.get("tags"), list):
                fields["tags"] = data["tags"] + (fields["tags"] if isinstance(fields.get("tags"), list) else [])
    return fields
dirs = json.load(sys.stdin)
print(json.dumps({"readOnly": sorted(module.READ_ONLY_TOOLS), "cases": [declared(d) for d in dirs]}))
`;

const strings = (value) => (Array.isArray(value) ? value.map(String) : []);

/**
 * Each case dir's name, tags and declared allowed_tools, with prompt.md frontmatter overriding
 * case.yaml's name and allowed_tools and joining its tags, as the validator does, plus the
 * validator's READ_ONLY_TOOLS.
 */
export function declaredCases(caseDirs) {
  const { readOnly, cases } = runValidator(DECLARED, caseDirs);
  return {
    readOnly: new Set(readOnly),
    cases: cases.map((fields, index) => ({
      name: typeof fields.name === "string" && fields.name !== "" ? fields.name : basename(caseDirs[index]),
      tags: strings(fields.tags),
      tools: strings(fields.allowed_tools),
    })),
  };
}

function parseGlobTokens(glob) {
  const tokens = [];
  for (let i = 0; i < glob.length; i++) {
    const char = glob[i];
    const close = char === "[" ? glob.indexOf("]", i + 2) : -1;
    if (char === "*") {
      tokens.push({ kind: "star" });
    } else if (char === "?") {
      tokens.push({ kind: "any" });
    } else if (close !== -1) {
      const body = glob.slice(i + 1, close);
      const negate = body.startsWith("!");
      tokens.push({ kind: "class", negate, spec: negate ? body.slice(1) : body });
      i = close;
    } else {
      tokens.push({ kind: "literal", char });
    }
  }
  return tokens;
}

function matchesCharClass(spec, char) {
  for (let i = 0; i < spec.length; i++) {
    if (i + 2 < spec.length && spec[i + 1] === "-") {
      if (char >= spec[i] && char <= spec[i + 2]) return true;
      i += 2;
    } else if (char === spec[i]) {
      return true;
    }
  }
  return false;
}

function matchesGlobToken(token, char) {
  if (token.kind === "any") return true;
  if (token.kind === "literal") return char === token.char;
  if (token.kind === "class") return token.negate ? !matchesCharClass(token.spec, char) : matchesCharClass(token.spec, char);
  return false;
}

function matchesGlobTokens(tokens, value) {
  let ti = 0;
  let vi = 0;
  let starTi = -1;
  let starVi = 0;
  while (vi < value.length) {
    if (ti < tokens.length && tokens[ti].kind === "star") {
      starTi = ti;
      starVi = vi;
      ti += 1;
    } else if (ti < tokens.length && matchesGlobToken(tokens[ti], value[vi])) {
      ti += 1;
      vi += 1;
    } else if (starTi !== -1) {
      starVi += 1;
      vi = starVi;
      ti = starTi + 1;
    } else {
      return false;
    }
  }
  while (ti < tokens.length && tokens[ti].kind === "star") ti += 1;
  return ti === tokens.length;
}

export function globRegex(glob) {
  const tokens = parseGlobTokens(String(glob));
  return { test: (value) => matchesGlobTokens(tokens, String(value)) };
}

/** The cases a run with this `--case` glob and `--tag` list selects. */
export function selectCases(cases, { caseGlob = "", tags = [] } = {}) {
  const name = caseGlob ? globRegex(caseGlob) : null;
  const wanted = new Set(tags);
  return cases.filter((item) => (!name || name.test(item.name)) && (wanted.size === 0 || item.tags.some((tag) => wanted.has(tag))));
}

const bareName = (tool) => tool.replace(/\(.*$/s, "");

/** A grant covers a declared tool when it names it exactly or names its bare tool (`Bash` covers `Bash(git:*)`). */
export const covers = (grant, tool) => grant.includes(tool) || grant.includes(bareName(tool));

/**
 * The selected cases' declared tools outside the read-only set, plus any `given` tools, and each
 * case whose declared tools a non-empty `given` leaves out. A mocked MCP tool needs no grant, so
 * an `mcp__` tool is granted but never required of `given`.
 */
export function suiteGrant(selected, readOnly, given = []) {
  const declared = (item) => item.tools.filter((tool) => !readOnly.has(tool));
  const derived = [...new Set(selected.flatMap(declared))].sort();
  const grant = [...new Set([...given, ...derived])];
  if (given.length === 0) {
    return { grant, missing: [] };
  }
  const missing = selected
    .map((item) => ({
      case: item.name,
      tools: declared(item).filter((tool) => !tool.startsWith("mcp__") && !covers(given, tool)),
    }))
    .filter((item) => item.tools.length > 0);
  return { grant, missing };
}

const SHELLS = new Set(["Bash", "PowerShell"]);

const shellsIn = (tools) => [...new Set(tools.map(bareName).filter((tool) => SHELLS.has(tool)))];

/**
 * Each selected case tagged `<suite>-no-shell` that this grant hands a shell tool, or that declares
 * one itself (`own`). A grant reaches every case in the run, so such a case runs only in a dispatch
 * of its own tag, and one that declares a shell contradicts its tag and runs in none.
 */
export function shellConflicts(selected, grant) {
  const shells = shellsIn(grant);
  return selected
    .map((item) => ({ case: item.name, tag: item.tags.find((tag) => tag.endsWith("-no-shell")), shells, own: shellsIn(item.tools) }))
    .filter((item) => item.tag !== undefined && (item.shells.length > 0 || item.own.length > 0));
}

export function parseGrant(raw) {
  return String(raw ?? "")
    .split(",")
    .map((tool) => tool.trim())
    .filter(Boolean);
}

function parseGrantCliOptions(argv) {
  const options = { "--case": "", "--tags": "", "--grant": "", "--env-scrub": "true", "--dispatcher": "" };
  for (let i = 0; i < argv.length; i += 2) {
    if (!Object.hasOwn(options, argv[i]) || i + 1 >= argv.length) return null;
    options[argv[i]] = argv[i + 1];
  }
  return options;
}

function reportGrantErrors({ missing, conflicts, error }) {
  const contradictory = new Set(conflicts.filter((item) => item.own.length > 0).map((item) => item.case));
  for (const item of missing.filter((entry) => !contradictory.has(entry.case))) {
    error(`::error::allow-tools leaves out tools case ${item.case} declares in allowed_tools: ${item.tools.join(", ")}; leave allow-tools empty to grant every selected case's tools, or add these`);
  }
  for (const item of conflicts) {
    if (item.own.length > 0) {
      error(`::error::case ${item.case} carries the ${item.tag} tag but declares ${item.own.join(", ")} in its own allowed_tools, so no dispatch can run it; drop the tool or the tag from the case`);
    } else {
      error(`::error::case ${item.case} carries the ${item.tag} tag, so it must run with no shell tool, but this run grants ${item.shells.join(", ")} to every case; dispatch it alone with tag ${item.tag} and no shell in allow-tools`);
    }
  }
  return missing.length > 0 || conflicts.length > 0;
}

export function main(argv = process.argv.slice(2), stdin = () => readFileSync(0, "utf8"), log = console.log, error = console.error) {
  const options = parseGrantCliOptions(argv);
  if (!options) {
    error(USAGE);
    return 2;
  }
  const caseDirs = stdin()
    .split("\n")
    .filter((line) => line.trim() !== "")
    .flatMap((line) => {
      const [dir, evalDir] = line.split("\t");
      return findCases(join(dir, evalDir));
    });
  let declared;
  try {
    declared = declaredCases(caseDirs);
  } catch (cause) {
    error(`::error::suite-grant: the case files could not be read: ${cause.message}`);
    return 2;
  }
  const selected = selectCases(declared.cases, {
    caseGlob: options["--case"].trim(),
    tags: options["--tags"].trim().split(/\s+/).filter(Boolean),
  });
  const given = parseGrant(options["--grant"]);
  const { grant, missing } = suiteGrant(selected, declared.readOnly, given);
  if (options["--env-scrub"] !== "true") {
    if (given.length === 0 && grant.some((tool) => bareName(tool) === "Bash")) {
      error("::error::env-scrub is off, so Bash subprocesses can read the Claude credentials; name the tools in allow-tools instead of granting the cases' declared Bash");
      return 1;
    }
    error(`::warning::CLAUDE_CODE_SUBPROCESS_ENV_SCRUB is off for this run; Bash subprocesses can see the Claude credentials. Dispatched by ${options["--dispatcher"]}.`);
  }
  if (reportGrantErrors({ missing, conflicts: shellConflicts(selected, grant), error })) return 1;
  const bad = grant.find((tool) => /[,\n]/.test(tool) || tool.startsWith("-"));
  if (bad !== undefined) {
    error(`::error::suite-grant: the tool ${JSON.stringify(bad)} holds a comma or newline or starts with -`);
    return 1;
  }
  log(grant.join(","));
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(realpathSync(process.argv[1])).href) {
  process.exitCode = main();
}
