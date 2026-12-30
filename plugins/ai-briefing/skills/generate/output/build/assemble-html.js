import fsSync from "node:fs";
import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { buildClientJs } from "./build-client-js.js";
import { buildCss } from "./build-css.js";
import { buildSections, escapeHtml } from "./build-sections.js";
import { logoDataUri } from "./lib/logo-data.js";
import { deckPath, loadSlidesData, meetingsDir } from "./lib/paths.js";
import { print } from "./lib/print.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const { meta, theme, slides, providerLogos } = await loadSlidesData();

function loadEmbeddedAssets() {
  const logoWhiteData = logoDataUri(__dirname, meta.logoWhite);

  const providerLogoSvg = {};
  for (const [slug, logoPath] of Object.entries(providerLogos)) {
    if (!logoPath) continue;
    try {
      const raw = fsSync.readFileSync(path.resolve(__dirname, logoPath), "utf-8");
      providerLogoSvg[slug] = raw.replace(/<title>[^<]*<\/title>/, "");
    } catch {}
  }

  return { logoWhiteData, providerLogoSvg };
}

function assembleDocument({ logoWhiteData, providerLogoSvg }) {
  const { sectionsHtml, topnavHtml, groups } = buildSections({
    slides,
    meta,
    logoWhiteData,
    providerLogoSvg,
  });
  const css = buildCss(theme);
  const js = buildClientJs(groups);

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<meta name="color-scheme" content="dark" />
<title>${escapeHtml(meta.org)} — AI Meeting #${meta.meetingNumber}</title>
<style>${css}</style>
</head>
<body>
${topnavHtml}
<main id="deck">
${sectionsHtml}
</main>
<div id="progress" style="width:0%"></div>
<div id="help"><kbd>← →</kbd> sections · <kbd>space</kbd> next · click chips · scroll freely</div>
<script>${js}</script>
</body>
</html>
`;

  return { html, groups };
}

export async function assembleHtml() {
  const output = deckPath(meta.meetingNumber, "html");
  const { logoWhiteData, providerLogoSvg } = loadEmbeddedAssets();
  const { html, groups } = assembleDocument({ logoWhiteData, providerLogoSvg });

  await fs.mkdir(meetingsDir(), { recursive: true });
  await fs.writeFile(output, html, "utf-8");
  const stats = await fs.stat(output);
  print(`HTML written: ${output}`);
  print(`Sections:    ${groups.length}`);
  print(`Slide source items: ${slides.length}`);
  print(`Size: ${(stats.size / 1024).toFixed(1)} KB`);
}
