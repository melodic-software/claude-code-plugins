import { CHECK_DEADLOCK, type Config } from "../ir.ts";

type ListField = "invariants" | "properties" | "constraints" | "actionConstraints";
type Section = {
  key: string;
  plural?: string;
  field?:
    | ListField
    | "checkDeadlock"
    | "init"
    | "next"
    | "spec"
    | "view"
    | "symmetry"
    | "type"
    | "typeConstraint";
  undefinedNoun?: string;
};
const isListField = (field: Section["field"]): field is ListField =>
  field === "invariants" ||
  field === "properties" ||
  field === "constraints" ||
  field === "actionConstraints";

const SECTIONS = new Map<string, Section>();
for (const section of [
  { key: "CONSTANT", plural: "CONSTANTS" },
  { key: CHECK_DEADLOCK, field: "checkDeadlock" },
  { key: "INIT", field: "init", undefinedNoun: "initial predicate" },
  { key: "NEXT", field: "next", undefinedNoun: "next state action" },
  { key: "SPECIFICATION", field: "spec", undefinedNoun: "name" },
  { key: "VIEW", field: "view", undefinedNoun: "view function" },
  { key: "SYMMETRY", field: "symmetry", undefinedNoun: "symmetry function" },
  { key: "TYPE", field: "type" },
  { key: "TYPE_CONSTRAINT", field: "typeConstraint" },
  { key: "INVARIANT", plural: "INVARIANTS", field: "invariants", undefinedNoun: "invariant" },
  { key: "PROPERTY", plural: "PROPERTIES", field: "properties", undefinedNoun: "property" },
  { key: "CONSTRAINT", plural: "CONSTRAINTS", field: "constraints", undefinedNoun: "constraint" },
  {
    key: "ACTION_CONSTRAINT",
    plural: "ACTION_CONSTRAINTS",
    field: "actionConstraints",
    undefinedNoun: "action constraint",
  },
] satisfies Section[]) {
  SECTIONS.set(section.key, section);
  if (section.plural) SECTIONS.set(section.plural, section);
}
export const NAME = /^\w*[A-Za-z]\w*$/;
const WORD = /\w+/y;
const CONFIG_HOLDS =
  "A config can hold only names, numbers, strings, comments, and the symbols { } ( ) [ ] , = ! <-.";
const shown = (c: string) => {
  const code = c.codePointAt(0) ?? 0;
  const hex = `U+${code.toString(16).toUpperCase().padStart(4, "0")}`;
  if (code < 0x20 || code === 0x7f) return hex;
  return code < 0x7f ? `"${c}"` : `"${c}" (${hex})`;
};

type Token = { image: string; line: number };

type Fail = (words: string) => Error;
type Report = (line: number, words: string) => Error;

const commentEnd = (text: string, i: number, fail: Fail) => {
  const marks = /\(\*|\*\)/g;
  marks.lastIndex = i;
  let depth = 0;
  do {
    const m = marks.exec(text);
    if (!m) throw fail("A comment starts here and does not end.");
    depth += m[0] === "(*" ? 1 : -1;
  } while (depth);
  return marks.lastIndex;
};

const blankEnd = (text: string, i: number, fail: Fail) => {
  if (" \t\n\r".includes(text[i])) return i + 1;
  if (text.startsWith("(*", i)) return commentEnd(text, i, fail);
  if (!text.startsWith("\\*", i)) return i;
  const length = text.slice(i).search(/[\n\r]/);
  return length < 0 ? text.length : i + length;
};

const checkInString = (ch: string | undefined, after: string | undefined, fail: Fail) => {
  if (ch === undefined) throw fail("A string starts here and does not end.");
  if (ch === "\n" || ch === "\r")
    throw fail(
      "A string starts here and does not end on its line. Write \\n for a line break in a string.",
    );
  if (ch === "\0") throw fail("A string has the character U+0000.");
  if (ch === "\\" && after !== undefined && !'"\\ntrf'.includes(after))
    throw fail(
      `A string has a backslash before ${shown(after)}. A string can use only the escapes \\" \\\\ \\n \\t \\r \\f.`,
    );
};

const stringEnd = (text: string, i: number, fail: Fail) => {
  let j = i + 1;
  while (text[j] !== '"') {
    checkInString(text[j], text[j + 1], fail);
    j += text[j] === "\\" ? 2 : 1;
  }
  return j + 1;
};

