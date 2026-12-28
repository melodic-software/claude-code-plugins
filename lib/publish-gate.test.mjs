import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { gzipSync } from "node:zlib";

import { pipelineFile } from "../.github/scripts/lib/pipeline-libraries.mjs";

const GATE = join(dirname(fileURLToPath(import.meta.url)), "publish-gate.mjs");
const {
  DESTINATION,
  ENCODED_CAP,
  HIDDEN,
  MACHINE_PATTERNS,
  OPT_IN,
  SECRET_PATTERNS,
  UNJOINABLE,
  URL_CREDENTIALS,
  WARN_ONLY,
  encodedLeak,
  findMachine,
  findSecret,
  firstHit,
  locateHit,
  normalize,
  publishGate,
  scanLeak,
} = await import(pathToFileURL(GATE).href);

const clean = "# Talk\n\nMerge queues stopped flaky main builds.\n";
const key = `${"gh"}p_${"a".repeat(36)}`;

const wide = (s) => [...s].map((c) => String.fromCodePoint(c.codePointAt(0) + 0xfee0)).join("");
const publicGate = (text, over) => publishGate({ explicit: false, visibility: "PUBLIC", text, ...over });

const b64url = (s) => Buffer.from(s).toString("base64url");
const rs256 = [b64url('{"alg":"RS256","typ":"JWT"}'), b64url('{"sub":"FAKE-not-a-real-token"}'), b64url("FAKE sig\xfb\xff".repeat(8))].join(".");
const hex = (n) => "0123456789abcdef".repeat(8).slice(0, n);
const stamp = `<!-- rv-gen:view-builder-interactive sha256:${hex(64)} -->`;
const credentials = [
  ["R2 key pair", `r2 ${hex(32)} ${hex(64)}`],
  ["R2 key pair", `"accessKeyId": "${hex(32)}"`],
  ["R2 key pair", `secretAccessKey=${hex(64)}`],
  ["Azure client secret", `secret abc8${"Q~"}${"a".repeat(34)}`],
  ["Cloudflare API token", `${"cfut"}_${"A1".repeat(20)}${hex(8)}`],
  ["Cloudflare API token", `${"cfat"}_${"b2".repeat(20)}${hex(8)}`],
  ["Cloudflare API token", `${"cfk"}_${"c3".repeat(20)}${hex(8)}`],
  ["upload token", `${"pgup"}_${"Zz9-".repeat(10)}`],
  ["npm token", `//registry.npmjs.org/:_authToken=${"npm"}_${"Ab1".repeat(12)}`],
  ["Google API key", `key=${"AI"}za${"Fake_-9".repeat(5)}`],
  ["JSON Web Token", `bearer ${b64url('{"alg":"none"}')}.${b64url('{"sub":"FAKE"}')}.${"x".repeat(24)}`],
  ["base64-encoded PEM block", `key: ${Buffer.from(`${"-".repeat(5)}BEGIN FAKE ${"PRIVATE"} KEY${"-".repeat(5)}\nFAKE`).toString("base64")}`],
  ["netrc password", `machine api.example.com login fakeuser pass${"word"} fakepassword1`],
  ["netrc password", `${"def"}ault login fakeuser pass${"word"} fakepassword1`],
  ["netrc password", `  pass${"word"} fakepassword1`],
  ["Docker registry auth", `{"auths":{"r.example.com":{"${"au"}th":"${b64url("fakeuser:fakepass").replace(/[-_]/g, "A")}"}}}`],
  ["Azure storage account key", `DefaultEndpointsProtocol=https;AccountName=fake;Account${"Key"}=${"QUJD".repeat(11)}==`],
  ["Pulumi access token", `PULUMI_ACCESS_TOKEN=${"pul"}-${hex(40)}`],
  ["GitHub token", `${"ghs"}_123456_${Array(3).fill("FAKE-not_a_token".repeat(10)).join(".")}`],
  ["GitHub token", `${"ghs"}_${Array(3).fill("FAKE-not_a_token".repeat(10)).join(".")}`],
  ["GitHub token", `${"ghs"}_${rs256}`],
  ["GitHub token", `${"ghs"}_123456_${rs256}`],
];
const machines = [
  ["home path", "/home/alice/src/app.js"],
  ["home path", "/Users/alice/Desktop/notes.md"],
  ["home path", "C:\\Users\\alice\\repo"],
  ["home path", "C:\\\\Users\\\\alice"],
  ["home path", "/mnt/c/Users/alice/repo"],
  ["home path", "cat /root/.bashrc"],
  ["WSL path", "\\\\wsl.localhost\\Ubuntu"],
  ["scratchpad slug", "projects/-home-alice-worktrees-app/x.jsonl"],
  ["fleet hostname", "ssh melo-desk-001"],
  ["fleet hostname", "on melo-lap-002 today"],
  ["fleet hostname", "from melo-phone-003"],
  ["private hostname", "build.local"],
  ["private hostname", "db.internal:5432"],
  ["private hostname", "nas.lan"],
];

