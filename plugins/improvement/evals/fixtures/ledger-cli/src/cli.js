import config from "../config/ledger.json" with { type: "json" };
import { writeExport } from "./export.js";
import { printReport } from "./report.js";

const [command] = process.argv.slice(2);

if (command === "report") {
  printReport(config);
} else if (command === "export") {
  writeExport(config);
} else {
  console.error("usage: ledger <report|export>");
  process.exit(1);
}
