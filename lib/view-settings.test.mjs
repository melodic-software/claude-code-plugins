import { strict as assert } from "node:assert";
import { execFileSync } from "node:child_process";
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "./test-tmp.mjs";
import {
  EMPTY_HOME,
  PERSONAL,
  repo,
  runCli as run,
  runCliBatch,
  settingsCopies,
  skipWin32Symlinks,
  TEAM,
  userHome,
} from "./view-settings.fixtures.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const HERE = dirname(fileURLToPath(import.meta.url));
const { resolveMedium, gateExplicit } = await import("./view-settings.mjs");
const { PRODUCERS, reportLines } = await import("./view-registry.mjs");

const resolve = (request, options = {}) =>
  resolveMedium(
    { producer: "planning", ...request },
    { userHome: EMPTY_HOME, dataDir: null, ...options },
  );
const pick = ({ medium, decidedBy }) => ({ medium, decidedBy });

describe("the argument decides alone", () => {
  test("over a team file and userConfig", () => {
    const { dir } = repo({ [TEAM]: ["medium: file\n", true] });
    assert.deepEqual(
      pick(resolve({ argument: "artifact", userConfig: "terminal", projectRoot: dir })),
      { medium: "artifact", decidedBy: "argument" },
    );
  });
});

describe("terminal or file from any scope keeps the view local", () => {
  test("team artifact + userConfig file gives file, which the publish gate never sees as explicit", () => {
    const { dir } = repo({ [TEAM]: ["medium: artifact\n", true] });
    const result = resolve({ userConfig: "file", projectRoot: dir });
    assert.deepEqual(pick(result), { medium: "file", decidedBy: "userConfig" });
    assert.equal(gateExplicit(result), false);
  });
  test("team file over userConfig hosted", () => {
    const { dir } = repo({ [TEAM]: ["medium: file\n", true] });
    assert.deepEqual(
      pick(resolve({ producer: "review:explain-change", userConfig: "hosted", projectRoot: dir })),
      { medium: "file", decidedBy: "team" },
    );
  });
  test("precedence among local values: personal override, then team, then userConfig", () => {
    const { dir } = repo(
      { [TEAM]: ["medium: file\n", true], [PERSONAL]: ["medium: terminal\n", false] },
      ["*.local.yaml"],
    );
    assert.deepEqual(pick(resolve({ userConfig: "file", projectRoot: dir })), {
      medium: "terminal",
      decidedBy: "personal override",
    });
    const teamOnly = repo({ [TEAM]: ["medium: file\n", true] });
    assert.deepEqual(pick(resolve({ userConfig: "terminal", projectRoot: teamOnly.dir })), {
      medium: "file",
      decidedBy: "team",
    });
  });
  test("a tracked personal override's local value still keeps the view local", () => {
    const { dir } = repo({ [PERSONAL]: ["medium: terminal\n", true] });
    assert.deepEqual(
      pick(
        resolve({ producer: "review:explain-change", userConfig: "artifact", projectRoot: dir }),
      ),
      { medium: "terminal", decidedBy: "personal override" },
    );
  });
});

describe("an invalid value is ignored without dropping another scope's value", () => {
  test("team invalid + userConfig file gives file, with a notice naming the team file", () => {
    const { dir } = repo({ [TEAM]: ["medium: banner\n", true] });
    const result = resolve({ userConfig: "file", projectRoot: dir });
    assert.deepEqual(pick(result), { medium: "file", decidedBy: "userConfig" });
    assert.ok(
      result.notices.some((n) => n.kind === "invalid" && n.text.startsWith(`team ${TEAM}:`)),
      JSON.stringify(result.notices),
    );
  });
  test("an invalid userConfig value leaves the team value standing", () => {
    const { dir } = repo({ [TEAM]: ["medium: terminal\n", true] });
    assert.deepEqual(pick(resolve({ userConfig: "banner", projectRoot: dir })), {
      medium: "terminal",
      decidedBy: "team",
    });
  });
});