describe("publishGate", () => {
  test("an explicit layer publishes whatever the source", () => {
    const result = publishGate({ explicit: true, visibility: "PRIVATE", text: key });
    assert.equal(result.medium, "artifact");
    assert.equal(result.destination, DESTINATION);
  });
  for (const visibility of ["PRIVATE", "INTERNAL", "UNKNOWN", "", "bogus"]) {
    test(`a ${visibility || "missing"} visibility stays local and names the opt-in`, () => {
      const result = publishGate({ explicit: false, visibility, text: clean });
      assert.equal(result.medium, "file");
      assert.match(result.reason, /not PUBLIC/);
      assert.equal(result.opt_in, OPT_IN);
    });
  }
  for (const visibility of ["PUBLIC", "NONE"]) {
    test(`a ${visibility} source with clean text publishes and names the destination`, () => {
      const result = publishGate({ explicit: false, visibility, text: clean });
      assert.equal(result.medium, "artifact");
      assert.equal(result.destination, DESTINATION);
    });
    test(`a ${visibility} source with a credential stays local without echoing it`, () => {
      const result = publishGate({ explicit: false, visibility, text: `${clean}${key}\n`, subject: "deck" });
      assert.equal(result.medium, "file");
      assert.match(result.reason, /^deck line 4 looks like a GitHub token$/);
      assert.ok(!JSON.stringify(result).includes(key));
    });
  }
  test("a machine path does not keep an artifact local", () => {
    assert.equal(publishGate({ explicit: false, visibility: "PUBLIC", text: "/home/alice/x" }).medium, "artifact");
  });
  test("findSecret reports a label and line, never the match", () => {
    assert.deepEqual(findSecret(`a\n${key}`), ["GitHub token", 2]);
    assert.equal(findSecret(`password = "\${PASSWORD}"`), null);
  });
});

describe("credential patterns", () => {
  test("the publish gate and the pinned request client use identical credential patterns", () => {
    const source = readFileSync(pipelineFile(".github/scripts/github-api-client/github-request-core.mjs"), "utf8");
    const definition = (text) => /const CREDENTIAL_SHAPES = Object\.freeze\((\[[\s\S]*?\])\);/.exec(text)?.[1];
    const shapes = definition(source);
    assert.ok(shapes);
    assert.equal(shapes, definition(readFileSync(GATE, "utf8")));
  });
  for (const [label, line] of credentials) {
    test(`a ${label} sample is caught on its line`, () => {
      assert.deepEqual(findSecret(`clean\n${line}`), [label, 2]);
    });
  }
  test("URL userinfo credentials match URL_CREDENTIALS, placeholders do not", () => {
    const at = "@db.example.com";
    for (const text of [
      `DATABASE_URL=postgres${"://"}fakeuser:${"fake"}pass12${at}/app`,
      `postgres${"://"}admin:${"Pa$$"}w0rd2024xyz${at}/app`,
      `postgres${"://"}admin:${"Xk9#"}qP2${at}/app`,
    ]) {
      assert.ok(URL_CREDENTIALS[1].test(text), text);
      assert.equal(findSecret(text), null, "test fixtures hold connection strings, so the scan of a tree passes them");
    }
    for (const text of [
      `postgres${"://"}user:pass${at}`,
      `postgres${"://"}user:password${at}`,
      `postgres${"://"}<user>:<password>${at}`,
      `postgres${"://"}\${USER}:\${PASSWORD}${at}`,
      `postgres${"://"}user:********${at}`,
    ]) {
      assert.equal(URL_CREDENTIALS[1].test(text), false, text);
    }
  });
  test("a short JWT-like string, a bare AccountKey= and a short netrc password are not credentials", () => {
    for (const text of [`eyJhbGciOi.eyJzdWIiOi.short`, `Account${"Key"}=<key>`, `machine h login u pass${"word"} short`]) {
      assert.equal(findSecret(text), null, text);
    }
  });
  test("a token placeholder and a commit sha are not credentials", () => {
    for (const text of ["ghs_job", "Bearer ghs_lane", "3e7fef0587433cfb07332dbeabf0d79fc0baadf3"]) {
      assert.equal(findSecret(text), null, text);
    }
  });
  test("a comment shaped like the stamp hides no token", () => {
    assert.notEqual(findSecret(`<!-- rv-gen:ghp_${"a".repeat(36)} sha256:${hex(64)} -->`), null);
    assert.notEqual(findSecret(`<!-- rv-gen:sk-ant-${"a".repeat(30)} sha256:${hex(64)} -->`), null);
    assert.equal(findSecret(`<!-- rv-gen:escape-helper-v1 sha256:${hex(64)} --> ${hex(32)}`), null);
  });
  test("the builder stamp's sha256 is not an R2 secret, even beside a 32-hex token", () => {
    assert.equal(findSecret(`${stamp}\n${hex(32)} ${stamp}`), null);
  });
  test("one 64-hex digest alone is not a key pair", () => {
    assert.equal(findSecret(`sha256 ${hex(64)}`), null);
  });
});

describe("machine patterns", () => {
  for (const [label, line] of machines) {
    test(`${JSON.stringify(line)} is a ${label}`, () => {
      assert.deepEqual(findMachine(`clean\n${line}`), [label, 2]);
    });
  }
  for (const line of ["/home/", "src/root/x.js", "https://example.com/Users", "localhost", "example.com", "melo-desk-1"]) {
    test(`${JSON.stringify(line)} is not a machine path or hostname`, () => {
      assert.equal(findMachine(line), null);
    });
  }
});

