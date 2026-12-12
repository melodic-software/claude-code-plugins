import { AuditUnavailableError } from '../../kernel/ports/audit-record.mjs';

/**
 * An AuditSink in memory. events holds each record as { type, ...record } in order.
 * - pendingFault: 'write' rejects before anything is kept; 'fsync' keeps the record, then rejects
 *   naming its id, as a write that landed but could not be synced.
 * - outcomeFault: true rejects every outcome and keeps nothing.
 *
 * @param {{ pendingFault?: 'write' | 'fsync', outcomeFault?: boolean }} [options]
 * @returns {import('../../kernel/ports/ports.mjs').AuditSink & { events: object[] }}
 */
export function createFakeAuditSink({ pendingFault, outcomeFault = false } = {}) {
  const events = [];
  let sequence = 0;
  return {
    events,
    async pending(record) {
      if (pendingFault === 'write') throw new AuditUnavailableError('write failed', 'fake');
      sequence += 1;
      const id = `pending-${sequence}`;
      events.push({ type: 'pending', id, ...record });
      if (pendingFault === 'fsync') throw new AuditUnavailableError('fsync failed', 'fake', { pendingId: id });
      return { id };
    },
    async outcome(record) {
      if (outcomeFault) throw new AuditUnavailableError('write failed', 'fake');
      events.push({ type: 'outcome', ...record });
    },
    async textDropped(record) {
      events.push({ type: 'text-dropped', ...record });
    },
    async unresolved() {
      const closed = new Set(events.filter(({ type }) => type === 'outcome').map(({ pendingId }) => pendingId));
      const records = events
        .filter(({ type, id }) => type === 'pending' && !closed.has(id))
        .map(({ environment, id }) => ({ environment, id, time: '1970-01-01T00:00:00.000Z' }));
      return { records, corruptLines: 0 };
    },
  };
}
