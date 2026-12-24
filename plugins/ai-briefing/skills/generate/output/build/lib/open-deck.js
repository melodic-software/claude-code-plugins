export async function openDeck(page, url, { zoom, onExternalRequest } = {}) {
  await page.route(/^https?:\/\//, (route) => {
    onExternalRequest?.(route.request().url());
    return route.abort("blockedbyclient");
  });
  await page.goto(url, { waitUntil: "load" });
  await page.waitForSelector("main#deck");
  if (zoom !== undefined) {
    await page.evaluate((z) => { document.documentElement.style.zoom = String(z); }, zoom);
  }
  await page.evaluate(async () => {
    await document.fonts.ready;
    await new Promise((resolve) =>
      requestAnimationFrame(() => requestAnimationFrame(resolve)),
    );
  });
}
