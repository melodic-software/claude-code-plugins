import fs from "node:fs/promises";
import JSZip from "jszip";

const SLIDE_ENTRY_RE = /^ppt\/slides\/slide\d+\.xml$/;

export async function countPptxSlides(pptxPath) {
  const buf = await fs.readFile(pptxPath);
  const zip = await JSZip.loadAsync(buf);
  return Object.keys(zip.files).filter((name) => SLIDE_ENTRY_RE.test(name))
    .length;
}
