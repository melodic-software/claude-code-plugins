const DIFF_HEADER_RE =
  /^(old mode|new mode|new file mode|deleted file mode|rename from|rename to|copy from|copy to|similarity index|dissimilarity index|index|---|\+\+\+|Binary files|GIT binary patch)(?: (.*))?$/;

function splitDiffSections(text) {
  const lines = text.split("\n");
  if (lines.at(-1) === "") lines.pop();
  const sections = [];
  for (const line of lines) {
    if (line.startsWith("diff --git ")) sections.push([line.slice("diff --git ".length)]);
    else if (sections.length) sections.at(-1).push(line);
    else return null;
  }
  return sections;
}

function applyDiffPathHeader(key, value, sides) {
  const path = value?.includes(" ") ? value.replace(/\t$/, "") : value;
  const prefix = key === "---" ? "a/" : "b/";
  if (path !== "/dev/null" && !path?.startsWith(prefix)) return false;
  if (path !== "/dev/null") sides[key === "---" ? "old" : "new"] = path.slice(2);
  return true;
}

function applyDiffRenameHeader(key, value, file, sides) {
  if (!value || value.startsWith('"')) return false;
  file.status = key.startsWith("rename") ? "renamed" : "copied";
  sides[key.endsWith("from") ? "from" : "to"] = value;
  return true;
}

function applyDiffHeaderLine(line, file, sides) {
  const [, key, value] = DIFF_HEADER_RE.exec(line) ?? [];
  if (key === undefined) return "invalid";
  if (key.endsWith("mode")) file.modes.push(line);
  if (key === "new file mode") file.status = "added";
  if (key === "deleted file mode") file.status = "removed";
  if (/^(rename|copy) /.test(key) && !applyDiffRenameHeader(key, value, file, sides))
    return "invalid";
  if ((key === "---" || key === "+++") && !applyDiffPathHeader(key, value, sides)) return "invalid";
  return key === "Binary files" || key === "GIT binary patch" ? "binary" : "ok";
}

function symmetricDiffName(names) {
  const half = (names.length - 5) / 2;
  const same = names.slice(2, 2 + half);
  return names === `a/${same} b/${same}` && !same.startsWith('"') ? same : undefined;
}

function parseDiffSection(names, rest) {
  const file = { status: "modified", modes: [] };
  const sides = {};
  let at = 0;
  let binary = false;
  for (; at < rest.length && !rest[at].startsWith("@@"); at += 1) {
    const kind = applyDiffHeaderLine(rest[at], file, sides);
    if (kind === "invalid") return null;
    if (kind === "binary") {
      binary = true;
      at = rest.length;
    }
  }
  file.filename = sides.to ?? sides.new ?? sides.old ?? symmetricDiffName(names);
  if (typeof file.filename !== "string") return null;
  if (sides.from !== undefined) file.previous_filename = sides.from;
  const hunks = binary ? [] : rest.slice(at);
  if (!binary) file.patch = hunks.join("\n");
  if (!hunks.length && file.status === "modified" && file.modes.length) file.status = "changed";
  return file;
}

export function diffFiles(text) {
  if (typeof text !== "string") return null;
  const sections = splitDiffSections(text);
  if (sections === null) return null;
  const files = [];
  for (const [names, ...rest] of sections) {
    const file = parseDiffSection(names, rest);
    if (file === null) return null;
    files.push(file);
  }
  return files;
}
