export const bowSide = (from, to) =>
  (Math.floor(from.x) + Math.floor(from.y) + Math.floor(to.x) + Math.floor(to.y)) % 2 === 0 ? 1 : -1;

export function cursorPoint(from, to, bow, u) {
  u = Math.min(Math.max(u, 0), 1);
  const e = u < 0.5 ? 4 * u * u * u : 1 - ((-2 * u + 2) * (-2 * u + 2) * (-2 * u + 2)) / 2;
  const s = 1 - e;
  const dx = to.x - from.x, dy = to.y - from.y;
  const [b0, b1] = bow ?? [0, 0];
  const p1 = { x: from.x + dx / 3 - b0 * dy, y: from.y + dy / 3 + b0 * dx };
  const p2 = { x: from.x + (2 * dx) / 3 - b1 * dy, y: from.y + (2 * dy) / 3 + b1 * dx };
  const at = (k) => s * s * s * from[k] + 3 * s * s * e * p1[k] + 3 * s * e * e * p2[k] + e * e * e * to[k];
  return { x: at('x'), y: at('y') };
}
