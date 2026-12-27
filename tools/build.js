'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { execFileSync } = require('node:child_process');
const { root, build, temp, logs, ensureDirectory, runGodot } = require('./godot');
const { bundledAssets } = require('./assets');
const { resolveTemplate } = require('./templates');
const { notices, buildInfo, verifyPackage } = require('./release');
const web = require('./web/build');
const android = require('./android/build');

const bundleId = 'org.nova-lottery';
const hosts = { win32: 'windows', linux: 'linux', darwin: 'macos' };
const platforms = {
  windows: { label: 'Windows-x64', platform: 'Windows Desktop', file: 'NOVA.exe' },
  linux: { label: 'Linux-x64', platform: 'Linux', file: 'NOVA.x86_64' },
  macos: { label: 'macOS-Universal', platform: 'macOS', file: 'NOVA.app' },
  web: { label: 'Web', browser: true },
  mobile: { label: 'Mobile', browser: true },
  android: { label: 'Android' },
};

function selectTargets(requested, host = process.platform) {
  const name = requested === undefined ? hosts[host] : requested.toLowerCase();
  if (name === 'all') return Object.keys(platforms);
  if (name === 'desktop') return Object.values(hosts);
  if (!Object.hasOwn(platforms, name)) throw new Error('Choose a build target: windows, linux, macos, web, mobile, android, desktop or all.');
  return [name];
}

function prepareOutput(output) {
  ensureDirectory(output);
  // Godot checks for this marker inside the directory, including on a fresh checkout.
  const ignore = path.join(output, '.gdignore');
  if (!fs.existsSync(ignore)) fs.writeFileSync(ignore, '', { flag: 'wx' });
  const cache = path.join(output, '.cache');
  ensureDirectory(cache);
  return cache;
}

function matchingFiles(project, dir, pattern) {
  return fs.readdirSync(path.join(project, dir)).filter(name => pattern.test(name)).map(name => dir + '/' + name);
}

function projectFiles(project) {
  return ['project.godot', 'stage.tscn', 'default_bus_layout.tres', ...bundledAssets,
    ...matchingFiles(project, 'scripts', /\.gd$/),
    ...matchingFiles(project, 'shaders', /\.gdshader(inc)?$/)];
}

function browserSourceHash(target, project = root) {
  // Both editions use the Web overrides. Only the selected shell is shipped.
  const shell = target === 'mobile' ? [
    'build.js', 'app.gd', 'event_store.gd', 'NOVA-Mobile.cmd', 'serve.cjs', 'index.html',
    'mobile.js', 'mobile.css', 'storage.js', 'vendor/jsQR.js', 'vendor/jsQR-LICENSE.txt',
  ] : ['NOVA-Web.cmd', 'serve.js', 'nova-browser.js'];
  const inputs = [
    ...projectFiles(project), ...notices,
    'tools/assets.js', 'tools/build.js', 'tools/godot.js', 'tools/release.js', 'tools/templates.js',
    'tools/pack.gd', 'tools/write_notices.gd', 'tools/web/build.js', 'tools/web/body.tres',
    ...matchingFiles(project, 'tools/web', /\.gd$/),
    ...['README.md', ...shell].map(name => 'tools/' + target + '/' + name),
  ];
  // Include paths and content so renames, deletions and edits with preserved mtimes count.
  const hash = createHash('sha256');
  for (const name of inputs.sort()) {
    const data = fs.readFileSync(path.join(project, name));
    hash.update(JSON.stringify([name, data.length])).update(data);
  }
  return hash.digest('hex');
}

function needsBrowserBuild(target, project = root) {
  const site = path.join(project, 'build', releaseName(target));
  let info;
  try {
    info = JSON.parse(fs.readFileSync(path.join(site, 'BUILD.json'), 'utf8'));
    if (info?.target !== target || !info.sourceHash) return true;
    web.verify(site, target);
  } catch {
    // Missing, legacy or incomplete releases cannot be reused.
    return true;
  }
  return info.sourceHash !== browserSourceHash(target, project);
}

function stageProject(project, info) {
  // Copy only distributable assets. Never import the user's roster, recordings or saves.
  const copy = name => fs.copyFileSync(path.join(root, name), path.join(project, name));
  for (const dir of ['scripts', 'shaders', 'art', 'audio/sfx']) ensureDirectory(path.join(project, dir));
  for (const name of projectFiles(root)) copy(name);
  const config = path.join(project, 'project.godot');
  const properties = ['[application]', 'config/version=' + JSON.stringify(info.version),
    'config/build_label=' + JSON.stringify(info.label)].join('\n');
  fs.writeFileSync(config, fs.readFileSync(config, 'utf8').replace('[application]', () => properties));
}

