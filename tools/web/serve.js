'use strict';

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const site = fs.existsSync(path.join(__dirname, 'index.html')) ? __dirname :
  path.join(__dirname, '..', '..', 'build', 'NOVA-Web');
const types = { html: 'text/html; charset=utf-8', js: 'text/javascript; charset=utf-8',
  wasm: 'application/wasm', png: 'image/png', pck: 'application/octet-stream', svg: 'image/svg+xml',
  txt: 'text/plain; charset=utf-8', md: 'text/plain; charset=utf-8' };

function serve(port = 8765) {
  if (!fs.existsSync(path.join(site, 'index.html'))) throw Error('Run node nova.js build web first.');
  const server = http.createServer((req, res) => {
    const url = req.url.split('?')[0];
    const name = url === '/' ? 'index.html' : url.slice(1);
    const file = path.join(site, name);
    if (req.headers.host !== '127.0.0.1:' + server.address().port || !['GET', 'HEAD'].includes(req.method) ||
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
