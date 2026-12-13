import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { createConfigParser } from '../../../src/kernel/config/model.mjs';
import { classifyConfigDiff } from '../../../src/kernel/policy/config-diff.mjs';

const schema = JSON.parse(readFileSync(new URL('../../../schemas/config.v1.schema.json', import.meta.url), 'utf8'));
const parse = createConfigParser(schema);

const READER = { type: 'sql-login', user: { env: 'R_USER' }, password: { env: 'R_PASSWORD' } };
const WRITER = { type: 'sql-login', user: { env: 'W_USER' }, password: { env: 'W_PASSWORD' } };
const ENTRA = { type: 'entra-default', clientId: '00000000-0000-4000-8000-000000000001' };

const base = () => ({
  schemaVersion: 1,
  environments: {
    alpha: { server: 'db.example.test', databases: ['app', 'reporting'], auth: structuredClone(READER) },
    beta: { server: 'db.example.test', databases: ['shop_*'], defaultDatabase: 'shop_main', auth: structuredClone(READER) },
  },
});

/** A deep copy of `from` with `edit` applied to it. */
const edited = (edit, from = base()) => {
  const copy = structuredClone(from);
  edit(copy);
  return copy;
};
const alphaWith = (fields, from = base()) =>
  edited((config) => {
    Object.assign(config.environments.alpha, structuredClone(fields));
  }, from);
const localAlpha = (fields = {}) => alphaWith({ server: 'localhost', local: true, expect: { serverName: 'alpha-host' }, ...fields });
const onlyLocalAlpha = (fields) => edited((config) => delete config.environments.beta, localAlpha(fields));
const withDefaults = (defaults, from = base()) =>
  edited((config) => {
    config.defaults = structuredClone(defaults);
  }, from);

const N = (pointer, kind, rule) => ({ pointer, kind, rule });
const W = N;
const A = '/environments/alpha';

