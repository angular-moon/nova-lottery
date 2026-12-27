'use strict';

const http = require('node:http');
const fs = require('node:fs');
const os = require('node:os');
const net = require('node:net');
const path = require('node:path');
const { timingSafeEqual } = require('node:crypto');
const site = fs.existsSync(path.join(__dirname, 'index.html')) ? __dirname :
  path.join(__dirname, '..', '..', 'build', 'NOVA-Web');
const types = { html: 'text/html; charset=utf-8', js: 'text/javascript; charset=utf-8',
  wasm: 'application/wasm', png: 'image/png', pck: 'application/octet-stream', svg: 'image/svg+xml',
  txt: 'text/plain; charset=utf-8', md: 'text/plain; charset=utf-8' };

const maxPayload = 2 * 1024 * 1024;
// Portable rosters store zero-based IDs, 0–47 for NOVA and 48–106 for Fanren.
const firstFanren = 48;
const validActor = actor => Number.isInteger(actor) && actor >= 0 && actor <= 106;
const lifetime = 120_000;
const codePattern = /^[A-Za-z0-9_-]{12}$/;
const jsonType = 'application/json; charset=utf-8';
const headers = {
  'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY', 'Referrer-Policy': 'no-referrer',
  'Content-Security-Policy': "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
};

const isPrivate = ip => net.isIPv4(ip) && /^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(ip);

function addresses() {
  const local = Object.values(os.networkInterfaces()).flat().filter(item =>
    item && !item.internal && item.family === 'IPv4' && isPrivate(item.address));
  return [...new Set(local.map(item => item.address))];
}

function header(req, name) {
  const values = req.headersDistinct[name];
  return values?.length === 1 ? values[0] : '';
}

function send(res, status, body, type = jsonType) {
  const text = typeof body === 'string' ? body : JSON.stringify(body);
  res.writeHead(status, { ...headers, 'Content-Type': type, 'Content-Length': Buffer.byteLength(text) });
  res.end(text);
}
const fail = (res, status, issue) => send(res, status, { issue });

// Only a single portable list can leave this machine, never a full event.
function validRoster(payload) {
  const field = (value, max) => typeof value === 'string' && value.length <= 2 * max && [...value].length <= max &&
    !/[\x00-\x1f]/.test(value) && value.trim() === value;
  if (typeof payload !== 'string' || Buffer.byteLength(payload) > maxPayload) return false;
  let packet;
  try { packet = JSON.parse(payload); } catch { return false; }
  if (packet?.format !== 'nova-rosters' || packet.version !== 2 || Object.keys(packet).length !== 3 ||
      !Array.isArray(packet.rosters) || packet.rosters.length !== 1) return false;
  const item = packet.rosters[0];
  if (!item?.title || !field(item.title, 32) || Object.keys(item).length !== 2 ||
      !Array.isArray(item.people) || !item.people.length || item.people.length > 1024) return false;
  const codes = new Set();
  for (const person of item.people) {
    if (!person?.code || !person.title) return false;
    const alternate = Object.hasOwn(person, 'other_actor');
    if (Object.keys(person).length !== (alternate ? 6 : 5) ||
        !field(person.code, 64) || codes.has(person.code) || !field(person.title, 64) ||
        !Array.isArray(person.tags) || person.tags.length > 64 ||
        person.tags.some(tag => !tag || !field(tag, 128) || /[,，、;；]/.test(tag)) ||
        new Set(person.tags).size !== person.tags.length || !field(person.tags.join('、'), 128) ||
        !['', '男', '女'].includes(person.sex) ||
        !validActor(person.actor)) return false;
    if (alternate && (!validActor(person.other_actor) ||
        (person.actor < firstFanren) === (person.other_actor < firstFanren))) return false;
    codes.add(person.code);
  }
  return true;
}

