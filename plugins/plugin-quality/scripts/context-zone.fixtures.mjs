// GENERATED from lib/context-zone.fixtures.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
const NOW = Math.floor(Date.parse('2026-10-03T18:00:00Z') / 1000)
const FRESH = '2026-10-03T18:05:00Z'
const LONG_SID = 's'.repeat(129)
const snap = (extra = {}) => ({
  captured_at: '2026-10-03T17:55:00Z',
  valid_until: FRESH,
  session_id: 's1',
  zone: 'moderate',
  context_window: { used_percentage: 40, basis_source: 'auto_compact' },
  ...extra,
})
const at = (name, snapshot, expect, extra = {}) => ({ name, sid: 's1', now: NOW, snapshot, expect, ...extra })

export default [
  at('fresh light', snap({ zone: 'light' }), 'light'),
  at('fresh moderate', snap(), 'moderate'),
  at('fresh heavy', snap({ zone: 'heavy' }), 'heavy'),
  at('one second before valid_until is fresh', snap({ valid_until: '2026-10-03T18:00:01Z' }), 'moderate'),
  at('valid_until equal to now is expired', snap({ valid_until: '2026-10-03T18:00:00Z' }), 'unknown'),
  at('valid_until in the past is expired', snap({ valid_until: '2026-10-03T17:59:59Z' }), 'unknown'),
  at('valid_until missing', snap({ valid_until: undefined }), 'unknown'),
  at('valid_until null', snap({ valid_until: null }), 'unknown'),
  at('valid_until a number', snap({ valid_until: NOW + 300 }), 'unknown'),
  at('valid_until not ISO seconds', snap({ valid_until: 'tomorrow' }), 'unknown'),
  at('valid_until date only', snap({ valid_until: '2026-10-04' }), 'unknown'),
  at('valid_until hour 24 is not a real time', snap({ valid_until: '2026-10-03T24:00:00Z' }), 'unknown'),
  at('valid_until day 31 of a 30-day month', snap({ valid_until: '2026-11-31T18:05:00Z' }), 'unknown'),
  at('valid_until with milliseconds', snap({ valid_until: '2026-10-03T18:05:00.000Z' }), 'unknown'),
  at('session_id mismatch', snap({ session_id: 'someone-else' }), 'unknown'),
  at('session_id missing', snap({ session_id: undefined }), 'unknown'),
  at('zone missing', snap({ zone: undefined }), 'unknown'),
  at('zone published as unknown', snap({ zone: 'unknown' }), 'unknown'),
  at('zone not a word', snap({ zone: 'toString' }), 'unknown'),
  at('zone a number', snap({ zone: 1 }), 'unknown'),
  at('legacy word smart', snap({ zone: 'smart' }), 'light'),
  at('legacy word acceptable', snap({ zone: 'acceptable' }), 'moderate'),
  at('legacy word dumb', snap({ zone: 'dumb' }), 'heavy'),
  at('snapshot absent', null, 'unknown'),
  at('snapshot unparsable', { raw: 'torn{not json' }, 'unknown'),
  at('snapshot an array', { raw: '[]' }, 'unknown'),
  at('hostile session id', null, 'unknown', {
    sid: '../zones',
    plant: { 'context-usage/zones.json': snap({ session_id: '../zones' }) },
  }),
  at('empty session id', null, 'unknown', { sid: '', plant: { 'context-usage/context/.json': snap({ session_id: '' }) } }),
  at('128-character session id', snap({ session_id: LONG_SID.slice(1) }), 'moderate', { sid: LONG_SID.slice(1) }),
  at('129-character session id', snap({ session_id: LONG_SID }), 'unknown', { sid: LONG_SID }),
  at('snapshot only under the legacy directory', snap({ zone: 'heavy' }), 'heavy', { dir: 'context-guard' }),
  at('expired snapshot under the legacy directory', snap({ valid_until: '2026-10-03T17:59:59Z' }), 'unknown', { dir: 'context-guard' }),
]
