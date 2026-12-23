/**
 * Check whether an element matching `selector` exists on the page.
 *
 * `selector` is handed to `page.evaluate` as an argument rather than closed
 * over: the callback is serialized into the browser context, where this
 * module's bindings do not exist.
 *
 * @param {import('playwright').Page} page
 * @param {string} selector
 * @returns {Promise<boolean>} false when the page evaluation rejects
 */
export async function hasPlayerElement(page, selector) {
  return page.evaluate((sel) => !!document.querySelector(sel), selector).catch(() => false);
}

/**
 * Open `url`, let the page settle, and check for the player. Navigation and
 * load-state failures are ignored: the player check decides.
 *
 * @param {import('playwright').Page} page
 * @param {string} url
 * @param {string} selector
 * @returns {Promise<boolean>}
 */
export async function openAndCheckPlayer(page, url, selector) {
  await page.goto(url, { waitUntil: "domcontentloaded", timeout: 15000 }).catch(() => {});
  await page.waitForLoadState("networkidle", { timeout: 15000 }).catch(() => {});
  await page.waitForTimeout(2000);
  return hasPlayerElement(page, selector);
}
