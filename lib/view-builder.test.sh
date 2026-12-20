#!/usr/bin/env bash
# Exit 0 clean, 1 findings, 2 environment (node missing).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2

if ! command -v node >/dev/null 2>&1; then
  echo "view-builder: node not found on PATH" >&2
  exit 2
fi

chrome="${CHROME:-}"
if [[ -z "$chrome" ]]; then
  for candidate in google-chrome google-chrome-stable chromium chromium-browser; do
    if command -v "$candidate" >/dev/null 2>&1; then
      chrome="$(command -v "$candidate")"
      break
    fi
  done
fi
if [[ -z "$chrome" ]]; then
  for candidate in "$HOME"/.cache/ms-playwright/chromium_headless_shell-*/chrome-*/chrome-headless-shell; do
    [[ -x "$candidate" ]] && chrome="$candidate" && break
  done
fi

work="$(mktemp -d)" || exit 2
trap 'rm -rf "$work"' EXIT

node --input-type=module - "$REPO_ROOT" "$work" "$chrome" <<'NODE'
import { readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { spawn, spawnSync } from "node:child_process";
import { pathToFileURL } from "node:url";

const [root, work, chrome] = process.argv.slice(2);
const lib = (name) => pathToFileURL(`${root}/lib/${name}`).href;
const {
  buildView, validateView, validateInteractivePage, loadRuntime, ViewBuildError, INTERACTIVE_MARKER,
} = await import(lib("view-builder.mjs"));
const { validateRenderedPage } = await import(lib("html-escape.mjs"));

let failed = 0;
const check = (name, cond, detail) => {
  if (cond) {
    console.log(`ok: ${name}`);
  } else {
    console.error(`FAIL: ${name}${detail === undefined ? "" : ` - ${detail}`}`);
    failed += 1;
  }
};
const failuresOf = (fn) => {
  try {
    fn();
    return null;
  } catch (err) {
    return err instanceof ViewBuildError ? err.failures : [`threw:${err.message}`];
  }
};
const sha = (text) => createHash("sha256").update(text, "utf8").digest("base64");

const template = readFileSync(`${root}/lib/view-builder-sample/template.html`, "utf8");
const sample = JSON.parse(readFileSync(`${root}/lib/view-builder-sample/data.json`, "utf8"));
const runtime = loadRuntime();

// ------------------------------------------------------- view-kind registry
{
  const { render } = await import(lib("view-builder.mjs"));
  const kinds = {
    triage: { id: "triage", parse: (record) => JSON.parse(record), template: "view-builder-sample/template.html", tier: "client-interactive" },
  };
  const producers = { "fixture:producer": { producerId: "fixture:producer", kinds: ["triage"] }, "fixture:other": { producerId: "fixture:other", kinds: [] } };
  const opts = { kinds, producers, root: `${root}/lib` };
  const rendered = render("fixture:producer", "triage", JSON.stringify(sample), opts);
  check("render builds a registered kind through its entry and the page passes", validateView(rendered).ok, validateView(rendered).failures);
  check("render refuses a kind its producer does not register", failuresOf(() => render("fixture:other", "triage", "{}", opts))?.[0]?.includes("does not register"));
  check("render refuses an unknown producer", failuresOf(() => render("fixture:none", "triage", "{}", opts))?.[0]?.includes("unknown producer"));
  const copies = readFileSync(`${root}/scripts/shared-copies.txt`, "utf8").match(/^lib\/view-builder\.mjs \S+$/gm).map((line) => line.split(" ")[1]); // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  const failedImports = [];
  for (const copy of copies) {
    try {
      await import(pathToFileURL(`${root}/${copy}`).href);
    } catch (err) {
      failedImports.push(`${copy}: ${err.message}`);
    }
  }
  check("every view-builder copy imports beside its registry", failedImports.length === 0, failedImports.join("; "));
}

// --------------------------------------------- design record code fences
{
  const { VIEW_KINDS } = await import(lib("view-builder.mjs"));
  const record = [
    "# Fenced plan",
    "## Design",
    "### Layout",
    "````markdown",
    "```",
    "## Not a heading",
    "~~~",
    "````",
    "### Contracts",
    "The builder owns the page.",
    "## Next",
  ].join("\n");
  const { sections } = VIEW_KINDS.design.parse(record);
  check(
    "a shorter or other-character fence line does not close a four-backtick fence",
    JSON.stringify(sections.map((s) => s.name)) === JSON.stringify(["Layout", "Contracts"]),
    JSON.stringify(sections),
  );
  check("the fenced ## line stays text in its subsection", sections[0]?.lines.includes("## Not a heading"), JSON.stringify(sections[0]));
  check("the subsection after the fence keeps its lines", JSON.stringify(sections[1]?.lines) === JSON.stringify(["The builder owns the page."]), JSON.stringify(sections[1]));
}

// The hostile-input corpus: script tags, event handlers, javascript: URLs, SVG
// script, data-block breakouts, prototype keys.
const hostile = [
  "</script><script>document.documentElement.classList.add('pwned')</script>",
  "<!--<script>document.title='pwned'</script>-->",
  "<img src=x onerror=\"document.documentElement.classList.add('pwned')\">",
  "<svg onload=\"document.title='pwned'\"><script>document.title='pwned'</script></svg>",
  "javascript:document.title='pwned'",
  "\"><a href=\"javascript:alert(1)\">x</a>",
  "</SCRIPT ><script>alert(1)</script>",
  "   line separators",
  "&lt;already-escaped&gt;",
];
const hostileData = {
  title: hostile[0],
  summary: hostile[1],
  change: hostile[2],
  findings: hostile.map((text, i) => ({
    severity: hostile[(i + 3) % hostile.length],
    file: text,
    what: text,
    evidence: [text, hostile[(i + 1) % hostile.length]],
  })),
  __proto__: { polluted: "<b>yes</b>" },
  constructor: "<script>alert(1)</script>",
};

// ------------------------------------------------------- interactive profile
const page = buildView({ profile: "interactive", template, data: sample });
check("the sample template builds an interactive page", page.includes(INTERACTIVE_MARKER));
check("validateView selects the interactive profile and passes", validateView(page).ok, validateView(page).failures);

const cspContent = /<meta http-equiv="Content-Security-Policy" content="([^"]*)">/.exec(page)[1].replaceAll("&#x27;", "'");
const inlineRuntime = /<script>([\s\S]*?)<\/script>/.exec(page)[1]; // portability-ok: embedded node JavaScript regex, not a shell tool pattern
const inlineStyle = /<style>([\s\S]*?)<\/style>/.exec(page)[1]; // portability-ok: embedded node JavaScript regex, not a shell tool pattern
check("the inlined runtime is the shipped runtime, byte for byte", inlineRuntime === runtime);
check(
  "the script-src hash is the SHA-256 of the inlined runtime",
  cspContent.includes(`script-src 'sha256-${sha(inlineRuntime)}'`),
  cspContent,
);
check(
  "the style-src hash is the SHA-256 of the page's style element",
  cspContent.includes(`style-src 'sha256-${sha(inlineStyle)}'`),
);
check(
  "the policy sets default-src, base-uri and form-action to none",
  /^default-src 'none'; .*; base-uri 'none'; form-action 'none'$/.test(cspContent),
  cspContent,
);
check(
  "the policy allows data: images and fonts and no other source",
  cspContent.replace(/'sha256-[^']*'/g, "HASH") ===
    "default-src 'none'; script-src HASH; style-src HASH; img-src data:; font-src data:; base-uri 'none'; form-action 'none'",
  cspContent,
);
check(
  "the policy is the first element in head after the charset",
  /<head><!--[^>]*-->\s*<meta charset="utf-8"><meta http-equiv="Content-Security-Policy"/.test(page), // portability-ok: embedded node JavaScript regex, not a shell tool pattern
);

