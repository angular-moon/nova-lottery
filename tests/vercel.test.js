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
const { prepare, latestProduction, archivedBuild } = require('../tools/vercel/prepare');
const { buildInfo } = require('../tools/release');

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
  assert.equal(config.git.deploymentEnabled, false);
});

const currentArchives = ['NOVA-Desktop-Web.zip', 'NOVA-Mobile-Web.zip'];
const legacyArchives = ['NOVA-Web.zip', 'NOVA-Mobile.zip'];

function fixture(t, archives = currentArchives) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'nova-site-test-'));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const output = path.join(root, 'public');
  const release = {
    repository: 'angular-moon/nova-lottery', tag: 'test/v1+2', commit: 'a'.repeat(40), run: '52132006100-1', sha256: {},
  };
  const urls = [];
  for (const archive of archives) {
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
    assert.ok(archives.includes(archive));
    const target = archive === archives[0] ? 'web' : 'mobile';
    const folder = target === 'web' ? 'NOVA-Web' : 'NOVA-Mobile';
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

test('web-only tags retain the full label and embed the three-part application version', () => {
  const commit = 'b'.repeat(40);
  const env = { GITHUB_ACTIONS: 'true', GITHUB_REF_TYPE: 'tag', GITHUB_REF_NAME: 'web-v1.2.3' };
  const info = buildInfo('4.8', env, command => command === 'rev-parse' ? commit : '');
  assert.equal(info.version, '1.2.3');
  assert.equal(info.tag, 'web-v1.2.3');
  assert.equal(info.label, 'web-v1.2.3 · ' + commit.slice(0, 12));
});

test('production follows the newest published stable or web tag, excluding unrelated, draft and RC releases', () => {
  const stable = {
    id: 1, tag_name: 'v3.1.0', draft: false, prerelease: false, published_at: '2026-12-25T00:00:00Z',
  };
  const web = { ...stable, id: 2, tag_name: 'web-v1.0.0', published_at: '2026-12-26T00:00:00Z' };
  const newer = { ...stable, id: 3, tag_name: 'v3.1.1', published_at: '2026-12-27T00:00:00Z' };
  const ignored = [
    { ...newer, tag_name: 'v4.0.0-rc.1' }, { ...newer, tag_name: 'other' },
    { ...newer, tag_name: 'web-v1.0.1', draft: true }, { ...newer, published_at: null },
    { ...newer, prerelease: true },
  ];
  assert.equal(latestProduction(ignored), undefined);
  assert.equal(latestProduction([...ignored, stable]), stable);
  assert.equal(latestProduction([stable, ...ignored, web]), web);
  assert.equal(latestProduction([{ ...web, prerelease: true }, stable]), stable);
  assert.equal(latestProduction([newer, web, stable]), newer);
  assert.equal(latestProduction([web, { ...newer, published_at: web.published_at }]).id, newer.id);
});

test('tag publishing and a manual retry prepare the same verified release', t => {
  const { release } = fixture(t);
  release.tag = 'web-v1.2.3';
  const latest = {
    tag_name: release.tag, draft: false, prerelease: false, published_at: '2026-12-27T15:55:40Z', target_commitish: 'main',
    assets: Object.entries(release.sha256).map(([name, hash]) => ({ name, state: 'uploaded', digest: 'sha256:' + hash })),
  };
  const common = { GITHUB_REPOSITORY: release.repository, GITHUB_RUN_ID: '52132006100', GITHUB_RUN_ATTEMPT: '1' };
  const tag = {
    ...common, GITHUB_EVENT_NAME: 'push', GITHUB_REF: 'refs/tags/' + release.tag, RELEASE_COMMIT: release.commit,
    WEB_SHA256: release.sha256['NOVA-Desktop-Web.zip'], MOBILE_SHA256: release.sha256['NOVA-Mobile-Web.zip'],
  };
  const retry = { ...common, GITHUB_EVENT_NAME: 'workflow_dispatch', GITHUB_REF: 'refs/heads/main' };
  function resolve(name) {
    assert.equal(name, release.tag);
    return release.commit;
  }
  assert.deepEqual(prepare(tag, latest, resolve), release);
  assert.deepEqual(prepare(retry, latest, resolve), release);
  assert.equal(prepare({ ...tag, GITHUB_REF: 'refs/tags/v1.0.0' }, latest, assert.fail), null);
  assert.equal(prepare(tag, { ...latest, tag_name: 'v1.3.0' }, assert.fail), null);
  assert.throws(() => prepare(retry, { ...latest, tag_name: 'v1.3.0-rc.1' }, assert.fail), /published/);
  assert.throws(() => prepare(retry, { ...latest, tag_name: 'nightly' }, assert.fail), /published/);
  assert.throws(() => prepare({ ...retry, GITHUB_REF: 'refs/heads/dev' }, latest, resolve), /main/);
  assert.throws(() => prepare({ ...tag, GITHUB_REF: 'refs/heads/main' }, latest, resolve), /tag/);
  assert.throws(() => prepare(tag, latest, () => 'b'.repeat(40)), /tag changed/);
  assert.throws(() => prepare({ ...tag, WEB_SHA256: 'b'.repeat(64) }, latest, resolve), /NOVA-Desktop-Web/);
  assert.throws(() => prepare({ ...tag, MOBILE_SHA256: '' }, latest, resolve), /NOVA-Mobile/);
  assert.throws(() => prepare(retry, { ...latest, draft: true }, resolve), /published/);
  latest.assets.push(...legacyArchives.map(name => ({ name, state: 'uploaded', digest: 'sha256:' + 'c'.repeat(64) })));
  assert.deepEqual(prepare(retry, latest, resolve), release);
  latest.assets[1].state = 'open';
  assert.throws(() => prepare(retry, latest, resolve), /NOVA-Mobile/);
  latest.assets.splice(1, 1);
  assert.throws(() => prepare(retry, latest, resolve), /NOVA-Mobile-Web/);
});

test('manual deployment checks both original ZIP digests and recovers only a consistent source revision', t => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'nova-retry-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const { release } = fixture(t);
  for (const name of Object.keys(release.sha256)) fs.writeFileSync(path.join(dir, name), name);
  const commit = 'b'.repeat(40);
  let change = {};
  const read = (cmd, [flag, zip, entry]) => {
    const target = zip.endsWith('NOVA-Desktop-Web.zip') ? 'web' : 'mobile';
    assert.equal(cmd, 'unzip');
    assert.equal(flag, '-p');
    assert.equal(entry, target === 'web' ? 'NOVA-Web/BUILD.json' : 'NOVA-Mobile/BUILD.json');
    return JSON.stringify({ tag: release.tag, commit, target, dirty: false, ...(target === 'web' && change) });
  };
  assert.deepEqual(archivedBuild(release, dir, read), { ...release, commit });
  for (change of [{ tag: 'other' }, { target: 'mobile' }, { dirty: true }, { commit: release.commit }, { commit: '' }]) {
    assert.throws(() => archivedBuild(release, dir, read), /metadata/);
  }
  fs.writeFileSync(path.join(dir, 'NOVA-Desktop-Web.zip'), 'modified');
  assert.throws(() => archivedBuild(release, dir, assert.fail), /SHA-256/);
});

