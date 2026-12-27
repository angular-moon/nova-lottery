'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { bundledAssets } = require('../assets');

// Adapt only the disposable export tree. In particular, never reimport the
// desktop artwork with the phone's texture limits.
function prepare(project) {
  for (const name of ['app.gd', 'event_store.gd']) {
    fs.copyFileSync(path.join(__dirname, name), path.join(project, 'scripts', name));
  }
  prepareGraphics(project);
  const config = path.join(project, 'project.godot');
  fs.writeFileSync(config, fs.readFileSync(config, 'utf8').replace('[rendering]',
    '[input_devices]\npointing/emulate_mouse_from_touch=false\n\n[rendering]'));
}

// Shared texture budgets for WebGL and the native Android stage. Android uses
// native input and the regular file store, never the JavaScript bridge.
function prepareGraphics(project) {
  const change = (name, from, to) => {
    const file = path.join(project, name);
    const source = fs.readFileSync(file, 'utf8');
    if (!source.includes(from)) throw Error('Check mobile export settings in ' + name + ': ' + from);
    fs.writeFileSync(file, source.replace(from, to));
  };
  change('project.godot', 'run/max_fps=60', 'run/max_fps=30');
  change('project.godot', 'window/dpi/allow_hidpi=true', 'window/dpi/allow_hidpi=false');
  // A 1024-person badge grid stays within 2048 x 2624 on mobile WebGL.
  change('scripts/galaxy.gd', 'Vector2i(Badges.CELL)*grid', 'Vector2i(Badges.CELL * 0.5)*grid');
  change('scripts/galaxy.gd', 'atlas.add_child(badges)', 'badges.scale=Vector2(0.5,0.5)\n\tatlas.add_child(badges)');
  change('scripts/galaxy.gd', 'Vector2i(3072,1152)', 'Vector2i(1536,576)');
  change('scripts/relic.gd', 'caption.size = Vector2i(900,326)',
    'caption.size = Vector2i(540,196)\n\tletters.scale=Vector2(0.6,0.6)');
  for (const asset of bundledAssets.filter(name => name.endsWith('.png'))) {
    fs.writeFileSync(path.join(project, asset + '.import'),
      '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\ncompress/mode=1\ncompress/lossy_quality=0.83\nprocess/size_limit=896\n');
  }
}

function finish(site) {
  // The touch controls live outside the canvas. Resume the engine's audio
  // context from an actual tap, including after a phone call or tab switch.
  const js = path.join(site, 'index.js');
  const source = fs.readFileSync(js, 'utf8');
  const hook = 'GodotAudio.ctx=ctx;';
  if (!source.includes(hook)) throw Error('Check the Web Audio hook in the Godot template');
  fs.writeFileSync(js, source.replace(hook, hook + 'window.NovaPhone.audio=ctx;'));
  const html = path.join(site, 'index.html');
  const config = JSON.parse(fs.readFileSync(html, 'utf8').match(/const GODOT_CONFIG = (.+);/)[1]);
  config.canvasResizePolicy = 0;
  config.focusCanvasOnStart = false;
  const template = fs.readFileSync(path.join(__dirname, 'index.html'), 'utf8');
  fs.writeFileSync(html, template.replace('GAME_CONFIG', () => JSON.stringify(config)));
  for (const name of ['mobile.js', 'mobile.css', 'storage.js']) {
    fs.copyFileSync(path.join(__dirname, name), path.join(site, name));
  }
  for (const name of ['jsQR.js', 'jsQR-LICENSE.txt']) {
    fs.copyFileSync(path.join(__dirname, 'vendor', name), path.join(site, name));
  }
}

module.exports = { prepare, prepareGraphics, finish };
if (require.main === module) require('../../nova').cli(['build', 'mobile', ...process.argv.slice(2)]);