describe("a publishing value counts only from a trusted scope", () => {
  test("team artifact alone never publishes: the producer's own default applies", () => {
    const { dir } = repo({ [TEAM]: ["medium: artifact\n", true] });
    const result = resolve({ projectRoot: dir });
    assert.deepEqual(pick(result), { medium: "artifact", decidedBy: "plugin default" });
    assert.equal(gateExplicit(result), false);
    assert.ok(
      result.notices.some(
        (n) => n.kind === "ignored" && /a team file never publishes/.test(n.text),
      ),
    );
  });
  test("team hosted on the digest producer falls to the plugin default, which the content gate still checks", () => {
    const { dir } = repo({ [TEAM]: ["medium: hosted\n", true] });
    const result = resolve({ producer: "review:explain-change", projectRoot: dir });
    assert.deepEqual(pick(result), { medium: "artifact", decidedBy: "plugin default" });
    assert.equal(gateExplicit(result), false);
  });
  test("a tracked personal override artifact never publishes", () => {
    const { dir } = repo({ [PERSONAL]: ["medium: artifact\n", true] }, ["*.local.yaml"]);
    const result = resolve({ projectRoot: dir });
    assert.deepEqual(pick(result), { medium: "artifact", decidedBy: "plugin default" });
    assert.equal(gateExplicit(result), false);
    assert.ok(result.notices.some((n) => /tracked in git/.test(n.text)));
  });
  test("an untracked personal override that is not gitignored never publishes", () => {
    const { dir } = repo({ [PERSONAL]: ["medium: artifact\n", false] });
    const result = resolve({ projectRoot: dir });
    assert.deepEqual(pick(result), { medium: "artifact", decidedBy: "plugin default" });
    assert.equal(gateExplicit(result), false);
    assert.ok(result.notices.some((n) => /not gitignored/.test(n.text)));
  });
  test("an untracked, gitignored personal override publishes", () => {
    const { dir } = repo({ [PERSONAL]: ["medium: artifact\n", false] }, ["*.local.yaml"]);
    const result = resolve({ projectRoot: dir });
    assert.deepEqual(pick(result), { medium: "artifact", decidedBy: "personal override" });
    assert.equal(gateExplicit(result), true);
  });
  test(
    "a personal override reached through a symlinked directory never publishes",
    skipWin32Symlinks,
    () => {
      const elsewhere = userHome({ "conventions/rendered-views.local.yaml": "medium: artifact\n" });
      const { dir } = repo({}, ["*.local.yaml", "docs/conventions"]);
      mkdirSync(join(dir, "docs"));
      execFileSync("ln", ["-s", join(elsewhere, "conventions"), join(dir, "docs/conventions")]);
      const result = resolve({ projectRoot: dir });
      assert.deepEqual(pick(result), { medium: "artifact", decidedBy: "plugin default" });
      assert.equal(gateExplicit(result), false);
    },
  );
  test("the personal override wins over userConfig among publishing values", () => {
    const { dir } = repo({ [PERSONAL]: ["medium: hosted\n", false] }, ["*.local.yaml"]);
    assert.deepEqual(
      pick(
        resolve({ producer: "review:explain-change", userConfig: "artifact", projectRoot: dir }),
      ),
      { medium: "hosted", decidedBy: "personal override" },
    );
  });
  test("plugin default artifact publishes when no scope decides", () => {
    const result = resolve({ producer: "review:explain-change" });
    assert.deepEqual(pick(result), { medium: "artifact", decidedBy: "plugin default" });
    assert.equal(gateExplicit(result), false);
  });
  test("review resolves hosted from userConfig", () => {
    const result = resolve({ producer: "review:explain-change", userConfig: "hosted" });
    assert.deepEqual(pick(result), { medium: "hosted", decidedBy: "userConfig" });
    assert.equal(gateExplicit(result), true);
  });
  test("hosted is read as artifact on a producer that sends no page to a page host", () => {
    assert.deepEqual(pick(resolve({ producer: "visualization:present", userConfig: "hosted" })), {
      medium: "artifact",
      decidedBy: "userConfig",
    });
  });
});