function sharing(owner) {
  const used = new Set();
  let active;
  function stop(session) {
    if (!session || active !== session) return;
    active = null;
    session.payload = null;
    clearTimeout(session.timer);
    // Stop accepting connections without aborting an in-flight response.
    if (session.server.listening) session.server.close();
  }
  owner.on('close', () => stop(active));

  function receive(session, req, res) {
    res.setHeader('Connection', 'close');
    if (!owner.listening || active !== session || Date.now() >= session.deadline) {
      stop(session);
      return fail(res, 410, '二维码已失效');
    }
    const remote = req.socket.remoteAddress;
    if ((!isPrivate(remote) && remote !== '127.0.0.1') || header(req, 'host') !== session.host) {
      return fail(res, 403, '地址不匹配');
    }
    if (req.headers['transfer-encoding'] || Number(req.headers['content-length'] || 0) !== 0) {
      return fail(res, 400, '扫码接收请求无需正文');
    }
    if (req.method === 'GET' && req.url === '/') return send(res, 200, session.page, 'text/html; charset=utf-8');
    if (req.url !== '/roster') return fail(res, 404, '无此页面');
    const origin = header(req, 'origin');
    if (origin === session.mobile) {
      const preflight = req.method === 'OPTIONS' && header(req, 'access-control-request-method') === 'POST' &&
        header(req, 'access-control-request-headers').toLowerCase() === 'x-nova-key';
      if (!preflight && req.method !== 'POST') return fail(res, 403, '请从扫码页面接收名单');
      res.setHeader('Access-Control-Allow-Origin', origin);
      res.setHeader('Vary', 'Origin');
      if (preflight) {
        res.writeHead(204, { ...headers, 'Access-Control-Allow-Methods': 'POST',
          'Access-Control-Allow-Headers': 'X-Nova-Key' }).end();
        return;
      }
    } else if (origin !== 'http://' + session.host) return fail(res, 403, '请从扫码页面接收名单');
    const key = header(req, 'x-nova-key');
    if (req.method !== 'POST' || !codePattern.test(key) || !timingSafeEqual(Buffer.from(key), Buffer.from(session.code))) {
      return fail(res, 403, '二维码无效');
    }
    const payload = session.payload;
    stop(session);
    send(res, 200, payload);
  }

  function start(res, { ip, code, payload }) {
    if (active || used.has(code)) return fail(res, 409, '请先结束当前分享并使用新二维码');
    if (!addresses().includes(ip)) return fail(res, 400, '请选择本机的局域网地址');
    if (!validRoster(payload)) return fail(res, 400, '请分享一份有效的 NOVA 名单，大小不超过 2 MB');
    let page;
    try {
      const file = path.join(site, 'roster-page.html');
      if (fs.lstatSync(file).isFile()) page = fs.readFileSync(file, 'utf8');
    } catch { /* Older builds can still serve the desk. */ }
    if (!page) return fail(res, 503, '缺少扫码接收页，请重新构建网页版');
    const session = { code, payload, page, mobile: 'http://' + ip + ':8766' };
    active = session;
    used.add(code);
    const server = session.server = http.createServer({ headersTimeout: 5000, requestTimeout: 10000, maxHeaderSize: 8192 },
      (req, reply) => receive(session, req, reply));
    server.maxConnections = 8;
    server.setTimeout(10000);
    server.on('error', () => {
      stop(session);
      if (!res.headersSent) fail(res, 503, '无法开启分享，请检查网络地址和端口');
    });
    server.listen(0, ip, () => {
      if (active !== session || !owner.listening || res.destroyed) {
        server.close();
        stop(session);
        return fail(res, 409, '分享已取消');
      }
      session.host = ip + ':' + server.address().port;
      session.deadline = Date.now() + lifetime;
      session.timer = setTimeout(() => stop(session), lifetime).unref();
      send(res, 200, { url: 'http://' + session.host + '/' });
    });
  }

  return function control(req, res) {
    const host = '127.0.0.1:' + owner.address()?.port;
    if (!owner.listening || req.method !== 'POST' || header(req, 'host') !== host ||
        header(req, 'origin') !== 'http://' + host || header(req, 'x-nova-share') !== '1') {
      return fail(res, 403, '请从本机 NOVA 网页操作');
    }
    if (!['/share/addresses', '/share/start', '/share/status', '/share/stop'].includes(req.url)) {
      return fail(res, 404, '无此操作');
    }
    if (!/^application\/json(?:;\s*charset=utf-8)?$/i.test(header(req, 'content-type'))) {
      return fail(res, 415, '请选择 JSON 格式');
    }
    // The inner JSON string may have every quote or backslash escaped.
    const limit = req.url === '/share/start' ? 2 * maxPayload + 1024 : 1024;
    if (Number(req.headers['content-length']) > limit) return fail(res, 413, '请求过大');
    const chunks = [];
    let size = 0;
    req.on('data', chunk => {
      size += chunk.length;
      if (size <= limit) chunks.push(chunk);
      else if (!res.headersSent) fail(res, 413, '请求过大');
    });
    req.on('end', () => {
      if (res.headersSent || res.destroyed) return;
      if (!owner.listening) return fail(res, 503, '服务已关闭');
      let body;
      try {
        body = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(Buffer.concat(chunks)));
      } catch { return fail(res, 400, '请求格式有误'); }
      if (!body || typeof body !== 'object' || Array.isArray(body)) return fail(res, 400, '请求格式有误');
      if (req.url === '/share/addresses') return send(res, 200, { addresses: addresses() });
      if (typeof body.code !== 'string' || !codePattern.test(body.code)) return fail(res, 400, '二维码格式有误');
      if (req.url === '/share/start') return start(res, body);
      if (active && Date.now() >= active.deadline) stop(active);
      const matches = active?.code === body.code;
      if (req.url === '/share/status') return send(res, 200, { active: matches });
      if (!matches) return fail(res, 409, '当前分享已结束或已更换');
      stop(active);
      send(res, 200, {});
    });
  };
}

