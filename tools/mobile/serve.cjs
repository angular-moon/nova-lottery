'use strict';

const fs = require('node:fs');
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const site = fs.existsSync(path.join(__dirname,'index.pck')) ? __dirname :
  path.join(__dirname, '..', '..', 'build', 'NOVA-Mobile');
const files = new Set(['index.html','index.js','index.wasm','index.pck','index.icon.png','index.png',
  'index.audio.worklet.js','index.audio.position.worklet.js','index.apple-touch-icon.png','mobile.js','mobile.css','storage.js',
  'jsQR.js','jsQR-LICENSE.txt','NotoSansSC-OFL.txt','GODOT_NOTICES.txt','LICENSE','THIRD_PARTY_NOTICES.md','ASSET_LICENSES.md']);
const types = {html:'text/html; charset=utf-8', js:'text/javascript; charset=utf-8',css:'text/css; charset=utf-8',
  wasm:'application/wasm', pck:'application/octet-stream', png:'image/png'};
const addresses = () => Object.values(os.networkInterfaces()).flat().filter(item =>
  item.family === 'IPv4' && /^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(item.address)).map(x => x.address);

function serve(port = 8766, host = '127.0.0.1') {
  if (!fs.existsSync(path.join(site,'index.pck'))) throw Error('Run node nova.js build mobile first.');
  const local = host === '127.0.0.1';
  if (!local && !addresses().includes(host)) throw Error('Choose a local private IPv4: ' + addresses().join(', '));
  const base = local ? '/' : '/' + crypto.randomBytes(12).toString('base64url') + '/';
  const server = http.createServer((req,res) => {
    const url = req.url.split('?')[0];
    const name = url.slice(base.length) || 'index.html';
    if (!url.startsWith(base) || req.headers.host !== host + ':' + server.address().port ||
        !['GET','HEAD'].includes(req.method) || !files.has(name)) return res.writeHead(404).end();
    const file = path.join(site,name);
    const stat = fs.lstatSync(file,{throwIfNoEntry:false});
    if (!stat?.isFile()) return res.writeHead(404).end();
    res.writeHead(200, {
      'Content-Type':types[path.extname(name).slice(1)] || 'text/plain; charset=utf-8',
      'Content-Length':stat.size, 'Cache-Control':'private, no-cache', 'Referrer-Policy':'no-referrer',
      'X-Content-Type-Options':'nosniff', 'X-Frame-Options':'DENY',
    });
    if (req.method==='HEAD') return res.end();
    fs.createReadStream(file).on('error',()=>res.destroy()).pipe(res);
  });
  return server.listen(port,host,() => console.log('http://' + host + ':' + server.address().port + base));
}
if (require.main === module) {
  // A Windows process in the output directory prevents an atomic rebuild.
  if (process.platform === 'win32' && process.cwd() === site) process.chdir(path.dirname(site));
  if (process.argv[2]==='--addresses') console.log(addresses().join('\n'));
  else {
    const server = serve(8766,process.argv[2] || process.env.NOVA_IP || '127.0.0.1');
    if(process.argv.includes('--preview')) setTimeout(()=>server.close(),2*60*60*1000).unref();
  }
}
module.exports={serve,addresses};