describe("normalized copy", () => {
  const split = `${"gh"}p_<span>${"a".repeat(18)}</span><b class="x">${"a".repeat(18)}</b>`;
  const numeric = `${"gh"}&#x70;&#95;${"a".repeat(36)}`;
  const [quot, eq, apos, QUOT, Quot] = ["&quot;", "&#61;", "&apos;", "&QUOT;", "&Quot;"];
  test("a credential split by highlighting tags is refused", () => {
    assert.deepEqual(findSecret(`clean\n${split}`), ["GitHub token", 2]);
  });
  test("a credential written with numeric entities is refused", () => {
    assert.deepEqual(findSecret(`clean\n${numeric}`), ["GitHub token", 2]);
  });
  test("a password assignment written with named entities is refused", () => {
    assert.deepEqual(findSecret(`password = ${quot}hunter2hunter2${quot}`), ["password or secret assignment", 1]);
    assert.deepEqual(findSecret(`password${eq}${apos}hunter2hunter2${apos}`), ["password or secret assignment", 1]);
  });
  test("entities are decoded case-insensitively", () => {
    assert.deepEqual(findSecret(`password = ${QUOT}hunter2hunter2${Quot}`), ["password or secret assignment", 1]);
  });
  test("a machine path split by tags or written with entities is caught", () => {
    assert.deepEqual(findMachine("clean\n/home/<b>alice</b>/src"), ["home path", 2]);
    assert.deepEqual(findMachine("clean\n&#x2F;home&#47;alice&#x2f;src"), ["home path", 2]);
    assert.deepEqual(findMachine("clean\nssh melo-&#100;esk-001"), ["fleet hostname", 2]);
  });
  test("a JSON-escaped machine path with doubled backslashes is caught", () => {
    assert.deepEqual(findMachine('clean\n"path": "\\\\\\\\wsl.localhost\\\\Ubuntu"'), ["WSL path", 2]);
    assert.deepEqual(findMachine('clean\n"path": "C:\\\\Users\\\\alice"'), ["home path", 2]);
  });
  test("a code point above U+10FFFF decodes to nothing, rejoining the split token", () => {
    assert.deepEqual(findSecret(`${"gh"}p_${"a".repeat(18)}&#x110000;${"a".repeat(18)}`), ["GitHub token", 1]);
  });
  test("oversized decimal and surrogate entities decode without throwing", () => {
    assert.deepEqual(findSecret(`${"gh"}p_${"a".repeat(18)}&#99999999999999999999;${"a".repeat(18)}`), ["GitHub token", 1]);
    assert.equal(findSecret("&#xD800; plain text"), null);
  });
  test("a double-encoded entity decodes to the fixpoint", () => {
    assert.deepEqual(findSecret(`${"gh"}&amp;#x70;_${"a".repeat(36)}`), ["GitHub token", 1]);
  });
  test("a tag nested in a tag, or written as entities, is removed to the fixpoint", () => {
    assert.deepEqual(findSecret(`${"gh"}p_${"a".repeat(18)}<<b>i>${"a".repeat(18)}`), ["GitHub token", 1]);
    assert.deepEqual(findSecret(`${"gh"}p_${"a".repeat(18)}&lt;i&gt;${"a".repeat(18)}`), ["GitHub token", 1]);
  });
  test("fullwidth lookalikes fold under NFKC", () => {
    assert.deepEqual(findSecret(`${wide("ghp")}_${"a".repeat(36)}`), ["GitHub token", 1]);
  });
  test("zero-width characters and soft hyphens are stripped", () => {
    for (const code of [0x200b, 0x200c, 0x200d, 0x2060, 0xfeff, 0xad]) {
      const mark = String.fromCodePoint(code);
      assert.deepEqual(findSecret(`${"gh"}p_${"a".repeat(18)}${mark}${"a".repeat(18)}`), ["GitHub token", 1], code.toString(16));
    }
  });
  test("a token right after an escaped line break or tab is caught", () => {
    for (const separator of ["\\n", "\\r", "\\t"]) {
      assert.deepEqual(findSecret(`log${separator}${"gh"}p_${"a".repeat(36)}`), ["GitHub token", 1], separator);
    }
  });
  test("a JSON \\uXXXX escape is decoded", () => {
    assert.deepEqual(findSecret(`${"gh"}\\u0070_${"a".repeat(36)}`), ["GitHub token", 1]);
  });
  test("a single backslash before punctuation is folded, as markdown escapes it", () => {
    assert.deepEqual(findSecret(`${"gh"}p\\_${"a".repeat(36)}`), ["GitHub token", 1]);
    assert.deepEqual(findSecret(`${"sk"}\\-ant\\-${"a".repeat(20)}`), ["Anthropic key", 1]);
  });
  test("a backslash before a letter, a slash, a dot or a quote stays", () => {
    assert.equal(normalize("a\\nb \\/home\\/x \\.local \\\"q\\\" \\'q\\'"), "a\\nb \\/home\\/x \\.local \\\"q\\\" \\'q\\'");
  });
  test("a hit on a later line keeps its line number after a tag is stripped", () => {
    assert.deepEqual(findSecret(`a\n<p>b</p>\nc\n${split}`), ["GitHub token", 4]);
  });
  test("an entity that is not in the list stays as written", () => {
    assert.equal(findSecret(`${"gh"}p_&eacute;${"a".repeat(36)}`), null);
  });
  test("text clean both raw and normalized still passes", () => {
    const text = "<p>Merge queues &amp; flaky builds: a &lt;b&gt; tag, 1 &gt; 0.</p>\n<code>a \\\\ b</code>\n";
    assert.equal(findSecret(text), null);
    assert.equal(findMachine(text), null);
    assert.equal(publicGate(text).medium, "artifact");
  });
  test("a hosted page with an escaped credential is refused without echoing it", () => {
    const result = publicGate(split, { medium: "hosted" });
    assert.equal(result.medium, "file");
    assert.ok(!JSON.stringify(result).includes("aaaa"));
  });
});

