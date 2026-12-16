// test-scope: plugins/guardrails/core/*.mjs
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { after, before, describe, test } from "node:test";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM ??= "1";

import {
  abbrevMatch,
  evaluateDangerousGitCommand,
  isExcludePathspec,
  isTreeWidePathspec,
  MAX_COMMAND_LEN,
  parseCliArgs,
  parseTeamYamlDenyOnCrash,
  parseTeamYamlUnpinnedLease,
} from "./dangerous-git-policy.mjs";
import {
  decodeAnsiC,
  envSSplit,
  extractBashSubject,
  parseBashSegments,
  shellCOperand,
} from "./shell-parse.mjs";

const CORE_DIR = import.meta.dirname;
const CLI_PATH = path.join(CORE_DIR, "dangerous-git-policy.mjs");
const SHA1_OID = "0123456789abcdef0123456789abcdef01234567";
const SHA256_OID = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";

const cleanGitEnv = {
  ...process.env,
  GIT_CONFIG_GLOBAL: "/dev/null",
  GIT_CONFIG_NOSYSTEM: "1",
};

function gitInit(dir, extra = []) {
  mkdirSync(dir, { recursive: true });
  execFileSync("git", ["init", "-q", ...extra, dir], { env: cleanGitEnv });
}

describe("pure helpers", () => {
  test("parseBashSegments refuses a here-doc with no closing line even when shfmt parses it", () => {
    const shfmt315 = {
      "((x=1<<2))": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":10,"Line":1,"Col":11},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":10,"Line":1,"Col":11},"Cmd":{"Type":"ArithmCmd","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":10,"Line":1,"Col":11},"Left":{"Offset":0,"Line":1,"Col":1},"Right":{"Offset":8,"Line":1,"Col":9},"X":{"Type":"BinaryArithm","Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":8,"Line":1,"Col":9},"OpPos":{"Offset":3,"Line":1,"Col":4},"Op":"=","X":{"Type":"Word","Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":2,"Line":1,"Col":3},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"x"}]},"Y":{"Type":"BinaryArithm","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":8,"Line":1,"Col":9},"OpPos":{"Offset":5,"Line":1,"Col":6},"Op":"<<","X":{"Type":"Word","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":5,"Line":1,"Col":6},"Parts":[{"Type":"Lit","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":5,"Line":1,"Col":6},"ValuePos":{"Offset":4,"Line":1,"Col":5},"ValueEnd":{"Offset":5,"Line":1,"Col":6},"Value":"1"}]},"Y":{"Type":"Word","Pos":{"Offset":7,"Line":1,"Col":8},"End":{"Offset":8,"Line":1,"Col":9},"Parts":[{"Type":"Lit","Pos":{"Offset":7,"Line":1,"Col":8},"End":{"Offset":8,"Line":1,"Col":9},"ValuePos":{"Offset":7,"Line":1,"Col":8},"ValueEnd":{"Offset":8,"Line":1,"Col":9},"Value":"2"}]}}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
      "cat <<E\nx": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":9,"Line":2,"Col":2},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":9,"Line":2,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":9,"Line":2,"Col":2},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":8,"Line":2,"Col":1},"End":{"Offset":9,"Line":2,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":2,"Col":1},"End":{"Offset":9,"Line":2,"Col":2},"ValuePos":{"Offset":8,"Line":2,"Col":1},"ValueEnd":{"Offset":9,"Line":2,"Col":2},"Value":"x"}]}}]}]},
      "cat <<E\nx\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":11,"Line":3,"Col":2},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":11,"Line":3,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":11,"Line":3,"Col":2},"OpPos":{"Offset":4,"Line":1,"Col":5},"ClosePos":{"Offset":10,"Line":3,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":8,"Line":2,"Col":1},"End":{"Offset":11,"Line":3,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":2,"Col":1},"End":{"Offset":11,"Line":3,"Col":2},"ValuePos":{"Offset":8,"Line":2,"Col":1},"ValueEnd":{"Offset":11,"Line":3,"Col":2},"Value":"x\n"}]}}]}]},
    };
    const run = (_bin, _args, opts) => ({
      status: 0,
      stdout: JSON.stringify(shfmt315[opts.input]),
      stderr: "",
    });
    const unclosed = parseBashSegments("cat <<E\nx", { shfmtPath: "shfmt", run });
    assert.equal(unclosed.ok, false, "an unclosed here-doc must not parse");
    assert.match(unclosed.reason, /^BLOCKED: .*here-doc with no closing delimiter line/);
    const closed = parseBashSegments("cat <<E\nx\nE", { shfmtPath: "shfmt", run });
    assert.equal(closed.ok, true, "a closed here-doc still parses");
    assert.deepEqual(closed.segments, [["cat"]]);
    const shift = parseBashSegments("((x=1<<2))", { shfmtPath: "shfmt", run });
    assert.equal(shift.ok, true, "an arithmetic shift is no here-doc");
  });

  test("abbrevMatch respects minimum unique prefix", () => {
    assert.equal(abbrevMatch("force-with-lease", "--force-w", 7), true);
    assert.equal(abbrevMatch("force-with-lease", "--force-", 7), false);
    assert.equal(abbrevMatch("hard", "--h", 1), true);
    assert.equal(abbrevMatch("hard", "-h", 1), false);
    assert.equal(abbrevMatch("mirror", "--m", 1), true);
  });

  test("pathspec classifiers detect worktree-wide and exclude forms", () => {
    assert.equal(isTreeWidePathspec("."), true);
    assert.equal(isTreeWidePathspec(":/"), true);
    assert.equal(isTreeWidePathspec(":(top)"), true);
    assert.equal(isTreeWidePathspec(":(literal,top)"), true);
    assert.equal(isTreeWidePathspec(":(top,glob)**"), true);
    assert.equal(isTreeWidePathspec("*"), true);
    assert.equal(isTreeWidePathspec(":(literal)x"), false);
    assert.equal(isTreeWidePathspec(":(top)src/a"), false);
    assert.equal(isTreeWidePathspec(".github/workflows"), false);
    assert.equal(isTreeWidePathspec(":!README.md"), false);
    assert.equal(isExcludePathspec(":!README.md"), true);
    assert.equal(isExcludePathspec(":^README.md"), true);
    assert.equal(isExcludePathspec(":(exclude)README.md"), true);
    assert.equal(isExcludePathspec(":(top)src/a"), false);
  });

  test("ANSI-C decoder truncates at decoded NUL and handles invalid Unicode safely", () => {
    assert.equal(decodeAnsiC("a\\nb\\x41\\101"), "a\nbAA");
    assert.equal(decodeAnsiC("git\\0ignored"), "git");
    assert.equal(decodeAnsiC("git\\x00ignored"), "git");
    assert.equal(decodeAnsiC("git\\u0000ignored"), "git");
    assert.equal(decodeAnsiC("git\\U00000000ignored"), "git");
    assert.equal(decodeAnsiC("git\\c@ignored"), "git");
    assert.equal(decodeAnsiC("\\UFFFFFFFF"), "");
    assert.equal(decodeAnsiC("a\\UFFFFFFFFb"), "ab");
    assert.equal(decodeAnsiC("\\uD800"), "\ufffd");
    assert.deepEqual(envSSplit("-C '/a b' git push --force"), [
      "-C",
      "/a b",
      "git",
      "push",
      "--force",
    ]);
    assert.equal(shellCOperand(["bash", "-lc", "git reset --hard"]), "git reset --hard");
    assert.equal(
      shellCOperand(["wsl", "-d", "Ubuntu", "--", "git", "push", "--force"]),
      "git push --force",
    );
    assert.equal(extractBashSubject("Bash", "FOO=1 sudo -u root /usr/bin/git status"), "Bash:git");
    assert.equal(extractBashSubject("PowerShell", "git status"), "PowerShell");
  });

  test("team YAML parsers handle unpinned_lease and deny_on_crash", () => {
    assert.deepEqual(parseTeamYamlUnpinnedLease("unpinned_lease: block\n"), { state: "block" });
    assert.deepEqual(parseTeamYamlUnpinnedLease("unpinned_lease: allow\n"), { state: "allow" });
    assert.equal(parseTeamYamlUnpinnedLease("unpinned_lease: deny\n").state, "allow");
    assert.match(
      parseTeamYamlUnpinnedLease("unpinned_lease: deny\n").warning ?? "",
      /not allow or block/,
    );
    assert.equal(parseTeamYamlUnpinnedLease("---\nunpinned_lease: block\n").state, "error");
    assert.deepEqual(
      parseTeamYamlDenyOnCrash("deny_on_crash:\n  - block-dangerous-git\n  - block-no-verify\n"),
      { ok: true, entries: ["block-dangerous-git", "block-no-verify"] },
    );
  });

  test("parseCliArgs parses flags and rejects missing command", () => {
    assert.equal(parseCliArgs(["--command", "git status"]).command, "git status");
    assert.equal(parseCliArgs(["--help"]).help, true);
    assert.match(parseCliArgs([]).error ?? "", /missing required/);
    assert.match(parseCliArgs(["--unknown"]).error ?? "", /unknown option/);
  });
});

