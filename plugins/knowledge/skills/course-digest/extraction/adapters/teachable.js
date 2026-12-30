import { fail, ok, timed } from "@melodic-software/video-digestion/shared/result";
import { writeStdout } from "@melodic-software/video-digestion/shared/terminal";

import { loginOrPromptManual } from "../lib/auth/manual-login.js";
import { login as teachableLogin } from "../lib/auth/teachable-sso.js";
import { fetchMetaTags } from "../lib/meta-tags.js";
import { openAndCheckPlayer } from "../lib/player-presence.js";
import {
  DEFAULT_VIDEO_PLAYER_SELECTOR,
  extractFrames as extractHotmartFrames,
  getHlsUrl,
  getTranscript,
  installInterceptors,
  preparePage,
} from "../lib/players/hotmart.js";
import { INSTRUCTOR_HEADING_SELECTOR } from "../lib/playwright-selectors.js";

const LECTURE_ATTACHMENT_TYPE_SOURCE = "lecture-attachment-type-(\\w+)";
const CODE_LANGUAGE_SOURCE = "language-(\\w+)";
const COURSE_SLUG_PATH = /\/courses\/([^/]+)/;

export const defaults = {
  videoPlayerSelector: DEFAULT_VIDEO_PLAYER_SELECTOR,
  authWarnDays: 14,
  authProvider: "teachable",
  subtitleLanguage: "eng",
  resourceSelectors: {
    video: ".lecture-attachment-type-video",
    text: ".lecture-attachment-type-text",
    file: ".lecture-attachment-type-file",
    codeDisplay: ".lecture-attachment-type-code_display",
    pdfEmbed: ".lecture-attachment-type-pdf_embed",
    codeEmbed: ".lecture-attachment-type-code_embed",
  },
  frameExtraction: {
    sceneThreshold: 0.1,
    intervalFps: "1/15",
    minFramesForScene: 5,
  },
  playbackWaitMs: 5000,
  manifestTimeoutMs: 15000,
};

export async function extractTranscript(page, _platformCfg) {
  return timed("extract-transcript", null, () => getTranscript(page));
}

export async function extractHlsUrl(page, _platformCfg) {
  return timed("extract-hls-url", null, () => getHlsUrl(page));
}

function resolveResourceSelectors(platformCfg) {
  return { ...defaults.resourceSelectors, ...platformCfg.resourceSelectors };
}

export function resolveVideoPlayerSelector(platformCfg) {
  return platformCfg?.videoPlayerSelector ?? defaults.videoPlayerSelector;
}

function resolveSubtitleLanguage(platformCfg) {
  return platformCfg.subtitleLanguage ?? defaults.subtitleLanguage;
}

export async function detectResources(page, platformCfg) {
  return timed("detect-resources", null, () =>
    page.evaluate(
      ({ sel, attachmentTypeSource, videoSel }) => {
        const has = (s) => !!document.querySelector(s);
        const attachmentTypePattern = new RegExp(attachmentTypeSource);

        return {
          hasVideo: has(videoSel),
          hasTranscript: false,
          hasDownload: has(sel.file),
          hasLessonNotes: false,
          hasReadThisLesson: false,
          hasCodeSnippets: has(sel.codeDisplay),
          hasArticleLinks: document.querySelectorAll(`${sel.text} a[href]`).length > 0,
          hasPdfEmbed: has(sel.pdfEmbed),
          hasCodeEmbed: has(sel.codeEmbed),
          hasTextContent: has(sel.text),
          attachmentTypes: Array.from(document.querySelectorAll(".lecture-attachment")).map(
            (a) => a.className.match(attachmentTypePattern)?.[1] ?? "unknown",
          ),
        };
      },
      {
        sel: resolveResourceSelectors(platformCfg),
        attachmentTypeSource: LECTURE_ATTACHMENT_TYPE_SOURCE,
        videoSel: resolveVideoPlayerSelector(platformCfg),
      },
    ),
  );
}

export function deriveLandingUrl(courseUrl, platformCfg) {
  if (platformCfg.landingUrl) return platformCfg.landingUrl;
  return courseUrl.replace("/enrolled/", "/");
}

export async function setupSession(page, platformCfg) {
  installInterceptors(page, resolveSubtitleLanguage(platformCfg));
}

export async function prepareLessonPage(page, platformCfg, lesson) {
  return timed("prepare-lesson-page", { lesson: lesson?.title }, () =>
    preparePage(
      page,
      resolveSubtitleLanguage(platformCfg),
      platformCfg.manifestTimeoutMs ?? defaults.manifestTimeoutMs,
      resolveVideoPlayerSelector(platformCfg),
    ),
  );
}

async function scrapeCodeSnippets(page, codeDisplaySelector) {
  return page.evaluate(
    ({ selector, languageSource }) => {
      const languagePattern = new RegExp(languageSource);
      const snippets = [];
      for (const el of document.querySelectorAll(selector)) {
        const codeEl = el.querySelector("pre, code");
        const text = codeEl?.textContent?.trim();
        if (!text) continue;
        snippets.push({
          code: text,
          language: codeEl.className?.match(languagePattern)?.[1] ?? null,
        });
      }
      return snippets;
    },
    { selector: codeDisplaySelector, languageSource: CODE_LANGUAGE_SOURCE },
  );
}