describe("split lines", () => {
  const broken = `${"gh"}p_${"a".repeat(18)}\n${"a".repeat(18)}`;
  test("a credential with a line break inside it is caught on its first line", () => {
    assert.deepEqual(findSecret(broken), ["GitHub token", 1]);
    assert.deepEqual(findSecret(`clean\n${broken.replace("\n", "\r\n")}\nclean`), ["GitHub token", 2]);
    assert.deepEqual(findSecret(`${"cfut"}_${"A1".repeat(10)}\n${"A1".repeat(10)}${hex(8)}`), ["Cloudflare API token", 1]);
  });
  test("a credential split by a line break and a tag is caught", () => {
    assert.deepEqual(findSecret(`${"gh"}p_<b>${"a".repeat(18)}\n${"a".repeat(18)}</b>`), ["GitHub token", 1]);
  });
  test("a split credential keeps the view local and refuses the host", () => {
    assert.equal(publicGate(broken).medium, "file");
    assert.equal(publicGate(broken, { medium: "hosted" }).medium, "file");
  });
  test("the leak scan blocks a split credential", () => {
    assert.deepEqual(scanLeak(Buffer.from(broken)), { block: "GitHub token", credential: true });
  });
  test("a 32-hex value on one line and a 64-hex value on the next are not a key pair", () => {
    assert.equal(findSecret(`"md5": "${hex(32)}",\n"sha256": "${hex(64)}"`), null);
    assert.equal(findSecret(`${hex(32)}\n ${hex(64)}`), null);
  });
  test("an sk- word ending a line and a word starting the next are not a key", () => {
    assert.equal(findSecret(`see the ${"sk"}-\nprefixed-keys-documentation page`), null);
  });
  const splitAssignment = `"${"pass"}word":\n"${"hunter2".repeat(2)}"`;
  test("an assignment split across two lines keeps the view local and refuses the host", () => {
    assert.deepEqual(findSecret(splitAssignment), [WARN_ONLY, 1]);
    assert.equal(publicGate(splitAssignment).medium, "file");
    assert.equal(publicGate(splitAssignment, { medium: "hosted" }).medium, "file");
  });
  test("the leak scan neither blocks nor warns on an assignment split across two lines", () => {
    assert.deepEqual(scanLeak(Buffer.from(splitAssignment)), {});
    assert.deepEqual(scanLeak(Buffer.from(`+${splitAssignment.replace("\n", "\n+")}`), { diff: true }), {});
  });
  test("only the OpenAI key and the R2 key pair are left out of the gate's pair pass, by labels that exist", () => {
    assert.deepEqual([...UNJOINABLE], ["OpenAI key", "R2 key pair"]);
    const labels = SECRET_PATTERNS.map(([label]) => label);
    for (const label of [WARN_ONLY, ...UNJOINABLE]) assert.ok(labels.includes(label), label);
  });
  test("plain prose with line breaks and a home path split across lines raises nothing", () => {
    const prose = "Merge queues stopped\nflaky builds in /home/\nalice/src today, and /ho\nme/alice/x too.\n";
    assert.equal(findSecret(prose), null);
    assert.equal(findMachine(prose), null);
    assert.equal(publicGate(prose, { medium: "hosted" }).destination, "public");
  });
});

describe("leak scan", () => {
  const value = `"${"hunter2".repeat(2)}"`;
  const plain = `${"sec"}ret = ${value}`;
  test("a plain assignment alone only warns", () => {
    assert.deepEqual(scanLeak(Buffer.from(`${plain} // see [1]`)), { warn: true });
  });
  test("a plain assignment beside an escape normalize() folds blocks, since blanking cannot be trusted there", () => {
    assert.deepEqual(scanLeak(Buffer.from(`${plain} // see \\[1\\]`)), { block: HIDDEN, credential: false });
    assert.deepEqual(scanLeak(Buffer.from(`${plain} // see \\(1\\)`)), { block: HIDDEN, credential: false });
  });
  test("an assignment only the backslash fold shows blocks", () => {
    assert.deepEqual(scanLeak(Buffer.from(`${"pass"}word \\= ${value}`)), { block: HIDDEN, credential: false });
  });
});

