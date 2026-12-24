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

export function styleRefused(css) {
  const comments = css.match(CSS_COMMENT) ?? [];
  const bare = css.replace(CSS_COMMENT, " ");
  const rest = bare
    .replace(LOGO_RULE, (rule, at) => (outsideStyleRules(bare, at) ? ".rv-logo{}" : rule))
    .replace(FONT_FACE, (block) => block.replace(FONT_URL, "none"));
  return REFUSED_CSS.test(rest) || comments.some((comment) => REFUSED_CSS.test(comment));
}

export function escapeHtml(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#x27;");
}

export function pageDigest(html) {
  return createHash("sha256").update(html, "utf8").digest("hex");
}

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

function parseAttributes(raw) {
  const re =
    /([^\s"'>=/]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/g;
  return [...raw.matchAll(re)].map((match) => ({
    name: match[1].toLowerCase(),
    value: match[2] ?? match[3] ?? match[4] ?? "",
  }));
}

const isAsciiLetter = (c) => (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
const isAsciiAlnum = (c) => isAsciiLetter(c) || (c >= 48 && c <= 57);
const isWordChar = (c) => isAsciiAlnum(c) || c === 95;
const isAsciiSpace = (c) => c === 32 || c === 9 || c === 10 || c === 13 || c === 12;

function asciiLowerAt(s, index) {
  const c = s.charCodeAt(index);
  return c >= 65 && c <= 90 ? c + 32 : c;
}

function startsWithAsciiIgnoreCase(s, prefixLower, start) {
  if (start + prefixLower.length > s.length) return false;
  for (let i = 0; i < prefixLower.length; i += 1) {
    if (asciiLowerAt(s, start + i) !== prefixLower.charCodeAt(i)) return false;
  }
  return true;
}

function findStyleEnd(html, start) {
  let pos = html.indexOf("<", start);
  while (pos !== -1) {
    if (startsWithAsciiIgnoreCase(html, "</style", pos)) {
      let cursor = pos + 7;
      while (cursor < html.length && isAsciiSpace(html.charCodeAt(cursor))) cursor += 1;
      if (html[cursor] === ">") return { closeStart: pos, afterClose: cursor + 1 };
    }
    pos = html.indexOf("<", pos + 1);
  }
  return null;
}

function skipStyleElement(html, lt) {
  if (!startsWithAsciiIgnoreCase(html, "<style", lt) || isWordChar(html.charCodeAt(lt + 6))) return -1;
  const openEnd = html.indexOf(">", lt + 6);
  if (openEnd === -1) return -1;
  const close = findStyleEnd(html, openEnd + 1);
  if (!close) return -1;
  const body = html.slice(openEnd + 1, close.closeStart);
  return styleRefused(body) || body.includes("<") ? -1 : close.afterClose;
}

function skipHtmlTag(html, lt) {
  let pos = html[lt + 1] === "/" ? lt + 2 : lt + 1;
  if (pos >= html.length || !isAsciiLetter(html.charCodeAt(pos))) return -1;
  while (pos < html.length && isAsciiAlnum(html.charCodeAt(pos))) pos += 1;
  if (pos < html.length && html[pos] === "_") return -1;
  const gt = html.indexOf(">", pos);
  if (gt === -1) return -1;
  const nextLt = html.indexOf("<", pos);
  return nextLt !== -1 && nextLt < gt ? -1 : gt + 1;
}

function advanceMarkupToken(html, lt) {
  if (html.startsWith("<!--", lt)) {
    const end = html.indexOf("-->", lt + 4);
    return end === -1 ? -1 : end + 3;
  }
  if (startsWithAsciiIgnoreCase(html, "<!doctype html>", lt)) return lt + 15;
  if (startsWithAsciiIgnoreCase(html, "<style", lt) && !isWordChar(html.charCodeAt(lt + 6))) {
    return skipStyleElement(html, lt);
  }
  return skipHtmlTag(html, lt);
}

export function stripValidatedMarkup(html) {
  const parts = [];
  let cursor = 0;
  while (cursor < html.length) {
    const lt = html.indexOf("<", cursor);
    if (lt === -1) {
      parts.push(html.slice(cursor));
      break;
    }
    if (lt > cursor) parts.push(html.slice(cursor, lt));
    const next = advanceMarkupToken(html, lt);
    if (next === -1) {
      parts.push("<");
      cursor = lt + 1;
    } else {
      cursor = next;
    }
  }
  return parts.join("");
}

function scanTagAttributes(attrSource, failures) {
  for (const attr of parseAttributes(attrSource)) {
    if (!ALLOWED_ATTRS.has(attr.name)) {
      failures.push(`attr:${attr.name}`);
    }
    if (!ESCAPED_TEXT.test(attr.value)) {
      failures.push("unescaped");
    }
  }
}

function scanStructure(html, failures) {
  for (const match of html.matchAll(/<\/?([A-Za-z][A-Za-z0-9]*)\b([^>]*)>/g)) {
    const name = match[1].toLowerCase();
    if (!ALLOWED_TAGS.has(name)) {
      failures.push(`tag:${name}`);
    }
    if (!match[0].startsWith("</")) {
      scanTagAttributes(match[2], failures);
    }
  }

  const styleRe = /<style\b[^>]*>([\s\S]*?)(?:<\/style[\s/>]|$)/gi;
  for (const style of html.matchAll(styleRe)) {
    if (styleRefused(style[1]) || style[1].includes("<")) {
      failures.push("style");
    }
  }

  const rest = stripValidatedMarkup(html);
  if (rest.includes("<")) {
    failures.push("raw-lt");
  }
  if (!ESCAPED_TEXT.test(rest)) {
    failures.push("unescaped");
  }
}

export function validateRenderedPage(html) {
  const failures = [];
  const markerPattern = /<!-- rv-gen:escape-helper-v1 sha256:([0-9a-f]{64}) -->/g;
  const markers = html.match(markerPattern) ?? [];
  if (markers.length === 1) {
    const digest = markers[0].slice(MARKER_PREFIX.length, MARKER_PREFIX.length + 64);
    const stripped = html.replace(markers[0], "");
    if (pageDigest(stripped) !== digest) {
      failures.push("marker-digest");
    }
  } else {
    failures.push("marker");
  }
  scanStructure(html, failures);
  return { ok: failures.length === 0, failures };
}
