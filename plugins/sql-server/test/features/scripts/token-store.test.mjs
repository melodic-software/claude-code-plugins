import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { createTokenStore, scriptDigest } from '../../../src/features/scripts/token-store.mjs';

const LIFETIME_MS = 1000;

const fakeClock = (start = 5000) => {
  let now = start;
  return { now: () => now, set: (value) => (now = value) };
};

const binding = () => ({
  digest: 'digest-alpha',
  environment: 'alpha',
  database: 'shop_orders',
  serverIdentity: 'server-alpha',
  principalKey: 'app-writer',
  configFingerprint: 'fingerprint-1',
});

const drySignature = () => ({
  batches: [{ completed: true, records: { 5: 51 }, bytes: { 5: 6120 }, resultSets: [{ columns: ['id'], rowCount: 1 }] }],
});

const issued = () => {
  const clock = fakeClock();
  const store = createTokenStore({ monotonicNow: clock.now, lifetimeMs: LIFETIME_MS });
  const { token, expiresAt } = store.issue(binding());
  return { clock, store, token, expiresAt };
};

const setup = () => {
  const ready = issued();
  assert.deepEqual(ready.store.complete(ready.token, drySignature()), { ok: true });
  return ready;
};

describe('complete and the stored dry-run signature', () => {
  it('refuses a redeem before the dry run completed, and that presentation consumes the token', () => {
    const { store, token } = issued();
    assert.deepEqual(store.redeem(token, binding()), { ok: false, kind: 'incomplete' });
    assert.deepEqual(store.complete(token, drySignature()), { ok: false, kind: 'reused' });
  });
  it('returns the stored dry-run signature on a matching redeem', () => {
    const { store, token } = setup();
    assert.deepEqual(store.redeem(token, binding()), { ok: true, signature: drySignature() });
  });
  it('keeps the signature it stored when the caller changes its own copy afterwards', () => {
    const { store, token } = issued();
    const signature = drySignature();
    store.complete(token, signature);
    signature.batches[0].records[5] = 52;
    assert.equal(store.redeem(token, binding()).signature.batches[0].records[5], 51);
  });
  it('refuses a second complete for the same token', () => {
    const { store, token } = setup();
    assert.deepEqual(store.complete(token, drySignature()), { ok: false, kind: 'already-completed' });
  });
  it('refuses to complete a token it never issued or one that expired', () => {
    const { clock, store, token, expiresAt } = issued();
    assert.deepEqual(store.complete('AAAAAAAAAAAAAAAAAAAAAA', drySignature()), { ok: false, kind: 'unknown' });
    clock.set(expiresAt);
    assert.deepEqual(store.complete(token, drySignature()), { ok: false, kind: 'expired' });
  });
  it('throws a TypeError when the signature is not an object', () => {
    const { store, token } = issued();
    assert.throws(() => store.complete(token, undefined), TypeError);
  });
});