describe("prefixed secret assignment", () => {
  const random = ["FAKE", "k9Qz", "2LmX", "w7Rt"].join("");
  const hidden = `myTok&#101;n="Zx9Qw7Lp3Rt5"`;
  const gh = `${"gh"}p_${"aB3dE6fG9hJ2kL5mN8pQ1rS4tU7vW0xY3zA6"}`;
  const names = [`api_${"tok"}en`, `session${"Tok"}en`, `testApi${"Key"}`, `CRM_${"TOK"}EN`, `db_${"pass"}word`, `app.client${"Sec"}ret`];
  const shapes = (name, value) => [`${name} = "${value}"`, `"${name}": "${value}"`, `${name}: '${value}'`, `  ${name}="${value}"`];

  for (const name of names) {
    test(`${name} with a random value is a ${WARN_ONLY}`, () => {
      for (const line of shapes(name, random)) {
        assert.deepEqual(findSecret(`clean\n${line}`), [WARN_ONLY, 2], line);
        assert.deepEqual(scanLeak(Buffer.from(line)), { warn: true }, line);
        assert.equal(publicGate(line).medium, "file", line);
      }
    });
    test(`${name} with a random value blocks when markup or escapes hide it`, () => {
      const escaped = `<td>${name}=&quot;${random}&quot;</td>`;
      assert.deepEqual(scanLeak(Buffer.from(escaped)), { block: HIDDEN, credential: false });
      assert.deepEqual(scanLeak(Buffer.from(`${name} = "${random}" // see \\[1\\]`)), { block: HIDDEN, credential: false });
    });
  }

  test("placeholders, words and low-randomness values after a prefixed name raise nothing", () => {
    for (const value of [
      `\${{ secrets.CRM_TOKEN }}`,
      "$CRM_TOKEN",
      "<your-api-token>",
      "{{ api_token }}",
      `${"gh"}p_${"x".repeat(20)}`,
      "your-session-token-here",
      "your_api_token_here",
      "example-token-value",
      "dummy-api-key-for-tests",
      "REPLACE_ME",
      "changeme123",
      "aaaabbbbccccdddd",
      "0".repeat(8).concat("-0000-0000-0000-", "0".repeat(12)),
    ]) {
      for (const name of names) {
        const text = `${name}: "${value}"`;
        assert.equal(findSecret(text), null, text);
        assert.deepEqual(scanLeak(Buffer.from(text)), {}, text);
        assert.deepEqual(scanLeak(Buffer.from(`+  ${text}\n`), { diff: true }), {}, text);
      }
    }
  });

  test("a patch adding a workflow token from a secret or a placeholder raises nothing", () => {
    const patch = [
      "--- a/.github/workflows/x.yml",
      "+++ b/.github/workflows/x.yml",
      "@@ -1,2 +1,4 @@",
      "     env:",
      `+      GH_${"TOK"}EN: "\${{ secrets.GITHUB_TOKEN }}"`,
      `+      CRM_${"TOK"}EN: "<token>"`,
      `+      NPM_${"TOK"}EN: "your-npm-token"`,
    ].join("\n");
    assert.deepEqual(scanLeak(Buffer.from(patch)), {});
    assert.deepEqual(scanLeak(Buffer.from(patch), { diff: true }), {});
  });

  test("a word ending in a key word, not assigned a quoted value, raises nothing", () => {
    for (const text of [`maxTokens: 4096`, `MAX_${"TOK"}ENS: "${random}"`, `api_${"tok"}en = os.environ["CRM_TOKEN"]`, `${"tok"}enizer: "${random}"`]) {
      assert.equal(findSecret(text), null, text);
    }
  });

  test("an assignment hidden by markup does not hide a later credential or its rotation flag", () => {
    assert.deepEqual(scanLeak(Buffer.from(`${hidden}\n${gh}`)), { block: "GitHub token", credential: true });
    assert.deepEqual(scanLeak(Buffer.from(hidden)), { block: HIDDEN, credential: false });
  });

  test("an assignment hidden by markup does not hide a credential only a later pass finds", () => {
    const wrapped = Buffer.from(`key ${gh} end`).toString("base64");
    assert.deepEqual(scanLeak(Buffer.from(`${hidden}\n${wrapped}`)), { block: "GitHub token", credential: true });
    assert.deepEqual(scanLeak(Buffer.from(`${hidden}\nx\\n${gh}`)), { block: "GitHub token", credential: true });
    assert.deepEqual(scanLeak(Buffer.concat([Buffer.from(`${hidden}\n`), Buffer.from(gh, "utf16le")])), { block: "GitHub token", credential: true });
  });

  test("the assignment pattern refuses the sticky flag its filter cannot honor", () => {
    const [, assignment] = SECRET_PATTERNS.find(([label]) => label === WARN_ONLY);
    assert.throws(() => new assignment.constructor(assignment.source, `${assignment.flags}y`), TypeError);
  });
  test("every plain assignment the bare key words caught still warns, whatever its randomness", () => {
    for (const text of [`${"tok"}en = "aaaaaaaa"`, `my-${"tok"}en: "aaaaaaaa"`, `${"pass"}word: "changeme"`, `"api${"key"}": "${random}"`, `cfg.${"sec"}ret='hunter2hunter2'`]) {
      assert.deepEqual(findSecret(text), [WARN_ONLY, 1], text);
      assert.deepEqual(scanLeak(Buffer.from(text)), { warn: true }, text);
    }
  });

  test("a prefixed assignment before a credential does not hide it", () => {
    const line = `api_${"tok"}en = "${random}"`;
    for (const [label, sample] of credentials) {
      assert.deepEqual(scanLeak(Buffer.from(`${line}\n${sample}`)), { block: label, credential: true }, label);
      if (!/^\s/.test(sample)) assert.deepEqual(scanLeak(Buffer.from(`${line} ${sample}`)), { block: label, credential: true }, label);
    }
  });

  test("a prefixed assignment in UTF-16 text does not hide a credential only its folded copy shows", () => {
    const text = `api_${"tok"}en = "${random}"\n${"gh"}&#112;_${"a".repeat(36)}\n`;
    assert.deepEqual(scanLeak(Buffer.from(text, "utf16le")), { block: "GitHub token", credential: true });
  });
});

describe("leak scan on a carried artifact listing", () => {
  const SMALL = 500;
  const SCALE = 4;
  const MAX_GROWTH = 8;
  const digest = (seed, n) => createHash("sha256").update(seed).digest("hex").slice(0, n);
  const row = (i) => {
    const sha = digest(`sha${i}`, 40);
    return {
      id: 4000000000 + i,
      name: `pr-verify-${10000 + (i % 2500)}-${sha}-pass-${digest(`ref${i}`, 16)}`,
      size_in_bytes: 400 + (i % 900),
      url: `https://api.github.com/repos/o/r/actions/artifacts/${4000000000 + i}`,
      expired: false,
      digest: `sha256:${digest(`digest${i}`, 64)}`,
      created_at: "2026-10-20T10:00:00Z",
      workflow_run: { id: 18000000000 + i, head_branch: `feat/branch-${i % 700}`, head_sha: sha },
    };
  };
  const rows = Array.from({ length: 13600 }, (_, i) => row(i));
  const listing = ({ pretty = false, plant = null, count = rows.length } = {}) => {
    const artifacts = rows.slice(0, count);
    if (plant) artifacts[count >> 1] = { ...artifacts[count >> 1], name: plant };
    return JSON.stringify({ fetchedAt: "2026-11-01T12:00:00+00:00", artifacts }, null, pretty ? 1 : undefined);
  };
  const timed = (text) => {
    const start = performance.now();
    const result = scanLeak(Buffer.from(text));
    return [result, performance.now() - start];
  };

  for (const pretty of [false, true]) {
    const shape = pretty ? "pretty-printed" : "one line";
    test(`a clean listing, ${shape}, scans clean`, () => {
      assert.deepEqual(scanLeak(Buffer.from(listing({ pretty }))), {});
    });
    test(`a clean listing, ${shape}, scans in time linear in its length`, (t) => {
      const small = listing({ pretty, count: SMALL });
      const large = listing({ pretty, count: SMALL * SCALE });
      timed(small);
      const best = [Number.POSITIVE_INFINITY, Number.POSITIVE_INFINITY];
      for (let round = 0; round < 3; round += 1) {
        [small, large].forEach((text, i) => {
          const [result, ms] = timed(text);
          assert.deepEqual(result, {});
          best[i] = Math.min(best[i], ms);
        });
      }
      const growth = best[1] / best[0];
      const measured = `${SCALE}x the artifacts took ${growth.toFixed(1)}x as long (${best.map(Math.round).join(" ms, ")} ms)`;
      t.diagnostic(measured);
      assert.ok(growth < MAX_GROWTH, measured);
    });
    test(`a credential planted mid-listing, ${shape}, still blocks`, () => {
      const aws = `${"AKIA"}${"Q".repeat(16)}`;
      assert.deepEqual(scanLeak(Buffer.from(listing({ pretty, plant: `x ${aws} x` }))), { block: "AWS access key", credential: true });
      assert.deepEqual(scanLeak(Buffer.from(listing({ pretty, plant: `x ${key} x` }))), { block: "GitHub token", credential: true });
      const pair = pretty ? `${hex(32)} ${hex(64)}` : `pr-verify-${hex(32)}`;
      assert.deepEqual(scanLeak(Buffer.from(listing({ pretty, plant: pair }))), { block: "R2 key pair", credential: true });
    });
  }
});

