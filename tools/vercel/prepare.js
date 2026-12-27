'use strict';

// Run on the Actions runner. Only copy the four inputs Vercel needs to build the site.
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { execFileSync } = require('node:child_process');
const { validate, browserArchives } = require('./build');
const { classifyTag } = require('../release-plan');

// Both channels ship a complete web pair. GitHub's "Latest" badge is reserved for stable releases.
function productionRelease(release) {
  if (release?.draft !== false || release.prerelease !== false || !release.published_at) return false;
  const channel = classifyTag(release.tag_name);
  return channel === 'web' || channel === 'stable';
}

function latestProduction(releases) {
  return releases.filter(productionRelease).sort((a, b) =>
    b.published_at.localeCompare(a.published_at) || b.id - a.id)[0];
}

function prepare(env, latest, resolveCommit) {
  const { GITHUB_EVENT_NAME: event, GITHUB_REF: ref, GITHUB_REPOSITORY: repository } = env;
  const publish = event === 'push' && ref.startsWith('refs/tags/');
  if (!publish && !(event === 'workflow_dispatch' && ref === 'refs/heads/main')) {
    throw Error('Expected a release tag or a manual deployment from main');
  }
  if (!productionRelease(latest)) throw Error('No published production release');
  const tag = latest.tag_name;
  if (publish && ref !== 'refs/tags/' + tag) return null;

  // target_commitish may be a moving branch. Resolve the actual tag, including annotated tags.
  const commit = resolveCommit(tag);
  if (publish && commit !== env.RELEASE_COMMIT) throw Error('Published tag changed');
  const sha256 = {};
  const archives = browserArchives(latest.assets.map(asset => asset.name));
  for (const { archive: name, target } of archives) {
    const expected = target === 'web' ? env.WEB_SHA256 : env.MOBILE_SHA256;
    const file = latest.assets.find(asset => asset.name === name && asset.state === 'uploaded');
    const hash = /^sha256:([a-f0-9]{64})$/.exec(file?.digest)?.[1];
    if (!hash || (publish && hash !== expected)) throw Error('Missing or mismatched release digest for ' + name);
    sha256[name] = hash;
  }
  const manifest = { repository, tag, commit, run: env.GITHUB_RUN_ID + '-' + env.GITHUB_RUN_ATTEMPT, sha256 };
  validate(manifest);
  return manifest;
}

// Manual redeployment reuses the actual published archives. Their source commit can
// differ from the current ref if someone moved the tag after publication.
function archivedBuild(manifest, directory, extract = execFileSync) {
  let commit;
  for (const { archive: file, folder, target } of validate(manifest)) {
    const archive = path.join(directory, file);
    const digest = createHash('sha256').update(fs.readFileSync(archive)).digest('hex');
    if (digest !== manifest.sha256[file]) throw Error('SHA-256 mismatch for ' + file);
    const info = JSON.parse(extract('unzip', ['-p', archive, folder + '/BUILD.json'], { encoding: 'utf8' }));
    if (info.tag !== manifest.tag || info.target !== target || info.dirty !== false ||
        typeof info.commit !== 'string' || !/^[a-f0-9]{40}$/.test(info.commit) || (commit && info.commit !== commit)) {
      throw Error('Inconsistent published metadata for ' + file);
    }
    commit = info.commit;
  }
  return { ...manifest, commit };
}

function main(env) {
  const api = (...args) => execFileSync('gh', ['api', ...args], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 }).trim();
  const repo = 'repos/' + env.GITHUB_REPOSITORY;
  // --jq outputs one compact JSON object per release, across all pages including RC-only pages.
  const rows = api(repo + '/releases?per_page=100', '--paginate', '--jq',
    '.[] | {id,tag_name,draft,prerelease,published_at,assets:[.assets[] | {name,state,digest}]}');
  const latest = latestProduction(rows ? rows.split(/\r?\n/).map(line => JSON.parse(line)) : []);
  let manifest = prepare(env, latest, tag => api('--method', 'GET', repo + '/commits',
    '-f', 'sha=refs/tags/' + tag, '-F', 'per_page=1', '--jq', '.[0].sha'));
  if (!manifest) {
    console.log('A newer release is available. Skipping stale deployment.');
    return;
  }
  if (env.GITHUB_EVENT_NAME === 'workflow_dispatch') {
    const dir = fs.mkdtempSync(path.join(env.RUNNER_TEMP, 'published-'));
    execFileSync('gh', ['release', 'download', manifest.tag, '--repo', manifest.repository, '--dir', dir,
      ...Object.keys(manifest.sha256).flatMap(name => ['--pattern', name])], { timeout: 240000 });
    const original = archivedBuild(manifest, dir);
    if (original.commit !== manifest.commit) {
      console.warn('::warning::Tag moved after publication. Both verified archives were built from ' + original.commit);
    }
    manifest = original;
  }
  const site = path.join(env.RUNNER_TEMP, 'site');
  fs.mkdirSync(site);
  const root = path.join(site, 'tools', 'vercel');
  fs.mkdirSync(path.join(root, 'public'), { recursive: true });
  for (const file of ['build.js', 'vercel.json', 'public/index.html']) {
    fs.copyFileSync(path.join(__dirname, file), path.join(root, file));
  }
  fs.writeFileSync(path.join(root, 'release.json'), JSON.stringify(manifest) + '\n');
  console.log('Deploying', manifest.tag, manifest.commit, 'run', manifest.run);
  fs.appendFileSync(env.GITHUB_OUTPUT, 'ready=true\n');
}

module.exports = { prepare, latestProduction, archivedBuild };
if (require.main === module) main(process.env);
