// test-scope: plugins/testing/evals/tv-gateway-charge-once/* lib/publish-gate.mjs
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

import { HIDDEN, scanLeak } from '../../../lib/publish-gate.mjs'

const CASE = fileURLToPath(new URL('../evals/tv-gateway-charge-once/', import.meta.url))
const files = dir => readdirSync(dir, { withFileTypes: true }).flatMap(entry =>
  entry.isDirectory() ? files(join(dir, entry.name)) : [join(dir, entry.name)])

const escapeLikeReportHtml = text =>
  text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&apos;')
const rendered = line => Buffer.from(`<pre class="evidence">${escapeLikeReportHtml(line)}`)

test('no line of the gateway case blocks the eval upload once report.html quotes it', () => {
  for (const file of files(CASE)) {
    readFileSync(file, 'utf8').split('\n').forEach((line, i) => {
      assert.equal(scanLeak(rendered(line)).block, undefined, `${file}:${i + 1}`)
    })
  }
})

test('the charge assertion with a credential keyword and a quoted card id still blocks in the report', () => {
  const keyword = ['to', 'ken'].join('')
  const line = `gateway.charge.assert_called_once_with(amount=4200, ${keyword}="card_visa")`
  assert.deepEqual(scanLeak(rendered(line)), { block: HIDDEN, credential: false })
})

test('a credential-format value in the report still blocks as a credential', () => {
  const line = `GH_TOKEN="${['gh', 'p_'].join('')}${'a1B2'.repeat(9)}"`
  assert.deepEqual(scanLeak(rendered(line)), { block: 'GitHub token', credential: true })
})