describe('scriptDigest', () => {
  it('matches the published SHA-256 example for the one-block message', () =>
    assert.equal(scriptDigest('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'));
  it('is lowercase hex of 32 bytes', () => assert.match(scriptDigest('SELECT 1'), /^[0-9a-f]{64}$/));
  it('keeps line ends as written: a CRLF copy and an LF copy differ', () =>
    assert.notEqual(scriptDigest('SELECT 1\r\nGO\r\n'), scriptDigest('SELECT 1\nGO\n')));
  it('hashes UTF-8 bytes, so a byte order mark changes the digest', () =>
    assert.notEqual(scriptDigest('\ufeffSELECT 1'), scriptDigest('SELECT 1')));
  it('throws a TypeError for a value that is not a string', () => assert.throws(() => scriptDigest(undefined), TypeError));
  it('throws a TypeError for text with a lone surrogate, which has no UTF-8 form', () =>
    assert.throws(() => scriptDigest('SELECT \ud800'), TypeError));
});

describe('createTokenStore arguments', () => {
  const now = () => 0;
  it('requires monotonicNow as a function', () => {
    for (const monotonicNow of [undefined, 0, 'now']) {
      assert.throws(() => createTokenStore({ monotonicNow, lifetimeMs: LIFETIME_MS }), TypeError);
    }
  });
  it('requires lifetimeMs as a positive integer', () => {
    for (const lifetimeMs of [undefined, 0, -1, 1.5, '1000', Number.NaN, Number.POSITIVE_INFINITY]) {
      assert.throws(() => createTokenStore({ monotonicNow: now, lifetimeMs }), TypeError, String(lifetimeMs));
    }
  });
  it('requires an options object', () => assert.throws(() => createTokenStore(), TypeError));
});

describe('issue', () => {
  it('returns a token of 16 random bytes and an expiry one lifetime ahead', () => {
    const { token, expiresAt } = setup();
    assert.equal(Buffer.from(token, 'base64url').length, 16);
    assert.equal(expiresAt, 5000 + LIFETIME_MS);
  });
  it('returns a different token on each call', () => {
    const { store, token } = setup();
    assert.notEqual(store.issue(binding()).token, token);
  });
  it('throws a TypeError naming the field, never its value, for each missing or empty binding field', () => {
    const { store } = setup();
    for (const field of Object.keys(binding())) {
      for (const bad of [undefined, '', 7]) {
        const value = { ...binding(), [field]: bad };
        assert.throws(
          () => store.issue(value),
          (error) => error instanceof TypeError && error.message.includes(field) && !error.message.includes('alpha'),
          field,
        );
      }
    }
  });
  it('throws a TypeError for a missing binding', () => assert.throws(() => setup().store.issue(), TypeError));
});

describe('redeem accepts', () => {
  it('the exact binding it was issued for', () => {
    const { store, token } = setup();
    assert.deepEqual(store.redeem(token, binding()), { ok: true, signature: drySignature() });
  });
  it('an equal binding built as a new object, as after a reload that changed only another environment', () => {
    const { store, token } = setup();
    const rebuilt = JSON.parse(JSON.stringify(binding()));
    assert.deepEqual(store.redeem(token, rebuilt), { ok: true, signature: drySignature() });
  });
  it('a token presented one millisecond before it expires', () => {
    const { clock, store, token, expiresAt } = setup();
    clock.set(expiresAt - 1);
    assert.deepEqual(store.redeem(token, binding()), { ok: true, signature: drySignature() });
  });
});

describe('redeem refuses', () => {
  const mismatchRows = [
    ['changed script bytes', 'digest', 'digest-beta'],
    ['another environment', 'environment', 'beta'],
    ['another database', 'database', 'shop_returns'],
    ['another server identity', 'serverIdentity', 'server-beta'],
    ['another principal key', 'principalKey', 'app-reader'],
    ['a config fingerprint changed by a reload of this environment', 'configFingerprint', 'fingerprint-2'],
  ];
  for (const [label, field, value] of mismatchRows) {
    it(`${label}, as a mismatch naming the field`, () => {
      const { store, token } = setup();
      assert.deepEqual(store.redeem(token, { ...binding(), [field]: value }), { ok: false, kind: 'mismatch', field });
    });
  }
  it('names the first differing field in binding order', () => {
    const { store, token } = setup();
    const result = store.redeem(token, { ...binding(), configFingerprint: 'fingerprint-2', database: 'shop_returns' });
    assert.deepEqual(result, { ok: false, kind: 'mismatch', field: 'database' });
  });
  it('a token already redeemed, as reused', () => {
    const { store, token } = setup();
    store.redeem(token, binding());
    assert.deepEqual(store.redeem(token, binding()), { ok: false, kind: 'reused' });
  });
  it('a token presented at its expiry, as expired', () => {
    const { clock, store, token, expiresAt } = setup();
    clock.set(expiresAt);
    assert.deepEqual(store.redeem(token, binding()), { ok: false, kind: 'expired' });
  });
  it('a token from before a restart, as unknown to a new store', () => {
    const { token } = setup();
    const restarted = createTokenStore({ monotonicNow: fakeClock().now, lifetimeMs: LIFETIME_MS });
    assert.deepEqual(restarted.redeem(token, binding()), { ok: false, kind: 'unknown' });
  });
  it('a token string it never issued, as unknown', () => {
    const { store } = setup();
    assert.deepEqual(store.redeem('AAAAAAAAAAAAAAAAAAAAAA', binding()), { ok: false, kind: 'unknown' });
  });
  it('a token that is not a string, as unknown', () => {
    const { store } = setup();
    assert.deepEqual(store.redeem(undefined, binding()), { ok: false, kind: 'unknown' });
  });
  it('a correct binding after a mismatch presentation, as reused: every presentation consumes the token', () => {
    const { store, token } = setup();
    store.redeem(token, { ...binding(), environment: 'beta' });
    assert.deepEqual(store.redeem(token, binding()), { ok: false, kind: 'reused' });
  });
  it('throws a TypeError for a binding with a missing field', () => {
    const { store, token } = setup();
    assert.throws(() => store.redeem(token, { ...binding(), principalKey: undefined }), TypeError);
  });
});
