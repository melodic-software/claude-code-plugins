/**
 * @typedef {import('@melodic/video-digestion/frames/models').FrameCandidate} FrameCandidate
 * @typedef {import('@melodic/video-digestion/frames/models').ContactSheet} ContactSheet
 */

/**
 * @typedef {Object} TranscriptCue
 * @property {number} startSec
 * @property {number} endSec
 * @property {string} text
 */

/**
 * @typedef {Object} DensificationWindow
 * @property {number} startSec
 * @property {number} endSec
 * @property {number} densityMultiplier
 * @property {string} reason
 */

/**
 * @typedef {Object} SelectedFrame
 * @property {string} path
 * @property {string} file
 * @property {number|null} timestampSec
 * @property {FrameCandidate['timestampSource']} [timestampSource]
 * @property {FrameCandidate['timestampMethod']} [timestampMethod]
 * @property {FrameCandidate['timestampErrorSec']} [timestampErrorSec]
 * @property {number} priorityScore
 * @property {boolean} textDense
 * @property {'1280x720'|'1920x1080'} readResolution
 * @property {boolean} [likelyDuplicate]
 * @property {boolean} [isInterval]
 */

/**
 * @typedef {Object} InterleavedReadItem
 * @property {'transcript'|'frame'} kind
 * @property {number|null} timestampSec
 * @property {string} [transcriptText]
 * @property {SelectedFrame} [frame]
 */

/**
 * @typedef {Object} WatchingSelectionState
 * @property {FrameCandidate[]} sceneFrames
 * @property {FrameCandidate[]} uniqueFrames
 * @property {DensificationWindow[]} densificationWindows
 * @property {SelectedFrame[]} selectedFrames
 * @property {ContactSheet[]} contactSheets
 * @property {InterleavedReadItem[]} interleavedTimeline
 * @property {import('./compute-coverage-plan.js').CoveragePlan} [coveragePlan]
 * @property {number} [targetMinFrames]
 * @property {boolean} [highVolume]
 * @property {number} [durationSec]
 * @property {number|null} [probedDurationSec]
 * @property {boolean} overCap
 * @property {number} candidateCount
 */

export {};
