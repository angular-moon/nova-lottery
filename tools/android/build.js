'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { createHash } = require('node:crypto');
const { bundledAssets } = require('../assets');
const { root, temp } = require('../godot');
const { notices } = require('../release');

const exe = process.platform === 'win32' ? '.exe' : '';
const apkName = 'NOVA.apk';
const scannerJar = 'zxing-core-3.5.3.jar';
const scannerSha256 = '8d8064c1636fdaef7189dd9055c7d59950a8940a12f2293956446ec3c109fd82';
const releaseCertificate = '19929561cda0d11e541c5f73f9ee4b634ebea041c6ed9b3359bff74ff4d22c78';
const signingPasswords = new WeakMap();

async function scannerDependency(cache, fetchTemplate) {
  const target = path.join(cache, scannerJar);
  const cached = fs.existsSync(target);
  let bytes;
  if (cached) {
    bytes = fs.readFileSync(target);
  } else {
    if (!fetchTemplate) throw Error('Missing ' + scannerJar + '. Run node nova.js build android --fetch-template.');
    const response = await fetch('https://repo.maven.apache.org/maven2/com/google/zxing/core/3.5.3/core-3.5.3.jar',
      { signal: AbortSignal.timeout(60000) });
    if (!response.ok) throw Error('Could not download ZXing Core: HTTP ' + response.status);
    bytes = Buffer.from(await response.arrayBuffer());
  }
  if (createHash('sha256').update(bytes).digest('hex') !== scannerSha256) {
    throw Error('Incorrect SHA-256 for ' + target + '. Remove the invalid file and rebuild with --fetch-template.');
  }
  if (!cached) fs.writeFileSync(target, bytes, { flag: 'wx' });
  return target;
}

// Only the signing JVM needs these. Keep them out of Git, the editor,
// archive verification and the serializable build profile.
function takePasswords() {
  const passwords = {};
  for (const name of ['NOVA_ANDROID_STORE_PASS', 'NOVA_ANDROID_KEY_PASS']) {
    if (process.env[name]) passwords[name] = process.env[name];
    delete process.env[name];
  }
  return passwords;
}

function releaseCode(tag) {
  const parts = /^v(0|[1-9]\d{0,3})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})$/.exec(tag);
  if (!parts) throw Error('Use a stable Android version tag such as v1.0.0.');
  const code = +parts[1] * 1000000 + +parts[2] * 1000 + +parts[3];
  if (code < 1 || code > 2100000000) throw Error('Android version is out of range.');
  return code;
}

