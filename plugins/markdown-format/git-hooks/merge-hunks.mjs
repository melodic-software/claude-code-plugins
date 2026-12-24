import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";

const [rangesPath, pairsPath, findingsPath, mappedPath, ...mirrors] = process.argv.slice(2);
const NEWLINE = 0x0a;
const MAX_DIFF_BYTES = 67_108_864;
const HUNK_RE = /^@@ -([0-9]+)(?:,([0-9]+))? \+([0-9]+)(?:,([0-9]+))? @@/;
const FINDING_RE = /^(.*?):([0-9]+): (.*)$/;
const DIFF_COMMAND =
  "-c core.quotePath=false diff --no-index --no-color --no-ext-diff --no-textconv -U0 --inter-hunk-context=0 --text --".split(
    " ",
  );

const isBlankLine = (line) => /^[\t \r\n]*$/.test(line.toString("utf8"));
const countNonBlank = (lines, start, count) =>
  lines.slice(start, start + count).filter((line) => !isBlankLine(line)).length;
const isInRanges = (ranges, line) => ranges.some(([first, last]) => line >= first && line <= last);

function fail(message) {
  process.stderr.write(`markdown-format: ${message}\n`);
  process.exit(2);
}

function addToGroup(groups, key, value) {
  const group = groups.get(key) ?? [];
  group.push(value);
  groups.set(key, group);
}

function readRanges() {
  const rangesByFile = new Map();
  for (const line of readFileSync(rangesPath, "utf8").split(/\r?\n/)) {
    const [file, first, last] = line.split("\t");
    if (last !== undefined) {
      addToGroup(rangesByFile, file, [Number(first), Number(last)]);
    }
  }
  return rangesByFile;
}

function readFindings() {
  const findingsByFile = new Map();
  for (const line of readFileSync(findingsPath, "utf8").split(/\r?\n/)) {
    const [, file, number, message] = FINDING_RE.exec(line) ?? [];
    if (file !== undefined) {
      addToGroup(findingsByFile, file, { line: Number(number), message });
    }
  }
  return findingsByFile;
}

function readPairs() {
  const tokens = readFileSync(pairsPath, "utf8").split("\0");
  const pairs = [];
  for (let at = 0; at + 1 < tokens.length; at += 2) {
    const mirror = mirrors[Number(tokens[at])];
    const file = tokens[at + 1];
    if (file) {
      pairs.push({ file, originalPath: resolve(file), fixedPath: join(mirror, file) });
    }
  }
  return pairs;
}

function splitLines(buffer) {
  const lines = [];
  let start = 0;
  while (start < buffer.length) {
    const newline = buffer.indexOf(NEWLINE, start);
    const end = newline < 0 ? buffer.length : newline + 1;
    lines.push(buffer.subarray(start, end));
    start = end;
  }
  return lines;
}

function parseHunk(line) {
  const match = HUNK_RE.exec(line);
  if (!match) {
    return null;
  }
  const [oldStart, oldCount, newStart, newCount] = match.slice(1).map((text) => Number(text ?? 1));
  return {
    oldStart,
    oldCount,
    newStart,
    newCount,
    oldIndex: oldCount === 0 ? oldStart : oldStart - 1,
    newIndex: newCount === 0 ? newStart : newStart - 1,
  };
}

function parseHunks(diff) {
  const hunks = [];
  let oldLeft = 0;
  let newLeft = 0;
  for (const line of diff.split("\n")) {
    const isBody = oldLeft > 0 || newLeft > 0;
    if (isBody && /^[-+ \\]/.test(line)) {
      if (/^[- ]/.test(line)) {
        oldLeft--;
      }
      if (/^[+ ]/.test(line)) {
        newLeft--;
      }
      continue;
    }
    const hunk = parseHunk(line);
    if (!hunk) {
      continue;
    }
    hunks.push(hunk);
    oldLeft = hunk.oldCount;
    newLeft = hunk.newCount;
  }
  return hunks;
}

function readHunks({ file, originalPath, fixedPath }) {
  const { error, status, stdout } = spawnSync("git", [...DIFF_COMMAND, originalPath, fixedPath], {
    encoding: "utf8",
    maxBuffer: MAX_DIFF_BYTES,
  });
  if (error || (status !== 0 && status !== 1)) {
    fail(`git diff failed for ${file}`);
  }
  const hunks = parseHunks(stdout);
  if (hunks.length === 0) {
    fail(`failed to parse diff hunks for ${file}`);
  }
  return hunks;
}

function replacesLinesInPlace(hunk, originalLines, fixedLines) {
  const { oldCount, newCount, oldIndex, newIndex } = hunk;
  if (oldCount === 0 || oldCount !== newCount) {
    return false;
  }
  return originalLines
    .slice(oldIndex, oldIndex + oldCount)
    .every((line, at) => isBlankLine(line) === isBlankLine(fixedLines[newIndex + at]));
}