function preset(target, template, index, version) {
  const options = target === 'macos' ? `
binary_format/architecture="universal"
application/bundle_identifier="${bundleId}"
application/short_version="${version}"
application/version="${version}"
application/icon="res://art/nova.svg"
codesign/codesign=1
notarization/notarization=0
` : `
binary_format/architecture="x86_64"
binary_format/embed_pck=true
debug/export_console_wrapper=0
`;
  const windows = target === 'windows' ? `
application/modify_resources=true
application/file_version="${version}.0"
application/product_version="${version}.0"
application/icon="res://art/nova.svg"
application/export_angle=2
application/export_d3d12=2
` : '';
  return `[preset.${index}]
name="NOVA-${target}"
platform="${platforms[target].platform}"
runnable=true
export_filter="all_resources"
script_export_mode=2
include_filter=""
exclude_filter=""

[preset.${index}.options]
custom_template/release=${JSON.stringify(template.split(path.sep).join('/'))}
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
${options}${windows}`;
}

function prepareEditor(source, work) {
  // Windows uses a console launcher next to the real executable. Keep both in self-contained mode.
  if (process.platform !== 'win32') return source;
  const editor = path.join(work, path.basename(source));
  fs.copyFileSync(source, editor);
  if (/_console\.exe$/i.test(source)) {
    fs.copyFileSync(source.replace(/_console\.exe$/i, '.exe'), editor.replace(/_console\.exe$/i, '.exe'));
  }
  fs.writeFileSync(path.join(work, '_sc_'), '');
  return editor;
}

function checkRelease(target, release, template) {
  if (target === 'macos') {
    const contents = path.join(release, 'Contents');
    const info = fs.readFileSync(path.join(contents, 'Info.plist'), 'utf8');
    const name = info.match(/<key>CFBundleExecutable<\/key>\s*<string>([^<\/\\]+)<\/string>/)?.[1];
    const pck = path.join(contents, 'Resources', name + '.pck');
    if (!name || !info.includes(`<string>${bundleId}</string>`) || fs.statSync(pck).size < 10000000 ||
        !fs.existsSync(path.join(contents, '_CodeSignature', 'CodeResources'))) {
      throw new Error('Incomplete macOS bundle: ' + release);
    }
    const binary = path.join(contents, 'MacOS', name);
    const header = readBytes(binary, 0, 48);
    const cpus = [header.readUInt32BE(8), header.readUInt32BE(28)];
    if (header.readUInt32BE(0) !== 0xcafebabe || !cpus.includes(0x01000007) || !cpus.includes(0x0100000c)) {
      throw new Error('Expected a universal x86_64 + arm64 macOS binary.');
    }
    return { binary, pack: pck };
  }
  const size = fs.statSync(release).size;
  const header = readBytes(release, 0, 20);
  const valid = target === 'windows' ? header.toString('ascii', 0, 2) === 'MZ' :
    header.readUInt32BE(0) === 0x7f454c46 && header.readUInt16LE(18) === 62;
  if (!valid || size < fs.statSync(template).size + 10000000 || readBytes(release, size - 4, 4).toString() !== 'GDPC') {
    throw new Error('Expected a standalone binary with an embedded pack: ' + release);
  }
  return { binary: release, pack: release };
}

function readBytes(file, offset, length) {
  const fd = fs.openSync(file, 'r');
  try {
    const bytes = Buffer.alloc(length);
    if (fs.readSync(fd, bytes, 0, length, offset) !== length) throw new Error('Incomplete file: ' + file);
    return bytes;
  } finally {
    fs.closeSync(fd);
  }
}

function packageFiles(folder, prefix = '') {
  return fs.readdirSync(folder, { withFileTypes: true }).flatMap(entry => {
    const name = prefix + entry.name;
    if (entry.isDirectory()) return packageFiles(path.join(folder, entry.name), name + '/');
    if (!entry.isFile()) throw new Error('Unexpected link in export: ' + name);
    return [name];
  });
}

function canRun(target, host = process.platform, arch = process.arch) {
  if (hosts[host] !== target) return false;
  return arch === 'x64' || (target === 'macos' && arch === 'arm64');
}

function releaseName(target) {
  return 'NOVA-' + platforms[target].label;
}