async function scrapeAttachmentLinks(page, attachmentSelector) {
  return page.evaluate((selector) => {
    const links = [];
    for (const el of document.querySelectorAll(selector)) {
      for (const link of el.querySelectorAll("a[href]")) {
        links.push({ label: link.textContent?.trim(), href: link.href });
      }
    }
    return links;
  }, attachmentSelector);
}

async function scrapeTextAttachments(page, textSelector) {
  return page.evaluate((selector) => {
    const articleLinks = [];
    const textContent = [];
    for (const el of document.querySelectorAll(selector)) {
      for (const link of el.querySelectorAll("a[href]")) {
        const label = link.textContent?.trim();
        const href = link.href;
        if (label && href && !href.includes("teachablecdn")) {
          articleLinks.push({ label, href });
        }
      }
      const text = el.textContent?.trim();
      if (text && text.length < 1000) textContent.push(text);
    }
    return { articleLinks, textContent };
  }, textSelector);
}

export async function extractResources(page, platformCfg) {
  return timed("extract-resources", null, async () => {
    const selectors = resolveResourceSelectors(platformCfg);

    const [codeSnippets, downloads, { articleLinks, textContent }, pdfLinks] = await Promise.all([
      scrapeCodeSnippets(page, selectors.codeDisplay),
      scrapeAttachmentLinks(page, selectors.file),
      scrapeTextAttachments(page, selectors.text),
      scrapeAttachmentLinks(page, selectors.pdfEmbed),
    ]);

    return { codeSnippets, downloads, articleLinks, textContent, pdfLinks };
  });
}

export async function extractFramesCanvas({ page, duration, outputDir, options = {} }) {
  return timed("extract-frames-canvas", null, () =>
    extractHotmartFrames(page, duration, outputDir, options),
  );
}

export async function preflight(page, platformCfg) {
  const checks = await page.evaluate(
    (videoSel) => ({
      hotmart: !!document.querySelector(videoSel),
      lectureContent: !!document.querySelector(".lecture-content"),
      attachments: document.querySelectorAll(".lecture-attachment").length,
    }),
    resolveVideoPlayerSelector(platformCfg),
  );

  const failures = Object.entries(checks)
    .filter(([key, val]) => key !== "attachments" && !val)
    .map(([name]) => name);

  if (failures.length > 0) {
    return fail(
      `Preflight failed — missing: ${failures.join(", ")}. Platform may have changed.`,
      "preflight",
      checks,
      0,
    );
  }

  return ok(checks, "preflight", null, 0);
}

/**
 * @param {import('./auth-session.js').AuthSessionInput} input
 */
export async function authenticate({ context, page, course, storageStatePath, platformCfg }) {
  const videoSelector = resolveVideoPlayerSelector(platformCfg);
  const envPrefix = platformCfg.authEnvPrefix ?? "TEACHABLE";

  const firstVideoLesson = course.modules.flatMap((m) => m.lessons).find((l) => l.duration);

  if (!firstVideoLesson) {
    throw new Error("No video lessons found in course.");
  }

  const lessonUrl = buildLessonUrl(course, firstVideoLesson, platformCfg);
  if (await openAndCheckPlayer(page, lessonUrl, videoSelector)) {
    writeStdout("  Already authenticated.\n");
    return;
  }

  await loginOrPromptManual({
    context,
    page,
    storageStatePath,
    envPrefix,
    loginUrl: platformCfg.loginUrl,
    login: teachableLogin,
  });
}

export async function extractMetadata(page, _courseUrl, _platformCfg) {
  return timed("extract-metadata", null, async () => {
    const metadata = {};

    const ogTags = await fetchMetaTags(page);

    if (Object.keys(ogTags).length > 0) {
      metadata.ogTags = ogTags;
      if (ogTags["og:title"]) metadata.title = ogTags["og:title"];
      if (ogTags["og:description"]) metadata.description = ogTags["og:description"];
      if (ogTags["og:image"]) metadata.thumbnailUrl = ogTags["og:image"];
    }

    const instructor = await page
      .evaluate((selector) => {
        const el = document.querySelector(selector);
        return el?.textContent?.trim() ?? null;
      }, INSTRUCTOR_HEADING_SELECTOR)
      .catch(() => null);

    if (instructor) metadata.instructor = instructor;

    return metadata;
  });
}

export function buildLessonUrl(course, lesson, platformCfg) {
  const baseUrl = platformCfg.baseUrl ?? course.url?.split("/courses/")[0];
  const courseSlug = platformCfg.courseSlug ?? extractCourseSlug(course.url);
  return `${baseUrl}/courses/${courseSlug}/lectures/${lesson.lectureId ?? lesson.slug}`;
}

function extractCourseSlug(url) {
  return url?.match(COURSE_SLUG_PATH)?.[1] ?? "";
}