describe("pure dangerous-git policy evaluation (DI, zero git spawn)", () => {
  const evalPure = (command, extra = {}) =>
    evaluateDangerousGitCommand({
      command,
      cwd: "/workspace/repo",
      readObjectFormat: () => ({ width: 40, error: "" }),
      readTeamUnpinnedLease: () => ({ state: "unset" }),
      readTempScratch: () => false,
      ...extra,
    });

  test("blocks irreversible push forms and allows safe ones", () => {
    assert.equal(evalPure("git push --force origin main").ruleId, "push-force");
    assert.equal(evalPure("git push -f origin main").ruleId, "push-force");
    assert.equal(evalPure("git push -uf origin main").ruleId, "push-force");
    assert.equal(evalPure("git push origin +HEAD:main").ruleId, "push-force");
    assert.equal(evalPure("git push --mirror backup").ruleId, "push-force");
    assert.equal(evalPure("git push --m backup").ruleId, "push-force");
    assert.equal(evalPure("git push origin :feature").ruleId, "push-delete");
    assert.equal(evalPure("git push origin -- :feature").ruleId, "push-delete");
    assert.equal(evalPure("git push origin :").decision, "allow");
    assert.equal(evalPure("git push origin main:main").decision, "allow");
    assert.equal(evalPure("git push --dry-run --force origin main").decision, "allow");
    assert.equal(evalPure("git push -n -f origin main").decision, "allow");
    assert.equal(evalPure("git push --dry-run --no-dry-run --force origin main").decision, "deny");
    assert.equal(evalPure("git push -o f origin main").decision, "allow");
  });

  test("evaluates --force-with-lease variants accurately", () => {
    assert.equal(evalPure("git push --force-with-lease").ruleId, "push-lease-unsafe");
    assert.equal(
      evalPure("git push --force-with-lease=main origin main").ruleId,
      "push-lease-unsafe",
    );
    assert.equal(
      evalPure("git push --force-with-lease=main:origin/main origin main").ruleId,
      "push-lease-unsafe",
    );
    assert.equal(
      evalPure("git push --force-with-lease=main:abc123 origin main").ruleId,
      "push-lease-unsafe",
    );
    assert.equal(
      evalPure(`git push --force-with-lease=main:${SHA1_OID} origin main`).decision,
      "allow",
    );
    assert.equal(
      evalPure(`git push --force-with-lease=main:${SHA256_OID} origin main`).decision,
      "deny",
    );
    assert.equal(
      evalPure(`git push --force-with-lease=main:${SHA256_OID} origin main`, {
        readObjectFormat: () => ({ width: 64, error: "" }),
      }).decision,
      "allow",
    );
    assert.equal(
      evalPure("git push --force-with-lease --force-if-includes origin main").decision,
      "allow",
    );
    assert.equal(
      evalPure("git push --force-with-lease --force-if-includes origin main", {
        unpinnedLease: "block",
      }).ruleId,
      "push-lease-unsafe",
    );
    assert.equal(
      evalPure("git push --force-with-lease=main: origin main", {
        unpinnedLease: "block",
      }).ruleId,
      "push-lease-unsafe",
    );
    assert.equal(
      evalPure("git push --force-with-lease=main:origin/main --no-force-with-lease origin main")
        .decision,
      "allow",
    );
    assert.equal(
      evalPure(
        `git push --force-with-lease=main:${SHA1_OID} --force-with-lease=refs/heads/main:origin/main origin main`,
      ).decision,
      "allow",
    );
  });

  test("blocks reset --hard, clean -f, checkout/switch/restore discards", () => {
    assert.equal(evalPure("git reset --hard").ruleId, "reset-hard");
    assert.equal(evalPure("git reset --h HEAD").ruleId, "reset-hard");
    assert.equal(evalPure("git reset --soft HEAD~1").decision, "allow");
    assert.equal(evalPure("git reset -- --hard").decision, "allow");

    assert.equal(evalPure("git clean -fdx").ruleId, "clean-force");
    assert.equal(evalPure("git clean -fen").ruleId, "clean-force");
    assert.equal(evalPure("git clean -nef").decision, "allow");
    assert.equal(evalPure("git clean -n -fd").decision, "allow");
    assert.equal(evalPure("git clean -f -e --dry-run").ruleId, "clean-force");

    assert.equal(evalPure("git checkout .").ruleId, "checkout-dot");
    assert.equal(evalPure("git checkout :/").ruleId, "checkout-dot");
    assert.equal(evalPure("git checkout -- :!README.md").ruleId, "checkout-dot");
    assert.equal(evalPure("git checkout -- :!README.md src/a.js").decision, "allow");
    assert.equal(evalPure("git checkout -f main").ruleId, "checkout-force");
    assert.equal(evalPure("git checkout --pathspec-from-file=paths").ruleId, "checkout-dot");
    assert.equal(evalPure("git checkout .github/workflows").decision, "allow");

    assert.equal(evalPure("git switch -f main").ruleId, "checkout-force");
    assert.equal(evalPure("git switch --discard-changes main").ruleId, "checkout-force");
    assert.equal(evalPure("git switch -c feat/x").decision, "allow");

    assert.equal(evalPure("git restore .").ruleId, "restore-dot");
    assert.equal(evalPure("git restore --staged .").decision, "allow");
    assert.equal(evalPure("git restore --staged --worktree .").ruleId, "restore-dot");
    assert.equal(evalPure("git restore --pathspec-from-file paths").ruleId, "restore-dot");
  });

  test("handles wrappers, bash -c, variable splicing, and inline aliases", () => {
    assert.equal(evalPure("env -S '-v git push --force origin main'").ruleId, "push-force");
    assert.equal(evalPure("sudo -u root git reset --hard").ruleId, "reset-hard");
    assert.equal(evalPure("bash -c 'git clean -fd'").ruleId, "clean-force");
    assert.equal(evalPure("GIT=git; $GIT reset --hard origin/main").ruleId, "reset-hard");
    assert.equal(evalPure('"$(which git)" push --force').ruleId, "push-force");
    assert.equal(evalPure("git -c alias.fp='push --force' fp origin main").ruleId, "push-force");
    assert.equal(evalPure("git -c alias.nuke='!git reset --hard' nuke").ruleId, "reset-hard");
    assert.equal(evalPure("git --config-env=alias.fp=FP fp").ruleId, "config-env-alias");
    assert.equal(evalPure('echo "git push --force is banned"').decision, "allow");
  });

  test("blocks ANSI-C NUL-truncated executable names and out-of-range Unicode prefixes", () => {
    assert.equal(evalPure("$'git\\0ignored' push --force origin main").ruleId, "push-force");
    assert.equal(evalPure("$'git\\x00ignored' push --force origin main").ruleId, "push-force");
    assert.equal(evalPure("$'git\\u0000ignored' push --force origin main").ruleId, "push-force");
    assert.equal(
      evalPure("$'git\\U00000000ignored' push --force origin main").ruleId,
      "push-force",
    );
    assert.equal(evalPure("$'git\\c@ignored' push --force origin main").ruleId, "push-force");
    assert.equal(
      evalPure("printf '%s' $'\\UFFFFFFFF'; git push --force origin main").ruleId,
      "push-force",
    );
    assert.equal(
      evalPure("printf '%s' $'\\uD800'; git push --force origin main").ruleId,
      "push-force",
    );
  });

  test("honors allow-list, denies every finding, NUL and length cap", () => {
    assert.equal(
      evalPure("git push --force origin main", { allow: "push-force" }).decision,
      "allow",
    );
    const denied = evalPure("git reset --hard && git clean -fd");
    assert.equal(denied.decision, "deny");
    assert.equal(denied.ruleId, "reset-hard");
    assert.equal(denied.findings.length, 2);
    assert.match(denied.reason, /git clean with a force flag/);
    assert.equal(evalPure("git status\0").ruleId, "nul-byte");
    assert.equal(evalPure(`git status ${"a".repeat(MAX_COMMAND_LEN)}`).ruleId, "too-long");
  });

  test("classifies PowerShell commands fail-closed before Bash parsing", () => {
    const evalPs = (command, extra = {}) => evalPure(command, { tool: "PowerShell", ...extra });
    assert.equal(
      evalPs("iex 'git push --force origin main'").ruleId,
      "powershell-unparsable-dynamic-invocation",
    );
    assert.equal(
      evalPs("Invoke-Expression 'git reset --hard'").ruleId,
      "powershell-unparsable-dynamic-invocation",
    );
    assert.equal(
      evalPs("& 'git' push --force origin main").ruleId,
      "powershell-unparsable-dynamic-invocation",
    );
    assert.equal(
      evalPs("pwsh -Command 'git push --force'").ruleId,
      "powershell-unparsable-launcher",
    );
    assert.equal(evalPs("cmd /c 'git reset --hard'").ruleId, "powershell-unparsable-launcher");
    assert.equal(evalPs("git push --force origin main").ruleId, "push-force");
    assert.equal(evalPs("git.exe reset --hard").ruleId, "reset-hard");
    assert.equal(evalPs("Get-ChildItem | Select-Object Name").decision, "allow");
    assert.equal(evalPs("git status --short").decision, "allow");
    assert.equal(evalPs("$(git rev-parse --short HEAD)").decision, "allow");
    assert.equal(
      evalPs("$(git push --force origin main)").ruleId,
      "powershell-unparsable-special-construct",
    );
    assert.equal(
      evalPs("iex 'Write-Host hi'; git reset --hard", { allow: "ps-unparsable-dynamic-invocation" })
        .ruleId,
      "reset-hard",
    );
    assert.equal(
      evalPs("iex 'Write-Host hi'", { allow: "ps-unparsable-dynamic-invocation" }).decision,
      "allow",
    );
    assert.equal(evalPs("git status\rgit push --force").ruleId, "powershell-unparsable-bare-cr");
  });
});

