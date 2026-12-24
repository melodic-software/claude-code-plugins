// test-scope: plugins/evals/skills/validate/scripts/validate-cases.py plugins/evals/scripts/case_covers.py
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";

import { covers, globRegex, main } from "./suite-grant.mjs";

function withPlugin(files, run) {
  const dir = mkdtempSync(join(tmpdir(), "suite-grant-"));
  try {
    for (const [path, text] of Object.entries(files)) {
      mkdirSync(dirname(join(dir, path)), { recursive: true });
      writeFileSync(join(dir, path), text);
    }
    return run(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const caseYaml = (name, tags, tools) =>
  `schema_version: "1.1"\nname: ${name}\ntags: [${tags}]\nexecution:\n  prompt: Go.\n${tools === null ? "" : `  allowed_tools: [${tools}]\n`}`;

const SUITE = {
  "evals/code-review-a/prompt.md":
    "---\nname: code-review-a\ntags: [code-review]\nallowed_tools: [Read, Glob, Grep, Skill, Agent]\n---\nReview it.\n",
  "evals/code-review-b/prompt.md":
    "---\nname: code-review-b\ntags: [code-review]\nallowed_tools: [Read, Glob, Grep, Skill, Agent]\n---\nReview it.\n",
  "evals/codify-hand-off-a/case.yaml": caseYaml("codify-hand-off-a", "codify", "Read, Bash, Edit"),
  "evals/codify-hand-off-b/case.yaml": caseYaml(
    "codify-hand-off-b",
    "codify",
    "Read, Glob, Write, Bash",
  ),
  "evals/overridden/case.yaml": caseYaml("overridden", "codify", "Bash"),
  "evals/overridden/prompt.md": "---\nallowed_tools: [Read, WebFetch]\n---\nFetch it.\n",
  "evals/undeclared/case.yaml": caseYaml("undeclared", "codify", null),
  "evals/both-tags/case.yaml": caseYaml("both-tags", "joined", null),
  "evals/both-tags/prompt.md":
    "---\ntags: [narration]\nallowed_tools: [Bash, NotebookEdit]\n---\nNarrate it.\n",
  "evals/scoped/case.yaml": caseYaml("scoped", "scoped", '"Bash(git:*)", mcp__plugin_p_s__tool'),
  "evals/no-shell/case.yaml": caseYaml("no-shell", "audit-no-shell", "Read, Grep, WebFetch"),
};

function run(dir, args) {
  const out = [];
  const err = [];
  const status = main(
    args,
    () => `${dir}\tevals\n`,
    (line) => out.push(line),
    (line) => err.push(line),
  );
  return { status, out: out.join("\n"), err: err.join("\n") };
}

test("with no allow-tools the code-review cases need no grant beyond the read-only set", () => {
  withPlugin(SUITE, (dir) => {
    assert.deepEqual(run(dir, ["--case", "code-review-*"]), { status: 0, out: "", err: "" });
  });
});

test("with no allow-tools the codify hand-off cases get Bash,Edit,Write, the grant their VALID run used", () => {
  withPlugin(SUITE, (dir) => {
    assert.deepEqual(run(dir, ["--case", "codify-hand-off-*"]), {
      status: 0,
      out: "Bash,Edit,Write",
      err: "",
    });
  });
});

test("a tag selects the cases whose tools are unioned, and prompt.md overrides case.yaml's allowed_tools", () => {
  withPlugin(SUITE, (dir) => {
    assert.equal(run(dir, ["--tags", "codify"]).out, "Bash,Edit,WebFetch,Write");
    assert.equal(run(dir, ["--case", "overridden"]).out, "WebFetch");
  });
});

test("a tag from either case.yaml or prompt.md selects a case that sets tags in both", () => {
  withPlugin(SUITE, (dir) => {
    assert.equal(run(dir, ["--tags", "joined"]).out, "Bash,NotebookEdit");
    assert.equal(run(dir, ["--tags", "narration"]).out, "Bash,NotebookEdit");
  });
});

test("a case with no allowed_tools declares nothing to grant", () => {
  withPlugin(SUITE, (dir) => {
    assert.deepEqual(run(dir, ["--case", "undeclared"]), { status: 0, out: "", err: "" });
  });
});

test("the dispatch shape Read,Glob,Grep,Skill,Agent still runs the code-review cases with that grant", () => {
  withPlugin(SUITE, (dir) => {
    assert.deepEqual(
      run(dir, ["--case", "code-review-*", "--grant", "Read,Glob,Grep,Skill,Agent"]),
      {
        status: 0,
        out: "Read,Glob,Grep,Skill,Agent",
        err: "",
      },
    );
  });
});

test("an allow-tools grant that omits a declared tool fails, naming the case and the tool", () => {
  withPlugin(SUITE, (dir) => {
    const result = run(dir, [
      "--case",
      "codify-hand-off-*",
      "--grant",
      "Read,Glob,Grep,Skill,Agent",
    ]);
    assert.equal(result.status, 1);
    assert.equal(result.out, "");
    assert.match(result.err, /case codify-hand-off-a declares in allowed_tools: Bash, Edit;/);
    assert.match(result.err, /case codify-hand-off-b declares in allowed_tools: Write, Bash;/);
  });
});

test("allow-tools adds tools to the derived grant, such as a real MCP server's", () => {
  withPlugin(SUITE, (dir) => {
    assert.equal(
      run(dir, ["--case", "codify-hand-off-a", "--grant", "Bash, Edit, mcp__plugin_p_s__*"]).out,
      "Bash,Edit,mcp__plugin_p_s__*",
    );
  });
});

test("with env-scrub off a derived Bash grant fails, and an explicit allow-tools runs", () => {
  withPlugin(SUITE, (dir) => {
    const result = run(dir, ["--case", "codify-hand-off-*", "--env-scrub", "false"]);
    assert.equal(result.status, 1);
    assert.match(result.err, /env-scrub is off/);
    assert.equal(run(dir, ["--case", "scoped", "--env-scrub", "false"]).status, 1);
    assert.equal(run(dir, ["--case", "overridden", "--env-scrub", "false"]).out, "WebFetch");
    assert.deepEqual(
      run(dir, [
        "--case",
        "codify-hand-off-a",
        "--env-scrub",
        "false",
        "--grant",
        "Bash,Edit",
        "--dispatcher",
        "octo",
      ]),
      {
        status: 0,
        out: "Bash,Edit",
        err: "::warning::CLAUDE_CODE_SUBPROCESS_ENV_SCRUB is off for this run; Bash subprocesses can see the Claude credentials. Dispatched by octo.",
      },
    );
    assert.equal(run(dir, ["--case", "codify-hand-off-a", "--grant", "Bash,Edit"]).err, "");
  });
});

test("a bare tool covers its scoped form, and a mocked MCP tool is granted but never required", () => {
  withPlugin(SUITE, (dir) => {
    assert.equal(run(dir, ["--case", "scoped"]).out, "Bash(git:*),mcp__plugin_p_s__tool");
    assert.equal(run(dir, ["--case", "scoped", "--grant", "Bash"]).status, 0);
    assert.match(
      run(dir, ["--case", "scoped", "--grant", "Bash(make:*)"]).err,
      /case scoped declares in allowed_tools: Bash\(git:\*\);/,
    );
  });
  assert.equal(covers(["Bash(git:*)"], "Bash"), false);
});

test("a no-shell case runs alone by its tag and fails beside a case whose grant carries a shell", () => {
  withPlugin(SUITE, (dir) => {
    assert.deepEqual(run(dir, ["--tags", "audit-no-shell"]), {
      status: 0,
      out: "WebFetch",
      err: "",
    });
    const mixed = run(dir, ["--case", "*"]);
    assert.equal(mixed.status, 1);
    assert.equal(mixed.out, "");
    assert.match(
      mixed.err,
      /case no-shell carries the audit-no-shell tag, so it must run with no shell tool, but this run grants Bash to every case; dispatch it alone with tag audit-no-shell/,
    );
    assert.match(
      run(dir, ["--tags", "audit-no-shell", "--grant", "WebFetch,PowerShell"]).err,
      /grants PowerShell to every case/,
    );
    assert.match(
      run(dir, ["--tags", "audit-no-shell", "--grant", "WebFetch,Bash(git:*)"]).err,
      /grants Bash to every case; dispatch it alone with tag audit-no-shell and no shell in allow-tools/,
    );
    assert.equal(run(dir, ["--case", "codify-hand-off-a"]).status, 0);
  });
});

test("a no-shell case that declares a shell is told to fix the case, not to dispatch it alone", () => {
  const files = {
    "evals/torn/case.yaml": caseYaml("torn", "audit-no-shell", '"Bash(git:*)", WebFetch'),
  };
  withPlugin(files, (dir) => {
    for (const grant of ["", "WebFetch", "Bash"]) {
      const result = run(dir, ["--tags", "audit-no-shell", "--grant", grant]);
      assert.equal(result.status, 1);
      assert.match(
        result.err,
        /case torn carries the audit-no-shell tag but declares Bash in its own allowed_tools/,
      );
      assert.doesNotMatch(result.err, /dispatch it alone|allow-tools leaves out tools case torn/);
    }
  });
});

test("a case glob matches the whole name with *, ? and a bracket class", () => {
  assert.equal(globRegex("code-review-*").test("code-review-a"), true);
  assert.equal(globRegex("code-review-?").test("code-review-ab"), false);
  assert.equal(globRegex("case-[ab]").test("case-b"), true);
  assert.equal(globRegex("case-[!ab]").test("case-a"), false);
  assert.equal(globRegex("a.b").test("axb"), false);
});

test("an unknown option is a usage error", () => {
  withPlugin(SUITE, (dir) => {
    assert.equal(run(dir, ["--allow", "Bash"]).status, 2);
  });
});
