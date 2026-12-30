import fs from "node:fs/promises";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { chromium } from "playwright";

import { checkHtmlLinks } from "./lib/link-check.js";
import { openDeck } from "./lib/open-deck.js";
import { deckPath, loadSlidesData, shotsDir } from "./lib/paths.js";
import { print } from "./lib/print.js";
import { validateDeck } from "./lib/schema.js";
import { formatUrlDisplay } from "./lib/url-display.js";
import { countPptxSlides } from "./lib/validate-pptx.js";

let slidesData;
try {
  slidesData = await loadSlidesData();
} catch (err) {
  console.error(
    `validate.js: could not load slides-data.js — run \`node emit-slides-data.js\` first to generate it.\n  (${err.message})`,
  );
  process.exit(1);
}
const { meta, theme, slides, providerLogos } = slidesData;
const HTML = deckPath(meta.meetingNumber, "html");
const HTML_URL = pathToFileURL(HTML).href;
const PDF = deckPath(meta.meetingNumber, "pdf");
const PPTX = deckPath(meta.meetingNumber, "pptx");
const SHOTS_DIR = shotsDir();
for (const f of await fs.readdir(SHOTS_DIR).catch(() => [])) {
  if (/\.(png|json)$/i.test(f)) {
    await fs.unlink(path.join(SHOTS_DIR, f)).catch(() => {});
  }
}
await fs.mkdir(SHOTS_DIR, { recursive: true });

const issues = { blocking: [], warnings: [] };

const collectSectionOverflows = () =>
  [...document.querySelectorAll("main#deck > section.section")]
    .filter((s) => !["open", "qa"].includes(s.id) && s.scrollWidth > s.clientWidth + 4)
    .map((s) => ({ id: s.id, sw: s.scrollWidth, cw: s.clientWidth }));

print("\n[1/7] Schema (Zod) ...");
try {
  validateDeck({ meta, theme, providerLogos, slides });
  print("  ✓ slides-data.js shape OK");
} catch (e) {
  issues.blocking.push(`Schema: ${e.message}`);
  print(`  ✗ ${e.message}`);
}

print("\n[2/7] HTML render + URL/headline coverage ...");
const browser = await chromium.launch({ headless: true });
const context = await browser.newContext({ viewport: { width: 1600, height: 900 } });
const page = await context.newPage();

const consoleErrs = [];
const externalRenderRequests = [];
page.on("pageerror", (e) => consoleErrs.push(`PAGEERR: ${e.message}`));
page.on("console", (m) => {
  if (m.type() === "error") consoleErrs.push(`CONSOLE: ${m.text()}`);
});
await openDeck(page, HTML_URL, { onExternalRequest: (url) => externalRenderRequests.push(url) });

const total = slides.length;
const sectionIds = await page.evaluate(() =>
  [...document.querySelectorAll("main#deck > section.section")].map((s) => s.id),
);

for (const [i, id] of sectionIds.entries()) {
  await page.evaluate((sid) => {
    document.getElementById(sid)?.scrollIntoView({ behavior: "instant", block: "start" });
  }, id);
  await page.waitForTimeout(180);
  const shotPath = path.join(SHOTS_DIR, `section-${String(i + 1).padStart(2, "0")}-${id}.png`);
  await page.screenshot({ path: shotPath, fullPage: false });
}

const pageData = await page.evaluate(() => ({
  urls: Array.from(document.querySelectorAll(".news-url")).map((a) => a.href),
  headlines: Array.from(document.querySelectorAll(".news-headline, .pattern-headline")).map((s) =>
    s.innerText.trim(),
  ),
}));
pageData.sectionOverflows = await page.evaluate(collectSectionOverflows);

await context.close();

const allUrls = new Set();
const bullets = slides.flatMap((s) => s.bullets || []);
const items = slides.flatMap((s) => s.items || []);
for (const entry of [...bullets, ...items]) for (const u of entry.urls || []) allUrls.add(u);

const expectedHeadlines = slides.flatMap((s) => [
  ...(s.bullets || []).map((b) => b.title),
  ...(s.type === "patterns" ? (s.items || []).map((it) => it.title) : []),
]);

