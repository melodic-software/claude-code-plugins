import type { EngineInterface, Register, RenderElement, RenderPropsOf } from "claude-code";

import { blankProps, compilePatterns, distinct, maskProps, splitBlocks } from "./mask.js";
import { createModEnablement, type ModEnablement, refreshModEnablement } from "./mod-hook-enabled";

const MASK = "[hidden]";
const VIDEO = {
  masked: { backgroundColor: "#3B4252", color: "#3B4252" },
  shown: { backgroundColor: "#4C566A", color: "#ECEFF4", bold: true },
} as const;
const THEME = {
  masked: { backgroundColor: "inactive", color: "inactive" },
  shown: { backgroundColor: "text", color: "inverseText", bold: true },
} as const;
type Palette = typeof VIDEO | typeof THEME;
const FULL_COLOR = new Set(["truecolor", "24bit"]);
const palette = async ($: EngineInterface, isBlock: boolean): Promise<Palette | undefined> => {
  if (!isBlock) return undefined;
  try {
    return FULL_COLOR.has(((await $.env.get("COLORTERM")) ?? "").toLowerCase()) ? VIDEO : THEME;
  } catch {
    return THEME;
  }
};
const CONTROL = /[\u0000-\u0008\u000b-\u001f\u007f-\u009f]/;
const MAX_NODES = 10_000;
const DISABLED = { plugin: "display-redaction", key: "disabled" } as const;
const COMMAND = {
  name: "display-redaction",
  description: "Mask emails and secrets on screen (on by default); off shows them",
  argumentHint: "on|off",
  immediate: true,
} as const;

const KEYS = {
  AssistantMessage: ["text"],
  UserMessage: ["text"],
  CommandOutput: ["text"],
  ToolUse: ["input", "output"],
  ToolResult: ["output"],
  AskUserQuestion: ["questions"],
  InfoNotice: ["text"],
} as const satisfies { [C in keyof RenderPropsOf]?: readonly (keyof RenderPropsOf[C])[] };

const extraPatterns = (value: unknown): string[] =>
  (Array.isArray(value) ? value : typeof value === "string" ? value.split("\n") : []).filter(
    (s) => s !== "",
  );

type Question = { question: string; options?: { label: string }[] };

const isRecord = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null;

const isQuestion = (q: unknown): q is Question =>
  isRecord(q) &&
  typeof q.question === "string" &&
  (q.options === undefined ||
    (Array.isArray(q.options) &&
      q.options.every((o) => isRecord(o) && typeof o.label === "string")));

const distinctQuestions = (questions: unknown): unknown => {
  if (!Array.isArray(questions) || !questions.every(isQuestion)) return questions;
  const texts = distinct(
    questions.map((q) => q.question),
    MASK,
  );
  return questions.map((q, i) => {
    if (!q.options) return { ...q, question: texts[i] };
    const labels = distinct(
      q.options.map((o) => o.label),
      MASK,
    );
    return {
      ...q,
      question: texts[i],
      options: q.options.map((o, j) => ({ ...o, label: labels[j] })),
    };
  });
};

const distinctAsked = (tool: string, record: unknown): unknown =>
  tool === "AskUserQuestion" && isRecord(record) && "questions" in record
    ? { ...record, questions: distinctQuestions(record.questions) }
    : record;

type Elements = Pick<ReturnType<EngineInterface["ui"]["resolve"]>, "Box" | "Markdown" | "Text">;

function drawMasked(
  { Box, Markdown, Text }: Elements,
  text: string,
  patterns: readonly RegExp[],
  { masked, shown }: Palette,
): RenderElement | undefined {
  if (CONTROL.test(text)) return undefined;
  const split = splitBlocks(text, patterns);
  if (split.every((s) => s.hidden.length === 0)) return undefined;
  if (split.reduce((n, s) => n + 2 + 5 * s.parts.length, 1) > MAX_NODES) return undefined;
  const drawBlock = ({ block, parts, hidden }: (typeof split)[number], b: number) => {
    if (hidden.length === 0) return <Markdown text={block} />;
    const rows = parts.flatMap((part, i) => {
      const value = hidden[i];
      if (part === "" && value === undefined) return [];
      const spans = [
        ...(part === "" ? [] : [<Text>{part}</Text>]),
        ...(value === undefined
          ? []
          : [
              <Text {...masked} hover={shown}>
                {" " + value + " "}
              </Text>,
            ]),
      ];
      return [<Box key={`b${b}m${i}`}>{spans}</Box>];
    });
    return <Box flexWrap="wrap">{rows}</Box>;
  };
  return (
    <Box flexDirection="column" gap={1}>
      {split.map(drawBlock)}
    </Box>
  );
}

const isDisabled = async ($: EngineInterface): Promise<boolean> =>
  Object.is((await $.state.get(DISABLED)).value, true);

const isMasking = async ($: EngineInterface, gate: ModEnablement): Promise<boolean> =>
  gate.isEnabled() && !(await isDisabled($));