const evil = buildView({ profile: "interactive", template, data: hostileData });
const dataBody = /<script type="application\/json" id="rv-data">([\s\S]*?)<\/script>/.exec(evil)[1]; // portability-ok: embedded node JavaScript regex, not a shell tool pattern
check("hostile data builds and the page still validates", validateView(evil).ok, validateView(evil).failures);
check("the data block holds no raw <", !dataBody.includes("<"));
check("the page carries exactly two script elements", (evil.match(/<script/gi) ?? []).length === 2);
check(
  "the data block parses back to the input with JSON.parse",
  JSON.stringify(JSON.parse(dataBody)) === JSON.stringify(hostileData),
);
check("no hostile string reaches the markup outside the data block", !evil.replace(dataBody, "").includes("pwned"));

// Templates that break the interactive profile.
const swap = (from, to) => template.replace(from, to);
const bodyOpen = '<main class="page">';
const rejects = {
  "inline script": swap(bodyOpen, `${bodyOpen}<script>alert(1)</script>`),
  "external script": swap(bodyOpen, `${bodyOpen}<script src="x.js"></script>`),
  "event handler": swap(bodyOpen, `${bodyOpen}<div onclick="alert(1)">x</div>`),
  "uppercase handler": swap(bodyOpen, `${bodyOpen}<div ONMOUSEOVER="alert(1)">x</div>`),
  "javascript: link": swap(bodyOpen, `${bodyOpen}<a href="javascript:alert(1)">x</a>`),
  "off-page link": swap(bodyOpen, `${bodyOpen}<a href="https://evil.example/">x</a>`),
  "iframe": swap(bodyOpen, `${bodyOpen}<iframe></iframe>`),
  "object": swap(bodyOpen, `${bodyOpen}<object></object>`),
  "embed": swap(bodyOpen, `${bodyOpen}<embed>`),
  "form": swap(bodyOpen, `${bodyOpen}<form></form>`),
  "base": swap("<title>", '<base href="#x"><title>'),
  "link": swap("<title>", "<link rel=stylesheet><title>"),
  "img": swap(bodyOpen, `${bodyOpen}<img alt="x">`),
  "template element": swap(bodyOpen, `${bodyOpen}<template></template>`),
  "noscript": swap(bodyOpen, `${bodyOpen}<noscript></noscript>`),
  "svg script": swap(bodyOpen, `${bodyOpen}<svg><script>alert(1)</script></svg>`),
  "svg foreignObject": swap(bodyOpen, `${bodyOpen}<svg><foreignObject></foreignObject></svg>`),
  "svg use": swap(bodyOpen, `${bodyOpen}<svg><use href="#a"></use></svg>`),
  "svg image": swap(bodyOpen, `${bodyOpen}<svg><image></image></svg>`),
  "svg feImage": swap(bodyOpen, `${bodyOpen}<svg><feImage></feImage></svg>`),
  "svg animate": swap(bodyOpen, `${bodyOpen}<svg><animate></animate></svg>`),
  "svg set": swap(bodyOpen, `${bodyOpen}<svg><set></set></svg>`),
  "svg style": swap(bodyOpen, `${bodyOpen}<svg><style>rect{}</style></svg>`),
  "svg xml:base": swap(bodyOpen, `${bodyOpen}<svg xml:base="https://evil.example/"></svg>`),
  "svg remote href": swap(bodyOpen, `${bodyOpen}<svg><path xlink:href="https://evil.example/"></path></svg>`),
  "svg remote url()": swap(bodyOpen, `${bodyOpen}<svg><rect fill="url(https://evil.example/)"></rect></svg>`),
  "http-equiv refresh": swap("<title>", '<meta http-equiv="refresh" content="0;url=https://evil.example/"><title>'),
  "style attribute": swap(bodyOpen, `${bodyOpen}<div style="color:red">x</div>`),
  "style @import": swap("* { box-sizing", "@import x; * { box-sizing"),
  "style url()": swap("* { box-sizing", "body { background: url(x) } * { box-sizing"),
  "style image-set() string URL": swap("* { box-sizing", 'body { background-image: image-set("https://evil.example/pixel.png" 1x) } * { box-sizing'),
  "an image data URL outside the logo slot": swap("* { box-sizing", "body { background-image: url(data:image/png;base64,AA==) } * { box-sizing"),
  "a font data URL outside @font-face": swap("* { box-sizing", "body { background: url(data:font/woff2;base64,AA==) } * { box-sizing"),
  "an SVG data URL in the logo slot": swap("* { box-sizing", ".rv-logo { background-image: url(data:image/svg+xml;base64,AA==) } * { box-sizing"),
  "a remote URL in @font-face": swap("* { box-sizing", "@font-face { src: url(https://evil.example/f.woff2) } * { box-sizing"),
  "a font data URL behind a comment that fakes @font-face": swap("* { box-sizing", ".x { /*}@font-face{*/ background: url(data:font/woff2;base64,AA==) } * { box-sizing"),
  "img with a data URL": swap(bodyOpen, `${bodyOpen}<img src="data:image/png;base64,AA==" alt="x">`),
  "a data URL link": swap(bodyOpen, `${bodyOpen}<a href="data:image/png;base64,AA==">x</a>`),
  "a data URL in an svg fill": swap(bodyOpen, `${bodyOpen}<svg><rect fill="url(data:image/png;base64,AA==)"></rect></svg>`),
  "a data URL in an svg href": swap(bodyOpen, `${bodyOpen}<svg><path xlink:href="data:image/png;base64,AA=="></path></svg>`),
  "a data URL in a style attribute": swap(bodyOpen, `${bodyOpen}<div style="background:url(data:image/png;base64,AA==)">x</div>`),
  "second style element": swap("</head>", "<style>p{}</style></head>"),
  "slot in an interactive template": swap(bodyOpen, `${bodyOpen}<p>{{title}}</p>`),
  "data pre-fills a textarea": swap('data-rv-note="note"', 'data-rv-note="note" data-rv-text="title"'),
  "data pre-fills an input": swap('id="find"', 'id="find" data-rv-text="title"'),
  "a count pre-fills a textarea": swap('data-rv-note="note"', 'data-rv-note="note" data-rv-count="findings"'),
  "a count pre-fills an input": swap('id="find"', 'id="find" data-rv-count="findings"'),
  "a list inside a select": swap(bodyOpen, `${bodyOpen}<select data-rv-each="findings"><option>x</option></select>`),
  "data bound into style": swap("<style>", '<style data-rv-text="title">'),
  "data bound into title": swap("<title>", '<title data-rv-text="title">'),
  "data bound into head": swap("<head>", '<head data-rv-text="title">'),
  "data bound into html": swap('<html lang="en">', '<html lang="en" data-rv-count="findings">'),
  "data bound into meta": swap('<meta charset="utf-8">', '<meta charset="utf-8" data-rv-text="title">'),
  "non-opaque id": swap('id="find"', 'id="src/app.js"'),
  "second rv-data id": swap(bodyOpen, `${bodyOpen}<div id="rv-data"></div>`),
  "prose in a value attribute": swap(bodyOpen, `${bodyOpen}<input type="checkbox" value="approve and merge">`),
  "non-opaque data attribute": swap('data-rv-copy="triage"', 'data-rv-copy="Approve this PR"'),
  "unknown data attribute": swap(bodyOpen, `${bodyOpen}<div data-x="a"></div>`),
  "file input": swap('type="search"', 'type="file"'),
  "submit button": swap('type="button" data-rv-copy', 'type="submit" data-rv-copy'),
  "comment hiding a script": swap(bodyOpen, `${bodyOpen}<!--<script>alert(1)</script>-->`),
  "unescaped quote in text": swap("<h2>Send", "<h2>\"Send"),
  "no charset first in head": swap('<meta charset="utf-8">\n', ""),
};
for (const [name, bad] of Object.entries(rejects)) {
  check(`rejects a template with: ${name}`, failuresOf(() => buildView({ profile: "interactive", template: bad, data: sample })) !== null);
}
const branded = swap(
  "* { box-sizing",
  ":root { --mono: ui-monospace, 'SF Mono', Menlo, monospace; } :root[data-theme=\"dark\"] { color-scheme: dark; } main > header { margin: 0; } .rv-logo { background-image: url(data:image/png;base64,iVBORw0KGgo=) } @font-face { font-family: 'Brand Serif'; src: url(data:font/woff2;base64,d09GMgABAAA=) } * { box-sizing",
);
check(
  "accepts a data URL in the logo slot, quoted fonts, attribute selectors and child combinators in style",
  failuresOf(() => buildView({ profile: "interactive", template: branded, data: sample })) === null,
  failuresOf(() => buildView({ profile: "interactive", template: branded, data: sample })),
);
check(
  "rejects raw < inside a style body",
  (failuresOf(() => buildView({ profile: "interactive", template: swap("* { box-sizing", "/* <img src=x> */ * { box-sizing"), data: sample })) ?? []).includes("style"),
);
const smuggledStyleTemplate =
  '<!doctype html><html lang="en"><head><meta charset="utf-8"><title>t</title><!-- <style> -->unescaped "payload" & \'quotes\'</style> --></head><body><p data-rv-text="title">x</p></body></html>';
