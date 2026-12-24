import fs from "node:fs";
import path from "node:path";

export function logoDataUri(buildDir, logoPath) {
  if (!logoPath) return "";
  return `data:image/png;base64,${fs.readFileSync(path.resolve(buildDir, logoPath)).toString("base64")}`;
}
