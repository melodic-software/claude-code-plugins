export function createMockPage({ redirects = {} } = {}) {
  const actions = [];
  let currentUrl = "about:blank";
  const mockLocator = (selector) => ({
    fill: async (value) => {
      actions.push({ type: "fill", selector, value });
    },
    click: async () => {
      actions.push({ type: "click", selector });
    },
    first: () => mockLocator(selector),
  });

  return {
    actions,
    goto: async (url) => {
      actions.push({ type: "goto", url });
      currentUrl = redirects[url] ?? url;
    },
    url: () => currentUrl,
    waitForTimeout: async (ms) => {
      actions.push({ type: "waitForTimeout", ms });
    },
    waitForLoadState: async () => {
      actions.push({ type: "waitForLoadState" });
    },
    locator: mockLocator,
  };
}
