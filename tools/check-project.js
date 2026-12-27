'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { bundledAssets } = require('./assets');

const root = path.resolve(__dirname, '..');
const folders = new Set(['docs', '.github', 'scripts', 'shaders', 'tools', 'tests']);
const source = /\.(md|txt|gd|gdshader|gdshaderinc|java|js|cjs|css|html|cmd|tscn|tres|godot|ya?ml)$/i;
const errors = [];
const licenses = [];
let files = 0;
let links = 0;

// Only inspect paths inside this checkout. Never follow directory links.
function projectEntry(file) {
  const relative = path.relative(root, file);
  if (path.isAbsolute(relative) || relative.split(path.sep)[0] === '..') return;
  let current = root;
  let entry = fs.statSync(root);
  for (const part of relative.split(path.sep)) {
    if (!entry.isDirectory()) return;
    current = path.join(current, part);
    entry = fs.lstatSync(current, { throwIfNoEntry: false });
    if (!entry || entry.isSymbolicLink()) return;
  }
  return entry;
}

function checkLink(file, line, href) {
  if (/^(?:[a-z][a-z\d+.-]*:|\/|#|\?)/i.test(href)) return;
  links++;
  try {
    const local = decodeURIComponent(href.split(/[?#]/, 1)[0]);
    if (projectEntry(path.resolve(root, path.dirname(file), local))) return;
  } catch (error) {
    if (!(error instanceof URIError)) throw error;
  }
  errors.push(`${file}:${line} missing or invalid project link: ${href}`);
}

// Only the first column of the license table declares assets. Each '*' is
// confined to one path segment, so audio/*.ogg cannot cover audio/sfx/*.ogg.
function collectPatterns(row) {
  const column = row.match(/^\s*\|([^|]+)\|/)?.[1] || '';
  for (const [, pattern] of column.matchAll(/`([^`]+)`/g)) {
    const parts = pattern.split('*').map(part => part.replace(/[.+?^${}()|[\]\\]/g, '\\$&'));
    licenses.push(new RegExp('^' + parts.join('[^/]*') + '$'));
  }
}

function checkFile(file) {
  files++;
  const markdown = /\.md$/i.test(file);
  const lines = fs.readFileSync(path.join(root, file), 'utf8').split(/\r?\n/);
  let fence = '';
  for (const [index, line] of lines.entries()) {
    if (/[ \t]$/.test(line)) errors.push(`${file}:${index + 1} trailing whitespace`);
    if (!markdown) continue;
    const marker = line.match(/^ {0,3}(`{3,}|~{3,})/)?.[1];
    if (marker) {
      if (!fence) fence = marker;
      else if (marker.startsWith(fence)) fence = '';
      continue;
    }
    if (fence) continue;
    if (file === 'ASSET_LICENSES.md') collectPatterns(line);
    // Inline links, images and link reference definitions, excluding code spans.
    const prose = line.replace(/`[^`]*`/g, '');
    const destinations = /(?:\]\(\s*|^ {0,3}\[[^\]]+\]:\s*)(?:<([^>]+)>|((?:[^\s()]|\([^()]*\))+))/g;
    for (const [, angle, bare] of prose.matchAll(destinations)) checkLink(file, index + 1, angle || bare);
  }
}

function scan(dir = '') {
  for (const entry of fs.readdirSync(path.join(root, dir), { withFileTypes: true })) {
    const file = path.join(dir, entry.name);
    if (entry.isDirectory() && (dir ? !entry.name.startsWith('.') && entry.name !== 'node_modules' : folders.has(entry.name))) {
      scan(file);
    } else if (entry.isFile() && (source.test(file) || file === 'LICENSE')) {
      checkFile(file);
    }
  }
}

scan();
for (const name of bundledAssets) {
  if (!projectEntry(path.resolve(root, name))?.isFile()) errors.push('Missing asset: ' + name);
  if (!licenses.some(pattern => pattern.test(name))) errors.push('Not covered by ASSET_LICENSES.md: ' + name);
}
if (errors.length) {
  console.error(errors.join('\n'));
  process.exitCode = 1;
} else {
  console.log(`Checked ${files} source and documentation files, ${links} local links, ${bundledAssets.length} bundled assets.`);
}