const checkWord = (word: string, fail: Fail) => {
  if (/^[WS]F_/.test(word))
    throw fail(
      `TLC reads ${word.slice(0, 3)} at the start of a word as a TLA+ keyword, so it cannot read ${word} as a name.`,
    );
  if (/[A-Za-z]/.test(word) || word === "_") return;
  if (/\D/.test(word))
    throw fail(
      `TLC splits ${word} into ${word.match(/\d+|_/g)?.join(" ")}, because a name needs a letter.`,
    );
  if (Number(word) > 2147483647)
    throw fail(`TLC cannot read a number above 2147483647, such as ${word}.`);
};

const symbolEnd = (text: string, i: number, fail: Fail) => {
  const two = text.slice(i, i + 2);
  if (two === "<-") return i + 2;
  if (["[]", "]_", "==", "=<", "!!"].includes(two))
    throw fail(`TLC reads ${two} as one TLA+ symbol, and a config cannot hold it.`);
  if ("{}()[],=!".includes(text[i])) return i + 1;
  const ch = String.fromCodePoint(text.codePointAt(i) ?? 0);
  const where = ch > "\x7f" ? " outside a string" : "";
  throw fail(`It cannot read the character ${shown(ch)}${where}. ${CONFIG_HOLDS}`);
};

const tokenEnd = (text: string, i: number, fail: Fail) => {
  if (text[i] === '"') return stringEnd(text, i, fail);
  WORD.lastIndex = i;
  const word = WORD.exec(text)?.[0];
  if (word === undefined) return symbolEnd(text, i, fail);
  checkWord(word, fail);
  return i + word.length;
};

function tokenizeConfig(text: string, cannot: Report) {
  if (text.startsWith("\uFEFF"))
    throw cannot(1, "The file starts with a byte order mark. Save it as UTF-8 without one.");
  const tokens: Token[] = [];
  let line = 1;
  let last = 1;
  let i = 0;
  const skip = (to: number) => {
    for (; i < to; i++) {
      last = line;
      if (text[i] === "\n" || (text[i] === "\r" && text[i + 1] !== "\n")) line++;
    }
  };
  while (i < text.length) {
    const start = line;
    const fail = (words: string) => cannot(start, words);
    const blank = blankEnd(text, i, fail);
    const end = blank > i ? blank : tokenEnd(text, i, fail);
    if (end !== blank) tokens.push({ image: text.slice(i, end), line });
    skip(end);
  }
  return { tokens, end: last };
}

type Reader = {
  eof: Token;
  next: () => Token;
  refuse: Report;
  cannot: Report;
  defer: (error: Error) => void;
};

const readName = (t: Token, what: string, { cannot, defer }: Reader) => {
  if (SECTIONS.has(t.image))
    defer(cannot(t.line, `TLC would read the keyword ${t.image} as ${what}.`));
  else if (!NAME.test(t.image))
    defer(cannot(t.line, `TLC would read ${t.image} as ${what}, and it is not a name.`));
};

const readValues = (first: Token, reader: Reader) => {
  readValue(first, reader);
  let t = reader.next();
  while (t.image === ",") {
    readValue(reader.next(), reader);
    t = reader.next();
  }
  return t;
};

const readSet = (reader: Reader) => {
  const first = reader.next();
  if (first.image === "}") return;
  const t = readValues(first, reader);
  if (t.image !== "}") throw reader.refuse(t.line, "It was expecting }, but did not find it.");
};

function readValue(t: Token, reader: Reader): void {
  const { eof, refuse, cannot, defer } = reader;
  if (t === eof) throw refuse(t.line, "It was expecting a value, but did not find it.");
  if (t.image === "{") readSet(reader);
  else if (SECTIONS.has(t.image))
    defer(cannot(t.line, `TLC would read the keyword ${t.image} as a value.`));
  else if (!NAME.test(t.image) && !/^(\d+|".*")$/.test(t.image))
    defer(
      cannot(
        t.line,
        `TLC would read ${t.image} as a value. A value is a name, a number, a string, or a set in braces.`,
      ),
    );
}

const readModule = (operator: string, reader: Reader) => {
  const { eof, next, refuse } = reader;
  const module = next();
  if (module === eof) throw refuse(module.line, `Expected an identifier after ${operator}[.`);
  readName(module, "a module name", reader);
  const close = next();
  if (close.image !== "]") throw refuse(close.line, "It was expecting ], but did not find it.");
  return next();
};

