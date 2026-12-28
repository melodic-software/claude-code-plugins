export function unpackOptions(rest, keys, matchKeys = null) {
  const first = rest[0];
  const isObject =
    rest.length === 1 &&
    first &&
    typeof first === "object" &&
    !Array.isArray(first) &&
    !(first instanceof Set);
  if (isObject && (!matchKeys || matchKeys.some((key) => key in first))) {
    return first;
  }
  return Object.fromEntries(keys.map((key, index) => [key, rest[index]]));
}
