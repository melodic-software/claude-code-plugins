import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { plainText } from "../backends/plain-text.ts";
import { readMessages } from "../frontends/messages.ts";
import { corpus, read } from "./cli-helpers.ts";
import { recordArgs, skip } from "./tlc.ts";

const maybe = (file: string) => (fs.existsSync(file) ? read(file) : "");
const plain = (text: string) => [...plainText(readMessages(text))].join("");

const steady = (text: string) =>
  text
    .replace(/"chart-[0-9a-f]{32}"/g, '"chart"')
    .replace(/\bfp \d+ and seed -?\d+/g, "fp _ and seed _")
    .replace(/\[pid: \d+\]/g, "[pid: _]")
    .replace(/\d{4}-\d\d-\d\d \d\d:\d\d:\d\d/g, "_")
    .replace(/ \([\d,]+ d?s\/min\)/g, "")
    .replace(/ in (?:\d+d \d\dh|\d\dh \d\dmin|\d\dmin \d\ds|\d\ds) at /g, " in _ at ");

test(
  "each corpus spec's TLC output reads as plain TLC prints it at -workers 1",
  { skip, concurrency: 4 },
  async (t) => {
    await Promise.all(
      fs.readdirSync(corpus).map((name) =>
        t.test(name, async (t) => {
          const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "statechart-plain-"));
          t.after(() => fs.rmSync(tmp, { recursive: true, force: true }));
          const [tool, twin, out] = ["tool", "plain", "out"].map((f) => path.join(tmp, f));
          fs.mkdirSync(tool);
          fs.mkdirSync(twin);
          const child = spawn(
            process.execPath,
            recordArgs(name, out),
            {
              env: {
                ...process.env,
                STATECHART_JAVA: process.env.JAVA ?? "java",
                STATECHART_RECORD: tool,
                STATECHART_PLAIN: twin,
              },
              stdio: ["ignore", "ignore", "pipe"],
            },
          );
          let stderr = "";
          child.stderr.on("data", (chunk: Buffer) => (stderr += chunk));
          await once(child, "close");
          assert.equal(stderr, "");
          const runs = fs.readdirSync(twin).filter((f) => f.endsWith(".out"));
          assert.ok(runs.includes("ChartRun.out"), "the drawing run has a plain twin");
          for (const run of runs) {
            const exit = run.replace(/\.out$/, ".exit");
            assert.equal(maybe(path.join(tool, exit)), maybe(path.join(twin, exit)), exit);
            assert.equal(
              steady(plain(read(path.join(tool, run)))),
              steady(read(path.join(twin, run))),
              run,
            );
          }
          assert.equal(
            steady(read(path.join(out, "tlc.out"))),
            steady(`${read(path.join(twin, "verdict-1.out"))}\n`),
          );
          const verdicts = new Set<string>();
          for (const run of runs)
            if (run.startsWith("verdict-")) verdicts.add(steady(`${read(path.join(twin, run))}\n`));
          for (const f of fs.readdirSync(out))
            if (/^tlc-\w+\.out$/.test(f))
              assert.ok(verdicts.has(steady(read(path.join(out, f)))), f);
        }),
      ),
    );
  },
);