function exportTarget(target, work, template, engine, run, info) {
  const { label, file } = platforms[target];
  const pkg = path.join(work, releaseName(target));
  ensureDirectory(pkg);
  const release = path.join(pkg, file);
  console.log('Exporting ' + label);
  run(target, '--export-release', 'NOVA-' + target, release);
  if (fs.readdirSync(pkg).length !== 1) throw new Error('Unexpected files in ' + pkg);
  const { binary } = checkRelease(target, release, template);
  const executable = path.relative(pkg, binary).split(path.sep).join('/');
  if (process.platform !== 'win32') fs.chmodSync(binary, 0o755);
  const guide = 'NOVA-' + label.split('-')[0] + '.txt';
  const files = ['GODOT_NOTICES.txt', 'participants.example.csv', guide, ...notices];
  for (const name of files) {
    const source = name === guide ? path.join(root, 'docs', 'NOVA.txt') : path.join(notices.includes(name) ? root : work, name);
    if (fs.statSync(source).size < 100) throw new Error('Incomplete file: ' + name);
    fs.copyFileSync(source, path.join(pkg, name));
  }
  if (fs.readdirSync(pkg).length !== files.length + 1) throw new Error('Unexpected files in ' + pkg);
  const unpacked = archive(target, work, run, info, executable);
  const shipped = checkRelease(target, path.join(unpacked, file), template);
  if (process.platform !== 'win32') fs.chmodSync(shipped.binary, 0o755);
  const native = canRun(target);
  verifyPackage(target, unpacked, engine, shipped.binary, shipped.pack, native, info);
  console.log(label + (native ? ' native draw and recovery passed.' : ' pack draw and recovery passed. Native launch skipped.'));
}

function archive(target, work, run, info, executable = '-') {
  const pkg = path.join(work, releaseName(target));
  const metadata = JSON.stringify({ target, ...info }, null, 2) + '\n';
  fs.writeFileSync(path.join(pkg, 'BUILD.json'), metadata);
  // pack.gd extracts each entry and checks its digest against the staged file.
  run('zip-' + target, '--quit-after', '2', '--script', path.join(__dirname, 'pack.gd'), '--',
    pkg, executable, ...packageFiles(pkg));
  const unpacked = path.join(work, 'unpacked', releaseName(target));
  if (fs.readFileSync(path.join(unpacked, 'BUILD.json'), 'utf8') !== metadata) {
    throw new Error('Build information mismatch for ' + target);
  }
  return unpacked;
}

function removeTemporaryDirectory(dir, parent) {
  const resolved = fs.realpathSync(dir);
  if (path.dirname(resolved) !== fs.realpathSync(parent) || path.basename(resolved) !== path.basename(dir)
      || !fs.lstatSync(dir).isDirectory()) {
    throw new Error('Refusing unexpected temporary directory: ' + dir);
  }
  fs.rmSync(resolved, { recursive: true, force: true, maxRetries: 5 });
}

function publishReleases(work, output, targets) {
  // Only replace known release directories and ZIPs. Leave the cache and unrelated files alone.
  ensureDirectory(output);
  const names = targets.map(releaseName);
  const legacy = targets.filter(target => platforms[target].platform).map(target => 'NOVA-Live-' + platforms[target].label);
  if (targets.includes('windows')) legacy.push('NOVA-Pictures-Windows-x64', 'NOVA-Wide-Windows-x64');
  const pair = name => [name, name + '.zip'];
  const next = names.flatMap(pair);
  const previous = [...names, ...legacy].flatMap(pair).filter(name => {
    const file = path.join(output, name);
    const stat = fs.lstatSync(file, { throwIfNoEntry: false });
    if (!stat) return false;
    if (name.endsWith('.zip') ? !stat.isFile() : !stat.isDirectory()) {
      throw new Error('Refusing linked or unexpected output: ' + file);
    }
    return true;
  });

  // Keep the last successful set until all targets are ready. Undo partial moves on a locked output.
  const backup = fs.mkdtempSync(path.join(path.dirname(work), 'previous-'));
  const moved = [];
  function move(from, to, name) {
    const src = path.join(from, name);
    const dest = path.join(to, name);
    fs.renameSync(src, dest);
    moved.push([dest, src]);
  }
  try {
    for (const name of previous) move(output, backup, name);
    for (const name of next) move(work, output, name);
  } catch (error) {
    for (const [from, to] of moved.reverse()) fs.renameSync(from, to);
    fs.rmdirSync(backup);
    if (['EBUSY', 'EPERM'].includes(error.code)) {
      error.message += '. Close programs and terminals using the selected release folders, then rebuild.';
    }
    throw error;
  }
  removeTemporaryDirectory(backup, path.dirname(work));
}

