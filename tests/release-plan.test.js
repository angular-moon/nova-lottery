'use strict';

const assert = require('node:assert/strict');
const { test } = require('node:test');
const { classifyTag, plan } = require('../tools/release-plan');

const archives = {
  windows: 'NOVA-Windows-x64.zip', linux: 'NOVA-Linux-x64.zip', macos: 'NOVA-macOS-Universal.zip',
  web: 'NOVA-Web.zip', mobile: 'NOVA-Mobile.zip', android: 'NOVA-Android.zip',
};
const all = Object.keys(archives);
const tag = name => ({ event: 'push', ref: 'refs/tags/' + name });
const manual = { event: 'workflow_dispatch', ref: 'refs/heads/main' };

function checkPlan(result, channel, packages, jobs) {
  assert.equal(result.channel, channel);
  assert.deepEqual(result.packages, packages);
  assert.deepEqual(result.matrix.include.map(job => job.target), jobs);
  for (const job of result.matrix.include) {
    assert.equal(job.zip, packages.includes(job.target) ? archives[job.target] : '');
    const system = { web: 'windows', windows: 'windows', macos: 'macos' }[job.target] ?? 'ubuntu';
    assert.ok(job.os.startsWith(system + '-'), job.target);
  }
}

test('stable tags always include six packages with production signing outside the matrix', () => {
  for (const name of ['v0.0.1', 'v1.0.0', 'v1.999.999', 'v2100.0.0']) {
    checkPlan(plan(tag(name), assert.fail), 'stable', all, ['windows', 'linux', 'macos', 'web', 'mobile', 'fanren']);
  }
});

test('all channels reject out-of-range Android versions before any comparison', () => {
  for (const name of ['v0.0.0', 'v1.1000.0', 'v1.0.1000', 'v2100.0.1']) {
    assert.throws(() => plan(tag(name), assert.fail), /Android/, name);
    assert.throws(() => plan(tag('web-' + name), assert.fail), /Android/, name);
    assert.throws(() => plan(tag(name + '-rc.1'), assert.fail), /Android/, name);
  }
});

test('web releases always build a complete browser pair and skip comparisons', () => {
  for (const name of ['web-v1.0.2', 'web-v2100.0.0']) {
    checkPlan(plan(tag(name), assert.fail), 'web', ['web', 'mobile'], ['web', 'mobile']);
  }
});

test('unrelated pushes, unsupported events and malformed tags cannot start builds', () => {
  for (const name of ['', 'latest', '1.0.0', 'V1.0.0', 'v01.2.3', 'v1.0.00', 'v1.2.3-beta.1',
    'v1.2.3-rc1', 'v1.2.3-rc.0', 'v1.2.3-rc.02', 'v1.2.3-rc.1+test', 'test/v1.2.3',
    'web-v1.2.3-rc.1', 'web-v01.0.0', 'web-v1.65536.3', 'web-v1.2.3-dev']) {
    assert.deepEqual(plan(tag(name), assert.fail), { channel: 'other' }, name);
  }
  assert.equal(classifyTag(null), 'other');
  assert.deepEqual(plan({ event: 'push', ref: 'refs/heads/v1.2.3' }, assert.fail), { channel: 'other' });
  assert.deepEqual(plan({ ...tag('v1.2.3'), event: 'pull_request' }, assert.fail), { channel: 'other' });
});

