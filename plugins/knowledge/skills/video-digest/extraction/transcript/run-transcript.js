#!/usr/bin/env node

import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import { writeStderr, writeStdout } from "@melodic-software/video-digestion/shared/terminal";

import {
  CAPTIONS_PENDING_EXIT,
  captionsPendingReport,
  parseCaptionWaitDeadline,
} from "../acquisition/caption-wait.js";
import { primaryEntry, UnsupportedSourceError } from "../adapters/adapter-contract.js";
import { acquireMedia, resolveSourceAdapter } from "../adapters/registry.js";
import { runMain } from "../lib/run-main.js";
import { resolveWorkRoot } from "../lib/work-root.js";
import { detectAsrCapability } from "./asr-transcribe.js";
import { deriveVideoSlug, resolveWorkSliceDir } from "./derive-video-slug.js";
import { parseSpeechTerms } from "./speech-terms.js";
import { parseTranscriptStrategyOverride } from "./transcript-strategy.js";
import { writeEnvelopeTranscriptArtifacts } from "./write-transcript.js";

/**
 * @param {string[]} argv
 */
export async function runTranscriptCli(argv) {
  const url = argv[2];
  if (!url || url.startsWith("--")) {
    writeStderr(
      "Usage: node transcript/run-transcript.js <video-url> [--transcript-strategy <captions|captions+repair|asr>] [--speech-terms <file>] [--caption-wait-deadline <iso>]",
    );
    return 1;
  }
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
  const waitArg = parseCaptionWaitDeadline(argv);
  if (!waitArg.ok) {
    writeStderr(waitArg.error);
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

  const workDir = await fs.mkdtemp(path.join(os.tmpdir(), "video-extraction-"));

  try {
    const asrDetection = strategyArg.override === "asr" ? await detectAsrCapability() : null;
    if (asrDetection) writeStderr(`transcript: speech engine: ${asrDetection.detail}`);
    const transcribesAudio = Boolean(asrDetection?.available);
    const acquisition = await acquireMedia(url, {
      workDir,
      mode: transcribesAudio ? "audio-only" : "transcript",
      skipCaptionWait: transcribesAudio,
      captionWaitDeadline: waitArg.deadline,
    });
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

    const envelope = acquisition.data;
    const { metadata } = envelope;
    const sliceKey = adapter.extractSliceKey(url, metadata) ?? metadata.id;
    const videoSlug = deriveVideoSlug(metadata.title, sliceKey);
    const sliceDir = resolveWorkSliceDir(resolveWorkRoot(), videoSlug);

    const written = await writeEnvelopeTranscriptArtifacts(
      {
        sliceDir,
        envelope,
        sourceUrl: url,
        sliceKey,
        transcriptStrategy: adapter.transcriptStrategy,
        strategyOverride: strategyArg.override,
        harvestedLinks: adapter.harvestLinks(metadata),
        speechTerms: termsArg.terms,
      },
      asrDetection ? { detectAsr: async () => asrDetection } : {},
    );
    const primary = primaryEntry(envelope);
    const mediaDownloaded = envelope.entries.some((entry) => Boolean(entry.mediaPath));
    const primaryTranscript =
      written.transcripts.find((entry) => entry.entryIndex === written.primaryEntryIndex) ??
      written.transcripts[0] ??
      null;

    writeStdout(
      JSON.stringify(
        {
          videoSlug,
          sliceDir,
          entryCount: written.entryCount,
          captionRung: primary?.caption?.rung ?? null,
          captionPath: primary?.caption?.path ?? null,
          metadataPath: primary?.metadataPath ?? null,
          transcriptPath: primaryTranscript?.transcriptPath ?? null,
          cueCount: primaryTranscript?.cueCount ?? 0,
          paragraphCount: primaryTranscript?.paragraphCount ?? 0,
          cleanedAutoCaptions: primaryTranscript?.cleanedAutoCaptions ?? false,
          transcriptStrategy: primaryTranscript?.strategy ?? null,
          transcriptDegradation: written.transcriptDegradation,
          videoDownloaded: !transcribesAudio && mediaDownloaded,
          audioDownloaded: transcribesAudio && mediaDownloaded,
          transcripts: written.transcripts.map(({ cues, ...row }) => row),
        },
        null,
        2,
      ),
    );

    return 0;
  } catch (error) {
    if (error instanceof UnsupportedSourceError) {
      writeStderr(error.message);
      return 1;
    }
    throw error;
  } finally {
    await fs.rm(workDir, { recursive: true, force: true });
  }
}

runMain(import.meta.url, runTranscriptCli);
