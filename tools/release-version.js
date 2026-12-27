'use strict';

// This file is also checked out on its own by the job that creates a Release.
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

const maxCode = 2100000000;

function parseTag(tag) {
  if (typeof tag !== 'string') return;
  const match = /^(web-)?v(0|[1-9]\d{0,4})\.(0|[1-9]\d{0,4})\.(0|[1-9]\d{0,4})(?:-rc\.([1-9]\d*))?$/.exec(tag);
  if (!match || (match[1] && match[5])) return;
  const [major, minor, patch] = match.slice(2, 5).map(Number);
  if (Math.max(major, minor, patch) > 65535) return;
  const code = major * 1000000 + minor * 1000 + patch;
  const channel = match[1] ? 'web' : match[5] ? 'rc' : 'stable';
  return { tag, channel, rc: BigInt(match[5] || 0),
    code: minor < 1000 && patch < 1000 && code > 0 && code <= maxCode ? code : null };
}

function classifyTag(tag) {
  return parseTag(tag)?.channel || 'other';
}

// The same ordering and bounds must work for every channel and for Android versionCode.
function releaseCode(tag) {
  const info = parseTag(tag);
  if (info?.channel !== 'stable' || !info.code) throw Error('Invalid Android release version.');
  return info.code;
}

function version(code) {
  return [Math.floor(code / 1000000), Math.floor(code / 1000) % 1000, code % 1000].join('.');
}

function readHistory(repository = '{owner}/{repo}', execute = execFileSync) {
  // Each API page becomes a small JSON array. Never treat a failed or truncated query as empty history.
  function pages(route, fields) {
    const output = execute('gh', ['api', 'repos/' + repository + '/' + route + '?per_page=100',
      '--paginate', '--jq', 'map(' + fields + ') | @json'], {
      cwd: path.resolve(__dirname, '..'), encoding: 'utf8', timeout: 60000, maxBuffer: 16 * 1024 * 1024,
    });
    return output.trim().split(/\r?\n/).flatMap(line => {
      const page = JSON.parse(line);
      if (!Array.isArray(page)) throw Error('Invalid API page');
      return page;
    });
  }
  try {
    const tags = pages('tags', '.name');
    const releases = pages('releases', '{tag:.tag_name,draft:.draft}');
    if (tags.some(tag => typeof tag !== 'string' || !tag) ||
        releases.some(r => typeof r?.tag !== 'string' || !r.tag || typeof r.draft !== 'boolean')) {
      throw Error('Missing tag or release fields');
    }
    return { tags, releases };
  } catch (error) {
    throw Error('无法读取完整的 GitHub 标签和 Release 记录，请检查网络及 gh auth status。', { cause: error });
  }
}

function review({ tags, releases }, tag, triggered = false) {
  const occupied = new Map();
  const candidates = new Map();
  let highest;
  function record(name, published) {
    const item = parseTag(name);
    if (!item?.code) return;
    if (item.rc) {
      if (item.rc > (candidates.get(item.code)?.rc || 0n)) candidates.set(item.code, item);
    } else {
      occupied.set(item.code, name);
      if (published && item.code > (highest?.code || 0)) highest = item;
    }
  }
  // Exclude only the ref that started this run. An existing Release always counts, even on reruns.
  for (const name of tags) if (!triggered || name !== tag) record(name, false);
  for (const release of releases) record(release.tag, !release.draft);

  const floor = highest?.code || 0;
  const lines = [highest ? '当前最高已发布版本为 ' + highest.tag + '。' : '目前还没有已发布的正式版或网页版。'];
  function suggest(after) {
    let next = after + 1;
    while (occupied.has(next)) next++;
    if (next > maxCode) return '已达 Android 版本码上限，暂无可用版本号。';
    const number = version(next);
    return '下一可用版本为 ' + number + '，可选 v' + number + ' 或 web-v' + number + '，两者只选一个。';
  }
  const item = parseTag(tag);
  let error;
  if (tag !== undefined) {
    if (!item) error = '标签格式错误，请使用 vX.Y.Z、web-vX.Y.Z 或 vX.Y.Z-rc.N。';
    else if (!item.code) error = '版本超出 Android 范围，版本须在 0.0.1 到 2100.0.0 之间，次版本和修订号均不得超过 999。';
    else if (occupied.has(item.code)) error = tag + ' 的版本号已被 ' + occupied.get(item.code) + ' 使用。';
    else if (item.code <= floor) error = tag + ' 低于已发布版本 ' + highest.tag + '，不能回退。';
    else if (item.rc && candidates.get(item.code)?.rc >= item.rc) {
      const last = candidates.get(item.code);
      error = tag + ' 的候选序号必须高于 ' + last.tag + '，可用 v' + version(item.code) + '-rc.' + (last.rc + 1n) + '。';
    }
  }
  if (error) lines.push(error);
  else if (item) {
    lines.push(tag + ' 通过版本检查。');
    if (item.rc) {
      const base = 'v' + version(item.code);
      lines.push('发布后可继续 ' + base + '-rc.' + (item.rc + 1n) + ' 或转为正式版 ' + base + '。');
    } else {
      lines.push('本次发布成功后，' + suggest(item.code));
    }
  }
  if (!item || error || item.rc) lines.push(suggest(floor));
  return { ok: !error, message: lines.join('\n') };
}

function run(tag, { triggered, repository, summary } = {}) {
  const result = review(readHistory(repository), tag, triggered);
  if (summary) fs.appendFileSync(summary, '### 统一版本检查\n\n' + result.message.replaceAll('\n', '\n\n') + '\n');
  if (!result.ok) throw Error(result.message);
  console.log(result.message);
}

if (require.main === module) {
  const env = process.env;
  const triggered = env.GITHUB_EVENT_NAME === 'push';
  try {
    if (triggered && (!env.GITHUB_REF_NAME || env.GITHUB_REF !== 'refs/tags/' + env.GITHUB_REF_NAME)) {
      throw Error('Expected the triggering release tag.');
    }
    run(triggered ? env.GITHUB_REF_NAME : env.VERSION_TAG || undefined, {
      triggered, repository: env.GITHUB_REPOSITORY, summary: env.GITHUB_STEP_SUMMARY,
    });
  } catch (error) {
    console.error('::error::' + error.message.replaceAll('\n', ' '));
    process.exitCode = 1;
  }
}

module.exports = { classifyTag, releaseCode, readHistory, review, run };
