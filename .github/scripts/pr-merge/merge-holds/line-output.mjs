import process from "node:process";

export const writeLine = (line) => {
  process.stdout.write(`${line}\n`);
};
