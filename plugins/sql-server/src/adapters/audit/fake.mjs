/** @returns {import('../../kernel/ports/ports.mjs').AuditSink & { events: object[] }} */
export function createFakeAuditSink() {
  const events = [];
  return { events, record: (event) => events.push(event) };
}
