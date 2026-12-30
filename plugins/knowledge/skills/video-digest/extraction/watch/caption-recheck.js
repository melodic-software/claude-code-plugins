#!/usr/bin/env node

import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import { writeStderr, writeStdout } from "@melodic-software/video-digestion/shared/terminal";

import {
  CAPTION_WAIT_CHECK_INTERVAL_MS,
  CAPTIONS_PENDING_EXIT,
  captionsPendingReport,
  captionWaitEndedNote,
  parseCaptionWaitDeadline,
} from "../acquisition/caption-wait.js";
import { acquireMedia } from "../adapters/registry.js";
import { runMain } from "../lib/run-main.js";

/**
 * @typedef {{ result: 'captions-ready' } |
 *   ({ result: 'captions-pending' } & ReturnType<typeof captionsPendingReport>) |
 *   { result: 'wait-ended', notes: string } |
 *   { result: 'failed', error: string, nextCheckAt: string, deadline: string }} RecheckResult
 */

/**
 * @param {string} url
 * @param {{ deadline: string, acquire?: typeof acquireMedia, now?: () => number }} options
 * @returns {Promise<RecheckResult>}
 */
export async function recheckCaptions(url, { deadline, acquire = acquireMedia, now = Date.now }) {
  const workDir = await fs.mkdtemp(path.join(os.tmpdir(), "video-caption-recheck-"));
  try {
    const outcome = await acquire(url, {
      workDir,
      mode: "transcript",
      captionWaitDeadline: deadline,
    });
    if (outcome.success) {
      return { result: "captions-ready" };
    }
    const wait = outcome.captionWait;
    if (wait?.state === "wait") {
      return { result: "captions-pending", ...captionsPendingReport(wait) };
    }
    if (wait?.state === "expired") {
      return { result: "wait-ended", notes: captionWaitEndedNote(wait) };
    }
    const error = outcome.error ?? "Acquisition failed";
    const nowMs = now();
    const deadlineMs = Date.parse(deadline);
    if (nowMs >= deadlineMs) {
      return {
        result: "wait-ended",
        notes: `caption wait ended at deadline ${deadline}; last re-check failed (${error}); falls through to ASR or transcriptDegradation`,
      };
    }
    return {
      result: "failed",
      error,
      nextCheckAt: new Date(
        Math.min(nowMs + CAPTION_WAIT_CHECK_INTERVAL_MS, deadlineMs),
      ).toISOString(),
      deadline,
    };
  } finally {
    await fs.rm(workDir, { recursive: true, force: true });
  }
}

/**
 * @param {RecheckResult['result']} result
 * @returns {number}
 */
export function recheckExitCode(result) {
  if (result === "captions-pending") return CAPTIONS_PENDING_EXIT;
  return result === "failed" ? 1 : 0;
}

/**
 * @param {string[]} argv
 * @returns {Promise<number>}
 */
async function main(argv) {
  const url = argv[2];
  const waitArg = parseCaptionWaitDeadline(argv);
  if (!waitArg.ok) {
    writeStderr(waitArg.error);
    return 1;
  }
  if (!url || url.startsWith("--") || !waitArg.deadline) {
    writeStderr("Usage: node watch/caption-recheck.js <video-url> --caption-wait-deadline <iso>");
    return 1;
  }
  const outcome = await recheckCaptions(url, { deadline: waitArg.deadline });
  writeStdout(JSON.stringify(outcome, null, 2));
  return recheckExitCode(outcome.result);
}

runMain(import.meta.url, main);