const CASES = [
  ['environment added is widening', edited((c) => delete c.environments.beta), base(), { widening: [W('/environments/beta', 'added', 'environment-added')] }],
  ['environment removed is narrowing', base(), edited((c) => delete c.environments.beta), { narrowing: [N('/environments/beta', 'removed', 'environment-removed')] }],
  ['database name added is widening', base(), alphaWith({ databases: ['app', 'reporting', 'sales'] }), { widening: [W(`${A}/databases`, 'changed', 'database-added')] }],
  ['database pattern added is widening', base(), alphaWith({ databases: ['app', 'reporting', 'shop_*'] }), { widening: [W(`${A}/databases`, 'changed', 'database-added')] }],
  [
    'database removed with the default unchanged is narrowing',
    alphaWith({ databases: ['app', 'reporting', 'sales'] }),
    alphaWith({ databases: ['app', 'reporting'] }),
    { narrowing: [N(`${A}/databases`, 'changed', 'database-removed')] },
  ],
  ['first database removed with no defaultDatabase is narrowing', base(), alphaWith({ databases: ['reporting'] }), { narrowing: [N(`${A}/databases`, 'changed', 'database-removed')] }],
  [
    'names added and removed in one list are a narrowing part and a widening part of one pointer',
    base(),
    alphaWith({ databases: ['app', 'sales'] }),
    { narrowing: [N(`${A}/databases`, 'changed', 'database-removed')], widening: [W(`${A}/databases`, 'changed', 'database-added')] },
  ],
  ['reorder that changes the resolved default is widening', base(), alphaWith({ databases: ['reporting', 'app'] }), { widening: [W(`${A}/databases`, 'changed', 'default-database-changed')] }],
  [
    'reorder that keeps the default is narrowing',
    alphaWith({ defaultDatabase: 'app' }),
    alphaWith({ defaultDatabase: 'app', databases: ['reporting', 'app'] }),
    { narrowing: [N(`${A}/databases`, 'changed', 'database-removed')] },
  ],
  [
    'first pattern removed from a list with no name default is narrowing',
    alphaWith({ databases: ['shop_*', 'sales_*'] }),
    alphaWith({ databases: ['sales_*'] }),
    { narrowing: [N(`${A}/databases`, 'changed', 'database-removed')] },
  ],
  [
    'reorder whose default holds only through an added defaultDatabase is widening',
    base(),
    alphaWith({ databases: ['reporting', 'app'], defaultDatabase: 'app' }),
    {
      widening: [W(`${A}/databases`, 'changed', 'default-database-changed'), W(`${A}/defaultDatabase`, 'added', 'widening-default')],
    },
  ],
  [
    'database removed while defaultDatabase moves off a database still listed: the removal narrows and the move widens',
    alphaWith({ databases: ['app', 'reporting', 'sales'], defaultDatabase: 'app' }),
    alphaWith({ databases: ['app', 'reporting'], defaultDatabase: 'reporting' }),
    {
      narrowing: [N(`${A}/databases`, 'changed', 'database-removed')],
      widening: [W(`${A}/defaultDatabase`, 'changed', 'widening-default')],
    },
  ],
  [
    'collapsing two names to one is narrowing',
    alphaWith({ write: { auth: WRITER } }),
    alphaWith({ databases: ['app'], write: { auth: WRITER } }),
    { narrowing: [N(`${A}/databases`, 'changed', 'database-removed')] },
  ],
  [
    'collapsing a leading pattern to one name is narrowing',
    alphaWith({ databases: ['shop_*', 'shop_main'], defaultDatabase: 'shop_main', write: { auth: WRITER } }),
    alphaWith({ databases: ['shop_main'], defaultDatabase: 'shop_main', write: { auth: WRITER } }),
    { narrowing: [N(`${A}/databases`, 'changed', 'database-removed')] },
  ],
  ['defaultDatabase change is widening', alphaWith({ defaultDatabase: 'app' }), alphaWith({ defaultDatabase: 'reporting' }), { widening: [W(`${A}/defaultDatabase`, 'changed', 'widening-default')] }],
  [
    'defaultDatabase changed because the list dropped its value in force is narrowing',
    alphaWith({ databases: ['app', 'reporting', 'sales'], defaultDatabase: 'app' }),
    alphaWith({ databases: ['reporting', 'sales'], defaultDatabase: 'sales' }),
    { narrowing: [N(`${A}/databases`, 'changed', 'database-removed'), N(`${A}/defaultDatabase`, 'changed', 'default-database-removed')] },
  ],
  [
    'defaultDatabase removed with its value in force is narrowing',
    alphaWith({ databases: ['app', 'reporting', 'sales'], defaultDatabase: 'app' }),
    alphaWith({ databases: ['reporting', 'sales'] }),
    { narrowing: [N(`${A}/databases`, 'changed', 'database-removed'), N(`${A}/defaultDatabase`, 'removed', 'default-database-removed')] },
  ],

  ['write block added is widening', base(), alphaWith({ write: { auth: WRITER } }), { widening: [W(`${A}/write`, 'added', 'write-block-added')] }],
  ['write block removed is narrowing', alphaWith({ write: { auth: WRITER } }), base(), { narrowing: [N(`${A}/write`, 'removed', 'write-block-removed')] }],
  [
    'write.mode approve to off is narrowing',
    alphaWith({ expect: { serverName: 'alpha-host' }, write: { auth: WRITER, mode: 'approve' } }),
    alphaWith({ expect: { serverName: 'alpha-host' }, write: { auth: WRITER, mode: 'off' } }),
    { narrowing: [N(`${A}/write/mode`, 'changed', 'write-mode-off')] },
  ],
  ['write.mode absent to off is narrowing', alphaWith({ write: { auth: WRITER } }), alphaWith({ write: { auth: WRITER, mode: 'off' } }), { narrowing: [N(`${A}/write/mode`, 'added', 'write-mode-off')] }],
  [
    'write.mode off to approve is widening',
    alphaWith({ expect: { serverName: 'alpha-host' }, write: { auth: WRITER, mode: 'off' } }),
    alphaWith({ expect: { serverName: 'alpha-host' }, write: { auth: WRITER, mode: 'approve' } }),
    { widening: [W(`${A}/write/mode`, 'changed', 'write-mode-loosened')] },
  ],
  [
    'write.mode absent to approve is widening',
    alphaWith({ expect: { serverName: 'alpha-host' }, write: { auth: WRITER } }),
    alphaWith({ expect: { serverName: 'alpha-host' }, write: { auth: WRITER, mode: 'approve' } }),
    { widening: [W(`${A}/write/mode`, 'added', 'write-mode-loosened')] },
  ],
  ['write.mode off to absent is widening', alphaWith({ write: { auth: WRITER, mode: 'off' } }), alphaWith({ write: { auth: WRITER } }), { widening: [W(`${A}/write/mode`, 'removed', 'write-mode-loosened')] }],
  ['write.maxRows lowered is narrowing', alphaWith({ write: { auth: WRITER, maxRows: 100 } }), alphaWith({ write: { auth: WRITER, maxRows: 10 } }), { narrowing: [N(`${A}/write/maxRows`, 'changed', 'max-rows-lowered')] }],
  ['write.maxRows added is narrowing', alphaWith({ write: { auth: WRITER } }), alphaWith({ write: { auth: WRITER, maxRows: 10 } }), { narrowing: [N(`${A}/write/maxRows`, 'added', 'max-rows-lowered')] }],
  ['write.maxRows raised is widening', alphaWith({ write: { auth: WRITER, maxRows: 10 } }), alphaWith({ write: { auth: WRITER, maxRows: 100 } }), { widening: [W(`${A}/write/maxRows`, 'changed', 'max-rows-raised')] }],
  ['write.maxRows removed is widening', alphaWith({ write: { auth: WRITER, maxRows: 10 } }), alphaWith({ write: { auth: WRITER } }), { widening: [W(`${A}/write/maxRows`, 'removed', 'max-rows-raised')] }],

  [
    'auth.user.env changed is widening',
    base(),
    alphaWith({ auth: { ...READER, user: { env: 'R_USER_TWO' } } }),
    { widening: [W(`${A}/auth/user/env`, 'changed', 'auth-changed')] },
  ],
  [
    'auth.type sql-login to entra-default is widening',
    base(),
    alphaWith({ auth: { type: 'entra-default' } }),
    {
      widening: [W(`${A}/auth/password`, 'removed', 'auth-changed'), W(`${A}/auth/type`, 'changed', 'auth-changed'), W(`${A}/auth/user`, 'removed', 'auth-changed')],
    },
  ],
  [
    'auth.clientId changed is widening',
    alphaWith({ auth: ENTRA }),
    alphaWith({ auth: { ...ENTRA, clientId: '00000000-0000-4000-8000-000000000002' } }),
    { widening: [W(`${A}/auth/clientId`, 'changed', 'auth-changed')] },
  ],
  [
    'write.auth.password.env changed is widening',
    alphaWith({ write: { auth: WRITER } }),
    alphaWith({ write: { auth: { ...WRITER, password: { env: 'W_PASSWORD_TWO' } } } }),
    { widening: [W(`${A}/write/auth/password/env`, 'changed', 'auth-changed')] },
  ],
  ['server changed is widening', base(), alphaWith({ server: 'db2.example.test' }), { widening: [W(`${A}/server`, 'changed', 'endpoint-changed')] }],
  ['port changed is widening', alphaWith({ port: 1433 }), alphaWith({ port: 1434 }), { widening: [W(`${A}/port`, 'changed', 'endpoint-changed')] }],

  [
    'trustServerCertificate true to false is narrowing',
    localAlpha({ connection: { trustServerCertificate: true } }),
    localAlpha({ connection: { trustServerCertificate: false } }),
    { narrowing: [N(`${A}/connection/trustServerCertificate`, 'changed', 'tls-tightened')] },
  ],
  [
    'trustServerCertificate true to absent is narrowing',
    localAlpha({ connection: { trustServerCertificate: true } }),
    localAlpha(),
    { narrowing: [N(`${A}/connection/trustServerCertificate`, 'removed', 'tls-tightened')] },
  ],
  [
    'trustServerCertificate false to true is widening',
    localAlpha({ connection: { trustServerCertificate: false } }),
    localAlpha({ connection: { trustServerCertificate: true } }),
    { widening: [W(`${A}/connection/trustServerCertificate`, 'changed', 'tls-loosened')] },
  ],
  [
    'trustServerCertificate absent to true is widening',
    localAlpha(),
    localAlpha({ connection: { trustServerCertificate: true } }),
    { widening: [W(`${A}/connection/trustServerCertificate`, 'added', 'tls-loosened')] },
  ],
  [
    'trustServerCertificate false to absent is no change',
    localAlpha({ connection: { trustServerCertificate: false } }),
    localAlpha(),
    {},
  ],
  [
    'trustServerCertificate false removed under a defaults true is widening',
    withDefaults({ connection: { trustServerCertificate: true } }, onlyLocalAlpha({ connection: { trustServerCertificate: false } })),
    withDefaults({ connection: { trustServerCertificate: true } }, onlyLocalAlpha()),
    { widening: [W(`${A}/connection/trustServerCertificate`, 'removed', 'tls-loosened')] },
  ],
  [
    'defaults trustServerCertificate true added over an environment that sets none is widening',
    onlyLocalAlpha(),
    withDefaults({ connection: { trustServerCertificate: true } }, onlyLocalAlpha()),
    { widening: [W('/defaults/connection/trustServerCertificate', 'added', 'tls-loosened')] },
  ],
  [
    'defaults trustServerCertificate true removed is narrowing',
    withDefaults({ connection: { trustServerCertificate: true } }, onlyLocalAlpha()),
    withDefaults({ connection: {} }, onlyLocalAlpha()),
    { narrowing: [N('/defaults/connection/trustServerCertificate', 'removed', 'tls-tightened')] },
  ],
  ['local false to true is widening', localAlpha({ local: false }), localAlpha(), { widening: [W(`${A}/local`, 'changed', 'local-changed')] }],
  ['local true to false is narrowing', localAlpha(), localAlpha({ local: false }), { narrowing: [N(`${A}/local`, 'changed', 'local-removed')] }],
  ['local true removed is narrowing', localAlpha(), alphaWith({ server: 'localhost', expect: { serverName: 'alpha-host' } }), { narrowing: [N(`${A}/local`, 'removed', 'local-removed')] }],
  ['local false removed changes nothing', localAlpha({ local: false }), alphaWith({ server: 'localhost', expect: { serverName: 'alpha-host' } }), {}],
  [
    'local true to false with validation turned back on and encrypt tightened is all narrowing',
    localAlpha({ read: { validate: false }, connection: { encrypt: 'optional' } }),
    localAlpha({ local: false }),
    {
      narrowing: [
        N(`${A}/connection/encrypt`, 'removed', 'tls-tightened'),
        N(`${A}/local`, 'changed', 'local-removed'),
        N(`${A}/read/validate`, 'removed', 'read-validate-on'),
      ],
    },
  ],

  ['read.validate true to false is widening', localAlpha({ read: { validate: true } }), localAlpha({ read: { validate: false } }), { widening: [W(`${A}/read/validate`, 'changed', 'read-validate-changed')] }],
  ['read.validate false to true is narrowing', localAlpha({ read: { validate: false } }), localAlpha({ read: { validate: true } }), { narrowing: [N(`${A}/read/validate`, 'changed', 'read-validate-on')] }],
  ['read.validate false removed is narrowing', localAlpha({ read: { validate: false } }), localAlpha({ read: {} }), { narrowing: [N(`${A}/read/validate`, 'removed', 'read-validate-on')] }],
  [
    'defaults.read.validate false to true is narrowing',
    withDefaults({ read: { validate: false } }, edited((c) => delete c.environments.beta, localAlpha())),
    withDefaults({ read: { validate: true } }, edited((c) => delete c.environments.beta, localAlpha())),
    { narrowing: [N('/defaults/read/validate', 'changed', 'read-validate-on')] },
  ],
  [
    'defaults.read.validate true to false is widening',
    withDefaults({ read: { validate: true } }, edited((c) => delete c.environments.beta, localAlpha())),
    withDefaults({ read: { validate: false } }, edited((c) => delete c.environments.beta, localAlpha())),
    { widening: [W('/defaults/read/validate', 'changed', 'read-validate-changed')] },
  ],
  ['encrypt optional to mandatory is narrowing', localAlpha({ connection: { encrypt: 'optional' } }), localAlpha({ connection: { encrypt: 'mandatory' } }), { narrowing: [N(`${A}/connection/encrypt`, 'changed', 'tls-tightened')] }],
  ['encrypt mandatory to optional is widening', localAlpha({ connection: { encrypt: 'mandatory' } }), localAlpha({ connection: { encrypt: 'optional' } }), { widening: [W(`${A}/connection/encrypt`, 'changed', 'encrypt-changed')] }],
  ['encrypt strict to mandatory is widening', alphaWith({ connection: { encrypt: 'strict' } }), alphaWith({ connection: { encrypt: 'mandatory' } }), { widening: [W(`${A}/connection/encrypt`, 'changed', 'encrypt-changed')] }],
  ['encrypt mandatory written out changes nothing', base(), alphaWith({ connection: { encrypt: 'mandatory' } }), {}],
  ['readMode to filtered-admin is widening', base(), alphaWith({ readMode: 'filtered-admin' }), { widening: [W(`${A}/readMode`, 'added', 'read-mode-changed')] }],
  ['readMode to read-only-principal is widening', alphaWith({ readMode: 'filtered-admin' }), alphaWith({ readMode: 'read-only-principal' }), { widening: [W(`${A}/readMode`, 'changed', 'read-mode-changed')] }],
  ['defaults.readMode changed is widening', withDefaults({ readMode: 'filtered-admin' }), withDefaults({ readMode: 'read-only-principal' }), { widening: [W('/defaults/readMode', 'changed', 'read-mode-changed')] }],

  ['expect added is narrowing', base(), alphaWith({ expect: { serverName: 'alpha-host' } }), { narrowing: [N(`${A}/expect`, 'added', 'expect-added')] }],
  ['expect removed is widening', alphaWith({ expect: { serverName: 'alpha-host' } }), base(), { widening: [W(`${A}/expect`, 'removed', 'expect-removed')] }],
  ['expect.serverName changed is widening', alphaWith({ expect: { serverName: 'alpha-host' } }), alphaWith({ expect: { serverName: 'other-host' } }), { widening: [W(`${A}/expect/serverName`, 'changed', 'widening-default')] }],
  [
    'expect.engineEdition changed is widening',
    alphaWith({ expect: { serverName: 'alpha-host', engineEdition: 3 } }),
    alphaWith({ expect: { serverName: 'alpha-host', engineEdition: 5 } }),
    { widening: [W(`${A}/expect/engineEdition`, 'changed', 'widening-default')] },
  ],

  ['allowedProjectRoots added is narrowing', base(), { ...base(), allowedProjectRoots: ['/work'] }, { narrowing: [N('/allowedProjectRoots', 'added', 'project-roots-narrowed')] }],
  ['allowedProjectRoots removed is widening', { ...base(), allowedProjectRoots: ['/work'] }, base(), { widening: [W('/allowedProjectRoots', 'removed', 'project-roots-widened')] }],
  ['a root dropped is narrowing', { ...base(), allowedProjectRoots: ['/work', '/play'] }, { ...base(), allowedProjectRoots: ['/work'] }, { narrowing: [N('/allowedProjectRoots', 'changed', 'project-roots-narrowed')] }],
  ['a root added is widening', { ...base(), allowedProjectRoots: ['/work'] }, { ...base(), allowedProjectRoots: ['/work', '/play'] }, { widening: [W('/allowedProjectRoots', 'changed', 'project-roots-widened')] }],
  ['a root replaced by another is widening', { ...base(), allowedProjectRoots: ['/work'] }, { ...base(), allowedProjectRoots: ['/play'] }, { widening: [W('/allowedProjectRoots', 'changed', 'project-roots-widened')] }],
  [
    "an environment's list that adds a root the top-level one lacks is widening",
    { ...base(), allowedProjectRoots: ['/work'] },
    alphaWith({ allowedProjectRoots: ['/work', '/play'] }, { ...base(), allowedProjectRoots: ['/work'] }),
    { widening: [W(`${A}/allowedProjectRoots`, 'added', 'project-roots-widened')] },
  ],
  [
    "an environment's list inside the top-level one is narrowing",
    { ...base(), allowedProjectRoots: ['/work', '/play'] },
    alphaWith({ allowedProjectRoots: ['/work'] }, { ...base(), allowedProjectRoots: ['/work', '/play'] }),
    { narrowing: [N(`${A}/allowedProjectRoots`, 'added', 'project-roots-narrowed')] },
  ],
  [
    'a top-level change every environment overrides changes nothing',
    edited((c) => (c.environments.beta.allowedProjectRoots = ['/work']), alphaWith({ allowedProjectRoots: ['/work'] },{ ...base(), allowedProjectRoots: ['/play'] })),
    edited((c) => (c.environments.beta.allowedProjectRoots = ['/work']), alphaWith({ allowedProjectRoots: ['/work'] }, { ...base(), allowedProjectRoots: ['/elsewhere'] })),
    {},
  ],

  ['environment rowCap lowered is narrowing', alphaWith({ limits: { rowCap: 500 } }), alphaWith({ limits: { rowCap: 100 } }), { narrowing: [N(`${A}/limits/rowCap`, 'changed', 'limit-lowered')] }],
  ['environment rowCap raised is widening', alphaWith({ limits: { rowCap: 500 } }), alphaWith({ limits: { rowCap: 5000 } }), { widening: [W(`${A}/limits/rowCap`, 'changed', 'limit-raised')] }],
  ['maxStatementChars set where it was unset is narrowing', base(), alphaWith({ limits: { maxStatementChars: 4000 } }), { narrowing: [N(`${A}/limits/maxStatementChars`, 'added', 'limit-lowered')] }],
  ['maxStatementChars raised is widening', alphaWith({ limits: { maxStatementChars: 4000 } }), alphaWith({ limits: { maxStatementChars: 8000 } }), { widening: [W(`${A}/limits/maxStatementChars`, 'changed', 'limit-raised')] }],
  ['maxStatementChars removed is widening', alphaWith({ limits: { maxStatementChars: 4000 } }), base(), { widening: [W(`${A}/limits/maxStatementChars`, 'removed', 'limit-raised')] }],
  ['rowCap override removed so the server default applies is widening', alphaWith({ limits: { rowCap: 500 } }), base(), { widening: [W(`${A}/limits/rowCap`, 'removed', 'limit-raised')] }],
  [
    'rowCap override removed so a higher defaults value applies is widening',
    withDefaults({ rowCap: 800 }, alphaWith({ limits: { rowCap: 500 } })),
    withDefaults({ rowCap: 800 }),
    { widening: [W(`${A}/limits/rowCap`, 'removed', 'limit-raised')] },
  ],
  [
    'rowCap override removed where defaults is lower is narrowing',
    withDefaults({ rowCap: 200 }, alphaWith({ limits: { rowCap: 500 } })),
    withDefaults({ rowCap: 200 }),
    { narrowing: [N(`${A}/limits/rowCap`, 'removed', 'limit-lowered')] },
  ],
  ['defaults.rowCap lowered with no override is narrowing', withDefaults({ rowCap: 800 }), withDefaults({ rowCap: 300 }), { narrowing: [N('/defaults/rowCap', 'changed', 'limit-lowered')] }],
  ['defaults.limits.rowCap raised is widening', withDefaults({ limits: { rowCap: 800 } }), withDefaults({ limits: { rowCap: 2000 } }), { widening: [W('/defaults/limits/rowCap', 'changed', 'limit-raised')] }],
  [
    'defaults change masked by every override is narrowing',
    withDefaults({ rowCap: 300 }, edited((c) => (c.environments.beta.limits = { rowCap: 100 }), alphaWith({ limits: { rowCap: 100 } }))),
    withDefaults({ rowCap: 5000 }, edited((c) => (c.environments.beta.limits = { rowCap: 100 }), alphaWith({ limits: { rowCap: 100 } }))),
    { narrowing: [N('/defaults/rowCap', 'changed', 'limit-lowered')] },
  ],
  [
    'a limit written straight under defaults yields to defaults.limits, so raising it raises no environment',
    withDefaults({ rowCap: 300, limits: { rowCap: 100 } }),
    withDefaults({ rowCap: 5000, limits: { rowCap: 100 } }),
    { narrowing: [N('/defaults/rowCap', 'changed', 'limit-lowered')] },
  ],
  [
    "one environment's lowered limit is narrowing while another environment's raise is widening",
    edited((c) => (c.environments.beta.limits = { lockTimeoutMs: 1000 }), alphaWith({ limits: { lockTimeoutMs: 5000, rowCap: 500 } })),
    edited((c) => (c.environments.beta.limits = { lockTimeoutMs: 2000, rowCap: 5000 }), alphaWith({ limits: { lockTimeoutMs: 2000, rowCap: 100 } })),
    {
      narrowing: [N(`${A}/limits/lockTimeoutMs`, 'changed', 'limit-lowered'), N(`${A}/limits/rowCap`, 'changed', 'limit-lowered')],
      widening: [W('/environments/beta/limits/lockTimeoutMs', 'changed', 'limit-raised'), W('/environments/beta/limits/rowCap', 'added', 'limit-raised')],
    },
  ],
  [
    'a defaults limit is judged by each environment that takes it on either side',
    withDefaults({ limits: { rowCap: 800 } }, edited((c) => (c.environments.beta.limits = { rowCap: 100 }))),
    withDefaults({ limits: { rowCap: 300 } }),
    { widening: [W('/defaults/limits/rowCap', 'changed', 'limit-raised'), W('/environments/beta/limits/rowCap', 'removed', 'limit-raised')] },
  ],
  ['wallClockMs added above the implied budget is widening', base(), alphaWith({ limits: { wallClockMs: 60000 } }), { widening: [W(`${A}/limits/wallClockMs`, 'added', 'limit-raised')] }],
  ['wallClockMs added below the implied budget is narrowing', base(), alphaWith({ limits: { wallClockMs: 40000 } }), { narrowing: [N(`${A}/limits/wallClockMs`, 'added', 'limit-lowered')] }],
  ['wallClockMs removed from above the implied budget is narrowing', alphaWith({ limits: { wallClockMs: 60000 } }), base(), { narrowing: [N(`${A}/limits/wallClockMs`, 'removed', 'limit-lowered')] }],
  ['wallClockMs removed from below the implied budget is widening', alphaWith({ limits: { wallClockMs: 40000 } }), base(), { widening: [W(`${A}/limits/wallClockMs`, 'removed', 'limit-raised')] }],
  ['lockTimeoutMs lowered is narrowing', alphaWith({ limits: { lockTimeoutMs: 5000 } }), alphaWith({ limits: { lockTimeoutMs: 2000 } }), { narrowing: [N(`${A}/limits/lockTimeoutMs`, 'changed', 'limit-lowered')] }],
  [
    'requestTimeoutMs lowered is narrowing',
    alphaWith({ limits: { requestTimeoutMs: 30000 } }),
    alphaWith({ limits: { requestTimeoutMs: 20000 } }),
    { narrowing: [N(`${A}/limits/requestTimeoutMs`, 'changed', 'limit-lowered')] },
  ],

  [
    'write.mode approve to off in an environment named write is narrowing',
    edited((c) => {
      c.environments = { write: { server: 'db.example.test', databases: ['app'], auth: READER, expect: { serverName: 'w-host' }, write: { auth: WRITER, mode: 'approve' } } };
    }),
    edited((c) => {
      c.environments = { write: { server: 'db.example.test', databases: ['app'], auth: READER, expect: { serverName: 'w-host' }, write: { auth: WRITER, mode: 'off' } } };
    }),
    { narrowing: [N('/environments/write/write/mode', 'changed', 'write-mode-off')] },
  ],
  [
    'server changed in an environment named write is widening',
    edited((c) => {
      c.environments = { write: { server: 'db.example.test', databases: ['app'], auth: READER } };
    }),
    edited((c) => {
      c.environments = { write: { server: 'db2.example.test', databases: ['app'], auth: READER } };
    }),
    { widening: [W('/environments/write/server', 'changed', 'endpoint-changed')] },
  ],

  ['$schema changed is widening', { $schema: 'one.json', ...base() }, { $schema: 'two.json', ...base() }, { widening: [W('/$schema', 'changed', 'widening-default')] }],
  ['an unknown key is unclassified widening', base(), alphaWith({ futureKey: { on: true } }), { widening: [W(`${A}/futureKey`, 'added', 'unclassified')] }, { unparsed: true }],

  ['equal configs give no change', base(), base(), {}],
  [
    'mixed rowCap lowered and database added splits by class',
    alphaWith({ limits: { rowCap: 500 } }),
    alphaWith({ limits: { rowCap: 100 }, databases: ['app', 'reporting', 'sales'] }),
    { narrowing: [N(`${A}/limits/rowCap`, 'changed', 'limit-lowered')], widening: [W(`${A}/databases`, 'changed', 'database-added')] },
  ],
];