export const register: Register = (on, options) => {
  const gate = createModEnablement(options, {
    plugin: "display-redaction",
    key: "display_redaction_enabled",
    defaultValue: true,
    security: true,
  });
  const { patterns, invalid } = compilePatterns(extraPatterns(options.extra_patterns));
  type Rewrite = (
    props: Record<string, unknown>,
    keys: readonly string[],
  ) => Record<string, unknown>;
  const mask: Rewrite = (props, keys) => maskProps(props, keys, patterns, MASK);
  const blank: Rewrite = (props, keys) => blankProps(props, keys, patterns, MASK);
  const hide = <E extends { props: object }>(e: E, keys: readonly string[], rewrite = mask): E => ({
    ...e,
    props: rewrite(e.props as Record<string, unknown>, keys) as E["props"],
  });
  const hideQuestions = <E extends { props: RenderPropsOf["AskUserQuestion"] }>(
    e: E,
    rewrite = mask,
  ): E => {
    const m = hide(e, KEYS.AskUserQuestion, rewrite);
    return { ...m, props: { ...m.props, questions: distinctQuestions(m.props.questions) } };
  };
  const hideToolUse = <E extends { props: RenderPropsOf["ToolUse"] }>(e: E, rewrite = mask): E => {
    const m = hide(e, KEYS.ToolUse, rewrite);
    const { tool, input, output } = m.props;
    if (tool !== "AskUserQuestion") return m;
    const props = { ...m.props, input: distinctAsked(tool, input) };
    return {
      ...m,
      props: "output" in m.props ? { ...props, output: distinctAsked(tool, output) } : props,
    };
  };
  const hideToolResult = <E extends { props: RenderPropsOf["ToolResult"] }>(
    e: E,
    rewrite = mask,
  ): E => {
    const m = hide(e, KEYS.ToolResult, rewrite);
    return { ...m, props: { ...m.props, output: distinctAsked(m.props.tool, m.props.output) } };
  };

  const isBlock = options.mask_style !== "text";
  const draw = (elements: Elements, text: string, colors: Palette | undefined) =>
    colors && drawMasked(elements, text, patterns, colors);

  on("ui.render", { component: "AssistantMessage" }, async ($, e, next) => {
    if (!(await isMasking($, gate))) return next(e);
    return (
      draw($.ui.resolve(e), e.props.text, await palette($, isBlock)) ??
      next(hide(e, KEYS.AssistantMessage))
    );
  }).catch(($, e, next) => next(gate.isEnabled() ? hide(e, KEYS.AssistantMessage, blank) : e));
  on("ui.render", { component: "UserMessage" }, async ($, e, next) => {
    if (!(await isMasking($, gate))) return next(e);
    const isOwn = e.props.task === undefined && e.props.from === undefined;
    return (
      (isOwn ? draw($.ui.resolve(e), e.props.text, await palette($, isBlock)) : undefined) ??
      next(hide(e, KEYS.UserMessage))
    );
  }).catch(($, e, next) => next(gate.isEnabled() ? hide(e, KEYS.UserMessage, blank) : e));
  on("ui.render", { component: "CommandOutput" }, async ($, e, next) => {
    if (!(await isMasking($, gate))) return next(e);
    return (
      draw($.ui.resolve(e), e.props.text, await palette($, isBlock)) ??
      next(hide(e, KEYS.CommandOutput))
    );
  }).catch(($, e, next) => next(gate.isEnabled() ? hide(e, KEYS.CommandOutput, blank) : e));
  on("ui.render", { component: "ToolUse" }, async ($, e, next) =>
    next((await isMasking($, gate)) ? hideToolUse(e) : e),
  ).catch(($, e, next) => next(gate.isEnabled() ? hideToolUse(e, blank) : e));
  on("ui.render", { component: "ToolResult" }, async ($, e, next) =>
    next((await isMasking($, gate)) ? hideToolResult(e) : e),
  ).catch(($, e, next) => next(gate.isEnabled() ? hideToolResult(e, blank) : e));
  on("ui.render", { component: "AskUserQuestion" }, async ($, e, next) =>
    next((await isMasking($, gate)) ? hideQuestions(e) : e),
  ).catch(($, e, next) => next(gate.isEnabled() ? hideQuestions(e, blank) : e));
  on("ui.render", { component: "InfoNotice" }, async ($, e, next) =>
    next((await isMasking($, gate)) ? hide(e, KEYS.InfoNotice) : e),
  ).catch(($, e, next) => next(gate.isEnabled() ? hide(e, KEYS.InfoNotice, blank) : e));

  on("session.start", async ($, e, next) => {
    if (!(await refreshModEnablement($, gate, e.cwd))) return next(e);
    await $.command.register(COMMAND);
    if (invalid.length > 0) {
      const noun = invalid.length === 1 ? "entry" : "entries";
      await $.ui.log(`display-redaction: skipped ${invalid.length} invalid extra_patterns ${noun}`);
    }
    return next(e);
  }).catch(($, e, next) => next(e));

  on("session.end", async ($, e, next) => {
    const result = await next(e);
    if (gate.isEnabled() && e.reason === "clear") await $.command.register(COMMAND);
    return result;
  }).catch(($, e, next) => next(e));

  on("command.run", { command: "display-redaction" }, async ($, e, next) => {
    if (!gate.isEnabled()) return next(e);
    const arg = e.args.trim().toLowerCase();
    if (arg === "off" || arg === "on") {
      await $.state.set(DISABLED, arg === "off");
      await $.ui.log(`display-redaction: masking is ${arg} for this session`);
    } else {
      await $.ui.log(`display-redaction: masking is ${(await isDisabled($)) ? "off" : "on"}`);
    }
    return {};
  }).catch(() => ({}));
};