describe("real git repositories and standalone CLI", () => {
  let workDir;
  let tempScratchRoot;
  let repoSha1;
  let repoSha256;
  let repoTeamBlock;
  let repoScratch;

  before(() => {
    const repoTop = execFileSync("git", ["-C", CORE_DIR, "rev-parse", "--show-toplevel"], {
      encoding: "utf8",
    }).trim();
    mkdirSync(path.join(repoTop, ".work"), { recursive: true });
    workDir = mkdtempSync(path.join(repoTop, ".work", "dg-core-test-"));
    tempScratchRoot = mkdtempSync(path.join(tmpdir(), "dg-core-scratch-"));

    repoSha1 = path.join(workDir, "repo-sha1");
    repoSha256 = path.join(workDir, "repo-sha256");
    repoTeamBlock = path.join(workDir, "repo-team-block");
    repoScratch = path.join(tempScratchRoot, "scratch");

    gitInit(repoSha1, ["--object-format=sha1"]);
    gitInit(repoSha256, ["--object-format=sha256"]);
    gitInit(repoScratch, ["--object-format=sha1"]);

    gitInit(repoTeamBlock, ["--object-format=sha1"]);
    mkdirSync(path.join(repoTeamBlock, "docs", "conventions"), { recursive: true });
    writeFileSync(
      path.join(repoTeamBlock, "docs", "conventions", "guardrails.yaml"),
      "unpinned_lease: block\n",
    );
    execFileSync("git", ["-C", repoTeamBlock, "add", "docs/conventions/guardrails.yaml"], {
      env: cleanGitEnv,
    });
    execFileSync(
      "git",
      [
        "-C",
        repoTeamBlock,
        "-c",
        "user.name=t",
        "-c",
        "user.email=t@example.invalid",
        "commit",
        "-q",
        "-m",
        "team",
      ],
      { env: cleanGitEnv },
    );
    execFileSync("git", ["-C", repoTeamBlock, "update-ref", "refs/remotes/origin/main", "HEAD"], {
      env: cleanGitEnv,
    });
    execFileSync(
      "git",
      ["-C", repoTeamBlock, "symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main"],
      {
        env: cleanGitEnv,
      },
    );
  });

  after(() => {
    if (workDir) rmSync(workDir, { recursive: true, force: true });
    if (tempScratchRoot) rmSync(tempScratchRoot, { recursive: true, force: true });
  });

  test("resolves SHA-1 vs SHA-256 object width across -C and wrapper chdirs", () => {
    assert.equal(
      evaluateDangerousGitCommand({
        command: `git push --force-with-lease=main:${SHA1_OID} origin main`,
        cwd: repoSha1,
      }).decision,
      "allow",
    );
    assert.equal(
      evaluateDangerousGitCommand({
        command: `git -C ${repoSha256} push --force-with-lease=main:${SHA1_OID} origin main`,
        cwd: repoSha1,
      }).decision,
      "deny",
    );
    assert.equal(
      evaluateDangerousGitCommand({
        command: `env -C ${repoSha256} git push --force-with-lease=main:${SHA256_OID} origin main`,
        cwd: repoSha1,
      }).decision,
      "allow",
    );
  });

  test("honors team docs/conventions/guardrails.yaml unpinned_lease: block", () => {
    const res = evaluateDangerousGitCommand({
      command: "git push --force-with-lease --force-if-includes origin main",
      cwd: repoTeamBlock,
    });
    assert.equal(res.decision, "deny");
    assert.match(res.reason, /docs\/conventions\/guardrails\.yaml/);
  });

  test("exempts plain reset --hard and clean -fdx inside temp scratch repos", () => {
    assert.equal(
      evaluateDangerousGitCommand({ command: "git reset --hard", cwd: repoScratch }).decision,
      "allow",
    );
    assert.equal(
      evaluateDangerousGitCommand({ command: "git clean -fdx", cwd: repoScratch }).decision,
      "allow",
    );
    assert.equal(
      evaluateDangerousGitCommand({ command: "git reset --hard", cwd: repoSha1 }).decision,
      "deny",
    );
  });

  test("standalone CLI emits structured JSON with zero Claude envelope coupling", () => {
    const denyRes = spawnSync(
      process.execPath,
      [CLI_PATH, "--command", "git push --force origin main", "--cwd", repoSha1],
      { encoding: "utf8" },
    );
    assert.equal(denyRes.status, 2);
    const denyJson = JSON.parse(denyRes.stdout);
    assert.equal(denyJson.decision, "deny");
    assert.equal(denyJson.ruleId, "push-force");
    assert.match(denyJson.reason, /BLOCKED: git push --force overwrites remote commits/);
    assert.equal(Object.hasOwn(denyJson, "hookSpecificOutput"), false);

    const allowRes = spawnSync(
      process.execPath,
      [CLI_PATH, "--command", "git status --short", "--cwd", repoSha1],
      { encoding: "utf8" },
    );
    assert.equal(allowRes.status, 0);
    const allowJson = JSON.parse(allowRes.stdout);
    assert.equal(allowJson.decision, "allow");
    assert.equal(allowJson.ruleId, "");

    const resetRes = spawnSync(
      process.execPath,
      [CLI_PATH, "--command", "git reset --hard", "--cwd", repoSha1],
      { encoding: "utf8" },
    );
    assert.equal(resetRes.status, 2);
    const resetJson = JSON.parse(resetRes.stdout);
    assert.equal(resetJson.decision, "deny");
    assert.equal(resetJson.ruleId, "reset-hard");

    const retiredFlag = spawnSync(
      process.execPath,
      [CLI_PATH, "--command", "git reset --hard", "--attended"],
      { encoding: "utf8" },
    );
    assert.equal(retiredFlag.status, 1);

    const psRes = spawnSync(
      process.execPath,
      [
        CLI_PATH,
        "--tool",
        "PowerShell",
        "--command",
        "iex 'git push --force origin main'",
        "--cwd",
        repoSha1,
      ],
      { encoding: "utf8" },
    );
    assert.equal(psRes.status, 2);
    const psJson = JSON.parse(psRes.stdout);
    assert.equal(psJson.decision, "deny");
    assert.equal(psJson.ruleId, "powershell-unparsable-dynamic-invocation");
  });

  test("decodes quoted YAML scalars with trailing comments in team config", () => {
    assert.deepEqual(
      parseTeamYamlUnpinnedLease('unpinned_lease: "block" # require pinned leases\n'),
      { state: "block" },
    );
    assert.deepEqual(parseTeamYamlUnpinnedLease("unpinned_lease: 'block' # single quoted\n"), {
      state: "block",
    });
    assert.deepEqual(
      parseTeamYamlDenyOnCrash(
        "deny_on_crash:\n  - \"block-dangerous-git\" # comment on item\n  - 'block-no-verify' # single\n",
      ),
      { ok: true, entries: ["block-dangerous-git", "block-no-verify"] },
    );
    assert.deepEqual(
      parseTeamYamlDenyOnCrash('deny_on_crash: ["block-dangerous-git"] # trailing list comment\n'),
      { ok: true, entries: ["block-dangerous-git"] },
    );
  });

  test("decodes quoted YAML mapping keys for team settings and rejects malformed/duplicate keys", () => {
    assert.deepEqual(parseTeamYamlUnpinnedLease('"unpinned_lease": block\n'), { state: "block" });
    assert.deepEqual(parseTeamYamlUnpinnedLease("'unpinned_lease': 'block'\n"), {
      state: "block",
    });
    assert.equal(
      parseTeamYamlUnpinnedLease('unpinned_lease: allow\n"unpinned_lease": block\n').state,
      "error",
    );
    assert.equal(parseTeamYamlUnpinnedLease('"unpinned_lease: block\n').state, "error");
    assert.deepEqual(parseTeamYamlDenyOnCrash('"deny_on_crash": ["block-dangerous-git"]\n'), {
      ok: true,
      entries: ["block-dangerous-git"],
    });
    assert.deepEqual(parseTeamYamlDenyOnCrash("'deny_on_crash':\n  - block-no-verify\n"), {
      ok: true,
      entries: ["block-no-verify"],
    });
    assert.deepEqual(parseTeamYamlDenyOnCrash('"deny_on_crash: [block-no-verify]\n'), {
      ok: false,
      entries: [],
    });
  });

  test("preserves UTF-8 byte offsets when rewriting array-adjacent hashes", () => {
    const safeRes = evaluateDangerousGitCommand({
      command: "printf é; a=(x)#; git status",
      cwd: repoSha1,
    });
    assert.equal(safeRes.decision, "allow");

    const denyRes = evaluateDangerousGitCommand({
      command: "printf é; a=(x)#; git push --force origin main",
      cwd: repoSha1,
    });
    assert.equal(denyRes.decision, "deny");
    assert.equal(denyRes.ruleId, "push-force");
  });

  test("blocks git push --delete / -d including abbreviations and bundles, respecting negation and dry-run", () => {
    for (const cmd of [
      "git push --delete origin feature",
      "git push -d origin feature",
      "git push --de origin feature",
      "git push --del origin feature",
      "git push -ud origin feature",
      "git push --no-delete --delete origin feature",
      "git push --dry-run --no-dry-run --delete origin feature",
    ]) {
      const res = evaluateDangerousGitCommand({ command: cmd, cwd: repoSha1 });
      assert.equal(res.decision, "deny", cmd);
      assert.equal(res.ruleId, "push-delete", cmd);
    }
    for (const cmd of [
      "git push --delete --no-delete origin feature",
      "git push -d --no-de origin feature",
      "git push --dry-run --delete origin feature",
      "git push -dn origin feature",
      "git push -o delete origin feature",
      "git push origin -- --delete",
    ]) {
      const res = evaluateDangerousGitCommand({ command: cmd, cwd: repoSha1 });
      assert.equal(res.decision, "allow", cmd);
    }
    const allowed = evaluateDangerousGitCommand({
      command: "git push --delete origin feature",
      cwd: repoSha1,
      allow: "push-delete",
    });
    assert.equal(allowed.decision, "allow");
  });

  test("materializes proven literal variables and fails closed on unresolved git expansions", () => {
    assert.equal(
      evaluateDangerousGitCommand({
        command: "opt=--force; git push $opt origin main",
        cwd: repoSha1,
      }).ruleId,
      "push-force",
    );
    assert.equal(
      evaluateDangerousGitCommand({
        command: "flag=--hard; git reset ${flag} HEAD~1",
        cwd: repoSha1,
      }).ruleId,
      "reset-hard",
    );
    assert.equal(
      evaluateDangerousGitCommand({
        command: "sub=clean; flags=-fd; git $sub $flags",
        cwd: repoSha1,
      }).ruleId,
      "clean-force",
    );
    assert.equal(
      evaluateDangerousGitCommand({
        command: "sub=status; git $sub --short",
        cwd: repoSha1,
      }).decision,
      "allow",
    );
    for (const cmd of [
      "git push $opt origin main",
      "git $sub origin main",
      "git reset $(echo --hard)",
      "git clean ${FLAGS}",
      "git checkout $target",
      "git switch $branch",
      "git restore $path",
      'git -c alias.p="$EXP" p origin main',
    ]) {
      const res = evaluateDangerousGitCommand({ command: cmd, cwd: repoSha1 });
      assert.equal(res.decision, "deny", cmd);
      assert.equal(res.ruleId, "dynamic-git-arg", cmd);
    }
    assert.equal(
      evaluateDangerousGitCommand({
        command: 'git -C "$REPO" status',
        cwd: repoSha1,
      }).decision,
      "allow",
    );
    assert.equal(
      evaluateDangerousGitCommand({
        command: 'git commit -m "$MSG"',
        cwd: repoSha1,
      }).decision,
      "allow",
    );
  });

  test("requires control-flow proof before materializing shell variables", () => {
    for (const cmd of [
      "false && flag=--dry-run; git push --force origin main $flag",
      "true || flag=--dry-run; git push --force origin main $flag",
      "if false; then flag=--dry-run; fi; git push --force origin main $flag",
      "(flag=--dry-run); git push --force origin main $flag",
      "f() { flag=--dry-run; }; git push --force origin main $flag",
      "echo hi | flag=--dry-run; git push --force origin main $flag",
      "flag=--dry-run & git push --force origin main $flag",
      "flag=--dry-run; false && flag=--other; git push --force origin main $flag",
      "f() { flag=--other; }; flag=--dry-run; f; git push --force origin main $flag",
      "flag=--dry-run; for x in 1 2; do git push --force origin main $flag; flag=--other; done",
      "flag=--dry-run; bash -c 'git push --force origin main $flag'",
      "declare -i flag=--dry-run; git push --force origin main $flag",
      "local flag=--dry-run; git push --force origin main $flag",
    ]) {
      const denied = evaluateDangerousGitCommand({ command: cmd, cwd: repoSha1 });
      assert.equal(denied.decision, "deny", cmd);
      const forceStillCaught = evaluateDangerousGitCommand({
        command: cmd,
        cwd: repoSha1,
        allow: "dynamic-git-arg",
      });
      assert.equal(forceStillCaught.decision, "deny", `allow dynamic-git-arg: ${cmd}`);
      assert.equal(forceStillCaught.ruleId, "push-force", `allow dynamic-git-arg: ${cmd}`);
    }
    const spliceDenied = evaluateDangerousGitCommand({
      command: "false && GIT=echo; $GIT git push --force origin main",
      cwd: repoSha1,
    });
    assert.equal(spliceDenied.decision, "deny");
    assert.equal(spliceDenied.ruleId, "push-force");

    const provenDryRun = evaluateDangerousGitCommand({
      command: "flag=--dry-run; git push --force origin main $flag",
      cwd: repoSha1,
    });
    assert.equal(provenDryRun.decision, "allow");
  });

  test("blocks git push --prune including abbreviations while honoring negation and dry-run", () => {
    for (const cmd of [
      "git push --prune origin 'refs/heads/*:refs/heads/*'",
      "git push --pr origin 'refs/heads/*:refs/heads/*'",
      "git push --pru origin 'refs/heads/*:refs/heads/*'",
      "git push --prun origin 'refs/heads/*:refs/heads/*'",
      "git push --no-prune --prune origin 'refs/heads/*:refs/heads/*'",
      "git push --dry-run --no-dry-run --prune origin 'refs/heads/*:refs/heads/*'",
      "git push --prune --no-pr origin 'refs/heads/*:refs/heads/*'",
    ]) {
      const res = evaluateDangerousGitCommand({ command: cmd, cwd: repoSha1 });
      assert.equal(res.decision, "deny", cmd);
      assert.equal(res.ruleId, "push-delete", cmd);
    }
    for (const cmd of [
      "git push --prune --no-prune origin 'refs/heads/*:refs/heads/*'",
      "git push --prune --no-pru origin 'refs/heads/*:refs/heads/*'",
      "git push --dry-run --prune origin 'refs/heads/*:refs/heads/*'",
      "git push -n --prune origin 'refs/heads/*:refs/heads/*'",
      "git push --progress origin main",
      "git push --porcelain origin main",
      "git push -o prune origin main",
      "git push origin -- --prune",
    ]) {
      const res = evaluateDangerousGitCommand({ command: cmd, cwd: repoSha1 });
      assert.equal(res.decision, "allow", cmd);
    }
    const allowed = evaluateDangerousGitCommand({
      command: "git push --prune origin 'refs/heads/*:refs/heads/*'",
      cwd: repoSha1,
      allow: "push-delete",
    });
    assert.equal(allowed.decision, "allow");
  });
});
