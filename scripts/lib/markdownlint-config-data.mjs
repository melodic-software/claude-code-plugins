import { readFileSync } from "node:fs";

const OPTIONS_KEYS = new Set([
  "$schema",
  "config",
  "frontMatter",
  "gitignore",
  "globs",
  "ignores",
  "noBanner",
  "noInlineConfig",
  "noProgress",
  "showFound",
]);
const CODE_KEYS = new Set(["customRules", "markdownItPlugins", "outputFormatters", "modulePaths"]);

const rewrite = (text, step) => {
  let out = "";
  let i = 0;
  while (i < text.length) {
    if (text[i] === '"') {
      const start = i++;
      while (i < text.length && text[i] !== '"') i += text[i] === "\\" ? 2 : 1;
      out += text.slice(start, ++i);
    } else {
      const [emit, next] = step(i);
      out += emit;
      i = next;
    }
  }
  return out;
};

const stripJsonc = (text) => {
  const bare = rewrite(text, (i) => {
    if (text.startsWith("//", i)) {
      const end = text.indexOf("\n", i);
      return ["", end < 0 ? text.length : end];
    }
    if (text.startsWith("/*", i)) {
      const end = text.indexOf("*/", i + 2);
      if (end < 0) throw new Error("unterminated comment");
      return [" ", end + 2];
    }
    return [text[i], i + 1];
  });
  return rewrite(bare, (i) => {
    if (bare[i] !== ",") return [bare[i], i + 1];
    const rest = bare.slice(i + 1).trimStart();
    return [rest.startsWith("}") || rest.startsWith("]") ? "" : ",", i + 1];
  });
};

const isObject = (v) => v !== null && typeof v === "object" && !Array.isArray(v);

const protoPath = (v, path) => {
  if (v === null || typeof v !== "object") return null;
  for (const k of Object.keys(v)) {
    if (k === "__proto__") return `${path}.__proto__`;
    const found = protoPath(v[k], `${path}.${k}`);
    if (found) return found;
  }
  return null;
};

const optionsRefusal = (value) => {
  for (const k of Object.keys(value)) {
    if (CODE_KEYS.has(k)) return `${k} loads a module`;
    if (!OPTIONS_KEYS.has(k)) return `${k} is not a data-only option`;
  }
  if (value.config !== undefined && !isObject(value.config)) return "config is not an object";
  return null;
};

const refusal = (kind, value) => {
  if (!isObject(value)) return "it is not a JSON object";
  const proto = protoPath(value, "");
  if (proto) return `it sets ${proto.slice(1)}`;
  const config = kind === "options" ? value.config : value;
  if (kind === "options") {
    const optionError = optionsRefusal(value);
    if (optionError) return optionError;
  }
  if (config && Object.hasOwn(config, "extends"))
    return "extends reads another file, which may be a module";
  return null;
};

const print = (line) => process.stdout.write(`${line}\n`);

const kind = process.argv[2];
if (kind !== "options" && kind !== "config") {
  print("usage: markdownlint-config-data.mjs options|config < file");
  process.exit(2);
}
let value;
try {
  value = JSON.parse(stripJsonc(readFileSync(0, "utf8").replace(/^\ufeff/, "")));
} catch (err) {
  print(`it does not parse as JSONC: ${err.message}`);
  process.exit(1);
}
const why = refusal(kind, value);
if (why) {
  print(why);
  process.exit(1);
}
print(JSON.stringify(value));
