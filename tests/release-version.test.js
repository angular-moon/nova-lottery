'use strict';

const assert = require('node:assert/strict');
const { test } = require('node:test');
const { readHistory, review } = require('../tools/release-version');

function history(published = [], pending = [], drafts = []) {
  return {
    tags: [...published, ...pending],
    releases: [...published.map(tag => ({ tag, draft: false })), ...drafts.map(tag => ({ tag, draft: true }))],
  };
}

const current = history(['web-v1.0.1', 'v1.0.0']);

test('the two channels have a single numeric floor and only one can use each number', () => {
  const hint = review(current);
  assert.equal(hint.ok, true);
  assert.match(hint.message, /web-v1\.0\.1.*\n.*v1\.0\.2 .*web-v1\.0\.2/);
  for (const tag of ['v1.0.1', 'web-v1.0.1', 'web-v1.0.0', 'v1.0.0', 'v1.0.1-rc.1']) {
    const result = review(current, tag);
    assert.equal(result.ok, false, tag);
    assert.match(result.message, /已被 .* 使用.*\n.*1\.0\.2/);
  }
  for (const tag of ['v1.0.2', 'web-v1.0.2']) {
    const result = review(current, tag);
    assert.equal(result.ok, true);
    assert.match(result.message, /发布成功后.*1\.0\.3/);
  }
});

test('ordering is numeric, independent of API order, and permits forward jumps only', () => {
  const data = history(['other', 'v1.2.10', 'v1.2.9', 'web-v1.2.01', 'v1.2.11-beta.1']);
  for (const tag of ['v1.2.8', 'web-v1.2.8', 'v1.2.8-rc.1']) {
    const result = review(data, tag);
    assert.equal(result.ok, false);
    assert.match(result.message, /不能回退.*\n.*1\.2\.11/);
  }
  for (const tag of ['v1.10.0', 'web-v2.0.0', 'v2.0.0-rc.1']) assert.equal(review(data, tag).ok, true);
});

test('a trigger exempts its own ref only, never another channel, a draft or a previous Release', () => {
  const pending = history(['web-v1.0.1'], ['v1.0.2']);
  assert.equal(review(pending, 'v1.0.2').ok, false);
  assert.equal(review(pending, 'v1.0.2', true).ok, true);
  assert.equal(review(pending, 'web-v1.0.2', true).ok, false);
  pending.tags.push('web-v1.0.2');
  assert.equal(review(pending, 'v1.0.2', true).ok, false);
  assert.equal(review(history([], ['v1.0.2'], ['v1.0.2']), 'v1.0.2', true).ok, false);
  assert.equal(review(current, 'web-v1.0.1', true).ok, false);
  assert.equal(review({ ...current, tags: [] }, 'v1.0.1', true).ok, false);
});

test('an intervening publication invalidates the earlier check before the Release is created', () => {
  const data = history(['v1.0.0'], ['v1.0.1']);
  assert.equal(review(data, 'v1.0.1', true).ok, true);
  data.releases.push({ tag: 'web-v1.0.2', draft: false });
  assert.equal(review(data, 'v1.0.1', true).ok, false);
});

test('reservations skip occupied numbers without letting a stray future tag raise the floor', () => {
  const data = history(['v1.0.0'], ['web-v1.0.1', 'v2.0.0', 'v1.0.1000'], ['v1.0.2']);
  assert.match(review(data).message, /v1\.0\.3 .*web-v1\.0\.3/);
  assert.equal(review(data, 'v1.0.3').ok, true);
  assert.equal(review(data, 'web-v1.0.2').ok, false);
  assert.equal(review(data, 'v1.1.0').ok, true);
});

test('RC numbers advance per base without consuming a final version or preventing hotfixes', () => {
  const data = history(['v1.0.0', 'v1.1.0-rc.9'], ['v1.1.0-rc.10']);
  assert.match(review(data).message, /v1\.0\.1/);
  for (const tag of ['v1.1.0-rc.1', 'v1.1.0-rc.9', 'v1.1.0-rc.10']) {
    const result = review(data, tag);
    assert.equal(result.ok, false);
    assert.match(result.message, /v1\.1\.0-rc\.11/);
  }
  for (const tag of ['v1.1.0-rc.11', 'v1.1.0', 'web-v1.0.1', 'v1.0.2-rc.1']) {
    assert.equal(review(data, tag).ok, true, tag);
  }
  assert.equal(review(data, 'v1.1.0-rc.10', true).ok, true);
  assert.equal(review(data, 'v1.1.0-rc.9', true).ok, false);
  const large = history(['v1.1.0-rc.9007199254740992']);
  assert.equal(review(large, 'v1.1.0-rc.9007199254740993').ok, true);
});

test('invalid versions fail with a usable suggestion, including Android limits and rollover', () => {
  for (const tag of ['V1.2.3', 'v01.0.2', 'v0.0.0', 'web-v1.2.1000', 'v1.1000.2', 'web-v2100.0.1',
    'web-v1.0.2-rc.1', 'v1.0.2-rc.0', 'v1.0.2-rc.01', 'v1.0.2\n::warning::unexpected']) {
    const result = review(current, tag);
    assert.equal(result.ok, false, tag);
    assert.match(result.message, /下一可用版本为 1\.0\.2/);
    assert.doesNotMatch(result.message, /::warning::/);
  }
  assert.match(review(history()).message, /v0\.0\.1/);
  assert.match(review(history(['web-v1.2.999'])).message, /v1\.3\.0/);
  assert.match(review(history(['v1.999.999'])).message, /v2\.0\.0/);
  assert.match(review(history(['v2100.0.0'])).message, /上限/);
});

test('GitHub history includes every page, fails closed and never uses releases/latest', () => {
  const calls = [];
  const result = readHistory('owner/project', (cmd, args) => {
    assert.equal(cmd, 'gh');
    assert.ok(args.includes('--paginate'));
    calls.push(args[1]);
    return args[1].includes('/tags?') ? '["v1.0.0"]\r\n["v1.0.2"]\r\n' :
      '[{"draft":false,"tag":"v1.0.0"}]\n[{"draft":false,"tag":"web-v1.0.1"}]\n';
  });
  assert.deepEqual(calls, ['repos/owner/project/tags?per_page=100', 'repos/owner/project/releases?per_page=100']);
  assert.match(review(result).message, /v1\.0\.3/);
  assert.deepEqual(readHistory('owner/project', () => '[]\n'), history());
  for (const invalid of ['', '{}', '[]\npartial', '[null]', '[{"tag":"v1.2.3"}]']) {
    assert.throws(() => readHistory('owner/project', (_, args) =>
      args[1].includes('/tags?') ? '[]' : invalid), /GitHub/);
  }
  assert.throws(() => readHistory('owner/project', () => { throw Error('offline'); }), /GitHub/);
});
