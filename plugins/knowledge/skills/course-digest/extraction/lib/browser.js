import { existsSync, statSync } from "node:fs";

import { writeStdout } from "@melodic-software/video-digestion/shared/terminal";
import { chromium } from "playwright";

import { injectSavedCookies } from "../extraction-io.js";

const DEFAULT_AUTH_WARN_DAYS = 6;

/**
 * @param {string} storageStatePath
 * @param {import('./types.js').PlatformConfig} platformCfg
 */
export function checkAuthAge(storageStatePath, platformCfg) {
  if (!existsSync(storageStatePath)) return;
  const stat = statSync(storageStatePath);
  const ageDays = (Date.now() - stat.mtimeMs) / (1000 * 60 * 60 * 24);
  const warnDays = platformCfg.authWarnDays ?? DEFAULT_AUTH_WARN_DAYS;
  if (ageDays > warnDays) {
    const provider = platformCfg.authProvider ?? "platform";
    writeStdout(
      `  ⚠ Auth state is ${Math.round(ageDays)} days old (${provider} sessions may have expired).`,
    );
    writeStdout("  Re-authentication may be needed.\n");
  }
}

/**
 * @param {object} options
 * @param {boolean} [options.headless=true]
 * @param {string} [options.storageStatePath]
 * @returns {Promise<{browser: import('playwright').Browser, context: import('playwright').BrowserContext, page: import('playwright').Page, cookieCount: number}>}
 */
export async function launchBrowser({ headless = true, storageStatePath } = {}) {
  const browser = await chromium.launch({
    headless,
    timeout: 60000,
    args: [
      "--disable-blink-features=AutomationControlled",
      "--autoplay-policy=no-user-gesture-required",
    ],
  });
  const context = await browser.newContext();
  const page = await context.newPage();

  const cookieCount = storageStatePath ? await injectSavedCookies(context, storageStatePath) : 0;

  return { browser, context, page, cookieCount };
}

/**
 * @param {import('playwright').BrowserContext} context
 * @param {import('playwright').Browser} [browser]
 */
export async function closeBrowser(context, browser) {
  await context.close();
  if (browser) await browser.close().catch(() => {});
}
