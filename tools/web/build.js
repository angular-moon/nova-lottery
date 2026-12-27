'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { root } = require('../godot');
const { notices } = require('../release');
const mobile = require('../mobile/build');

const fontBase = 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/';
async function fontAsset(cache, file, name, digest, fetchMissing) {
  const target = path.join(cache, file);
  const matches = data => createHash('sha256').update(data).digest('hex') === digest;
  if (fs.existsSync(target) && matches(fs.readFileSync(target))) return target;
  if (!fetchMissing) throw Error('Missing ' + file + '. Use node nova.js build web --fetch-template');
  const response = await fetch(fontBase + name, { signal: AbortSignal.timeout(300000) });
  if (!response.ok) throw Error('Failed to fetch ' + name + ': ' + response.status);
  const data = Buffer.from(await response.arrayBuffer());
  if (!matches(data)) throw Error('Unexpected SHA-256 for ' + name);
  fs.writeFileSync(target, data);
  return target;
}

async function fontAssets(cache, fetchMissing) {
  const ttf = await fontAsset(cache, 'NotoSansSC.ttf', 'NotoSansSC%5Bwght%5D.ttf',
    'a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da', fetchMissing);
  const ofl = await fontAsset(cache, 'NotoSansSC-OFL.txt', 'OFL.txt',
    '1c05c68c34f9708415aada51f17e1b0092d2cea709bf4a94cd38114f9e73d7d9', fetchMissing);
  return { ttf, ofl };
}

function configure(project, target, template, font) {
  fs.copyFileSync(font.ttf, path.join(project, 'NotoSansSC.ttf'));
  // Web-only scripts extend the unmodified scripts in this disposable export tree.
  for (const file of fs.readdirSync(__dirname).filter(name => name.endsWith('.gd'))) {
    const script = path.join(project, 'scripts', file);
    if (fs.existsSync(script)) fs.copyFileSync(script, script.replace(/\.gd$/, '_base.gd'));
    fs.copyFileSync(path.join(__dirname, file), script);
  }
  const config = path.join(project, 'project.godot');
  const webConfig = fs.readFileSync(config, 'utf8')
    .replace('"Forward Plus"', '"GL Compatibility"')
    .replace('rendering_method="forward_plus"', 'rendering_method="gl_compatibility"');
  fs.writeFileSync(config, webConfig);
  const options = [
    '[preset.0]', 'name="NOVA-Web"', 'platform="Web"', 'runnable=true',
    'export_filter="all_resources"', 'include_filter=""', 'exclude_filter=""', 'script_export_mode=2',
    '[preset.0.options]', 'custom_template/release=' + JSON.stringify(template.split(path.sep).join('/')),
    'variant/extensions_support=false', 'variant/thread_support=false',
    'vram_texture_compression/for_desktop=true', 'vram_texture_compression/for_mobile=false',
    'html/head_include=' + JSON.stringify('<script src="nova-browser.js"></script>'),
    'html/canvas_resize_policy=2', 'html/focus_canvas_on_start=true',
    'progressive_web_app/enabled=false',
  ];
  fs.writeFileSync(path.join(project, 'export_presets.cfg'), options.join('\n') + '\n');
  if (target === 'mobile') mobile.prepare(project);
}

function afterImport(project) {
  fs.copyFileSync(path.join(__dirname, 'body.tres'), path.join(project, 'body.tres'));
  fs.appendFileSync(path.join(project, 'project.godot'), '\n[gui]\ntheme/custom_font="res://body.tres"\n');
}

function finish(site, target, font, work) {
  for (const name of notices) fs.copyFileSync(path.join(root, name), path.join(site, name));
  fs.copyFileSync(path.join(work, 'GODOT_NOTICES.txt'), path.join(site, 'GODOT_NOTICES.txt'));
  fs.copyFileSync(font.ofl, path.join(site, 'NotoSansSC-OFL.txt'));
  const source = path.join(__dirname, '..', target);
  const launcher = target === 'mobile' ? 'NOVA-Mobile.cmd' : 'NOVA-Web.cmd';
  fs.copyFileSync(path.join(source, launcher), path.join(site, launcher));
  fs.copyFileSync(path.join(source, target === 'mobile' ? 'serve.cjs' : 'serve.js'), path.join(site, 'serve.cjs'));
  const guide = fs.readFileSync(path.join(source, 'README.md'), 'utf8')
    .replaceAll('(../../ASSET_LICENSES.md)', '(ASSET_LICENSES.md)');
  fs.writeFileSync(path.join(site, 'README.md'), guide);
  if (target === 'mobile') mobile.finish(site);
  else {
    fs.copyFileSync(path.join(source, 'nova-browser.js'), path.join(site, 'nova-browser.js'));
    const page = fs.readFileSync(path.join(root, 'scripts/roster_page.gd'), 'utf8')
      .match(/const HTML := """([\s\S]*?)"""/)?.[1];
    if (!page || page.includes('\\')) throw Error('Expected an unescaped, static roster page');
    fs.writeFileSync(path.join(site, 'roster-page.html'), page);
  }
}

function verify(site, target) {
  const extra = target === 'mobile' ? ['mobile.js', 'mobile.css', 'storage.js', 'jsQR.js', 'jsQR-LICENSE.txt', 'NOVA-Mobile.cmd'] :
    ['nova-browser.js', 'roster-page.html', 'NOVA-Web.cmd'];
  const required = ['index.js', 'index.html', 'index.pck', 'index.wasm', 'index.icon.png',
    'index.audio.worklet.js', 'index.audio.position.worklet.js', 'serve.cjs', 'README.md',
    'GODOT_NOTICES.txt', 'NotoSansSC-OFL.txt', ...notices, ...extra];
  for (const name of required) {
    const entry = fs.lstatSync(path.join(site, name), { throwIfNoEntry: false });
    if (!entry?.isFile() || !entry.size) throw Error('Missing or empty ' + target + ' asset: ' + name);
  }
  const html = fs.readFileSync(path.join(site, 'index.html'), 'utf8');
  for (const name of ['index.js', ...extra.filter(file => /\.(js|css)$/.test(file))]) {
    if (!html.includes(name)) throw Error('Unreferenced ' + target + ' asset: ' + name);
  }
  const header = Buffer.alloc(4);
  for (const [file, magic] of [['index.wasm', '\0asm'], ['index.pck', 'GDPC']]) {
    const fd = fs.openSync(path.join(site, file), 'r');
    try {
      if (fs.readSync(fd, header, 0, 4, 0) !== 4 || header.toString() !== magic) {
        throw Error('Invalid ' + target + ' file: ' + file);
      }
    } finally { fs.closeSync(fd); }
  }
}

module.exports = { fontAssets, configure, afterImport, finish, verify };
if (require.main === module) require('../../nova').cli(['build', 'web', ...process.argv.slice(2)]);