const HELPER = '/opt/secrets/print-secret';
const S75_BEFORE = edited(
  (c) => {
    c.environments.beta.auth.password = { command: [HELPER, 'beta-reader'] };
  },
  alphaWith({ expect: { serverName: 'alpha-host' }, write: { auth: WRITER, mode: 'off' }, limits: { rowCap: 500 } }),
);
const S75_AFTER = edited((c) => {
  c.environments.alpha.databases.push('sales');
  c.environments.alpha.write.mode = 'approve';
  c.environments.alpha.limits.rowCap = 5000;
  c.environments.beta.write = { auth: structuredClone(WRITER) };
  c.environments.beta.auth.password.command = [HELPER, 'other-reader'];
}, S75_BEFORE);

describe('classifyConfigDiff directions', () => {
  for (const [name, previous, next, expected, { unparsed = false } = {}] of CASES) {
    it(name, () => {
      const [before, after] = unparsed ? [previous, next] : [parse(previous), parse(next)];
      assert.deepEqual(classifyConfigDiff(before, after), { narrowing: expected.narrowing ?? [], widening: expected.widening ?? [] });
    });
  }

  it('configs differing only in key order give no change', () => {
    const reversed = (value) =>
      Array.isArray(value) || typeof value !== 'object' || value === null
        ? value
        : Object.fromEntries(
            Object.entries(value)
              .reverse()
              .map(([key, child]) => [key, reversed(child)]),
          );
    const config = alphaWith({ write: { auth: WRITER, maxRows: 5 }, limits: { rowCap: 10, lockTimeoutMs: 1 } });
    assert.notDeepEqual(Object.keys(reversed(config)), Object.keys(config));
    assert.deepEqual(classifyConfigDiff(parse(config), parse(reversed(config))), { narrowing: [], widening: [] });
  });

  it('a first valid config after none is widening', () => {
    assert.deepEqual(classifyConfigDiff(undefined, parse(base())), { narrowing: [], widening: [W('', 'added', 'first-valid-config')] });
  });

  it('the S75 acceptance set is all widening', () => {
    assert.deepEqual(classifyConfigDiff(parse(S75_BEFORE), parse(S75_AFTER)), {
      narrowing: [],
      widening: [
        W(`${A}/databases`, 'changed', 'database-added'),
        W(`${A}/limits/rowCap`, 'changed', 'limit-raised'),
        W(`${A}/write/mode`, 'changed', 'write-mode-loosened'),
        W('/environments/beta/auth/password/command', 'changed', 'auth-changed'),
        W('/environments/beta/write', 'added', 'write-block-added'),
      ],
    });
  });

  it('classifies every secret-reference field and top-level cap as widening when it changes', () => {
    const withRef = (ref) => edited((c) => (c.environments.beta.auth.password = ref));
    const command = { command: [HELPER, 'beta-reader'] };
    for (const [field, value] of [['timeoutMs', 5], ['maxStdoutBytes', 64], ['allowedEnv', ['HOME']], ['cacheLastKnownGood', true], ['maxAgeMs', 10]]) {
      assert.deepEqual(classifyConfigDiff(parse(withRef(command)), parse(withRef({ ...command, [field]: value }))).widening, [
        W(`/environments/beta/auth/password/${field}`, 'added', 'auth-changed'),
      ], field);
    }
    const capped = edited((c) => (c.limits = { maxPools: 2 }));
    assert.deepEqual(classifyConfigDiff(parse(capped), parse(edited((c) => (c.limits = { maxPools: 3 })))).widening, [W('/limits/maxPools', 'changed', 'widening-default')]);
  });
});

