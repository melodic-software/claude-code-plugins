import { hasPlayerElement } from "../player-presence.js";

/**
 * @param {import('playwright').Page} page
 * @param {string} selector
 * @returns {Promise<string>}
 */
export async function getHlsUrl(page, selector) {
  const url = await page.evaluate((sel) => {
    const player = /** @type {(Element & {src?: string}) | null} */ (document.querySelector(sel));
    return player?.src || null;
  }, selector);

  if (!url) {
    throw new Error(`Video player not found (selector: ${selector})`);
  }
  return url;
}

/**
 * @param {import('playwright').Page} page
 * @param {string} selector
 * @returns {Promise<boolean>}
 */
export async function hasMuxPlayer(page, selector) {
  return hasPlayerElement(page, selector);
}
