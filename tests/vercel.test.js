'use strict';

const assert = require('node:assert/strict');
const childProcess = require('node:child_process');
const { createHash } = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const { build, stage } = require('../tools/vercel/build');

test('the root selects a fixed edition and keeps query strings and fragments', () => {
  const html = fs.readFileSync(path.join(__dirname, '../tools/vercel/public/index.html'), 'utf8');
  const script = html.match(/<script>([\s\S]*?)<\/script>/)[1];
  for (const [navigator, edition] of [
    [{ userAgent: 'Windows Chrome' }, 'pc'],
    [{ userAgent: 'Android Chrome' }, 'mobile'],
    [{ userAgent: 'iPhone Safari' }, 'mobile'],
    [{ userAgent: 'Macintosh Safari', platform: 'MacIntel', maxTouchPoints: 5 }, 'mobile'],
    [{ userAgent: 'Chrome', userAgentData: { mobile: true } }, 'mobile'],
  ]) {
    let destination;
    const location = { search: '?x=1', hash: '#demo', replace: url => { destination = url; } };
    vm.runInNewContext(script, { navigator, location });
    assert.equal(destination, '/' + edition + '/?x=1#demo');
  }
  const config = require('../tools/vercel/vercel.json');
  assert.equal(config.trailingSlash, true);
  assert.equal(config.git.deploymentEnabled['**'], false);
  assert.equal(config.git.deploymentEnabled['web-production'], true);
});

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'nova-site-test-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const output = path.join(root, 'public');
  const release = { repository: 'angular-moon/nova-lottery', tag: 'test/v1+2', commit: 'a'.repeat(40), sha256: {} };
  const urls = [];
  for (const archive of ['NOVA-Web.zip', 'NOVA-Mobile.zip']) {
    release.sha256[archive] = createHash('sha256').update(archive).digest('hex');
  }
  t.mock.method(globalThis, 'fetch', async url => {
    urls.push(url);
    return new Response(url.split('/').pop());
  });
  // Simulate the allowlisted extraction without requiring an actual ZIP utility on the test host.
  const unzip = t.mock.method(childProcess, 'execFileSync', (command, [flag, archive, ...entries], { cwd }) => {
    assert.equal(command, 'unzip');
    assert.equal(flag, '-q');
    assert.equal(fs.readFileSync(path.join(cwd, archive), 'utf8'), archive);
    const folder = archive.slice(0, -4);
    const target = folder === 'NOVA-Web' ? 'web' : 'mobile';
    const data = {
      'BUILD.json': JSON.stringify({ target, tag: release.tag, commit: release.commit, dirty: false }),
      'index.wasm': '\0asm', 'index.pck': 'GDPC',
    };
    fs.mkdirSync(path.join(cwd, folder));
    for (const entry of entries) {
      assert.match(entry, /^NOVA-(Web|Mobile)\/[\w.-]+$/);
      fs.writeFileSync(path.join(cwd, entry), data[path.basename(entry)] || target);
    }
    fs.writeFileSync(path.join(cwd, folder, 'secret.csv'), 'private');
  });
  return { output, release, urls, unzip };
}

test('Vercel builds both editions from the exact release and keeps only static files', async t => {
  const { output, release, urls } = fixture(t);
  fs.mkdirSync(output);
  fs.writeFileSync(path.join(output, 'index.html'), 'router');
  await build(release, output);
  const base = 'https://github.com/angular-moon/nova-lottery/releases/download/test%2Fv1%2B2/';
  assert.deepEqual(urls, [base + 'NOVA-Web.zip', base + 'NOVA-Mobile.zip']);
  assert.equal(fs.readFileSync(path.join(output, 'index.html'), 'utf8'), 'router');
  for (const [route, extras] of [['pc', ['nova-browser.js']], ['mobile', ['mobile.js', 'mobile.css', 'storage.js', 'jsQR.js', 'jsQR-LICENSE.txt']]]) {
    const files = fs.readdirSync(path.join(output, route));
    for (const file of ['BUILD.json', 'index.html', 'index.js', 'index.pck', 'index.wasm', 'LICENSE', ...extras]) {
      assert.ok(files.includes(file), file);
    }
    assert.ok(!files.some(name => /\.(cmd|cjs|csv|zip)$|roster-page\.html/.test(name)));
  }
});

test('Vercel rejects invalid sources before downloading and corrupt ZIPs before unpacking', async t => {
  const { output, release, urls, unzip } = fixture(t);
  for (const change of [{ repository: 'other/repo' }, { tag: '..' }, { commit: null }, { sha256: {} }]) {
    await assert.rejects(build({ ...release, ...change }, output), /manifest/);
  }
  assert.equal(urls.length, 0);
  release.sha256['NOVA-Mobile.zip'] = 'b'.repeat(64);
  await assert.rejects(build(release, output), /SHA-256 mismatch for NOVA-Mobile/);
  assert.equal(unzip.mock.callCount(), 1);
  assert.ok(!fs.existsSync(output));
});

test('Vercel rejects mixed or dirty packages, missing assets and invalid binary headers', async t => {
  const { output, release } = fixture(t);
  await build(release, output);
  const next = path.join(output, 'next');
  fs.renameSync(path.join(output, 'pc'), path.join(output, 'NOVA-Web'));
  const mobile = path.join(output, 'NOVA-Mobile');
  fs.renameSync(path.join(output, 'mobile'), mobile);
  const info = path.join(mobile, 'BUILD.json');
  const original = JSON.parse(fs.readFileSync(info, 'utf8'));
  for (const change of [{ target: 'web' }, { tag: 'other' }, { commit: 'b'.repeat(40) }, { dirty: true }]) {
    fs.writeFileSync(info, JSON.stringify({ ...original, ...change }));
    assert.throws(() => stage(release, output, next), /metadata/);
  }
  fs.writeFileSync(info, JSON.stringify(original));
  fs.writeFileSync(path.join(mobile, 'index.pck'), 'bad');
  assert.throws(() => stage(release, output, next), /header/);
  fs.unlinkSync(path.join(mobile, 'storage.js'));
  assert.throws(() => stage(release, output, next), /storage\.js/);
  assert.ok(!fs.existsSync(next));
});
