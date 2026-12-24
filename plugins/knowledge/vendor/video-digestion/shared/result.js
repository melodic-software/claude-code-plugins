export function ok(data, operation, context, durationMs) {
  return { success: true, data, error: null, operation, durationMs, context };
}

export function fail(error, operation, context, durationMs) {
  return { success: false, data: null, error, operation, durationMs, context };
}

export async function timed(operation, context, fn) {
  const start = performance.now();
  try {
    const data = await fn();
    return ok(data, operation, context, performance.now() - start);
  } catch (e) {
    const msg = e instanceof Error ? e.message : String(e);
    return fail(msg, operation, context, performance.now() - start);
  }
}
