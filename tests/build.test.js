'use strict';

const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { bundledAssets, needsImport } = require('../tools/assets');
const { selectTargets, canRun, prepareOutput, publishReleases } = require('../tools/build');
const { templateDirectory, downloadArchive } = require('../tools/templates');
const { runGodot } = require('../tools/godot');
const { buildInfo } = require('../tools/release');
const { parseCommand } = require('../nova');
const { verify } = require('../tools/web/build');
const { signingProfile, configure: configureAndroid, releaseCode, certificateHash,
  releaseCertificate, scannerDependency } = require('../tools/android/build');

test('Android release signing fails closed on missing credentials, dirty builds or mismatched tags', () => {
  const info = { version: '1.0.0', tag: 'v1.0.0', dirty: false, commit: 'a'.repeat(40) };
  const env = { NOVA_ANDROID_RELEASE: '1', NOVA_ANDROID_KEYSTORE: 'release.p12',
    NOVA_ANDROID_ALIAS: 'nova-release', NOVA_ANDROID_STORE_PASS: 'fake' };
  const build = (change, override) => signingProfile({ ...info, ...change }, 'cache', { ...env, ...override });
  assert.throws(() => signingProfile(info, 'cache', { NOVA_ANDROID_RELEASE: '1' }), /requires/);
  for (const change of [{ dirty: true }, { commit: null }, { tag: 'v1.0.0-rc1' }, { version: '0.0.0' }]) {
    assert.throws(() => build(change), /requires/);
  }
  assert.throws(() => build({}, { NOVA_ANDROID_VERSION_CODE: '1' }), /requires/);
  assert.equal(build().id, 'org.novalottery.app');
  assert.equal(build().code, 1000000);
  assert.equal(releaseCode('v1.12.345'), 1012345);
  for (const tag of ['v0.0.0', '1.0.0', 'v1.01.0', 'v1.0.1000', 'v2100.1.0', 'v1.2.3-beta']) {
    assert.throws(() => releaseCode(tag));
  }
  const report = 'Number of signers: 1\r\nSigner #1 certificate SHA-256 digest: ' + releaseCertificate + '\r\n';
  assert.equal(certificateHash(report), releaseCertificate);
  assert.throws(() => certificateHash(report.replace('signers: 1', 'signers: 2')));
  assert.throws(() => certificateHash(report.replace('certificate', 'public key')));
});

test('Android keeps local installs apart from release builds and requires complete signing settings', () => {
  const info = { version: '1.2.3' };
  const local = signingProfile(info, 'cache', {});
  assert.equal(local.id, 'org.novalottery.app.local');
  assert.equal(local.code, 1002003);
  assert.equal(local.key, path.join('cache', 'android-local.keystore'));
  const env = { NOVA_ANDROID_KEYSTORE: 'release.jks', NOVA_ANDROID_ALIAS: 'nova',
    NOVA_ANDROID_STORE_PASS: 'test-only-value', NOVA_ANDROID_VERSION_CODE: '700' };
  const custom = signingProfile(info, 'cache', env);
  assert.equal(custom.id, 'org.novalottery.app');
  assert.equal(custom.code, 700);
  assert.equal(custom.local, false);
  assert.ok(!JSON.stringify(custom).includes(env.NOVA_ANDROID_STORE_PASS));
  for (const name of Object.keys(env).slice(0, 3)) {
    assert.throws(() => signingProfile(info, 'cache', { ...env, [name]: '' }), /together/);
  }
  for (const code of ['0', '-1', '1.5', 'bad', '2100000001']) {
    assert.throws(() => signingProfile(info, 'cache', { NOVA_ANDROID_VERSION_CODE: code }), /VERSION_CODE/);
  }
});

test('Android scanner rejects missing or tampered dependencies before compilation', async t => {
  const { work } = releaseFixture(t);
  await assert.rejects(scannerDependency(work, false), /--fetch-template/);
  fs.writeFileSync(path.join(work, 'zxing-core-3.5.3.jar'), 'tampered');
  await assert.rejects(scannerDependency(work, false), /SHA-256/);
});