function certificateHash(report) {
  const match = report.match(/^Signer #1 certificate SHA-256 digest: ([a-f0-9]{64})\s*$/mi);
  if (!match || !/^Number of signers: 1\s*$/m.test(report)) throw Error('Expected one Android APK signer.');
  return match[1].toLowerCase();
}

function signingProfile(info, cache, env) {
  const { NOVA_ANDROID_KEYSTORE: key, NOVA_ANDROID_ALIAS: alias,
    NOVA_ANDROID_STORE_PASS: password, NOVA_ANDROID_KEY_PASS: keyPass } = env;
  if ((key || alias || password || keyPass) && !(key && alias && password)) {
    throw Error('Set NOVA_ANDROID_KEYSTORE, NOVA_ANDROID_ALIAS and NOVA_ANDROID_STORE_PASS together.');
  }
  const [major, minor, patch] = info.version.split('.').map(Number);
  const code = Number(env.NOVA_ANDROID_VERSION_CODE ?? (minor < 1000 && patch < 1000
    ? Math.max(1, major * 1000000 + minor * 1000 + patch) : NaN));
  if (!Number.isSafeInteger(code) || code < 1 || code > 2100000000) {
    throw Error('Set NOVA_ANDROID_VERSION_CODE to an integer from 1 to 2100000000.');
  }
  const release = env.NOVA_ANDROID_RELEASE === '1';
  if (release && (!key || info.dirty !== false || !info.commit || info.tag !== 'v' + info.version ||
      code !== releaseCode(info.tag))) {
    throw Error('Android release requires a clean version tag, the matching version code and a signing key.');
  }
  // A throwaway local key must never claim the production package name.
  return {
    id: key ? 'org.novalottery.app' : 'org.novalottery.app.local',
    version: info.version, code, local: !key, release,
    key: key ? path.resolve(key) : path.join(cache, 'android-local.keystore'),
    alias: alias || 'androiddebugkey',
  };
}

function settings(info, cache, passwords = takePasswords()) {
  const profile = signingProfile(info, cache, { ...process.env, ...passwords });
  if (!profile.local && !fs.statSync(profile.key, { throwIfNoEntry: false })?.isFile()) {
    throw Error('NOVA_ANDROID_KEYSTORE does not point to a keystore.');
  }
  const standard = process.platform === 'win32'
    ? path.join(os.homedir(), 'AppData/Local/Android/Sdk')
    : path.join(os.homedir(), process.platform === 'darwin' ? 'Library/Android/sdk' : 'Android/Sdk');
  const portable = path.join(temp, 'android-tools');
  const sdk = process.env.ANDROID_HOME || process.env.ANDROID_SDK_ROOT ||
    (fs.existsSync(standard) ? standard : path.join(portable, 'sdk'));
  const tools = path.resolve(sdk, 'build-tools/36.1.0');
  for (const name of ['build-tools/36.1.0/lib/apksigner.jar', 'build-tools/36.1.0/zipalign' + exe,
    'build-tools/36.1.0/aapt' + exe, 'build-tools/36.1.0/lib/d8.jar', 'platform-tools/adb' + exe,
    'platforms/android-36/android.jar', 'cmdline-tools/latest/bin/sdkmanager' + (exe ? '.bat' : '')]) {
    if (!fs.existsSync(path.join(sdk, name))) {
      throw Error('Missing Android SDK file ' + name + '. Set ANDROID_HOME. See tools/android/README.md.');
    }
  }
  const jdk = process.env.JAVA_HOME || path.join(portable, 'java');
  const java = name => path.join(jdk, 'bin', name + exe);
  if (!['java', 'javac', 'keytool'].every(tool => fs.existsSync(java(tool)))) {
    throw Error('Set JAVA_HOME to JDK 17. See tools/android/README.md.');
  }
  const configured = { ...profile, tools, java: java('java'), javac: java('javac'), keytool: java('keytool'),
    paths: { ANDROID_HOME: sdk, ANDROID_SDK_ROOT: sdk, JAVA_HOME: jdk } };
  signingPasswords.set(configured, passwords);
  return configured;
}

// Keep NOVA's mark inside the Android adaptive icon mask. The themed launcher
// uses just the foreground's alpha channel, without the rounded desktop tile.
function launcherIcons(project) {
  const dir = path.join(project, 'art');
  const source = fs.readFileSync(path.join(dir, 'nova.svg'), 'utf8');
  const split = source.match(/<defs>([\s\S]*?)<\/defs>\s*<rect [^>]+\/>\s*([\s\S]*?)<\/svg>/);
  if (!split) throw Error('Update the Android icon layers for art/nova.svg.');
  const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="432" height="432" viewBox="-88 -88 432 432">' +
    '<defs>' + split[1] + '</defs>';
  fs.writeFileSync(path.join(dir, 'foreground.svg'), svg + split[2] + '</svg>');
  fs.writeFileSync(path.join(dir, 'background.svg'), svg +
    '<rect x="-88" y="-88" width="432" height="432" fill="url(#night)"/></svg>');
}

function prepareGraphics(project) {
  // Native Android keeps the full artwork even in the low-power preset.
  // The card shaders use mipmaps when the stage shrinks to a preview.
  for (const asset of bundledAssets.filter(name => name.endsWith('.png'))) {
    fs.writeFileSync(path.join(project, asset + '.import'), [
      '[remap]', 'importer="texture"', 'type="CompressedTexture2D"', '', '[params]',
      'compress/mode=0', 'process/size_limit=0', 'mipmaps/generate=true', 'detect_3d/compress_to=0', '',
    ].join('\n'));
  }
  // Specialize only the disposable Android project, leaving desktop and Web intact.
  const change = (name, from, to) => {
    const file = path.join(project, name);
    const source = fs.readFileSync(file, 'utf8');
    if (!source.includes(from)) throw Error('Check Android rendering in ' + name + ': ' + from);
    fs.writeFileSync(file, source.replace(from, to));
  };
  change('scripts/stage.gd', 'preload("res://scripts/collection.gd")', 'preload("res://scripts/touch_collection.gd")');
  change('scripts/galaxy.gd', 'var pixels:=Vector2i(Badges.CELL)*grid',
    'var cell:=preload("res://scripts/touch_quality.gd").badge_cell(Badges.CELL,grid)\n\tvar pixels:=cell*grid');
  change('scripts/galaxy.gd', 'atlas.add_child(badges)', 'badges.scale=Vector2(cell)/Badges.CELL\n\tatlas.add_child(badges)');
  change('scripts/relic.gd', 'mini(53,870/', 'mini(66,870/');
  fs.copyFileSync(path.join(__dirname, 'touch_caption.gdshaderinc'), path.join(project, 'shaders/touch_caption.gdshaderinc'));
  change('shaders/gilding.gdshader', 'void fragment(){', '#include "res://shaders/touch_caption.gdshaderinc"\nvoid fragment(){');
  change('shaders/gilding.gdshader', 'texture(caption,clamp(uv,.001,.999))', 'read_engraving(uv)');
}

function configure(project, template, font, profile) {
  fs.copyFileSync(font.ttf, path.join(project, 'NotoSansSC.ttf'));
  for (const name of fs.readdirSync(__dirname).filter(file => file.endsWith('.gd'))) {
    fs.copyFileSync(path.join(__dirname, name), path.join(project, 'scripts', name));
  }
  prepareGraphics(project);
  const config = path.join(project, 'project.godot');
  const text = fs.readFileSync(config, 'utf8')
    .replace('"Forward Plus"', '"Mobile"')
    .replace('[rendering]', [
      '[input_devices]', 'sensors/enable_gravity=true', 'sensors/enable_gyroscope=true',
      'sensors/enable_accelerometer=true', '', '[rendering]', 'textures/vram_compression/import_etc2_astc=true',
    ].join('\n'))
    .replace('rendering_method="forward_plus"', 'rendering_method="mobile"\nrenderer/rendering_method.mobile="mobile"')
    .replace('[application]', '[application]\nconfig/quit_on_go_back=false')
    .replace('[display]', '[display]\nwindow/handheld/orientation=6\nwindow/handheld/keep_screen_on=true')
    .replace('window/vsync/vsync_mode=0', 'window/vsync/vsync_mode=1')
    .replace('viewport_width=1920', 'viewport_width=412')
    .replace('viewport_height=1080', 'viewport_height=824')
    .replace('window_width_override=1440', 'window_width_override=412')
    .replace('window_height_override=810', 'window_height_override=824');
  fs.writeFileSync(config, text);
  // Godot only assembles the unsigned APK. The user's editor settings and
  // signing secrets never have to be written to the staged project.
  if (!template) return;
  launcherIcons(project);
  fs.writeFileSync(path.join(project, 'export_presets.cfg'), [
    '[preset.0]', 'name="NOVA-Android"', 'platform="Android"', 'runnable=true',
    'export_filter="all_resources"', 'include_filter="legal/*.txt"', 'exclude_filter=""', 'script_export_mode=2',
    '[preset.0.options]', 'custom_template/release=' + JSON.stringify(template.split(path.sep).join('/')),
    'gradle_build/use_gradle_build=false', 'package/signed=false',
    'package/unique_name=' + JSON.stringify(profile.id), 'package/name="NOVA"',
    'launcher_icons/adaptive_foreground_432x432="res://art/foreground.svg"',
    'launcher_icons/adaptive_monochrome_432x432="res://art/foreground.svg"',
    'launcher_icons/adaptive_background_432x432="res://art/background.svg"',
    'version/code=' + profile.code, 'version/name=' + JSON.stringify(profile.version),
    'architectures/armeabi-v7a=false', 'architectures/arm64-v8a=true',
    'architectures/x86=false', 'architectures/x86_64=true',
    'screen/immersive_mode=true', 'screen/support_small=true',
    'permissions/camera=true', 'permissions/internet=true', 'permissions/manage_external_storage=false',
    'user_data_backup/allow=false', '',
  ].join('\n'));
}

function execute(program, args, env = process.env, cwd) {
  return execFileSync(program, args, { encoding: 'utf8', windowsHide: true, timeout: 120000, env, cwd });
}

// Android 7+ loads secondary DEX files directly. Keep the stock Godot template
// intact and add the tested camera bridge before alignment and signing.
function addScanner(profile, work, apk) {
  const classes = path.join(work, 'scanner-classes');
  const tests = path.join(work, 'scanner-tests');
  const dex = path.join(work, 'scanner-dex');
  for (const dir of [classes, tests, dex]) fs.mkdirSync(dir);
  const android = path.resolve(profile.paths.ANDROID_HOME, 'platforms/android-36/android.jar');
  const cp = [profile.zxing, android, classes].join(path.delimiter);
  const options = ['--release', '8', '-encoding', 'UTF-8', '-classpath', cp];
  execute(profile.javac, [...options, '-d', classes, path.join(__dirname, 'scanner/RosterScanner.java')]);
  execute(profile.javac, [...options, '-d', tests, path.join(root, 'tests/RosterScannerTest.java')]);
  execute(profile.java, ['-Djava.awt.headless=true', '-cp', cp + path.delimiter + tests,
    'org.novalottery.scan.RosterScannerTest', path.join(root, 'tests/roster-qr.png')]);
  const sources = fs.readdirSync(classes, { recursive: true }).filter(f => f.endsWith('.class'));
  execute(profile.java, ['-cp', path.join(profile.tools, 'lib/d8.jar'), 'com.android.tools.r8.D8',
    '--release', '--min-api', '24', '--lib', android, '--output', dex, profile.zxing,
    ...sources.map(name => path.join(classes, name))]);
  fs.renameSync(path.join(dex, 'classes.dex'), path.join(dex, 'classes2.dex'));
  execute(path.join(profile.tools, 'aapt' + exe), ['add', apk, 'classes2.dex'], process.env, dex);
  console.log('NOVA-Android camera bridge compiled and QR decoding tested.');
}

function signer(profile, args) {
  const env = { ...process.env };
  if (args[0] === 'sign') {
    Object.assign(env, signingPasswords.get(profile));
    if (profile.local) env.NOVA_ANDROID_STORE_PASS = 'android';
    env.NOVA_ANDROID_KEY_PASS ||= env.NOVA_ANDROID_STORE_PASS;
  }
  return execute(profile.java, ['-jar', path.join(profile.tools, 'lib/apksigner.jar'), ...args], env);
}

function verifySignature(profile, apk) {
  const digest = certificateHash(signer(profile, ['verify', '--verbose', '--print-certs', apk]));
  if (profile.release && digest !== releaseCertificate) throw Error('Unexpected NOVA Android release certificate.');
  return digest;
}

function exportApk(pkg, run, work, font, profile) {
  const legal = path.join(work, 'android-project', 'legal');
  fs.mkdirSync(legal);
  // Both QR libraries use the unmodified Apache 2.0 license text.
  fs.copyFileSync(path.join(__dirname, '../mobile/vendor/jsQR-LICENSE.txt'), path.join(work, 'ZXing-LICENSE.txt'));
  const files = [...notices, 'GODOT_NOTICES.txt', 'NotoSansSC-OFL.txt', 'ZXing-LICENSE.txt'];
  for (const name of files) {
    const source = name === 'NotoSansSC-OFL.txt' ? font.ofl : path.join(notices.includes(name) ? root : work, name);
    fs.copyFileSync(source, path.join(pkg, name));
    fs.copyFileSync(source, path.join(legal, path.parse(name).name + '.txt'));
  }
  fs.copyFileSync(path.join(__dirname, 'README.md'), path.join(pkg, 'README.md'));
  fs.copyFileSync(path.join(work, 'participants.example.csv'), path.join(pkg, 'participants.example.csv'));
  const raw = path.join(work, 'unsigned.apk');
  const aligned = path.join(work, 'aligned.apk');
  const apk = path.join(pkg, apkName);
  run('export', '--export-release', 'NOVA-Android', raw);
  addScanner(profile, work, raw);
  execute(path.join(profile.tools, 'zipalign' + exe), ['-P', '16', '4', raw, aligned]);
  if (profile.local && !fs.existsSync(profile.key)) {
    execute(profile.keytool, ['-genkeypair', '-noprompt', '-keystore', profile.key, '-alias', profile.alias,
      '-keyalg', 'RSA', '-keysize', '3072', '-validity', '10000', '-storepass', 'android', '-keypass', 'android',
      '-dname', 'CN=NOVA Local Test,O=Android,C=US']);
  }
  signer(profile, ['sign', '--ks', profile.key, '--ks-key-alias', profile.alias,
    '--ks-pass', 'env:NOVA_ANDROID_STORE_PASS', '--key-pass', 'env:NOVA_ANDROID_KEY_PASS',
    '--v4-signing-enabled', 'false', '--out', apk, aligned]);
  const sha256 = createHash('sha256').update(fs.readFileSync(apk)).digest('hex');
  fs.writeFileSync(path.join(pkg, 'SHA256SUMS.txt'), sha256 + '  ' + apkName + '\n');
  const certificateSha256 = verifySignature(profile, apk);
  return { packageId: profile.id, versionCode: profile.code, signing: profile.local ? 'local' : 'custom',
    certificateSha256, sha256 };
}

function verify(folder, profile) {
  const apk = path.join(folder, apkName);
  verifySignature(profile, apk);
  execute(path.join(profile.tools, 'zipalign' + exe), ['-c', '-P', '16', '4', apk]);
  const aapt = path.join(profile.tools, 'aapt' + exe);
  const xml = execute(aapt, ['dump', 'xmltree', apk, 'AndroidManifest.xml']);
  const files = new Set(execute(aapt, ['list', apk]).trim().split(/\r?\n/));
  const code = xml.match(/android:versionCode\([^)]+\)=\(type 0x10\)(0x[\da-f]+)/i)?.[1];
  if (!xml.includes('package="' + profile.id + '"') || Number(code) !== profile.code ||
      !xml.includes('android.intent.category.LAUNCHER') || !xml.includes('android.intent.action.MAIN') ||
      !/android:allowBackup\([^)]+\)=\(type 0x12\)0x0\b/.test(xml) ||
      !xml.includes('"android.permission.INTERNET"') || !xml.includes('"android.permission.CAMERA"') ||
      /android\.permission\.(MANAGE_EXTERNAL_STORAGE|READ_EXTERNAL_STORAGE|WRITE_EXTERNAL_STORAGE)/.test(xml) ||
      !['classes.dex', 'classes2.dex', 'assets/legal/ZXing-LICENSE.txt',
        'lib/arm64-v8a/libgodot_android.so', 'lib/x86_64/libgodot_android.so', 'assets/project.binary',
        'assets/legal/THIRD_PARTY_NOTICES.txt', 'assets/legal/ASSET_LICENSES.txt',
        'assets/legal/LICENSE.txt', 'assets/legal/NotoSansSC-OFL.txt', 'assets/legal/GODOT_NOTICES.txt'].every(f => files.has(f))) {
    throw Error('Unexpected Android manifest, architecture or assets.');
  }
  console.log('NOVA-Android signature, alignment, scanner, permissions and resources verified (' + profile.id + ').');
}

module.exports = { settings, takePasswords, signingProfile, configure, scannerDependency, exportApk, verify,
  releaseCode, certificateHash, releaseCertificate };
