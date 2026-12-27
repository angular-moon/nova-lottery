'use strict';

// Vercel receives only this small site and a manifest from the release job.
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { createHash } = require('node:crypto');
const childProcess = require('node:child_process');

const common = [
  'index.html', 'index.js', 'index.wasm', 'index.pck', 'index.png', 'index.icon.png',
  'index.apple-touch-icon.png', 'index.audio.worklet.js', 'index.audio.position.worklet.js',
  'BUILD.json', 'LICENSE', 'ASSET_LICENSES.md', 'THIRD_PARTY_NOTICES.md',
  'GODOT_NOTICES.txt', 'NotoSansSC-OFL.txt',
];
const editions = [
  { archive: 'NOVA-Desktop-Web.zip', folder: 'NOVA-Web', target: 'web', route: 'pc', files: [...common, 'nova-browser.js'] },
  { archive: 'NOVA-Mobile-Web.zip', folder: 'NOVA-Mobile', target: 'mobile', route: 'mobile',
    files: [...common, 'mobile.css', 'mobile.js', 'storage.js', 'jsQR.js', 'jsQR-LICENSE.txt'] },
];

// Release filenames changed together. Never combine a new ZIP with a legacy one.
function browserArchives(names) {
  if (editions.some(({ archive }) => names.includes(archive))) return editions;
  return editions.map(edition => ({ ...edition, archive: edition.folder + '.zip' }));
}

function validate({ repository, tag, commit, run, sha256 }) {
  const archives = browserArchives(Object.keys(sha256 || {}));
  if (repository !== 'angular-moon/nova-lottery' || typeof tag !== 'string' || !tag || tag.includes('..') ||
      tag === '.' || typeof commit !== 'string' || !/^[a-f0-9]{40}$/.test(commit) ||
      typeof run !== 'string' || !/^[1-9]\d*-[1-9]\d*$/.test(run) ||
      archives.some(({ archive }) => !/^[a-f0-9]{64}$/.test(sha256?.[archive]))) {
    throw Error('Invalid NOVA release manifest');
  }
  return archives;
}

function verify(directory, { target, files }, release) {
  for (const name of files) {
    const stat = fs.lstatSync(path.join(directory, name), { throwIfNoEntry: false });
    if (!stat?.isFile() || !stat.size) throw Error('Missing or invalid ' + target + ' asset: ' + name);
  }
  const info = JSON.parse(fs.readFileSync(path.join(directory, 'BUILD.json'), 'utf8'));
  if (info.target !== target || info.tag !== release.tag || info.commit !== release.commit || info.dirty !== false) {
    throw Error('Unexpected build metadata for ' + target);
  }
  for (const [name, magic] of [['index.wasm', '\0asm'], ['index.pck', 'GDPC']]) {
    const header = Buffer.alloc(4);
    const fd = fs.openSync(path.join(directory, name), 'r');
    try {
      if (fs.readSync(fd, header) !== header.length || header.toString() !== magic) {
        throw Error('Invalid ' + target + ' header: ' + name);
      }
    } finally { fs.closeSync(fd); }
  }
}

function stage(release, packages, output) {
  validate(release);
  for (const edition of editions) verify(path.join(packages, edition.folder), edition, release);
  fs.mkdirSync(output, { recursive: true });
  for (const { folder, route, files } of editions) {
    const destination = path.join(output, route);
    fs.mkdirSync(destination);
    for (const file of files) fs.copyFileSync(path.join(packages, folder, file), path.join(destination, file));
  }
  // A retry can deploy the same two archives. Identify the specific Actions attempt.
  const { tag, commit, run } = release;
  fs.writeFileSync(path.join(output, 'deployment.json'), JSON.stringify({ tag, commit, run }) + '\n');
}

async function build(release, output) {
  const archives = validate(release);
  const work = fs.mkdtempSync(path.join(os.tmpdir(), 'nova-vercel-'));
  try {
    const base = 'https://github.com/' + release.repository + '/releases/download/' + encodeURIComponent(release.tag);
    for (const { archive, folder, files } of archives) {
      const response = await fetch(base + '/' + archive, { signal: AbortSignal.timeout(300000) });
      if (!response.ok) throw Error('Failed to download ' + archive + ': HTTP ' + response.status);
      const bytes = Buffer.from(await response.arrayBuffer());
      if (createHash('sha256').update(bytes).digest('hex') !== release.sha256[archive]) {
        throw Error('SHA-256 mismatch for ' + archive);
      }
      fs.writeFileSync(path.join(work, archive), bytes);
      childProcess.execFileSync('unzip', ['-q', archive, ...files.map(file => folder + '/' + file)], { cwd: work });
    }
    stage(release, work, output);
  } finally { fs.rmSync(work, { recursive: true, force: true }); }
}

module.exports = { build, stage, validate, browserArchives };
if (require.main === module) {
  build(require('./release.json'), path.join(__dirname, 'public')).catch(error => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
