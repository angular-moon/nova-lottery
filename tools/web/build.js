'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { execFileSync } = require('node:child_process');
const { root, build, temp, ensureDirectory, findGodot, runGodot } = require('../godot');
const { stageProject, prepareEditor, prepareOutput } = require('../build');
const { resolveTemplate } = require('../templates');
const { notices, buildInfo } = require('../release');

const fontBase = 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/';
async function fontAsset(cache, file, name, digest, fetchMissing) {
  const target = path.join(cache, file);
  const matches = data => createHash('sha256').update(data).digest('hex') === digest;
  if (fs.existsSync(target) && matches(fs.readFileSync(target))) return target;
  if (!fetchMissing) throw Error('Missing ' + file + '. Use node tools/web/build.js --fetch-template');
  const response = await fetch(fontBase + name, { signal: AbortSignal.timeout(300000) });
  if (!response.ok) throw Error('Failed to fetch ' + name + ': ' + response.status);
  const data = Buffer.from(await response.arrayBuffer());
  if (!matches(data)) throw Error('Unexpected SHA-256 for ' + name);
  fs.writeFileSync(target, data);
  return target;
}

function stageWeb(project, info, template, font) {
  stageProject(project, info);
  fs.copyFileSync(font, path.join(project, 'NotoSansSC.ttf'));
  // Web-only scripts extend the unmodified scripts in this disposable export tree.
  for (const file of fs.readdirSync(__dirname).filter(name => name.endsWith('.gd'))) {
    const target = path.join(project, 'scripts', file);
    if (fs.existsSync(target)) fs.copyFileSync(target, target.replace(/\.gd$/, '_base.gd'));
    fs.copyFileSync(path.join(__dirname, file), target);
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
}

async function main(profile) {
  const source = findGodot(process.env.GODOT_CONSOLE);
  const fetchMissing = process.argv.includes('--fetch-template');
  const cache = prepareOutput(build);
  ensureDirectory(temp);
  const work = fs.mkdtempSync(path.join(temp, 'pc-web-'));
  const output = path.join(build, profile?.output || 'NOVA-Web');
  const project = path.join(work, 'project');
  const site = path.join(work, 'site');
  ensureDirectory(site);
  try {
    const engine = prepareEditor(source, work);
    const version = execFileSync(engine, ['--version'], { encoding: 'utf8', windowsHide: true }).trim();
    if (!/^4\.8\.stable\.official\./.test(version)) throw Error('Expected Godot 4.8 stable, found ' + version);
    const template = await resolveTemplate('web', work, fetchMissing, cache);
    const font = await fontAsset(cache, 'NotoSansSC.ttf', 'NotoSansSC%5Bwght%5D.ttf',
      'a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da', fetchMissing);
    const ofl = await fontAsset(cache, 'NotoSansSC-OFL.txt', 'OFL.txt',
      '1c05c68c34f9708415aada51f17e1b0092d2cea709bf4a94cd38114f9e73d7d9', fetchMissing);
    stageWeb(project, buildInfo(version), template, font);
    if (profile) profile.prepare(project);
    function run(name, ...args) {
      runGodot(engine, ['--headless', ...args], { project, log: path.join(temp, 'logs', (profile?.prefix || 'web-') + name + '.log') });
    }
    run('import', '--import');
    fs.copyFileSync(path.join(__dirname, 'body.tres'), path.join(project, 'body.tres'));
    fs.appendFileSync(path.join(project, 'project.godot'), '\n[gui]\ntheme/custom_font="res://body.tres"\n');
    run('check', '--check-only', '--script', 'res://scripts/app.gd');
    run('notices', '--script', path.join(__dirname, '..', 'write_notices.gd'), '--',
      path.join(site, 'GODOT_NOTICES.txt'), path.join(work, 'example.csv'), path.join(work, 'format.txt'));
    run('export', '--export-release', 'NOVA-Web', path.join(site, 'index.html'));
    for (const name of notices) fs.copyFileSync(path.join(root, name), path.join(site, name));
    fs.copyFileSync(ofl, path.join(site, 'NotoSansSC-OFL.txt'));
    if (profile) profile.finish(site);
    else {
      fs.copyFileSync(path.join(__dirname, 'nova-browser.js'), path.join(site, 'nova-browser.js'));
      fs.copyFileSync(path.join(__dirname, 'serve.js'), path.join(site, 'serve.cjs'));
      fs.copyFileSync(path.join(__dirname, 'NOVA-Web.cmd'), path.join(site, 'NOVA-Web.cmd'));
      fs.copyFileSync(path.join(__dirname, 'README.md'), path.join(site, 'README.md'));
    }
    for (const ext of ['html', 'js', 'wasm', 'pck']) {
      if (!fs.statSync(path.join(site, 'index.' + ext)).size) throw Error('Empty ' + ext);
    }
    ensureDirectory(output);
    for (const name of fs.readdirSync(site)) fs.copyFileSync(path.join(site, name), path.join(output, name));
    console.log('Web export: ' + output);
  } finally {
    const actual = fs.realpathSync(work);
    if (path.dirname(actual) === fs.realpathSync(temp) && path.basename(actual) === path.basename(work)
        && fs.lstatSync(work).isDirectory()) fs.rmSync(actual, { recursive: true, maxRetries: 4 });
  }
}
if (require.main === module) main().catch(error => { console.error(error); process.exitCode = 1; });
module.exports = { buildWeb: main };