test('Vercel builds both editions from the exact release and keeps only static files', async t => {
  const { output, release, urls } = fixture(t);
  fs.mkdirSync(output);
  fs.writeFileSync(path.join(output, 'index.html'), 'router');
  await build(release, output);
  const base = 'https://github.com/angular-moon/nova-lottery/releases/download/test%2Fv1%2B2/';
  assert.deepEqual(urls, [base + 'NOVA-Desktop-Web.zip', base + 'NOVA-Mobile-Web.zip']);
  assert.equal(fs.readFileSync(path.join(output, 'index.html'), 'utf8'), 'router');
  for (const [route, extras] of [['pc', ['nova-browser.js']], ['mobile', ['mobile.js', 'mobile.css', 'storage.js', 'jsQR.js', 'jsQR-LICENSE.txt']]]) {
    const files = fs.readdirSync(path.join(output, route));
    for (const file of ['BUILD.json', 'index.html', 'index.js', 'index.pck', 'index.wasm', 'LICENSE', ...extras]) {
      assert.ok(files.includes(file), file);
    }
    assert.ok(!files.some(name => /\.(cmd|cjs|csv|zip)$|roster-page\.html/.test(name)));
  }
});

test('legacy release pairs still support manual deployments with checked assets and metadata', async t => {
  const { output, release, urls } = fixture(t, legacyArchives);
  release.tag = 'v1.0.0';
  const retry = { GITHUB_REPOSITORY: release.repository, GITHUB_RUN_ID: '52132006100', GITHUB_RUN_ATTEMPT: '1',
    GITHUB_EVENT_NAME: 'workflow_dispatch', GITHUB_REF: 'refs/heads/main' };
  const latest = {
    tag_name: release.tag, draft: false, prerelease: false, published_at: '2026-12-27T15:55:40Z',
    assets: Object.entries(release.sha256).map(([name, hash]) => ({ name, state: 'uploaded', digest: 'sha256:' + hash })),
  };
  const manifest = prepare(retry, latest, () => release.commit);
  assert.deepEqual(manifest, release);
  const dir = path.dirname(output);
  for (const name of legacyArchives) fs.writeFileSync(path.join(dir, name), name);
  const original = archivedBuild(manifest, dir, (command, [flag, zip, entry]) => {
    assert.equal(entry, path.basename(zip, '.zip') + '/BUILD.json');
    return JSON.stringify({ tag: release.tag, commit: release.commit, dirty: false,
      target: zip.endsWith('NOVA-Web.zip') ? 'web' : 'mobile' });
  });
  await build(original, output);
  assert.deepEqual(urls.map(url => path.basename(url)), legacyArchives);
});

test('Vercel identifies each deployment attempt even when the release is unchanged', async t => {
  const { output, release } = fixture(t);
  const { tag, commit } = release;
  for (const run of [release.run, '52132006100-2']) {
    const directory = path.join(output, run);
    await build({ ...release, run }, directory);
    const marker = JSON.parse(fs.readFileSync(path.join(directory, 'deployment.json'), 'utf8'));
    assert.deepEqual(marker, { tag, commit, run });
  }
});

test('Vercel rejects invalid sources before downloading and corrupt ZIPs before unpacking', async t => {
  const { output, release, urls, unzip } = fixture(t);
  for (const change of [{ repository: 'other/repo' }, { tag: '..' }, { commit: null }, { sha256: {} }]) {
    await assert.rejects(build({ ...release, ...change }, output), /manifest/);
  }
  for (const run of [undefined, ['1-1'], '42', '0-1', '1-0', '01-1', '1-01', '1-1extra']) {
    await assert.rejects(build({ ...release, run }, output), /manifest/);
  }
  for (const [desktop, mobile] of [[currentArchives[0], legacyArchives[1]], [legacyArchives[0], currentArchives[1]]]) {
    const sha256 = { [desktop]: 'b'.repeat(64), [mobile]: 'c'.repeat(64) };
    await assert.rejects(build({ ...release, sha256 }, output), /manifest/);
  }
  assert.equal(urls.length, 0);
  release.sha256['NOVA-Mobile-Web.zip'] = 'b'.repeat(64);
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