test('Android staging keeps native storage and touch input without loading the browser bridge', t => {
  const { work } = releaseFixture(t);
  const at = name => path.join(work, name);
  const source = name => path.resolve(__dirname, '..', name);
  for (const dir of ['scripts', 'art', 'shaders']) fs.mkdirSync(at(dir));
  for (const name of ['project.godot', 'art/nova.svg', 'scripts/stage.gd', 'scripts/galaxy.gd',
    'scripts/relic.gd', 'scripts/event_store.gd', 'shaders/gilding.gdshader']) {
    fs.copyFileSync(source(name), at(name));
  }
  const profile = signingProfile({ version: '1.2.0' }, work, {});
  const font = at('fixture.ttf');
  fs.writeFileSync(font, 'test font');
  configureAndroid(work, at('android_release.apk'), { ttf: font }, profile);
  const read = name => fs.readFileSync(at(name), 'utf8');
  const config = read('project.godot');
  assert.match(config, /renderer\/rendering_method\.mobile="mobile"/);
  assert.match(config, /window\/handheld\/orientation=6/);
  assert.match(config, /run\/max_fps=60/);
  assert.match(config, /window\/dpi\/allow_hidpi=true/);
  for (const sensor of ['gravity', 'accelerometer', 'gyroscope']) {
    assert.ok(config.includes('sensors/enable_' + sensor + '=true'));
  }
  assert.match(read('scripts/stage.gd'), /preload\("res:\/\/scripts\/touch_collection\.gd"\)/);
  assert.match(read('scripts/galaxy.gd'), /badge_cell\(Badges.CELL,grid\)/);
  assert.match(read('scripts/galaxy.gd'), /Vector2i\(3072,1152\)/);
  assert.match(read('scripts/relic.gd'), /caption.size = Vector2i\(900,326\)/);
  assert.match(read('scripts/relic.gd'), /mini\(66,870\//);
  assert.match(read('shaders/gilding.gdshader'), /read_engraving\(uv\)/);
  assert.match(read('shaders/touch_caption.gdshaderinc'), /textureLod\(caption/);
  for (const asset of bundledAssets.filter(name => name.endsWith('.png'))) {
    const settings = read(asset + '.import');
    assert.match(settings, /compress\/mode=0/);
    assert.match(settings, /process\/size_limit=0/);
    assert.match(settings, /mipmaps\/generate=true/);
    assert.match(settings, /detect_3d\/compress_to=0/);
  }
  assert.doesNotMatch(config, /emulate_mouse_from_touch=false/);
  assert.equal(read('scripts/event_store.gd'), fs.readFileSync(source('scripts/event_store.gd'), 'utf8'));
  assert.doesNotMatch(read('scripts/app.gd'), /JavaScriptBridge/);
  assert.match(read('scripts/app.gd'), /DisplayServer\.file_dialog_show/);
  const preset = read('export_presets.cfg');
  assert.match(preset, /package\/unique_name="org\.novalottery\.app\.local"/);
  assert.match(preset, /permissions\/internet=true/);
  assert.match(preset, /permissions\/camera=true/);
  assert.match(preset, /permissions\/manage_external_storage=false/);
  assert.match(preset, /user_data_backup\/allow=false/);
  assert.doesNotMatch(preset, /keystore|password/i);
});

test('the build host selects the default but never limits the export targets', () => {
  const desktop = ['windows', 'linux', 'macos'];
  const targets = [...desktop, 'web', 'mobile', 'android'];
  for (const [host, local] of Object.entries({ win32: 'windows', linux: 'linux', darwin: 'macos' })) {
    assert.deepEqual(selectTargets(undefined, host), [local]);
    assert.deepEqual(selectTargets('desktop', host), desktop);
    assert.deepEqual(selectTargets('all', host), targets);
    for (const target of targets) {
      assert.deepEqual(selectTargets(target, host), [target]);
      assert.equal(canRun(target, host, 'x64'), local === target);
      assert.equal(canRun(target, host, 'arm64'), local === 'macos' && target === local);
    }
  }
  assert.deepEqual(selectTargets('macOS'), ['macos']);
  assert.deepEqual(parseCommand(['build', 'Android']).targets, ['android']);
  assert.equal(parseCommand(['test', 'android', '--with-display']).edition, 'android');
  assert.throws(() => selectTargets('unknown'), /build target/);
});

test('browser commands work without starting the desktop editor', () => {
  assert.deepEqual(parseCommand(['package', '--platform', 'Web']).targets, ['web']);
  const mobile = parseCommand(['build', '--target', 'mobile', '--console', 'my-godot', '-FetchTemplate']);
  assert.deepEqual(mobile.targets, ['mobile']);
  assert.equal(mobile.values.console, 'my-godot');
  assert.equal(mobile.values['fetch-template'], true);
  assert.equal(parseCommand(['serve', 'mobile', '--host', '192.168.1.2']).values.host, '192.168.1.2');
  assert.equal(parseCommand(['start', 'web']).command, 'serve');
  assert.equal(parseCommand(['run', 'mobile']).edition, 'mobile');
  assert.equal(parseCommand(['serve', 'mobile', '--addresses']).values.addresses, true);
  assert.equal(parseCommand(['test']).edition, 'desktop');
  assert.equal(parseCommand(['test', 'all', '--with-display']).edition, 'all');
  for (const edition of ['web', 'mobile']) {
    assert.equal(parseCommand(['test', edition]).edition, edition);
    assert.throws(() => parseCommand(['test', edition, '--with-display']), /not valid/);
  }
  for (const args of [['serve'], ['serve', 'all'], ['serve', 'android'], ['serve', 'web', '--host', '0.0.0.0'],
    ['serve', 'mobile', '--addresses', '--host', '192.168.1.2'], ['build', 'web', '--host', '127.0.0.1']]) {
    assert.throws(() => parseCommand(args));
  }
});

test('CLI rejects conflicting, repeated and misplaced options before starting Godot', () => {
  const script = path.resolve(__dirname, '../nova.js');
  for (const [args, message] of [
    [['build', 'unknown'], /build target/],
    [['package', 'linux', '--target', 'macos'], /build target/],
    [['build', '--target=windows', '--platform', 'linux'], /build target/],
    [['build', '--target', 'windows', '--target=linux'], /Repeated option/],
    [['build', '--target='], /Empty option/],
    [['build', '--fetch-template', '-FetchTemplate'], /Repeated option/],
    [['test', '--with-display', '-WithDisplay'], /Repeated option/],
    [['check', '--console=missing', '-Console', 'absent'], /Repeated option/],
    [['test', '--fetch-template'], /not valid for test/],
    [['build', '--with-display'], /not valid for build/],
    [['demo', '--platform', 'linux'], /not valid for demo/],
  ]) {
    const result = spawnSync(process.execPath, [script, ...args], {
      cwd: __dirname, encoding: 'utf8', env: { ...process.env, GODOT_CONSOLE: 'missing-godot' },
    });
    assert.equal(result.status, 1);
    assert.match(result.stderr, message, args.join(' '));
  }
});

test('legacy Web build entry points forward options through the common CLI', () => {
  for (const edition of ['web', 'mobile']) {
    const script = path.resolve(__dirname, '../tools', edition, 'build.js');
    const result = spawnSync(process.execPath, [script, '--console', 'missing-godot-for-test'], { encoding: 'utf8' });
    assert.equal(result.status, 1);
    assert.match(result.stderr, /Godot not found: missing-godot-for-test/);
  }
});

test('packaged browser servers use loopback by default and serve the expected assets', t => {
  const http = require('node:http');
  const { work } = releaseFixture(t);
  // Exercise request handling without opening a network port.
  t.mock.method(http.Server.prototype, 'listen', function (port, host) {
    assert.equal(host, '127.0.0.1');
    this.address = () => ({ port });
    return this;
  });
  for (const [target, port, source] of [['web', 8765, 'serve.js'], ['mobile', 8766, 'serve.cjs']]) {
    const site = path.join(work, target);
    fs.mkdirSync(site);
    const script = path.join(site, 'serve.cjs');
    fs.copyFileSync(path.join(__dirname, '../tools', target, source), script);
    for (const file of ['index.html', 'index.wasm', 'index.pck', 'mobile.css', 'nova-browser.js']) {
      fs.writeFileSync(path.join(site, file), 'test');
    }
    const { serve } = require(script);
    if (target === 'mobile') assert.throws(() => serve(port, '0.0.0.0'), /private IPv4/);
    const server = serve();
    const head = (url, host = '127.0.0.1:' + port) => {
      const res = {
        writeHead(code, headers) { this.code = code; this.headers = headers; return this; },
        end() {},
      };
      server.emit('request', { method: 'HEAD', url, headers: { host } }, res);
      return res;
    };
    assert.equal(head('/').code, 200);
    assert.equal(head('/index.wasm').headers['Content-Type'], 'application/wasm');
    assert.equal(head('/mobile.css').code, target === 'mobile' ? 200 : 404);
    assert.equal(head('/nova-browser.js').code, target === 'web' ? 200 : 404);
    assert.equal(head('/serve.cjs').code, 404);
    assert.equal(head('/', 'unexpected').code, 404);
  }
});

test('Godot requires a clean exit and the correct completion marker, even after a PASS', t => {
  const { work } = releaseFixture(t);
  const log = path.join(work, 'check.log');
  const marker = 'NOVA_TEST_DONE onsite\r\n';
  let result;
  t.mock.method(require('node:child_process'), 'spawnSync', (engine, args, options) => {
    assert.ok(options.timeout > 0);
    assert.ok(!fs.existsSync(log), 'old success log must be discarded before launch');
    if (result.log) fs.writeFileSync(log, result.log);
    return { status: 0, stdout: '', stderr: '', ...result };
  });
  const run = () => runGodot('fake', ['--headless'], { test: 'onsite', log });
  result = { stdout: marker, log: marker };
  run();
  result = { log: marker };
  run();
  for (const stdout of ['', 'PASS first step\n', 'NOVA_TEST_DONE flow\n', marker + marker]) {
    result = { stdout };
    assert.throws(run, /Incomplete Godot test/);
  }
  result = { stdout: marker, log: 'NOVA_TEST_DONE flow\n' };
  assert.throws(run, /Incomplete Godot test/);
  result = { stdout: marker, log: 'SCRIPT ERROR: assertion failed' };
  assert.throws(run, /Godot failed/);
  result = { stdout: marker, status: 1 };
  assert.throws(run, /Godot failed/);
  result = { stdout: 'PASS first step\n', error: { code: 'ETIMEDOUT' } };
  assert.throws(run, /timed out/);
});

test('release metadata distinguishes tags, dirty trees and builds without Git', () => {
  const commit = 'a'.repeat(40);
  const env = { GITHUB_ACTIONS: 'true', GITHUB_REF_TYPE: 'tag', GITHUB_REF_NAME: 'v1.2.3' };
  const checkout = (target, status = '') => (...args) => {
    if (args[0] === 'status') return status;
    if (args[0] === 'describe') return null;
    return args.at(-1) === 'HEAD' ? commit : target;
  };
  const first = buildInfo('4.8', env, checkout(commit));
  assert.equal(first.version, '1.2.3');
  assert.equal(first.commit, commit);
  assert.match(first.label, /v1\.2\.3.*aaaaaaaaaaaa/);
  const next = buildInfo('4.8', { ...env, GITHUB_REF_NAME: 'v1.2.4-rc1' }, checkout(commit));
  assert.equal(next.version, '1.2.4');
  assert.notEqual(first.label, next.label);
  assert.throws(() => buildInfo('4.8', env, checkout('b'.repeat(40))), /clean checkout/);
  assert.throws(() => buildInfo('4.8', env, checkout(commit, ' M file')), /clean checkout/);
  assert.match(buildInfo('4.8', {}, checkout(commit, '?? file')).label, /modified/);
  assert.equal(buildInfo('4.8', {}, () => null).commit, null);
});

function releaseFixture(t) {
  const base = fs.mkdtempSync(path.join(os.tmpdir(), 'nova-build-'));
  t.after(() => fs.rmSync(base, { recursive: true, force: true }));
  const output = path.join(base, 'build');
  const work = path.join(base, 'work');
  fs.mkdirSync(work);
  return { output, work };
}

function writeRelease(dir, name, version) {
  fs.mkdirSync(path.join(dir, name));
  fs.writeFileSync(path.join(dir, name, version), version);
  fs.writeFileSync(path.join(dir, name + '.zip'), version);
}

test('the launcher detects stale portraits and missing effects in a populated cache', t => {
  const { work } = releaseFixture(t);
  const cache = path.join(work, '.godot', 'imported');
  fs.mkdirSync(cache, { recursive: true });
  assert.equal(needsImport(work), true);
  for (const name of bundledAssets) {
    const source = path.join(work, name);
    const file = path.basename(name) + '-hash.' + (name.endsWith('.ogg') ? 'oggvorbisstr' : 'ctex');
    fs.mkdirSync(path.dirname(source), { recursive: true });
    fs.writeFileSync(source, 'source');
    fs.writeFileSync(source + '.import', `[remap]\npath="res://.godot/imported/${file}"\n`);
    fs.writeFileSync(path.join(cache, file), 'data');
  }
  assert.equal(needsImport(work), false);
  const portrait = path.join(work, 'art', 'navigators_4.png');
  const original = fs.statSync(portrait);
  fs.utimesSync(portrait, 1, original.mtimeMs / 1000 + 60);
  assert.equal(needsImport(work), true);
  fs.utimesSync(portrait, 1, 1);
  assert.equal(needsImport(work), false);
  const flip = path.join(cache, 'flip_sp.ogg-hash.oggvorbisstr');
  fs.utimesSync(flip, 1, 1);
  assert.equal(needsImport(work), true);
  fs.renameSync(flip, path.join(cache, 'flip_sp.ogg-unrelated.oggvorbisstr'));
  assert.equal(needsImport(work), true);
});

test('a fresh checkout creates the Godot marker and restores it if missing without clearing templates', t => {
  const { output } = releaseFixture(t);
  const cache = prepareOutput(output);
  assert.deepEqual(fs.readdirSync(output).sort(), ['.cache', '.gdignore']);
  const ignore = path.join(output, '.gdignore');
  assert.equal(fs.statSync(ignore).size, 0);
  fs.writeFileSync(path.join(cache, 'macos.zip'), 'template');
  fs.unlinkSync(ignore);
  prepareOutput(output);
  assert.equal(fs.statSync(ignore).size, 0);
  assert.equal(fs.readFileSync(path.join(cache, 'macos.zip'), 'utf8'), 'template');
});

test('publishing all platforms together replaces old releases and preserves the cache', t => {
  const { output, work } = releaseFixture(t);
  const names = ['NOVA-Windows-x64', 'NOVA-Linux-x64', 'NOVA-macOS-Universal', 'NOVA-Web', 'NOVA-Mobile', 'NOVA-Android'];
  const keep = ['.cache', '.gdignore', 'NOVA-notes.zip', 'notes'];
  const cache = prepareOutput(output);
  fs.writeFileSync(path.join(cache, 'macos.zip'), 'template');
  for (const file of keep.slice(2)) fs.writeFileSync(path.join(output, file), 'keep');
  for (const name of names) {
    writeRelease(output, name, 'old');
    writeRelease(work, name, 'new');
  }
  for (const name of ['NOVA-Live-Linux-x64', 'NOVA-Wide-Windows-x64', 'NOVA-Pictures-Windows-x64']) {
    writeRelease(output, name, 'legacy');
  }
  publishReleases(work, output, selectTargets('all'));
  assert.deepEqual(fs.readdirSync(output).sort(), [...keep, ...names, ...names.map(n => n + '.zip')].sort());
  assert.equal(fs.readFileSync(path.join(output, '.cache', 'macos.zip'), 'utf8'), 'template');
  for (const name of names) {
    assert.deepEqual(fs.readdirSync(path.join(output, name)), ['new']);
    assert.equal(fs.readFileSync(path.join(output, name + '.zip'), 'utf8'), 'new');
  }
});

test('a single target preserves other platforms, including a standalone ZIP', t => {
  const { output, work } = releaseFixture(t);
  fs.mkdirSync(output);
  writeRelease(output, 'NOVA-macOS-Universal', 'old');
  fs.writeFileSync(path.join(output, 'NOVA-Windows-x64.zip'), 'old');
  writeRelease(work, 'NOVA-Linux-x64', 'new');
  publishReleases(work, output, ['linux']);
  assert.deepEqual(fs.readdirSync(output).sort(), ['NOVA-Linux-x64', 'NOVA-Linux-x64.zip',
    'NOVA-Windows-x64.zip', 'NOVA-macOS-Universal', 'NOVA-macOS-Universal.zip']);
  writeRelease(work, 'NOVA-Mobile', 'phone');
  publishReleases(work, output, ['mobile']);
  assert.equal(fs.readFileSync(path.join(output, 'NOVA-Linux-x64.zip'), 'utf8'), 'new');
  assert.equal(fs.readFileSync(path.join(output, 'NOVA-Mobile.zip'), 'utf8'), 'phone');
});

test('a missing browser ZIP rolls back the whole batch', t => {
  const { output, work } = releaseFixture(t);
  prepareOutput(output);
  const names = ['NOVA-Windows-x64', 'NOVA-Web', 'NOVA-Mobile'];
  for (const name of names) {
    writeRelease(output, name, 'old');
    writeRelease(work, name, 'new');
  }
  fs.unlinkSync(path.join(work, 'NOVA-Mobile.zip'));
  assert.throws(() => publishReleases(work, output, ['windows', 'web', 'mobile']), { code: 'ENOENT' });
  for (const name of names) {
    assert.deepEqual(fs.readdirSync(path.join(output, name)), ['old']);
    assert.equal(fs.readFileSync(path.join(output, name + '.zip'), 'utf8'), 'old');
  }
});

test('browser archive checks require the matching shell, notices, WASM and PCK', t => {
  const { work } = releaseFixture(t);
  for (const name of ['index.js', 'index.icon.png', 'index.audio.worklet.js', 'index.audio.position.worklet.js',
    'serve.cjs', 'README.md', 'GODOT_NOTICES.txt', 'LICENSE', 'ASSET_LICENSES.md', 'THIRD_PARTY_NOTICES.md',
    'nova-browser.js', 'roster-page.html', 'NOVA-Web.cmd', 'mobile.js', 'mobile.css', 'storage.js',
    'jsQR.js', 'jsQR-LICENSE.txt', 'NOVA-Mobile.cmd']) {
    fs.writeFileSync(path.join(work, name), 'data');
  }
  const html = path.join(work, 'index.html');
  fs.writeFileSync(html, 'index.js nova-browser.js');
  fs.writeFileSync(path.join(work, 'index.wasm'), '\0asm');
  fs.writeFileSync(path.join(work, 'index.pck'), 'GDPC');
  assert.throws(() => verify(work, 'web'), /NotoSansSC-OFL/);
  fs.writeFileSync(path.join(work, 'NotoSansSC-OFL.txt'), 'license');
  verify(work, 'web');
  assert.throws(() => verify(work, 'mobile'), /mobile.js/);
  fs.writeFileSync(html, 'index.js mobile.js mobile.css storage.js jsQR.js');
  verify(work, 'mobile');
  fs.writeFileSync(path.join(work, 'index.wasm'), 'oops');
  assert.throws(() => verify(work, 'mobile'), /Invalid mobile file/);
});

test('a failed replacement restores the previous release', t => {
  const { output, work } = releaseFixture(t);
  fs.mkdirSync(output);
  const name = 'NOVA-Windows-x64';
  writeRelease(output, name, 'old');
  fs.mkdirSync(path.join(work, name)); // Simulate a missing ZIP during publication.
  assert.throws(() => publishReleases(work, output, ['windows']), { code: 'ENOENT' });
  assert.deepEqual(fs.readdirSync(path.join(output, name)), ['old']);
  assert.equal(fs.readFileSync(path.join(output, name + '.zip'), 'utf8'), 'old');
});

test('a linked release directory cannot redirect cleanup into the cache', t => {
  const { output, work } = releaseFixture(t);
  const cache = prepareOutput(output);
  fs.writeFileSync(path.join(cache, 'macos.zip'), 'template');
  try {
    fs.symlinkSync(cache, path.join(output, 'NOVA-Linux-x64'), process.platform === 'win32' ? 'junction' : 'dir');
  } catch (error) {
    if (error.code === 'EPERM') return t.skip('This environment does not allow directory links.');
    throw error;
  }
  writeRelease(work, 'NOVA-Linux-x64', 'new');
  assert.throws(() => publishReleases(work, output, ['linux']), /Refusing linked/);
  assert.equal(fs.readFileSync(path.join(cache, 'macos.zip'), 'utf8'), 'template');
});

test('installed templates follow the host data directory', () => {
  const expected = (...parts) => path.join(...parts, 'export_templates', '4.8.stable');
  assert.equal(templateDirectory('win32', { APPDATA: 'profile' }), expected('profile', 'Godot'));
  assert.equal(templateDirectory('linux', { XDG_DATA_HOME: 'xdg' }), expected('xdg', 'godot'));
  assert.equal(templateDirectory('linux', {}, 'home'), expected('home/.local/share/godot'));
  assert.equal(templateDirectory('darwin', {}, 'home'), expected('home/Library/Application Support/Godot'));
});

test('parallel HTTP ranges preserve order and include the short last block', async t => {
  const start = 12345;
  const source = Buffer.alloc(9 * 1024 * 1024 + 7);
  for (let i = 0; i < source.length; i += 1024) source[i] = i / 1024 % 251;
  source[source.length - 1] = 255;
  const fetch = t.mock.method(globalThis, 'fetch', async (url, { headers }) => {
    const [first, last] = headers.Range.slice(6).split('-').map(Number);
    assert.ok(first >= start && last < start + source.length);
    if (first === start) await new Promise(resolve => setImmediate(resolve));
    return new Response(source.subarray(first - start, last - start + 1), {
      status: 206, headers: { 'Content-Range': 'bytes ' + first + '-' + last + '/1351038273' },
    });
  });
  const actual = await downloadArchive({ start, length: source.length });
  assert.ok(fetch.mock.callCount() > 1);
  assert.ok(source.equals(actual));
});
