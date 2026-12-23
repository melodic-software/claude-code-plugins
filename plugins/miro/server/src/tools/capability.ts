export function hasCapability<T, K extends PropertyKey>(
  value: T,
  method: K,
): value is Extract<T, Record<K, (...args: never[]) => unknown>> {
  return typeof (value as Record<K, unknown>)[method] === "function";
}