check(
  "rejects a comment-smuggled <style> hiding unescaped text",
  (failuresOf(() => buildView({ profile: "interactive", template: smuggledStyleTemplate, data: sample })) ?? []).includes("unescaped"),
);
check(
  "accepts an in-page link as a fragment reference",
  failuresOf(() => buildView({ profile: "interactive", template: swap(bodyOpen, `${bodyOpen}<a href="#note">Jump to the reply</a>`), data: sample })) === null,
);
check(
  "accepts builder-generated SVG with fragment references",
  failuresOf(() =>
    buildView({
      profile: "interactive",
      template: swap(
        bodyOpen,
        `${bodyOpen}<svg viewBox="0 0 10 10" role="img"><defs><linearGradient id="g"><stop offset="0" stop-color="#000"></stop></linearGradient></defs><rect width="10" height="10" fill="url(#g)"></rect></svg>`,
      ),
      data: sample,
    }),
  ) === null,
);
const cssTemplate =
  '<!doctype html><html><head><meta charset="utf-8"><style data-rv-text="css"></style></head><body><p data-rv-text="name">x</p></body></html>';
const cssData = { name: "hi", css: "body{background:url(http://127.0.0.1:8765/beacon)}" };
check(
  "refuses data bound into a style element",
  (failuresOf(() => buildView({ profile: "interactive", template: cssTemplate, data: cssData })) ?? []).includes("binding-on:style"),
);
check("rejects data that is not an object", failuresOf(() => buildView({ profile: "interactive", template, data: "x" })) !== null);
check("rejects an unknown profile", failuresOf(() => buildView({ profile: "full", template, data: sample })) !== null);