const readReplacement = (reader: Reader) => {
  const first = reader.next();
  const inModule = first.image === "[";
  const t = inModule ? readModule("<-", reader) : first;
  if (t === reader.eof)
    throw reader.refuse(t.line, `Expected an identifier after <-${inModule ? "[mod]" : ""}.`);
  readName(t, "the name after <-", reader);
};

const readAssignment = (first: Token, line: number, reader: Reader) => {
  const { next, refuse } = reader;
  let t = first;
  if (t.image === "(") {
    if (readValues(next(), reader).image !== ")")
      throw refuse(
        line,
        "TLC gives no reason here. An operator's arguments are one or more values in ( ), with commas between them.",
      );
    t = next();
  }
  if (t.image !== "=") throw refuse(t.line, "It was expecting = or <-, but did not find it.");
  t = next();
  readValue(t.image === "[" ? readModule("=", reader) : t, reader);
};

const readConstant = (first: Token, line: number, reader: Reader) => {
  readName(first, "a constant name", reader);
  let t = reader.next();
  while (t.image === "!") {
    readName(reader.next(), "a constant name", reader);
    t = reader.next();
  }
  if (t.image === "<-") readReplacement(reader);
  else readAssignment(t, line, reader);
};

const eachInSection = ({ eof, next }: Reader, read: (t: Token) => void) => {
  let t = next();
  while (t !== eof && !SECTIONS.has(t.image)) {
    read(t);
    t = next();
  }
  return t;
};

const checkDefined = (t: Token, undefinedNoun: string | undefined, { refuse, defer }: Reader) => {
  if (NAME.test(t.image)) return;
  defer(
    refuse(
      t.line,
      `The ${undefinedNoun} ${t.image} specified in the configuration file is not defined in the specification.`,
    ),
  );
};

type SingleField = Exclude<Section["field"], ListField | undefined>;

const readSingle = (
  { key, undefinedNoun }: Section,
  field: SingleField,
  keyword: Token,
  config: Config,
  reader: Reader,
) => {
  const { eof, next, refuse, cannot, defer } = reader;
  const t = next();
  if (t === eof)
    throw refuse(keyword.line, `The keyword ${keyword.image} was not followed by an identifier.`);
  if (field === "checkDeadlock" && t.image !== "TRUE" && t.image !== "FALSE")
    throw refuse(t.line, "It was expecting TRUE or FALSE, but did not find it.");
  if (config[field] !== undefined)
    throw refuse(keyword.line, `The keyword ${keyword.image} appeared twice.`);
  if (field === "checkDeadlock") {
    config[field] = t.image === "TRUE";
    return;
  }
  config[field] = t.image;
  if (SECTIONS.has(t.image))
    defer(cannot(t.line, `TLC would read the keyword ${t.image} as the name after ${key}.`));
  else if (undefinedNoun) checkDefined(t, undefinedNoun, reader);
};

const readSection = (section: Section, keyword: Token, config: Config, reader: Reader) => {
  const { field, undefinedNoun } = section;
  if (field === undefined)
    return eachInSection(reader, (t) => readConstant(t, keyword.line, reader));
  if (isListField(field))
    return eachInSection(reader, (t) => {
      config[field].push(t.image);
      checkDefined(t, undefinedNoun, reader);
    });
  readSingle(section, field, keyword, config, reader);
  return reader.next();
};

export function readConfig({ file, text }: { file: string; text: string }): Config {
  const refuse = (line: number, words: string) =>
    new Error(`TLC refuses the config ${file} at line ${line}. ${words}`);
  const cannot = (line: number, words: string) =>
    new Error(`The command cannot read the config ${file} at line ${line}. ${words}`);
  const { tokens, end } = tokenizeConfig(text, cannot);
  const eof: Token = { image: "", line: end };
  let at = 0;
  let deferred: Error | undefined;
  const reader: Reader = {
    eof,
    next: () => tokens[at++] ?? eof,
    refuse,
    cannot,
    defer: (error) => {
      deferred ??= error;
    },
  };
  const config: Config = {
    sections: [],
    invariants: [],
    properties: [],
    constraints: [],
    actionConstraints: [],
  };
  let t = reader.next();
  while (t !== eof) {
    const keyword = t;
    const section = SECTIONS.get(keyword.image);
    if (!section) throw refuse(t.line, "It was expecting a keyword, but did not find it.");
    const begin = at;
    t = readSection(section, keyword, config, reader);
    const images = tokens.slice(begin, t === eof ? tokens.length : at - 1).map((u) => u.image);
    config.sections.push({ key: section.key, line: keyword.line, tokens: images });
  }
  if (deferred) throw deferred;
  return config;
}
