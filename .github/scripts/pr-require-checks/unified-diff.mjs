function lcsTable(a, b) {
  const width = b.length + 1;
  const common = new Uint32Array((a.length + 1) * width);
  for (let i = a.length - 1; i >= 0; i -= 1) {
    for (let j = b.length - 1; j >= 0; j -= 1) {
      common[i * width + j] =
        a[i] === b[j]
          ? common[(i + 1) * width + j + 1] + 1
          : Math.max(common[(i + 1) * width + j], common[i * width + j + 1]);
    }
  }
  return { width, common };
}

function editScript(a, b) {
  const { width, common } = lcsTable(a, b);
  const ops = [];
  let i = 0;
  let j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] === b[j]) {
      ops.push([" ", a[i]]);
      i += 1;
      j += 1;
    } else if (
      i < a.length &&
      (j === b.length || common[(i + 1) * width + j] >= common[i * width + j + 1])
    ) {
      ops.push(["-", a[i]]);
      i += 1;
    } else {
      ops.push(["+", b[j]]);
      j += 1;
    }
  }
  return ops;
}

function opPositions(ops) {
  const at = [];
  let old = 1;
  let now = 1;
  for (const [kind] of ops) {
    at.push([old, now]);
    if (kind !== "+") old += 1;
    if (kind !== "-") now += 1;
  }
  return at;
}

function appendHunk(lines, ops, at, start, end) {
  const hunk = ops.slice(start, end);
  const oldCount = hunk.filter(([kind]) => kind !== "+").length;
  const newCount = hunk.filter(([kind]) => kind !== "-").length;
  lines.push(
    `@@ -${at[start][0] - (oldCount ? 0 : 1)},${oldCount} +${at[start][1] - (newCount ? 0 : 1)},${newCount} @@`,
  );
  for (const [kind, line] of hunk) lines.push(`${kind}${line}`);
}

export function unifiedDiff(path, before, after) {
  if (!before.endsWith("\n") || !after.endsWith("\n"))
    throw new Error(`${path} does not end with a newline`);
  const ops = editScript(before.slice(0, -1).split("\n"), after.slice(0, -1).split("\n"));
  const changed = ops.flatMap(([kind], i) => (kind === " " ? [] : [i]));
  if (changed.length === 0) return "";
  const at = opPositions(ops);
  const lines = [`diff --git a/${path} b/${path}`, `--- a/${path}`, `+++ b/${path}`];
  let i = 0;
  while (i < changed.length) {
    const start = Math.max(0, changed[i] - 3);
    let end = Math.min(ops.length, changed[i] + 4);
    let j = i + 1;
    while (j < changed.length && changed[j] - 3 <= end) {
      end = Math.min(ops.length, changed[j] + 4);
      j += 1;
    }
    appendHunk(lines, ops, at, start, end);
    i = j;
  }
  return `${lines.join("\n")}\n`;
}