function isHunkAllowed(hunk, { originalLines, fixedLines, ranges }) {
  const { oldStart, oldCount, newCount, oldIndex, newIndex } = hunk;
  const fixedText = countNonBlank(fixedLines, newIndex, newCount);
  if (oldCount === 0) {
    const touchesRange = isInRanges(ranges, oldStart || 1) || isInRanges(ranges, oldStart + 1);
    return fixedText === 0 && touchesRange;
  }
  const oldNumbers = Array.from({ length: oldCount }, (_, at) => oldStart + at);
  return (
    countNonBlank(originalLines, oldIndex, oldCount) <= fixedText &&
    oldNumbers.every((number) => isInRanges(ranges, number))
  );
}

function mergeLineByLine(hunk, merge, { originalLines, fixedLines, ranges }) {
  const { oldStart, oldCount, oldIndex, newIndex } = hunk;
  let hasApplied = false;
  let hasSkipped = false;
  merge.chunks.push(...originalLines.slice(merge.copied, oldIndex));
  for (let at = 0; at < oldCount; at++) {
    const originalLine = originalLines[oldIndex + at];
    const fixedLine = fixedLines[newIndex + at];
    const isChanged = !originalLine.equals(fixedLine);
    const isTouched = isInRanges(ranges, oldStart + at);
    merge.chunks.push(isTouched ? fixedLine : originalLine);
    hasApplied ||= isTouched && isChanged;
    hasSkipped ||= !isTouched && isChanged;
    if (isTouched || !isChanged) {
      merge.lineMap[merge.fixed + at] = merge.written + at;
    }
  }
  merge.fixed += oldCount;
  merge.written += oldCount;
  merge.copied = oldIndex + oldCount;
  merge.applied += Number(hasApplied);
  merge.skipped += Number(hasSkipped);
}

function mergeWholeHunk(hunk, merge, { originalLines, fixedLines }) {
  const { oldCount, newCount, oldIndex, newIndex } = hunk;
  for (let at = 0; at < newCount; at++) {
    merge.lineMap[merge.fixed++] = merge.written++;
  }
  merge.chunks.push(
    ...originalLines.slice(merge.copied, oldIndex),
    ...fixedLines.slice(newIndex, newIndex + newCount),
  );
  merge.copied = oldIndex + oldCount;
  merge.applied++;
}

function mergeHunks(hunks, texts) {
  const { originalLines, fixedLines } = texts;
  const merge = {
    chunks: [],
    lineMap: [],
    applied: 0,
    skipped: 0,
    copied: 0,
    fixed: 1,
    written: 1,
  };
  let original = 1;
  for (const hunk of hunks) {
    for (; original <= hunk.oldIndex; original++) {
      merge.lineMap[merge.fixed++] = merge.written++;
    }
    original += hunk.oldCount;
    if (replacesLinesInPlace(hunk, originalLines, fixedLines)) {
      mergeLineByLine(hunk, merge, texts);
    } else if (isHunkAllowed(hunk, texts)) {
      mergeWholeHunk(hunk, merge, texts);
    } else {
      merge.skipped++;
      merge.fixed += hunk.newCount;
      merge.written += hunk.oldCount;
    }
  }
  while (merge.fixed <= fixedLines.length) {
    merge.lineMap[merge.fixed++] = merge.written++;
  }
  merge.chunks.push(...originalLines.slice(merge.copied));
  return merge;
}

function reportSkipped(file, skipped) {
  if (skipped === 0) {
    return;
  }
  const noun = skipped === 1 ? "hunk" : "hunks";
  process.stderr.write(
    `markdown-format: ${file}: skipped formatting drift on untouched lines (${skipped} ${noun})\n`,
  );
}

function mergeFile(pair, ranges) {
  const original = readFileSync(pair.originalPath);
  const fixed = readFileSync(pair.fixedPath);
  if (original.equals(fixed)) {
    return (line) => line;
  }
  const texts = { originalLines: splitLines(original), fixedLines: splitLines(fixed), ranges };
  const { chunks, lineMap, applied, skipped } = mergeHunks(readHunks(pair), texts);
  reportSkipped(pair.file, skipped);
  const merged = Buffer.concat(chunks);
  if (applied > 0 && !merged.equals(original)) {
    writeFileSync(pair.originalPath, merged);
  }
  return (line) => lineMap[line];
}

function mapFindings() {
  const rangesByFile = readRanges();
  const findingsByFile = readFindings();
  return readPairs().flatMap((pair) => {
    const writtenLineOf = mergeFile(pair, rangesByFile.get(pair.file) ?? []);
    return (findingsByFile.get(pair.file) ?? [])
      .map(({ line, message }) => ({ line: writtenLineOf(line), message }))
      .filter(({ line }) => line)
      .map(({ line, message }) => `${pair.file}:${line}: ${message}\n`);
  });
}

writeFileSync(mappedPath, mapFindings().join(""));