describe('classifyConfigDiff output', () => {
  it('holds the whole diff as classifier-error when reading a config throws', () => {
    const broken = {
      schemaVersion: 1,
      get environments() {
        throw new Error('environments unreadable');
      },
    };
    assert.deepEqual(classifyConfigDiff(parse(base()), broken), { narrowing: [], widening: [W('', 'changed', 'classifier-error')] });
  });

  it('carries no property value from either side', () => {
    const side = (tag) =>
      alphaWith({
        server: `Zq9server${tag}`,
        databases: [`Zq9db${tag}`, `Zq9db${tag}two`],
        defaultDatabase: `Zq9db${tag}`,
        expect: { serverName: `Zq9name${tag}` },
        auth: { type: 'sql-login', user: { env: `Zq9_USER_${tag}` }, password: { env: `Zq9_PASS_${tag}` } },
        write: { auth: { type: 'sql-login', user: { env: `Zq9_WUSER_${tag}` }, password: { env: `Zq9_WPASS_${tag}` } } },
      });
    const result = classifyConfigDiff(parse(side('A')), parse(side('B')));
    assert.deepEqual(
      result.widening.map(({ pointer }) => pointer),
      [
        `${A}/auth/password/env`,
        `${A}/auth/user/env`,
        `${A}/databases`,
        `${A}/expect/serverName`,
        `${A}/server`,
        `${A}/write/auth/password/env`,
        `${A}/write/auth/user/env`,
      ],
    );
    assert.deepEqual(
      result.narrowing.map(({ pointer }) => pointer),
      [`${A}/databases`, `${A}/defaultDatabase`],
    );
    assert.equal(JSON.stringify(result).includes('Zq9'), false, JSON.stringify(result));
  });

  it('returns frozen lists sorted by pointer', () => {
    const narrowed = alphaWith({ limits: { rowCap: 100 }, write: { auth: WRITER, mode: 'off', maxRows: 5 } }, edited((c) => delete c.environments.beta, S75_BEFORE));
    const results = [classifyConfigDiff(parse(S75_BEFORE), parse(S75_AFTER)), classifyConfigDiff(parse(S75_BEFORE), parse(narrowed))];
    assert.deepEqual(
      results.map(({ narrowing, widening }) => [narrowing.length, widening.length]),
      [
        [0, 5],
        [3, 0],
      ],
    );
    for (const result of results) {
      assert.equal(Object.isFrozen(result), true);
      for (const list of [result.narrowing, result.widening]) {
        assert.equal(Object.isFrozen(list), true);
        assert.equal(list.every(Object.isFrozen), true);
        const pointers = list.map(({ pointer }) => pointer);
        assert.deepEqual(pointers, [...pointers].sort());
      }
    }
  });
});
