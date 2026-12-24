import { pluginUrl } from "./plugin-root.mjs";
const { validateView } = await import(pluginUrl("lib/view-builder.mjs").href);

function dataStrings(html) {
  const block = /<script type="application\/json" id="rv-data">([\s\S]*?)<\/script>/.exec(html);
  const out = [];
  const walk = (value) => {
    if (typeof value === "string") out.push(value);
    else if (value && typeof value === "object") Object.values(value).forEach(walk);
  };
  try {
    walk(JSON.parse(block?.[1] ?? "null"));
  } catch {
  }
  return out;
}

export const scanTextOf = (html) => [html, ...dataStrings(html)].join("\n");

export const isPublishablePage = (html) => validateView(html).ok && !/connect-src http:\/\/127\.0\.0\.1:\d{1,5}"/.test(html);