const normUrl = (u) => u.replace(/\/+$/, "");
const renderedUrlSet = new Set(pageData.urls.map(normUrl));
const urlMismatches = [...allUrls].filter((u) => !renderedUrlSet.has(normUrl(u)));
const headlineMismatches = expectedHeadlines.filter(
  (exp) => !pageData.headlines.some((h) => h.startsWith(exp.slice(0, 30))),
);

print(`  Sections rendered:      ${sectionIds.length}`);
print(`  Expected URLs (source): ${allUrls.size}`);
print(`  Rendered (DOM):         ${pageData.urls.length}`);
print(`  Missing URLs:           ${urlMismatches.length}`);
print(`  Missing headlines:      ${headlineMismatches.length}`);
print(`  Console errors:         ${consoleErrs.length}`);
if (urlMismatches.length) issues.blocking.push(`URL coverage: ${urlMismatches.length} missing`);
if (headlineMismatches.length)
  issues.blocking.push(`Headline coverage: ${headlineMismatches.length} missing`);
if (consoleErrs.length) issues.blocking.push(`Console errors: ${consoleErrs.length}`);
if (externalRenderRequests.length) {
  issues.blocking.push(`External render requests: ${externalRenderRequests.length}`);
}

print(`\n[3/7] Section horizontal overflow ...`);
print(`  Sections w/ horizontal overflow: ${pageData.sectionOverflows.length}`);
for (const s of pageData.sectionOverflows)
  print(`    #${s.id}  scrollWidth=${s.sw} clientWidth=${s.cw}`);
if (pageData.sectionOverflows.length)
  issues.warnings.push(
    `Section h-overflow: ${pageData.sectionOverflows.map((s) => s.id).join(", ")}`,
  );

print(`\n[4/7] URL reachability (fetch) ...`);
const linkResults = { broken: [] };
try {
  const result = await checkHtmlLinks(HTML);
  linkResults.broken = result.broken;
  print(`  Checked ${result.links.length} links`);
  print(`  Broken:    ${linkResults.broken.length}`);
  print("  X URLs:     skipped by collection policy");
  if (linkResults.broken.length) issues.warnings.push(`Broken links: ${linkResults.broken.length}`);
} catch (e) {
  print(`  ⚠ link check skipped: ${e.message}`);
  issues.warnings.push(`link check skipped: ${e.message}`);
}

print(`\n[5/7] PDF text coverage (unpdf) ...`);
const pdfResult = { totalPages: 0, missingUrls: [] };
try {
  const { extractText, getDocumentProxy } = await import("unpdf");
  const buf = await fs.readFile(PDF);
  const pdf = await getDocumentProxy(new Uint8Array(buf));
  const { text, totalPages } = await extractText(pdf, { mergePages: true });
  pdfResult.totalPages = totalPages;
  const urlList = [...allUrls];
  pdfResult.missingUrls = urlList.filter(
    (u) => !text.includes(formatUrlDisplay(u)) && !text.includes(u),
  );
  print(`  PDF pages:    ${totalPages} (sections: ${sectionIds.length}; slide objects: ${total})`);
  print(`  URLs in PDF:  ${urlList.length - pdfResult.missingUrls.length} / ${urlList.length}`);
  print(`  Missing URLs: ${pdfResult.missingUrls.length}`);
  if (totalPages < sectionIds.length)
    issues.warnings.push(`PDF page count ${totalPages} < section count ${sectionIds.length}`);
  if (pdfResult.missingUrls.length)
    issues.warnings.push(`PDF missing ${pdfResult.missingUrls.length} URLs`);
} catch (e) {
  print(`  ⚠ unpdf check skipped: ${e.message}`);
  issues.warnings.push(`unpdf skipped: ${e.message}`);
}

