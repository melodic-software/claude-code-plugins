import fs from "node:fs/promises";
import { pathToFileURL } from "node:url";

import { chromium } from "playwright";

import { openDeck } from "./lib/open-deck.js";
import { deckPath, loadSlidesData } from "./lib/paths.js";
import { print } from "./lib/print.js";

const { meta } = await loadSlidesData();
const HTML_PATH = deckPath(meta.meetingNumber, "html");
const PDF_PATH = deckPath(meta.meetingNumber, "pdf");

const url = pathToFileURL(HTML_PATH).href + "?print=1";

const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
const externalRequests = [];
await openDeck(page, url, { onExternalRequest: (u) => externalRequests.push(u) });
if (externalRequests.length > 0) {
  throw new Error(`Local PDF render attempted external requests: ${externalRequests.join(", ")}`);
}

await page.pdf({
  path: PDF_PATH,
  format: "Letter",
  landscape: true,
  printBackground: true,
  margin: { top: 0, right: 0, bottom: 0, left: 0 },
  preferCSSPageSize: false,
});

await browser.close();

const stats = await fs.stat(PDF_PATH);
print(`PDF written: ${PDF_PATH}`);
print(`Size: ${(stats.size / 1024).toFixed(1)} KB`);
