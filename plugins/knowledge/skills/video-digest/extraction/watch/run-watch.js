#!/usr/bin/env node

import childProcess from "node:child_process";
import fs from "node:fs/promises";
import { syncBuiltinESMExports } from "node:module";
import os from "node:os";
import path from "node:path";

import { writeStderr, writeStdout } from "@melodic-software/video-digestion/shared/terminal";

import {
  CAPTIONS_PENDING_EXIT,
  captionsPendingReport,
  parseCaptionWaitDeadline,
} from "../acquisition/caption-wait.js";
import {
  primaryEntry,
  sourceMetadataSubset,
  UnsupportedSourceError,
} from "../adapters/adapter-contract.js";
import { acquireMedia, resolveSourceAdapter } from "../adapters/registry.js";
import { parseTargetArgs } from "../lib/portable-target.js";
import { runMain } from "../lib/run-main.js";
import {
  cuesInMediaTime,
  keyframeOffsetErrorSec,
  parseTimeRangeArgs,
  rangedSliceKey,
  watchingInVideoTime,
} from "../lib/time-range.js";
import { resolveWorkRoot } from "../lib/work-root.js";
import { detectAsrCapability } from "../transcript/asr-transcribe.js";
import { deriveVideoSlug, resolveWorkSliceDir } from "../transcript/derive-video-slug.js";
import { parseSpeechTerms } from "../transcript/speech-terms.js";
import { parseTranscriptStrategyOverride } from "../transcript/transcript-strategy.js";
import { writeEnvelopeTranscriptArtifacts } from "../transcript/write-transcript.js";
import { parseMaxFrameGapSecOverride } from "../watching/compute-coverage-plan.js";
import { normalizeVttCues } from "../watching/cue-normalize.js";
import { orchestrateWatching } from "../watching/orchestrate-watching.js";
import { detectRecoverableBootstrap } from "./detect-recoverable-bootstrap.js";
import { postBootstrapSlice } from "./post-bootstrap-slice.js";
import { recordHarvestPhase, recordWatchingPhase } from "./record-watching.js";
import { recoverWatchBootstrapCli } from "./recover-watch-bootstrap.js";
import { checkTempSpace } from "./temp-space-check.js";
import {
  continuationPromptPath,
  createWatchState,
  markPhaseComplete,
  removeRecordedTempSessionDirs,
  writeContinuationPrompt,
  writeWatchState,
} from "./watch-state.js";

/**
 * @param {string[]} argv
 */
