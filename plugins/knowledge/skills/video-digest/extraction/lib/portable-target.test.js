import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

import { describe, expect, it } from "vitest";

import { CORPUS_ONLY_TARGET, parseTargetArgs, portableTargetName } from "./portable-target.js";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";
delete process.env.GIT_DIR;
delete process.env.GIT_WORK_TREE;

const checkout = (origin) => ({
  checkoutOrigin: () => ({ origin }),
});
const absent = { checkoutOrigin: () => null };

describe("portableTargetName", () => {
  it("names a checkout by its GitHub origin", () => {
    expect(
      portableTargetName("/srv/repos/widgets", checkout("git@github.com:acme/widgets.git")),
    ).toBe("acme/widgets");
    expect(
      portableTargetName("C:\\src\\widgets", checkout("https://github.com/acme/widgets.git")),
    ).toBe("acme/widgets");
  });

  it("reads the ssh:// and credentialed https forms of a GitHub origin", () => {
    expect(portableTargetName("/r/w", checkout("ssh://git@github.com/acme/widgets.git"))).toBe(
      "acme/widgets",
    );
    expect(
      portableTargetName(
        "/r/w",
        checkout("https://x-access-token:abc@github.com/acme/widgets.git"),
      ),
    ).toBe("acme/widgets");
  });

  it("falls back to the directory name without a GitHub origin", () => {
    expect(portableTargetName("/srv/repos/widgets", checkout(null))).toBe("widgets");
    expect(
      portableTargetName("/srv/repos/widgets", checkout("https://gitlab.com/acme/w.git")),
    ).toBe("widgets");
  });

  it("strips a machine path that is not a checkout here", () => {
    expect(portableTargetName("/srv/repos/widgets", absent)).toBe("widgets");
    expect(portableTargetName("C:\\src\\widgets", absent)).toBe("widgets");
    expect(portableTargetName("../widgets", absent)).toBe("widgets");
    expect(portableTargetName("~/repos/widgets", absent)).toBe("widgets");
  });

  it("keeps a name unchanged", () => {
    expect(portableTargetName("acme/widgets", absent)).toBe("acme/widgets");
    expect(portableTargetName("widgets", absent)).toBe("widgets");
  });

  it("refuses a path with no name in it", () => {
    expect(() => portableTargetName("/", absent)).toThrow(/no name/);
  });

  it("never names a subdirectory of a checkout after the enclosing repository", () => {
    const repo = fs.mkdtempSync(path.join(os.tmpdir(), "portable-target-"));
    try {
      execFileSync("git", ["init", "-q", repo]);
      execFileSync("git", [
        "-C",
        repo,
        "remote",
        "add",
        "origin",
        "git@github.com:acme/widgets.git",
      ]);
      fs.mkdirSync(path.join(repo, "docs"));

      expect(portableTargetName(repo)).toBe("acme/widgets");
      expect(portableTargetName(path.join(repo, "docs"))).toBe("docs");
      expect(portableTargetName("docs", { cwd: repo })).toBe("docs");
      expect(portableTargetName(path.basename(repo), { cwd: path.dirname(repo) })).toBe(
        path.basename(repo),
      );
      expect(portableTargetName(`./${path.basename(repo)}`, { cwd: path.dirname(repo) })).toBe(
        "acme/widgets",
      );
    } finally {
      fs.rmSync(repo, { recursive: true, force: true });
    }
  });
});

describe("parseTargetArgs", () => {
  it("returns undefined targets when no --target flag is passed", () => {
    expect(parseTargetArgs(["node", "run-watch.js", "https://youtu.be/abc12345678"])).toEqual({
      ok: true,
      target: undefined,
      targets: undefined,
    });
  });

  it("keeps single --target backward-compatible and accepts --target corpus-only", () => {
    expect(
      parseTargetArgs(["node", "run-watch.js", "url", "--target", "acme/widgets"], absent),
    ).toEqual({
      ok: true,
      target: "acme/widgets",
      targets: ["acme/widgets"],
    });
    expect(
      parseTargetArgs(["node", "run-watch.js", "url", "--target", CORPUS_ONLY_TARGET], absent),
    ).toEqual({
      ok: true,
      target: CORPUS_ONLY_TARGET,
      targets: [CORPUS_ONLY_TARGET],
    });
  });

  it("accepts repeatable --target flags, deduplicating normalized names", () => {
    expect(
      parseTargetArgs(
        [
          "node",
          "run-watch.js",
          "url",
          "--target",
          "standards",
          "--target",
          "/srv/repos/ci-workflows",
          "--target",
          "standards",
        ],
        absent,
      ),
    ).toEqual({
      ok: true,
      target: undefined,
      targets: ["standards", "ci-workflows"],
    });
  });

  it("rejects missing --target value or mixing corpus-only with repository targets", () => {
    expect(parseTargetArgs(["node", "run-watch.js", "url", "--target"], absent).ok).toBe(false);
    expect(
      parseTargetArgs(["node", "run-watch.js", "url", "--target", "--skip-research"], absent).ok,
    ).toBe(false);
    const mixed = parseTargetArgs(
      ["node", "run-watch.js", "url", "--target", "corpus-only", "--target", "acme/widgets"],
      absent,
    );
    expect(mixed.ok).toBe(false);
  });
});
