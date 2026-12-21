import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";

const PREFIX = "HYGIENE_OUTCOME_";

export function buildCheckResults(env: Readonly<Record<string, string | undefined>>): string {
  const rows: string[] = [];
  for (const [key, value] of Object.entries(env)) {
    if (!key.startsWith(PREFIX)) {
      continue;
    }
    const gate = key.slice(PREFIX.length).toLowerCase().replaceAll("_", "-");
    if (gate.length === 0) {
      continue;
    }
    rows.push(`${gate}=${value ?? ""}`);
  }
  return rows.length > 0 ? `${rows.join("\n")}\n` : "";
}

export interface AggregateHygieneOptions {
  readonly env?: Readonly<Record<string, string | undefined>>;
  readonly cwd?: string | undefined;
  readonly aggregatorScript?: string | undefined;
}

export function aggregateHygiene(options: AggregateHygieneOptions = {}): number {
  const {
    env = process.env,
    cwd = process.cwd(),
    aggregatorScript = "scripts/aggregate-hygiene-results.sh",
  } = options;
  const checkResults = buildCheckResults(env);
  const res = runScript(aggregatorScript, [], {
    cwd,
    env: { ...env, CHECK_RESULTS: checkResults },
    stdio: "inherit",
  });
  return res.status;
}

export function main(): number {
  return aggregateHygiene();
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
