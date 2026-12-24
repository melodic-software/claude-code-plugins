import { spawnSync } from "node:child_process";
import { existsSync, statSync } from "node:fs";
import { extname } from "node:path";

import { createLogger } from "../shared/logger.js";
import { normalizeSpawnPath, resolveSpawnInputPath } from "../shared/process.js";

export const DEFAULT_TILE = "4x4";
export const DEFAULT_CANVAS_WIDTH = 1280;
export const DEFAULT_CANVAS_HEIGHT = 720;
export const DEFAULT_CELL_PADDING = 4;
export const DEFAULT_BACKGROUND = "#1a1a1a";
export const DEFAULT_LABEL_COLOR = "white";
export const DEFAULT_POINT_SIZE = 10;
export const DEFAULT_LABEL_FORMAT = "%f";
export const DEFAULT_MAGICK_TIMEOUT_MS = 60_000;

export function computeMontageGeometry(
  tile,
  canvasWidth = DEFAULT_CANVAS_WIDTH,
  canvasHeight = DEFAULT_CANVAS_HEIGHT,
  padding = DEFAULT_CELL_PADDING,
) {
  const [cols, rows] = tile.split("x").map((part) => Number.parseInt(part, 10));
  const cellWidth = Math.floor(canvasWidth / cols);
  const cellHeight = Math.floor(canvasHeight / rows);
  return `${cellWidth}x${cellHeight}+${padding}+${padding}`;
}

export function contactSheetPagePaths(outputPath, frameCount, tile = DEFAULT_TILE) {
  const [cols, rows] = tile.split("x").map((part) => Number.parseInt(part, 10));
  const perSheet = cols * rows;
  if (!(perSheet > 0) || frameCount <= perSheet) return [outputPath];
  const ext = extname(outputPath);
  const stem = outputPath.slice(0, outputPath.length - ext.length);
  return Array.from({ length: Math.ceil(frameCount / perSheet) }, (_, i) => `${stem}-${i}${ext}`);
}

export function normalizeMagickPath(filePath) {
  return normalizeSpawnPath(filePath);
}

export async function createContactSheet(
  framePaths,
  outputPath,
  {
    tile = DEFAULT_TILE,
    canvasWidth = DEFAULT_CANVAS_WIDTH,
    canvasHeight = DEFAULT_CANVAS_HEIGHT,
    cellPadding = DEFAULT_CELL_PADDING,
    background = DEFAULT_BACKGROUND,
    labelColor = DEFAULT_LABEL_COLOR,
    pointSize = DEFAULT_POINT_SIZE,
    labelFormat = DEFAULT_LABEL_FORMAT,
    timeoutMs = DEFAULT_MAGICK_TIMEOUT_MS,
  } = {},
  { spawnSync: spawnMagick = spawnSync, log = createLogger() } = {},
) {
  if (framePaths.length === 0) {
    log.warn("contact-sheet: no input frames — skipping");
    return null;
  }

  log.info(`contact-sheet: starting (${framePaths.length} frames → ${outputPath})`);

  const geometry = computeMontageGeometry(tile, canvasWidth, canvasHeight, cellPadding);
  const pagePaths = contactSheetPagePaths(outputPath, framePaths.length, tile);
  const perPage = Math.ceil(framePaths.length / pagePaths.length);

  for (const [page, pagePath] of pagePaths.entries()) {
    const inputFiles = framePaths
      .slice(page * perPage, (page + 1) * perPage)
      .map((framePath) => resolveSpawnInputPath(framePath));
    const montageArgs = [
      "montage",
      ...inputFiles,
      "-tile",
      tile,
      "-geometry",
      geometry,
      "-background",
      background,
      "-fill",
      labelColor,
      "-pointsize",
      String(pointSize),
      "-label",
      labelFormat,
      resolveSpawnInputPath(pagePath),
    ];

    const result = spawnMagick("magick", montageArgs, {
      stdio: "pipe",
      timeout: timeoutMs,
    });

    if (result.status !== 0) {
      const err = result.stderr?.toString().substring(0, 200) || "unknown";
      log.warn(`contact-sheet: magick failed — ${err}`);
      return null;
    }
  }

  const sizeKB = Math.round(
    pagePaths.reduce((total, path) => total + (existsSync(path) ? statSync(path).size : 0), 0) /
      1024,
  );
  log.info(
    `contact-sheet: complete ${framePaths.length} frames → ${pagePaths.length} sheet(s), ${sizeKB}KB`,
  );

  return {
    outputPath: pagePaths[0],
    pagePaths,
    inputPaths: [...framePaths],
    tile,
    frameCount: framePaths.length,
  };
}
