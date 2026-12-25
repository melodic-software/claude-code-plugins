import { afterFrontmatter, emptyResult, frontmatterOf } from "./context.mjs";

const ARGUMENTS_DOC = "plugins/playbooks/skills/skill-authoring/SKILL.md (Arguments)";
const ARGUMENT_HINT_DOC = "scripts/plugin-contracts/argument-hint.mjs";
const ARGUMENT_HINT_BUDGET = 100;

const PLACEHOLDER_SLOTS = new Set(["action", "actions", "mode", "modes", "option", "options"]);

function backslashesBefore(text, index) {
  let count = 0;
  for (let i = index - 1; i >= 0 && text[i] === "\\"; i -= 1) count += 1;
  return count;
}

export function firstUnescaped(text, pattern) {
  const re = new RegExp(pattern, "g");
  for (const match of text.matchAll(re)) {
    if (backslashesBefore(text, match.index) !== 1) return match[0];
  }
  return null;
}

export function admitsArguments(frontmatter, body) {
  if (/^arguments\s*:/m.test(frontmatter)) return true;
  const hint = /^argument-hint:[ \t]*(.*)$/m.exec(frontmatter);
  if (hint) {
    const raw = hint[1].trim();
    if (raw !== "" && raw !== '""' && raw !== "''") return true;
  }
  return firstUnescaped(body, "\\$ARGUMENTS\\b") !== null;
}

function splitArgumentHintTopLevel(value) {
  let depth = 0;
  let outside = "";
  let topLevel = "";
  for (const ch of value) {
    if (ch === "[" || ch === "<") {
      if (depth === 0) topLevel += " \u0000 ";
      depth += 1;
    } else if ((ch === "]" || ch === ">") && depth > 0) {
      depth -= 1;
    } else if (depth === 0) {
      outside += ch;
      topLevel += ch;
    }
  }
  return { outside, topLevel };
}

function hasUnbalancedBrackets(value) {
  const stack = [];
  for (const ch of value) {
    if (ch === "[" || ch === "<") {
      stack.push(ch);
    } else if (ch === "]") {
      if (stack.pop() !== "[") return true;
    } else if (ch === ">") {
      if (stack.pop() !== "<") return true;
    }
  }
  return stack.length > 0;
}

function hasArgumentHintProse(value, outside, topLevel) {
  const bare = outside.replace(/\.\.\.|…/g, "");
  const tokens = topLevel
    .replace(/\.\.\.|…/g, " ")
    .split(/\s+/)
    .filter(Boolean);
  const wordAfterSlotOrWord = tokens.some(
    (token, i) =>
      i > 0 && token !== "\u0000" && !token.startsWith("-") && !tokens[i - 1].startsWith("-"),
  );
  return (
    /[()]|:\s/.test(value) ||
    /[.,;]/.test(bare) ||
    /(?:^|\s)(?:or|and)(?:\s|$)/i.test(bare) ||
    wordAfterSlotOrWord
  );
}

export function argumentHintProblems(value) {
  const problems = [];
  if (/^[|>]/.test(value)) problems.push("block scalar");
  if (value.includes(String.fromCodePoint(0x2014))) problems.push("em dash");
  if (value.includes("Default:")) problems.push("Default: prose");
  if (/\s\||\|\s/.test(value)) problems.push("spaced pipe");
  if (/…(?![\]>])/.test(value)) problems.push("… not closing a shortened set");
  if (hasUnbalancedBrackets(value)) problems.push("unbalanced brackets");
  const { outside, topLevel } = splitArgumentHintTopLevel(value);
  if (outside.includes("|")) problems.push("alternatives outside [] or <>");
  const slotWords = value
    .split(/[\s|[\]]+/)
    .filter((token) => !/^--[a-z]/i.test(token))
    .map((token) => token.replace(/\.\.\.|…|[<>-]/g, "").toLowerCase());
  if (slotWords.some((word) => PLACEHOLDER_SLOTS.has(word))) {
    problems.push("placeholder slot instead of the written-out set");
  }
  if (hasArgumentHintProse(value, outside, topLevel)) {
    problems.push("prose outside the grammar");
  }
  return problems;
}

export function argumentsLineSpan(text) {
  let fence = null;
  for (const line of text.split(/\r?\n/)) {
    const marker = /^ {0,3}(`{3,}|~{3,})/.exec(line)?.[1];
    if (fence) {
      if (
        marker &&
        marker[0] === fence[0] &&
        marker.length >= fence.length &&
        line.trim() === marker
      ) {
        fence = null;
      }
    } else if (marker) {
      fence = marker;
    } else if (line.startsWith("**Arguments.**")) {
      return /`([^`]+)`/.exec(line)?.[1] ?? "";
    }
  }
  return null;
}

function checkSkillArgumentHint(ctx, filePath, fail, warn) {
  const content = ctx.read(filePath);
  const frontmatter = frontmatterOf(content) ?? "";
  const hint = /^argument-hint:[ \t]*(.*)$/m.exec(frontmatter);
  if (!hint) return;
  const raw = hint[1].trim();
  const quoted = /^(["'])(.*?)\1\s*(?:#.*)?$/.exec(raw);
  const value = quoted ? quoted[2] : raw.replace(/(?:^|\s+)#.*$/, "");
  if (value.trim() === "") {
    fail(
      filePath,
      `argument-hint must be omitted when a skill takes no arguments, never declared empty (${ARGUMENT_HINT_DOC})`,
    );
    return;
  }
  const length = [...value].length;
  if (length > ARGUMENT_HINT_BUDGET) {
    warn(
      filePath,
      `argument-hint is ${length} characters, over the ${ARGUMENT_HINT_BUDGET}-character budget (${ARGUMENT_HINT_DOC})`,
    );
  }
  for (const problem of argumentHintProblems(value)) {
    warn(filePath, `argument-hint is malformed: ${problem} (${ARGUMENT_HINT_DOC})`);
  }
  const span = argumentsLineSpan(afterFrontmatter(content));
  if (span !== null && span !== value) {
    warn(
      filePath,
      `the **Arguments.** line does not lead with the argument-hint (${ARGUMENT_HINT_DOC})`,
    );
  }
}

export function checkArgumentHints(ctx) {
  const result = emptyResult();
  const fail = (filePath, message) => result.failures.push(ctx.formatPath(filePath, message));
  const warn = (filePath, message) => result.warnings.push(ctx.formatPath(filePath, message));

  for (const filePath of ctx.argumentSkills) {
    const content = ctx.read(filePath);
    const frontmatter = frontmatterOf(content) ?? "";
    const body = afterFrontmatter(content);
    if (/^arguments\s*:/m.test(frontmatter)) {
      fail(
        filePath,
        `arguments: frontmatter key is declined; parse $ARGUMENTS in prose and summarize in argument-hint (${ARGUMENTS_DOC})`,
      );
    }
    if (!admitsArguments(frontmatter, body)) continue;
    const hit = firstUnescaped(body, "\\$[0-9]+");
    if (hit) {
      fail(
        filePath,
        `unescaped ${hit} in a skill that admits arguments; escape a literal with a single backslash (${ARGUMENTS_DOC})`,
      );
    }
  }

  for (const filePath of ctx.argumentSkills) {
    checkSkillArgumentHint(ctx, filePath, fail, warn);
  }

  return result;
}
