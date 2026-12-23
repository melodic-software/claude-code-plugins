// test-scope: plugins/formal-verification/skills/chart/scripts/statechart plugins/formal-verification/skills/chart/scripts/*.ts
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { pathToFileURL } from "node:url";
import { copyCase, corpus, here, named, read, run } from "./cli-helpers.ts";

for (const name of fs.readdirSync(corpus)) {
  test(`${name} writes the committed chart and report from TLC's output`, () => {
    const dir = path.join(corpus, name);
    const r = run(dir);
    assert.equal(r.stderr, "");
    const first = path.join(dir, "verdict-1.exit");
    const plain = fs.existsSync(first) ? Number(read(first)) : 0;
    assert.equal(r.status, plain === 0 ? 0 : [11, 12, 13].includes(plain) ? 1 : 2);
    assert.equal(r.report, read(path.join(dir, "report.md")));
    assert.equal(read(path.join(r.out, "chart.mmd")), read(path.join(dir, "chart.mmd")));
    assert.deepEqual(r.files, ["chart.mmd", "report.md", "tlc.out", ...named(r.report)].sort());
    for (const f of r.files) assert.doesNotMatch(read(path.join(r.out, f)), /@!@!@/, f);
    assert.match(r.configs.ChartRun, /^INVARIANT ChartMark$/m);
    assert.match(r.configs.ChartRun, /^CONSTRAINT ChartBudget$/m);
  });
}

function asTlcPrintsOnWindows(text: string) {
  const lines = text.split("\n");
  let depth = 0;
  for (let i = 0; i < lines.length - 1; i++) {
    if (/@!@!@STARTMSG \d+:\d+ @!@!@$/.test(lines[i])) depth++;
    else if (/^@!@!@ENDMSG \d+ @!@!@$/.test(lines[i])) depth--;
    if (!depth) lines[i] += "\r";
  }
  return lines.join("\n");
}

for (const name of fs.readdirSync(corpus)) {
  test(`${name} writes the committed chart and report from TLC's output with Windows line ends`, () => {
    const dir = copyCase(name, (d) => {
      for (const f of fs.readdirSync(d))
        if (f.endsWith(".out"))
          fs.writeFileSync(path.join(d, f), asTlcPrintsOnWindows(read(path.join(d, f))));
    });
    const r = run(dir);
    assert.equal(r.stderr, "");
    const first = path.join(dir, "verdict-1.exit");
    const plain = fs.existsSync(first) ? Number(read(first)) : 0;
    assert.equal(r.status, plain === 0 ? 0 : [11, 12, 13].includes(plain) ? 1 : 2);
    assert.equal(r.report, read(path.join(corpus, name, "report.md")));
    assert.equal(read(path.join(r.out, "chart.mmd")), read(path.join(corpus, name, "chart.mmd")));
    for (const f of r.files) assert.doesNotMatch(read(path.join(r.out, f)), /\r|@!@!@/, f);
  });
}

const launcher = path.join(here, "../statechart");

const runtimesLine =
  "statechart needs Node with TypeScript support (22.18 to 22.x, or 23.6 or later), Bun 1.1.5 or later, or Deno 2.0 or later.";

const launcherTools = () => {
  const bin = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-bin-"));
  for (const tool of ["dirname", "readlink", "sed"]) {
    const found = spawnSync("sh", ["-c", `command -v ${tool}`], { encoding: "utf8" });
    fs.symlinkSync(found.stdout.trim(), path.join(bin, tool));
  }
  return bin;
};

const linkedLauncher = () => {
  const links = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-links-"));
  const [first, second] = [path.join(links, "a"), path.join(links, "b")];
  fs.mkdirSync(first);
  fs.mkdirSync(second);
  fs.symlinkSync(path.relative(second, launcher), path.join(second, "statechart"));
  fs.symlinkSync(path.join(second, "statechart"), path.join(first, "statechart"));
  return path.join(first, "statechart");
};

