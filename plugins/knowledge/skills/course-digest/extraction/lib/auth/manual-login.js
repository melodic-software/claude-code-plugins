import { createInterface } from "node:readline/promises";

import { writeStdout } from "@melodic-software/video-digestion/shared/terminal";

/**
 * @param {import('playwright').BrowserContext} context
 * @param {string} storageStatePath
 * @param {string} envPrefix
 */
export async function promptManualLogin(context, storageStatePath, envPrefix) {
  writeStdout(`  Not authenticated. Set ${envPrefix}_EMAIL and ${envPrefix}_PASSWORD,`);
  writeStdout("  or log in manually in the browser window and press Enter.\n");
  const rl = createInterface({
    input: process.stdin,
    output: process.stdout,
  });
  await rl.question("  Press Enter when logged in: ");
  rl.close();
  await context.storageState({ path: storageStatePath });
  writeStdout("  Saved auth state for future runs.\n");
}

/**
 * @param {object} input
 * @param {import('playwright').BrowserContext} input.context
 * @param {import('playwright').Page} input.page
 * @param {string} input.storageStatePath
 * @param {string} input.envPrefix
 * @param {string|undefined} input.loginUrl
 * @param {(page: import('playwright').Page, email: string, password: string, loginUrl: string) => Promise<void>} input.login
 */
export async function loginOrPromptManual({
  context,
  page,
  storageStatePath,
  envPrefix,
  loginUrl,
  login,
}) {
  const email = process.env[`${envPrefix}_EMAIL`];
  const password = process.env[`${envPrefix}_PASSWORD`];

  if (!(email && password && loginUrl)) {
    await promptManualLogin(context, storageStatePath, envPrefix);
    return;
  }

  writeStdout("  Logging in automatically...");
  await login(page, email, password, loginUrl);
  await context.storageState({ path: storageStatePath });
  writeStdout("  Logged in and saved auth state.\n");
}
