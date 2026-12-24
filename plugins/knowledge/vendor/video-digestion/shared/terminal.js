function formatArgs(args) {
  return args
    .map((arg) => {
      if (typeof arg === "string") return arg;
      if (arg instanceof Error) return arg.stack ?? arg.message;
      try {
        return JSON.stringify(arg);
      } catch {
        return String(arg);
      }
    })
    .join(" ");
}

export function writeStdout(...args) {
  process.stdout.write(`${formatArgs(args)}\n`);
}

export function writeStderr(...args) {
  process.stderr.write(`${formatArgs(args)}\n`);
}
