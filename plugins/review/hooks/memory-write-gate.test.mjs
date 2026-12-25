import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import {
  mkdirSync,
  mkdtempSync,
  readFileSync,
  realpathSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, win32 } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { decide as gate, repoIdFromCommonDir, resolveRepoId } from "./memory-write-gate.mjs";

for (const key of ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR"])
  delete process.env[key];

const here = dirname(fileURLToPath(import.meta.url));
const hook = join(here, "memory-write-gate.mjs");
const run = (payload, env = {}) =>
  spawnSync("node", [hook], { input: payload, encoding: "utf8", env: { ...process.env, ...env } });
const HOME = "/profiles/u";
const MEM = `${HOME}/.claude/agent-memory`;
const REPO_ID = "my-repo-a1b2c3d4e5f6";
const OTHER_REPO_ID = "other-repo-998877665544";
const decide = (payload, opts = {}) =>
  gate(payload, { env: {}, home: HOME, repoId: REPO_ID, ...opts });
const call = (agent, file_path, tool_name = "Write", extra = {}) => ({
  ...(agent === undefined ? {} : { agent_type: agent }),
  tool_name,
  tool_input: { file_path },
  ...extra,
});

const MEMORY_AGENTS = [
  "architecture-guardian",
  "ci-log-auditor",
  "doc-drift-detector",
  "code-reviewer",
  "security-reviewer",
];

function git(dir, args) {
  return execFileSync(
    "git",
    [
      "-C",
      dir,
      "-c",
      "commit.gpgsign=false",
      "-c",
      "user.name=Test",
      "-c",
      "user.email=test@example.com",
      ...args,
    ],
    {
      encoding: "utf8",
      env: { ...process.env, GIT_CONFIG_NOSYSTEM: "1", GIT_CONFIG_GLOBAL: "/dev/null" },
      stdio: ["ignore", "pipe", "pipe"],
    },
  );
}

function initRepo(dir) {
  mkdirSync(dir, { recursive: true });
  git(dir, ["init", "-q", "-b", "main"]);
  writeFileSync(join(dir, "README.md"), "init\n");
  git(dir, ["add", "README.md"]);
  git(dir, ["commit", "-q", "-m", "init"]);
}

test("each memory agent may write and edit inside its own repository memory partition", () => {
  for (const agent of MEMORY_AGENTS) {
    const path = `${MEM}/review-${agent}/${REPO_ID}/MEMORY.md`;
    assert.equal(decide(call(`review:${agent}`, path)), null, `Write ${agent}`);
    assert.equal(decide(call(`review:${agent}`, path, "Edit")), null, `Edit ${agent}`);
  }
});

test("an Edit or Write of a source file by a memory agent is denied", () => {
  for (const agent of MEMORY_AGENTS) {
    assert.match(
      decide(call(`review:${agent}`, "/repo/src/app.ts", "Edit")),
      /denied/,
      `Edit ${agent}`,
    );
    assert.match(decide(call(`review:${agent}`, "/repo/README.md")), /denied/, `Write ${agent}`);
  }
});

test("a memory agent cannot write to the unpartitioned root, another repo partition, another agent, or escape its own", () => {
  for (const path of [
    `${MEM}/review-doc-drift-detector/MEMORY.md`,
    `${MEM}/review-doc-drift-detector/notes.md`,
    `${MEM}/review-doc-drift-detector/${OTHER_REPO_ID}/MEMORY.md`,
    `${MEM}/review-doc-drift-detector/${REPO_ID}`,
    `${MEM}/review-doc-drift-detector/${REPO_ID}-x/MEMORY.md`,
    `${MEM}/review-doc-drift-detector/${REPO_ID}/../MEMORY.md`,
    `${MEM}/review-doc-drift-detector/${REPO_ID}/../${OTHER_REPO_ID}/MEMORY.md`,
    `${MEM}/review-doc-drift-detector/${REPO_ID}/${"../".repeat(4)}settings.json`,
    `${MEM}/review-doc-drift-detector/${REPO_ID}/sub/../MEMORY.md`,
    `${MEM}/review-code-reviewer/${REPO_ID}/MEMORY.md`,
    `${MEM}/review-doc-drift-detector`,
    `${MEM}/review-doc-drift-detector-x/${REPO_ID}/MEMORY.md`,
    `${HOME}/.claude/settings.json`,
    `/repo/.claude/agent-memory/review-doc-drift-detector/${REPO_ID}/MEMORY.md`,
    "/repo/.claude/agent-memory-local/review-doc-drift-detector/MEMORY.md",
  ])
    assert.match(decide(call("review:doc-drift-detector", path)), /denied/, path);
});

test("the memory partition is under CLAUDE_CONFIG_DIR when set and under the home .claude", () => {
  const env = { CLAUDE_CONFIG_DIR: "/cfg" };
  assert.equal(
    decide(
      call("review:code-reviewer", `/cfg/agent-memory/review-code-reviewer/${REPO_ID}/MEMORY.md`),
      { env },
    ),
    null,
  );
  assert.equal(
    decide(call("review:code-reviewer", `${MEM}/review-code-reviewer/${REPO_ID}/MEMORY.md`), {
      env,
    }),
    null,
  );
  assert.match(
    decide(call("review:code-reviewer", "/cfg/agent-memory/review-code-reviewer/MEMORY.md"), {
      env,
    }),
    /denied/,
  );
  assert.match(
    decide(
      call(
        "review:code-reviewer",
        `/cfg/agent-memory/review-code-reviewer/${OTHER_REPO_ID}/MEMORY.md`,
      ),
      { env },
    ),
    /denied/,
  );
  assert.match(decide(call("review:code-reviewer", "/cfg/settings.json"), { env }), /denied/);
  assert.match(
    decide(
      call("review:code-reviewer", `/cfg/agent-memory/review-code-reviewer/${REPO_ID}/MEMORY.md`),
    ),
    /denied/,
  );
  assert.match(
    decide(
      call(
        "review:code-reviewer",
        `/relative/agent-memory/review-code-reviewer/${REPO_ID}/MEMORY.md`,
      ),
      {
        env: { CLAUDE_CONFIG_DIR: "relative" },
        home: "",
      },
    ),
    /denied/,
  );
  assert.match(
    decide(call("review:code-reviewer", `${MEM}/review-code-reviewer/${REPO_ID}/MEMORY.md`), {
      home: "",
    }),
    /denied/,
  );
  assert.match(
    decide(
      call(
        "review:code-reviewer",
        `${HOME}/agent-memory/review-code-reviewer/${REPO_ID}/MEMORY.md`,
      ),
    ),
    /denied/,
  );
  assert.match(
    decide(
      call(
        "review:code-reviewer",
        `${HOME}/.claude/agent-memory/code-reviewer/${REPO_ID}/MEMORY.md`,
      ),
    ),
    /denied/,
  );
  const underCwd = join(
    process.cwd(),
    "rel",
    "agent-memory",
    "review-code-reviewer",
    REPO_ID,
    "MEMORY.md",
  );
  assert.match(
    decide(call("review:code-reviewer", underCwd), { env: { CLAUDE_CONFIG_DIR: "rel" }, home: "" }),
    /denied/,
    "a relative root never resolves against the cwd",
  );
});

test("code-reviewer and security-reviewer may write their findings path", () => {
  for (const agent of ["code-reviewer", "security-reviewer"]) {
    for (const path of [
      `/repo/.work/reviews/feat-21338-x/20261208T220000Z-${agent}.md`,
      `/repo/.work/reviews/feat-21338-x/20261208T220000Z-${agent}-2.md`,
      `/srv/other-worktree/.work/reviews/main/20261208T220000Z-${agent}.md`,
      `/repo/.claude/worktrees/feat-1/.work/reviews/feat-1/20261208T220000Z-${agent}.md`,
      `/repo/.claude/worktrees/feat-1/.work/reviews/feat-1/20261208T220000Z-${agent}-2.md`,
      `/repo/.claude/worktrees/feat-1/reviews/feat-1/20261208T220000Z-${agent}.md`,
    ])
      assert.equal(decide(call(`review:${agent}`, path)), null, `${agent} ${path}`);
  }
});

test("a findings-shaped path off the agent contract is denied", () => {
  for (const path of [
    "/repo/.work/reviews/feat-x/20261208T220000Z-security-reviewer.md",
    "/repo/.work/reviews/feat-x/20261208T220000Z-code-reviewer.txt",
    "/repo/.work/reviews/feat-x/../20261208T220000Z-code-reviewer.md",
    "/repo/.work/reviews/20261208T220000Z-code-reviewer.md",
    "/repo/.work/reviews/Feat-X/20261208T220000Z-code-reviewer.md",
    "/repo/src/reviews/feat-x/20261208T220000Z-code-reviewer.md/../../app.ts",
  ])
    assert.match(decide(call("review:code-reviewer", path)), /denied/, path);
});

test("a findings-shaped path under .claude config dirs or a nested .claude inside a worktree is denied", () => {
  for (const path of [
    `${HOME}/.claude/rules/reviews/feat-x/20261208T220000Z-code-reviewer.md`,
    `${HOME}/.claude/commands/reviews/feat-x/20261208T220000Z-code-reviewer.md`,
    `${HOME}/.claude/worktrees/feat-1/.work/reviews/feat-1/20261208T220000Z-code-reviewer.md`,
    "/repo/.claude/rules/reviews/feat-x/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/commands/reviews/feat-x/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/agents/reviews/feat-x/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/skills/reviews/feat-x/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/hooks/reviews/feat-x/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/settings.json",
    "/repo/.claude/settings.local.json",
    "/repo/.claude/reviews/feat-x/loosened-check-patterns.json",
    "/repo/.claude/worktrees/reviews/feat-x/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/worktrees/feat-1/.claude/rules/reviews/feat-1/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/worktrees/feat-1/.claude/commands/reviews/feat-1/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/worktrees/feat-1/.claude/agents/reviews/feat-1/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/worktrees/feat-1/.claude/skills/reviews/feat-1/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/worktrees/feat-1/.claude/hooks/reviews/feat-1/20261208T220000Z-code-reviewer.md",
    "/repo/.claude/worktrees/feat-1/.claude/settings.json",
    "/repo/.claude/worktrees/feat-1/.claude/worktrees/nested/.work/reviews/feat-1/20261208T220000Z-code-reviewer.md",
  ])
    assert.match(decide(call("review:code-reviewer", path)), /denied/, path);

  const env = { CLAUDE_CONFIG_DIR: "/cfg" };
  assert.match(
    decide(
      call("review:code-reviewer", "/cfg/rules/reviews/feat-x/20261208T220000Z-code-reviewer.md"),
      { env },
    ),
    /denied/,
    "findings path inside custom CLAUDE_CONFIG_DIR",
  );
  assert.match(
    decide(
      call(
        "review:code-reviewer",
        `/cfg/agent-memory/review-code-reviewer/${OTHER_REPO_ID}/reviews/feat-x/20261208T220000Z-code-reviewer.md`,
      ),
      { env },
    ),
    /denied/,
    "findings-shaped path inside another repo partition under CLAUDE_CONFIG_DIR",
  );
});

test("the other three memory agents have no findings path", () => {
  assert.match(
    decide(
      call(
        "review:architecture-guardian",
        "/repo/.work/reviews/feat-x/20261208T220000Z-architecture-guardian.md",
      ),
    ),
    /denied/,
  );
  assert.match(
    decide(
      call(
        "review:architecture-guardian",
        "/repo/.claude/worktrees/feat-1/.work/reviews/feat-1/20261208T220000Z-architecture-guardian.md",
      ),
    ),
    /denied/,
  );
  assert.match(
    decide(
      call("review:ci-log-auditor", "/repo/.work/reviews/feat-x/20261208T220000Z-code-reviewer.md"),
    ),
    /denied/,
  );
  assert.match(
    decide(
      call(
        "review:doc-drift-detector",
        "/repo/.work/reviews/feat-x/20261208T220000Z-doc-drift-detector.md",
      ),
    ),
    /denied/,
  );
});

test("code-reviewer may write the loosened-check patterns file its definition names, including in a .claude worktree", () => {
  assert.equal(
    decide(call("review:code-reviewer", "/repo/.work/reviews/feat-x/loosened-check-patterns.json")),
    null,
  );
  assert.equal(
    decide(
      call(
        "review:code-reviewer",
        "/repo/.claude/worktrees/feat-1/.work/reviews/feat-1/loosened-check-patterns.json",
      ),
    ),
    null,
  );
  assert.match(
    decide(
      call("review:security-reviewer", "/repo/.work/reviews/feat-x/loosened-check-patterns.json"),
    ),
    /denied/,
  );
  assert.match(
    decide(
      call(
        "review:security-reviewer",
        "/repo/.claude/worktrees/feat-1/.work/reviews/feat-1/loosened-check-patterns.json",
      ),
    ),
    /denied/,
  );
});

test("calls outside the five memory agents are unaffected", () => {
  assert.equal(
    decide(call(undefined, "/repo/src/app.ts", "Edit")),
    null,
    "main thread, no agent_type",
  );
  assert.equal(decide(call("Explore", "/repo/src/app.ts")), null);
  assert.equal(
    decide(call("review:brief-reviewer", "/repo/src/app.ts")),
    null,
    "a review agent without memory",
  );
  assert.equal(
    decide(call("other:code-reviewer", "/repo/src/app.ts")),
    null,
    "another plugin agent of the same name",
  );
  assert.equal(
    decide(call("code-reviewer", "/repo/src/app.ts")),
    null,
    "a project agent of the same name",
  );
});

test("on Windows, memory partitions and .claude/worktrees findings paths work with backslash and forward slash", () => {
  const win = { pathApi: win32, home: "D:\\profiles\\u", repoId: REPO_ID };
  for (const [agent, path, over] of [
    [
      "ci-log-auditor",
      `D:\\profiles\\u\\.claude\\agent-memory\\review-ci-log-auditor\\${REPO_ID}\\notes\\runs.md`,
    ],
    ["ci-log-auditor", `D:/profiles/u/.claude/agent-memory/review-ci-log-auditor/${REPO_ID}/x.md`],
    [
      "ci-log-auditor",
      `E:\\cfg\\agent-memory\\review-ci-log-auditor\\${REPO_ID}\\x.md`,
      { env: { CLAUDE_CONFIG_DIR: "E:/cfg" } },
    ],
    ["code-reviewer", "C:\\repo\\.work\\reviews\\fix-a.b_c\\20261208T220000Z-code-reviewer.md"],
    [
      "code-reviewer",
      "C:\\repo\\.claude\\worktrees\\feat-1\\.work\\reviews\\feat-1\\20261208T220000Z-code-reviewer.md",
    ],
    [
      "security-reviewer",
      "C:/repo/.claude/worktrees/feat-1/.work/reviews/feat-1/20261208T220000Z-security-reviewer.md",
    ],
    [
      "code-reviewer",
      "C:\\repo\\.claude\\worktrees\\feat-1\\.work\\reviews\\feat-1\\loosened-check-patterns.json",
    ],
  ])
    assert.equal(decide(call(`review:${agent}`, path), { ...win, ...over }), null, path);

  for (const deniedPath of [
    "C:\\repo\\src\\app.ts",
    "D:\\profiles\\u\\.claude\\agent-memory\\review-ci-log-auditor\\MEMORY.md",
    `D:\\profiles\\u\\.claude\\agent-memory\\review-ci-log-auditor\\${OTHER_REPO_ID}\\MEMORY.md`,
    `D:\\profiles\\u\\.claude\\agent-memory\\review-ci-log-auditor\\${REPO_ID}\\..\\..\\..\\..\\src\\app.ts`,
  ])
    assert.match(decide(call("review:ci-log-auditor", deniedPath), win), /denied/, deniedPath);

  for (const deniedFindings of [
    "C:\\repo\\.claude\\rules\\reviews\\feat-1\\20261208T220000Z-code-reviewer.md",
    "C:\\repo\\.CLAUDE\\rules\\reviews\\feat-1\\20261208T220000Z-code-reviewer.md",
    "C:\\repo\\.claude\\commands\\reviews\\feat-1\\20261208T220000Z-code-reviewer.md",
    "C:\\repo\\.claude\\worktrees\\feat-1\\.claude\\rules\\reviews\\feat-1\\20261208T220000Z-code-reviewer.md",
    "C:\\repo\\.claude\\worktrees\\feat-1\\.CLAUDE\\commands\\reviews\\feat-1\\20261208T220000Z-code-reviewer.md",
    "C:\\repo\\.claude\\worktrees\\reviews\\feat-1\\20261208T220000Z-code-reviewer.md",
    "D:\\profiles\\u\\.claude\\worktrees\\feat-1\\.work\\reviews\\feat-1\\20261208T220000Z-code-reviewer.md",
  ])
    assert.match(
      decide(call("review:code-reviewer", deniedFindings), win),
      /denied/,
      deniedFindings,
    );

  assert.equal(
    repoIdFromCommonDir("C:\\Work\\MyApp\\.git", win32),
    repoIdFromCommonDir("c:/work/myapp/.git", win32),
    "Windows repo-id normalizes slashes and case",
  );
});

const posixOnly = { skip: process.platform === "win32" };

test(
  "on POSIX a backslash is part of a file name, so a backslash-spelled memory path is denied",
  posixOnly,
  () => {
    assert.match(
      decide(
        call(
          "review:doc-drift-detector",
          `${HOME}/.claude\\agent-memory\\review-doc-drift-detector\\${REPO_ID}\\app.ts`,
        ),
      ),
      /denied/,
    );
    assert.match(
      decide(
        call(
          "review:code-reviewer",
          "/repo/.work\\reviews\\feat-x\\20261208T220000Z-code-reviewer.md",
        ),
      ),
      /denied/,
    );
  },
);

test("per-repository partition shares one repo-id across worktrees, isolates distinct repos, and fails closed outside git", (t) => {
  const scratch = realpathSync(mkdtempSync(join(tmpdir(), "memory-write-gate-git-")));
  t.after(() => rmSync(scratch, { recursive: true, force: true }));

  const home = join(scratch, "home");
  const repoA = join(scratch, "org-a", "app");
  const repoB = join(scratch, "org-b", "app");
  const worktreeExternal = join(scratch, "worktree-a");
  const worktreeDotClaude = join(repoA, ".claude", "worktrees", "wt-1");
  const nonRepo = join(scratch, "outside");
  mkdirSync(home, { recursive: true });
  mkdirSync(nonRepo, { recursive: true });

  initRepo(repoA);
  initRepo(repoB);
  mkdirSync(join(repoA, "nested", "dir"), { recursive: true });
  git(repoA, ["worktree", "add", "-q", "-b", "feat/ext", worktreeExternal]);
  git(repoA, ["worktree", "add", "-q", "-b", "feat/dotclaude", worktreeDotClaude]);

  const idA = resolveRepoId(repoA);
  const idASub = resolveRepoId(join(repoA, "nested", "dir"));
  const idAExt = resolveRepoId(worktreeExternal);
  const idADotClaude = resolveRepoId(worktreeDotClaude);
  const idB = resolveRepoId(repoB);

  assert.match(idA, /^app-[0-9a-f]{12}$/);
  assert.equal(idASub, idA, "subdirectory shares repo-id");
  assert.equal(idAExt, idA, "linked worktree shares repo-id");
  assert.equal(idADotClaude, idA, ".claude/worktrees/<name> worktree shares repo-id");
  assert.match(idB, /^app-[0-9a-f]{12}$/);
  assert.notEqual(idB, idA, "distinct repos with the same basename get distinct repo-ids");
  assert.equal(resolveRepoId(nonRepo), null, "directory outside git resolves to null");
  assert.equal(
    resolveRepoId(nonRepo, { env: { ...process.env, GIT_DIR: join(repoA, ".git") } }),
    null,
    "ambient GIT_DIR does not spoof repo resolution outside a git repo",
  );
  assert.equal(
    resolveRepoId(repoB, { env: { ...process.env, GIT_DIR: join(repoA, ".git") } }),
    idB,
    "ambient GIT_DIR does not spoof repo B as repo A",
  );

  const memRoot = join(home, ".claude", "agent-memory", "review-security-reviewer");
  const memA = join(memRoot, idA, "MEMORY.md");
  const memB = join(memRoot, idB, "MEMORY.md");
  const memUnpartitioned = join(memRoot, "MEMORY.md");
  const opts = { env: {}, home };

  const wtFindings = join(
    worktreeDotClaude,
    ".work",
    "reviews",
    "feat-dotclaude",
    "20261208T220000Z-security-reviewer.md",
  );
  const allowed = null;
  for (const [cwd, path, expected, message, tool = "Write"] of [
    [repoA, memA, allowed, "repo A writes own partition"],
    [worktreeExternal, memA, allowed, "worktree of A writes A partition", "Edit"],
    [worktreeDotClaude, memA, allowed, ".claude worktree of A writes A partition"],
    [repoA, memB, /denied/, "repo A cannot write repo B partition"],
    [repoA, memUnpartitioned, /denied/, "repo A cannot write unpartitioned root"],
    [repoB, memB, allowed, "repo B writes own partition"],
    [repoB, memA, /denied/, "repo B cannot write repo A partition"],
    [repoB, memUnpartitioned, /denied/, "repo B cannot write unpartitioned root"],
    [nonRepo, memA, /no git repository/, "outside git fails closed on partition"],
    [nonRepo, memUnpartitioned, /no git repository/, "outside git fails closed on root"],
    [worktreeDotClaude, wtFindings, allowed, "findings inside .claude worktree allowed"],
  ]) {
    const decision = gate(call("review:security-reviewer", path, tool, { cwd }), opts);
    if (expected === allowed) assert.equal(decision, null, message);
    else assert.match(decision, expected, message);
  }
  assert.match(
    gate(call("review:security-reviewer", memA), { env: {}, home, cwd: nonRepo }),
    /no git repository/,
    "cwd option outside git fails closed",
  );
});

test(
  "a symlink inside the memory partition, at the partition root, or in findings cannot escape",
  posixOnly,
  (t) => {
    const repo = realpathSync(mkdtempSync(join(tmpdir(), "memory-write-gate-")));
    t.after(() => rmSync(repo, { recursive: true, force: true }));
    const agentDir = join(repo, ".claude", "agent-memory", "review-doc-drift-detector");
    const memory = join(agentDir, REPO_ID);
    const otherMemory = join(agentDir, OTHER_REPO_ID);
    const reviews = join(repo, ".work", "reviews");
    const wtReviews = join(repo, ".claude", "worktrees", "wt-1", ".work", "reviews");
    const rulesDir = join(repo, ".claude", "rules");
    mkdirSync(join(repo, "src"), { recursive: true });
    mkdirSync(memory, { recursive: true });
    mkdirSync(otherMemory, { recursive: true });
    mkdirSync(reviews, { recursive: true });
    mkdirSync(wtReviews, { recursive: true });
    mkdirSync(rulesDir, { recursive: true });
    writeFileSync(join(repo, "src", "app.ts"), "source\n");
    symlinkSync(join(repo, "src"), join(memory, "source"));
    symlinkSync(join(repo, "src", "app.ts"), join(memory, "notes.md"));
    symlinkSync(join(repo, "src", "missing.ts"), join(memory, "dangling.md"));
    symlinkSync(otherMemory, join(memory, "other"));
    symlinkSync(join(repo, "src"), join(reviews, "feat-x"));
    symlinkSync(rulesDir, join(wtReviews, "feat-rules"));

    const linkedPartitionId = "linked-repo-112233445566";
    symlinkSync(otherMemory, join(agentDir, linkedPartitionId));

    const at = { home: repo };
    for (const [path, message, tool] of [
      [join("source", "app.ts"), "directory link", "Edit"],
      [join("source", "new.ts"), "new file under a directory link"],
      ["notes.md", "file link", "Edit"],
      ["dangling.md", "dangling link"],
      [join("other", "MEMORY.md"), "link to sibling repo partition"],
    ])
      assert.match(
        decide(call("review:doc-drift-detector", join(memory, path), tool), at),
        /denied/,
        message,
      );
    assert.match(
      decide(call("review:doc-drift-detector", join(agentDir, linkedPartitionId, "MEMORY.md")), {
        home: repo,
        repoId: linkedPartitionId,
      }),
      /denied/,
      "symlinked partition root cannot escape to another partition",
    );
    assert.match(
      decide(
        call("review:code-reviewer", join(reviews, "feat-x", "20261208T220000Z-code-reviewer.md")),
      ),
      /denied/,
      "findings directory link",
    );
    assert.match(
      decide(
        call(
          "review:code-reviewer",
          join(wtReviews, "feat-rules", "20261208T220000Z-code-reviewer.md"),
        ),
      ),
      /denied/,
      "worktree findings link to .claude/rules",
    );
    assert.equal(
      decide(call("review:doc-drift-detector", join(memory, "MEMORY.md")), at),
      null,
      "a real file in the memory partition",
    );
  },
);

test(
  "a memory partition reached through a linked home .claude directory is still allowed",
  posixOnly,
  (t) => {
    const root = realpathSync(mkdtempSync(join(tmpdir(), "memory-write-gate-")));
    t.after(() => rmSync(root, { recursive: true, force: true }));
    mkdirSync(join(root, "dotclaude", "agent-memory", "review-ci-log-auditor", REPO_ID), {
      recursive: true,
    });
    mkdirSync(join(root, "home"));
    symlinkSync(join(root, "dotclaude"), join(root, "home", ".claude"));
    const path = join(
      root,
      "home",
      ".claude",
      "agent-memory",
      "review-ci-log-auditor",
      REPO_ID,
      "MEMORY.md",
    );
    assert.equal(decide(call("review:ci-log-auditor", path), { home: join(root, "home") }), null);
  },
);

test("the hook as registered prints a deny decision, stays silent on an allowed write, and supports --repo-id", (t) => {
  const scratch = realpathSync(mkdtempSync(join(tmpdir(), "memory-write-gate-cli-")));
  t.after(() => rmSync(scratch, { recursive: true, force: true }));
  const nonRepo = join(scratch, "no-git");
  mkdirSync(nonRepo, { recursive: true });

  const repoIdRun = spawnSync("node", [hook, "--repo-id", here], { encoding: "utf8" });
  assert.equal(repoIdRun.status, 0);
  const repoId = repoIdRun.stdout.trim();
  assert.match(repoId, /^[a-z0-9][a-z0-9._-]*-[0-9a-f]{12}$/);

  const nonRepoIdRun = spawnSync("node", [hook, "--repo-id", nonRepo], { encoding: "utf8" });
  assert.equal(nonRepoIdRun.status, 1);
  assert.equal(nonRepoIdRun.stdout, "");

  const denied = run(
    JSON.stringify(call("review:code-reviewer", "/repo/src/app.ts", "Edit", { cwd: here })),
  );
  assert.equal(denied.status, 0);
  const out = JSON.parse(denied.stdout).hookSpecificOutput;
  assert.equal(out.hookEventName, "PreToolUse");
  assert.equal(out.permissionDecision, "deny");
  assert.match(
    out.permissionDecisionReason,
    new RegExp(`agent-memory/review-code-reviewer/${repoId}/`),
  );

  const deniedRoot = run(
    JSON.stringify(
      call("review:code-reviewer", "/cfg/agent-memory/review-code-reviewer/MEMORY.md", "Write", {
        cwd: here,
      }),
    ),
    { CLAUDE_CONFIG_DIR: "/cfg" },
  );
  assert.equal(deniedRoot.status, 0);
  assert.equal(JSON.parse(deniedRoot.stdout).hookSpecificOutput.permissionDecision, "deny");

  const allowed = run(
    JSON.stringify(
      call(
        "review:code-reviewer",
        `/cfg/agent-memory/review-code-reviewer/${repoId}/MEMORY.md`,
        "Write",
        { cwd: here },
      ),
    ),
    { CLAUDE_CONFIG_DIR: "/cfg" },
  );
  assert.equal(allowed.status, 0);
  assert.equal(allowed.stdout, "");

  const garbage = run("not json");
  assert.equal(garbage.status, 0);
  assert.equal(garbage.stdout, "");
});

test("a plugin option false does not turn the security guard off", () => {
  const denied = run(JSON.stringify(call("review:security-reviewer", "/repo/src/app.ts")), {
    CLAUDE_PLUGIN_OPTION_MEMORY_WRITE_GATE_ENABLED: "false",
    CLAUDE_PROJECT_DIR: "",
  });
  assert.equal(JSON.parse(denied.stdout).hookSpecificOutput.permissionDecision, "deny");
});

test("hooks.json registers the gate on Write|Edit in exec form", () => {
  const cfg = JSON.parse(readFileSync(join(here, "hooks.json"), "utf8"));
  const entry = cfg.hooks.PreToolUse.find((e) =>
    e.hooks.some((h) => h.args?.[0]?.endsWith("/hooks/memory-write-gate.mjs")),
  );
  assert.equal(entry.matcher, "Write|Edit");
  assert.equal(entry.hooks[0].command, "node");
  assert.deepEqual(entry.hooks[0].args, ["${CLAUDE_PLUGIN_ROOT}/hooks/memory-write-gate.mjs"]);
});
