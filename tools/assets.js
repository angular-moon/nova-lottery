'use strict';

const fs = require('node:fs');
const path = require('node:path');

// The launcher and release staging use the same list of imported resources.
const portraits = ['knights', 'myths', 'navigators'].flatMap(series =>
  ['', '_2', '_3', '_4'].map(suffix => `art/${series}${suffix}.png`));
const effects = [
  'tick', 'reset', 'heart',
  ...['orbit', 'helix', 'meteor', 'nova'].flatMap(mode => [`start_${mode}`, `flyby_${mode}`]),
  ...['sp', 'ur', 'ssr', 'sr'].flatMap(tier => [`charge_${tier}`, `burst_${tier}`, `flip_${tier}`]),
  'brake_sp', 'brake_ur', 'brake_ssr',
];
const bundledAssets = [
  'art/nova.svg', ...portraits,
  ...['hanli', 'nangongwan', 'ziling', 'ziling_ref', 'yinyue', 'zhongshenshi', 'mupeiling_green', 'mupeiling_green_ref', 'mupeiling_red', 'mountains', 'jade'].map(name => `art/fanren_${name}.png`),
  ...Array.from({length: 14}, (_, i) => 'art/fanren_cast_' + String(i + 2).padStart(2, '0') + '.png'),
  'audio/standby.ogg', 'audio/drawing.ogg', 'audio/victory.ogg',
  ...effects.map(name => `audio/sfx/${name}.ogg`),
];

function needsImport(project) {
  return bundledAssets.some(name => {
    // Only accept this source's remap, even if a different file shares its basename.
    const source = path.join(project, name);
    if (!fs.existsSync(source + '.import')) return true;
    const remap = fs.readFileSync(source + '.import', 'utf8');
    const file = remap.match(/^path="res:\/\/\.godot\/imported\/([^"\\/]+)"/m)?.[1];
    if (!file) return true;
    const cache = fs.statSync(path.join(project, '.godot', 'imported', file), { throwIfNoEntry: false });
    return !cache?.isFile() || !cache.size || cache.mtimeMs < fs.statSync(source).mtimeMs;
  });
}

module.exports = { bundledAssets, needsImport };
