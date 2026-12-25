import { spawn, spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import { afterEach, describe, expect, it, onTestFinished, vi } from "vitest";

import { SCRAPE_REGEX_SOURCES, scrapeCurriculumInBrowser } from "./build-course-json.js";
import { resourceFilename } from "./download-resources.js";

const tempDirs = [];
const tempDir = (prefix) => {
  const d = mkdtempSync(path.join(tmpdir(), prefix));
  tempDirs.push(d);
  return d;
};
afterEach(() => {
  for (const d of tempDirs.splice(0)) rmSync(d, { recursive: true, force: true });
});

const dir = path.dirname(fileURLToPath(import.meta.url));
const registerStub = pathToFileURL(
  path.join(dir, "test-support", "register-playwright-stub.mjs"),
).href;

const platformConfig = {
  videoPlayerSelector: ".hotmart_video_player",
  loginUrl: "https://sso.example.test/login",
  authEnvPrefix: "TEACHABLE",
  baseUrl: "https://courses.example.test",
  courseSlug: "stub-course",
};

const lesson = (position, title, lectureId, duration = "5m 0s") => ({
  position,
  title,
  slug: lectureId,
  lectureId,
  duration,
  status: "pending",
});

function runBrowserCli(script, args, evaluateRules) {
  const scratch = tempDir("cli-browser-");
  const fixture = path.join(scratch, "stub-fixture.json");
  writeFileSync(fixture, JSON.stringify({ evaluate: evaluateRules }));
  const result = spawnSync(
    process.execPath,
    ["--import", registerStub, path.join(dir, script), ...args],
    {
      encoding: "utf8",
      timeout: 20000,
      env: { ...process.env, CLAUDE_PLUGIN_DATA: scratch, PLAYWRIGHT_STUB_FIXTURE: fixture },
    },
  );
  return { result, output: `${result.stdout}${result.stderr}` };
}

function courseDirWith(course) {
  const root = tempDir("cli-browser-course-");
  writeFileSync(path.join(root, "course.json"), JSON.stringify(course));
  return root;
}

const readJson = (file) => JSON.parse(readFileSync(file, "utf8"));

describe("scrapeCurriculumInBrowser", () => {
  afterEach(() => vi.unstubAllGlobals());

  it("reads the course slug, the instructor and a duration of an hour or more", () => {
    const element = (tagName, textContent, extra = {}) => ({
      tagName,
      textContent,
      closest: () => null,
      ...extra,
    });
    const title = element("H3", "Core");
    const link = element("A", "Core (1:02:03)", {
      href: "https://courses.example.test/courses/stub-course/lectures/333",
      querySelector: () => title,
    });
    const heading = element("H2", "01 - Intro");
    vi.stubGlobal("document", {
      querySelectorAll: () => [heading, link],
      querySelector: (selector) => (selector === "h2" ? heading : element("H3", " Ada ")),
    });

    const scraped = scrapeCurriculumInBrowser({
      sources: SCRAPE_REGEX_SOURCES,
      instructorFragment: "instructor",
      instructorSelector: ".instructor h3",
    });

    expect(scraped).toMatchObject({ courseSlug: "stub-course", instructor: "Ada" });
    expect(scraped.modules[0].lessons[0]).toMatchObject({
      lectureId: "333",
      duration: "1h 02m 03s",
    });
  });
});

describe("resource CLIs", () => {
  async function startDownloadServer() {
    const server = createServer((req, res) => {
      if (req.url === "/loop") res.writeHead(302, { location: "/loop" }).end();
      else if (req.url.startsWith("/old")) res.writeHead(302, { location: `/new${req.url}` }).end();
      else res.end(req.url);
    });
    onTestFinished(() => void server.close());
    await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
    const address = server.address();
    return `http://127.0.0.1:${typeof address === "object" ? address?.port : address}`;
  }

  function writeDownloads(root, lessonPath, downloads) {
    const lessonDir = path.join(root, "modules", lessonPath);
    mkdirSync(lessonDir, { recursive: true });
    writeFileSync(path.join(lessonDir, "resources.json"), JSON.stringify({ downloads }));
  }

  async function runDownloads(root) {
    const script = path.join(dir, "download-resources.js");
    const child = spawn(process.execPath, [script, "--course-dir", root]);
    let output = "";
    for (const stream of [child.stdout, child.stderr])
      stream.on("data", (text) => (output += text));
    const status = await new Promise((resolve) => child.on("close", resolve));
    const target = path.join(root, "code", "downloads");
    const files = Object.fromEntries(
      readdirSync(target).map((f) => [f, readFileSync(path.join(target, f), "utf8")]),
    );
    return { status, output, files };
  }

  it("download-resources follows relative redirects and keeps every file inside its directory", async () => {
    const origin = await startDownloadServer();
    const root = courseDirWith({ title: "Downloads", modules: [] });
    writeDownloads(root, "01-intro/01-welcome", [
      { label: "../../escape.zip", href: `${origin}/old/1` },
      { label: "Source.zip", href: `${origin}/2` },
      { label: "Source.zip", href: `${origin}/3` },
      { label: "loop.zip", href: `${origin}/loop` },
    ]);

    const { status, output, files } = await runDownloads(root);

    expect(files).toEqual({
      "..-..-escape.zip": "/new/old/1",
      "Source.zip": "/2",
      "Source (2).zip": "/3",
    });
    expect(output).toContain("FAIL: loop.zip — More than 5 redirects");
    expect(status).toBe(0);
  });

  it.each([
    ["win32", "Week 1- What is DI-.pdf"],
    ["linux", "Week 1: What is DI?.pdf"],
  ])("download-resources names a file validly on %s", (platform, expected) => {
    const resource = { label: "Week 1: What is DI?.pdf", href: "https://courses.example.test/1" };
    expect(resourceFilename(resource, platform)).toBe(expected);
  });

  it("download-resources keeps a file with its URL when an earlier lesson adds the same label", async () => {
    const origin = await startDownloadServer();
    const root = courseDirWith({ title: "Downloads", modules: [] });
    writeDownloads(root, "02-b/01-l", [{ label: "Source.zip", href: `${origin}/b` }]);
    await runDownloads(root);
    writeDownloads(root, "01-a/01-l", [{ label: "Source.zip", href: `${origin}/a` }]);

    expect((await runDownloads(root)).files).toEqual({
      "Source.zip": "/b",
      "Source (2).zip": "/a",
    });
    expect((await runDownloads(root)).output).toContain("Skipped (exist): 2");
  });

  it("download-resources does not guess which URL an unrecorded file came from", async () => {
    const origin = await startDownloadServer();
    const root = courseDirWith({ title: "Downloads", modules: [] });
    const target = path.join(root, "code", "downloads");
    mkdirSync(target, { recursive: true });
    for (const name of ["Source.zip", "Only.zip"])
      writeFileSync(path.join(target, name), "earlier");
    writeDownloads(root, "01-a/01-l", [
      { label: "Source.zip", href: `${origin}/a` },
      { label: "Source.zip", href: `${origin}/b` },
      { label: "Only.zip", href: `${origin}/c` },
    ]);

    expect((await runDownloads(root)).files).toEqual({
      "Only.zip": "earlier",
      "Source.zip": "earlier",
      "Source (2).zip": "/a",
      "Source (3).zip": "/b",
    });
  });

  it("analyze-code-repo keeps the blank lines between README sections", () => {
    const root = courseDirWith({
      title: "Repo",
      modules: [],
      resources: { githubUrl: "https://github.com/org/repo" },
    });
    mkdirSync(path.join(root, "code"));
    const result = spawnSync(
      process.execPath,
      [path.join(dir, "analyze-code-repo.js"), "--course-dir", root, "--skip-clone"],
      { encoding: "utf8", timeout: 20000 },
    );

    expect(result.status).toBe(0);
    expect(readFileSync(path.join(root, "code", "README.md"), "utf8")).toContain(
      "\n\n## Files\n\nTotal: 0\n\nSee ",
    );
  });
});

describe("browser-driven CLIs write their artifact through a stubbed playwright", () => {
  it("build-course-json writes course.json from the scraped curriculum", () => {
    const out = path.join(tempDir("cli-browser-out-"), "course");
    const curriculum = {
      title: "Stub Curriculum",
      instructor: "Ada Instructor",
      courseSlug: "stub-course",
      modules: [
        {
          position: 1,
          title: "Intro",
          slug: "01-intro",
          lessons: [lesson(1, "Welcome", "111", "1m 30s"), lesson(2, "Setup", "222", "2m 0s")],
        },
        {
          position: 2,
          title: "Deep Dive",
          slug: "02-deep-dive",
          lessons: [lesson(1, "Core", "333", "1h 3m 0s")],
        },
      ],
    };
    const { result, output } = runBrowserCli(
      "build-course-json.js",
      [
        "--course-url",
        "https://courses.example.test/courses/enrolled/2518872",
        "--output-dir",
        out,
      ],
      [{ when: "instructorFragment", value: curriculum }],
    );
    expect(output).toContain("course.json written to");
    expect(result.status).toBe(0);
    const course = readJson(path.join(out, "course.json"));
    expect(course.title).toBe("Stub Curriculum");
    expect(course.platform).toBe("teachable");
    expect(course.courseId).toBe("2518872");
    expect(course.totalLessons).toBe(3);
    expect(course.duration).toBe("1h 6m");
    expect(course).toMatchObject({ slug: "course", instructor: "Ada Instructor" });
    expect(course.platformConfig).toMatchObject({
      baseUrl: "https://courses.example.test",
      courseSlug: "stub-course",
      loginUrl: "https://courses.example.test/sign_in",
    });
    expect(course.modules.map((m) => m.slug)).toEqual(["01-intro", "02-deep-dive"]);
  });

  it("discover-resources writes discovery-report.json from per-lesson page payloads", () => {
    const root = courseDirWith({
      title: "Discovery Course",
      platform: "teachable",
      platformConfig: { ...platformConfig, skipLessonTitles: ["Survey"] },
      url: "https://courses.example.test/courses/enrolled/1",
      modules: [
        {
          position: 1,
          title: "Intro",
          lessons: [lesson(1, "Welcome", "111"), lesson(2, "Survey", "999")],
        },
        { position: 2, title: "Deep Dive", lessons: [lesson(1, "Core", "333")] },
      ],
    });
    const resources = {
      hasVideo: true,
      hasTranscript: false,
      hasDownload: true,
      hasLessonNotes: false,
      hasReadThisLesson: false,
      attachmentTypes: ["video", "file"],
    };
    const { result, output } = runBrowserCli(
      "discover-resources.js",
      ["--course-dir", root],
      [
        { when: "attachmentTypeSource", value: resources },
        { when: "querySelector(sel)", value: true },
      ],
    );
    expect(output).toContain("Authenticated");
    expect(result.status).toBe(0);
    const report = readJson(path.join(root, "discovery-report.json"));
    expect(report.course).toBe("Discovery Course");
    expect(report.mode).toBe("full");
    expect(report.summary).toEqual({
      totalLessons: 3,
      checked: 2,
      withVideo: 2,
      withDownload: 2,
      withNotes: 0,
      withReadThisLesson: 0,
    });
    expect(report.lessons.map((l) => [l.module, l.lesson, l.type ?? "video"])).toEqual([
      [1, 1, "video"],
      [1, 2, "non-video"],
      [2, 1, "video"],
    ]);
    expect(report.lessons[0].attachmentTypes).toEqual(["video", "file"]);
  });

  it("extract-course --metadata-only adds the landing-page metadata to course.json", () => {
    const root = courseDirWith({
      title: "Metadata Course",
      platform: "teachable",
      platformConfig,
      url: "https://courses.example.test/courses/enrolled/1",
      totalLessons: 1,
      modules: [{ position: 1, title: "Intro", lessons: [lesson(1, "Welcome", "111")] }],
    });
    const { result, output } = runBrowserCli(
      "extract-course.js",
      ["--course-dir", root, "--metadata-only"],
      [
        { when: "lectureContent", value: { hotmart: true, lectureContent: true, attachments: 0 } },
        {
          when: 'querySelectorAll("meta")',
          value: { "og:title": "Stub OG Title", "og:description": "Stub blurb" },
        },
        { when: "?? null", value: "Ada Instructor" },
        { when: "querySelector(sel)", value: true },
      ],
    );
    expect(output).toContain("Preflight: hotmart=✓ lectureContent=✓ attachments=0");
    expect(output).toContain("Done (metadata only)");
    expect(result.status).toBe(0);
    const course = readJson(path.join(root, "course.json"));
    expect(course.metadata).toMatchObject({
      title: "Stub OG Title",
      description: "Stub blurb",
      instructor: "Ada Instructor",
      ogTags: { "og:title": "Stub OG Title" },
    });
    expect(() => readFileSync(path.join(root, "run-report.json"))).toThrow();
  });
});