// Pages tampered after the build.
const tampered = {
  "an edited runtime": page.replace("use strict", "use  strict"),
  "a third script": page.replace("</body>", "<script>alert(1)</script></body>"),
  "a removed policy": page.replace(/<meta http-equiv="Content-Security-Policy"[^>]*>/, ""),
  "a widened policy": page.replace("default-src &#x27;none&#x27;", "default-src *"),
  "a refresh meta": page.replace("<title>", '<meta http-equiv="refresh" content="0"><title>'),
  "a comment opener in the data block": page.replace('id="rv-data">{', 'id="rv-data">{"a":"<!--<script>",'),
  "raw < in the data block": page.replace('id="rv-data">{', 'id="rv-data">{"a":"<b>",'),
  "a data block that is not JSON": page.replace('id="rv-data">{', 'id="rv-data">x{'),
  "a handler added after stamping": page.replace(bodyOpen, '<main class="page" onclick="x()">'),
};
for (const [name, bad] of Object.entries(tampered)) {
  check(`validator rejects a page with ${name}`, !validateInteractivePage(bad, runtime).ok);
}
// ------------------------------------------- Claude-interactive (rule 9)
const policyOf = (html) => /<meta http-equiv="Content-Security-Policy" content="[^"]*">/.exec(html)[0];
const bridged = buildView({ profile: "interactive", template, data: sample, connect: "http://127.0.0.1:8765" });
check("a page built with connect validates", validateView(bridged).ok, validateView(bridged).failures);
check(
  "connect adds one connect-src naming the bridge origin, last",
  bridged.includes("form-action &#x27;none&#x27;; connect-src http://127.0.0.1:8765\">"),
);
check("a page built without connect carries no connect-src", !policyOf(page).includes("connect-src"));
for (const bad of ["http://localhost:8765", "https://127.0.0.1:8765", "http://127.0.0.1:99999", "http://127.0.0.1:0", "http://127.0.0.1:8765 https://evil.example", "http://127.0.0.1"]) {
  check(`rejects connect ${bad}`, (failuresOf(() => buildView({ profile: "interactive", template, data: sample, connect: bad })) ?? []).includes("connect"));
}
check("rejects connect on a report", failuresOf(() => buildView({ profile: "report", template: "<p>x</p>", data: {}, connect: "http://127.0.0.1:8765" })) !== null);
const connectTampered = {
  "a connect-src moved to another origin": bridged.replace("connect-src http://127.0.0.1:8765", "connect-src https://evil.example"),
  "a connect-src widened to any origin": bridged.replace("connect-src http://127.0.0.1:8765", "connect-src *"),
  "a second origin in connect-src": bridged.replace("connect-src http://127.0.0.1:8765", "connect-src http://127.0.0.1:8765 https://evil.example"),
  "a connect-src added to a plain page": page.replace("form-action &#x27;none&#x27;\">", "form-action &#x27;none&#x27;; connect-src https://evil.example\">"),
  "a connect-src to an out-of-range port": bridged.replace("connect-src http://127.0.0.1:8765", "connect-src http://127.0.0.1:99999"),
};
for (const [name, bad] of Object.entries(connectTampered)) {
  check(`validator rejects a page with ${name}`, !validateInteractivePage(bad, runtime).ok);
}
check(
  "data naming a bridge origin never reaches the policy the runtime reads",
  policyOf(buildView({ profile: "interactive", template, data: { ...sample, title: "x; connect-src http://127.0.0.1:1" } })) === policyOf(page),
);