for (const [how, command] of [
  ["by its own path", () => launcher],
  ["through an absolute and a relative symlink", linkedLauncher],
] satisfies [string, () => string][]) {
  test(`the launcher reached ${how} writes the committed chart on this Node`, () => {
    const dir = path.join(corpus, "MediaPlayer");
    const r = run(dir, {
      command: [command()],
      env: { PATH: `${path.dirname(process.execPath)}${path.delimiter}${launcherTools()}` },
    });
    assert.equal(r.stderr, "");
    assert.equal(r.status, 1);
    assert.equal(read(path.join(r.out, "chart.mmd")), read(path.join(dir, "chart.mmd")));
  });
}

const unsetNode = () => {
  const bin = launcherTools();
  fs.writeFileSync(
    path.join(bin, "node"),
    '#!/bin/sh\necho "No version is set for node." >&2\nexit 1\n',
    { mode: 0o755 },
  );
  return bin;
};

const nodeWithoutTypeScript = () => {
  const bin = launcherTools();
  fs.writeFileSync(
    path.join(bin, "node"),
    `#!/bin/sh\nexec ${JSON.stringify(process.execPath)} --no-experimental-strip-types "$@"\n`,
    { mode: 0o755 },
  );
  return bin;
};

const fakeBun = (version: string) => () => {
  const bin = launcherTools();
  fs.writeFileSync(
    path.join(bin, "bun"),
    `#!/bin/sh\n[ "$1" = --version ] && echo ${version} && exit\necho "$1"\n`,
    { mode: 0o755 },
  );
  return bin;
};

test("the launcher passes over a Node without TypeScript support and runs statechart.ts on Bun", () => {
  const PATH = [nodeWithoutTypeScript(), fakeBun("1.1.5")()].join(path.delimiter);
  const r = run(path.join(corpus, "Login"), { command: [launcher], env: { PATH } });
  assert.equal(r.stderr, "");
  assert.equal(r.status, 0);
  assert.equal(r.stdout, `${path.join(here, "../statechart.ts")}\n`);
});

test("the launcher runs statechart.ts on Bun 1.1.5 when PATH has no Node", () => {
  const r = run(path.join(corpus, "Login"), {
    command: [launcher],
    env: { PATH: fakeBun("1.1.5")() },
  });
  assert.equal(r.stderr, "");
  assert.equal(r.status, 0);
  assert.equal(r.stdout, `${path.join(here, "../statechart.ts")}\n`);
});

for (const [what, bin] of [
  ["has none", launcherTools],
  ["has only a node that fails --version", unsetNode],
  ["has only a Node without TypeScript support", nodeWithoutTypeScript],
  ["has only Bun 1.1.4", fakeBun("1.1.4")],
] satisfies [string, () => string][]) {
  test(`the launcher stops with exit 127 and names only the runtimes when PATH ${what}`, () => {
    const r = run(path.join(corpus, "Login"), { command: [launcher], env: { PATH: bin() } });
    assert.equal(r.status, 127);
    assert.equal(
      r.stderr,
      `${runtimesLine}\n`,
    );
    assert.deepEqual(r.files, []);
  });
}

const fakeRuntime = (name: string, version: string) => {
  const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "statechart-runtime-")), name);
  fs.writeFileSync(file, `#!/bin/sh\n[ "$1" = --version ] && echo '${version}' && exit\necho ran\n`, {
    mode: 0o755,
  });
  return file;
};

for (const [name, version] of [
  ["node", "v20.11.0"],
  ["node", "v23.5.0"],
  ["bun", "1.1.4"],
  ["deno", "deno 1.46.3 (stable, release, x86_64-unknown-linux-gnu)"],
]) {
  test(`the launcher stops with exit 127 when --runtime names ${name} ${version}`, () => {
    const runtime = fakeRuntime(name, version);
    const r = run(path.join(corpus, "Login"), { command: [launcher, "--runtime", runtime] });
    assert.equal(r.status, 127);
    assert.equal(
      r.stderr,
      `${runtime} did not run, its version is not supported, or it is a Node without TypeScript support.\n${runtimesLine}\n`,
    );
    assert.deepEqual(r.files, []);
  });
}

