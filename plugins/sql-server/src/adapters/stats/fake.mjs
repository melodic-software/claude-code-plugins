/** @returns {import('../../kernel/ports/ports.mjs').StatsSink & { metrics: object[] }} */
export function createFakeStatsSink() {
  const metrics = [];
  return { metrics, record: (metric) => metrics.push(metric) };
}
