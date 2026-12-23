import { describe, expect, it } from "vitest";

import { hasCapability } from "./capability.ts";

describe("hasCapability", () => {
  it("accepts an own or inherited method", () => {
    class Item {
      attachTag() {}
    }
    expect(hasCapability({ attachTag: () => {} }, "attachTag")).toBe(true);
    expect(hasCapability(new Item(), "attachTag")).toBe(true);
  });

  it("rejects a missing property and one that is not a function", () => {
    expect(hasCapability({}, "attachTag")).toBe(false);
    expect(hasCapability({ attachTag: "x" }, "attachTag")).toBe(false);
  });
});