describe("leak scan on UTF-8 bytes", () => {
  const scan = (text) => scanLeak(Buffer.from(text, "utf8"));

  test("a zero-width space inside a credential blocks", () => {
    const hidden = `${key.slice(0, 4)}${String.fromCodePoint(0x200b)}${key.slice(4)}`;
    assert.deepEqual(scan(hidden), { block: "GitHub token", credential: true });
  });

  test("a soft hyphen inside a credential blocks", () => {
    const hidden = `${key.slice(0, 4)}${String.fromCodePoint(0xad)}${key.slice(4)}`;
    assert.deepEqual(scan(hidden), { block: "GitHub token", credential: true });
  });

  test("a fullwidth look-alike credential blocks", () => {
    assert.deepEqual(scan(wide(key)), { block: "GitHub token", credential: true });
  });

  test("a plain assignment earlier in the text does not hide a credential after it", () => {
    const hidden = `${wide("ghp")}_${"a".repeat(36)}`;
    assert.deepEqual(scan(`${"pass"}word = "plaintext"\n${hidden}`), { block: "GitHub token", credential: true });
  });

  test("non-ASCII text beside a plain assignment still only warns", () => {
    const text = `${"pass"}word = "plaintext" # ${String.fromCodePoint(0xe9)} ${String.fromCodePoint(0xff08)}note${String.fromCodePoint(0xff09)} ${String.fromCodePoint(0x200b)}`;
    assert.deepEqual(scan(text), { warn: true });
  });

  test("plain non-ASCII text passes", () => {
    assert.deepEqual(scan(`${String.fromCodePoint(0xe9)} ${wide("note")} ${String.fromCodePoint(0x200b)} ${String.fromCodePoint(0x4e2d, 0x6587)}`), {});
  });

  test("byte patterns still read latin1 where the bytes are not valid UTF-8", () => {
    assert.deepEqual(scanLeak(Buffer.concat([Buffer.from([0xff]), Buffer.from(key), Buffer.from([0xfe])])), { block: "GitHub token", credential: true });
  });
});

describe("leak scan on JSON-escaped text", () => {
  const json = (text) => Buffer.from(JSON.stringify({ text }));
  const anchored = [
    ["AWS access key", `${"AKIA"}${"Q".repeat(16)}`],
    ["GitHub token", key],
    ["OpenAI key", `${"sk"}-${"a1".repeat(12)}`],
    ["Slack token", `${"xox"}b-${"1".repeat(12)}`],
    ["Stripe key", `${"sk"}_live_${"a1".repeat(6)}`],
    ["R2 key pair", `${hex(32)} ${hex(64)}`],
    ["Cloudflare API token", `${"cfut"}_${"A1".repeat(20)}${hex(8)}`],
    ["upload token", `${"pgup"}_${"Zz9-".repeat(10)}`],
    ["npm token", `${"npm"}_${"Ab1".repeat(12)}`],
    ["Google API key", `${"AI"}za${"Fake_-9".repeat(5)}`],
    ["JSON Web Token", `${b64url('{"alg":"none"}')}.${b64url('{"sub":"FAKE"}')}.${"x".repeat(24)}`],
    ["Pulumi access token", `${"pul"}-${hex(40)}`],
    ["netrc password", `machine api.example.com login fakeuser pass${"word"} fakepassword1`],
    ["netrc password", `${"def"}ault login fakeuser pass${"word"} fakepassword1`],
  ];
  for (const [i, [label, sample]] of anchored.entries()) {
    test(`a ${label} (sample ${i + 1}) at the start of a line blocks`, () => {
      assert.deepEqual(scanLeak(json(`intro\n${sample} end`)), { block: label, credential: true });
    });
    test(`a ${label} (sample ${i + 1}) after a tab blocks`, () => {
      assert.deepEqual(scanLeak(json(`intro\t${sample} end`)), { block: label, credential: true });
    });
  }
  test("a token after a carriage return blocks", () => {
    assert.deepEqual(scanLeak(json(`intro\r${key}`)), { block: "GitHub token", credential: true });
    assert.deepEqual(scanLeak(json(`intro\r\n${key}`)), { block: "GitHub token", credential: true });
  });
  test("a token after a space, or at the start of a plain line, still blocks", () => {
    assert.deepEqual(scanLeak(json(`intro ${key}`)), { block: "GitHub token", credential: true });
    assert.deepEqual(scanLeak(Buffer.from(`intro\n${key}`)), { block: "GitHub token", credential: true });
  });
  test("a line break after an escaped backslash still blocks", () => {
    assert.deepEqual(scanLeak(json(`C:\\dir\\\n${key}`)), { block: "GitHub token", credential: true });
  });
  test("escaped backslashes and paths with no credential stay clean", () => {
    assert.deepEqual(scanLeak(json(`C:\\new\\${"tab"}le\\${"rule"}s\n`)), {});
    assert.deepEqual(scanLeak(json(`x\\n${"pass"}word fakepassword1\n`)), {});
  });
  test("escaped text with no credential stays clean, and an escaped assignment raises nothing new", () => {
    assert.deepEqual(scanLeak(json(`${clean}\tindented\r\n`)), {});
    assert.deepEqual(scanLeak(json(`intro\n${"sec"}ret = "${"hunter2".repeat(2)}"\n`)), {});
  });
});

