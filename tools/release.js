'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { root, logs, runGodot } = require('./godot');

const notices = ['LICENSE', 'ASSET_LICENSES.md', 'THIRD_PARTY_NOTICES.md'];

function git(...args) {
  const result = spawnSync('git', args, { cwd: root, windowsHide: true, encoding: 'utf8', timeout: 10000 });
  return result.status === 0 ? result.stdout.trim() : null;
}

function buildInfo(engine, env = process.env, query = git) {
  const commit = query('rev-parse', '--verify', 'HEAD');
  const dirty = commit ? query('status', '--porcelain') !== '' : null;
  const fromTag = env.GITHUB_REF_TYPE === 'tag' && env.GITHUB_ACTIONS === 'true';
  const tag = fromTag ? env.GITHUB_REF_NAME : query('describe', '--tags', '--exact-match', 'HEAD');
  if (fromTag && (!tag || !commit || dirty || query('rev-parse', '--verify', 'refs/tags/' + tag + '^{commit}') !== commit)) {
    throw new Error('Release must be built from a clean checkout of the triggering tag.');
  }
  const label = [tag || 'dev', commit?.slice(0, 12) || 'source', dirty && 'modified'].filter(Boolean).join(' · ');
  const numeric = /^(?:web-v|v?)(\d{1,5}\.\d{1,5}\.\d{1,5})(?:[-+].*)?$/.exec(tag || '')?.[1];
  const version = numeric && numeric.split('.').every(part => Number(part) < 65536) ? numeric : '0.0.0';
  return { label, version, tag, commit, dirty, engine };
}

function verifyPackage(target, pkg, engine, binary, pack, native, info) {
  const folder = fs.mkdtempSync(path.join(path.dirname(pkg), 'smoke-'));
  fs.copyFileSync(path.join(pkg, 'participants.example.csv'), path.join(folder, 'sample.csv'));
  for (const name of notices) {
    if (!fs.readFileSync(path.join(pkg, name)).equals(fs.readFileSync(path.join(root, name)))) {
      throw new Error('Mismatched license file: ' + name);
    }
  }
  const options = native ? [] : ['--main-pack', pack];
  const read = name => JSON.parse(fs.readFileSync(path.join(folder, name + '.json'), 'utf8'));
  for (const step of ['lock', 'resume']) {
    runGodot(native ? binary : engine, ['--headless', ...options, '--quit-after', '120', '--', '--verify-release', step, folder], {
      project: pkg, log: path.join(logs, 'smoke-' + target + '-' + step + '.log'), smoke: true,
    });
  }
  // Release templates can suppress print(). Require receipts from both processes.
  const lock = read('lock');
  const resume = read('resume');
  const csv = fs.readFileSync(path.join(folder, 'results.csv'), 'utf8').trimEnd().split(/\r?\n/);
  // The generated sample contains no commas or quotes in any field.
  const cells = csv[1]?.split(',');
  if (lock.pending !== true || resume.pending !== false || lock.revision !== 2 || resume.revision !== 3 ||
      !lock.key || lock.key !== resume.key || !lock.code || lock.code !== resume.code ||
      lock.saveFormat !== info.saveFormat || resume.saveFormat !== info.saveFormat ||
      lock.build !== info.label || resume.build !== info.label ||
      csv.length !== 2 || cells.length !== 12 || cells[5] !== '\t' + lock.code || cells[9] !== '有效') {
    throw new Error('Failed release draw, recovery or CSV validation: ' + target);
  }
}

module.exports = { notices, buildInfo, verifyPackage };
