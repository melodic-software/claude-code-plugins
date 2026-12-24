import { existsSync } from "node:fs";
import { join, relative, sep } from "node:path";

import {
  compareShrinkOnlyBaseline,
  emptyResult,
  frontmatterOf,
  frontmatterScalar,
} from "./context.mjs";

export const SKILL_DESCRIPTION_MAX = 1024;
export const MAX_SKILL_DESCRIPTION_CHARS = 300;
const SKILL_DESCRIPTION_BASELINE = "scripts/skill-description-baseline.txt";

export function parseSkillDescriptionBaseline(text, onError) {
  const baseline = new Map();
  for (const raw of text.split(/\r?\n/)) {
    const row = raw.replace(/(?:^|\s+)#.*$/, "").trim();
    if (!row) continue;
    const match = /^(\S+)\s+([1-9][0-9]*)$/.exec(row);
    if (!match) {
      onError?.(`${SKILL_DESCRIPTION_BASELINE}: malformed row, want \`<path> <chars>\`: ${raw}`);
      continue;
    }
    const rel = match[1];
    const allowed = Number(match[2]);
    if (baseline.has(rel)) {
      onError?.(`${SKILL_DESCRIPTION_BASELINE}: duplicate row for ${rel}`);
      continue;
    }
    if (allowed <= MAX_SKILL_DESCRIPTION_CHARS) {
      onError?.(
        `${SKILL_DESCRIPTION_BASELINE}: invalid ceiling for ${rel}: ${allowed} is not over the ${MAX_SKILL_DESCRIPTION_CHARS}-character ceiling; remove the row`,
      );
      continue;
    }
    if (allowed > SKILL_DESCRIPTION_MAX) {
      onError?.(
        `${SKILL_DESCRIPTION_BASELINE}: invalid ceiling for ${rel}: ${allowed} exceeds the ${SKILL_DESCRIPTION_MAX} maximum`,
      );
      continue;
    }
    baseline.set(rel, allowed);
  }
  return baseline;
}

function checkSkillDescriptionLimits({
  filePath,
  rel,
  length,
  isTopLevelSkill,
  skillDescriptionBaseline,
  fail,
}) {
  if (length === 0) fail(filePath, "skill description must not be empty");
  if (length > SKILL_DESCRIPTION_MAX) {
    fail(
      filePath,
      `skill description is ${length} characters, over the ${SKILL_DESCRIPTION_MAX} maximum`,
    );
  } else if (isTopLevelSkill && length > MAX_SKILL_DESCRIPTION_CHARS) {
    const allowed = skillDescriptionBaseline.get(rel);
    if (allowed === undefined) {
      fail(
        filePath,
        `skill description is ${length} characters, over the ${MAX_SKILL_DESCRIPTION_CHARS}-character ceiling`,
      );
    } else if (length > allowed) {
      fail(
        filePath,
        `skill description is ${length} characters, over its baselined ceiling of ${allowed} in ${SKILL_DESCRIPTION_BASELINE} (target <= ${MAX_SKILL_DESCRIPTION_CHARS})`,
      );
    }
  }
}

function checkSingleSkillFile({
  ctx,
  filePath,
  parts,
  skillDescriptionBaseline,
  topLevelSkillLengths,
  fail,
}) {
  const frontmatter = frontmatterOf(ctx.read(filePath));
  if (frontmatter === undefined) {
    fail(
      filePath,
      "a file named SKILL.md must start with YAML frontmatter (claude.ai reads it as a skill)",
    );
    return;
  }
  const description = frontmatterScalar(frontmatter, "description") ?? "";
  const length = [...description].length;
  const isTopLevelSkill = parts.length === 4;
  const rel = relative(ctx.root, filePath).split(sep).join("/");
  if (isTopLevelSkill) topLevelSkillLengths.set(rel, length);
  checkSkillDescriptionLimits({
    filePath,
    rel,
    length,
    isTopLevelSkill,
    skillDescriptionBaseline,
    fail,
  });
  if (/[<>]/.test(description)) {
    fail(filePath, "skill description must not contain < or > (XML tags)");
  }
  const name = frontmatterScalar(frontmatter, "name");
  if (name !== undefined && (!/^[a-z0-9-]{1,64}$/.test(name) || /anthropic|claude/.test(name))) {
    fail(
      filePath,
      `skill name "${name}" must be 1-64 lowercase letters, digits and hyphens without "anthropic" or "claude"`,
    );
  }
}

function checkStaleSkillDescriptionBaseline(
  skillDescriptionBaseline,
  topLevelSkillLengths,
  failures,
) {
  for (const [rel, allowed] of skillDescriptionBaseline) {
    const length = topLevelSkillLengths.get(rel);
    const stale = `${SKILL_DESCRIPTION_BASELINE}: stale row for ${rel}:`;
    if (length === undefined) {
      failures.push(`${stale} no skill exists at that path now; remove the row`);
    } else if (length <= MAX_SKILL_DESCRIPTION_CHARS) {
      failures.push(
        `${stale} description is ${length} characters (${MAX_SKILL_DESCRIPTION_CHARS} or fewer now); remove the row`,
      );
    } else if (length < allowed) {
      failures.push(
        `${stale} description is ${length} characters, below its recorded ceiling of ${allowed}; lower the row to ${length}`,
      );
    }
  }
}

export function checkSkillDescriptions(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));

  const skillDescriptionBaselinePath = join(ctx.root, SKILL_DESCRIPTION_BASELINE);
  const skillDescriptionBaseline = existsSync(skillDescriptionBaselinePath)
    ? parseSkillDescriptionBaseline(ctx.read(skillDescriptionBaselinePath), (msg) =>
        result.failures.push(msg),
      )
    : new Map();

  const shrinkCheck = compareShrinkOnlyBaseline({
    baselinePath: SKILL_DESCRIPTION_BASELINE,
    currentEntries: skillDescriptionBaseline,
    base: ctx.base,
    parseBase: (baseText) => parseSkillDescriptionBaseline(baseText),
    compareEntry: (rel, allowed, baseCeilings, baseRefLabel) => {
      const baseAllowed = baseCeilings.get(rel);
      if (baseAllowed === undefined) {
        return `${SKILL_DESCRIPTION_BASELINE}: row ${rel} ${allowed} is not in the base copy at ${baseRefLabel}; the baseline only shrinks, so shorten the description to ${MAX_SKILL_DESCRIPTION_CHARS} characters or fewer instead`;
      }
      if (allowed > baseAllowed) {
        return `${SKILL_DESCRIPTION_BASELINE}: row ${rel} raised from ${baseAllowed} to ${allowed} since ${baseRefLabel}; the baseline only shrinks, so shorten the description instead`;
      }
      return null;
    },
  });
  result.notices.push(...shrinkCheck.notices);
  result.failures.push(...shrinkCheck.failures);

  const topLevelSkillLengths = new Map();
  for (const filePath of ctx.pluginFiles) {
    const parts = ctx.pluginPathParts(filePath);
    if (parts[1] !== "skills" || parts.at(-1).toLowerCase() !== "skill.md") continue;
    checkSingleSkillFile({
      ctx,
      filePath,
      parts,
      skillDescriptionBaseline,
      topLevelSkillLengths,
      fail,
    });
  }

  checkStaleSkillDescriptionBaseline(
    skillDescriptionBaseline,
    topLevelSkillLengths,
    result.failures,
  );
  return result;
}