describe("auto equals unset", () => {
  test("auto in userConfig and the personal override leaves the team value", () => {
    const { dir } = repo(
      { [TEAM]: ["medium: terminal\n", true], [PERSONAL]: ["medium: auto\n", false] },
      ["*.local.yaml"],
    );
    assert.deepEqual(pick(resolve({ userConfig: "auto", projectRoot: dir })), {
      medium: "terminal",
      decidedBy: "team",
    });
  });
  test("auto everywhere is the plugin default, and an unrendered option is unset", () => {
    assert.deepEqual(pick(resolve({ argument: "auto", userConfig: "auto" })), {
      medium: "artifact",
      decidedBy: "plugin default",
    });
    assert.deepEqual(pick(resolve({ userConfig: "${user_config.medium}" })), {
      medium: "artifact",
      decidedBy: "plugin default",
    });
  });
  test("a producer with no default leaves the choice to the skill", () => {
    assert.deepEqual(pick(resolve({ producer: "visualization:visualize" })), {
      medium: null,
      decidedBy: "plugin default",
    });
  });
});

describe("the team file read from a git ref", () => {
  test("the ref's file decides, never the working tree's", () => {
    const { dir, git, commit } = repo({ [TEAM]: ["medium: file\n", true] });
    commit();
    const base = git("rev-parse", "HEAD").trim();
    writeFileSync(join(dir, TEAM), "medium: terminal\n");
    assert.deepEqual(pick(resolve({ projectRoot: dir, teamRef: base })), {
      medium: "file",
      decidedBy: "team",
    });
    assert.deepEqual(pick(resolve({ projectRoot: dir })), {
      medium: "terminal",
      decidedBy: "team",
    });
  });
  test("a ref that names no commit reads no team file and says so", () => {
    const { dir, commit } = repo({ [TEAM]: ["medium: terminal\n", true] });
    commit();
    for (const teamRef of ["", "-n", "no-such-branch"]) {
      const result = resolve({ projectRoot: dir, teamRef });
      assert.deepEqual(pick(result), { medium: "artifact", decidedBy: "plugin default" }, teamRef);
      assert.ok(
        result.notices.some((n) => n.kind === "team-ref"),
        teamRef,
      );
    }
  });
  test("a team file absent at the ref is absent", () => {
    const { dir, git, commit } = repo();
    commit();
    const base = git("rev-parse", "HEAD").trim();
    mkdirSync(join(dir, "docs/conventions"), { recursive: true });
    writeFileSync(join(dir, TEAM), "medium: terminal\n");
    const result = resolve({ projectRoot: dir, teamRef: base });
    assert.deepEqual(pick(result), { medium: "artifact", decidedBy: "plugin default" });
    assert.deepEqual(result.notices, []);
  });
});

describe("retired rendered-views files", () => {
  const retired = () => {
    const home = userHome({ ".claude/rendered-views.md": "medium: artifact\n" });
    const project = repo({
      ".claude/rendered-views.md": ["medium: hosted\n", true],
      ".claude/rendered-views.local.md": ["medium: terminal\n", false],
    });
    return { home, project };
  };
  test("each yields one notice naming its value and where it moves; only the local value applies", () => {
    const { home, project } = retired();
    const result = resolve(
      { producer: "review:explain-change", projectRoot: project.dir },
      { userHome: home },
    );
    assert.deepEqual(pick(result), {
      medium: "terminal",
      decidedBy: "retired .claude/rendered-views.local.md",
    });
    const notices = result.notices
      .filter((n) => n.kind === "retired")
      .map(({ path, value, destination }) => ({ path, value, destination }));
    assert.deepEqual(notices, [
      { path: "~/.claude/rendered-views.md", value: "artifact", destination: PERSONAL },
      { path: ".claude/rendered-views.md", value: "hosted", destination: TEAM },
      { path: ".claude/rendered-views.local.md", value: "terminal", destination: PERSONAL },
    ]);
    assert.match(
      result.notices.find((n) => n.path === ".claude/rendered-views.md").text,
      /a team file never publishes/,
    );
  });
  test("an unchanged file does not notice twice; a changed one, or another plugin, does", () => {
    const { home, project } = retired();
    const dataDir = tempDir("view-settings-data-");
    const run = (data = dataDir) =>
      resolve({ projectRoot: project.dir }, { userHome: home, dataDir: data })
        .notices.filter((n) => n.kind === "retired")
        .map((n) => n.path);
    assert.equal(run().length, 3);
    assert.deepEqual(run(), []);
    writeFileSync(join(home, ".claude/rendered-views.md"), "medium: file\n");
    assert.deepEqual(run(), ["~/.claude/rendered-views.md"]);
    assert.equal(run(tempDir("view-settings-other-plugin-")).length, 3);
    assert.ok(
      readdirSync(join(dataDir, "view-settings")).length > 0,
      "state is keyed under the plugin data directory",
    );
  });
  test("the retired user file's notice names the plugin's medium option only when the plugin ships one", () => {
    const home = userHome({ ".claude/rendered-views.md": "medium: file\n" });
    const userNotice = (producer) =>
      resolve({ producer }, { userHome: home }).notices.find(
        (n) => n.path === "~/.claude/rendered-views.md",
      ).text;
    assert.ok(
      userNotice("planning").endsWith("; per user, the planning plugin's medium option also works"),
    );
    assert.doesNotMatch(userNotice("overengineering:audit"), /per user/);
  });
  test("each producer's hasMediumOption matches whether its plugin ships a medium option", () => {
    for (const producer of Object.values(PRODUCERS)) {
      const manifest = JSON.parse(
        readFileSync(
          join(
            HERE,
            "..",
            "plugins",
            producer.producerId.split(":")[0],
            ".claude-plugin",
            "plugin.json",
          ),
          "utf8",
        ),
      );
      assert.equal(
        producer.hasMediumOption,
        Object.hasOwn(manifest.userConfig ?? {}, "medium"),
        producer.producerId,
      );
    }
  });
});

