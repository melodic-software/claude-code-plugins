import { describe, expect, it } from "vitest";

import { authenticate as authenticateDometrain } from "./dometrain.js";
import { authenticate as authenticateTeachable } from "./teachable.js";

function makeAuthenticatedPage() {
  const calls = [];
  const record =
    (name, rejects = false) =>
    async (...args) => {
      calls.push([name, ...args]);
      if (rejects) throw new Error(`${name} timed out`);
      return true;
    };
  return {
    calls,
    goto: record("goto", true),
    waitForLoadState: record("waitForLoadState", true),
    waitForTimeout: record("waitForTimeout"),
    evaluate: async (_fn, selector) => {
      calls.push(["evaluate", selector]);
      return true;
    },
  };
}

const lesson = { slug: "welcome-1", duration: "5m 0s" };

describe("authenticate on an already signed-in page", () => {
  it.each([
    [
      "dometrain",
      authenticateDometrain,
      "https://dometrain.com/take/course/foo-1/start/",
      "https://dometrain.com/take/course/foo-1/welcome-1/",
      "mux-player",
    ],
    [
      "teachable",
      authenticateTeachable,
      "https://school.example/courses/foo",
      "https://school.example/courses/foo/lectures/welcome-1",
      ".hotmart_video_player",
    ],
  ])(
    "%s opens the first lesson, settles, then looks for the player",
    async (_name, authenticate, url, lessonUrl, selector) => {
      const page = makeAuthenticatedPage();
      const course = { url, modules: [{ lessons: [lesson] }] };

      await authenticate({
        context: {},
        page,
        course,
        storageStatePath: "unused",
        platformCfg: {},
      });

      expect(page.calls).toEqual([
        ["goto", lessonUrl, { waitUntil: "domcontentloaded", timeout: 15000 }],
        ["waitForLoadState", "networkidle", { timeout: 15000 }],
        ["waitForTimeout", 2000],
        ["evaluate", selector],
      ]);
    },
  );
});
