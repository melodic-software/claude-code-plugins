/**
 * Proper-noun repair over platform-ASR captions (the `captions+repair`
 * strategy).
 *
 * Platform ASR corrupts exactly the proper nouns downstream research and
 * synthesis depend on ("Clawed code" for "Claude Code"); the post's own text
 * (yt-dlp `description` = the full post body) and its harvested links carry
 * the correctly-spelled forms because the author typed them. That per-post
 * vocabulary is the repair lexicon.
 *
 * The repair is deterministic and deliberately conservative: a run of cue
 * words is replaced only when it equals a lexicon term after normalization
 * (case/punctuation-insensitive — restores the author's casing), or when it
 * sits within a small length-scaled Damerau-Levenshtein distance of EXACTLY
 * one term (mishearing repair). Ambiguity or distance beyond the bound keeps
 * the ASR text.
 */

/** @import { HarvestedLink } from '../harvesting/models.js' */

const STOPWORDS = new Set([
  "a", "an", "and", "are", "as", "at", "be", "but", "by", "for", "from", "has",
  "have", "he", "her", "his", "i", "if", "in", "is", "it", "its", "of", "on",
  "or", "our", "she", "so", "that", "the", "their", "them", "these", "they",
  "this", "to", "was", "we", "were", "what", "when", "where", "which", "who",
  "will", "with", "you", "your",
]);

const LINK_SEGMENT_NOISE = new Set(["www", "index", "html", "status", "watch"]);

const TERM_MAX_LENGTH = 60;

function normalizeKey(text) {
  return text.toLowerCase().replace(/[^a-z0-9]+/g, "");
}

