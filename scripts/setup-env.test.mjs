import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  cpSync,
  existsSync,
  mkdirSync,
  readFileSync,
  renameSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { devNull } from "node:os";
import { join } from "node:path";
import { afterEach, beforeEach, test } from "node:test";
import { tempDir } from "../lib/test-tmp.mjs";

for (const name of ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_CONFIG"]) {
  delete process.env[name];
}
Object.assign(process.env, { GIT_CONFIG_GLOBAL: devNull, GIT_CONFIG_NOSYSTEM: "1" });

const script = join(import.meta.dirname, "setup-env.sh");
const which = (tool) =>
  spawnSync("sh", ["-c", `command -v ${tool}`], {
    encoding: "utf8",
  }).stdout.trim();
const bash = which("bash");
let dir;
let root;
let stubs;
let log;

const PIP_INSTALL =
  "venv-python -I -m pip install --quiet --only-binary=:all: --require-hashes --requirement .github/requirements-ci.txt";
const HOST_TOOLS = ["bash", "cat", "cut", "tr", "sha256sum", "mkdir", "chmod"];

function writeExecutable(file, body) {
  writeFileSync(file, body);
  chmodSync(file, 0o755);
}

function stub(name, body) {
  writeExecutable(
    join(stubs, name),
    `#!/usr/bin/env bash\necho "${name} $*" >>"${log}"\n${body}\n`,
  );
}

function restrictedPath(names) {
  const tools = join(dir, "tools");
  mkdirSync(tools);
  for (const tool of names) symlinkSync(which(tool), join(tools, tool));
  return `${stubs}:${tools}`;
}

function run(args = [], env = {}) {
  writeFileSync(log, "");
  const result = spawnSync(bash, [script, "--root", root, ...args], {
    encoding: "utf8",
    env: {
      ...process.env,
      PATH: `${stubs}:${process.env.PATH}`,
      HOME: join(dir, "home"),
      GITHUB_PATH: "",
      GITHUB_ENV: "",
      SETUP_ENV_PLAYWRIGHT: "",
      SETUP_ENV_TOOL_CACHE: join(dir, "toolcache"),
      CI: "true",
      ...env,
    },
  });
  return {
    ...result,
    calls: readFileSync(log, "utf8")
      .split("\n")
      .filter((c) => c && !/ -c /.test(c)),
  };
}

beforeEach(() => {
  dir = tempDir("setup-env-");
  root = join(dir, "repo");
  stubs = join(dir, "stubs");
  log = join(dir, "calls.log");
  mkdirSync(join(root, "scripts/ci-deps"), { recursive: true });
  mkdirSync(join(root, ".github"));
  mkdirSync(stubs);
  writeFileSync(join(root, ".python-version"), "3.99\n");
  writeFileSync(
    join(root, ".github/requirements-ci.txt"),
    "pytest==9.1.1 --hash=sha256:aa\n",
  );
  writeFileSync(join(root, "lefthook.yml"), "");
  writeFileSync(join(root, "package-lock.json"), '{"v":1}\n');
  writeFileSync(
    join(root, "scripts/ci-deps/package-lock.json"),
    '{"v":2}\n',
  );
  stub(
    "python3.99",
    `if [ "$2" = -m ] && [ "$3" = venv ]; then
  mkdir -p "$5/bin"
  printf '#!/usr/bin/env bash\\necho "venv-python $*" >>"${log}"\\n' >"$5/bin/python"
  chmod +x "$5/bin/python"
fi`,
  );
  stub("npm", 'mkdir -p "${@: -1}/node_modules"');
  stub("node", "");
  stub("sudo", "exit 1");
  shellcheck(pinnedVersion);
});

function shellcheck(version, folder = stubs) {
  writeExecutable(
    join(folder, "shellcheck"),
    `#!/usr/bin/env bash\necho "version: ${version}"\n`,
  );
}

const source = readFileSync(script, "utf8");
const pin = source.match(/shellcheck_sha256=([0-9a-f]{64})/)?.[1];
const pinnedVersion = source.match(/^shellcheck_version=(.+)$/m)?.[1];

