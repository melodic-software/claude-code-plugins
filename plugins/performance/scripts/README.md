# Measurement harnesses

The reference implementations `/performance:snapshot`, `/performance:verify`, and
`/performance:protect` run. Read
[`../reference/harness-integrity.md`](../reference/harness-integrity.md) first: these scripts exist
to enforce the rules in it, and each refusal below blocks a defect that would make a result wrong
or lose the work under test.

| Script | Owns |
|---|---|
| `harness-lib.sh` | Shared preconditions: drive-letter path refusal, shim-directory stability, the injected-PATH ledger, interpreter discovery. |
| `resolve-python.sh` | Prints the interpreter `harness-lib.sh` resolves, for a caller whose shell is not bash. |
| `pathfix.py` | MSYS versus native-Windows path spelling, for the Python harnesses. |
| `spawn-census.sh` | One process-spawn census of one subject command, via a stable PATH shim directory. |
| `run-spawn-census.sh` | Before and after censuses, with the rule 1 warm-agreement proof. |
| `ab.sh` | Interleaved A/B timing, the arm order randomized per iteration and printed as `arm_order=`. |
| `summarize.py` | Per-arm percentiles from the list in `BENCH_PERCENTILES` (`ab.sh --percentiles`, default p50 and p95), refusing any percentile the sample count cannot express, printing the nearest-rank value beside each interpolated one, and flagging a highest listed percentile that one sample carries. |
| `ratio.py` | Paired ratio, suppressed under concurrency. |
| `differential.py` | Pre-change versus post-change behavior over an argv matrix: byte-identical stdout and exit code, with any stderr difference disclosed as outside that bar. |
| `discriminate.py` | Does this check actually fail without the fix. |
| `ratchet.py` | Checked-in counter ceilings: `check` fails when a counter rises above its ceiling and, with `--base-ref <ref>`, when the file allows more than at the merge base without a new entry in its `reasons`, and when a goal puts a rule at warn with no end date, `propose-tighten` lowers a ceiling only with `--write`, and `add` records a counter only when its runs agree (two by default, set with `--runs N` on `add` and `propose-tighten`). |

Every script carries a co-located `<stem>.test.sh`. Run one with `bash <stem>.test.sh`.

## What these refuse to do

- **Invent a shim directory.** `--shim-dir` is required and a temporary root is rejected: a fresh
  `mktemp -d` per run changes `PATH` every run, which forces a permanent cache miss in a subject
  that caches keyed on `PATH`, so the census reports "no improvement" while measuring its own
  randomization.
- **Skip an unresolvable tool.** Skipping one undercounts silently.
- **Fall back to `date(1)` for timing.** A process spawn per sample measures the instrument.
- **Report a percentile the sample count cannot express.** `p95` needs 20 samples; below that the
  printed value is the maximum, labeled as a percentile.
- **Report a headline paired ratio from a handful of pairs.** Two identical arms measured here spread
  0.78x to 17.12x at five pairs, and once read 17.12x. The default floor is 20 pairs; below it the
  raw per-pair ratios are printed instead.
- **Pair samples that were not load-matched.** Concurrency suppresses the paired ratio outright.
- **Count a subject that never ran.** Exit 126 as well as 127: "found but not executable" produces
  the same tidy `spawns=0` line as "not found".
- **Time on a clock it cannot read.** A comma-decimal locale renders `EPOCHREALTIME` as
  `1788283754,274241`. That is refused by name rather than corrected, because changing the locale
  would change the environment the subject runs in. The refusal names the variable that actually
  governs: POSIX precedence is `LC_ALL` over `LC_NUMERIC` over `LANG`, so suggesting `LC_NUMERIC=C`
  while `LC_ALL` is set would be advice that silently does nothing.
- **Call two arms that both failed "parity" or "not discriminating".** Those are harness failures and
  are reported as such, with a distinct exit status. Two arms that both failed identically are
  indistinguishable from two arms that never ran, so that case is refused rather than scored; two
  arms that both passed are a knowable finding and are reported as a check that cannot fail.
- **Restore from `git checkout --`.** The pre-patch bytes go to a sidecar file first, the restore
  comes from that, and the restore is verified by byte comparison.

## The path hazard, in both directions

This is the trap that produced three of the five source-run failures, and it is not symmetric:

- **bash needs the MSYS spelling.** A drive-letter path in backslash form collapses when it is
  interpolated unquoted into a command string, and the command then exits 127. The shell harnesses
  refuse any drive-letter path outright unless `--allow-windows-paths` is passed.
- **A native Windows interpreter needs the native spelling.** The `python3` on this kind of host is
  a native build, so `/d/worktrees/repo/x.py` resolves to `D:\d\worktrees\repo\x.py`, which is
  nowhere. `pathfix.py` resolves that, loudly.
- **MSYS rewrites argv, but not file contents.** A POSIX path on the command line of a native
  executable arrives already converted, so the same spelling works in argv and fails inside a JSON
  config. That asymmetry gets debugged in the wrong place.
- **`/tmp` and `/usr/bin` are mounts**, with no drive letter to fold. Only `cygpath -w` knows the
  mount table, which is why `pathfix.py` asks it as a last resort.

`discriminate.py` deliberately does not rewrite `check.argv`: a bash check needs MSYS paths in its
arguments and a native check needs native ones, so rewriting would break whichever the caller meant.
Name the check relative to `check.cwd`, which the harness does resolve.

## Exit statuses

`0` the harness ran and the result is as expected. `1` the subject or the comparison came out
negative: a mismatch, a check that does not discriminate. `2` the harness could not run, or could not
have measured what it claims. Keep the `1` and `2` split even where it looks fussy: conflating "the
check does not discriminate" with "the check never ran" turns a harness that never ran into a
confident wrong verdict.