// ---------------------------------------------------- page title (rule 5)
const titleOf = (html) => /<title>([^<]*)<\/title>/.exec(html)?.[1];
const hostileTitle = "Fix </title><script>alert(1)</script> & <b>it</b>";
const escapedTitle = "Fix &lt;/title&gt;&lt;script&gt;alert(1)&lt;/script&gt; &amp; &lt;b&gt;it&lt;/b&gt;";
const titled = buildView({ profile: "interactive", template, data: sample, title: hostileTitle });
check("a page built with a hostile title validates", validateView(titled).ok, validateView(titled).failures);
check("the title element holds the title as escaped text", titleOf(titled) === escapedTitle, titleOf(titled));
check("a hostile title adds no script element", (titled.match(/<script/gi) ?? []).length === 2);
check("a hostile title adds no title element", (titled.match(/<title/gi) ?? []).length === 1 && (titled.match(/<\/title/gi) ?? []).length === 1);
check("a page built without a title keeps the template's", titleOf(page) === titleOf(template) && titleOf(page) !== undefined);
check("a blank title keeps the template's", titleOf(buildView({ profile: "interactive", template, data: sample, title: " \n\t " })) === titleOf(template));
const longTitle = titleOf(buildView({ profile: "interactive", template, data: sample, title: `  a\n\tb  ${"x".repeat(200)}` }));
check(
  "a title's whitespace collapses and a long title is cut to 80 characters",
  [...longTitle].length === 80 && longTitle.startsWith("a b xxx") && longTitle.endsWith("…"),
  longTitle,
);
check("a title drops bidi overrides and zero-width marks", titleOf(buildView({ profile: "interactive", template, data: sample, title: "a\u202eb\u200bc" })) === "abc");
check("a title that is not a string is refused", (failuresOf(() => buildView({ profile: "interactive", template, data: sample, title: 7 })) ?? []).includes("title"));
const untitled = template.replace(/<title>[^<]*<\/title>/, "");
check(
  "a title for a template with no title element is refused",
  (failuresOf(() => buildView({ profile: "interactive", template: untitled, data: sample, title: "t" })) ?? []).includes("title-element"),
);
check("a template with no title element still builds without a title", failuresOf(() => buildView({ profile: "interactive", template: untitled, data: sample })) === null);
check("a template with no title element builds with a blank title", failuresOf(() => buildView({ profile: "interactive", template: untitled, data: sample, title: " " })) === null);

const unmarked = page.replace(/<!-- rv-gen:view-builder-interactive sha256:[0-9a-f]{64} -->/, "");
check("a page without the interactive marker falls back to the report profile and fails", !validateView(unmarked).ok);

