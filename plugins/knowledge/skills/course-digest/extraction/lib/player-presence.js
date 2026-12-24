/**
 * @param {import('playwright').Page} page
 * @param {string} selector
 * @returns {Promise<boolean>}
 */
export async function hasPlayerElement(page, selector) {
  return page.evaluate((sel) => !!document.querySelector(sel), selector).catch(() => false);
}

/**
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
