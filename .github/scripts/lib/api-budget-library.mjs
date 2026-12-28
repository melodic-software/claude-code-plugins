import { fileURLToPath, pathToFileURL } from "node:url";

export async function apiBudgetLibrary() {
  const { budgetFile } = await import("./pipeline-libraries.mjs");
  return fileURLToPath(budgetFile("api-budget.bash"));
}

export const apiBudgetEnv = async () => ({
  API_BUDGET_SCRIPT: await apiBudgetLibrary(),
  API_BUDGET_FORMAT: "notice",
});

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href)
  process.stdout.write(await apiBudgetLibrary());
