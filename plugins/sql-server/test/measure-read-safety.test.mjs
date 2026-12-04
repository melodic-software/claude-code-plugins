// test-scope: plugins/sql-server/.claude-plugin/plugin.json
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import { POOL_MAX } from '../src/kernel/config/defaults.mjs';

const script = fileURLToPath(new URL('../scripts/measure-read-safety.mjs', import.meta.url));
const doc = readFileSync(new URL('../reference/read-safety-measurement.md', import.meta.url), 'utf8');
const START = '<!-- BEGIN GENERATED: measure-read-safety-results. Run node plugins/sql-server/scripts/measure-read-safety.mjs -->';
const END = '<!-- END GENERATED: measure-read-safety-results -->';
const resultsBlock = () => doc.slice(doc.indexOf(START), doc.indexOf(END));

function runOn(t, text) {
  const dir = mkdtempSync(join(tmpdir(), 'sql-server-measure-test-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const target = join(dir, 'doc.md');
  writeFileSync(target, text);
  return spawnSync(process.execPath, [script, '--doc', target], { encoding: 'utf8', env: { PATH: '' } });
}

describe('scripts/measure-read-safety.mjs', () => {
  it('refuses a doc without the results markers before it starts any container', (t) => {
    const run = runOn(t, '# no markers\n');
    assert.equal(run.status, 1);
    assert.match(run.stderr, /has no results markers/);
    assert.doesNotMatch(run.stderr, /starting sql-server-measure-/);
  });

  it('refuses a doc carrying the retired start/end markers, naming them and the two expected lines', (t) => {
    const run = runOn(t, '# old\n<!-- measure-read-safety:results:start -->\n<!-- measure-read-safety:results:end -->\n');
    assert.equal(run.status, 1);
    assert.doesNotMatch(run.stderr, /has no results markers/);
    assert.match(run.stderr, /carries the retired results markers <!-- measure-read-safety:results:start -->/);
    assert.ok(run.stderr.includes(`replace them with ${START} and ${END}`), run.stderr);
    assert.doesNotMatch(run.stderr, /starting sql-server-measure-/);
  });

  it('S137 refuses a run without --old-ref, or with a ref that is not a plain name, before it starts any container', () => {
    for (const extra of [[], ['--old-ref=-x'], ['--old-ref', 'a b']]) {
      const run = spawnSync(process.execPath, [script, ...extra], { encoding: 'utf8', env: { PATH: '' } });
      assert.notEqual(run.status, 0);
      assert.match(run.stderr, /--old-ref is required/);
      assert.doesNotMatch(run.stderr, /starting sql-server-measure-/);
    }
  });

  it('the committed doc carries exactly one results marker pair, start first', () => {
    assert.equal(doc.split(START).length, 2);
    assert.equal(doc.split(END).length, 2);
    assert.ok(doc.indexOf(START) < doc.indexOf(END));
  });

  it('refuses a --runs value that is not a whole number of at least 1 before it starts any container', () => {
    for (const runs of ['0', '1.5', 'x']) {
      const run = spawnSync(process.execPath, [script, '--runs', runs], { encoding: 'utf8', env: { PATH: '' } });
      assert.notEqual(run.status, 0);
      assert.match(run.stderr, /--runs takes a whole number of at least 1/);
      assert.doesNotMatch(run.stderr, /starting sql-server-measure-/);
    }
  });

  it('the committed doc holds one results block with a forced-timeout line at zero', () => {
    const block = resultsBlock();
    assert.ok(block.length > 0);
    assert.match(block, /open transactions after timeout: 0/);
    assert.doesNotMatch(block, /open transactions after timeout: [1-9]/);
  });

  it('the committed doc records a passing topology check over the attributed topology runs', () => {
    const block = resultsBlock();
    assert.match(block, /### Waiting tasks in the topology runs, by waiter and blocker/);
    assert.match(block, /Topology check: PASS\./);
  });

  it('the committed doc labels every lock-timeout-only read as a lock timeout', () => {
    const rows = tableRows(section('### Read controls')).filter(([reader]) => reader === 'executor, lock timeout only');
    assert.ok(rows.length > 0);
    for (const [, , , result] of rows) assert.equal(result, 'lock timeout (error 1222)');
  });

  it('S93 the committed doc holds K-environment rows for K 1, 2 and 4, each peaking at K x pool max, and a passing K-environment check', () => {
    const rows = tableRows(section('### One process serving K environments'));
    assert.ok(rows.length >= 3, `expected K rows, got ${rows.length}`);
    assert.deepEqual([...new Set(rows.map((cells) => Number(cells[1])))].sort(), [1, 2, 4]);
    for (const [, k, calls, peak, expected, , , , , open] of rows) {
      assert.equal(Number(expected), Number(k) * POOL_MAX);
      assert.equal(Number(peak), Number(k) * POOL_MAX, `K=${k} peaked at ${peak} agent sessions`);
      assert.equal(Number(calls), Number(k) * 4);
      assert.equal(Number(open), 0);
    }
    assert.match(resultsBlock(), /K-environment check: PASS\./);
    assert.match(resultsBlock(), /Writer comparison over \d+ runs \(reported, not gated/);
  });

  it('S134 every hinted row stays within the hints and a without-hints baseline row runs past them, MaxQueryMemory recorded for both arms', () => {
    const rows = tableRows(section('### Query hints')).map(([run, arm, samples, dop, requested, required, , , poolMaxKb, cap, maxQueryMemory]) => ({
      run, arm, samples: Number(samples), dop: Number(dop), requested: Number(requested), required: Number(required),
      poolMaxKb: Number(poolMaxKb), cap: Number(cap), maxQueryMemory,
    }));
    const hinted = rows.filter((r) => r.arm === 'hinted');
    const baseline = rows.filter((r) => r.arm === 'baseline');
    assert.ok(hinted.length > 0 && baseline.length > 0);
    const { maxDop, maxGrantPercent } = hintsOf(section('### Query hints'));
    for (const r of [...hinted, ...baseline]) {
      assert.ok(r.samples > 0, `run ${r.run} ${r.arm} has no grant sample`);
      assert.equal(r.cap, Math.ceil((maxGrantPercent / 100) * r.poolMaxKb));
      assert.match(r.maxQueryMemory, /^(\d+|absent)$/);
    }
    for (const r of hinted) {
      assert.ok(r.dop <= maxDop, `hinted run ${r.run} reached dop ${r.dop}`);
      assert.ok(r.requested <= Math.max(r.required, r.cap), `hinted run ${r.run} requested ${r.requested} KB`);
    }
    assert.ok(baseline.some((r) => r.dop > 1 && r.requested > r.cap), 'no baseline row ran past the hints, so the hinted rows prove nothing');
    assert.match(resultsBlock(), /Hints check: PASS\./);
  });

  it('S137 the committed doc holds the old and new per-call arms per run, the microbenchmark row and the overhead comparison line', () => {
    const rows = tableRows(section('### Per-call overhead'));
    const runs = rows.filter(([run]) => /^\d+$/.test(run));
    assert.ok(runs.length >= 1);
    for (const [, old, fresh, difference] of runs) {
      assert.ok(Number(old) > 0 && Number(fresh) > 0);
      assert.ok(Math.abs(Number(difference) - (Number(fresh) - Number(old))) <= 0.0015, `run difference ${difference} is not new minus old`);
    }
    assert.equal(rows.filter(([label]) => label.startsWith('microbenchmark')).length, 1);
    assert.match(resultsBlock(), /Overhead comparison over \d+ runs \(reported, not gated[^)]*\): new mean minus old mean -?\d+\.\d{3} ms; largest difference between two old-arm runs \d+\.\d{3} ms/);
  });
});

/** The results block from a heading to the next heading. */
function section(heading) {
  const block = resultsBlock();
  const start = block.indexOf(heading);
  assert.ok(start >= 0, `the results block has no "${heading}" section`);
  const next = block.indexOf('\n### ', start + heading.length);
  return block.slice(start, next < 0 ? undefined : next);
}

/** The body rows of the first table in a section, each as its trimmed cells. */
function tableRows(text) {
  const lines = text.split('\n').filter((line) => line.startsWith('|'));
  return lines.slice(2).map((line) => line.slice(1, -1).split('|').map((cell) => cell.trim()));
}

function hintsOf(text) {
  const match = /`maxDop` (\d+) and `maxGrantPercent` (\d+(?:\.\d+)?)/.exec(text);
  assert.ok(match, 'the hints section names its maxDop and maxGrantPercent');
  return { maxDop: Number(match[1]), maxGrantPercent: Number(match[2]) };
}