test('RC changes select every affected platform, including shared inputs and both sides of renames', () => {
  for (const [files, expected] of [
    [['tools/mobile/mobile.js'], ['mobile']],
    [['tools/mobile/vendor/jsQR-LICENSE.txt'], ['mobile', 'android']],
    [['tools/android/build.js'], ['android']],
    [['tools/web/console.gd'], ['web', 'mobile']],
    [['tools/web/body.tres'], ['web', 'mobile', 'android']],
    [['tools/web/build.js'], ['web', 'mobile', 'android']],
    [['tools/android/app.java', 'tools/mobile/app.gd', 'tools/mobile/mobile.css'], ['mobile', 'android']],
    [[{ status: 'renamed', filename: 'tools/mobile/icon.png', previous_filename: 'tools/android/icon.png' }],
      ['mobile', 'android']],
    [['docs/NOVA.txt'], ['windows', 'linux', 'macos']],
  ]) {
    const diff = { status: 'ahead', files: files.map(f => typeof f === 'string' ? { filename: f } : f) };
    const jobs = expected.includes('linux') ? [...expected, 'fanren'] : expected;
    checkPlan(plan(tag('v1.2.3-rc.10'), () => diff), 'rc', expected, jobs);
  }
});

test('RC comparisons fail safe for shared, unknown, missing, incomplete and divergent changes', () => {
  const mobile = { filename: 'tools/mobile/app.gd' };
  const changed = { status: 'ahead', files: [mobile] };
  const many = Array.from({ length: 300 }, (_, i) => ({ filename: 'tools/mobile/' + i }));
  for (const diff of [null, {}, { status: 'ahead', files: [] }, { ...changed, status: 'behind' },
    { ...changed, status: 'diverged' }, { ...changed, status: 'identical' }, { ...changed, files: many },
    { ...changed, files: [mobile, {}] }, { ...changed, files: [mobile, null] },
    { ...changed, files: [{ ...mobile, status: 'renamed' }] },
    { ...changed, files: [mobile, { filename: 'scripts/stage.gd' }] },
    { ...changed, files: [{ filename: 'ASSET_LICENSES.md' }] },
    { ...changed, files: [{ ...mobile, status: 'renamed', previous_filename: 'art/image.png' }] },
    { ...changed, files: [{ filename: 'tools/mobile-other/app.gd' }] }]) {
    checkPlan(plan(tag('v1.2.3-rc.1'), () => diff), 'rc', all, [...all, 'fanren']);
  }
  const belowLimit = plan(tag('v1.2.3-rc.1'), () => ({ ...changed, files: many.slice(1) }));
  checkPlan(belowLimit, 'rc', ['mobile'], ['mobile']);
});

test('manual builds select one target, both browsers, tests only, or all with local Android signing', () => {
  const run = target => plan({ ...manual, target }, assert.fail);
  checkPlan(run(), 'manual', all, [...all, 'fanren']);
  checkPlan(run('all'), 'manual', all, [...all, 'fanren']);
  for (const name of all) {
    checkPlan(run(name), 'manual', [name], name === 'linux' ? ['linux', 'fanren'] : [name]);
  }
  checkPlan(run('browsers'), 'manual', ['web', 'mobile'], ['web', 'mobile']);
  checkPlan(run('tests'), 'manual', [], ['windows', 'linux', 'macos', 'fanren']);
  assert.throws(() => run('unknown'), /Unknown build target/);
});

test('manual version checks cannot request builds or deployment', () => {
  const check = { ...manual, target: 'version' };
  assert.deepEqual(plan(check, assert.fail), { channel: 'version' });
  assert.deepEqual(plan({ ...check, versionTag: 'web-v1.0.2' }, assert.fail), { channel: 'version' });
  assert.throws(() => plan({ ...check, redeploy: true }, assert.fail), /Redeploy/);
  assert.throws(() => plan({ ...manual, versionTag: 'v1.0.2' }, assert.fail), /target=version/);
});

test('manual redeployment is exclusive to main and does not request a package matrix', () => {
  const redeploy = { ...manual, redeploy: true };
  assert.deepEqual(plan(redeploy, assert.fail), { channel: 'redeploy' });
  assert.throws(() => plan({ ...redeploy, target: 'mobile' }), /default target/);
  for (const ref of ['refs/heads/dev', 'refs/tags/v1.2.3']) {
    assert.throws(() => plan({ ...redeploy, ref }), /main/);
  }
});
