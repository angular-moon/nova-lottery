'use strict';

const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const { classifyTag, releaseCode } = require('./release-version');

const targets = {
  windows: ['windows-2025', 'NOVA-Windows-x64.zip'],
  linux: ['ubuntu-24.04', 'NOVA-Linux-x64.zip'],
  macos: ['macos-15', 'NOVA-macOS-Universal.zip'],
  web: ['windows-2025', 'NOVA-Web.zip'],
  mobile: ['ubuntu-24.04', 'NOVA-Mobile.zip'],
  android: ['ubuntu-24.04', 'NOVA-Android.zip'],
};
const all = Object.keys(targets);
const browsers = ['web', 'mobile'];

// Only narrow a candidate when every changed input has a known, limited scope.
// A missing baseline, truncated comparison or shared file means all six targets.
function candidateTargets(diff) {
  if (diff?.status !== 'ahead' || !diff.files?.length || diff.files.length >= 300) return all;
  const selected = new Set();
  for (const file of diff.files) {
    if (!file?.filename || (file.status === 'renamed' && !file.previous_filename)) return all;
    for (const name of [file.filename, file.previous_filename].filter(Boolean)) {
      if (name.startsWith('tools/mobile/')) {
        selected.add('mobile');
        if (name === 'tools/mobile/vendor/jsQR-LICENSE.txt') selected.add('android');
      } else if (name.startsWith('tools/android/')) {
        selected.add('android');
      } else if (name.startsWith('tools/web/')) {
        selected.add('web');
        selected.add('mobile');
        if (name === 'tools/web/body.tres' || name === 'tools/web/build.js') selected.add('android');
      } else if (name === 'docs/NOVA.txt') {
        for (const target of ['windows', 'linux', 'macos']) selected.add(target);
      } else {
        return all;
      }
    }
  }
  return selected.size ? all.filter(name => selected.has(name)) : all;
}

function plan({ event, ref, target = 'all', redeploy = false, versionTag }, compare = () => null) {
  let channel, packages;
  if (event === 'push' && ref.startsWith('refs/tags/')) {
    const tag = ref.slice(10);
    channel = classifyTag(tag);
    if (channel === 'other') return { channel };
    releaseCode(tag.replace(/^web-/, '').split('-')[0]);
    packages = channel === 'web' ? browsers : channel === 'rc' ? candidateTargets(compare()) : all;
  } else if (event === 'workflow_dispatch') {
    if (versionTag && target !== 'version') throw Error('Use target=version to check a proposed version_tag.');
    if (redeploy) {
      if (ref !== 'refs/heads/main' || target !== 'all') throw Error('Redeploy only from main with the default target.');
      return { channel: 'redeploy' };
    }
    if (target === 'version') return { channel: 'version' };
    channel = 'manual';
    if (target === 'all') packages = all;
    else if (target === 'browsers') packages = browsers;
    else if (target === 'tests') packages = [];
    else if (all.includes(target)) packages = [target];
    else throw Error('Unknown build target: ' + target);
  } else {
    return { channel: 'other' };
  }
  // Production Android signing is isolated and runs only after the matrix passes.
  const jobs = packages.length ? packages.filter(name => name !== 'android' || channel !== 'stable') :
    ['windows', 'linux', 'macos'];
  if (jobs.includes('linux')) jobs.push('fanren');
  const include = jobs.map(name => ({
    target: name, os: targets[name]?.[0] || 'ubuntu-24.04',
    zip: packages.includes(name) ? targets[name][1] : '',
  }));
  return { channel, matrix: { include }, packages };
}

function compareStable(env) {
  const repo = 'repos/' + env.GITHUB_REPOSITORY;
  const api = route => JSON.parse(execFileSync('gh', ['api', repo + route], {
    encoding: 'utf8', maxBuffer: 16 * 1024 * 1024, timeout: 45000,
  }));
  try {
    const base = api('/releases/latest').tag_name;
    if (classifyTag(base) !== 'stable') return null;
    return api('/compare/' + base + '...' + env.GITHUB_SHA);
  } catch {
    console.log('Could not compare with the last stable release. Building all candidate packages.');
    return null;
  }
}

if (require.main === module) {
  const env = process.env;
  const result = plan({
    event: env.GITHUB_EVENT_NAME, ref: env.GITHUB_REF, target: env.BUILD_TARGET || 'all',
    redeploy: env.DEPLOY_LATEST === 'true', versionTag: env.VERSION_TAG,
  }, () => compareStable(env));
  console.log(JSON.stringify(result, null, 2));
  for (const [key, value] of Object.entries(result)) {
    fs.appendFileSync(env.GITHUB_OUTPUT, key + '=' + (typeof value === 'string' ? value : JSON.stringify(value)) + '\n');
  }
}

module.exports = { classifyTag, plan };
