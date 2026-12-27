'use strict';

const assert = require('node:assert/strict');
const { once } = require('node:events');
const fs = require('node:fs');
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');

const local = '127.0.0.1';
const ip = '192.168.9.21';
const mobile = 'http://' + ip + ':8766';
const code = 'N0va-9x_bc12';
const other = 'Bbcd1234_12-';
const page = '<!doctype html><title>接收名单</title>';
const person = { code: '001', title: '测试人员', tags: ['星河组', '志愿者'], actor: 0, sex: '男' };
const roster = { title: '一组', people: [person] };
const packet = { format: 'nova-rosters', version: 2, rosters: [roster] };
const payload = JSON.stringify(packet);

async function request(host, route, method, headers = {}, body = '') {
  const req = http.request({ host: local, port: Number(host.split(':')[1]), path: route, method,
    headers: { Host: host, ...headers }, agent: false });
  const response = once(req, 'response');
  req.end(body);
  const [res] = await response;
  let text = '';
  res.setEncoding('utf8');
  for await (const chunk of res) text += chunk;
  if (route.startsWith('/share/') || host.startsWith(ip + ':')) {
    assert.equal(res.headers['cache-control'], 'no-store');
    assert.equal(res.headers['x-frame-options'], 'DENY');
    assert.equal(res.headers['x-content-type-options'], 'nosniff');
    if (res.statusCode >= 400) assert.ok(JSON.parse(text).issue);
  }
  return { status: res.statusCode, headers: res.headers, text };
}

async function fixture(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'nova-share-'));
  const script = path.join(dir, 'serve.cjs');
  fs.copyFileSync(path.resolve(__dirname, '../tools/web/serve.js'), script);
  fs.writeFileSync(path.join(dir, 'index.html'), 'desk');
  fs.writeFileSync(path.join(dir, 'roster-page.html'), page);
  const receivers = [];
  // Supply a synthetic network interface and force every socket onto loopback.
  t.mock.method(os, 'networkInterfaces', () => ({
    test: [ip, ip, '10.0.0.2', '172.31.0.100', '172.32.0.1', '203.0.113.2', local]
      .map(address => ({ address, family: 'IPv4', internal: false })),
  }));
  const listen = http.Server.prototype.listen;
  t.mock.method(http.Server.prototype, 'listen', function (port, host, ready) {
    assert.equal(port, 0);
    if (host === ip) receivers.push(this);
    else assert.equal(host, local);
    return listen.call(this, port, local, ready);
  });
  const desk = require(script).serve(0);
  t.after(() => {
    for (const server of [desk, ...receivers]) if (server.listening) server.close();
    for (const file of ['serve.cjs', 'index.html', 'roster-page.html']) fs.rmSync(path.join(dir, file), { force: true });
    fs.rmdirSync(dir);
  });
  await once(desk, 'listening');
  const host = local + ':' + desk.address().port;
  const control = (route, data = {}, extra = {}, method = 'POST') => request(host, '/share/' + route, method,
    { Origin: 'http://' + host, 'Content-Type': 'application/json', 'X-NOVA-Share': '1', ...extra },
    typeof data === 'string' ? data : JSON.stringify(data));
  const start = async (fields = {}) => {
    const result = await control('start', { ip, code, payload, ...fields });
    assert.equal(result.status, 200, result.text);
    const url = new URL(JSON.parse(result.text).url);
    assert.equal(url.href, 'http://' + ip + ':' + receivers.at(-1).address().port + '/');
    return url.host;
  };
  return { host, dir, desk, control, start, receivers };
}

test('only the local desk can prepare one bounded NOVA roster on a local private IPv4', async t => {
  const { host, dir, control, receivers } = await fixture(t);
  assert.deepEqual(JSON.parse((await control('addresses')).text).addresses, [ip, '10.0.0.2', '172.31.0.100']);
  for (const override of [{ Host: 'localhost' }, { Origin: 'null' }, { Origin: mobile }, { 'X-NOVA-Share': '0' },
    { 'X-NOVA-Share': ['1', '1'] }, { 'Content-Type': 'text/plain' }]) {
    assert.ok((await control('addresses', {}, override)).status >= 400);
  }
  assert.equal((await control('addresses', '', {}, 'GET')).status, 403);
  assert.equal((await control('addresses', 'x'.repeat(1025))).status, 413);
  assert.equal((await control('addresses', '{')).status, 400);
  assert.equal((await request(host, '/roster-page.html', 'GET')).status, 404);
  assert.equal((await request(host, '/roster', 'POST')).status, 404);
  for (const fields of [{ ip: local }, { ip: '0.0.0.0' }, { ip: '192.168.9.22' }, { ip: '203.0.113.2' },
    { code: 'bad' }, { code: 'abcdefghijk/' }, { payload: 'not json' }, { payload: ' '.repeat(2 ** 21) + payload },
    { payload: JSON.stringify({ ...packet, rosters: [roster, roster] }) },
    { payload: JSON.stringify({ ...packet, rosters: [{ ...roster, people: [person, person] }] }) },
    { payload: JSON.stringify({ ...packet, version: 1 }) },
    { payload: JSON.stringify({ ...packet, records: [] }) }]) {
    assert.equal((await control('start', { ip, code, payload, ...fields })).status, 400);
  }
  fs.unlinkSync(path.join(dir, 'roster-page.html'));
  assert.equal((await control('start', { ip, code, payload, html: 'not trusted' })).status, 503);
  assert.equal(receivers.length, 0);
});