function serve(port = 8765) {
  if (!fs.existsSync(path.join(site, 'index.html'))) throw Error('Run node nova.js build web first.');
  const server = http.createServer((req, res) => {
    if (req.url.startsWith('/share/')) return control(req, res);
    const url = req.url.split('?')[0];
    const name = url === '/' ? 'index.html' : url.slice(1);
    const file = path.join(site, name);
    if (req.headers.host !== '127.0.0.1:' + server.address()?.port || !['GET', 'HEAD'].includes(req.method) ||
        !/^(index\.(?:html|js|pck|wasm|png|icon\.png|apple-touch-icon\.png|audio(?:\.position)?\.worklet\.js)|nova-browser\.js|LICENSE|(?:ASSET_LICENSES|THIRD_PARTY_NOTICES)\.md|(?:GODOT_NOTICES|NotoSansSC-OFL)\.txt)$/.test(name) ||
        !fs.lstatSync(file, { throwIfNoEntry: false })?.isFile()) {
      res.writeHead(404).end();
      return;
    }
    res.writeHead(200, {
      'Content-Type': types[path.extname(name).slice(1)] || types.txt,
      'Content-Length': fs.statSync(file).size,
      'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
      'X-Frame-Options': 'DENY',
    });
    if (req.method === 'HEAD') return res.end();
    fs.createReadStream(file).on('error', () => res.destroy()).pipe(res);
  });
  const control = sharing(server);
  return server.listen(port, '127.0.0.1', () => {
    console.log('NOVA Web  http://127.0.0.1:' + server.address().port + '/');
  });
}
if (require.main === module) {
  if (process.platform === 'win32' && process.cwd() === site) process.chdir(path.dirname(site));
  serve().on('error', err => {
    if (err.code !== 'EADDRINUSE') throw err;
    console.error('Port 8765 is in use. Check the existing NOVA Web window at http://127.0.0.1:8765/');
    process.exitCode = 1;
  });
}
module.exports = { serve };