// ------------------------------------------------------------ report profile
const reportTemplate = [
  "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><title>{{title}}</title>",
  "<style>body { margin: 0 }</style></head><body><section><h1>{{title}}</h1>",
  "<ol>{{#each findings}}<li><code>{{file}}</code> {{what}}<ol>{{#each evidence}}<li>{{.}}</li>{{/each}}</ol></li>{{/each}}</ol>",
  "</section></body></html>",
].join("");
const report = buildView({ profile: "report", template: reportTemplate, data: hostileData });
check("the report profile builds a page from hostile data", validateRenderedPage(report).ok, validateRenderedPage(report).failures);
check("validateView selects the report profile for it", validateView(report).ok);
const markerData = { title: "t", findings: [{ file: "f", what: INTERACTIVE_MARKER, evidence: [] }] };
const markerReport = buildView({ profile: "report", template: reportTemplate, data: markerData });
check("report text naming the interactive marker still validates as a report", validateView(markerReport).ok, validateView(markerReport).failures);
const missingCheck = spawnSync(process.execPath, [`${root}/lib/view-builder.mjs`, "--check", "/no/such/page.html"], { encoding: "utf8" });
check("--check on an unreadable path exits 2", missingCheck.status === 2, missingCheck.status);
check("the report page carries no script", !/<script/i.test(report));
check("hostile text is escaped in the report", report.includes("&lt;/script&gt;&lt;script&gt;") && !report.includes("<img"));
check("prototype keys are not read as data", !report.includes("polluted"));
const titledReport = buildView({ profile: "report", template: reportTemplate, data: hostileData, title: hostileTitle });
check("a report built with a hostile title validates", validateView(titledReport).ok, validateView(titledReport).failures);
check("a report's title element holds the title as escaped text", titleOf(titledReport) === escapedTitle, titleOf(titledReport));
check("a report title adds no script element", !/<script/i.test(titledReport));
check(
  "a title naming a slot stays text in a report",
  titleOf(buildView({ profile: "report", template: reportTemplate, data: hostileData, title: "{{title}}" })) === "{{title}}",
);
const reportRejects = {
  "a slot inside a tag": reportTemplate.replace("<section>", '<section title="{{title}}">'),
  "a slot inside style": reportTemplate.replace("margin: 0", "margin: {{title}}"),
  "an unclosed each": reportTemplate.replace("{{/each}}</ol></li>", "</ol></li>"),
  "a stray close": `${reportTemplate}{{/each}}`,
  "an unknown slot": reportTemplate.replace("{{what}}", "{{what | raw}}"),
  "a script tag": reportTemplate.replace("<section>", "<section><script></script>"),
};
for (const [name, bad] of Object.entries(reportRejects)) {
  check(`report profile rejects ${name}`, failuresOf(() => buildView({ profile: "report", template: bad, data: sample })) !== null);
}