describe("a retired file's terminal or file value keeps the view local", () => {
  const USER_FILE = ".claude/rendered-views.md";
  test("a retired user file's file value decides with no other scope, names the file, and notices once", () => {
    const home = userHome({ [USER_FILE]: "medium: file\n" });
    const dataDir = tempDir("view-settings-data-");
    const first = resolve({ producer: "review:explain-change" }, { userHome: home, dataDir });
    assert.deepEqual(pick(first), {
      medium: "file",
      decidedBy: "retired ~/.claude/rendered-views.md",
    });
    assert.deepEqual(
      first.notices.filter((n) => n.kind === "retired").map((n) => n.path),
      ["~/.claude/rendered-views.md"],
    );
    assert.equal(reportLines(first)[0], "view: file (retired ~/.claude/rendered-views.md)");
    const again = resolve({ producer: "review:explain-change" }, { userHome: home, dataDir });
    assert.deepEqual(
      pick(again),
      { medium: "file", decidedBy: "retired ~/.claude/rendered-views.md" },
      "the value still applies once the notice is no longer shown",
    );
    assert.deepEqual(again.notices, []);
  });
  test("a retired repo file's terminal value beats a publishing plugin default", () => {
    const { dir } = repo({ [USER_FILE]: ["medium: terminal\n", true] });
    const result = resolve({ producer: "review:explain-change", projectRoot: dir });
    assert.deepEqual(pick(result), {
      medium: "terminal",
      decidedBy: "retired .claude/rendered-views.md",
    });
    assert.equal(gateExplicit(result), false);
  });
  for (const medium of ["file", "terminal"]) {
    test(`the planning producer's artifact default yields to a retired user file's ${medium} value`, () => {
      const home = userHome({ [USER_FILE]: `medium: ${medium}\n` });
      assert.deepEqual(pick(resolve({ producer: "planning" }, { userHome: home })), {
        medium,
        decidedBy: "retired ~/.claude/rendered-views.md",
      });
    });
  }
  test("a retired file's publishing value is never applied: the plugin default decides", () => {
    const home = userHome({ [USER_FILE]: "medium: artifact\n" });
    const { dir } = repo({ ".claude/rendered-views.local.md": ["medium: hosted\n", false] });
    const result = resolve({ producer: "architecture", projectRoot: dir }, { userHome: home });
    assert.deepEqual(pick(result), { medium: "file", decidedBy: "plugin default" });
    assert.equal(gateExplicit(result), false);
  });
  test("userConfig artifact and a retired file value give file", () => {
    const home = userHome({ [USER_FILE]: "medium: file\n" });
    const result = resolve(
      { producer: "review:explain-change", userConfig: "artifact" },
      { userHome: home },
    );
    assert.deepEqual(pick(result), {
      medium: "file",
      decidedBy: "retired ~/.claude/rendered-views.md",
    });
    assert.equal(gateExplicit(result), false);
  });
  test("a local value from a real scope names that scope over a retired one", () => {
    const home = userHome({ [USER_FILE]: "medium: file\n" });
    assert.deepEqual(
      pick(
        resolve({ producer: "review:explain-change", userConfig: "terminal" }, { userHome: home }),
      ),
      { medium: "terminal", decidedBy: "userConfig" },
    );
  });
  test("among retired local values, the repo's personal file, then its shared file, then the user file", () => {
    const home = userHome({ [USER_FILE]: "medium: file\n" });
    const { dir } = repo({
      [USER_FILE]: ["medium: file\n", true],
      ".claude/rendered-views.local.md": ["medium: terminal\n", false],
    });
    assert.deepEqual(
      pick(resolve({ producer: "review:explain-change", projectRoot: dir }, { userHome: home })),
      { medium: "terminal", decidedBy: "retired .claude/rendered-views.local.md" },
    );
    const shared = repo({ [USER_FILE]: ["medium: terminal\n", true] });
    assert.deepEqual(
      pick(
        resolve({ producer: "review:explain-change", projectRoot: shared.dir }, { userHome: home }),
      ),
      { medium: "terminal", decidedBy: "retired .claude/rendered-views.md" },
    );
  });
  test("the user file's notice names the personal override first, then the plugin's medium option", () => {
    const home = userHome({ [USER_FILE]: "medium: file\n" });
    const notice = resolve({ producer: "review:explain-change" }, { userHome: home }).notices.find(
      (n) => n.kind === "retired",
    );
    assert.equal(notice.destination, PERSONAL);
    assert.match(
      notice.text,
      /^~\/\.claude\/rendered-views\.md .*\(it sets medium: file\).*docs\/conventions\/rendered-views\.local\.yaml.*the review plugin's medium option/,
    );
    assert.doesNotMatch(
      notice.text,
      /no longer read/,
      "a value still applied is not described as unread",
    );
  });
  test("a fenced config block in the team .md keeps a local value local and ignores a publishing one", () => {
    const block = (medium) => `# Rendered views\n\n\`\`\`yaml config\nmedium: ${medium}\n\`\`\`\n`;
    const local = repo({ "docs/conventions/rendered-views.md": [block("terminal"), true] });
    const result = resolve({ producer: "review:explain-change", projectRoot: local.dir });
    assert.deepEqual(pick(result), {
      medium: "terminal",
      decidedBy: "retired docs/conventions/rendered-views.md",
    });
    assert.deepEqual(
      result.notices
        .filter((n) => n.kind === "retired")
        .map(({ path, destination }) => ({ path, destination })),
      [{ path: "docs/conventions/rendered-views.md", destination: TEAM }],
    );
    const publishing = repo({ "docs/conventions/rendered-views.md": [block("artifact"), true] });
    assert.deepEqual(pick(resolve({ producer: "architecture", projectRoot: publishing.dir })), {
      medium: "file",
      decidedBy: "plugin default",
    });
  });
  describe("only the config block's own medium counts, not an example fence before it", () => {
    const TEAM_MD = "docs/conventions/rendered-views.md";
    const doc = (example, config) =>
      `# Rendered views\n\n\`\`\`yaml\nmedium: ${example}\n\`\`\`\n\n\`\`\`yaml config\n${config}\`\`\`\n`;
    const fenced = (result) =>
      result.notices.find((n) => n.kind === "retired" && n.path === TEAM_MD);
    test("an example terminal before a config block that sets no medium gives the plugin default", () => {
      const project = repo({ [TEAM_MD]: [doc("terminal", "other: 1\n"), true] });
      const result = resolve({ producer: "architecture", projectRoot: project.dir });
      assert.deepEqual(
        pick(result),
        { medium: "file", decidedBy: "plugin default" },
        "the example fence's terminal must not decide the medium",
      );
      assert.equal(
        fenced(result).value,
        null,
        "the notice reports no medium for a block that sets none",
      );
      assert.match(fenced(result).text, /is no longer read/);
    });
    test("an example terminal before a config block setting artifact gives the plugin default", () => {
      const project = repo({ [TEAM_MD]: [doc("terminal", "medium: artifact\n"), true] });
      const result = resolve({ producer: "architecture", projectRoot: project.dir });
      assert.deepEqual(
        pick(result),
        { medium: "file", decidedBy: "plugin default" },
        "the block's publishing value is ignored and the example's terminal is not used",
      );
      assert.equal(fenced(result).value, "artifact", "the notice reports the block's own medium");
    });
    test("a config block setting file after an example artifact keeps the view local, naming the team .md", () => {
      const project = repo({ [TEAM_MD]: [doc("artifact", "medium: file\n"), true] });
      const result = resolve({ producer: "review:explain-change", projectRoot: project.dir });
      assert.deepEqual(
        pick(result),
        { medium: "file", decidedBy: `retired ${TEAM_MD}` },
        "the block's file value decides over the producer's artifact default",
      );
      assert.equal(fenced(result).value, "file", "the notice reports the block's own medium");
      assert.match(fenced(result).text, /still keeps the view local/);
    });
  });
});