function release(version) {
  const src = join(dir, "release", `shellcheck-v${version}`);
  mkdirSync(src, { recursive: true });
  shellcheck(version, src);
  const tarball = join(dir, "release.tar.gz");
  spawnSync("tar", [
    "-czf",
    tarball,
    "-C",
    join(dir, "release"),
    `shellcheck-v${version}`,
  ]);
  stub("curl", `cp "${tarball}" "\${@: -1}"`);
}

afterEach(() => rmSync(dir, { recursive: true, force: true }));

test("a first run installs the pinned wheels into a venv and runs npm ci in both lock dirs", () => {
  const r = run();
  assert.equal(r.status, 0, r.stderr);
  assert.deepEqual(r.calls, [
    `python3.99 -I -m venv --clear ${root}/.work/venv`,
    PIP_INSTALL,
    "npm ci --no-audit --no-fund --prefix .",
    "npm ci --no-audit --no-fund --prefix scripts/ci-deps",
  ]);
});

test("--node runs only the Node step, and skips a current install", () => {
  const r = run(["--node", "--playwright"]);
  assert.equal(r.status, 0, r.stderr);
  assert.deepEqual(r.calls, [
    "npm ci --no-audit --no-fund --prefix .",
    "npm ci --no-audit --no-fund --prefix scripts/ci-deps",
  ]);
  assert.match(
    r.stdout,
    /setup-env: installed \.\/package-lock\.json into \.\/node_modules/,
  );
  assert.deepEqual(run(["--node"]).calls, []);
});

test("--node fails when npm ci fails", () => {
  stub("npm", "exit 1");
  const r = run(["--node"]);
  assert.equal(r.status, 1);
  assert.deepEqual(r.calls, ["npm ci --no-audit --no-fund --prefix ."]);
});

test("a second run with unchanged lock files installs nothing", () => {
  run();
  const r = run();
  assert.equal(r.status, 0, r.stderr);
  assert.deepEqual(r.calls, []);
});

test("a changed lock file reinstalls only what it pins", () => {
  run();
  writeFileSync(join(root, "package-lock.json"), '{"v":3}\n');
  const r = run();
  assert.deepEqual(r.calls, ["npm ci --no-audit --no-fund --prefix ."]);
});

test("Chromium is installed only when asked, by flag or by env", () => {
  run();
  assert.ok(!run().calls.some((c) => c.startsWith("node ")));
  assert.deepEqual(run(["--playwright"]).calls, [
    "sudo -n true",
    "node node_modules/playwright/cli.js install chromium",
  ]);
  assert.deepEqual(
    run([], { SETUP_ENV_PLAYWRIGHT: "1" }).calls.at(-1),
    "node node_modules/playwright/cli.js install chromium",
  );
});

test("with sudo, Chromium comes with its system libraries", () => {
  run();
  stub("sudo", "exit 0");
  assert.equal(
    run(["--playwright"]).calls.at(-1),
    "node node_modules/playwright/cli.js install --with-deps chromium",
  );
});

test("under Actions the venv and node_modules/.bin go on GITHUB_PATH", () => {
  const pathFile = join(dir, "github-path");
  writeFileSync(pathFile, "");
  assert.equal(run([], { GITHUB_PATH: pathFile }).status, 0);
  assert.equal(
    readFileSync(pathFile, "utf8"),
    `${root}/.work/venv/bin\n${root}/node_modules/.bin\n`,
  );
});

test("no matching Python and no uv fails without installing", () => {
  rmSync(join(stubs, "python3.99"));
  const r = run([], {
    PATH: restrictedPath(["cat", "cut", "tr", "sha256sum"]),
  });
  assert.equal(r.status, 1);
  assert.match(r.stderr, /no Python 3\.99/);
  assert.deepEqual(r.calls, []);
});

test("an unknown argument is a usage error", () => {
  const r = run(["--bogus"]);
  assert.equal(r.status, 2);
  assert.match(r.stderr, /unknown argument: --bogus/);
});