test('sharing preserves both themes and rejects invalid or unrelated person fields', async t => {
  const { control, start } = await fixture(t);
  const encode = people => JSON.stringify({ ...packet, rosters: [{ ...roster, people }] });
  for (const change of [{ actor: 107 }, { actor: -1 }, { actor: 48.5 }, { actor: '49' },
    { other_actor: 47 }, { actor: 48, other_actor: 106 }, { other_actor: 107 }, { other_actor: '48' },
    { tags: '星河组' }, { tags: [''] }, { tags: ['A','A'] }, { tags: ['A,B'] }, { tags: [1] },
    { tags: ['A'.repeat(126), 'BC'] }, { tags: [' B'] }, { other_actor: null }, { history: [] }, { other_actor: 48, history: [] }]) {
    const bad = encode([{ ...person, ...change }]);
    assert.equal((await control('start', { ip, code, payload: bad })).status, 400);
  }
  const data = encode([{ ...person, actor: 48 }, { ...person, code: '002', other_actor: 48 },
    { ...person, code: '003', actor: 106, other_actor: 47, sex: '' }]);
  const host = await start({ payload: data });
  const response = await request(host, '/roster', 'POST', { Origin: mobile, 'X-Nova-Key': code });
  assert.equal(response.status, 200);
  assert.equal(response.text, data);
});

test('receiver serves a fixed page, releases one full response and retires its code', async t => {
  const { control, start, receivers } = await fixture(t);
  const large = payload + ' '.repeat(2 ** 21 - Buffer.byteLength(payload));
  const host = await start({ html: 'not trusted', payload: large });
  assert.equal((await request(host, '/', 'GET')).text, page);
  assert.equal((await request(host, '/index.html', 'GET')).status, 404);
  const headers = { Origin: 'http://' + host, 'X-Nova-Key': code };
  for (const override of [{ Host: 'localhost' }, { Origin: 'null' }, { Origin: 'http://' + ip + ':8765' },
    { 'X-Nova-Key': other }, { 'X-Nova-Key': [code, code] }]) {
    const result = await request(host, '/roster', 'POST', { ...headers, ...override });
    assert.equal(result.status, 403);
    assert.equal(result.headers['access-control-allow-origin'], undefined);
  }
  assert.equal((await request(host, '/roster', 'GET', headers)).status, 403);
  assert.equal((await request(host, '/roster', 'POST', headers, '{}')).status, 400);
  assert.equal((await control('start', { ip, code: other, payload })).status, 409);
  assert.equal((await control('stop', { code: other })).status, 409);
  assert.deepEqual(JSON.parse((await control('status', { code })).text), { active: true });
  const success = await request(host, '/roster', 'POST', headers);
  assert.equal(success.status, 200);
  assert.equal(success.text, large);
  assert.equal(success.headers['access-control-allow-origin'], undefined);
  assert.ok(!receivers[0].listening);
  assert.deepEqual(JSON.parse((await control('status', { code })).text), { active: false });
  assert.equal((await control('start', { ip, code, payload })).status, 409);
});

test('mobile preflight only grants POST with X-Nova-Key on the same IP and port 8766', async t => {
  const { start } = await fixture(t);
  const host = await start();
  const headers = { Origin: mobile, 'Access-Control-Request-Method': 'POST', 'Access-Control-Request-Headers': 'x-nova-key' };
  for (const extra of [{ Origin: 'http://192.168.9.2:8766' }, { Origin: mobile + '.invalid' },
    { 'Access-Control-Request-Method': 'GET' }, { 'Access-Control-Request-Headers': 'x-nova-key, content-type' }]) {
    const denied = await request(host, '/roster', 'OPTIONS', { ...headers, ...extra });
    assert.equal(denied.status, 403);
    assert.equal(denied.headers['access-control-allow-origin'], undefined);
    assert.equal(denied.headers['access-control-allow-methods'], undefined);
  }
  const preflight = await request(host, '/roster', 'OPTIONS', headers);
  assert.equal(preflight.status, 204);
  assert.equal(preflight.headers['access-control-allow-origin'], mobile);
  assert.equal(preflight.headers['access-control-allow-methods'], 'POST');
  assert.equal(preflight.headers['access-control-allow-headers'], 'X-Nova-Key');
  assert.equal((await request(host, '/roster', 'POST', { Origin: mobile })).status, 403);
  const response = await request(host, '/roster', 'POST', { Origin: mobile, 'X-Nova-Key': code });
  assert.equal(response.headers['access-control-allow-origin'], mobile);
  assert.equal(response.text, payload);
});

test('stop, the two-minute deadline and desk shutdown all close the selected listener', async t => {
  const { start, control, desk, receivers } = await fixture(t);
  const schedule = global.setTimeout;
  let expire;
  t.mock.method(global, 'setTimeout', (fn, ms, ...args) => {
    if (ms === 120_000) expire = fn;
    return schedule(fn, ms, ...args);
  });
  await start();
  assert.equal((await control('stop', { code })).status, 200);
  assert.ok(!receivers[0].listening);
  assert.equal((await control('start', { ip, code, payload })).status, 409);
  await start({ code: other });
  expire();
  assert.ok(!receivers[1].listening);
  await start({ code: 'Something_34' });
  await new Promise(resolve => desk.close(resolve));
  assert.ok(!receivers[2].listening);
});
