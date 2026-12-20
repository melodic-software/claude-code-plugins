// GENERATED from lib/html-escape.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { createHash } from "node:crypto";

const MARKER_PREFIX = "<!-- rv-gen:escape-helper-v1 sha256:";
const MARKER_SUFFIX = " -->";

const ALLOWED_TAGS = new Set([
  "html",
  "head",
  "meta",
  "title",
  "style",
  "body",
  "p",
  "h1",
  "h2",
  "h3",
  "table",
  "thead",
  "tbody",
  "tr",
  "th",
  "td",
  "section",
  "code",
  "ol",
  "li",
  "details",
  "summary",
]);

const ALLOWED_ATTRS = new Set([
  "charset",
  "class",
  "content",
  "id",
  "lang",
  "name",
  "title",
]);

const ESCAPED_TEXT =
  /^(?:[^&<>"']|&(?:amp|lt|gt|quot|#x27);)*$/;

const BASE64 = "base64,[A-Za-z0-9+/]+={0,2}";
const LOGO_RULE = new RegExp(
  `\\.rv-logo\\s*\\{\\s*background-image\\s*:\\s*url\\(data:image/(?:png|jpeg);${BASE64}\\)\\s*;?\\s*\\}`,
  "g",
);
const GROUPING_RULE = /^\s*@(?:media|supports|layer)\b/;
const FONT_FACE = /(?<=^|[{}])\s*@font-face\s*\{[^{}]*\}/g;
const FONT_URL = new RegExp(`url\\(data:font/(?:woff2|woff|ttf|otf);${BASE64}\\)`, "g");
const CSS_COMMENT = /\/\*[\s\S]*?(?:\*\/|$)/g;
const REFUSED_CSS = /url\(|image-set\(|(?<![\w-])image\(|(?<![\w-])src\(|@import|expression\(|\\/i;

function outsideStyleRules(css, at) {
  const before = css.slice(0, at);
  if (!/(?:^|[{}])\s*$/.test(before)) {
    return false;
  }
  const open = [];
  let start = 0;
  for (const mark of before.matchAll(/[{};]/g)) {
    if (mark[0] === "{") {
      open.push(before.slice(start, mark.index));
    } else if (mark[0] === "}") {
      open.pop();
    }
    start = mark.index + 1;
  }
  return open.every((prelude) => GROUPING_RULE.test(prelude));
}

/**
 * Whether style text fetches a resource or runs code. A `data:` URL passes in
 * two positions only: the logo slot, a `.rv-logo` rule at the top level or
 * inside `@media`, `@supports` or `@layer` whose one declaration is
 * `background-image`, as a base64 PNG or JPEG; and an `@font-face` block, as
 * a base64 WOFF2, WOFF, TTF or OTF font. Every other `url(`, `@import`,
 * `expression(` or backslash escape is refused, inside a comment too, and so
 * is every function that takes a URL as a plain string: `image-set(` (and
 * `-webkit-image-set(`), `image(` and `src(`.
 *
 * @param {string} css the body of a style element
 * @returns {boolean}
 */
export function styleRefused(css) {
  const comments = css.match(CSS_COMMENT) ?? [];
  const bare = css.replace(CSS_COMMENT, " ");
  const rest = bare
    .replace(LOGO_RULE, (rule, at) => (outsideStyleRules(bare, at) ? ".rv-logo{}" : rule))
    .replace(FONT_FACE, (block) => block.replace(FONT_URL, "none"));
  return REFUSED_CSS.test(rest) || comments.some((comment) => REFUSED_CSS.test(comment));
}

/**
 * Escape for HTML text and for a quoted attribute. Ampersand is replaced
 * first so an existing entity is not double-decoded. Null and undefined
 * become the empty string. The same input always produces the same output.
 *
 * @param {unknown} value
 * @returns {string}
 */
export function escapeHtml(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#x27;");
}

/**
 * @param {string} html page bytes before the marker is inserted
 * @returns {string}
 */
export function pageDigest(html) {
  return createHash("sha256").update(html, "utf8").digest("hex");
}

/**
 * Insert the generator marker immediately after the first `<head>`. The digest
 * covers the page before insertion, so stripping that one comment restores the
 * digested bytes.
 *
 * @param {string} html
 * @returns {string}
 */
export function stampPage(html) {
  const marker = `${MARKER_PREFIX}${pageDigest(html)}${MARKER_SUFFIX}`;
  const token = "<head>";
  const at = html.indexOf(token);
  if (at < 0) {
    return marker + html;
  }
  const cut = at + token.length;
  return html.slice(0, cut) + marker + html.slice(cut);
}

/**
 * @param {string} raw attribute source inside a tag, excluding the tag name
 * @returns {{ name: string, value: string }[]}
 */
function parseAttributes(raw) {
  const re =
    /([^\s"'>=/]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/g;
  return [...raw.matchAll(re)].map((match) => ({
    name: match[1].toLowerCase(),
    value: match[2] ?? match[3] ?? match[4] ?? "",
  }));
}

/**
 * @param {string} html
 * @param {string[]} failures
 */
function scanStructure(html, failures) {
  for (const match of html.matchAll(/<\/?([A-Za-z][A-Za-z0-9]*)\b([^>]*)>/g)) {
    const name = match[1].toLowerCase();
    if (!ALLOWED_TAGS.has(name)) {
      failures.push(`tag:${name}`);
    }
    if (match[0].startsWith("</")) {
      continue;
    }
    for (const attr of parseAttributes(match[2])) {
      if (!ALLOWED_ATTRS.has(attr.name)) {
        failures.push(`attr:${attr.name}`);
      }
      if (!ESCAPED_TEXT.test(attr.value)) {
        failures.push("unescaped");
      }
    }
  }

  const styleRe = /<style\b[^>]*>([\s\S]*?)(?:<\/style[\s/>]|$)/gi;
  for (const style of html.matchAll(styleRe)) {
    if (styleRefused(style[1]) || style[1].includes("<")) {
      failures.push("style");
    }
  }

  let rest = html;
  let prev;
  let passes = 0;
  do {
    prev = rest;
    rest = rest
      .replace(/<!--[\s\S]*?-->/g, "")
      .replace(/<style\b[^>]*>([\s\S]*?)<\/style\s*>/gi, (match, body) =>
        styleRefused(body) || body.includes("<") ? match : "",
      )
      .replace(/<!doctype html>/gi, "")
      .replace(/<\/?[A-Za-z][A-Za-z0-9]*\b[^>]*>/g, "");
    passes += 1;
  } while (rest !== prev);
  if (passes > 2 || rest.includes("<")) {
    failures.push("raw-lt");
  }
  if (!ESCAPED_TEXT.test(rest)) {
    failures.push("unescaped");
  }
}

/**
 * A page with no marker, or edited after it was stamped, fails on the marker.
 * The digest can be recomputed by anyone, so a page carrying a valid marker is
 * judged by the structural scan alone: hostile tags, attributes, unescaped
 * text or resource-loading CSS fail however the page was stamped.
 *
 * @param {string} html
 * @returns {{ ok: boolean, failures: string[] }}
 */
export function validateRenderedPage(html) {
  const failures = [];
  const markerPattern = /<!-- rv-gen:escape-helper-v1 sha256:([0-9a-f]{64}) -->/g;
  const markers = html.match(markerPattern) ?? [];
  if (markers.length !== 1) {
    failures.push("marker");
  } else {
    const digest = markers[0].slice(MARKER_PREFIX.length, MARKER_PREFIX.length + 64);
    const stripped = html.replace(markers[0], "");
    if (pageDigest(stripped) !== digest) {
      failures.push("marker-digest");
    }
  }
  scanStructure(html, failures);
  return { ok: failures.length === 0, failures };
}