test("a changed requirements file rebuilds the venv", () => {
  run();
  writeFileSync(
    join(root, ".github/requirements-ci.txt"),
    "pytest==9.1.2 --hash=sha256:bb\n",
  );
  const r = run();
  assert.deepEqual(r.calls, [
    `python3.99 -I -m venv --clear ${root}/.work/venv`,
    PIP_INSTALL,
  ]);
});

test("SETUP_ENV_VENV places the venv", () => {
  const venv = join(dir, "elsewhere");
  const r = run([], { SETUP_ENV_VENV: venv });
  assert.equal(r.status, 0, r.stderr);
  assert.equal(r.calls[0], `python3.99 -I -m venv --clear ${venv}`);
});

test("with no matching Python, uv makes the venv", () => {
  rmSync(join(stubs, "python3.99"));
  stub(
    "uv",
    `mkdir -p "\${@: -1}/bin"
printf '#!/usr/bin/env bash\\necho "venv-python $*" >>"${log}"\\n' >"\${@: -1}/bin/python"
chmod +x "\${@: -1}/bin/python"`,
  );
  const r = run([], { PATH: restrictedPath(HOST_TOOLS) });
  assert.equal(
    r.calls[0],
    `uv venv --quiet --seed --clear --python 3.99 ${root}/.work/venv`,
  );
  assert.equal(r.calls[1], PIP_INSTALL);
});

test("a relative --root resolves against the caller's directory", () => {
  const pathFile = join(dir, "github-path");
  writeFileSync(pathFile, "");
  writeFileSync(log, "");
  const r = spawnSync(bash, [script, "--root", "repo"], {
    cwd: dir,
    encoding: "utf8",
    env: {
      ...process.env,
      PATH: `${stubs}:${process.env.PATH}`,
      GITHUB_PATH: pathFile,
      SETUP_ENV_PLAYWRIGHT: "",
      CI: "true",
    },
  });
  assert.equal(r.status, 0, r.stderr);
  assert.equal(
    readFileSync(pathFile, "utf8"),
    `${root}/.work/venv/bin\n${root}/node_modules/.bin\n`,
  );
});

test("an older shellcheck on PATH gets the pinned release in the venv's bin", () => {
  shellcheck("0.9.0");
  stub("uname", 'echo "Linux x86_64"');
  release(pinnedVersion);
  stub(
    "sha256sum",
    `case "$1" in *.tar.gz) echo "${pin}  $1" ;; *) ${which("sha256sum")} "$@" ;; esac`,
  );
  const r = run();
  assert.equal(r.status, 0, r.stderr);
  assert.ok(pin, "setup-env.sh pins a shellcheck_sha256");
  assert.ok(
    r.calls.some((c) =>
      c.startsWith(
        `curl -fsSL --retry 7 --retry-all-errors https://github.com/koalaman/shellcheck/releases/download/v${pinnedVersion}/shellcheck-v${pinnedVersion}.linux.x86_64.tar.gz -o `,
      ),
    ),
    r.calls.join("\n"),
  );
  const installed = spawnSync(
    join(root, ".work/venv/bin/shellcheck"),
    ["--version"],
    { encoding: "utf8" },
  );
  assert.equal(installed.stdout.trim(), `version: ${pinnedVersion}`);
  assert.ok(!run().calls.some((c) => c.startsWith("curl ")));
});

test("a shellcheck download that fails its checksum installs nothing", () => {
  shellcheck("0.9.0");
  stub("uname", 'echo "Linux x86_64"');
  release(pinnedVersion);
  const r = run();
  assert.equal(r.status, 1);
  assert.match(r.stderr, /checksum/);
  assert.equal(existsSync(join(root, ".work/venv/bin/shellcheck")), false);
});

test("off Linux x86_64 an older shellcheck is reported, not replaced", () => {
  shellcheck("0.9.0");
  stub("uname", 'echo "Darwin arm64"');
  const r = run();
  assert.equal(r.status, 0, r.stderr);
  assert.ok(r.stderr.includes(`no shellcheck ${pinnedVersion} `), r.stderr);
  assert.ok(!r.calls.some((c) => c.startsWith("curl ")));
});