function stripEdgePunctuation(token) {
  return token.replace(/^[^A-Za-z0-9@#]+/, "").replace(/[^A-Za-z0-9+]+$/, "");
}

function isProperNounShaped(word) {
  if (word.length < 2 || word.length > TERM_MAX_LENGTH) return false;
  if (word.startsWith("@") || word.startsWith("#")) return true;
  if (/[A-Za-z]/.test(word) && /\d/.test(word)) return true;
  if (/^[A-Z]{2,}$/.test(word)) return true;
  if (/[a-z][A-Z]/.test(word)) return true;
  if (/^[A-Z][a-z'’-]+$/.test(word) && word.length >= 3) {
    return !STOPWORDS.has(word.toLowerCase());
  }
  return false;
}

/**
 * Build the repair lexicon from the video title, the post text and its
 * harvested links. Title terms win over description terms, and both win over
 * link-derived terms, on a key collision (the author's casing beats a
 * lowercased URL slug).
 *
 * @param {string} description - the post text (yt-dlp `description`)
 * @param {readonly HarvestedLink[]} [harvestedLinks]
 * @param {string} [title] - the video title (yt-dlp `title`)
 * @returns {string[]} lexicon terms, single words and multi-word phrases
 */
export function buildRepairLexicon(description, harvestedLinks = [], title = "") {
  /** @type {Map<string, string>} */
  const byKey = new Map();
  /** @param {string} term */
  const add = (term) => {
    const key = normalizeKey(term);
    if (key.length < 2 || term.length > TERM_MAX_LENGTH) return;
    if (!byKey.has(key)) byKey.set(key, term);
  };

  for (const text of [title, description]) {
    const tokens = (text ?? "").split(/\s+/).map(stripEdgePunctuation).filter(Boolean);

    /** @type {string[]} */
    let run = [];
    const flushRun = () => {
      if (run.length >= 2) add(run.join(" "));
      run = [];
    };
    for (const token of tokens) {
      if (/^[A-Z][A-Za-z0-9'’.-]*$/.test(token) && !STOPWORDS.has(token.toLowerCase())) {
        run.push(token);
      } else {
        flushRun();
      }
    }
    flushRun();

    for (const token of tokens) {
      if (isProperNounShaped(token)) {
        add(token.replace(/^[@#]/, ""));
      }
    }
  }

  for (const link of harvestedLinks) {
    /** @type {URL} */
    let parsed;
    try {
      parsed = new URL(link.url);
    } catch {
      continue;
    }
    const hostLabels = parsed.hostname.toLowerCase().split(".");
    for (const label of hostLabels.slice(0, -1)) {
      if (label.length >= 3 && !LINK_SEGMENT_NOISE.has(label)) add(label);
    }
    for (const rawSegment of parsed.pathname.split("/")) {
      let segment;
      try {
        segment = decodeURIComponent(rawSegment);
      } catch {
        segment = rawSegment;
      }
      if (
        segment.length >= 3 &&
        /^[A-Za-z0-9_.-]+$/.test(segment) &&
        !/^\d+$/.test(segment) &&
        !LINK_SEGMENT_NOISE.has(segment.toLowerCase())
      ) {
        add(segment);
      }
    }
  }

  return [...byKey.values()];
}

/**
 * Optimal-string-alignment (Damerau-Levenshtein with adjacent transposition)
 * distance — transpositions are the dominant ASR-mishearing edit shape
 * ("clawed"/"claude" is 2 with transposition, 3 without).
 *
 * @param {string} a
 * @param {string} b
 * @returns {number}
 */
export function osaDistance(a, b) {
  const rows = a.length + 1;
  const cols = b.length + 1;
  /** @type {number[][]} */
  const dp = Array.from({ length: rows }, () => new Array(cols).fill(0));
  for (let i = 0; i < rows; i += 1) dp[i][0] = i;
  for (let j = 0; j < cols; j += 1) dp[0][j] = j;
  for (let i = 1; i < rows; i += 1) {
    for (let j = 1; j < cols; j += 1) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      dp[i][j] = Math.min(dp[i - 1][j] + 1, dp[i][j - 1] + 1, dp[i - 1][j - 1] + cost);
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) {
        dp[i][j] = Math.min(dp[i][j], dp[i - 2][j - 2] + 1);
      }
    }
  }
  return dp[rows - 1][cols - 1];
}

/**
 * Whether {@link osaDistance} is at most `bound`, filling three rows and giving up once two
 * rows in a row exceed it (a transposition reads two rows back).
 *
 * @param {string} a
 * @param {string} b
 * @param {number} bound
 * @returns {boolean}
 */
function withinOsaDistance(a, b, bound) {
  const cols = b.length + 1;
  let twoBack = new Array(cols).fill(0);
  let previous = Array.from({ length: cols }, (_, j) => j);
  let current = new Array(cols).fill(0);
  let previousMin = 0;
  for (let i = 1; i <= a.length; i += 1) {
    current[0] = i;
    let rowMin = i;
    for (let j = 1; j < cols; j += 1) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      let value = Math.min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost);
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) {
        value = Math.min(value, twoBack[j - 2] + 1);
      }
      current[j] = value;
      if (value < rowMin) rowMin = value;
    }
    if (rowMin > bound && previousMin > bound) return false;
    previousMin = rowMin;
    [twoBack, previous, current] = [previous, current, twoBack];
  }
  return previous[cols - 1] <= bound;
}

function fuzzyThreshold(keyLength) {
  if (keyLength < 5) return 0;
  if (keyLength <= 8) return 1;
  if (keyLength <= 12) return 2;
  return 3;
}

/**
 * @typedef {Object} LexiconEntry
 * @property {string} term - replacement text (author's spelling)
 * @property {string} key - normalized comparison key
 * @property {number} wordCount
 */

/**
 * @param {readonly string[]} lexicon
 * @returns {LexiconEntry[]}
 */
function compileLexicon(lexicon) {
  /** @type {LexiconEntry[]} */
  const entries = [];
  for (const term of lexicon) {
    const key = normalizeKey(term);
    if (key.length >= 2) {
      entries.push({ term, key, wordCount: term.split(/\s+/).length });
    }
  }
  return entries;
}

/**
 * The lexicon entry a window's key resolves to: the first exact one, else the only fuzzy one.
 * Results are kept for the matcher's life, because spoken text repeats its windows.
 *
 * @param {readonly LexiconEntry[]} entries
 * @returns {(windowKey: string) => LexiconEntry|null}
 */
function createMatcher(entries) {
  /** @type {Map<string, LexiconEntry>} */
  const exact = new Map();
  for (const entry of entries) {
    if (!exact.has(entry.key)) exact.set(entry.key, entry);
  }
  const fuzzy = entries
    .map((entry) => ({ entry, bound: fuzzyThreshold(entry.key.length) }))
    .filter(({ bound }) => bound > 0);

  /** @param {string} windowKey */
  const resolve = (windowKey) => {
    const hit = exact.get(windowKey);
    if (hit) return hit;
    /** @type {LexiconEntry|null} */
    let only = null;
    for (const { entry, bound } of fuzzy) {
      if (
        Math.abs(entry.key.length - windowKey.length) <= bound &&
        withinOsaDistance(entry.key, windowKey, bound)
      ) {
        if (only) return null;
        only = entry;
      }
    }
    return only;
  };

  /** @type {Map<string, LexiconEntry|null>} */
  const resolved = new Map();
  return (windowKey) => {
    let match = resolved.get(windowKey);
    if (match === undefined) {
      match = resolve(windowKey);
      resolved.set(windowKey, match);
    }
    return match;
  };
}

/**
 * @typedef {Object} RepairResult
 * @property {string} text
 * @property {number} replacementCount
 */

function repairTextCompiled(text, matchWindow, maxWordCount) {
  const parts = text.split(/(\s+)/);
  /** @type {number[]} */
  const wordIndexes = [];
  for (let i = 0; i < parts.length; i += 1) {
    if (parts[i] && !/^\s+$/.test(parts[i])) wordIndexes.push(i);
  }

  let replacementCount = 0;
  let wordPos = 0;
  while (wordPos < wordIndexes.length) {
    let advanced = false;
    for (let size = Math.min(maxWordCount, wordIndexes.length - wordPos); size >= 1; size -= 1) {
      const firstPart = wordIndexes[wordPos];
      const lastPart = wordIndexes[wordPos + size - 1];
      const windowText = parts.slice(firstPart, lastPart + 1).join("");
      const core = stripEdgePunctuation(windowText);
      if (!core) continue;
      const windowKey = normalizeKey(core);
      if (windowKey.length < 4) continue;

      const match = matchWindow(windowKey);
      if (!match) continue;
      if (core !== match.term) {
        const prefixEnd = windowText.indexOf(core);
        const prefix = windowText.slice(0, prefixEnd);
        const suffix = windowText.slice(prefixEnd + core.length);
        parts[firstPart] = `${prefix}${match.term}${suffix}`;
        for (let i = firstPart + 1; i <= lastPart; i += 1) parts[i] = "";
        replacementCount += 1;
      }
      wordPos += size;
      advanced = true;
      break;
    }
    if (!advanced) wordPos += 1;
  }

  return { text: parts.join(""), replacementCount };
}

/**
 * Repair a single text against the lexicon.
 *
 * @param {string} text
 * @param {readonly string[]} lexicon
 * @returns {RepairResult}
 */
export function repairProperNouns(text, lexicon) {
  const { cues, replacementCount } = repairCues([{ text }], lexicon);
  return { text: cues[0].text, replacementCount };
}

/**
 * Repair every cue's text; timestamps are untouched.
 *
 * @template {{ text: string }} T
 * @param {readonly T[]} cues
 * @param {readonly string[]} lexicon
 * @returns {{ cues: T[], replacementCount: number }}
 */
export function repairCues(cues, lexicon) {
  const entries = compileLexicon(lexicon);
  if (entries.length === 0) {
    return { cues: [...cues], replacementCount: 0 };
  }
  const matchWindow = createMatcher(entries);
  const maxWordCount = Math.max(...entries.map((entry) => entry.wordCount));
  let replacementCount = 0;
  const repaired = cues.map((cue) => {
    const result = repairTextCompiled(cue.text, matchWindow, maxWordCount);
    replacementCount += result.replacementCount;
    return result.text === cue.text ? cue : { ...cue, text: result.text };
  });
  return { cues: repaired, replacementCount };
}