describe("leak scan on base64-wrapped text", () => {
  const seeded = (seed, n) => {
    const out = [];
    for (let block = createHash("sha256").update(seed).digest(); out.length * 32 < n; block = createHash("sha256").update(block).digest()) out.push(block);
    return Buffer.concat(out).subarray(0, n);
  };
  const token = `${"gh"}p_${seeded("ghp body", 18).toString("hex")}`;
  const anthropic = `${"sk"}-ant-${seeded("ant body", 10).toString("hex")}`;
  const b64 = (s) => Buffer.from(s).toString("base64");
  const blocked = { block: "GitHub token", credential: true };

  test("a base64-wrapped token blocks, in either alphabet and after a stray alphabet character", () => {
    assert.deepEqual(scanLeak(Buffer.from(`{"header": "${b64(`user:${token}`)}"}\n`)), blocked);
    const url = Buffer.from(`??~${token}`).toString("base64url");
    assert.match(url, /[-_]/);
    assert.deepEqual(scanLeak(Buffer.from(`header ${url}\n`)), blocked);
    assert.deepEqual(scanLeak(Buffer.from(`+${b64(`x-${token}`)}\n`), { diff: true }), blocked);
    assert.deepEqual(scanLeak(Buffer.from(`/${b64(token)}`)), blocked);
  });

  test("the shortest shape, an Anthropic key of 27 bytes, blocks in a 36-character run", () => {
    assert.equal(anthropic.length, 27);
    assert.equal(b64(anthropic).length, 36);
    assert.deepEqual(scanLeak(Buffer.from(b64(anthropic))), { block: "Anthropic key", credential: true });
  });

  test("a double-encoded token blocks at depth 2 and passes at depth 1", () => {
    const twice = b64(b64(token));
    assert.deepEqual(scanLeak(Buffer.from(`data: ${twice}\n`)), blocked);
    assert.equal(encodedLeak(twice, { depth: 1 }), null);
    assert.equal(encodedLeak(b64(twice)), null, "a third layer is past the depth");
  });

  test("the hit names the line the run sits on", () => {
    assert.deepEqual(locateHit(Buffer.from(`one\ntwo\n"${b64(token)}"\n`), "GitHub token"), { line: 3 });
  });

  test("a token beside emoji and accented text blocks", () => {
    const text = `## \u{1F50D} Review — résumé naïve café \u{1F680}\u{1F680}\u{1F680}\n\n${token}\n`;
    assert.deepEqual(scanLeak(Buffer.from(`body: ${b64(text)}\n`)), blocked);
  });

  const cjk = `x日本語のレビューと結果を読む。Рецензия кода\n${token}\n`;
  test("a token beside CJK and Cyrillic text blocks, with the probe ending mid-character", () => {
    const probe = Buffer.from(cjk).subarray(0, 66);
    assert.throws(() => new TextDecoder("utf-8", { fatal: true }).decode(probe), "the probe cuts a character");
    assert.deepEqual(scanLeak(Buffer.from(`body: ${b64(cjk)}\n`)), blocked);
    assert.deepEqual(scanLeak(Buffer.from(`body: ${Buffer.from(cjk).toString("base64url")}\n`)), blocked);
  });

  test("random, PNG and gzip base64 runs pass", () => {
    const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), seeded("png", 4096)]);
    const gzip = gzipSync(Buffer.from(`${"lorem ipsum dolor ".repeat(200)}${token}`));
    for (const blob of [seeded("random", 6000), png, gzip, gzipSync(Buffer.from(cjk.repeat(50)))]) {
      for (const encoded of [blob.toString("base64"), blob.toString("base64url")]) {
        assert.deepEqual(scanLeak(Buffer.from(`{"image": "${encoded}"}\n`)), {});
      }
    }
  });

  test("encoded text with no credential shape passes", () => {
    assert.deepEqual(scanLeak(Buffer.from(`${b64("a plain sentence with nothing secret in it at all")}\n${b64(b64(clean))}\n`)), {});
  });

  test("decoding stops at the cap: a token past it is missed, before it caught", () => {
    const filler = b64("x".repeat(3000));
    assert.equal(encodedLeak(`${filler}\n${b64(token)}`, { cap: 1000 }), null);
    assert.equal(encodedLeak(`${b64(token)}\n${filler}`, { cap: 1000 }), "GitHub token");
  });

  test("a large printable input decodes no more than the cap", () => {
    const big = b64("lorem ipsum ".repeat(Math.ceil(ENCODED_CAP / 12)));
    assert.equal(encodedLeak(`${big}\n${b64(token)}`), null, "the token sits past the cap");
  });

  test("a large binary run costs only its probe, so a token after it still blocks", () => {
    const image = seeded("large", ENCODED_CAP * 2).toString("base64");
    assert.deepEqual(scanLeak(Buffer.from(`{"image": "${image}"}\n${b64(token)}\n`)), blocked);
  });
});