test("the launcher runs statechart.ts on the --runtime it names when that runtime is supported", () => {
  const dir = path.join(corpus, "MediaPlayer");
  const r = run(dir, { command: [launcher, "--runtime", process.execPath] });
  assert.equal(r.stderr, "");
  assert.equal(r.status, 1);
  assert.equal(read(path.join(r.out, "chart.mmd")), read(path.join(dir, "chart.mmd")));
});

test("a relative --jar and --java resolve against the caller's folder, not TLC's", () => {
  const work = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-cwd-"));
  fs.writeFileSync(path.join(work, "tla2tools.jar"), "");
  fs.mkdirSync(path.join(work, "bin"));
  fs.writeFileSync(
    path.join(work, "bin", "java"),
    `#!/bin/sh\nprev=\nfor a in "$@"; do\n  if [ "$prev" = -cp ] && [ ! -f "$a" ]; then echo "no jar at $a" >&2; exit 1; fi\n  prev=$a\ndone\n` +
      `exec ${JSON.stringify(path.join(here, "java.ts"))} "$@"\n`,
    { mode: 0o755 },
  );
  fs.copyFileSync(path.join(work, "bin", "java"), path.join(work, "bin\\java"));
  for (const java of ["bin/java", "bin\\java"]) {
    const r = run(path.join(corpus, "Login"), { java, cwd: work });
    assert.equal(r.stderr, "", java);
    assert.equal(r.status, 0, java);
  }
});

const timerMax = Math.floor((2 ** 31 - 1) / 1000);
test(`a --timeout-seconds of ${timerMax} is accepted`, () => {
  const r = run(path.join(corpus, "Login"), { args: ["--timeout-seconds", String(timerMax)] });
  assert.equal(r.stderr, "");
  assert.equal(r.status, 0);
});

