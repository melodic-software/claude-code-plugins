import path from "node:path";

/** @typedef {'source'|'research'|'keyFrames'|'recommendations'|'verification'|'runState'} LaneKey */

/** @type {Readonly<Record<LaneKey, string>>} */
export const LANES = Object.freeze({
  source: "source",
  research: "research",
  keyFrames: "key-frames",
  recommendations: "recommendations",
  verification: "verification",
  runState: "run-state",
});

/**
 * @param {string} sliceDir
 * @param {string} lane
 * @param {...string} rest
 * @returns {string}
 */
export function lanePath(sliceDir, lane, ...rest) {
  return path.join(sliceDir, lane, ...rest);
}