describe("fold corpus", () => {
  const NAMED = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " " };
  const legacy = (text) =>
    text
      .replace(/<[^<>]*>/g, "")
      .replace(/&(?:#x([0-9a-f]+)|#(\d+)|(amp|lt|gt|quot|apos|nbsp));/gi, (_, hex, dec, name) => {
        if (name) return NAMED[name.toLowerCase()];
        const n = hex ? Number.parseInt(hex, 16) : Number.parseInt(dec, 10);
        return Number.isFinite(n) && n <= 0x10ffff ? String.fromCodePoint(n) : "";
      })
      .replace(/\\\\/g, "\\");
  const read = (name) => readFileSync(join(dirname(GATE), "fixtures", "publish-gate", name), "utf8");
  const shapes = read("fold-shapes.txt");
  const witnesses = read("fold-witnesses.txt");
  const corpus = [["fold-shapes.txt", shapes], ["fold-witnesses.txt", witnesses]];
  test("every shape line still folds differently under normalize and the earlier fold", () => {
    const lines = shapes.split("\n").filter(Boolean);
    assert.ok(lines.length > 0);
    assert.deepEqual(lines.filter((line) => normalize(line) === legacy(line)), []);
  });
  test("every corpus line the earlier fold passes still passes", () => {
    const added = [];
    for (const [name, text] of corpus) {
      for (const [scan, patterns] of [["findSecret", SECRET_PATTERNS], ["findMachine", MACHINE_PATTERNS]]) {
        const hit = firstHit(patterns, text);
        if (hit && !firstHit(patterns, text, legacy)) added.push(`${name}:${hit[1]} ${scan} ${hit[0]}`);
      }
    }
    assert.deepEqual(added, []);
  });
  test("the corpus passes line by line and still passes with lines joined", () => {
    const lines = witnesses.split("\n");
    for (const label of UNJOINABLE) {
      const [, re] = SECRET_PATTERNS.find(([l]) => l === label);
      assert.ok(lines.slice(1).some((line, i) => re.test(lines[i] + line)), `no witness pair joins into ${label}`);
    }
    const added = [];
    for (const [name, text] of corpus) {
      assert.equal(firstHit(SECRET_PATTERNS, text), null, `${name}: a line hit keeps the pair pass from running`);
      const hit = findSecret(text);
      if (hit) added.push(`${name}:${hit[1]} findSecret ${hit[0]}`);
    }
    assert.deepEqual(added, []);
  });
});

describe("hosted", () => {
  const hosted = (over) => publicGate(`${stamp}\n${clean}`, { medium: "hosted", ...over });
  test("a public, clean, stamped page goes to the public host", () => {
    assert.deepEqual(hosted({}), {
      medium: "hosted",
      destination: "public",
      reason: "public repository and nothing credential-, path- or host-shaped in the content",
    });
    assert.equal(hosted({ visibility: "NONE" }).destination, "public");
  });
  for (const explicit of [false, true]) {
    for (const visibility of ["PRIVATE", "INTERNAL", "UNKNOWN", "", "bogus"]) {
      test(`explicit=${explicit} and a ${visibility || "missing"} repository go private`, () => {
        const result = hosted({ explicit, visibility });
        assert.equal(result.medium, "hosted");
        assert.equal(result.destination, "private");
        assert.match(result.reason, /not PUBLIC/);
      });
    }
    test(`explicit=${explicit} and a credential refuse the host, naming only label and line`, () => {
      const result = hosted({ explicit, text: `${clean}${key}\n`, subject: "page" });
      assert.deepEqual(result, { medium: "file", reason: "page line 4 looks like a GitHub token; a hosted page is refused" });
    });
    test(`explicit=${explicit} and a machine path go private`, () => {
      const result = hosted({ explicit, text: `${clean}/home/alice/x\n` });
      assert.deepEqual(result, { medium: "hosted", destination: "private", reason: "content line 4 names a home path" });
    });
  }
  test("a private request stays private and nothing raises it", () => {
    assert.equal(hosted({ requested: "private" }).destination, "private");
    assert.equal(hosted({ requested: "bogus" }).destination, "private");
  });
  test("a credential refuses even a private request", () => {
    assert.equal(hosted({ requested: "private", text: key }).medium, "file");
  });
});

describe("CLI", () => {
  const run = (args, input = clean) => spawnSync(process.execPath, [GATE, ...args], { input, encoding: "utf8" });
  test("reads the text on stdin and upper-cases the visibility", () => {
    assert.equal(JSON.parse(run(["public"]).stdout).medium, "artifact");
    assert.equal(JSON.parse(run(["none"]).stdout).medium, "artifact");
    assert.equal(JSON.parse(run(["private"]).stdout).medium, "file");
    assert.equal(JSON.parse(run(["private", "--explicit"]).stdout).medium, "artifact");
    assert.match(JSON.parse(run(["public", "--subject", "deck"], key).stdout).reason, /^deck line 1/);
  });
  test("--medium hosted runs the hosted checks, explicit or not", () => {
    assert.equal(JSON.parse(run(["public", "--medium", "hosted"]).stdout).destination, "public");
    assert.equal(JSON.parse(run(["private", "--explicit", "--medium", "hosted"]).stdout).destination, "private");
    assert.equal(JSON.parse(run(["public", "--medium", "hosted", "--visibility", "private"]).stdout).destination, "private");
    assert.equal(JSON.parse(run(["public", "--explicit", "--medium", "hosted"], key).stdout).medium, "file");
  });
  test("refuses a missing visibility or an unknown flag", () => {
    assert.equal(run([]).status, 2);
    assert.equal(run(["--explicit"]).status, 2);
    assert.equal(run(["PUBLIC", "--force"]).status, 2);
    assert.equal(run(["PUBLIC", "--subject"]).status, 2);
    assert.equal(run(["PUBLIC", "--medium", "file"]).status, 2);
    assert.equal(run(["PUBLIC", "--visibility", "public"]).status, 2);
    assert.equal(run(["PUBLIC", "--medium", "hosted", "--visibility", "open"]).status, 2);
  });
});