test("the order of TLC's dump and its state IDs do not change the chart or the report", () => {
  let seed = 7;
  const random = () => (seed = (seed * 48271) % 2147483647) / 2147483647;
  for (const name of ["DieHard", "LoginParallel", "TwoPhase"]) {
    const dir = copyCase(name, (d) => {
      const file = path.join(d, "graph.dot");
      const ids = new Map<string, string>();
      const id = (n: string) => ids.get(n) ?? ids.set(n, String(9000 - ids.size * 17)).get(n);
      const lines: string[] = [];
      for (const l of read(file).split("\n"))
        if (/^-?\d+ (\[|->)/.test(l))
          lines.push(
            l.replace(
              /^(-?\d+)(?: -> (-?\d+))?/,
              (_: string, a: string, b: string | undefined) => id(a) + (b ? ` -> ${id(b)}` : ""),
            ),
          );
      for (let i = lines.length - 1; i > 0; i--) {
        const j = Math.floor(random() * (i + 1));
        [lines[i], lines[j]] = [lines[j], lines[i]];
      }
      fs.writeFileSync(file, ["strict digraph DiskGraph {", ...lines, "}"].join("\n"));
    });
    const r = run(dir);
    assert.equal(r.report, read(path.join(corpus, name, "report.md")), name);
    assert.equal(
      read(path.join(r.out, "chart.mmd")),
      read(path.join(corpus, name, "chart.mmd")),
      name,
    );
  }
});


test("a spec that SANY cannot read stops the command with exit 2", () => {
  const dir = copyCase("MediaPlayer", (d) => fs.writeFileSync(path.join(d, "sany.exit"), "150\n"));
  const r = run(dir);
  assert.equal(r.status, 2);
  assert.match(r.stderr, /SANY could not read .*MediaPlayer\.tla \(exit 150\)/);
  assert.deepEqual(r.files, []);
});

test("a spec that SANY cannot read gets SANY's line and column, not a Java stack trace", () => {
  const dir = copyCase("MediaPlayer", (d) => {
    fs.writeFileSync(path.join(d, "sany.exit"), "1\n");
    fs.writeFileSync(
      path.join(d, "sany.out"),
      [
        "****** SANY2 Version 2.2",
        "Parsing file MediaPlayer.tla",
        'Exception in thread "main" java.lang.NullPointerException',
        "\tat tla2sany.xml.XMLExporter.run(XMLExporter.java:1)",
        "\tat tla2sany.xml.XMLExporter.main(XMLExporter.java:1)",
        "Semantic processing of module MediaPlayer",
        "*** Errors: 1",
        "",
        "line 7, col 9 to line 7, col 11 of module MediaPlayer",
        "",
        "Unknown operator: `foo'.",
        "",
      ].join("\n"),
    );
  });
  const r = run(dir);
  assert.equal(r.status, 2);
  assert.equal(
    r.stderr,
    `SANY could not read ${path.join(dir, "MediaPlayer.tla")} (exit 1):\n` +
      "*** Errors: 1\n\nline 7, col 9 to line 7, col 11 of module MediaPlayer\n\nUnknown operator: `foo'.\n",
  );
  assert.doesNotMatch(r.stderr, /^\s+at tla2sany\./m);
  assert.deepEqual(r.files, []);
});

test("a first verdict run that TLC cannot finish stops the command with exit 2", () => {
  const dir = copyCase("Login", (d) => fs.writeFileSync(path.join(d, "verdict-1.exit"), "150\n"));
  const r = run(dir);
  assert.equal(r.status, 2);
  assert.match(r.stderr, /TLC could not check .*Login\.tla \(exit 150\)/);
  assert.deepEqual(r.files, []);
});

test("a later verdict run that TLC cannot finish keeps the exit and leaves its rules not checked", () => {
  const dir = copyCase("CounterJump", (d) =>
    fs.writeFileSync(path.join(d, "verdict-2.exit"), "150\n"),
  );
  const r = run(dir);
  assert.equal(r.status, 1);
  assert.match(r.report, /^## NotThree breaks$/m);
  assert.match(
    r.report,
    /^## Rules not checked\nNoDeadlock\nTLC stopped with exit 150 before it checked this rule:$/m,
  );
});

test("a drawing run that TLC cannot finish stops the command with exit 2", () => {
  const dir = copyCase("Login", (d) => {
    fs.rmSync(path.join(d, "graph.dot"));
    fs.writeFileSync(path.join(d, "ChartRun.exit"), "150\n");
  });
  const r = run(dir);
  assert.equal(r.status, 2);
  assert.match(r.stderr, /TLC could not check .*Login\.tla \(exit 150\)/);
});

test("a java that cannot start stops the command with exit 2 on a runtime that emits no close for it", () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-no-java-"));
  const noClose = path.join(tmp, "no-close.mjs");
  fs.writeFileSync(
    noClose,
    `import childProcess from "node:child_process";
import { syncBuiltinESMExports } from "node:module";
const { spawn } = childProcess;
childProcess.spawn = (...args) => {
  const child = spawn(...args);
  const { emit } = child;
  child.emit = (name, ...rest) =>
    name === "close" && child.pid === undefined ? false : emit.call(child, name, ...rest);
  return child;
};
syncBuiltinESMExports();
`,
  );
  const java = path.join(tmp, "java");
  const spec = path.join(corpus, "Login", "Login.tla");
  const r = run(path.dirname(spec), {
    java,
    command: [
      process.execPath,
      `--import=${pathToFileURL(noClose).href}`,
      path.join(here, "../statechart.ts"),
    ],
  });
  assert.equal(r.stderr, `SANY could not read ${spec} (exit null):\nspawn ${java} ENOENT\n`);
  assert.equal(r.status, 2);
  assert.equal(fs.existsSync(r.out), false);
});