test("falls back to hostedtoolcache newest patch with LD_LIBRARY_PATH recorded and exported to GITHUB_ENV", () => {
  rmSync(join(stubs, "python3.99"));
  stub("uname", 'if [ "$1" = -m ]; then echo "x86_64"; else echo "Linux x86_64"; fi');
  const tc = join(dir, "toolcache");
  for (const patch of ["9", "10"]) {
    const binDir = join(tc, "Python", `3.99.${patch}`, "x64", "bin");
    const libDir = join(tc, "Python", `3.99.${patch}`, "x64", "lib");
    mkdirSync(binDir, { recursive: true });
    mkdirSync(libDir, { recursive: true });
    const pyPath = join(binDir, "python3.99");
    writeExecutable(
      pyPath,
      `#!/usr/bin/env bash
if [[ ":\${LD_LIBRARY_PATH:-}:" != *":${libDir}:"* ]]; then
  echo "libpython3.99.so: cannot open shared object file" >&2
  exit 127
fi
echo "tc-3.99.${patch} $*" >>"${log}"
if [ "$2" = -m ] && [ "$3" = venv ]; then
  mkdir -p "$5/bin"
  cat >"$5/bin/python" <<'PY'
#!/usr/bin/env bash
if [[ ":\${LD_LIBRARY_PATH:-}:" != *":${libDir}:"* ]]; then
  exit 127
fi
echo "venv-python $*" >>"${log}"
PY
  chmod +x "$5/bin/python"
fi
`,
    );
  }
  const PATH = restrictedPath([...HOST_TOOLS, "rm", "nice"]);
  const envFile = join(dir, "github-env");
  const wantLib = join(tc, "Python", "3.99.10", "x64", "lib");
  const runCached = (ldLibraryPath = "") => {
    writeFileSync(envFile, "");
    const r = run([], {
      PATH,
      SETUP_ENV_TOOL_CACHE: tc,
      GITHUB_ENV: envFile,
      LD_LIBRARY_PATH: ldLibraryPath,
    });
    assert.equal(r.status, 0, r.stderr);
    assert.equal(
      readFileSync(envFile, "utf8").trim(),
      `LD_LIBRARY_PATH=${wantLib}`,
    );
    return r;
  };
  const assertRecordedLib = () =>
    assert.equal(
      readFileSync(join(root, ".work/venv/.ld-library-path"), "utf8").trim(),
      wantLib,
    );

  const r = runCached();
  const nonUname = r.calls.filter((c) => !c.startsWith("uname "));
  assert.equal(
    nonUname[0],
    `tc-3.99.10 -I -m venv --clear ${root}/.work/venv`,
  );
  assert.equal(nonUname[1], PIP_INSTALL);
  assertRecordedLib();

  assert.deepEqual(runCached().calls, []);

  writeFileSync(
    join(root, ".github/requirements-ci.txt"),
    "pytest==9.1.2 --hash=sha256:bb\n",
  );
  runCached();
  assertRecordedLib();

  rmSync(join(root, ".work"), { recursive: true, force: true });
  runCached(wantLib);
  assertRecordedLib();
});

test("falls back to ~/.local/bin/uv when uv is not on PATH", () => {
  rmSync(join(stubs, "python3.99"));
  const home = join(dir, "home");
  mkdirSync(join(home, ".local/bin"), { recursive: true });
  const uvPath = join(home, ".local/bin/uv");
  writeExecutable(
    uvPath,
    `#!/usr/bin/env bash
echo "home-uv $*" >>"${log}"
mkdir -p "\${@: -1}/bin"
printf '#!/usr/bin/env bash\\necho "venv-python $*" >>"${log}"\\n' >"\${@: -1}/bin/python"
chmod +x "\${@: -1}/bin/python"
`,
  );
  const r = run([], {
    PATH: restrictedPath([...HOST_TOOLS, "rm", "nice"]),
    HOME: home,
  });
  assert.equal(r.status, 0, r.stderr);
  assert.equal(
    r.calls[0],
    `home-uv venv --quiet --seed --clear --python 3.99 ${root}/.work/venv`,
  );
});

const HOOKS = ["pre-commit", "commit-msg", "pre-push"];

