// Prints a variant of a captured `claude plugin validate --json --strict` report.
// Usage: node derive.mjs <captured.json> <asIs|extraWarning|error|noWarning>
import { readFileSync } from "node:fs";

const [capturedFile, variant] = process.argv.slice(2);
const report = JSON.parse(readFileSync(capturedFile, "utf8"));
const binWarning = report.contents.find((c) => c.warnings.length).warnings[0];

const edits = {
  asIs: () => {},
  extraWarning: () => report.contents[0].warnings.push({ ...binWarning, path: "description" }),
  error: () => report.manifest.errors.push({ ...binWarning, path: "name" }),
  noWarning: () => report.contents.forEach((c) => (c.warnings = [])),
};
if (!edits[variant]) {
  process.stderr.write(`unknown variant: ${variant}\n`);
  process.exit(2);
}
edits[variant]();
process.stdout.write(JSON.stringify(report));
