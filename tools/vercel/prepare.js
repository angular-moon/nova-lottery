'use strict';

// Run on the Actions runner. Only copy the four inputs Vercel needs to build the site.
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { validate } = require('./build');
const { classifyTag } = require('../release-plan');

// Both channels ship a complete web pair. GitHub's "Latest" badge is reserved for stable releases.
function productionRelease(release) {
  if (release?.draft !== false || !release.published_at) return false;
  const channel = classifyTag(release.tag_name);
  return channel === 'web' || (channel === 'stable' && release.prerelease === false);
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
  for (const [name, expected] of [['NOVA-Web.zip', env.WEB_SHA256], ['NOVA-Mobile.zip', env.MOBILE_SHA256]]) {
    const file = latest.assets.find(asset => asset.name === name && asset.state === 'uploaded');
    const hash = /^sha256:([a-f0-9]{64})$/.exec(file?.digest)?.[1];
    if (!hash || (publish && hash !== expected)) throw Error('Missing or mismatched release digest for ' + name);
    sha256[name] = hash;
  }
  const manifest = { repository, tag, commit, run: env.GITHUB_RUN_ID + '-' + env.GITHUB_RUN_ATTEMPT, sha256 };
  validate(manifest);
  return manifest;
}

function main(env) {
  const api = (...args) => execFileSync('gh', ['api', ...args], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 }).trim();
  const repo = 'repos/' + env.GITHUB_REPOSITORY;
  // --jq outputs one compact JSON object per release, across all pages including RC-only pages.
  const rows = api(repo + '/releases?per_page=100', '--paginate', '--jq',
    '.[] | {id,tag_name,draft,prerelease,published_at,assets:[.assets[] | ' +
    'select(.name == "NOVA-Web.zip" or .name == "NOVA-Mobile.zip") | {name,state,digest}]}');
  const latest = latestProduction(rows ? rows.split(/\r?\n/).map(line => JSON.parse(line)) : []);
  const manifest = prepare(env, latest, tag => api('--method', 'GET', repo + '/commits',
    '-f', 'sha=refs/tags/' + tag, '-F', 'per_page=1', '--jq', '.[0].sha'));
  if (!manifest) {
    console.log('A newer release is available. Skipping stale deployment.');
    return;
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

module.exports = { prepare, latestProduction };
if (require.main === module) main(process.env);