function git(...args) {
  const r = spawnSync("git", args, { encoding: "utf8" });
  assert.equal(r.status, 0, r.stderr);
}

function lefthookStub(folder = stubs) {
  const hooks = join(root, ".git/hooks");
  mkdirSync(folder, { recursive: true });
  writeExecutable(
    join(folder, "lefthook"),
    `#!/usr/bin/env bash
echo "lefthook $*" >>"${log}"
mkdir -p "${hooks}"
touch ${HOOKS.map((hook) => `"${hooks}/${hook}"`).join(" ")}
`,
  );
}

const hookRun = (args = ["--node"], env = {}) => run(args, { CI: "", ...env });
const lefthookCalls = (r) => r.calls.filter((c) => c.startsWith("lefthook"));

for (const args of [[], ["--node"]]) {
  test(`missing git hooks are installed after the Node packages, once: [${args}]`, () => {
    git("init", "-q", root);
    lefthookStub();
    const first = hookRun(args);
    assert.equal(first.status, 0, first.stderr);
    assert.deepEqual(first.calls.slice(-2), [
      "npm ci --no-audit --no-fund --prefix scripts/ci-deps",
      "lefthook install",
    ]);
    assert.deepEqual(hookRun(args).calls, []);
  });
}

test("one missing git hook is enough to install", () => {
  git("init", "-q", root);
  lefthookStub();
  hookRun();
  rmSync(join(root, ".git/hooks/commit-msg"));
  assert.deepEqual(hookRun().calls, ["lefthook install"]);
});

test("CI and a folder outside git get no git hooks", () => {
  lefthookStub();
  assert.deepEqual(lefthookCalls(hookRun()), []);
  git("init", "-q", root);
  assert.deepEqual(lefthookCalls(hookRun(["--node"], { CI: "true" })), []);
});

test("a repository without lefthook.yml gets no git hooks", () => {
  git("init", "-q", root);
  rmSync(join(root, "lefthook.yml"));
  lefthookStub();
  const r = hookRun();
  assert.equal(r.status, 0, r.stderr);
  assert.deepEqual(lefthookCalls(r), []);
});

test("a failed lefthook install is reported with the missing hooks and does not stop the run", () => {
  git("init", "-q", root);
  writeExecutable(join(root, ".git/hooks/pre-commit"), "");
  stub("lefthook", "echo 'hooks folder is read-only' >&2; exit 1");
  const pathFile = join(dir, "github-path");
  const r = hookRun([], { GITHUB_PATH: pathFile });
  assert.equal(r.status, 0, r.stderr);
  assert.match(
    r.stderr,
    /^hooks folder is read-only\nsetup-env: lefthook install failed[^\n]*: commit-msg pre-push \([^\n]*\)[^\n]* Fix: [^\n]*\n$/,
  );
  assert.ok(existsSync(pathFile));
});

test("a linked worktree uses the git hooks of its main clone", () => {
  const main = join(dir, "main");
  git("init", "-q", main);
  git("-C", main, "-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", "commit", "-q", "--allow-empty", "-m", "base");
  for (const hook of HOOKS) writeExecutable(join(main, ".git/hooks", hook), "");
  const files = join(dir, "files");
  renameSync(root, files);
  git("-C", main, "worktree", "add", "-q", root);
  cpSync(files, root, { recursive: true });
  lefthookStub(join(dir, "stubs"));
  const r = hookRun();
  assert.equal(r.status, 0, r.stderr);
  assert.deepEqual(lefthookCalls(r), []);
});

test("lefthook from node_modules/.bin installs the hooks, and without any lefthook a notice names the install", () => {
  git("init", "-q", root);
  const PATH = restrictedPath([...HOST_TOOLS, "git", "nice", "touch"]);
  const none = hookRun(["--node"], { PATH });
  assert.equal(none.status, 0, none.stderr);
  assert.match(none.stderr, /^setup-env: [^\n]*npm install --global lefthook[^\n]*\n$/);
  assert.deepEqual(lefthookCalls(none), []);
  lefthookStub(join(root, "node_modules/.bin"));
  assert.deepEqual(hookRun(["--node"], { PATH }).calls, ["lefthook install"]);
});