async function buildReleases(source, targets, fetchTemplate) {
  const passwords = targets.includes('android') && android.takePasswords();
  const cache = prepareOutput(build);
  ensureDirectory(temp);
  const work = fs.mkdtempSync(path.join(temp, 'build-'));
  try {
    const engine = prepareEditor(source, work);
    const version = execFileSync(engine, ['--version'], { encoding: 'utf8', windowsHide: true }).trim();
    if (!/^4\.8\.stable\.official\./.test(version)) throw new Error('Expected official Godot 4.8 stable, found ' + version);
    console.log('Godot ' + version);
    const info = buildInfo(version);
    const desktop = targets.filter(target => platforms[target].platform);
    const browsers = targets.filter(target => platforms[target].browser);
    const droid = passwords && android.settings(info, cache, passwords);
    const templates = {};
    for (const target of desktop) templates[target] = await resolveTemplate(target, work, fetchTemplate, cache);
    if (browsers.length) templates.web = await resolveTemplate('web', work, fetchTemplate, cache);
    if (droid) {
      templates.android = await resolveTemplate('android', work, fetchTemplate, cache);
      droid.zxing = await android.scannerDependency(cache, fetchTemplate);
    }
    const font = (browsers.length || droid) && await web.fontAssets(cache, fetchTemplate);

    // Share a single editor, revision and template cache. Each rendering profile
    // needs its own import database, resources and log files.
    // Godot saves SDK paths on first import, even when a desktop target runs first.
    const env = droid ? { ...process.env, ...droid.paths } : process.env;
    function prepare(profile, configure, afterImport) {
      const project = path.join(work, profile + '-project');
      stageProject(project, info);
      configure(project);
      function run(name, ...args) {
        runGodot(engine, ['--headless', ...args], { project, env, log: path.join(logs, profile + '-' + name + '.log') });
      }
      run('import', '--import');
      if (afterImport) afterImport(project);
      run('check', '--check-only', '--script', 'res://scripts/app.gd');
      const formatFile = path.join(work, 'save-format.txt');
      run('notices', '--quit-after', '2', '--script', path.join(__dirname, 'write_notices.gd'), '--',
        path.join(work, 'GODOT_NOTICES.txt'), path.join(work, 'participants.example.csv'), formatFile);
      const saveFormat = Number(fs.readFileSync(formatFile, 'utf8'));
      if (!Number.isSafeInteger(saveFormat) || saveFormat < 1) throw new Error('Invalid save format.');
      return { run, metadata: { ...info, saveFormat } };
    }

    if (desktop.length) {
      const { run, metadata } = prepare('desktop', project => {
        const presets = desktop.map((target, i) => preset(target, templates[target], i, info.version));
        fs.writeFileSync(path.join(project, 'export_presets.cfg'), presets.join('\n'));
      });
      for (const target of desktop) exportTarget(target, work, templates[target], engine, run, metadata);
    }
    for (const target of browsers) {
      console.log('Exporting ' + releaseName(target));
      // Snapshot before staging so a change during export is picked up on the next start.
      const sourceHash = browserSourceHash(target);
      const { run, metadata } = prepare(target, project => web.configure(project, target, templates.web, font), web.afterImport);
      const pkg = path.join(work, releaseName(target));
      ensureDirectory(pkg);
      run('export', '--export-release', 'NOVA-Web', path.join(pkg, 'index.html'));
      web.finish(pkg, target, font, work);
      const unpacked = archive(target, work, run, { ...metadata, sourceHash });
      web.verify(unpacked, target);
      console.log(releaseName(target) + ' archive and web resources verified.');
    }
    if (droid) {
      const pkg = path.join(work, releaseName('android'));
      ensureDirectory(pkg);
      console.log('Exporting NOVA-Android');
      const { run, metadata } = prepare('android', project =>
        android.configure(project, templates.android, font, droid), web.afterImport);
      const signing = android.exportApk(pkg, run, work, font, droid);
      const unpacked = archive('android', work, run, { ...metadata, ...signing });
      android.verify(unpacked, droid);
    }
    publishReleases(work, build, targets);
    for (const target of targets) console.log('Archive: ' + path.join(build, releaseName(target) + '.zip'));
  } finally {
    removeTemporaryDirectory(work, temp);
  }
}

async function testAndroid(source, display) {
  const font = await web.fontAssets(prepareOutput(build), false);
  ensureDirectory(temp);
  const work = fs.mkdtempSync(path.join(temp, 'test-android-'));
  try {
    const engine = prepareEditor(source, work);
    const project = path.join(work, 'project');
    stageProject(project, { label: 'Android test', version: '0.0.0' });
    android.configure(project, null, font);
    runGodot(engine, ['--headless', '--import'], { project, log: path.join(logs, 'android-test-import.log') });
    web.afterImport(project);
    const options = display ? ['--audio-driver', 'Dummy', '--fixed-fps', '30'] : ['--headless'];
    const script = path.join(root, 'tests', 'android.gd');
    runGodot(engine, [...options, '--quit-after', '2400', '--script', script, '--', work],
      { project, log: path.join(logs, 'android-test.log'), test: 'android' });
    console.log('Android desk and storage' + (display ? ', stage and replay' : '') + ' passed.');
  } finally {
    removeTemporaryDirectory(work, temp);
  }
}

module.exports = { buildReleases, testAndroid, selectTargets, canRun, prepareOutput, publishReleases,
  browserSourceHash, needsBrowserBuild,
  stageProject, prepareEditor };
