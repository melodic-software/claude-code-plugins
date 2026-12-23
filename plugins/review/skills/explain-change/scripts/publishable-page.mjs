import { pluginUrl } from "./plugin-root.mjs";
const { validateView } = await import(pluginUrl("lib/view-builder.mjs").href);

/** The data block's strings, one per line, so a credential the JSON escaping split is still read whole. */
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

/** The text a publisher scans for credentials: the page, then its data strings. */
export const scanTextOf = (html) => [html, ...dataStrings(html)].join("\n");

/** Whether the builder made this page, and not as a connected page that names a local port. */
export const isPublishablePage = (html) => validateView(html).ok && !/connect-src http:\/\/127\.0\.0\.1:\d{1,5}"/.test(html);
