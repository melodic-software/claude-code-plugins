import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { openerPlans, openFile } from "./open-file.mjs";
import { tempDir } from "./test-tmp.mjs";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "open-file.mjs");

function host(platform, tools, extra = {}) {
  return {
    platform,
    env: {},
    procVersion: "",
    find: (name) => (tools.includes(name) ? `/bin/${name}` : null),
    winPath: (file) => `\\\\wsl.localhost\\Ubuntu${file.replaceAll("/", "\\")}`,
    ...extra,
  };
}

function envWithPath(path, extra = {}) {
  const env = Object.fromEntries(
    Object.entries(process.env).filter(
      ([key]) => !["PATH", "WSL_DISTRO_NAME"].includes(key.toUpperCase()),
    ),
  );
  return { ...env, PATH: path, ...extra };
}

function summary(plans) {
  return plans.map(({ name, command, args }) => ({ name, command, args }));
}

test("WSL, detected by WSL_DISTRO_NAME, opens through explorer.exe given the wslpath -w path", () => {
  const plans = openerPlans(
    "/srv/docs/page.html",
    host("linux", ["wslpath", "explorer.exe"], { env: { WSL_DISTRO_NAME: "Ubuntu" } }),
  );
  assert.deepEqual(summary(plans), [
    {
      name: "wsl",
      command: "/bin/explorer.exe",
      args: ["\\\\wsl.localhost\\Ubuntu\\srv\\docs\\page.html"],
    },
  ]);
});

test("WSL is also detected from a /proc/version that names microsoft", () => {
  const plans = openerPlans(
    "/srv/docs/page.html",
    host("linux", ["wslpath", "explorer.exe"], {
      procVersion: "Linux version 6.6.87.2-microsoft-standard-WSL2",
    }),
  );
  assert.equal(plans[0]?.name, "wsl");
});

test("plain Linux opens through xdg-open, and WSL without explorer.exe falls to it", () => {
  assert.deepEqual(summary(openerPlans("/srv/docs/page.html", host("linux", ["xdg-open"]))), [
    { name: "linux", command: "/bin/xdg-open", args: ["/srv/docs/page.html"] },
  ]);
  const wslNoInterop = host("linux", ["wslpath", "xdg-open"], {
    env: { WSL_DISTRO_NAME: "Ubuntu" },
  });
  assert.deepEqual(
    summary(openerPlans("/srv/docs/page.html", wslNoInterop)).map((p) => p.name),
    ["linux"],
  );
});

test("macOS opens through open", () => {
  assert.deepEqual(summary(openerPlans("/srv/docs/page.html", host("darwin", ["open"]))), [
    { name: "macos", command: "/bin/open", args: ["/srv/docs/page.html"] },
  ]);
});

test("native Windows opens through cmd /c start with an empty window title", () => {
  const [plan] = openerPlans("D:\\docs\\page.html", host("win32", ["cmd"]));
  assert.equal(plan.name, "windows");
  assert.equal(plan.command, "/bin/cmd");
  assert.deepEqual(plan.args, ["/d", "/v:off", "/s", "/c", '"start "" "D:\\docs\\page.html""']);
  assert.equal(plan.verbatim, true, "cmd receives the quoted command line as written");
});

test("native Windows editor mode hands cmd the resolved code path, never a bare name", () => {
  const plans = openerPlans("D:\\docs\\notes.md", host("win32", ["cmd", "code"], { editor: true }));
  assert.deepEqual(plans[0].args, [
    "/d",
    "/v:off",
    "/s",
    "/c",
    '""/bin/code" "D:\\docs\\notes.md""',
  ]);
});

test("native Windows never hands cmd a path holding a quote or percent sign", () => {
  assert.deepEqual(
    openerPlans("D:\\docs\\%TEMP%.html", host("win32", ["cmd", "code"], { editor: true })),
    [],
  );
  assert.deepEqual(openerPlans('D:\\docs\\a".html', host("win32", ["cmd"])), []);
});

