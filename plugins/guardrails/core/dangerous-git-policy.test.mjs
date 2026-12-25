// test-scope: plugins/guardrails/core/*.mjs
// test-scope: plugins/guardrails/hooks/hook-bash-parse.sh plugins/guardrails/hooks/hook-bash-parse.jq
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
import { localSourcePath } from "./dangerous-git-rules.mjs";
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

  test("parseBashSegments refuses here-docs whose end bash and shfmt place on different lines", () => {
    const shfmt3141 = {
      "cat <<E; [[ x =~ k=(<(:>w\n:)) ]]\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":45,"Line":3,"Col":13},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":8,"Line":1,"Col":9},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Semicolon":{"Offset":7,"Line":1,"Col":8},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":7,"Line":1,"Col":8},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]}}]},{"Pos":{"Offset":9,"Line":1,"Col":10},"End":{"Offset":32,"Line":2,"Col":7},"Cmd":{"Type":"TestClause","Pos":{"Offset":9,"Line":1,"Col":10},"End":{"Offset":32,"Line":2,"Col":7},"Left":{"Offset":9,"Line":1,"Col":10},"Right":{"Offset":30,"Line":2,"Col":5},"X":{"Type":"BinaryTest","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":29,"Line":2,"Col":4},"OpPos":{"Offset":14,"Line":1,"Col":15},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":13,"Line":1,"Col":14},"Parts":[{"Type":"Lit","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":13,"Line":1,"Col":14},"ValuePos":{"Offset":12,"Line":1,"Col":13},"ValueEnd":{"Offset":13,"Line":1,"Col":14},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":29,"Line":2,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":29,"Line":2,"Col":4},"ValuePos":{"Offset":17,"Line":1,"Col":18},"ValueEnd":{"Offset":29,"Line":2,"Col":4},"Value":"k=(<(:>w\n:))"}]}}},"Position":{"Offset":9,"Line":1,"Col":10}},{"Pos":{"Offset":33,"Line":3,"Col":1},"End":{"Offset":45,"Line":3,"Col":13},"Cmd":{"Type":"CallExpr","Pos":{"Offset":33,"Line":3,"Col":1},"End":{"Offset":41,"Line":3,"Col":9},"Args":[{"Pos":{"Offset":33,"Line":3,"Col":1},"End":{"Offset":37,"Line":3,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":33,"Line":3,"Col":1},"End":{"Offset":37,"Line":3,"Col":5},"ValuePos":{"Offset":33,"Line":3,"Col":1},"ValueEnd":{"Offset":37,"Line":3,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":38,"Line":3,"Col":6},"End":{"Offset":41,"Line":3,"Col":9},"Parts":[{"Type":"Lit","Pos":{"Offset":38,"Line":3,"Col":6},"End":{"Offset":41,"Line":3,"Col":9},"ValuePos":{"Offset":38,"Line":3,"Col":6},"ValueEnd":{"Offset":41,"Line":3,"Col":9},"Value":"HIT"}]}]},"Position":{"Offset":33,"Line":3,"Col":1},"Redirs":[{"Pos":{"Offset":42,"Line":3,"Col":10},"End":{"Offset":45,"Line":3,"Col":13},"OpPos":{"Offset":42,"Line":3,"Col":10},"Op":">&","Word":{"Pos":{"Offset":44,"Line":3,"Col":12},"End":{"Offset":45,"Line":3,"Col":13},"Parts":[{"Type":"Lit","Pos":{"Offset":44,"Line":3,"Col":12},"End":{"Offset":45,"Line":3,"Col":13},"ValuePos":{"Offset":44,"Line":3,"Col":12},"ValueEnd":{"Offset":45,"Line":3,"Col":13},"Value":"2"}]}}]}]},
      "cat <<E\nE\necho x": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":16,"Line":3,"Col":7},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":7,"Line":1,"Col":8},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":7,"Line":1,"Col":8},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]}}]},{"Pos":{"Offset":10,"Line":3,"Col":1},"End":{"Offset":16,"Line":3,"Col":7},"Cmd":{"Type":"CallExpr","Pos":{"Offset":10,"Line":3,"Col":1},"End":{"Offset":16,"Line":3,"Col":7},"Args":[{"Pos":{"Offset":10,"Line":3,"Col":1},"End":{"Offset":14,"Line":3,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":10,"Line":3,"Col":1},"End":{"Offset":14,"Line":3,"Col":5},"ValuePos":{"Offset":10,"Line":3,"Col":1},"ValueEnd":{"Offset":14,"Line":3,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":15,"Line":3,"Col":6},"End":{"Offset":16,"Line":3,"Col":7},"Parts":[{"Type":"Lit","Pos":{"Offset":15,"Line":3,"Col":6},"End":{"Offset":16,"Line":3,"Col":7},"ValuePos":{"Offset":15,"Line":3,"Col":6},"ValueEnd":{"Offset":16,"Line":3,"Col":7},"Value":"x"}]}]},"Position":{"Offset":10,"Line":3,"Col":1}}]},
      "[[ x =~ k=($(: <<E)) ]]\necho HIT\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":23,"Line":1,"Col":24},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":23,"Line":1,"Col":24},"Cmd":{"Type":"TestClause","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":23,"Line":1,"Col":24},"Left":{"Offset":0,"Line":1,"Col":1},"Right":{"Offset":21,"Line":1,"Col":22},"X":{"Type":"BinaryTest","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":20,"Line":1,"Col":21},"OpPos":{"Offset":5,"Line":1,"Col":6},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"ValuePos":{"Offset":3,"Line":1,"Col":4},"ValueEnd":{"Offset":4,"Line":1,"Col":5},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":20,"Line":1,"Col":21},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":11,"Line":1,"Col":12},"ValuePos":{"Offset":8,"Line":1,"Col":9},"ValueEnd":{"Offset":11,"Line":1,"Col":12},"Value":"k=("},{"Type":"CmdSubst","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":19,"Line":1,"Col":20},"Left":{"Offset":11,"Line":1,"Col":12},"Right":{"Offset":18,"Line":1,"Col":19},"Stmts":[{"Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":34,"Line":3,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":14,"Line":1,"Col":15},"Args":[{"Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":14,"Line":1,"Col":15},"Parts":[{"Type":"Lit","Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":14,"Line":1,"Col":15},"ValuePos":{"Offset":13,"Line":1,"Col":14},"ValueEnd":{"Offset":14,"Line":1,"Col":15},"Value":":"}]}]},"Position":{"Offset":13,"Line":1,"Col":14},"Redirs":[{"Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":34,"Line":3,"Col":2},"OpPos":{"Offset":15,"Line":1,"Col":16},"Op":"<<","Word":{"Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":18,"Line":1,"Col":19},"Parts":[{"Type":"Lit","Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":18,"Line":1,"Col":19},"ValuePos":{"Offset":17,"Line":1,"Col":18},"ValueEnd":{"Offset":18,"Line":1,"Col":19},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":24,"Line":2,"Col":1},"End":{"Offset":34,"Line":3,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":24,"Line":2,"Col":1},"End":{"Offset":34,"Line":3,"Col":2},"ValuePos":{"Offset":24,"Line":2,"Col":1},"ValueEnd":{"Offset":34,"Line":3,"Col":2},"Value":"echo HIT\n"}]}}]}]},{"Type":"Lit","Pos":{"Offset":19,"Line":1,"Col":20},"End":{"Offset":20,"Line":1,"Col":21},"ValuePos":{"Offset":19,"Line":1,"Col":20},"ValueEnd":{"Offset":20,"Line":1,"Col":21},"Value":")"}]}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
      "cat <(: <<E)\necho HIT\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":12,"Line":1,"Col":13},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":12,"Line":1,"Col":13},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":12,"Line":1,"Col":13},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]},{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":12,"Line":1,"Col":13},"Parts":[{"Type":"ProcSubst","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":12,"Line":1,"Col":13},"OpPos":{"Offset":4,"Line":1,"Col":5},"Rparen":{"Offset":11,"Line":1,"Col":12},"Op":"<(","Stmts":[{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":23,"Line":3,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Args":[{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":":"}]}]},"Position":{"Offset":6,"Line":1,"Col":7},"Redirs":[{"Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":23,"Line":3,"Col":2},"OpPos":{"Offset":8,"Line":1,"Col":9},"Op":"<<","Word":{"Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":11,"Line":1,"Col":12},"Parts":[{"Type":"Lit","Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":11,"Line":1,"Col":12},"ValuePos":{"Offset":10,"Line":1,"Col":11},"ValueEnd":{"Offset":11,"Line":1,"Col":12},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":13,"Line":2,"Col":1},"End":{"Offset":23,"Line":3,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":13,"Line":2,"Col":1},"End":{"Offset":23,"Line":3,"Col":2},"ValuePos":{"Offset":13,"Line":2,"Col":1},"ValueEnd":{"Offset":23,"Line":3,"Col":2},"Value":"echo HIT\n"}]}}]}]}]}]},"Position":{"Offset":0,"Line":1,"Col":1}}]},
      ": <<\"E\\$\"\nE$\necho HIT\nE\\$": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":25,"Line":4,"Col":4},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":25,"Line":4,"Col":4},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":1,"Line":1,"Col":2},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":1,"Line":1,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":1,"Line":1,"Col":2},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":1,"Line":1,"Col":2},"Value":":"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":25,"Line":4,"Col":4},"OpPos":{"Offset":2,"Line":1,"Col":3},"Op":"<<","Word":{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":9,"Line":1,"Col":10},"Parts":[{"Type":"DblQuoted","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":9,"Line":1,"Col":10},"Left":{"Offset":4,"Line":1,"Col":5},"Right":{"Offset":8,"Line":1,"Col":9},"Parts":[{"Type":"Lit","Pos":{"Offset":5,"Line":1,"Col":6},"End":{"Offset":8,"Line":1,"Col":9},"ValuePos":{"Offset":5,"Line":1,"Col":6},"ValueEnd":{"Offset":8,"Line":1,"Col":9},"Value":"E\\$"}]}]},"Hdoc":{"Pos":{"Offset":10,"Line":2,"Col":1},"End":{"Offset":25,"Line":4,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":10,"Line":2,"Col":1},"End":{"Offset":25,"Line":4,"Col":4},"ValuePos":{"Offset":10,"Line":2,"Col":1},"ValueEnd":{"Offset":25,"Line":4,"Col":4},"Value":"E$\necho HIT\n"}]}}]}]},
      "x=$(cat <<E\nhi\nE\n); echo $(echo $((3<<1)))": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":42,"Line":4,"Col":26},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":19,"Line":4,"Col":3},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":18,"Line":4,"Col":2},"Assigns":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":18,"Line":4,"Col":2},"Name":{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":1,"Line":1,"Col":2},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":1,"Line":1,"Col":2},"Value":"x"},"Value":{"Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":18,"Line":4,"Col":2},"Parts":[{"Type":"CmdSubst","Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":18,"Line":4,"Col":2},"Left":{"Offset":2,"Line":1,"Col":3},"Right":{"Offset":17,"Line":4,"Col":1},"Stmts":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":16,"Line":3,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":7,"Line":1,"Col":8},"Args":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":4,"Line":1,"Col":5},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"cat"}]}]},"Position":{"Offset":4,"Line":1,"Col":5},"Redirs":[{"Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":16,"Line":3,"Col":2},"OpPos":{"Offset":8,"Line":1,"Col":9},"Op":"<<","Word":{"Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":11,"Line":1,"Col":12},"Parts":[{"Type":"Lit","Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":11,"Line":1,"Col":12},"ValuePos":{"Offset":10,"Line":1,"Col":11},"ValueEnd":{"Offset":11,"Line":1,"Col":12},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":12,"Line":2,"Col":1},"End":{"Offset":16,"Line":3,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":12,"Line":2,"Col":1},"End":{"Offset":16,"Line":3,"Col":2},"ValuePos":{"Offset":12,"Line":2,"Col":1},"ValueEnd":{"Offset":16,"Line":3,"Col":2},"Value":"hi\n"}]}}]}]}]}}]},"Position":{"Offset":0,"Line":1,"Col":1},"Semicolon":{"Offset":18,"Line":4,"Col":2}},{"Pos":{"Offset":20,"Line":4,"Col":4},"End":{"Offset":42,"Line":4,"Col":26},"Cmd":{"Type":"CallExpr","Pos":{"Offset":20,"Line":4,"Col":4},"End":{"Offset":42,"Line":4,"Col":26},"Args":[{"Pos":{"Offset":20,"Line":4,"Col":4},"End":{"Offset":24,"Line":4,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":20,"Line":4,"Col":4},"End":{"Offset":24,"Line":4,"Col":8},"ValuePos":{"Offset":20,"Line":4,"Col":4},"ValueEnd":{"Offset":24,"Line":4,"Col":8},"Value":"echo"}]},{"Pos":{"Offset":25,"Line":4,"Col":9},"End":{"Offset":42,"Line":4,"Col":26},"Parts":[{"Type":"CmdSubst","Pos":{"Offset":25,"Line":4,"Col":9},"End":{"Offset":42,"Line":4,"Col":26},"Left":{"Offset":25,"Line":4,"Col":9},"Right":{"Offset":41,"Line":4,"Col":25},"Stmts":[{"Pos":{"Offset":27,"Line":4,"Col":11},"End":{"Offset":41,"Line":4,"Col":25},"Cmd":{"Type":"CallExpr","Pos":{"Offset":27,"Line":4,"Col":11},"End":{"Offset":41,"Line":4,"Col":25},"Args":[{"Pos":{"Offset":27,"Line":4,"Col":11},"End":{"Offset":31,"Line":4,"Col":15},"Parts":[{"Type":"Lit","Pos":{"Offset":27,"Line":4,"Col":11},"End":{"Offset":31,"Line":4,"Col":15},"ValuePos":{"Offset":27,"Line":4,"Col":11},"ValueEnd":{"Offset":31,"Line":4,"Col":15},"Value":"echo"}]},{"Pos":{"Offset":32,"Line":4,"Col":16},"End":{"Offset":41,"Line":4,"Col":25},"Parts":[{"Type":"ArithmExp","Pos":{"Offset":32,"Line":4,"Col":16},"End":{"Offset":41,"Line":4,"Col":25},"Left":{"Offset":32,"Line":4,"Col":16},"Right":{"Offset":39,"Line":4,"Col":23},"X":{"Type":"BinaryArithm","Pos":{"Offset":35,"Line":4,"Col":19},"End":{"Offset":39,"Line":4,"Col":23},"OpPos":{"Offset":36,"Line":4,"Col":20},"Op":"<<","X":{"Type":"Word","Pos":{"Offset":35,"Line":4,"Col":19},"End":{"Offset":36,"Line":4,"Col":20},"Parts":[{"Type":"Lit","Pos":{"Offset":35,"Line":4,"Col":19},"End":{"Offset":36,"Line":4,"Col":20},"ValuePos":{"Offset":35,"Line":4,"Col":19},"ValueEnd":{"Offset":36,"Line":4,"Col":20},"Value":"3"}]},"Y":{"Type":"Word","Pos":{"Offset":38,"Line":4,"Col":22},"End":{"Offset":39,"Line":4,"Col":23},"Parts":[{"Type":"Lit","Pos":{"Offset":38,"Line":4,"Col":22},"End":{"Offset":39,"Line":4,"Col":23},"ValuePos":{"Offset":38,"Line":4,"Col":22},"ValueEnd":{"Offset":39,"Line":4,"Col":23},"Value":"1"}]}}}]}]},"Position":{"Offset":27,"Line":4,"Col":11}}]}]}]},"Position":{"Offset":20,"Line":4,"Col":4}}]},
    };
    const run = (_bin, _args, opts) => ({
      status: 0,
      stdout: JSON.stringify(shfmt3141[opts.input]),
      stderr: "",
    });
    const parse = (cmd) => parseBashSegments(cmd, { shfmtPath: "shfmt", run });
    for (const cmd of ["[[ x =~ k=($(: <<E)) ]]\necho HIT\nE", "cat <(: <<E)\necho HIT\nE"]) {
      const r = parse(cmd);
      assert.equal(r.ok, false, `a here-doc whose text starts after its substitution ends must not parse: ${cmd}`);
      assert.match(r.reason, /^BLOCKED: .*here-doc whose text starts after the substitution that opens it ends/);
    }
    const dq = parse(': <<"E\\$"\nE$\necho HIT\nE\\$');
    assert.equal(dq.ok, false, "a double-quoted delimiter with a backslash must not parse");
    assert.match(dq.reason, /^BLOCKED: .*delimiter with a backslash inside double quotes/);
    const late = parse("cat <<E; [[ x =~ k=(<(:>w\n:)) ]]\necho HIT >&2\nE");
    assert.equal(late.ok, false, "a here-doc shfmt reads as empty but closes later must not parse");
    assert.match(late.reason, /^BLOCKED: .*here-doc whose text bash and shfmt may start on different lines/);
    const empty = parse("cat <<E\nE\necho x");
    assert.equal(empty.ok, true, "an empty here-doc closed on its first line still parses");
    assert.deepEqual(empty.segments, [["cat"], ["echo", "x"]]);
    const inside = parse("x=$(cat <<E\nhi\nE\n); echo $(echo $((3<<1)))");
    assert.equal(inside.ok, true, "a here-doc whose text sits inside its substitution still parses");
    assert.deepEqual(inside.segments.slice(-1), [["echo", "$((3<<1))"]]);
  });

  test("parseBashSegments refuses a here-doc whose operator line runs past a newline bash and shfmt read differently", () => {
    const refused = [
      "[[ x =~ ($(: <<E \\\n)) ]]\necho HIT >&2\nE",
      'x=$(: <<E "a\nb")\necho HIT >&2\nE',
      "[[ x =~ k=($(: <<E $(\n))) ]]\necho HIT >&2\nE",
      "cat <<true; [[ x =~ (a\nb) ]]\ntrue\necho HIT >&2\ntrue",
      "cat <<E; [[ x =~ (\n) ]]\nE\necho HIT >&2\nE",
    ];
    const ordinary = "echo $((1<<2)); cat <<C <<D\nC\nd\nD\ncat <<A <<B\na\nA\nb\nB\necho OK";
    const recorded = {
      "3.14.1": {
      "[[ x =~ ($(: <<E \\\n)) ]]\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":24,"Line":2,"Col":6},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":24,"Line":2,"Col":6},"Cmd":{"Type":"TestClause","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":24,"Line":2,"Col":6},"Left":{"Offset":0,"Line":1,"Col":1},"Right":{"Offset":22,"Line":2,"Col":4},"X":{"Type":"BinaryTest","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":21,"Line":2,"Col":3},"OpPos":{"Offset":5,"Line":1,"Col":6},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"ValuePos":{"Offset":3,"Line":1,"Col":4},"ValueEnd":{"Offset":4,"Line":1,"Col":5},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":21,"Line":2,"Col":3},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"ValuePos":{"Offset":8,"Line":1,"Col":9},"ValueEnd":{"Offset":9,"Line":1,"Col":10},"Value":"("},{"Type":"CmdSubst","Pos":{"Offset":9,"Line":1,"Col":10},"End":{"Offset":20,"Line":2,"Col":2},"Left":{"Offset":9,"Line":1,"Col":10},"Right":{"Offset":19,"Line":2,"Col":1},"Stmts":[{"Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":39,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"Args":[{"Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"ValuePos":{"Offset":11,"Line":1,"Col":12},"ValueEnd":{"Offset":12,"Line":1,"Col":13},"Value":":"}]}]},"Position":{"Offset":11,"Line":1,"Col":12},"Redirs":[{"Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":39,"Line":4,"Col":2},"OpPos":{"Offset":13,"Line":1,"Col":14},"Op":"<<","Word":{"Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":16,"Line":1,"Col":17},"Parts":[{"Type":"Lit","Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":16,"Line":1,"Col":17},"ValuePos":{"Offset":15,"Line":1,"Col":16},"ValueEnd":{"Offset":16,"Line":1,"Col":17},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":25,"Line":3,"Col":1},"End":{"Offset":39,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":25,"Line":3,"Col":1},"End":{"Offset":39,"Line":4,"Col":2},"ValuePos":{"Offset":25,"Line":3,"Col":1},"ValueEnd":{"Offset":39,"Line":4,"Col":2},"Value":"echo HIT >&2\n"}]}}]}]},{"Type":"Lit","Pos":{"Offset":20,"Line":2,"Col":2},"End":{"Offset":21,"Line":2,"Col":3},"ValuePos":{"Offset":20,"Line":2,"Col":2},"ValueEnd":{"Offset":21,"Line":2,"Col":3},"Value":")"}]}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
      "x=$(: <<E \"a\nb\")\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":16,"Line":2,"Col":4},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":16,"Line":2,"Col":4},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":16,"Line":2,"Col":4},"Assigns":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":16,"Line":2,"Col":4},"Name":{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":1,"Line":1,"Col":2},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":1,"Line":1,"Col":2},"Value":"x"},"Value":{"Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":16,"Line":2,"Col":4},"Parts":[{"Type":"CmdSubst","Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":16,"Line":2,"Col":4},"Left":{"Offset":2,"Line":1,"Col":3},"Right":{"Offset":15,"Line":2,"Col":3},"Stmts":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":31,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":15,"Line":2,"Col":3},"Args":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":5,"Line":1,"Col":6},"Parts":[{"Type":"Lit","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":5,"Line":1,"Col":6},"ValuePos":{"Offset":4,"Line":1,"Col":5},"ValueEnd":{"Offset":5,"Line":1,"Col":6},"Value":":"}]},{"Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":15,"Line":2,"Col":3},"Parts":[{"Type":"DblQuoted","Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":15,"Line":2,"Col":3},"Left":{"Offset":10,"Line":1,"Col":11},"Right":{"Offset":14,"Line":2,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":14,"Line":2,"Col":2},"ValuePos":{"Offset":11,"Line":1,"Col":12},"ValueEnd":{"Offset":14,"Line":2,"Col":2},"Value":"a\nb"}]}]}]},"Position":{"Offset":4,"Line":1,"Col":5},"Redirs":[{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":31,"Line":4,"Col":2},"OpPos":{"Offset":6,"Line":1,"Col":7},"Op":"<<","Word":{"Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"ValuePos":{"Offset":8,"Line":1,"Col":9},"ValueEnd":{"Offset":9,"Line":1,"Col":10},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":17,"Line":3,"Col":1},"End":{"Offset":31,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":17,"Line":3,"Col":1},"End":{"Offset":31,"Line":4,"Col":2},"ValuePos":{"Offset":17,"Line":3,"Col":1},"ValueEnd":{"Offset":31,"Line":4,"Col":2},"Value":"echo HIT >&2\n"}]}}]}]}]}}]},"Position":{"Offset":0,"Line":1,"Col":1}}]},
      "[[ x =~ k=($(: <<E $(\n))) ]]\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":28,"Line":2,"Col":7},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":28,"Line":2,"Col":7},"Cmd":{"Type":"TestClause","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":28,"Line":2,"Col":7},"Left":{"Offset":0,"Line":1,"Col":1},"Right":{"Offset":26,"Line":2,"Col":5},"X":{"Type":"BinaryTest","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":25,"Line":2,"Col":4},"OpPos":{"Offset":5,"Line":1,"Col":6},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"ValuePos":{"Offset":3,"Line":1,"Col":4},"ValueEnd":{"Offset":4,"Line":1,"Col":5},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":25,"Line":2,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":11,"Line":1,"Col":12},"ValuePos":{"Offset":8,"Line":1,"Col":9},"ValueEnd":{"Offset":11,"Line":1,"Col":12},"Value":"k=("},{"Type":"CmdSubst","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":24,"Line":2,"Col":3},"Left":{"Offset":11,"Line":1,"Col":12},"Right":{"Offset":23,"Line":2,"Col":2},"Stmts":[{"Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":43,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":23,"Line":2,"Col":2},"Args":[{"Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":14,"Line":1,"Col":15},"Parts":[{"Type":"Lit","Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":14,"Line":1,"Col":15},"ValuePos":{"Offset":13,"Line":1,"Col":14},"ValueEnd":{"Offset":14,"Line":1,"Col":15},"Value":":"}]},{"Pos":{"Offset":19,"Line":1,"Col":20},"End":{"Offset":23,"Line":2,"Col":2},"Parts":[{"Type":"CmdSubst","Pos":{"Offset":19,"Line":1,"Col":20},"End":{"Offset":23,"Line":2,"Col":2},"Left":{"Offset":19,"Line":1,"Col":20},"Right":{"Offset":22,"Line":2,"Col":1}}]}]},"Position":{"Offset":13,"Line":1,"Col":14},"Redirs":[{"Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":43,"Line":4,"Col":2},"OpPos":{"Offset":15,"Line":1,"Col":16},"Op":"<<","Word":{"Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":18,"Line":1,"Col":19},"Parts":[{"Type":"Lit","Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":18,"Line":1,"Col":19},"ValuePos":{"Offset":17,"Line":1,"Col":18},"ValueEnd":{"Offset":18,"Line":1,"Col":19},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"ValuePos":{"Offset":29,"Line":3,"Col":1},"ValueEnd":{"Offset":43,"Line":4,"Col":2},"Value":"echo HIT >&2\n"}]}}]}]},{"Type":"Lit","Pos":{"Offset":24,"Line":2,"Col":3},"End":{"Offset":25,"Line":2,"Col":4},"ValuePos":{"Offset":24,"Line":2,"Col":3},"ValueEnd":{"Offset":25,"Line":2,"Col":4},"Value":")"}]}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
      "cat <<true; [[ x =~ (a\nb) ]]\ntrue\necho HIT >&2\ntrue": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":11,"Line":1,"Col":12},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Semicolon":{"Offset":10,"Line":1,"Col":11},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":51,"Line":5,"Col":5},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":10,"Line":1,"Col":11},"Value":"true"}]},"Hdoc":{"Pos":{"Offset":34,"Line":4,"Col":1},"End":{"Offset":51,"Line":5,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":34,"Line":4,"Col":1},"End":{"Offset":51,"Line":5,"Col":5},"ValuePos":{"Offset":34,"Line":4,"Col":1},"ValueEnd":{"Offset":51,"Line":5,"Col":5},"Value":"echo HIT >&2\n"}]}}]},{"Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":28,"Line":2,"Col":6},"Cmd":{"Type":"TestClause","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":28,"Line":2,"Col":6},"Left":{"Offset":12,"Line":1,"Col":13},"Right":{"Offset":26,"Line":2,"Col":4},"X":{"Type":"BinaryTest","Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":25,"Line":2,"Col":3},"OpPos":{"Offset":17,"Line":1,"Col":18},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":16,"Line":1,"Col":17},"Parts":[{"Type":"Lit","Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":16,"Line":1,"Col":17},"ValuePos":{"Offset":15,"Line":1,"Col":16},"ValueEnd":{"Offset":16,"Line":1,"Col":17},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":25,"Line":2,"Col":3},"Parts":[{"Type":"Lit","Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":25,"Line":2,"Col":3},"ValuePos":{"Offset":20,"Line":1,"Col":21},"ValueEnd":{"Offset":25,"Line":2,"Col":3},"Value":"(a\nb)"}]}}},"Position":{"Offset":12,"Line":1,"Col":13}},{"Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"Cmd":{"Type":"CallExpr","Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"Args":[{"Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"ValuePos":{"Offset":29,"Line":3,"Col":1},"ValueEnd":{"Offset":33,"Line":3,"Col":5},"Value":"true"}]}]},"Position":{"Offset":29,"Line":3,"Col":1}}]},
      "cat <<E; [[ x =~ (\n) ]]\nE\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":8,"Line":1,"Col":9},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Semicolon":{"Offset":7,"Line":1,"Col":8},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":40,"Line":5,"Col":2},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":26,"Line":4,"Col":1},"End":{"Offset":40,"Line":5,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":26,"Line":4,"Col":1},"End":{"Offset":40,"Line":5,"Col":2},"ValuePos":{"Offset":26,"Line":4,"Col":1},"ValueEnd":{"Offset":40,"Line":5,"Col":2},"Value":"echo HIT >&2\n"}]}}]},{"Pos":{"Offset":9,"Line":1,"Col":10},"End":{"Offset":23,"Line":2,"Col":5},"Cmd":{"Type":"TestClause","Pos":{"Offset":9,"Line":1,"Col":10},"End":{"Offset":23,"Line":2,"Col":5},"Left":{"Offset":9,"Line":1,"Col":10},"Right":{"Offset":21,"Line":2,"Col":3},"X":{"Type":"BinaryTest","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":20,"Line":2,"Col":2},"OpPos":{"Offset":14,"Line":1,"Col":15},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":13,"Line":1,"Col":14},"Parts":[{"Type":"Lit","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":13,"Line":1,"Col":14},"ValuePos":{"Offset":12,"Line":1,"Col":13},"ValueEnd":{"Offset":13,"Line":1,"Col":14},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":20,"Line":2,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":20,"Line":2,"Col":2},"ValuePos":{"Offset":17,"Line":1,"Col":18},"ValueEnd":{"Offset":20,"Line":2,"Col":2},"Value":"(\n)"}]}}},"Position":{"Offset":9,"Line":1,"Col":10}},{"Pos":{"Offset":24,"Line":3,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":24,"Line":3,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"Args":[{"Pos":{"Offset":24,"Line":3,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":24,"Line":3,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"ValuePos":{"Offset":24,"Line":3,"Col":1},"ValueEnd":{"Offset":25,"Line":3,"Col":2},"Value":"E"}]}]},"Position":{"Offset":24,"Line":3,"Col":1}}]},
      "echo $((1<<2)); cat <<C <<D\nC\nd\nD\ncat <<A <<B\na\nA\nb\nB\necho OK": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":61,"Line":10,"Col":8},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":15,"Line":1,"Col":16},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":14,"Line":1,"Col":15},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":4,"Line":1,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":4,"Line":1,"Col":5},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":4,"Line":1,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":5,"Line":1,"Col":6},"End":{"Offset":14,"Line":1,"Col":15},"Parts":[{"Type":"ArithmExp","Pos":{"Offset":5,"Line":1,"Col":6},"End":{"Offset":14,"Line":1,"Col":15},"Left":{"Offset":5,"Line":1,"Col":6},"Right":{"Offset":12,"Line":1,"Col":13},"X":{"Type":"BinaryArithm","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":12,"Line":1,"Col":13},"OpPos":{"Offset":9,"Line":1,"Col":10},"Op":"<<","X":{"Type":"Word","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"ValuePos":{"Offset":8,"Line":1,"Col":9},"ValueEnd":{"Offset":9,"Line":1,"Col":10},"Value":"1"}]},"Y":{"Type":"Word","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"ValuePos":{"Offset":11,"Line":1,"Col":12},"ValueEnd":{"Offset":12,"Line":1,"Col":13},"Value":"2"}]}}}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Semicolon":{"Offset":14,"Line":1,"Col":15}},{"Pos":{"Offset":16,"Line":1,"Col":17},"End":{"Offset":33,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":16,"Line":1,"Col":17},"End":{"Offset":19,"Line":1,"Col":20},"Args":[{"Pos":{"Offset":16,"Line":1,"Col":17},"End":{"Offset":19,"Line":1,"Col":20},"Parts":[{"Type":"Lit","Pos":{"Offset":16,"Line":1,"Col":17},"End":{"Offset":19,"Line":1,"Col":20},"ValuePos":{"Offset":16,"Line":1,"Col":17},"ValueEnd":{"Offset":19,"Line":1,"Col":20},"Value":"cat"}]}]},"Position":{"Offset":16,"Line":1,"Col":17},"Redirs":[{"Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":23,"Line":1,"Col":24},"OpPos":{"Offset":20,"Line":1,"Col":21},"Op":"<<","Word":{"Pos":{"Offset":22,"Line":1,"Col":23},"End":{"Offset":23,"Line":1,"Col":24},"Parts":[{"Type":"Lit","Pos":{"Offset":22,"Line":1,"Col":23},"End":{"Offset":23,"Line":1,"Col":24},"ValuePos":{"Offset":22,"Line":1,"Col":23},"ValueEnd":{"Offset":23,"Line":1,"Col":24},"Value":"C"}]}},{"Pos":{"Offset":24,"Line":1,"Col":25},"End":{"Offset":33,"Line":4,"Col":2},"OpPos":{"Offset":24,"Line":1,"Col":25},"Op":"<<","Word":{"Pos":{"Offset":26,"Line":1,"Col":27},"End":{"Offset":27,"Line":1,"Col":28},"Parts":[{"Type":"Lit","Pos":{"Offset":26,"Line":1,"Col":27},"End":{"Offset":27,"Line":1,"Col":28},"ValuePos":{"Offset":26,"Line":1,"Col":27},"ValueEnd":{"Offset":27,"Line":1,"Col":28},"Value":"D"}]},"Hdoc":{"Pos":{"Offset":30,"Line":3,"Col":1},"End":{"Offset":33,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":30,"Line":3,"Col":1},"End":{"Offset":33,"Line":4,"Col":2},"ValuePos":{"Offset":30,"Line":3,"Col":1},"ValueEnd":{"Offset":33,"Line":4,"Col":2},"Value":"d\n"}]}}]},{"Pos":{"Offset":34,"Line":5,"Col":1},"End":{"Offset":53,"Line":9,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":34,"Line":5,"Col":1},"End":{"Offset":37,"Line":5,"Col":4},"Args":[{"Pos":{"Offset":34,"Line":5,"Col":1},"End":{"Offset":37,"Line":5,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":34,"Line":5,"Col":1},"End":{"Offset":37,"Line":5,"Col":4},"ValuePos":{"Offset":34,"Line":5,"Col":1},"ValueEnd":{"Offset":37,"Line":5,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":34,"Line":5,"Col":1},"Redirs":[{"Pos":{"Offset":38,"Line":5,"Col":5},"End":{"Offset":49,"Line":7,"Col":2},"OpPos":{"Offset":38,"Line":5,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":40,"Line":5,"Col":7},"End":{"Offset":41,"Line":5,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":40,"Line":5,"Col":7},"End":{"Offset":41,"Line":5,"Col":8},"ValuePos":{"Offset":40,"Line":5,"Col":7},"ValueEnd":{"Offset":41,"Line":5,"Col":8},"Value":"A"}]},"Hdoc":{"Pos":{"Offset":46,"Line":6,"Col":1},"End":{"Offset":49,"Line":7,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":46,"Line":6,"Col":1},"End":{"Offset":49,"Line":7,"Col":2},"ValuePos":{"Offset":46,"Line":6,"Col":1},"ValueEnd":{"Offset":49,"Line":7,"Col":2},"Value":"a\n"}]}},{"Pos":{"Offset":42,"Line":5,"Col":9},"End":{"Offset":53,"Line":9,"Col":2},"OpPos":{"Offset":42,"Line":5,"Col":9},"Op":"<<","Word":{"Pos":{"Offset":44,"Line":5,"Col":11},"End":{"Offset":45,"Line":5,"Col":12},"Parts":[{"Type":"Lit","Pos":{"Offset":44,"Line":5,"Col":11},"End":{"Offset":45,"Line":5,"Col":12},"ValuePos":{"Offset":44,"Line":5,"Col":11},"ValueEnd":{"Offset":45,"Line":5,"Col":12},"Value":"B"}]},"Hdoc":{"Pos":{"Offset":50,"Line":8,"Col":1},"End":{"Offset":53,"Line":9,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":50,"Line":8,"Col":1},"End":{"Offset":53,"Line":9,"Col":2},"ValuePos":{"Offset":50,"Line":8,"Col":1},"ValueEnd":{"Offset":53,"Line":9,"Col":2},"Value":"b\n"}]}}]},{"Pos":{"Offset":54,"Line":10,"Col":1},"End":{"Offset":61,"Line":10,"Col":8},"Cmd":{"Type":"CallExpr","Pos":{"Offset":54,"Line":10,"Col":1},"End":{"Offset":61,"Line":10,"Col":8},"Args":[{"Pos":{"Offset":54,"Line":10,"Col":1},"End":{"Offset":58,"Line":10,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":54,"Line":10,"Col":1},"End":{"Offset":58,"Line":10,"Col":5},"ValuePos":{"Offset":54,"Line":10,"Col":1},"ValueEnd":{"Offset":58,"Line":10,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":59,"Line":10,"Col":6},"End":{"Offset":61,"Line":10,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":59,"Line":10,"Col":6},"End":{"Offset":61,"Line":10,"Col":8},"ValuePos":{"Offset":59,"Line":10,"Col":6},"ValueEnd":{"Offset":61,"Line":10,"Col":8},"Value":"OK"}]}]},"Position":{"Offset":54,"Line":10,"Col":1}}]},
      },
      "3.15.0": {
      "[[ x =~ ($(: <<E \\\n)) ]]\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":24,"Line":2,"Col":6},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":24,"Line":2,"Col":6},"Cmd":{"Type":"TestClause","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":24,"Line":2,"Col":6},"Left":{"Offset":0,"Line":1,"Col":1},"Right":{"Offset":22,"Line":2,"Col":4},"X":{"Type":"BinaryTest","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":21,"Line":2,"Col":3},"OpPos":{"Offset":5,"Line":1,"Col":6},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"ValuePos":{"Offset":3,"Line":1,"Col":4},"ValueEnd":{"Offset":4,"Line":1,"Col":5},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":21,"Line":2,"Col":3},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"ValuePos":{"Offset":8,"Line":1,"Col":9},"ValueEnd":{"Offset":9,"Line":1,"Col":10},"Value":"("},{"Type":"CmdSubst","Pos":{"Offset":9,"Line":1,"Col":10},"End":{"Offset":20,"Line":2,"Col":2},"Left":{"Offset":9,"Line":1,"Col":10},"Right":{"Offset":19,"Line":2,"Col":1},"Stmts":[{"Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":39,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"Args":[{"Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"ValuePos":{"Offset":11,"Line":1,"Col":12},"ValueEnd":{"Offset":12,"Line":1,"Col":13},"Value":":"}]}]},"Position":{"Offset":11,"Line":1,"Col":12},"Redirs":[{"Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":39,"Line":4,"Col":2},"OpPos":{"Offset":13,"Line":1,"Col":14},"ClosePos":{"Offset":38,"Line":4,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":16,"Line":1,"Col":17},"Parts":[{"Type":"Lit","Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":16,"Line":1,"Col":17},"ValuePos":{"Offset":15,"Line":1,"Col":16},"ValueEnd":{"Offset":16,"Line":1,"Col":17},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":25,"Line":3,"Col":1},"End":{"Offset":39,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":25,"Line":3,"Col":1},"End":{"Offset":39,"Line":4,"Col":2},"ValuePos":{"Offset":25,"Line":3,"Col":1},"ValueEnd":{"Offset":39,"Line":4,"Col":2},"Value":"echo HIT >&2\n"}]}}]}]},{"Type":"Lit","Pos":{"Offset":20,"Line":2,"Col":2},"End":{"Offset":21,"Line":2,"Col":3},"ValuePos":{"Offset":20,"Line":2,"Col":2},"ValueEnd":{"Offset":21,"Line":2,"Col":3},"Value":")"}]}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
      "x=$(: <<E \"a\nb\")\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":16,"Line":2,"Col":4},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":16,"Line":2,"Col":4},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":16,"Line":2,"Col":4},"Assigns":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":16,"Line":2,"Col":4},"Name":{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":1,"Line":1,"Col":2},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":1,"Line":1,"Col":2},"Value":"x"},"Value":{"Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":16,"Line":2,"Col":4},"Parts":[{"Type":"CmdSubst","Pos":{"Offset":2,"Line":1,"Col":3},"End":{"Offset":16,"Line":2,"Col":4},"Left":{"Offset":2,"Line":1,"Col":3},"Right":{"Offset":15,"Line":2,"Col":3},"Stmts":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":31,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":15,"Line":2,"Col":3},"Args":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":5,"Line":1,"Col":6},"Parts":[{"Type":"Lit","Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":5,"Line":1,"Col":6},"ValuePos":{"Offset":4,"Line":1,"Col":5},"ValueEnd":{"Offset":5,"Line":1,"Col":6},"Value":":"}]},{"Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":15,"Line":2,"Col":3},"Parts":[{"Type":"DblQuoted","Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":15,"Line":2,"Col":3},"Left":{"Offset":10,"Line":1,"Col":11},"Right":{"Offset":14,"Line":2,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":14,"Line":2,"Col":2},"ValuePos":{"Offset":11,"Line":1,"Col":12},"ValueEnd":{"Offset":14,"Line":2,"Col":2},"Value":"a\nb"}]}]}]},"Position":{"Offset":4,"Line":1,"Col":5},"Redirs":[{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":31,"Line":4,"Col":2},"OpPos":{"Offset":6,"Line":1,"Col":7},"ClosePos":{"Offset":30,"Line":4,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"ValuePos":{"Offset":8,"Line":1,"Col":9},"ValueEnd":{"Offset":9,"Line":1,"Col":10},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":17,"Line":3,"Col":1},"End":{"Offset":31,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":17,"Line":3,"Col":1},"End":{"Offset":31,"Line":4,"Col":2},"ValuePos":{"Offset":17,"Line":3,"Col":1},"ValueEnd":{"Offset":31,"Line":4,"Col":2},"Value":"echo HIT >&2\n"}]}}]}]}]}}]},"Position":{"Offset":0,"Line":1,"Col":1}}]},
      "[[ x =~ k=($(: <<E $(\n))) ]]\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":28,"Line":2,"Col":7},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":28,"Line":2,"Col":7},"Cmd":{"Type":"TestClause","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":28,"Line":2,"Col":7},"Left":{"Offset":0,"Line":1,"Col":1},"Right":{"Offset":26,"Line":2,"Col":5},"X":{"Type":"BinaryTest","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":25,"Line":2,"Col":4},"OpPos":{"Offset":5,"Line":1,"Col":6},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":3,"Line":1,"Col":4},"End":{"Offset":4,"Line":1,"Col":5},"ValuePos":{"Offset":3,"Line":1,"Col":4},"ValueEnd":{"Offset":4,"Line":1,"Col":5},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":25,"Line":2,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":11,"Line":1,"Col":12},"ValuePos":{"Offset":8,"Line":1,"Col":9},"ValueEnd":{"Offset":11,"Line":1,"Col":12},"Value":"k=("},{"Type":"CmdSubst","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":24,"Line":2,"Col":3},"Left":{"Offset":11,"Line":1,"Col":12},"Right":{"Offset":23,"Line":2,"Col":2},"Stmts":[{"Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":43,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":23,"Line":2,"Col":2},"Args":[{"Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":14,"Line":1,"Col":15},"Parts":[{"Type":"Lit","Pos":{"Offset":13,"Line":1,"Col":14},"End":{"Offset":14,"Line":1,"Col":15},"ValuePos":{"Offset":13,"Line":1,"Col":14},"ValueEnd":{"Offset":14,"Line":1,"Col":15},"Value":":"}]},{"Pos":{"Offset":19,"Line":1,"Col":20},"End":{"Offset":23,"Line":2,"Col":2},"Parts":[{"Type":"CmdSubst","Pos":{"Offset":19,"Line":1,"Col":20},"End":{"Offset":23,"Line":2,"Col":2},"Left":{"Offset":19,"Line":1,"Col":20},"Right":{"Offset":22,"Line":2,"Col":1}}]}]},"Position":{"Offset":13,"Line":1,"Col":14},"Redirs":[{"Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":43,"Line":4,"Col":2},"OpPos":{"Offset":15,"Line":1,"Col":16},"ClosePos":{"Offset":42,"Line":4,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":18,"Line":1,"Col":19},"Parts":[{"Type":"Lit","Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":18,"Line":1,"Col":19},"ValuePos":{"Offset":17,"Line":1,"Col":18},"ValueEnd":{"Offset":18,"Line":1,"Col":19},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"ValuePos":{"Offset":29,"Line":3,"Col":1},"ValueEnd":{"Offset":43,"Line":4,"Col":2},"Value":"echo HIT >&2\n"}]}}]}]},{"Type":"Lit","Pos":{"Offset":24,"Line":2,"Col":3},"End":{"Offset":25,"Line":2,"Col":4},"ValuePos":{"Offset":24,"Line":2,"Col":3},"ValueEnd":{"Offset":25,"Line":2,"Col":4},"Value":")"}]}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
      "cat <<true; [[ x =~ (a\nb) ]]\ntrue\necho HIT >&2\ntrue": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":51,"Line":5,"Col":5},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Semicolon":{"Offset":10,"Line":1,"Col":11},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":51,"Line":5,"Col":5},"OpPos":{"Offset":4,"Line":1,"Col":5},"ClosePos":{"Offset":47,"Line":5,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":10,"Line":1,"Col":11},"Value":"true"}]},"Hdoc":{"Pos":{"Offset":34,"Line":4,"Col":1},"End":{"Offset":51,"Line":5,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":34,"Line":4,"Col":1},"End":{"Offset":51,"Line":5,"Col":5},"ValuePos":{"Offset":34,"Line":4,"Col":1},"ValueEnd":{"Offset":51,"Line":5,"Col":5},"Value":"echo HIT >&2\n"}]}}]},{"Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":28,"Line":2,"Col":6},"Cmd":{"Type":"TestClause","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":28,"Line":2,"Col":6},"Left":{"Offset":12,"Line":1,"Col":13},"Right":{"Offset":26,"Line":2,"Col":4},"X":{"Type":"BinaryTest","Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":25,"Line":2,"Col":3},"OpPos":{"Offset":17,"Line":1,"Col":18},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":16,"Line":1,"Col":17},"Parts":[{"Type":"Lit","Pos":{"Offset":15,"Line":1,"Col":16},"End":{"Offset":16,"Line":1,"Col":17},"ValuePos":{"Offset":15,"Line":1,"Col":16},"ValueEnd":{"Offset":16,"Line":1,"Col":17},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":25,"Line":2,"Col":3},"Parts":[{"Type":"Lit","Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":25,"Line":2,"Col":3},"ValuePos":{"Offset":20,"Line":1,"Col":21},"ValueEnd":{"Offset":25,"Line":2,"Col":3},"Value":"(a\nb)"}]}}},"Position":{"Offset":12,"Line":1,"Col":13}},{"Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"Cmd":{"Type":"CallExpr","Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"Args":[{"Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":29,"Line":3,"Col":1},"End":{"Offset":33,"Line":3,"Col":5},"ValuePos":{"Offset":29,"Line":3,"Col":1},"ValueEnd":{"Offset":33,"Line":3,"Col":5},"Value":"true"}]}]},"Position":{"Offset":29,"Line":3,"Col":1}}]},
      "cat <<E; [[ x =~ (\n) ]]\nE\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":40,"Line":5,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Semicolon":{"Offset":7,"Line":1,"Col":8},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":40,"Line":5,"Col":2},"OpPos":{"Offset":4,"Line":1,"Col":5},"ClosePos":{"Offset":39,"Line":5,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":26,"Line":4,"Col":1},"End":{"Offset":40,"Line":5,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":26,"Line":4,"Col":1},"End":{"Offset":40,"Line":5,"Col":2},"ValuePos":{"Offset":26,"Line":4,"Col":1},"ValueEnd":{"Offset":40,"Line":5,"Col":2},"Value":"echo HIT >&2\n"}]}}]},{"Pos":{"Offset":9,"Line":1,"Col":10},"End":{"Offset":23,"Line":2,"Col":5},"Cmd":{"Type":"TestClause","Pos":{"Offset":9,"Line":1,"Col":10},"End":{"Offset":23,"Line":2,"Col":5},"Left":{"Offset":9,"Line":1,"Col":10},"Right":{"Offset":21,"Line":2,"Col":3},"X":{"Type":"BinaryTest","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":20,"Line":2,"Col":2},"OpPos":{"Offset":14,"Line":1,"Col":15},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":13,"Line":1,"Col":14},"Parts":[{"Type":"Lit","Pos":{"Offset":12,"Line":1,"Col":13},"End":{"Offset":13,"Line":1,"Col":14},"ValuePos":{"Offset":12,"Line":1,"Col":13},"ValueEnd":{"Offset":13,"Line":1,"Col":14},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":20,"Line":2,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":17,"Line":1,"Col":18},"End":{"Offset":20,"Line":2,"Col":2},"ValuePos":{"Offset":17,"Line":1,"Col":18},"ValueEnd":{"Offset":20,"Line":2,"Col":2},"Value":"(\n)"}]}}},"Position":{"Offset":9,"Line":1,"Col":10}},{"Pos":{"Offset":24,"Line":3,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":24,"Line":3,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"Args":[{"Pos":{"Offset":24,"Line":3,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":24,"Line":3,"Col":1},"End":{"Offset":25,"Line":3,"Col":2},"ValuePos":{"Offset":24,"Line":3,"Col":1},"ValueEnd":{"Offset":25,"Line":3,"Col":2},"Value":"E"}]}]},"Position":{"Offset":24,"Line":3,"Col":1}}]},
      "echo $((1<<2)); cat <<C <<D\nC\nd\nD\ncat <<A <<B\na\nA\nb\nB\necho OK": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":61,"Line":10,"Col":8},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":15,"Line":1,"Col":16},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":14,"Line":1,"Col":15},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":4,"Line":1,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":4,"Line":1,"Col":5},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":4,"Line":1,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":5,"Line":1,"Col":6},"End":{"Offset":14,"Line":1,"Col":15},"Parts":[{"Type":"ArithmExp","Pos":{"Offset":5,"Line":1,"Col":6},"End":{"Offset":14,"Line":1,"Col":15},"Left":{"Offset":5,"Line":1,"Col":6},"Right":{"Offset":12,"Line":1,"Col":13},"X":{"Type":"BinaryArithm","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":12,"Line":1,"Col":13},"OpPos":{"Offset":9,"Line":1,"Col":10},"Op":"<<","X":{"Type":"Word","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"Parts":[{"Type":"Lit","Pos":{"Offset":8,"Line":1,"Col":9},"End":{"Offset":9,"Line":1,"Col":10},"ValuePos":{"Offset":8,"Line":1,"Col":9},"ValueEnd":{"Offset":9,"Line":1,"Col":10},"Value":"1"}]},"Y":{"Type":"Word","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":1,"Col":12},"End":{"Offset":12,"Line":1,"Col":13},"ValuePos":{"Offset":11,"Line":1,"Col":12},"ValueEnd":{"Offset":12,"Line":1,"Col":13},"Value":"2"}]}}}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Semicolon":{"Offset":14,"Line":1,"Col":15}},{"Pos":{"Offset":16,"Line":1,"Col":17},"End":{"Offset":33,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":16,"Line":1,"Col":17},"End":{"Offset":19,"Line":1,"Col":20},"Args":[{"Pos":{"Offset":16,"Line":1,"Col":17},"End":{"Offset":19,"Line":1,"Col":20},"Parts":[{"Type":"Lit","Pos":{"Offset":16,"Line":1,"Col":17},"End":{"Offset":19,"Line":1,"Col":20},"ValuePos":{"Offset":16,"Line":1,"Col":17},"ValueEnd":{"Offset":19,"Line":1,"Col":20},"Value":"cat"}]}]},"Position":{"Offset":16,"Line":1,"Col":17},"Redirs":[{"Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":23,"Line":1,"Col":24},"OpPos":{"Offset":20,"Line":1,"Col":21},"ClosePos":{"Offset":28,"Line":2,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":22,"Line":1,"Col":23},"End":{"Offset":23,"Line":1,"Col":24},"Parts":[{"Type":"Lit","Pos":{"Offset":22,"Line":1,"Col":23},"End":{"Offset":23,"Line":1,"Col":24},"ValuePos":{"Offset":22,"Line":1,"Col":23},"ValueEnd":{"Offset":23,"Line":1,"Col":24},"Value":"C"}]}},{"Pos":{"Offset":24,"Line":1,"Col":25},"End":{"Offset":33,"Line":4,"Col":2},"OpPos":{"Offset":24,"Line":1,"Col":25},"ClosePos":{"Offset":32,"Line":4,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":26,"Line":1,"Col":27},"End":{"Offset":27,"Line":1,"Col":28},"Parts":[{"Type":"Lit","Pos":{"Offset":26,"Line":1,"Col":27},"End":{"Offset":27,"Line":1,"Col":28},"ValuePos":{"Offset":26,"Line":1,"Col":27},"ValueEnd":{"Offset":27,"Line":1,"Col":28},"Value":"D"}]},"Hdoc":{"Pos":{"Offset":30,"Line":3,"Col":1},"End":{"Offset":33,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":30,"Line":3,"Col":1},"End":{"Offset":33,"Line":4,"Col":2},"ValuePos":{"Offset":30,"Line":3,"Col":1},"ValueEnd":{"Offset":33,"Line":4,"Col":2},"Value":"d\n"}]}}]},{"Pos":{"Offset":34,"Line":5,"Col":1},"End":{"Offset":53,"Line":9,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":34,"Line":5,"Col":1},"End":{"Offset":37,"Line":5,"Col":4},"Args":[{"Pos":{"Offset":34,"Line":5,"Col":1},"End":{"Offset":37,"Line":5,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":34,"Line":5,"Col":1},"End":{"Offset":37,"Line":5,"Col":4},"ValuePos":{"Offset":34,"Line":5,"Col":1},"ValueEnd":{"Offset":37,"Line":5,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":34,"Line":5,"Col":1},"Redirs":[{"Pos":{"Offset":38,"Line":5,"Col":5},"End":{"Offset":49,"Line":7,"Col":2},"OpPos":{"Offset":38,"Line":5,"Col":5},"ClosePos":{"Offset":48,"Line":7,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":40,"Line":5,"Col":7},"End":{"Offset":41,"Line":5,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":40,"Line":5,"Col":7},"End":{"Offset":41,"Line":5,"Col":8},"ValuePos":{"Offset":40,"Line":5,"Col":7},"ValueEnd":{"Offset":41,"Line":5,"Col":8},"Value":"A"}]},"Hdoc":{"Pos":{"Offset":46,"Line":6,"Col":1},"End":{"Offset":49,"Line":7,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":46,"Line":6,"Col":1},"End":{"Offset":49,"Line":7,"Col":2},"ValuePos":{"Offset":46,"Line":6,"Col":1},"ValueEnd":{"Offset":49,"Line":7,"Col":2},"Value":"a\n"}]}},{"Pos":{"Offset":42,"Line":5,"Col":9},"End":{"Offset":53,"Line":9,"Col":2},"OpPos":{"Offset":42,"Line":5,"Col":9},"ClosePos":{"Offset":52,"Line":9,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":44,"Line":5,"Col":11},"End":{"Offset":45,"Line":5,"Col":12},"Parts":[{"Type":"Lit","Pos":{"Offset":44,"Line":5,"Col":11},"End":{"Offset":45,"Line":5,"Col":12},"ValuePos":{"Offset":44,"Line":5,"Col":11},"ValueEnd":{"Offset":45,"Line":5,"Col":12},"Value":"B"}]},"Hdoc":{"Pos":{"Offset":50,"Line":8,"Col":1},"End":{"Offset":53,"Line":9,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":50,"Line":8,"Col":1},"End":{"Offset":53,"Line":9,"Col":2},"ValuePos":{"Offset":50,"Line":8,"Col":1},"ValueEnd":{"Offset":53,"Line":9,"Col":2},"Value":"b\n"}]}}]},{"Pos":{"Offset":54,"Line":10,"Col":1},"End":{"Offset":61,"Line":10,"Col":8},"Cmd":{"Type":"CallExpr","Pos":{"Offset":54,"Line":10,"Col":1},"End":{"Offset":61,"Line":10,"Col":8},"Args":[{"Pos":{"Offset":54,"Line":10,"Col":1},"End":{"Offset":58,"Line":10,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":54,"Line":10,"Col":1},"End":{"Offset":58,"Line":10,"Col":5},"ValuePos":{"Offset":54,"Line":10,"Col":1},"ValueEnd":{"Offset":58,"Line":10,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":59,"Line":10,"Col":6},"End":{"Offset":61,"Line":10,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":59,"Line":10,"Col":6},"End":{"Offset":61,"Line":10,"Col":8},"ValuePos":{"Offset":59,"Line":10,"Col":6},"ValueEnd":{"Offset":61,"Line":10,"Col":8},"Value":"OK"}]}]},"Position":{"Offset":54,"Line":10,"Col":1}}]},
      },
    };
    for (const [version, shfmtOut] of Object.entries(recorded)) {
      const run = (_bin, _args, opts) => ({
        status: 0,
        stdout: JSON.stringify(shfmtOut[opts.input]),
        stderr: "",
      });
      const parse = (cmd) => parseBashSegments(cmd, { shfmtPath: "shfmt", run });
      for (const cmd of refused) {
        const r = parse(cmd);
        assert.equal(r.ok, false, `shfmt ${version}: bash runs a line shfmt reads as here-doc text: ${JSON.stringify(cmd)}`);
        assert.match(r.reason, /^BLOCKED: .*here-doc whose text bash and shfmt may start on different lines/);
      }
      const ok = parse(ordinary);
      assert.equal(ok.ok, true, `shfmt ${version}: a shift before a here-doc, and two here-docs on one line, still parse`);
      assert.deepEqual(ok.segments, [["echo", "$((1<<2))"], ["cat"], ["cat"], ["echo", "OK"]]);
    }
  });

  test("parseBashSegments names an unclosed here-doc before a later here-doc's refusal, as the bash reader does", () => {
    const unclosedFirst = [
      'cat <<EOF\r\nhi\r\nEOF\r\ncat <<"B\\x"\nB\\x\n',
      "cat <<EOF\r\nhi\r\nEOF\r\ncat <<E; [[ x =~ (\n) ]]\nE\necho HIT >&2\nE\n",
    ];
    const unclosed = "a here-doc with no closing delimiter line, so bash and the guards may disagree on where its text ends";
    const recorded = {
      "3.14.1": {
        "cat <<EOF\r\nhi\r\nEOF\r\ncat <<\"B\\x\"\nB\\x\n": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":31,"Line":4,"Col":12},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":19,"Line":3,"Col":5},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":10,"Line":1,"Col":11},"Value":"EOF"}]},"Hdoc":{"Pos":{"Offset":11,"Line":2,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":2,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"ValuePos":{"Offset":11,"Line":2,"Col":1},"ValueEnd":{"Offset":19,"Line":3,"Col":5},"Value":"hi\n"}]}}]},{"Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":31,"Line":4,"Col":12},"Cmd":{"Type":"CallExpr","Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"Args":[{"Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"ValuePos":{"Offset":20,"Line":4,"Col":1},"ValueEnd":{"Offset":23,"Line":4,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":20,"Line":4,"Col":1},"Redirs":[{"Pos":{"Offset":24,"Line":4,"Col":5},"End":{"Offset":31,"Line":4,"Col":12},"OpPos":{"Offset":24,"Line":4,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":26,"Line":4,"Col":7},"End":{"Offset":31,"Line":4,"Col":12},"Parts":[{"Type":"DblQuoted","Pos":{"Offset":26,"Line":4,"Col":7},"End":{"Offset":31,"Line":4,"Col":12},"Left":{"Offset":26,"Line":4,"Col":7},"Right":{"Offset":30,"Line":4,"Col":11},"Parts":[{"Type":"Lit","Pos":{"Offset":27,"Line":4,"Col":8},"End":{"Offset":30,"Line":4,"Col":11},"ValuePos":{"Offset":27,"Line":4,"Col":8},"ValueEnd":{"Offset":30,"Line":4,"Col":11},"Value":"B\\x"}]}]}}]}]},
        "cat <<EOF\r\nhi\r\nEOF\r\ncat <<E; [[ x =~ (\n) ]]\nE\necho HIT >&2\nE\n": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":19,"Line":3,"Col":5},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":10,"Line":1,"Col":11},"Value":"EOF"}]},"Hdoc":{"Pos":{"Offset":11,"Line":2,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":2,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"ValuePos":{"Offset":11,"Line":2,"Col":1},"ValueEnd":{"Offset":19,"Line":3,"Col":5},"Value":"hi\n"}]}}]},{"Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":28,"Line":4,"Col":9},"Cmd":{"Type":"CallExpr","Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"Args":[{"Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"ValuePos":{"Offset":20,"Line":4,"Col":1},"ValueEnd":{"Offset":23,"Line":4,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":20,"Line":4,"Col":1},"Semicolon":{"Offset":27,"Line":4,"Col":8},"Redirs":[{"Pos":{"Offset":24,"Line":4,"Col":5},"End":{"Offset":60,"Line":8,"Col":2},"OpPos":{"Offset":24,"Line":4,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":26,"Line":4,"Col":7},"End":{"Offset":27,"Line":4,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":26,"Line":4,"Col":7},"End":{"Offset":27,"Line":4,"Col":8},"ValuePos":{"Offset":26,"Line":4,"Col":7},"ValueEnd":{"Offset":27,"Line":4,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":46,"Line":7,"Col":1},"End":{"Offset":60,"Line":8,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":46,"Line":7,"Col":1},"End":{"Offset":60,"Line":8,"Col":2},"ValuePos":{"Offset":46,"Line":7,"Col":1},"ValueEnd":{"Offset":60,"Line":8,"Col":2},"Value":"echo HIT >&2\n"}]}}]},{"Pos":{"Offset":29,"Line":4,"Col":10},"End":{"Offset":43,"Line":5,"Col":5},"Cmd":{"Type":"TestClause","Pos":{"Offset":29,"Line":4,"Col":10},"End":{"Offset":43,"Line":5,"Col":5},"Left":{"Offset":29,"Line":4,"Col":10},"Right":{"Offset":41,"Line":5,"Col":3},"X":{"Type":"BinaryTest","Pos":{"Offset":32,"Line":4,"Col":13},"End":{"Offset":40,"Line":5,"Col":2},"OpPos":{"Offset":34,"Line":4,"Col":15},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":32,"Line":4,"Col":13},"End":{"Offset":33,"Line":4,"Col":14},"Parts":[{"Type":"Lit","Pos":{"Offset":32,"Line":4,"Col":13},"End":{"Offset":33,"Line":4,"Col":14},"ValuePos":{"Offset":32,"Line":4,"Col":13},"ValueEnd":{"Offset":33,"Line":4,"Col":14},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":37,"Line":4,"Col":18},"End":{"Offset":40,"Line":5,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":37,"Line":4,"Col":18},"End":{"Offset":40,"Line":5,"Col":2},"ValuePos":{"Offset":37,"Line":4,"Col":18},"ValueEnd":{"Offset":40,"Line":5,"Col":2},"Value":"(\n)"}]}}},"Position":{"Offset":29,"Line":4,"Col":10}},{"Pos":{"Offset":44,"Line":6,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":44,"Line":6,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"Args":[{"Pos":{"Offset":44,"Line":6,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":44,"Line":6,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"ValuePos":{"Offset":44,"Line":6,"Col":1},"ValueEnd":{"Offset":45,"Line":6,"Col":2},"Value":"E"}]}]},"Position":{"Offset":44,"Line":6,"Col":1}}]},
      },
      "3.15.0": {
        "cat <<EOF\r\nhi\r\nEOF\r\ncat <<\"B\\x\"\nB\\x\n": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":31,"Line":4,"Col":12},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":19,"Line":3,"Col":5},"OpPos":{"Offset":4,"Line":1,"Col":5},"ClosePos":{"Offset":15,"Line":3,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":10,"Line":1,"Col":11},"Value":"EOF"}]},"Hdoc":{"Pos":{"Offset":11,"Line":2,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":2,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"ValuePos":{"Offset":11,"Line":2,"Col":1},"ValueEnd":{"Offset":19,"Line":3,"Col":5},"Value":"hi\n"}]}}]},{"Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":31,"Line":4,"Col":12},"Cmd":{"Type":"CallExpr","Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"Args":[{"Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"ValuePos":{"Offset":20,"Line":4,"Col":1},"ValueEnd":{"Offset":23,"Line":4,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":20,"Line":4,"Col":1},"Redirs":[{"Pos":{"Offset":24,"Line":4,"Col":5},"End":{"Offset":31,"Line":4,"Col":12},"OpPos":{"Offset":24,"Line":4,"Col":5},"ClosePos":{"Offset":32,"Line":5,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":26,"Line":4,"Col":7},"End":{"Offset":31,"Line":4,"Col":12},"Parts":[{"Type":"DblQuoted","Pos":{"Offset":26,"Line":4,"Col":7},"End":{"Offset":31,"Line":4,"Col":12},"Left":{"Offset":26,"Line":4,"Col":7},"Right":{"Offset":30,"Line":4,"Col":11},"Parts":[{"Type":"Lit","Pos":{"Offset":27,"Line":4,"Col":8},"End":{"Offset":30,"Line":4,"Col":11},"ValuePos":{"Offset":27,"Line":4,"Col":8},"ValueEnd":{"Offset":30,"Line":4,"Col":11},"Value":"B\\x"}]}]}}]}]},
        "cat <<EOF\r\nhi\r\nEOF\r\ncat <<E; [[ x =~ (\n) ]]\nE\necho HIT >&2\nE\n": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":19,"Line":3,"Col":5},"OpPos":{"Offset":4,"Line":1,"Col":5},"ClosePos":{"Offset":15,"Line":3,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":10,"Line":1,"Col":11},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":10,"Line":1,"Col":11},"Value":"EOF"}]},"Hdoc":{"Pos":{"Offset":11,"Line":2,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":11,"Line":2,"Col":1},"End":{"Offset":19,"Line":3,"Col":5},"ValuePos":{"Offset":11,"Line":2,"Col":1},"ValueEnd":{"Offset":19,"Line":3,"Col":5},"Value":"hi\n"}]}}]},{"Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":60,"Line":8,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"Args":[{"Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":20,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":4},"ValuePos":{"Offset":20,"Line":4,"Col":1},"ValueEnd":{"Offset":23,"Line":4,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":20,"Line":4,"Col":1},"Semicolon":{"Offset":27,"Line":4,"Col":8},"Redirs":[{"Pos":{"Offset":24,"Line":4,"Col":5},"End":{"Offset":60,"Line":8,"Col":2},"OpPos":{"Offset":24,"Line":4,"Col":5},"ClosePos":{"Offset":59,"Line":8,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":26,"Line":4,"Col":7},"End":{"Offset":27,"Line":4,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":26,"Line":4,"Col":7},"End":{"Offset":27,"Line":4,"Col":8},"ValuePos":{"Offset":26,"Line":4,"Col":7},"ValueEnd":{"Offset":27,"Line":4,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":46,"Line":7,"Col":1},"End":{"Offset":60,"Line":8,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":46,"Line":7,"Col":1},"End":{"Offset":60,"Line":8,"Col":2},"ValuePos":{"Offset":46,"Line":7,"Col":1},"ValueEnd":{"Offset":60,"Line":8,"Col":2},"Value":"echo HIT >&2\n"}]}}]},{"Pos":{"Offset":29,"Line":4,"Col":10},"End":{"Offset":43,"Line":5,"Col":5},"Cmd":{"Type":"TestClause","Pos":{"Offset":29,"Line":4,"Col":10},"End":{"Offset":43,"Line":5,"Col":5},"Left":{"Offset":29,"Line":4,"Col":10},"Right":{"Offset":41,"Line":5,"Col":3},"X":{"Type":"BinaryTest","Pos":{"Offset":32,"Line":4,"Col":13},"End":{"Offset":40,"Line":5,"Col":2},"OpPos":{"Offset":34,"Line":4,"Col":15},"Op":"=~","X":{"Type":"Word","Pos":{"Offset":32,"Line":4,"Col":13},"End":{"Offset":33,"Line":4,"Col":14},"Parts":[{"Type":"Lit","Pos":{"Offset":32,"Line":4,"Col":13},"End":{"Offset":33,"Line":4,"Col":14},"ValuePos":{"Offset":32,"Line":4,"Col":13},"ValueEnd":{"Offset":33,"Line":4,"Col":14},"Value":"x"}]},"Y":{"Type":"Word","Pos":{"Offset":37,"Line":4,"Col":18},"End":{"Offset":40,"Line":5,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":37,"Line":4,"Col":18},"End":{"Offset":40,"Line":5,"Col":2},"ValuePos":{"Offset":37,"Line":4,"Col":18},"ValueEnd":{"Offset":40,"Line":5,"Col":2},"Value":"(\n)"}]}}},"Position":{"Offset":29,"Line":4,"Col":10}},{"Pos":{"Offset":44,"Line":6,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":44,"Line":6,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"Args":[{"Pos":{"Offset":44,"Line":6,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":44,"Line":6,"Col":1},"End":{"Offset":45,"Line":6,"Col":2},"ValuePos":{"Offset":44,"Line":6,"Col":1},"ValueEnd":{"Offset":45,"Line":6,"Col":2},"Value":"E"}]}]},"Position":{"Offset":44,"Line":6,"Col":1}}]},
      },
    };
    for (const [version, shfmtOut] of Object.entries(recorded)) {
      const run = (_bin, _args, opts) => ({ status: 0, stdout: JSON.stringify(shfmtOut[opts.input]), stderr: "" });
      for (const cmd of unclosedFirst) {
        const r = parseBashSegments(cmd, { shfmtPath: "shfmt", run });
        assert.equal(r.ok, false, `shfmt ${version}: ${JSON.stringify(cmd)}`);
        assert.equal(r.error, unclosed, `shfmt ${version}: the first here-doc's refusal wins: ${JSON.stringify(cmd)}`);
      }
    }
    const reader = path.join(import.meta.dirname, "..", "hooks", "hook-bash-parse.sh");
    const live = ["shfmt", "jq", "bash"].every((tool) => spawnSync(tool, ["--version"]).status === 0);
    if (!live) return;
    for (const cmd of unclosedFirst) {
      const bash = spawnSync("bash", ["-c", 'source "$1"; hook::bash_parse_segments_shfmt "$2" :', "--", reader, cmd]);
      const js = parseBashSegments(cmd);
      assert.equal(js.error, unclosed);
      assert.ok(
        bash.stderr.toString().includes(`got no parse (${js.error})`),
        `the bash reader gives the same reason: ${bash.stderr.toString().slice(0, 300)}`,
      );
    }
  });

  test("parseBashSegments reads a here-doc whose operator line opens a command list, and refuses one whose header continues", () => {
    const opened = {
      "cat <<'EOF' | while read -r l; do\nbody\nEOF\necho \"got:$l\"; done": [["cat"], ["read", "-r", "l"], ["echo", "got:$l"]],
      "cat <<E | {\nbody\nE\nread -r l; echo \"got:$l\"; }": [["cat"], ["read", "-r", "l"], ["echo", "got:$l"]],
    };
    const continued = "cat <<E | while \\\nread -r l; do :; done\nx\nE\necho HIT >&2\nE";
    const recorded = {
      "3.14.1": {
        "cat <<'EOF' | while read -r l; do\nbody\nEOF\necho \"got:$l\"; done": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":62,"Line":4,"Col":20},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":62,"Line":4,"Col":20},"Cmd":{"Type":"BinaryCmd","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":62,"Line":4,"Col":20},"OpPos":{"Offset":12,"Line":1,"Col":13},"Op":"|","X":{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":42,"Line":3,"Col":4},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":42,"Line":3,"Col":4},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":11,"Line":1,"Col":12},"Parts":[{"Type":"SglQuoted","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":11,"Line":1,"Col":12},"Left":{"Offset":6,"Line":1,"Col":7},"Right":{"Offset":10,"Line":1,"Col":11},"Value":"EOF"}]},"Hdoc":{"Pos":{"Offset":34,"Line":2,"Col":1},"End":{"Offset":42,"Line":3,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":34,"Line":2,"Col":1},"End":{"Offset":42,"Line":3,"Col":4},"ValuePos":{"Offset":34,"Line":2,"Col":1},"ValueEnd":{"Offset":42,"Line":3,"Col":4},"Value":"body\n"}]}}]},"Y":{"Pos":{"Offset":14,"Line":1,"Col":15},"End":{"Offset":62,"Line":4,"Col":20},"Cmd":{"Type":"WhileClause","Pos":{"Offset":14,"Line":1,"Col":15},"End":{"Offset":62,"Line":4,"Col":20},"WhilePos":{"Offset":14,"Line":1,"Col":15},"DoPos":{"Offset":31,"Line":1,"Col":32},"DonePos":{"Offset":58,"Line":4,"Col":16},"Cond":[{"Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":30,"Line":1,"Col":31},"Cmd":{"Type":"CallExpr","Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":29,"Line":1,"Col":30},"Args":[{"Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":24,"Line":1,"Col":25},"Parts":[{"Type":"Lit","Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":24,"Line":1,"Col":25},"ValuePos":{"Offset":20,"Line":1,"Col":21},"ValueEnd":{"Offset":24,"Line":1,"Col":25},"Value":"read"}]},{"Pos":{"Offset":25,"Line":1,"Col":26},"End":{"Offset":27,"Line":1,"Col":28},"Parts":[{"Type":"Lit","Pos":{"Offset":25,"Line":1,"Col":26},"End":{"Offset":27,"Line":1,"Col":28},"ValuePos":{"Offset":25,"Line":1,"Col":26},"ValueEnd":{"Offset":27,"Line":1,"Col":28},"Value":"-r"}]},{"Pos":{"Offset":28,"Line":1,"Col":29},"End":{"Offset":29,"Line":1,"Col":30},"Parts":[{"Type":"Lit","Pos":{"Offset":28,"Line":1,"Col":29},"End":{"Offset":29,"Line":1,"Col":30},"ValuePos":{"Offset":28,"Line":1,"Col":29},"ValueEnd":{"Offset":29,"Line":1,"Col":30},"Value":"l"}]}]},"Position":{"Offset":20,"Line":1,"Col":21},"Semicolon":{"Offset":29,"Line":1,"Col":30}}],"Do":[{"Pos":{"Offset":43,"Line":4,"Col":1},"End":{"Offset":57,"Line":4,"Col":15},"Cmd":{"Type":"CallExpr","Pos":{"Offset":43,"Line":4,"Col":1},"End":{"Offset":56,"Line":4,"Col":14},"Args":[{"Pos":{"Offset":43,"Line":4,"Col":1},"End":{"Offset":47,"Line":4,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":43,"Line":4,"Col":1},"End":{"Offset":47,"Line":4,"Col":5},"ValuePos":{"Offset":43,"Line":4,"Col":1},"ValueEnd":{"Offset":47,"Line":4,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":48,"Line":4,"Col":6},"End":{"Offset":56,"Line":4,"Col":14},"Parts":[{"Type":"DblQuoted","Pos":{"Offset":48,"Line":4,"Col":6},"End":{"Offset":56,"Line":4,"Col":14},"Left":{"Offset":48,"Line":4,"Col":6},"Right":{"Offset":55,"Line":4,"Col":13},"Parts":[{"Type":"Lit","Pos":{"Offset":49,"Line":4,"Col":7},"End":{"Offset":53,"Line":4,"Col":11},"ValuePos":{"Offset":49,"Line":4,"Col":7},"ValueEnd":{"Offset":53,"Line":4,"Col":11},"Value":"got:"},{"Type":"ParamExp","Pos":{"Offset":53,"Line":4,"Col":11},"End":{"Offset":55,"Line":4,"Col":13},"Dollar":{"Offset":53,"Line":4,"Col":11},"Short":true,"Param":{"Pos":{"Offset":54,"Line":4,"Col":12},"End":{"Offset":55,"Line":4,"Col":13},"ValuePos":{"Offset":54,"Line":4,"Col":12},"ValueEnd":{"Offset":55,"Line":4,"Col":13},"Value":"l"}}]}]}]},"Position":{"Offset":43,"Line":4,"Col":1},"Semicolon":{"Offset":56,"Line":4,"Col":14}}]},"Position":{"Offset":14,"Line":1,"Col":15}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
        "cat <<E | {\nbody\nE\nread -r l; echo \"got:$l\"; }": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":46,"Line":4,"Col":28},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":46,"Line":4,"Col":28},"Cmd":{"Type":"BinaryCmd","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":46,"Line":4,"Col":28},"OpPos":{"Offset":8,"Line":1,"Col":9},"Op":"|","X":{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":18,"Line":3,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":18,"Line":3,"Col":2},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":12,"Line":2,"Col":1},"End":{"Offset":18,"Line":3,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":12,"Line":2,"Col":1},"End":{"Offset":18,"Line":3,"Col":2},"ValuePos":{"Offset":12,"Line":2,"Col":1},"ValueEnd":{"Offset":18,"Line":3,"Col":2},"Value":"body\n"}]}}]},"Y":{"Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":46,"Line":4,"Col":28},"Cmd":{"Type":"Block","Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":46,"Line":4,"Col":28},"Lbrace":{"Offset":10,"Line":1,"Col":11},"Rbrace":{"Offset":45,"Line":4,"Col":27},"Stmts":[{"Pos":{"Offset":19,"Line":4,"Col":1},"End":{"Offset":29,"Line":4,"Col":11},"Cmd":{"Type":"CallExpr","Pos":{"Offset":19,"Line":4,"Col":1},"End":{"Offset":28,"Line":4,"Col":10},"Args":[{"Pos":{"Offset":19,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":19,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":5},"ValuePos":{"Offset":19,"Line":4,"Col":1},"ValueEnd":{"Offset":23,"Line":4,"Col":5},"Value":"read"}]},{"Pos":{"Offset":24,"Line":4,"Col":6},"End":{"Offset":26,"Line":4,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":24,"Line":4,"Col":6},"End":{"Offset":26,"Line":4,"Col":8},"ValuePos":{"Offset":24,"Line":4,"Col":6},"ValueEnd":{"Offset":26,"Line":4,"Col":8},"Value":"-r"}]},{"Pos":{"Offset":27,"Line":4,"Col":9},"End":{"Offset":28,"Line":4,"Col":10},"Parts":[{"Type":"Lit","Pos":{"Offset":27,"Line":4,"Col":9},"End":{"Offset":28,"Line":4,"Col":10},"ValuePos":{"Offset":27,"Line":4,"Col":9},"ValueEnd":{"Offset":28,"Line":4,"Col":10},"Value":"l"}]}]},"Position":{"Offset":19,"Line":4,"Col":1},"Semicolon":{"Offset":28,"Line":4,"Col":10}},{"Pos":{"Offset":30,"Line":4,"Col":12},"End":{"Offset":44,"Line":4,"Col":26},"Cmd":{"Type":"CallExpr","Pos":{"Offset":30,"Line":4,"Col":12},"End":{"Offset":43,"Line":4,"Col":25},"Args":[{"Pos":{"Offset":30,"Line":4,"Col":12},"End":{"Offset":34,"Line":4,"Col":16},"Parts":[{"Type":"Lit","Pos":{"Offset":30,"Line":4,"Col":12},"End":{"Offset":34,"Line":4,"Col":16},"ValuePos":{"Offset":30,"Line":4,"Col":12},"ValueEnd":{"Offset":34,"Line":4,"Col":16},"Value":"echo"}]},{"Pos":{"Offset":35,"Line":4,"Col":17},"End":{"Offset":43,"Line":4,"Col":25},"Parts":[{"Type":"DblQuoted","Pos":{"Offset":35,"Line":4,"Col":17},"End":{"Offset":43,"Line":4,"Col":25},"Left":{"Offset":35,"Line":4,"Col":17},"Right":{"Offset":42,"Line":4,"Col":24},"Parts":[{"Type":"Lit","Pos":{"Offset":36,"Line":4,"Col":18},"End":{"Offset":40,"Line":4,"Col":22},"ValuePos":{"Offset":36,"Line":4,"Col":18},"ValueEnd":{"Offset":40,"Line":4,"Col":22},"Value":"got:"},{"Type":"ParamExp","Pos":{"Offset":40,"Line":4,"Col":22},"End":{"Offset":42,"Line":4,"Col":24},"Dollar":{"Offset":40,"Line":4,"Col":22},"Short":true,"Param":{"Pos":{"Offset":41,"Line":4,"Col":23},"End":{"Offset":42,"Line":4,"Col":24},"ValuePos":{"Offset":41,"Line":4,"Col":23},"ValueEnd":{"Offset":42,"Line":4,"Col":24},"Value":"l"}}]}]}]},"Position":{"Offset":30,"Line":4,"Col":12},"Semicolon":{"Offset":43,"Line":4,"Col":25}}]},"Position":{"Offset":10,"Line":1,"Col":11}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
        "cat <<E | while \\\nread -r l; do :; done\nx\nE\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":39,"Line":2,"Col":22},"Cmd":{"Type":"BinaryCmd","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":39,"Line":2,"Col":22},"OpPos":{"Offset":8,"Line":1,"Col":9},"Op":"|","X":{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":43,"Line":4,"Col":2},"OpPos":{"Offset":4,"Line":1,"Col":5},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":40,"Line":3,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":40,"Line":3,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"ValuePos":{"Offset":40,"Line":3,"Col":1},"ValueEnd":{"Offset":43,"Line":4,"Col":2},"Value":"x\n"}]}}]},"Y":{"Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":39,"Line":2,"Col":22},"Cmd":{"Type":"WhileClause","Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":39,"Line":2,"Col":22},"WhilePos":{"Offset":10,"Line":1,"Col":11},"DoPos":{"Offset":29,"Line":2,"Col":12},"DonePos":{"Offset":35,"Line":2,"Col":18},"Cond":[{"Pos":{"Offset":18,"Line":2,"Col":1},"End":{"Offset":28,"Line":2,"Col":11},"Cmd":{"Type":"CallExpr","Pos":{"Offset":18,"Line":2,"Col":1},"End":{"Offset":27,"Line":2,"Col":10},"Args":[{"Pos":{"Offset":18,"Line":2,"Col":1},"End":{"Offset":22,"Line":2,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":18,"Line":2,"Col":1},"End":{"Offset":22,"Line":2,"Col":5},"ValuePos":{"Offset":18,"Line":2,"Col":1},"ValueEnd":{"Offset":22,"Line":2,"Col":5},"Value":"read"}]},{"Pos":{"Offset":23,"Line":2,"Col":6},"End":{"Offset":25,"Line":2,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":23,"Line":2,"Col":6},"End":{"Offset":25,"Line":2,"Col":8},"ValuePos":{"Offset":23,"Line":2,"Col":6},"ValueEnd":{"Offset":25,"Line":2,"Col":8},"Value":"-r"}]},{"Pos":{"Offset":26,"Line":2,"Col":9},"End":{"Offset":27,"Line":2,"Col":10},"Parts":[{"Type":"Lit","Pos":{"Offset":26,"Line":2,"Col":9},"End":{"Offset":27,"Line":2,"Col":10},"ValuePos":{"Offset":26,"Line":2,"Col":9},"ValueEnd":{"Offset":27,"Line":2,"Col":10},"Value":"l"}]}]},"Position":{"Offset":18,"Line":2,"Col":1},"Semicolon":{"Offset":27,"Line":2,"Col":10}}],"Do":[{"Pos":{"Offset":32,"Line":2,"Col":15},"End":{"Offset":34,"Line":2,"Col":17},"Cmd":{"Type":"CallExpr","Pos":{"Offset":32,"Line":2,"Col":15},"End":{"Offset":33,"Line":2,"Col":16},"Args":[{"Pos":{"Offset":32,"Line":2,"Col":15},"End":{"Offset":33,"Line":2,"Col":16},"Parts":[{"Type":"Lit","Pos":{"Offset":32,"Line":2,"Col":15},"End":{"Offset":33,"Line":2,"Col":16},"ValuePos":{"Offset":32,"Line":2,"Col":15},"ValueEnd":{"Offset":33,"Line":2,"Col":16},"Value":":"}]}]},"Position":{"Offset":32,"Line":2,"Col":15},"Semicolon":{"Offset":33,"Line":2,"Col":16}}]},"Position":{"Offset":10,"Line":1,"Col":11}}},"Position":{"Offset":0,"Line":1,"Col":1}},{"Pos":{"Offset":44,"Line":5,"Col":1},"End":{"Offset":56,"Line":5,"Col":13},"Cmd":{"Type":"CallExpr","Pos":{"Offset":44,"Line":5,"Col":1},"End":{"Offset":52,"Line":5,"Col":9},"Args":[{"Pos":{"Offset":44,"Line":5,"Col":1},"End":{"Offset":48,"Line":5,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":44,"Line":5,"Col":1},"End":{"Offset":48,"Line":5,"Col":5},"ValuePos":{"Offset":44,"Line":5,"Col":1},"ValueEnd":{"Offset":48,"Line":5,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":49,"Line":5,"Col":6},"End":{"Offset":52,"Line":5,"Col":9},"Parts":[{"Type":"Lit","Pos":{"Offset":49,"Line":5,"Col":6},"End":{"Offset":52,"Line":5,"Col":9},"ValuePos":{"Offset":49,"Line":5,"Col":6},"ValueEnd":{"Offset":52,"Line":5,"Col":9},"Value":"HIT"}]}]},"Position":{"Offset":44,"Line":5,"Col":1},"Redirs":[{"Pos":{"Offset":53,"Line":5,"Col":10},"End":{"Offset":56,"Line":5,"Col":13},"OpPos":{"Offset":53,"Line":5,"Col":10},"Op":">&","Word":{"Pos":{"Offset":55,"Line":5,"Col":12},"End":{"Offset":56,"Line":5,"Col":13},"Parts":[{"Type":"Lit","Pos":{"Offset":55,"Line":5,"Col":12},"End":{"Offset":56,"Line":5,"Col":13},"ValuePos":{"Offset":55,"Line":5,"Col":12},"ValueEnd":{"Offset":56,"Line":5,"Col":13},"Value":"2"}]}}]},{"Pos":{"Offset":57,"Line":6,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":57,"Line":6,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"Args":[{"Pos":{"Offset":57,"Line":6,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":57,"Line":6,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"ValuePos":{"Offset":57,"Line":6,"Col":1},"ValueEnd":{"Offset":58,"Line":6,"Col":2},"Value":"E"}]}]},"Position":{"Offset":57,"Line":6,"Col":1}}]},
      },
      "3.15.0": {
        "cat <<'EOF' | while read -r l; do\nbody\nEOF\necho \"got:$l\"; done": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":62,"Line":4,"Col":20},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":62,"Line":4,"Col":20},"Cmd":{"Type":"BinaryCmd","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":62,"Line":4,"Col":20},"OpPos":{"Offset":12,"Line":1,"Col":13},"Op":"|","X":{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":42,"Line":3,"Col":4},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":42,"Line":3,"Col":4},"OpPos":{"Offset":4,"Line":1,"Col":5},"ClosePos":{"Offset":39,"Line":3,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":11,"Line":1,"Col":12},"Parts":[{"Type":"SglQuoted","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":11,"Line":1,"Col":12},"Left":{"Offset":6,"Line":1,"Col":7},"Right":{"Offset":10,"Line":1,"Col":11},"Value":"EOF"}]},"Hdoc":{"Pos":{"Offset":34,"Line":2,"Col":1},"End":{"Offset":42,"Line":3,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":34,"Line":2,"Col":1},"End":{"Offset":42,"Line":3,"Col":4},"ValuePos":{"Offset":34,"Line":2,"Col":1},"ValueEnd":{"Offset":42,"Line":3,"Col":4},"Value":"body\n"}]}}]},"Y":{"Pos":{"Offset":14,"Line":1,"Col":15},"End":{"Offset":62,"Line":4,"Col":20},"Cmd":{"Type":"WhileClause","Pos":{"Offset":14,"Line":1,"Col":15},"End":{"Offset":62,"Line":4,"Col":20},"WhilePos":{"Offset":14,"Line":1,"Col":15},"DoPos":{"Offset":31,"Line":1,"Col":32},"DonePos":{"Offset":58,"Line":4,"Col":16},"Cond":[{"Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":30,"Line":1,"Col":31},"Cmd":{"Type":"CallExpr","Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":29,"Line":1,"Col":30},"Args":[{"Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":24,"Line":1,"Col":25},"Parts":[{"Type":"Lit","Pos":{"Offset":20,"Line":1,"Col":21},"End":{"Offset":24,"Line":1,"Col":25},"ValuePos":{"Offset":20,"Line":1,"Col":21},"ValueEnd":{"Offset":24,"Line":1,"Col":25},"Value":"read"}]},{"Pos":{"Offset":25,"Line":1,"Col":26},"End":{"Offset":27,"Line":1,"Col":28},"Parts":[{"Type":"Lit","Pos":{"Offset":25,"Line":1,"Col":26},"End":{"Offset":27,"Line":1,"Col":28},"ValuePos":{"Offset":25,"Line":1,"Col":26},"ValueEnd":{"Offset":27,"Line":1,"Col":28},"Value":"-r"}]},{"Pos":{"Offset":28,"Line":1,"Col":29},"End":{"Offset":29,"Line":1,"Col":30},"Parts":[{"Type":"Lit","Pos":{"Offset":28,"Line":1,"Col":29},"End":{"Offset":29,"Line":1,"Col":30},"ValuePos":{"Offset":28,"Line":1,"Col":29},"ValueEnd":{"Offset":29,"Line":1,"Col":30},"Value":"l"}]}]},"Position":{"Offset":20,"Line":1,"Col":21},"Semicolon":{"Offset":29,"Line":1,"Col":30}}],"Do":[{"Pos":{"Offset":43,"Line":4,"Col":1},"End":{"Offset":57,"Line":4,"Col":15},"Cmd":{"Type":"CallExpr","Pos":{"Offset":43,"Line":4,"Col":1},"End":{"Offset":56,"Line":4,"Col":14},"Args":[{"Pos":{"Offset":43,"Line":4,"Col":1},"End":{"Offset":47,"Line":4,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":43,"Line":4,"Col":1},"End":{"Offset":47,"Line":4,"Col":5},"ValuePos":{"Offset":43,"Line":4,"Col":1},"ValueEnd":{"Offset":47,"Line":4,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":48,"Line":4,"Col":6},"End":{"Offset":56,"Line":4,"Col":14},"Parts":[{"Type":"DblQuoted","Pos":{"Offset":48,"Line":4,"Col":6},"End":{"Offset":56,"Line":4,"Col":14},"Left":{"Offset":48,"Line":4,"Col":6},"Right":{"Offset":55,"Line":4,"Col":13},"Parts":[{"Type":"Lit","Pos":{"Offset":49,"Line":4,"Col":7},"End":{"Offset":53,"Line":4,"Col":11},"ValuePos":{"Offset":49,"Line":4,"Col":7},"ValueEnd":{"Offset":53,"Line":4,"Col":11},"Value":"got:"},{"Type":"ParamExp","Pos":{"Offset":53,"Line":4,"Col":11},"End":{"Offset":55,"Line":4,"Col":13},"Dollar":{"Offset":53,"Line":4,"Col":11},"Short":true,"Param":{"Pos":{"Offset":54,"Line":4,"Col":12},"End":{"Offset":55,"Line":4,"Col":13},"ValuePos":{"Offset":54,"Line":4,"Col":12},"ValueEnd":{"Offset":55,"Line":4,"Col":13},"Value":"l"}}]}]}]},"Position":{"Offset":43,"Line":4,"Col":1},"Semicolon":{"Offset":56,"Line":4,"Col":14}}]},"Position":{"Offset":14,"Line":1,"Col":15}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
        "cat <<E | {\nbody\nE\nread -r l; echo \"got:$l\"; }": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":46,"Line":4,"Col":28},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":46,"Line":4,"Col":28},"Cmd":{"Type":"BinaryCmd","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":46,"Line":4,"Col":28},"OpPos":{"Offset":8,"Line":1,"Col":9},"Op":"|","X":{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":18,"Line":3,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":18,"Line":3,"Col":2},"OpPos":{"Offset":4,"Line":1,"Col":5},"ClosePos":{"Offset":17,"Line":3,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":12,"Line":2,"Col":1},"End":{"Offset":18,"Line":3,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":12,"Line":2,"Col":1},"End":{"Offset":18,"Line":3,"Col":2},"ValuePos":{"Offset":12,"Line":2,"Col":1},"ValueEnd":{"Offset":18,"Line":3,"Col":2},"Value":"body\n"}]}}]},"Y":{"Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":46,"Line":4,"Col":28},"Cmd":{"Type":"Block","Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":46,"Line":4,"Col":28},"Lbrace":{"Offset":10,"Line":1,"Col":11},"Rbrace":{"Offset":45,"Line":4,"Col":27},"Stmts":[{"Pos":{"Offset":19,"Line":4,"Col":1},"End":{"Offset":29,"Line":4,"Col":11},"Cmd":{"Type":"CallExpr","Pos":{"Offset":19,"Line":4,"Col":1},"End":{"Offset":28,"Line":4,"Col":10},"Args":[{"Pos":{"Offset":19,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":19,"Line":4,"Col":1},"End":{"Offset":23,"Line":4,"Col":5},"ValuePos":{"Offset":19,"Line":4,"Col":1},"ValueEnd":{"Offset":23,"Line":4,"Col":5},"Value":"read"}]},{"Pos":{"Offset":24,"Line":4,"Col":6},"End":{"Offset":26,"Line":4,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":24,"Line":4,"Col":6},"End":{"Offset":26,"Line":4,"Col":8},"ValuePos":{"Offset":24,"Line":4,"Col":6},"ValueEnd":{"Offset":26,"Line":4,"Col":8},"Value":"-r"}]},{"Pos":{"Offset":27,"Line":4,"Col":9},"End":{"Offset":28,"Line":4,"Col":10},"Parts":[{"Type":"Lit","Pos":{"Offset":27,"Line":4,"Col":9},"End":{"Offset":28,"Line":4,"Col":10},"ValuePos":{"Offset":27,"Line":4,"Col":9},"ValueEnd":{"Offset":28,"Line":4,"Col":10},"Value":"l"}]}]},"Position":{"Offset":19,"Line":4,"Col":1},"Semicolon":{"Offset":28,"Line":4,"Col":10}},{"Pos":{"Offset":30,"Line":4,"Col":12},"End":{"Offset":44,"Line":4,"Col":26},"Cmd":{"Type":"CallExpr","Pos":{"Offset":30,"Line":4,"Col":12},"End":{"Offset":43,"Line":4,"Col":25},"Args":[{"Pos":{"Offset":30,"Line":4,"Col":12},"End":{"Offset":34,"Line":4,"Col":16},"Parts":[{"Type":"Lit","Pos":{"Offset":30,"Line":4,"Col":12},"End":{"Offset":34,"Line":4,"Col":16},"ValuePos":{"Offset":30,"Line":4,"Col":12},"ValueEnd":{"Offset":34,"Line":4,"Col":16},"Value":"echo"}]},{"Pos":{"Offset":35,"Line":4,"Col":17},"End":{"Offset":43,"Line":4,"Col":25},"Parts":[{"Type":"DblQuoted","Pos":{"Offset":35,"Line":4,"Col":17},"End":{"Offset":43,"Line":4,"Col":25},"Left":{"Offset":35,"Line":4,"Col":17},"Right":{"Offset":42,"Line":4,"Col":24},"Parts":[{"Type":"Lit","Pos":{"Offset":36,"Line":4,"Col":18},"End":{"Offset":40,"Line":4,"Col":22},"ValuePos":{"Offset":36,"Line":4,"Col":18},"ValueEnd":{"Offset":40,"Line":4,"Col":22},"Value":"got:"},{"Type":"ParamExp","Pos":{"Offset":40,"Line":4,"Col":22},"End":{"Offset":42,"Line":4,"Col":24},"Dollar":{"Offset":40,"Line":4,"Col":22},"Short":true,"Param":{"Pos":{"Offset":41,"Line":4,"Col":23},"End":{"Offset":42,"Line":4,"Col":24},"ValuePos":{"Offset":41,"Line":4,"Col":23},"ValueEnd":{"Offset":42,"Line":4,"Col":24},"Value":"l"}}]}]}]},"Position":{"Offset":30,"Line":4,"Col":12},"Semicolon":{"Offset":43,"Line":4,"Col":25}}]},"Position":{"Offset":10,"Line":1,"Col":11}}},"Position":{"Offset":0,"Line":1,"Col":1}}]},
        "cat <<E | while \\\nread -r l; do :; done\nx\nE\necho HIT >&2\nE": {"Type":"File","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"Stmts":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":39,"Line":2,"Col":22},"Cmd":{"Type":"BinaryCmd","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":39,"Line":2,"Col":22},"OpPos":{"Offset":8,"Line":1,"Col":9},"Op":"|","X":{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Args":[{"Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"Parts":[{"Type":"Lit","Pos":{"Offset":0,"Line":1,"Col":1},"End":{"Offset":3,"Line":1,"Col":4},"ValuePos":{"Offset":0,"Line":1,"Col":1},"ValueEnd":{"Offset":3,"Line":1,"Col":4},"Value":"cat"}]}]},"Position":{"Offset":0,"Line":1,"Col":1},"Redirs":[{"Pos":{"Offset":4,"Line":1,"Col":5},"End":{"Offset":43,"Line":4,"Col":2},"OpPos":{"Offset":4,"Line":1,"Col":5},"ClosePos":{"Offset":42,"Line":4,"Col":1},"Op":"<<","Word":{"Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":6,"Line":1,"Col":7},"End":{"Offset":7,"Line":1,"Col":8},"ValuePos":{"Offset":6,"Line":1,"Col":7},"ValueEnd":{"Offset":7,"Line":1,"Col":8},"Value":"E"}]},"Hdoc":{"Pos":{"Offset":40,"Line":3,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":40,"Line":3,"Col":1},"End":{"Offset":43,"Line":4,"Col":2},"ValuePos":{"Offset":40,"Line":3,"Col":1},"ValueEnd":{"Offset":43,"Line":4,"Col":2},"Value":"x\n"}]}}]},"Y":{"Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":39,"Line":2,"Col":22},"Cmd":{"Type":"WhileClause","Pos":{"Offset":10,"Line":1,"Col":11},"End":{"Offset":39,"Line":2,"Col":22},"WhilePos":{"Offset":10,"Line":1,"Col":11},"DoPos":{"Offset":29,"Line":2,"Col":12},"DonePos":{"Offset":35,"Line":2,"Col":18},"Cond":[{"Pos":{"Offset":18,"Line":2,"Col":1},"End":{"Offset":28,"Line":2,"Col":11},"Cmd":{"Type":"CallExpr","Pos":{"Offset":18,"Line":2,"Col":1},"End":{"Offset":27,"Line":2,"Col":10},"Args":[{"Pos":{"Offset":18,"Line":2,"Col":1},"End":{"Offset":22,"Line":2,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":18,"Line":2,"Col":1},"End":{"Offset":22,"Line":2,"Col":5},"ValuePos":{"Offset":18,"Line":2,"Col":1},"ValueEnd":{"Offset":22,"Line":2,"Col":5},"Value":"read"}]},{"Pos":{"Offset":23,"Line":2,"Col":6},"End":{"Offset":25,"Line":2,"Col":8},"Parts":[{"Type":"Lit","Pos":{"Offset":23,"Line":2,"Col":6},"End":{"Offset":25,"Line":2,"Col":8},"ValuePos":{"Offset":23,"Line":2,"Col":6},"ValueEnd":{"Offset":25,"Line":2,"Col":8},"Value":"-r"}]},{"Pos":{"Offset":26,"Line":2,"Col":9},"End":{"Offset":27,"Line":2,"Col":10},"Parts":[{"Type":"Lit","Pos":{"Offset":26,"Line":2,"Col":9},"End":{"Offset":27,"Line":2,"Col":10},"ValuePos":{"Offset":26,"Line":2,"Col":9},"ValueEnd":{"Offset":27,"Line":2,"Col":10},"Value":"l"}]}]},"Position":{"Offset":18,"Line":2,"Col":1},"Semicolon":{"Offset":27,"Line":2,"Col":10}}],"Do":[{"Pos":{"Offset":32,"Line":2,"Col":15},"End":{"Offset":34,"Line":2,"Col":17},"Cmd":{"Type":"CallExpr","Pos":{"Offset":32,"Line":2,"Col":15},"End":{"Offset":33,"Line":2,"Col":16},"Args":[{"Pos":{"Offset":32,"Line":2,"Col":15},"End":{"Offset":33,"Line":2,"Col":16},"Parts":[{"Type":"Lit","Pos":{"Offset":32,"Line":2,"Col":15},"End":{"Offset":33,"Line":2,"Col":16},"ValuePos":{"Offset":32,"Line":2,"Col":15},"ValueEnd":{"Offset":33,"Line":2,"Col":16},"Value":":"}]}]},"Position":{"Offset":32,"Line":2,"Col":15},"Semicolon":{"Offset":33,"Line":2,"Col":16}}]},"Position":{"Offset":10,"Line":1,"Col":11}}},"Position":{"Offset":0,"Line":1,"Col":1}},{"Pos":{"Offset":44,"Line":5,"Col":1},"End":{"Offset":56,"Line":5,"Col":13},"Cmd":{"Type":"CallExpr","Pos":{"Offset":44,"Line":5,"Col":1},"End":{"Offset":52,"Line":5,"Col":9},"Args":[{"Pos":{"Offset":44,"Line":5,"Col":1},"End":{"Offset":48,"Line":5,"Col":5},"Parts":[{"Type":"Lit","Pos":{"Offset":44,"Line":5,"Col":1},"End":{"Offset":48,"Line":5,"Col":5},"ValuePos":{"Offset":44,"Line":5,"Col":1},"ValueEnd":{"Offset":48,"Line":5,"Col":5},"Value":"echo"}]},{"Pos":{"Offset":49,"Line":5,"Col":6},"End":{"Offset":52,"Line":5,"Col":9},"Parts":[{"Type":"Lit","Pos":{"Offset":49,"Line":5,"Col":6},"End":{"Offset":52,"Line":5,"Col":9},"ValuePos":{"Offset":49,"Line":5,"Col":6},"ValueEnd":{"Offset":52,"Line":5,"Col":9},"Value":"HIT"}]}]},"Position":{"Offset":44,"Line":5,"Col":1},"Redirs":[{"Pos":{"Offset":53,"Line":5,"Col":10},"End":{"Offset":56,"Line":5,"Col":13},"OpPos":{"Offset":53,"Line":5,"Col":10},"Op":">&","Word":{"Pos":{"Offset":55,"Line":5,"Col":12},"End":{"Offset":56,"Line":5,"Col":13},"Parts":[{"Type":"Lit","Pos":{"Offset":55,"Line":5,"Col":12},"End":{"Offset":56,"Line":5,"Col":13},"ValuePos":{"Offset":55,"Line":5,"Col":12},"ValueEnd":{"Offset":56,"Line":5,"Col":13},"Value":"2"}]}}]},{"Pos":{"Offset":57,"Line":6,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"Cmd":{"Type":"CallExpr","Pos":{"Offset":57,"Line":6,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"Args":[{"Pos":{"Offset":57,"Line":6,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"Parts":[{"Type":"Lit","Pos":{"Offset":57,"Line":6,"Col":1},"End":{"Offset":58,"Line":6,"Col":2},"ValuePos":{"Offset":57,"Line":6,"Col":1},"ValueEnd":{"Offset":58,"Line":6,"Col":2},"Value":"E"}]}]},"Position":{"Offset":57,"Line":6,"Col":1}}]},
      },
    };
    for (const [version, shfmtOut] of Object.entries(recorded)) {
      const run = (_bin, _args, opts) => ({
        status: 0,
        stdout: JSON.stringify(shfmtOut[opts.input]),
        stderr: "",
      });
      const parse = (cmd) => parseBashSegments(cmd, { shfmtPath: "shfmt", run });
      for (const [cmd, segments] of Object.entries(opened)) {
        const r = parse(cmd);
        assert.equal(r.ok, true, `shfmt ${version}: bash and shfmt both start the text on the next line: ${JSON.stringify(cmd)}`);
        assert.deepEqual(r.segments, segments);
      }
      const r = parse(continued);
      assert.equal(r.ok, false, `shfmt ${version}: a backslash-newline in the header moves bash's text a line down`);
      assert.match(r.reason, /^BLOCKED: .*here-doc whose text bash and shfmt may start on different lines/);
    }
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
    const deepChain = evalPure(
      "git -c alias.a=b -c alias.b=c -c alias.c=d -c alias.d=status a",
      { aliasDepthMax: 3 },
    );
    assert.equal(deepChain.ruleId, "alias-depth-cap");
    assert.match(deepChain.reason, /needs over 3 re-expansions/);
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
    const long = evalPure(`git status ${"a".repeat(MAX_COMMAND_LEN)}`);
    assert.equal(long.ruleId, "too-long");
    assert.match(long.reason, /Write file content with the Write tool/);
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

  test("passes an unreadable command with a notice unless its text names a guarded action", () => {
    const evalAs = (tool, command, extra = {}) =>
      evaluateDangerousGitCommand({ command, cwd: "/tmp", tool, allow: "", ...extra });
    for (const [tool, command] of [
      ["Bash", "git add *(.)"],
      ["Bash", "echo ("],
      ["PowerShell", "if ($?) { git commit -m 'fix: a' }"],
      ["PowerShell", "git log -5 | ForEach-Object { git show $_; git add $_ }"],
    ]) {
      const verdict = evalAs(tool, command);
      assert.equal(verdict.decision, "allow", command);
      assert.match(verdict.warnings.join("\n"), /could not read this command/, command);
    }
    for (const [tool, command] of [
      ["Bash", "git push --force; ls (a|b)*"],
      ["Bash", "git commit --no-verify -m x; ls (a|b)*"],
      ["PowerShell", "if ($true) { git reset --hard }"],
      ["PowerShell", "& 'C:git.exe' reset --hard"],
    ]) {
      assert.equal(evalAs(tool, command).decision, "deny", command);
    }
    const parseSegments = () => ({
      ok: false,
      error: "shfmt is not on PATH",
      reason: "BLOCKED: shfmt is not on PATH",
    });
    assert.equal(evalAs("Bash", "git status", { parseSegments }).decision, "deny");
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

  test("a dash-led fetch repository reaches ls-remote after --, never as an option", () => {
    const calls = [];
    const recordingSpawn = (cmd, args, opts) => {
      calls.push([cmd, ...args]);
      return spawnSync(cmd, args, opts);
    };
    for (const command of ["git fetch -- --no-get-url", "git fetch --multiple -- --no-get-url"]) {
      calls.length = 0;
      const res = evaluateDangerousGitCommand({ command, cwd: repoSha1, spawnSync: recordingSpawn });
      assert.equal(res.decision, "allow", `${command}: ${res.reason}`);
      const lsRemote = calls.filter((c) => c.includes("ls-remote"));
      assert.equal(lsRemote.length, 1, `${command}: one ls-remote probe`);
      const argv = lsRemote[0];
      assert.deepEqual(argv.slice(-3), ["--get-url", "--", "--no-get-url"], `${command}: ${argv.join(" ")}`);
    }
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

  test("decodes percent-encoded file:// URLs without altering plain local paths", () => {
    assert.equal(localSourcePath("file:///tmp/my%20clone", ""), "/tmp/my clone");
    assert.equal(localSourcePath("file://localhost/tmp/my%20clone", ""), "/tmp/my clone");
    assert.equal(localSourcePath("file:///tmp/100%25clone", ""), "/tmp/100%clone");
    assert.equal(localSourcePath("file:///tmp/caf%C3%A9", ""), "/tmp/café");
    assert.equal(localSourcePath("file:///tmp/😀", ""), "/tmp/😀");
    assert.equal(localSourcePath("file:///tmp/😀%20clone", ""), "/tmp/😀 clone");
    assert.equal(localSourcePath("file:///tmp/%F0%9F%98%80", ""), "/tmp/😀");
    assert.equal(localSourcePath("file:///tmp/bad%ZZ", ""), "/tmp/bad%ZZ");
    assert.equal(localSourcePath("file:///tmp/nul%00kept", ""), "/tmp/nul%00kept");
    assert.equal(localSourcePath("/tmp/my%20clone", ""), "/tmp/my%20clone");
  });

  test("caps remote probing on git fetch --all to 32 remotes and refuses beyond the cap", () => {
    const fiftyRemotes = Array.from({ length: 50 }, (_, i) => `r${i + 1}`);
    const probed = [];
    const denied = evaluateDangerousGitCommand({
      command: "git fetch --all",
      cwd: repoSha1,
      listRemotes: () => fiftyRemotes,
      readRemoteUrl: (_loc, name) => {
        probed.push(name);
        return "https://github.com/melodic-software/claude-code-plugins.git";
      },
      readLocalSourceState: () => "",
    });
    assert.equal(denied.decision, "deny");
    assert.equal(denied.ruleId, "local-partial-source");
    assert.match(denied.reason, /over 32 remotes/);
    assert.equal(probed.length, 32);

    const exact32 = fiftyRemotes.slice(0, 32);
    probed.length = 0;
    const ok32 = evaluateDangerousGitCommand({
      command: "git fetch --all",
      cwd: repoSha1,
      listRemotes: () => exact32,
      readRemoteUrl: (_loc, name) => {
        probed.push(name);
        return "https://github.com/melodic-software/claude-code-plugins.git";
      },
      readLocalSourceState: () => "",
    });
    assert.equal(ok32.decision, "allow");
    assert.equal(probed.length, 32);
  });
});