print(`\n[6/7] PPTX slide count (jszip) ...`);
const pptxResult = { slideCount: 0 };
try {
  pptxResult.slideCount = await countPptxSlides(PPTX);
  print(`  PPTX slides:  ${pptxResult.slideCount} (expected: ${total})`);
  if (pptxResult.slideCount !== total)
    issues.warnings.push(`PPTX slide count ${pptxResult.slideCount} ≠ ${total}`);
} catch (e) {
  print(`  ⚠ PPTX slide count skipped: ${e.message}`);
  issues.warnings.push(`pptx-slide-count skipped: ${e.message}`);
}

print(`\n[7/7] Responsive matrix (viewport × zoom) ...`);
const responsiveMatrix = [
  { name: "desktop-100", viewport: { width: 1920, height: 1080 }, zoom: 1.0 },
  { name: "desktop-150", viewport: { width: 1920, height: 1080 }, zoom: 1.5 },
  { name: "desktop-200", viewport: { width: 1920, height: 1080 }, zoom: 2.0 },
  { name: "laptop-100", viewport: { width: 1366, height: 768 }, zoom: 1.0 },
  { name: "tablet-100", viewport: { width: 1024, height: 768 }, zoom: 1.0 },
  { name: "mobile-100", viewport: { width: 414, height: 896 }, zoom: 1.0 },
];
const responsiveResults = [];
try {
  for (const m of responsiveMatrix) {
    const ctx2 = await browser.newContext({ viewport: m.viewport, deviceScaleFactor: 1 });
    const p2 = await ctx2.newPage();
    await openDeck(p2, HTML_URL, { zoom: m.zoom });

    const overflows = await p2.evaluate(collectSectionOverflows);

    const shotPath = path.join(SHOTS_DIR, `responsive-${m.name}.png`);
    await p2.screenshot({ path: shotPath, fullPage: false });
    responsiveResults.push({
      name: m.name,
      viewport: m.viewport,
      zoom: m.zoom,
      overflowCount: overflows.length,
      overflows,
    });
    await ctx2.close();
  }
  await browser.close();

  print(`  Combos checked:   ${responsiveResults.length}`);
  for (const r of responsiveResults) {
    const tag = r.overflowCount > 0 ? "⚠" : "✓";
    print(
      `  ${tag} ${r.name.padEnd(14)} ${r.viewport.width}×${r.viewport.height} @${r.zoom}x → overflow sections: ${r.overflowCount}`,
    );
  }
  const totalRespOverflow = responsiveResults.reduce((acc, r) => acc + r.overflowCount, 0);
  if (totalRespOverflow > 0) {
    issues.warnings.push(
      `Responsive overflows: ${totalRespOverflow} across ${responsiveMatrix.length} combos`,
    );
  }
} catch (e) {
  print(`  ⚠ Gate 7 skipped: ${e.message}`);
  issues.warnings.push(`Responsive matrix skipped: ${e.message}`);
}

const summary = {
  total,
  sectionCount: sectionIds.length,
  sectionIds,
  consoleErrors: consoleErrs,
  urlMismatches,
  headlineMismatches,
  sectionOverflows: pageData.sectionOverflows,
  linkResults,
  pdfResult,
  pptxResult,
  responsiveResults,
  issues,
};
await fs.writeFile(path.join(SHOTS_DIR, "audit.json"), JSON.stringify(summary, null, 2));

print(`\n${"=".repeat(70)}`);
print(`AUDIT SUMMARY`);
print(`${"=".repeat(70)}`);
print(`  Sections rendered: ${sectionIds.length} (slide objects: ${total})`);
print(`  Blocking issues: ${issues.blocking.length}`);
for (const m of issues.blocking) print(`    ✗ ${m}`);
print(`  Warnings:        ${issues.warnings.length}`);
for (const m of issues.warnings) print(`    ⚠ ${m}`);
print(`  Audit JSON:      ${path.join(SHOTS_DIR, "audit.json")}`);
print(`  Screenshots:     ${SHOTS_DIR}/section-*.png + responsive-*.png`);

if (issues.blocking.length) {
  print(`\n✗ VALIDATION FAILED — blocking issues present.`);
  process.exit(1);
}
print(`\n✓ VALIDATION PASSED — deck is ship-ready.`);
