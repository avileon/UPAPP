import test from 'node:test';
import assert from 'node:assert/strict';

import { config } from '../src/config.js';
import { startTestServer } from './helpers.js';

/** Beer coasters: /?qr=N resolves at scan time to a place or a URL. */
test('coaster QR links', async (t) => {
  const s = await startTestServer();
  t.after(() => s.close());
  const previous = config.adminToken;
  config.adminToken = 'op-key';
  t.after(() => { config.adminToken = previous; });
  const op = (method, path, body) =>
    s.call(method, path, { body, headers: { 'x-admin-token': 'op-key' } });
  s.registerVenue('PUB1');
  const scan = (q) => fetch(`${s.base}/?${q}`, { redirect: 'manual' });

  await t.test('an unassigned number shows the landing page', async () => {
    const r = await scan('qr=3');
    assert.equal(r.status, 200);
    assert.match(await r.text(), /AppDate/);
  });

  await t.test('a range goes to one pub, and scans are counted', async () => {
    const res = await op('POST', '/admin/qr/assign', { from: 1, to: 10, venue: 'PUB1' });
    assert.equal(res.status, 200);
    assert.equal(res.body.links.length, 10);
    const r = await scan('qr=4');
    assert.equal(r.status, 302);
    assert.equal(r.headers.get('location'), '/?venue=PUB1&src=qr4');
    const typo = await scan('qr-5');
    assert.equal(typo.headers.get('location'), '/?venue=PUB1&src=qr5');
    const list = await op('GET', '/admin/qr');
    assert.equal(list.body.links.find((l) => l.n === 4).scans, 1);
    assert.equal(list.body.links.find((l) => l.n === 4).venueName, 'Venue PUB1');
  });

  await t.test('one number to a custom URL, then cleared', async () => {
    await op('PUT', '/admin/qr/11', { url: 'https://example.com/menu' });
    assert.equal((await scan('qr=11')).headers.get('location'), 'https://example.com/menu');
    await op('PUT', '/admin/qr/11', {});
    assert.equal((await scan('qr=11')).status, 200);
  });

  await t.test('bad input is refused, and it needs the key', async () => {
    assert.equal((await op('PUT', '/admin/qr/12', { venue: 'NOPE' })).status, 400);
    assert.equal((await op('PUT', '/admin/qr/12', { url: 'javascript:alert(1)' })).status, 400);
    assert.equal((await op('PUT', '/admin/qr/0', {})).status, 400);
    assert.notEqual((await s.call('GET', '/admin/qr')).status, 200);
  });
});
