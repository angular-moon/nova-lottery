'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { inflateRawSync } = require('node:zlib');
const { setTimeout: delay } = require('node:timers/promises');

// Byte ranges in the official 4.8-stable TPZ, including each ZIP local header.
const url = 'https://godot-releases.nbg1.your-objectstorage.com/4.8-stable/Godot_v4.8-stable_export_templates.tpz';
const templates = {
  android: {
    file: 'android_release.apk', start: 120123576, length: 102062558, size: 102850785,
    archiveHash: 'b7405ef4c47048c8c5e6aeded8c9edbfc4cd6bba4374573acbad34ccd8b4dbdb',
    hash: '6318a9e7dc145a42da13f5223402efc3012dac2bafab33844ffcf4b876e34e48',
  },
  web: {
    file: 'web_nothreads_release.zip', start: 1123487494, length: 9688944, size: 9705503,
    archiveHash: 'b04da20d8173b4ceceed7bd3b67dc09410d8ff967a49073af3f73baca8909a3f',
    hash: 'db4f4b1b66353f7e33e0f190dc2e608e50970a1995e8ad9628e8d2852e57105a',
  },
  windows: {
    file: 'windows_release_x86_64.exe', start: 1313683665, length: 37354608, size: 104544768,
    archiveHash: '57f8b05a3cbc8d31f55a69d57ef0f60e86ccb30e85d93ca73ce9e0352c34da24',
    hash: '582330ed96d4981bc408e6db5cf2c46033c5e46c43254f229a6ab1ee1711f9eb',
  },
  linux: {
    file: 'linux_release.x86_64', start: 818517690, length: 30271394, size: 75827976,
    archiveHash: 'd389835bd34c3f22631355f6df367fd05fa881efb22c65b3d3e01f68860227a6',
    hash: 'b82e14a8372e07ac58abf333459175bbe2c156e2c66258390dcc7adb4900a535',
  },
  macos: {
    file: 'macos.zip', start: 848789084, length: 118214535, size: 118562250,
    archiveHash: '7dfa23422254bf96821306ad1eb8043a6069ab3e42aab128103cd2d474452de7',
    hash: 'f96640cbbf5c126cd32f021459a08635e184aa04a7d98aabf10cbaec97946197',
  },
};

function templateDirectory(host = process.platform, env = process.env, home = os.homedir()) {
  let data;
  if (host === 'win32') data = path.join(env.APPDATA || path.join(home, 'AppData', 'Roaming'), 'Godot');
  else if (host === 'darwin') data = path.join(home, 'Library', 'Application Support', 'Godot');
  else data = path.join(env.XDG_DATA_HOME || path.join(home, '.local', 'share'), 'godot');
  return path.join(data, 'export_templates', '4.8.stable');
}

const sha256 = data => createHash('sha256').update(data).digest('hex');

async function downloadRange(start, destination) {
  const range = start + '-' + (start + destination.length - 1);
  const response = await fetch(url, {
    headers: { Range: 'bytes=' + range }, signal: AbortSignal.timeout(180000),
  });
  if (response.status !== 206 || response.headers.get('content-range') !== 'bytes ' + range + '/1351038273') {
    await response.body?.cancel();
    throw new Error('Invalid HTTP range for Godot templates: ' + response.status);
  }
  let size = 0;
  for await (const chunk of response.body) {
    destination.set(chunk, size);
    size += chunk.length;
  }
  if (size !== destination.length) throw new Error('Incomplete Godot download.');
}

async function downloadArchive({ start, length }) {
  const archive = Buffer.alloc(length);
  const block = 4 * 1024 * 1024;
  let next = 0;
  async function worker() {
    while (next < length) {
      const offset = next;
      next += block;
      for (let retry = 0; ; retry++) {
        try {
          await downloadRange(start + offset, archive.subarray(offset, offset + block));
          break;
        } catch (err) {
          if (retry === 2) {
            next = length;
            throw err;
          }
          await delay(1000 * (retry + 1));
        }
      }
    }
  }
  await Promise.all(Array.from({ length: 4 }, worker));
  return archive;
}

async function resolveTemplate(target, work, fetchTemplate, cache) {
  const spec = templates[target];
  const local = path.join(cache, spec.file);
  for (const file of [local, path.join(templateDirectory(), spec.file)]) {
    if (fs.statSync(file, { throwIfNoEntry: false })?.size === spec.size &&
        sha256(fs.readFileSync(file)) === spec.hash) return file;
  }
  if (!fetchTemplate) {
    throw new Error('Missing or invalid ' + spec.file + '. Run node nova.js build ' + target + ' --fetch-template.');
  }
  console.log('Downloading Godot 4.8 ' + spec.file);
  const archive = await downloadArchive(spec);
  if (sha256(archive) !== spec.archiveHash) throw new Error('Invalid archive SHA-256 for ' + spec.file);
  const header = 30 + archive.readUInt16LE(26) + archive.readUInt16LE(28);
  const binary = inflateRawSync(archive.subarray(header), { maxOutputLength: spec.size });
  if (sha256(binary) !== spec.hash) throw new Error('Invalid template SHA-256 for ' + spec.file);
  const temp = path.join(work, spec.file);
  fs.writeFileSync(temp, binary);
  fs.renameSync(temp, local);
  return local;
}

module.exports = { resolveTemplate, templateDirectory, downloadArchive };