test("editor mode puts code first when it is on PATH, then the default opener", () => {
  const plans = openerPlans(
    "/srv/docs/notes.md",
    host("linux", ["code", "xdg-open"], { editor: true }),
  );
  assert.deepEqual(summary(plans), [
    { name: "editor", command: "/bin/code", args: ["/srv/docs/notes.md"] },
    { name: "linux", command: "/bin/xdg-open", args: ["/srv/docs/notes.md"] },
  ]);
  const withoutCode = openerPlans(
    "/srv/docs/notes.md",
    host("linux", ["xdg-open"], { editor: true }),
  );
  assert.deepEqual(
    withoutCode.map((p) => p.name),
    ["linux"],
  );
});

test("explorer.exe exiting 1 counts as opened, while xdg-open exiting 1 does not", async () => {
  const dir = tempDir("open-file-");
  const file = join(dir, "page.html");
  writeFileSync(file, "<p>hi</p>");
  const exitOne = async () => ({ code: 1 });
  const wsl = await openFile(file, {
    ...host("linux", ["wslpath", "explorer.exe"], { env: { WSL_DISTRO_NAME: "Ubuntu" } }),
    run: exitOne,
  });
  assert.deepEqual({ opened: wsl.opened, via: wsl.via }, { opened: true, via: "wsl" });
  const linux = await openFile(file, { ...host("linux", ["xdg-open"]), run: exitOne });
  assert.deepEqual({ opened: linux.opened, via: linux.via }, { opened: false, via: null });
});

test("a failed editor launch falls through to the default opener", async () => {
  const dir = tempDir("open-file-");
  const file = join(dir, "notes.md");
  writeFileSync(file, "# hi");
  const ran = [];
  const run = async (plan) => {
    ran.push(plan.name);
    return { code: plan.name === "editor" ? 3 : 0 };
  };
  const result = await openFile(file, {
    ...host("linux", ["code", "xdg-open"], { editor: true }),
    run,
  });
  assert.deepEqual(ran, ["editor", "linux"]);
  assert.equal(result.via, "linux");
});

test("with no opener on PATH the CLI prints the absolute path, a notice on stderr, and exits 0", () => {
  const dir = tempDir("open-file-");
  writeFileSync(join(dir, "page.html"), "<p>hi</p>");
  const out = spawnSync(process.execPath, [SCRIPT, "page.html"], {
    cwd: dir,
    encoding: "utf8",
    env: envWithPath(tempDir("open-file-empty-path-")),
  });
  assert.equal(out.status, 0, out.stderr);
  assert.equal(out.stdout.split("\n")[0], join(dir, "page.html"));
  assert.match(out.stderr, /no opener/i);
});

const SKIP_NON_LINUX = { skip: process.platform !== "linux" && "only Linux can be WSL" };

test(
  "on WSL the CLI also prints a file://wsl.localhost link for the distro",
  SKIP_NON_LINUX,
  () => {
    const dir = tempDir("open-file-");
    writeFileSync(join(dir, "my page.html"), "<p>hi</p>");
    const out = spawnSync(process.execPath, [SCRIPT, join(dir, "my page.html")], {
      encoding: "utf8",
      env: envWithPath(tempDir("open-file-empty-path-"), { WSL_DISTRO_NAME: "Ubuntu-26.04" }),
    });
    assert.equal(out.status, 0, out.stderr);
    const lines = out.stdout.trimEnd().split("\n");
    assert.equal(
      lines[1],
      `file://wsl.localhost/Ubuntu-26.04${dir.split("/").map(encodeURIComponent).join("/")}/my%20page.html`,
    );
  },
);

test("a path that does not exist is a usage error, exit 2", () => {
  const out = spawnSync(process.execPath, [SCRIPT, join(tempDir("open-file-"), "missing.html")], {
    encoding: "utf8",
    env: envWithPath(tempDir("open-file-empty-path-")),
  });
  assert.equal(out.status, 2);
  assert.match(out.stderr, /missing\.html/);
});