// -------------------------------------------------------- runtime sink lint
const code = runtime.replace(/^\s*\/\/.*$/gm, ""); // portability-ok: embedded node JavaScript regex, not a shell tool pattern
const forbidden = {
  "innerHTML": /innerHTML/, "outerHTML": /outerHTML/, "insertAdjacentHTML": /insertAdjacentHTML/,
  "document.write": /document\.write/, "eval": /\beval\s*\(/, "new Function": /new\s+Function/, // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  "setTimeout": /setTimeout/, "setInterval": /setInterval/, "location": /location/,
  // The theme toggle's two fixed names are the only attributes the runtime sets; neither takes data.
  "setAttribute": /setAttributeNS|setAttribute\((?!"(?:data-theme|aria-pressed)", )/, "style": /\.style\b|cssText/, // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  "src": /\.src\b/, "srcdoc": /srcdoc/, "on* property": /\.on[a-z]+\s*=/, // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  "storage": /localStorage|sessionStorage|indexedDB|document\.cookie/,
  "network beyond fetch and EventSource": /XMLHttpRequest|WebSocket|sendBeacon|import\s*\(/, // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  "window globals": /\bwindow\./, // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  // Selectors are string literals, or scoped()'s parameter, whose callers pass literals.
  "selector from data": /(?:querySelector(?:All)?|matches|closest)(?:\?\.)?\((?!"|selector\))|\bscoped\([a-z]+, (?!")/, // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  "script text": /<!--|<script|<\/script/i,
};
for (const [name, re] of Object.entries(forbidden)) {
  check(`runtime uses no ${name}`, !re.test(code), (code.match(re) ?? [])[0]);
}
check(
  "every network call goes to the session-bridge origin read from the page's policy",
  (code.match(/fetch\s*\(|EventSource\s*\(/g) ?? []).length === 3 && // portability-ok: embedded node JavaScript regex, not a shell tool pattern
    (code.match(/(?:fetch|new EventSource)\(`\$\{(?:session\.)?origin\}\/(?:api\/token|api\/action|events)`/g) ?? []).length === 3, // portability-ok: embedded node JavaScript regex, not a shell tool pattern
);
check(
  "the runtime parses only the data block and the bridge's state frames",
  (code.match(/JSON\.parse\(/g) ?? []).length === 2 && /JSON\.parse\(block\.textContent\)/.test(code) && /JSON\.parse\(event\.data\)/.test(code), // portability-ok: embedded node JavaScript regex, not a shell tool pattern
);
check("the only href the runtime sets is the blob: object URL", (code.match(/\.href\s*=/g) ?? []).length === 1 && /anchor\.href = url;/.test(code) && /const url = URL\.createObjectURL\(/.test(code)); // portability-ok: embedded node JavaScript regex, not a shell tool pattern
check("the runtime writes data only through textContent", !/\.(innerText|value)\s*=\s*text/.test(code)); // portability-ok: embedded node JavaScript regex, not a shell tool pattern
// A blocked download raises no error and fires no event, so no status may claim the file was saved.
check("the runtime never says it saved a file", !runtime.includes("Saved the file"));

// ------------------------------------------------------ element list parity
// The validator's FORM_CONTROLS and UNBINDABLE and the runtime's UNBOUND name the
// same elements; one accepting a binding the other drops is the drift this catches.
const setLiteral = (source, name) => {
  const m = source.match(new RegExp(`const ${name} = new Set\\(\\[([^\\]]*)\\]\\);`)); // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  // Any member other than a double-quoted string (a spread, a single-quoted string) is unread.
  if (!m || !/^\s*(?:"[^"]+"\s*(?:,\s*|$))*$/.test(m[1])) return null; // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  return [...m[1].matchAll(/"([^"]+)"/g)].map((x) => x[1]).sort(); // portability-ok: embedded node JavaScript regex, not a shell tool pattern
};
const builderSource = readFileSync(`${root}/lib/view-builder.mjs`, "utf8");
const formControls = setLiteral(builderSource, "FORM_CONTROLS");
const unbindable = setLiteral(builderSource, "UNBINDABLE");
const unbound = setLiteral(runtime, "UNBOUND");
check("the builder declares FORM_CONTROLS and UNBINDABLE as Set literals", formControls !== null && unbindable !== null);
check("the runtime declares UNBOUND as a Set literal", unbound !== null);
if (formControls && unbindable && unbound) {
  const builderElements = [...new Set([...formControls, ...unbindable])].sort();
  check(
    "the runtime's UNBOUND names exactly the builder's FORM_CONTROLS and UNBINDABLE",
    JSON.stringify(builderElements) === JSON.stringify([...new Set(unbound)].sort()) && unbound.length === new Set(unbound).size,
    `builder only: ${builderElements.filter((e) => !unbound.includes(e)).join(" ") || "-"}; runtime only: ${unbound.filter((e) => !builderElements.includes(e)).join(" ") || "-"}`,
  );
}

// ---------------------------------------------------- generated plugin copy
const copy = await import(pathToFileURL(`${root}/plugins/review/lib/view-builder.mjs`).href);
const copyPage = copy.buildView({ profile: "interactive", template, data: sample });
check("the review plugin's copy builds a page that passes its own validator", copy.validateView(copyPage).ok, copy.validateView(copyPage).failures);
check("the copy inlines its own runtime copy", copyPage.includes("GENERATED from lib/view-runtime.js"));

// ----------------------------------------------------------- browser check
if (!chrome) {
  console.log("SKIP: browser check, no Chrome or Chromium found (set CHROME to run it)");
} else {
  const load = (url) =>
    spawnSync(chrome, ["--headless", "--no-sandbox", "--disable-gpu", "--dump-dom", url], { encoding: "utf8", timeout: 60000 }).stdout ?? "";
  const dump = (html, name) => {
    const file = `${work}/${name}.html`;
    writeFileSync(file, html);
    return load(pathToFileURL(file).href);
  };
  const good = dump(page, "sample");
  check("browser: the runtime runs under the page's policy from file://", good.includes('class="rv-ready"'), good.slice(0, 200));
  check("browser: list rows render with builder ids", good.includes('id="findings-3"') && good.includes('id="findings-1-evidence-2"'));
  check("browser: a page from file:// keeps its download button", /<button[^>]*data-rv-download="triage"/.test(good)); // portability-ok: embedded node JavaScript regex, not a shell tool pattern

  // The server runs in its own process: spawnSync blocks this one's event loop while Chrome loads.
  const server = spawn(
    process.execPath,
    [
      "-e",
      `const http = require("node:http"); const { readFileSync } = require("node:fs"); const { basename } = require("node:path");
       const s = http.createServer((req, res) => {
         try { res.writeHead(200, { "Content-Type": "text/html" }).end(readFileSync(process.argv[1] + "/" + basename(req.url))); }
         catch { res.writeHead(404).end(); }
       });
       s.listen(0, "127.0.0.1", () => console.log(s.address().port));`,
      work,
    ],
    { stdio: ["ignore", "pipe", "inherit"] },
  );
  try {
    const port = await new Promise((resolve, reject) => {
      server.stdout.once("data", (chunk) => resolve(Number(String(chunk).trim())));
      server.once("exit", () => reject(new Error("the page server exited before listening")));
    });
    const elsewhere = load(`http://localhost:${port}/sample.html`);
    check("browser: a page served from another origin still runs", elsewhere.includes('class="rv-ready"'), elsewhere.slice(0, 200));
    check("browser: a page served from another origin has no download button", !/<button[^>]*data-rv-download/.test(elsewhere)); // portability-ok: embedded node JavaScript regex, not a shell tool pattern
    const loopback = load(`http://127.0.0.1:${port}/sample.html`);
    check("browser: a page served from 127.0.0.1 keeps its download button", /<button[^>]*data-rv-download="triage"/.test(loopback), loopback.slice(0, 200)); // portability-ok: embedded node JavaScript regex, not a shell tool pattern
  } finally {
    server.kill();
  }
  const bad = dump(evil, "hostile");
  check("browser: the hostile page renders", bad.includes('class="rv-ready"'));
  check("browser: no hostile script or handler ran", !/<html[^>]*pwned|<title>pwned/.test(bad));
  check("browser: hostile markup stays text", !/<img|<svg onload|<a href="javascript/i.test(bad) && bad.includes("&lt;img src=x"));
  check(
    "browser: a page with no session says it is not connected",
    good.includes("No session is connected. Copy your reply and paste it into the session."),
  );
  const offline = dump(bridged, "bridged-offline");
  check(
    "browser: a bridged page with no server stays usable and says it is not connected",
    offline.includes('class="rv-ready"') && offline.includes("No session is connected."),
    offline.slice(0, 200),
  );
  const blocked = dump(page.replace("use strict", "use  strict"), "blocked");
  check("browser: a runtime that does not match its hash is blocked", !blocked.includes('class="rv-ready"') && blocked.includes("<main"));
}

// ------------------------------------------------------- artifact protocol v5 view retention (#22559)
{
  const { existsSync, mkdirSync, readdirSync, utimesSync } = await import("node:fs");
  const { join } = await import("node:path");
  const vb = await import(lib("view-builder.mjs"));
  check("VIEW_RETENTION_LIMIT is 10", vb.VIEW_RETENTION_LIMIT === 10);
  check(
    "resolveViewDir prefers CLAUDE_PLUGIN_DATA/views when set",
    typeof vb.resolveViewDir === "function" &&
      vb.resolveViewDir("demo-views", { CLAUDE_PLUGIN_DATA: `${work}/pdata` }) === join(`${work}/pdata`, "views"),
  );
  check(
    "resolveViewDir falls back to OS temp when CLAUDE_PLUGIN_DATA is unset",
    typeof vb.resolveViewDir === "function" &&
      vb.resolveViewDir("demo-views", {}).endsWith("demo-views"),
  );
  check(
    "pruneViews and writeViewArtifact are exported",
    typeof vb.pruneViews === "function" && typeof vb.writeViewArtifact === "function",
  );
  const vdir = join(work, "prune-test-views");
  mkdirSync(vdir, { recursive: true });
  const baseSec = 1_700_000_000;
  for (let i = 1; i <= 15; i += 1) {
    const f = join(vdir, `view-${String(i).padStart(2, "0")}.html`);
    writeFileSync(f, `<html>${i}</html>`);
    const t = new Date((baseSec + i * 10) * 1000);
    utimesSync(f, t, t);
  }
  const current = join(vdir, "current-run.html");
  writeFileSync(current, "<html>current</html>");
  const oldTime = new Date((baseSec - 1000) * 1000);
  utimesSync(current, oldTime, oldTime);

  const res = vb.pruneViews(vdir, { keep: 10, keepPaths: [current] });
  const remaining = readdirSync(vdir).sort();
  check("pruneViews keeps exactly 10 entries", remaining.length === 10, `got ${remaining.length}: ${remaining}`);
  check("pruneViews never deletes a view written in the current run even with older mtime", existsSync(current));
  check("pruneViews retains newest 9 older views alongside current run", remaining.includes("view-15.html") && remaining.includes("view-07.html") && !remaining.includes("view-06.html"), remaining.join(","));
  check("pruneViews reports removed count", res.removed.length === 6, `removed=${res.removed.length}`);

  const rdir = join(work, "prune-test-run-dirs");
  mkdirSync(rdir, { recursive: true });
  for (let i = 1; i <= 12; i += 1) {
    const sub = join(rdir, `run-${String(i).padStart(2, "0")}`);
    mkdirSync(sub, { recursive: true });
    writeFileSync(join(sub, "digest.html"), `<html>${i}</html>`);
    const t = new Date((baseSec + i * 10) * 1000);
    utimesSync(sub, t, t);
  }
  const currentRun = join(rdir, "run-current");
  mkdirSync(currentRun, { recursive: true });
  writeFileSync(join(currentRun, "digest.html"), "<html>current</html>");
  utimesSync(currentRun, oldTime, oldTime);
  const liveServer = join(rdir, "live-view-server");
  mkdirSync(liveServer, { recursive: true });
  writeFileSync(join(liveServer, ".view-session.json"), '{"port":8765}');
  utimesSync(liveServer, oldTime, oldTime);

  const dirRes = vb.pruneViews(rdir, { keep: 10, keepPaths: [currentRun] });
  const remainingDirs = readdirSync(rdir).sort();
  check("pruneViews prunes older run subdirectories beyond newest 10", !existsSync(join(rdir, "run-01")) && !existsSync(join(rdir, "run-03")) && existsSync(join(rdir, "run-04")), remainingDirs.join(","));
  check("pruneViews preserves current run subdirectory even with older mtime", existsSync(currentRun));
  check("pruneViews skips view-bridge server dirs holding .view-session.json", existsSync(liveServer));
  check("pruneViews removed exactly 3 oldest run subdirectories", dirRes.removed.length === 3 && remainingDirs.length === 11, `removed=${dirRes.removed.length} remaining=${remainingDirs.join(",")}`);

  const wdir = join(work, "write-artifact-views");
  mkdirSync(wdir, { recursive: true });
  for (let i = 1; i <= 12; i += 1) {
    const f = join(wdir, `prior-${String(i).padStart(2, "0")}.html`);
    writeFileSync(f, `<html>${i}</html>`);
    const t = new Date((baseSec + i * 10) * 1000);
    utimesSync(f, t, t);
  }
  const written = vb.writeViewArtifact({ dir: wdir, filename: "latest.html", content: "<html>new</html>" });
  const afterWrite = readdirSync(wdir).sort();
  check("writeViewArtifact keeps 10 and preserves newly written file", afterWrite.length === 10 && existsSync(written), afterWrite.join(","));
}

if (failed) {
  console.error(`${failed} check(s) failed`);
  process.exit(1);
}
console.log("all view-builder checks passed");
NODE
