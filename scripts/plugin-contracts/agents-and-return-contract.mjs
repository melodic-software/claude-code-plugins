import { existsSync } from "node:fs";
import { join } from "node:path";

import { disablesModelInvocation, emptyResult, frontmatterOf } from "./context.mjs";

const SKILLS_ENTRY_MALFORMED = "`skills:` must be a YAML list of skill names";
const RETURN_CONTRACT_LEAF = "report";
const RETURN_CONTRACT_FILES = Object.freeze(["SKILL.md", join("evals", "evals.json")]);
const RETURN_CONTRACT_COPIES = Object.freeze(["implementation", "plugin-quality"]);

function parseFrontmatterSkillsList(body) {
  const blockList = body.match(/^skills:[ \t]*\r?\n((?:[ \t]+-[ \t]*\S.*\r?\n?)+)/m);
  if (blockList) {
    return {
      malformed: false,
      entries: blockList[1]
        .split(/\r?\n/)
        .map((line) => line.replace(/^[ \t]+-[ \t]*/, "").trim())
        .filter((value) => value.length > 0),
    };
  }
  const flowList = body.match(/^skills:[ \t]*\[([^\]]*)\]/m);
  if (flowList) {
    return {
      malformed: false,
      entries: flowList[1]
        .split(",")
        .map((value) => value.trim())
        .filter((value) => value.length > 0),
    };
  }
  return { malformed: /^skills:/m.test(body), entries: [] };
}

function validatePreloadedSkillEntry(ctx, filePath, ownPlugin, raw, fail) {
  const entry = raw.replace(/^["']|["']$/g, "");
  const colon = entry.indexOf(":");
  const targetPlugin = colon === -1 ? ownPlugin : entry.slice(0, colon);
  const targetSkill = colon === -1 ? entry : entry.slice(colon + 1);
  const target = join(ctx.pluginRoot, targetPlugin, "skills", targetSkill, "SKILL.md");
  if (!targetSkill || !ctx.pluginFileSet.has(target)) {
    fail(
      filePath,
      `\`skills:\` entry ${entry} resolves to no SKILL.md (looked for plugins/${targetPlugin}/skills/${targetSkill}/SKILL.md)`,
    );
    return;
  }
  const targetFrontmatter = frontmatterOf(ctx.read(target));
  if (targetFrontmatter !== undefined && disablesModelInvocation(targetFrontmatter)) {
    fail(
      filePath,
      `\`skills:\` entry ${entry} targets a \`disable-model-invocation: true\` skill, which cannot be preloaded`,
    );
  }
}

function checkAgentPreloadedSkills(ctx, fail) {
  for (const filePath of ctx.pluginFiles) {
    const parts = ctx.pluginPathParts(filePath);
    if (parts.length !== 3 || parts[1] !== "agents" || !parts[2].endsWith(".md")) continue;
    const body = frontmatterOf(ctx.read(filePath));
    if (body === undefined) continue;
    const { malformed, entries } = parseFrontmatterSkillsList(body);
    if (malformed) {
      fail(filePath, SKILLS_ENTRY_MALFORMED);
      continue;
    }
    for (const raw of entries) {
      validatePreloadedSkillEntry(ctx, filePath, parts[0], raw, fail);
    }
  }
}

function checkReturnContractCopies(ctx, fail) {
  for (const file of RETURN_CONTRACT_FILES) {
    const canonicalPath = join(ctx.pluginRoot, "discovery", "skills", RETURN_CONTRACT_LEAF, file);
    const canonicalRel = `plugins/discovery/skills/${RETURN_CONTRACT_LEAF}/${file.replace(/\\/g, "/")}`;
    if (!existsSync(canonicalPath)) {
      fail(canonicalPath, "the canonical return contract is required");
      continue;
    }
    const canonical = ctx.read(canonicalPath);
    for (const plugin of RETURN_CONTRACT_COPIES) {
      const copyPath = join(ctx.pluginRoot, plugin, "skills", RETURN_CONTRACT_LEAF, file);
      if (!existsSync(copyPath)) {
        fail(copyPath, `every preloading plugin must ship the return contract (${canonicalRel})`);
        continue;
      }
      if (ctx.read(copyPath) !== canonical) {
        fail(copyPath, `must remain byte-identical to ${canonicalRel}`);
      }
    }
  }
}

function validateAgentModelLine(filePath, modelLines, fail) {
  if (modelLines.length > 1) {
    fail(filePath, "model: appears more than once in frontmatter; keep one model line");
    return;
  }
  const rest = modelLines[0]?.slice("model:".length) ?? "";
  const [, dq, sq, bare, comment = ""] = /^[ \t]*(?:"([^"]*)"|'([^']*)'|(\S+))?(.*)$/.exec(rest);
  const value = dq ?? sq ?? bare ?? "";
  const malformed =
    (rest !== "" && !/^[ \t]/.test(rest)) ||
    (bare !== undefined && /^[|>"'[\]{}&*!%@`]|#/.test(bare)) ||
    !/^(?:\s*|\s+#.*)$/.test(comment);
  if (malformed) {
    fail(
      filePath,
      "model: line is malformed; write `model: <value>` on one line, with whitespace after the colon and before any # comment",
    );
  } else if (!value || (bare !== undefined && /^(?:null|~)$/i.test(bare))) {
    fail(filePath, "agent definitions must name a model in frontmatter (model: <alias or id>)");
  } else if (value.toLowerCase() === "inherit" && !/#\s*reason:\s*\S/.test(comment)) {
    fail(filePath, "model: inherit needs a trailing `# reason: <why>` comment on the same line");
  }
}

function checkAgentModelFrontmatter(ctx, fail) {
  for (const filePath of ctx.pluginFiles) {
    const parts = ctx.pluginPathParts(filePath);
    if (parts.length < 3 || parts[1] !== "agents" || !filePath.endsWith(".md")) continue;
    const lines = ctx
      .read(filePath)
      .replace(/^\ufeff/, "")
      .split(/\r?\n/);
    const close = lines[0] === "---" ? lines.indexOf("---", 1) : -1;
    const frontmatter = close === -1 ? [] : lines.slice(1, close);
    const modelLines = frontmatter.filter((line) => line.startsWith("model:"));
    validateAgentModelLine(filePath, modelLines, fail);
  }
}

export function checkAgentsAndReturnContract(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));
  checkAgentPreloadedSkills(ctx, fail);
  checkReturnContractCopies(ctx, fail);
  checkAgentModelFrontmatter(ctx, fail);
  return result;
}