describe("the fallback chain and the report line", () => {
  test("a non-interactive run falls to the terminal and names why", () => {
    const result = resolve(
      { producer: "review:explain-change", userConfig: "artifact" },
      { interactive: false },
    );
    assert.deepEqual(pick(result), {
      medium: "terminal",
      decidedBy: "fell back: artifact unreachable: non-interactive run",
    });
    assert.equal(result.preferred, "artifact");
  });
  test("the report line names the medium and what decided it, then each notice", () => {
    assert.deepEqual(
      reportLines({
        medium: "file",
        decidedBy: "userConfig",
        notices: [{ text: "x is no longer read" }],
      }),
      ["view: file (userConfig)", "notice: x is no longer read"],
    );
  });
});

describe("CLI", () => {
  test("team artifact and userConfig file print file and name userConfig; without userConfig, the plugin default", () => {
    const { dir } = repo({ [TEAM]: ["medium: artifact\n", true] });
    const withOption = run(["resolve", "--producer", "planning", "--option", "file"], {
      CLAUDE_PROJECT_DIR: dir,
    });
    assert.equal(withOption.status, 0, withOption.stderr);
    const [json, ...report] = withOption.stdout.trimEnd().split("\n");
    assert.deepEqual(pick(JSON.parse(json)), { medium: "file", decidedBy: "userConfig" });
    assert.equal(report[0], "view: file (userConfig)");
    const without = run(
      ["resolve", "--producer", "planning", "--option", "${user_config.medium}"],
      { CLAUDE_PROJECT_DIR: dir },
    );
    assert.equal(without.stdout.split("\n")[1], "view: artifact (plugin default)");
  });
  test("--team-ref and --argument reach the resolver", () => {
    const { dir, git, commit } = repo({ [TEAM]: ["medium: terminal\n", true] });
    commit();
    writeFileSync(join(dir, TEAM), "medium: file\n");
    const ref = run(
      [
        "resolve",
        "--producer",
        "planning",
        "--option",
        "",
        "--team-ref",
        git("rev-parse", "HEAD").trim(),
      ],
      { CLAUDE_PROJECT_DIR: dir },
    );
    assert.equal(ref.stdout.split("\n")[1], "view: terminal (team)");
    const arg = run(
      ["resolve", "--producer", "planning", "--option", "", "--argument", "artifact"],
      { CLAUDE_PROJECT_DIR: dir },
    );
    assert.equal(arg.stdout.split("\n")[1], "view: artifact (argument)");
  });
  test("the JSON says whether the medium shows a page and whether it publishes", () => {
    const fields = (option) => {
      const { page, publishes } = JSON.parse(
        run(["resolve", "--producer", "planning", "--option", option], {
          CLAUDE_PROJECT_DIR: EMPTY_HOME,
        }).stdout.split("\n")[0],
      );
      return { page, publishes };
    };
    assert.deepEqual(fields("terminal"), { page: false, publishes: false });
    assert.deepEqual(fields("file"), { page: true, publishes: false });
    assert.deepEqual(fields("artifact"), { page: true, publishes: true });
    const unset = JSON.parse(
      run(["resolve", "--producer", "visualization:visualize", "--option", ""], {
        CLAUDE_PROJECT_DIR: EMPTY_HOME,
      }).stdout.split("\n")[0],
    );
    assert.equal("page" in unset, false, "no medium resolved, so the producer's own rule decides");
  });
  test("every registered copy imports its sibling modules and resolves", async () => {
    const copies = settingsCopies();
    assert.ok(copies.length > 0, "no view-settings copy registered");
    const results = await runCliBatch(
      copies.map(({ cli }) => ({
        cli,
        args: ["resolve", "--producer", "planning", "--option", ""],
      })),
    );
    copies.forEach(({ copy }, i) => {
      assert.equal(results[i].status, 0, `${copy}: ${results[i].stderr}`);
      assert.match(results[i].stdout.split("\n")[1] ?? "", /^view: /, copy);
    });
  });
  test("a CI run falls back to the terminal", () => {
    const out = run(["resolve", "--producer", "review:explain-change", "--option", "artifact"], {
      CI: "true",
      CLAUDE_PROJECT_DIR: EMPTY_HOME,
    });
    assert.equal(
      out.stdout.split("\n")[1],
      "view: terminal (fell back: artifact unreachable: non-interactive run)",
    );
  });
  test("every registered view producer resolves to its shipped default with no scope set", async () => {
    const expected = {
      architecture: "file",
      "discovery:blindspot": "file",
      "debugging:debug": "file",
      "education:illustrate": "file",
      "work-items:morning-brief": "file",
      "work-items:triage": "file",
      "adhd:clarify": "auto",
      "codebase-health:audit": "auto",
      "overengineering:audit": "auto",
      "education:teach": "auto",
      "prototype:explore-directions": "auto",
      "prototype:pressure-test": "auto",
      "ai-briefing:generate": "auto",
    };
    const producers = Object.keys(expected);
    const results = await runCliBatch(
      producers.map((producer) => ({ args: ["resolve", "--producer", producer, "--option", ""] })),
    );
    assert.deepEqual(
      results.map(({ status, stdout, stderr }, i) => [
        producers[i],
        status,
        stdout.split("\n")[1],
        stderr,
      ]),
      Object.entries(expected).map(([producer, medium]) => [
        producer,
        0,
        `view: ${medium} (plugin default)`,
        "",
      ]),
    );
  });
  test("refuses an unknown producer, a missing option, an unknown medium or flag", () => {
    for (const args of [
      ["resolve", "--producer", "nope", "--option", ""],
      ["resolve", "--producer", "planning"],
      ["resolve", "--producer", "planning", "--option", "", "--argument", "banner"],
      ["resolve", "--producer", "planning", "--option", "", "--force"],
      ["lookup"],
    ]) {
      assert.equal(run(args).status, 2, args.join(" "));
    }
  });
  test("refuses an inherited object key as a medium or a producer", () => {
    for (const args of [
      ["resolve", "--producer", "planning", "--option", "", "--argument", "toString"],
      ["resolve", "--producer", "planning", "--option", "", "--argument", "__proto__"],
      ["resolve", "--producer", "constructor", "--option", ""],
    ]) {
      const out = run(args);
      assert.equal(out.status, 2, `${args.join(" ")}: ${out.stderr}`);
      assert.match(out.stderr, /^usage: /, args.join(" "));
    }
  });
});

describe("inherited object keys are not mediums or producers", () => {
  test("an inherited key as the argument does not decide", () => {
    for (const argument of ["toString", "__proto__"]) {
      assert.deepEqual(
        pick(resolve({ argument, userConfig: "terminal" })),
        { medium: "terminal", decidedBy: "userConfig" },
        argument,
      );
    }
  });
  test("an inherited key as the producer is an unknown producer", () => {
    assert.throws(
      () => resolveMedium({ producer: "constructor" }, { userHome: EMPTY_HOME }),
      /unknown producer/,
    );
  });
});
