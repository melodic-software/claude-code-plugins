/**
 * Maps items from `source` until `limit` results are collected, dropping any that map to undefined.
 * Stops right after the last one, so no further page is fetched.
 */
export async function collectUpTo<T, R>(
  source: AsyncIterable<T>,
  limit: number,
  map: (item: T) => R | undefined,
): Promise<R[]> {
  const results: R[] = [];
  for await (const item of source) {
    const result = map(item);
    if (result !== undefined) results.push(result);
    if (results.length >= limit) break;
  }
  return results;
}