export async function runWatchCli(argv) {
  const recoverIndex = argv.indexOf("--recover");
  if (recoverIndex !== -1) {
    const sliceDir = argv[recoverIndex + 1];
    if (!sliceDir) {
      writeStderr("Usage: node watch/run-watch.js --recover <slice-dir>");
      return 1;
    }
    const detection = detectRecoverableBootstrap(sliceDir);
    if (!detection.recoverable || !detection.tempSession) {
      writeStderr(`Cannot recover: ${detection.reason}`);
      return 1;
    }
    const { workDir, framesDir, contactSheetsDir } = detection.tempSession;
    return recoverWatchBootstrapCli([
      "node",
      "recover-watch-bootstrap.js",
      sliceDir,
      workDir ?? "",
      framesDir ?? "",
      contactSheetsDir ?? "",
    ]);
  }

  const url = argv[2];
  if (!url || url.startsWith("--")) {
    writeStderr(
      "Usage: node watch/run-watch.js <video-url> [--skip-research] [--speech-terms <file>] [--target <repo|corpus-only>]... [--recover <slice-dir>]",
    );
    return 1;
  }

  /** @type {import('../adapters/adapter-contract.js').SourceAdapter} */
  let adapter;
  try {
    adapter = resolveSourceAdapter(url);
  } catch (error) {
    if (error instanceof UnsupportedSourceError) {
      writeStderr(error.message);
      return 1;
    }
    throw error;
  }

  const skipResearch = argv.includes("--skip-research");
  const targetArg = parseTargetArgs(argv);
  if (!targetArg.ok) {
    writeStderr(targetArg.error);
    return 1;
  }
  const { target, targets } = targetArg;
  const strategyArg = parseTranscriptStrategyOverride(argv);
  if (!strategyArg.ok) {
    writeStderr(strategyArg.error);
    return 1;
  }
  const termsArg = await parseSpeechTerms(argv);
  if (!termsArg.ok) {
    writeStderr(termsArg.error);
    return 1;
  }
  const maxFrameGapArg = parseMaxFrameGapSecOverride(argv);
  if (!maxFrameGapArg.ok) {
    writeStderr(maxFrameGapArg.error);
    return 1;
  }
  const maxFrameGapSec = maxFrameGapArg.override ?? undefined;
  const waitArg = parseCaptionWaitDeadline(argv);
  if (!waitArg.ok) {
    writeStderr(waitArg.error);
    return 1;
  }
  const captionWaitDeadline = waitArg.deadline;
  const rangeArg = parseTimeRangeArgs(argv);
  if (!rangeArg.ok) {
    writeStderr(rangeArg.error);
    return 1;
  }
  const timeRange = rangeArg.range;
  if (timeRange && !adapter.capabilities.timeRange) {
    writeStderr(`--from/--to are not supported for ${adapter.id} sources`);
    return 1;
  }

  /** @type {TempDirs} */
  const temp = { dirs: {}, recorded: false, interrupted: false };
  const children = trackChildren(temp);
  /** @type {Promise<void> | null} */
  let cleanup = null;
  const cleanUpOnce = () => {
    cleanup ??= temp.recorded
      ? Promise.resolve()
      : removeRecordedTempSessionDirs(temp.dirs, "watch");
    return cleanup;
  };
  /** @type {Promise<number> | null} */
  let running = null;
  const signalHandlers = Object.entries(SIGNAL_EXIT_CODES).map(([signal, code]) => {
    const handler = () => {
      children.interrupt();
      const settled = Promise.race([
        Promise.resolve(running).catch(() => {}),
        new Promise((resolve) => setTimeout(resolve, INTERRUPT_SETTLE_MS).unref()),
      ]);
      void settled.then(cleanUpOnce).finally(() => process.exit(code));
    };
    process.on(signal, handler);
    return /** @type {const} */ ([signal, handler]);
  });
  try {
    running = watchUrl({
      url,
      adapter,
      skipResearch,
      target,
      targets,
      strategyArg,
      speechTerms: termsArg.terms,
      maxFrameGapSec,
      captionWaitDeadline,
      timeRange,
      temp,
    });
    return await running;
  } catch (error) {
    if (error instanceof InterruptedError) return 1;
    throw error;
  } finally {
    for (const [signal, handler] of signalHandlers) process.off(signal, handler);
    children.stop();
    await cleanUpOnce();
  }
}

const SIGNAL_EXIT_CODES = { SIGHUP: 129, SIGINT: 130, SIGTERM: 143 };

const INTERRUPT_SETTLE_MS = 10_000;

class InterruptedError extends Error {
  constructor() {
    super("watch interrupted");
    this.name = "InterruptedError";
  }
}

/**
 * @param {TempDirs} temp
 */
function trackChildren(temp) {
  const originalSpawn = childProcess.spawn;
  const groups = process.platform !== "win32";
  /** @type {Set<import('node:child_process').ChildProcess>} */
  const live = new Set();
  /** @param {import('node:child_process').ChildProcess} child */
  const kill = (child) => {
    if (groups && child.pid) {
      try {
        process.kill(-child.pid, "SIGKILL");
        return;
      } catch {}
    }
    child.kill("SIGKILL");
  };
  childProcess.spawn = /** @type {typeof childProcess.spawn} */ (
    function trackedSpawn(command, ...rest) {
      if (groups) {
        const at = rest[0] == null || Array.isArray(rest[0]) ? 1 : 0;
        rest[at] = { ...rest[at], detached: true };
      }
      const child = originalSpawn.call(this, command, ...rest);
      live.add(child);
      child.once("close", () => live.delete(child));
      if (temp.interrupted) kill(child);
      return child;
    }
  );
  syncBuiltinESMExports();
  return {
    interrupt() {
      temp.interrupted = true;
      for (const child of live) kill(child);
    },
    stop() {
      childProcess.spawn = originalSpawn;
      syncBuiltinESMExports();
    },
  };
}

