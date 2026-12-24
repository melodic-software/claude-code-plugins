import fs from "node:fs";

export const readLines = (file) => fs.readFileSync(file, "utf8").split(/\r?\n/);

export const isTopLevelKey = (line) => /^[^ \t#]/.test(line);

export function sectionLines(lines, header, isEnd) {
  let inside = false;
  return lines.filter((line) => {
    if (header.test(line)) {
      inside = true;
      return false;
    }
    if (isEnd(line)) inside = false;
    return inside;
  });
}

export const isJobProperty = (line) => /^ {4}[^ \t]/.test(line);

export function passInputs(line, inputs) {
  let passed = line;
  for (const [name, expression] of inputs) passed = passed.replaceAll(`inputs.${name}`, expression);
  return passed;
}
