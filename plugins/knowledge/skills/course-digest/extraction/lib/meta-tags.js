export async function fetchMetaTags(page, extraSubstrings = []) {
  return page
    .evaluate((extra) => {
      const tags = {};
      for (const meta of document.querySelectorAll("meta")) {
        const prop = meta.getAttribute("property") || meta.getAttribute("name");
        if (prop === null) continue;
        if (
          prop.startsWith("og:") ||
          prop.startsWith("twitter:") ||
          extra.some((s) => prop.includes(s))
        ) {
          tags[prop] = meta.getAttribute("content");
        }
      }
      return tags;
    }, extraSubstrings)
    .catch(() => ({}));
}
