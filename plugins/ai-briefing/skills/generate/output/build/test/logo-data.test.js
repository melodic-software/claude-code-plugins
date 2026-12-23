import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import { logoDataUri } from "../lib/logo-data.js";

test("logoDataUri embeds a file relative to the build directory and maps no logo to empty", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "ai-briefing-logo-"));
  try {
    fs.writeFileSync(path.join(dir, "logo.png"), "png");
    assert.equal(logoDataUri(dir, "logo.png"), "data:image/png;base64,cG5n");
    assert.equal(logoDataUri(dir, path.join(dir, "logo.png")), "data:image/png;base64,cG5n");
    assert.equal(logoDataUri(dir, ""), "");
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