/**
 * @typedef {Object} TempDirs
 * @property {{ workDir?: string, framesDir?: string, contactSheetsDir?: string }} dirs
 * @property {boolean} recorded
 * @property {boolean} interrupted
 */

/**
 * @param {{
 *   url: string,
 *   adapter: import('../adapters/adapter-contract.js').SourceAdapter,
 *   skipResearch: boolean,
 *   target: string|undefined,
 *   targets: string[]|undefined,
 *   speechTerms: string[],
 *   strategyArg: { override: import('../adapters/adapter-contract.js').TranscriptStrategy | null },
 *   maxFrameGapSec: number|undefined,
 *   captionWaitDeadline: string|null,
 *   timeRange: import('../lib/time-range.js').TimeRange|null,
 *   temp: TempDirs,
 * }} options
 */
async function watchUrl({
  url,
  adapter,
  skipResearch,
  target,
  targets,
  strategyArg,
  speechTerms,
  maxFrameGapSec,
  captionWaitDeadline,
  timeRange,
  temp,
}) {
  const throwIfInterrupted = () => {
    if (temp.interrupted) throw new InterruptedError();
  };
  throwIfInterrupted();
  const workDir = await fs.mkdtemp(path.join(os.tmpdir(), "video-extraction-"));
  temp.dirs.workDir = workDir;
  throwIfInterrupted();
  const framesDir = await fs.mkdtemp(path.join(os.tmpdir(), "video-frames-"));
  temp.dirs.framesDir = framesDir;
  throwIfInterrupted();
  const sheetsDir = await fs.mkdtemp(path.join(os.tmpdir(), "video-sheets-"));
  temp.dirs.contactSheetsDir = sheetsDir;
  throwIfInterrupted();

  const asrCanStandIn = strategyArg.override === null || strategyArg.override === "asr";
  const asrDetection = timeRange && asrCanStandIn ? await detectAsrCapability() : null;
  throwIfInterrupted();

  const space = await checkTempSpace({ url, adapter, tempDir: os.tmpdir(), timeRange });
  throwIfInterrupted();
  if (space.message) writeStderr(space.message);
  if (space.state === "short") return 1;

  /** @type {import('../adapters/adapter-contract.js').AcquireOutcome} */
  let acquisition;
  writeStderr("watch: acquire start");
  try {
    acquisition = await acquireMedia(url, {
      workDir,
      mode: "full",
      captionWaitDeadline,
      timeRange,
      skipCaptionWait: Boolean(asrDetection?.available),
    });
  } catch (error) {
    if (error instanceof UnsupportedSourceError) {
      writeStderr(error.message);
      return 1;
    }
    throw error;
  }
  throwIfInterrupted();
  if (acquisition.captionWait?.state === "wait") {
    const report = captionsPendingReport(acquisition.captionWait);
    writeStdout(JSON.stringify(report, null, 2));
    writeStderr(report.message);
    return CAPTIONS_PENDING_EXIT;
  }
  if (!acquisition.success || !acquisition.data) {
    writeStderr(acquisition.error ?? "Acquisition failed");
    return 1;
  }
  writeStderr("watch: acquire end");

  const envelope = acquisition.data;
  const { metadata, entries } = envelope;
  const captionWait = envelope.acquireMetrics?.captionWait ?? null;
  const sliceKey = adapter.extractSliceKey(url, metadata) ?? metadata.id;
  const videoSlug = deriveVideoSlug(metadata.title, rangedSliceKey(sliceKey, timeRange));
  const sliceDir = resolveWorkSliceDir(resolveWorkRoot(), videoSlug);
  const primary = primaryEntry(envelope);

  const tempSession = {
    workDir,
    framesDir,
    contactSheetsDir: sheetsDir,
    acquiredAt: new Date().toISOString(),
  };

  let state = createWatchState({
    videoId: metadata.id,
    videoSlug,
    sourceUrl: url,
    title: metadata.title,
    target,
    targets,
    sourceMetadata: sourceMetadataSubset(metadata),
    maxFrameGapSec,
    timeRange,
  });
  state.tempSession = tempSession;
  state.status = "acquiring";
  state.skipResearch = skipResearch;
  state = markPhaseComplete(state, "acquire", {
    entryCount: entries.length,
    videoDownloaded: Boolean(primary?.mediaPath),
    captionRung: primary?.caption?.rung ?? null,
    primaryMedia: primary
      ? {
          video: primary.mediaPath ? path.basename(primary.mediaPath) : null,
          infoJson: primary.metadataPath ? path.basename(primary.metadataPath) : null,
          caption: primary.caption?.path ? path.basename(primary.caption.path) : null,
        }
      : null,
    ...(envelope.acquireMetrics ?? {}),
  });

  const harvestedLinks = adapter.harvestLinks(metadata);
  const transcriptStrategyLabel = strategyArg.override ?? adapter.transcriptStrategy;
  writeStderr(`watch: transcript start (strategy: ${transcriptStrategyLabel})`);
  const written = await writeEnvelopeTranscriptArtifacts(
    {
      sliceDir,
      envelope,
      sourceUrl: url,
      sliceKey,
      transcriptStrategy: adapter.transcriptStrategy,
      strategyOverride: strategyArg.override,
      speechTerms,
      harvestedLinks,
      timeRange,
    },
    asrDetection ? { detectAsr: async () => asrDetection } : {},
  );
  const primaryWritten = written.transcripts.find(
    (entry) => entry.entryIndex === written.primaryEntryIndex,
  );
  const primaryTranscript = primaryWritten ?? written.transcripts[0] ?? null;
  const degradationMetric = written.transcriptDegradation
    ? { transcriptDegradation: written.transcriptDegradation }
    : {};
  const appliedTranscriptStrategy = primaryTranscript?.strategy ?? transcriptStrategyLabel;
  writeStderr(`watch: transcript end (strategy: ${appliedTranscriptStrategy})`);
  state = markPhaseComplete(
    state,
    "transcript",
    primaryTranscript
      ? {
          paragraphCount: primaryTranscript.paragraphCount,
          cueCount: primaryTranscript.cueCount,
          transcriptCount: written.transcripts.length,
          transcriptStrategy: primaryTranscript.strategy,
          ...degradationMetric,
        }
      : {
          skipped: true,
          reason: "no transcript-bearing entries",
          ...degradationMetric,
        },
  );

  /** @param {import('./watch-state.js').WatchState} current */
  const finishSlice = async (current) => {
    const harvest = await recordHarvestPhase(current, sliceDir, harvestedLinks);
    const { harvestPath } = harvest;
    let next = harvest.state;

    if (skipResearch) {
      next = markPhaseComplete(next, "research", { skipped: true });
    }

    throwIfInterrupted();
    await writeWatchState(sliceDir, next);
    temp.recorded = true;
    const continuationPrompt = await writeContinuationPrompt(sliceDir, next);

    /** @type {ReturnType<typeof postBootstrapSlice> | null} */
    let postBootstrap = null;
    try {
      postBootstrap = postBootstrapSlice(sliceDir);
    } catch (postBootstrapError) {
      writeStderr(
        `WARN: post-bootstrap skipped: ${postBootstrapError instanceof Error ? postBootstrapError.message : String(postBootstrapError)}`,
      );
    }

    return { state: next, harvestPath, continuationPrompt, postBootstrap };
  };

  if (!primary?.mediaPath) {
    writeStderr("watch: watching start");
    state = markPhaseComplete(state, "watching", { skipped: true, reason: "no media entries" });
    writeStderr("watch: watching end (skipped: no media entries)");
    state = markPhaseComplete(state, "vision", { skipped: true, reason: "no media entries" });
    state.status = "researching";
    const finished = await finishSlice(state);
    state = finished.state;

    writeStdout(
      JSON.stringify(
        {
          videoSlug,
          sliceDir,
          status: state.status,
          entryCount: entries.length,
          textOnly: true,
          transcriptStrategy: primaryTranscript?.strategy ?? null,
          transcriptDegradation: written.transcriptDegradation,
          captionWait,
          harvestedLinkCount: harvestedLinks.length,
          skipResearch,
          tempSession,
          harvestPath: finished.harvestPath,
          continuationPromptPath: continuationPromptPath(sliceDir),
          nextStep: "Continue skill research/synthesis per SKILL.md watch protocol (no media)",
          continuationPrompt: finished.continuationPrompt,
          postBootstrap: finished.postBootstrap,
        },
        null,
        2,
      ),
    );

    return 0;
  }

  const cues =
    primaryWritten?.cues ??
    (primary.caption ? normalizeVttCues(await fs.readFile(primary.caption.path, "utf8")) : []);

  state.status = "watching";
  writeStderr("watch: watching start");
  throwIfInterrupted();
  await writeWatchState(sliceDir, state);
  temp.recorded = true;
  throwIfInterrupted();

  const mediaWatching = await orchestrateWatching({
    videoPath: primary.mediaPath,
    framesDir,
    contactSheetsDir: sheetsDir,
    cues: timeRange ? cuesInMediaTime(cues, timeRange) : cues,
    maxFrameGapSec,
  });
  throwIfInterrupted();
  let watching = mediaWatching;
  if (timeRange && state.timeRange) {
    const offsetErrorSec = keyframeOffsetErrorSec(timeRange, {
      probedDurationSec: mediaWatching.probedDurationSec,
      videoDurationSec: metadata.durationSec,
    });
    state.timeRange = { ...state.timeRange, offsetErrorSec };
    watching = watchingInVideoTime(mediaWatching, {
      offsetSec: state.timeRange.offsetSec,
      offsetErrorSec,
    });
  }

  state.status = "vision";
  const recorded = await recordWatchingPhase(state, sliceDir, {
    watching,
    tempSession,
    durations: {
      metadataDurationSec: metadata.durationSec,
      probedDurationSec: watching.probedDurationSec,
    },
  });
  const { manifest, selectedCount, targetMinFrames, highVolume } = recorded;
  state = recorded.state;
  writeStderr("watch: watching end");

  const finished = await finishSlice(state);
  state = finished.state;

  writeStdout(
    JSON.stringify(
      {
        videoSlug,
        sliceDir,
        status: state.status,
        entryCount: entries.length,
        highVolume,
        selectedCount,
        targetMinFrames,
        timeRange: state.timeRange ?? null,
        transcriptStrategy: primaryTranscript?.strategy ?? null,
        transcriptDegradation: written.transcriptDegradation,
        captionWait,
        harvestedLinkCount: harvestedLinks.length,
        skipResearch,
        tempSession,
        framesDir,
        contactSheetsDir: sheetsDir,
        sliceArtifactPaths: manifest,
        harvestPath: finished.harvestPath,
        continuationPromptPath: continuationPromptPath(sliceDir),
        nextStep: "Continue skill vision absorption per SKILL.md watch protocol",
        continuationPrompt: finished.continuationPrompt,
        postBootstrap: finished.postBootstrap,
      },
      null,
      2,
    ),
  );

  return 0;
}

runMain(import.meta.url, runWatchCli);
