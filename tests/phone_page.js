'use strict';

// Run the embedded remote page with the same browser tools as the mobile smoke test.
const assert = require('node:assert/strict');
const { once } = require('node:events');
const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');
const { test } = require('node:test');
const { root, temp } = require('../tools/godot');
const browsers = path.join(temp, 'mobile-test/browsers');
if (fs.existsSync(browsers)) process.env.PLAYWRIGHT_BROWSERS_PATH ||= browsers;
const pw = require(require.resolve('playwright-core', { paths: [__dirname, path.join(temp, 'web-pc')] }));
const html = fs.readFileSync(path.join(root, 'scripts/phone_page.gd'), 'utf8').match(/return r"""([\s\S]*?)"""/)[1];

for (const [engine, device] of [['chromium', 'Pixel 7'], ['webkit', 'iPhone 15']]) {
  test(engine + ' retains pairing while waiting for the next stage', async t => {
    const key = '0123456789';
    const commands = [];
    const stage = { phase: 'idle', revision: '1-0', projected: true, can_exit: true, available: true };
    let state = stage;
    const server = http.createServer(async (req, res) => {
      res.setHeader('Cache-Control', 'no-store');
      res.setHeader('Referrer-Policy', 'no-referrer');
      if (req.url === '/') return res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' }).end(html);
      if (req.headers['x-nova-key'] !== key) return res.writeHead(401).end();
      if (req.headers.origin !== undefined && req.headers.origin !== origin) return res.writeHead(403).end();
      if (req.url === '/command') {
        let body = '';
        for await (const chunk of req) body += chunk;
        const command = JSON.parse(body);
        commands.push(command);
        if (command.action === 'console') state = { phase: 'paused', revision: '2' };
        if (command.action === 'start') state = { phase: 'spin', revision: '3-1' };
      }
      res.writeHead(200, { 'Content-Type': 'application/json' }).end(JSON.stringify(state));
    });
    server.listen(0, '127.0.0.1');
    await once(server, 'listening');
    t.after(() => server.close());
    const origin = 'http://127.0.0.1:' + server.address().port;
    const browser = await pw[engine].launch(engine === 'chromium' ? { channel: 'chrome' } : {});
    t.after(() => browser.close());
    const page = await browser.newPage(pw.devices[device]);
    page.setDefaultTimeout(15000);
    page.on('dialog', dialog => dialog.accept());
    await page.goto(origin + '/#' + key);
    await page.locator('#console').tap();
    await page.locator('#prize').filter({ hasText: '等待舞台' }).waitFor();
    assert.equal(await page.locator('#link').textContent(), '已连接');
    assert.equal(await page.locator('#deck button:enabled, #console:enabled').count(), 0);
    assert.equal(await page.locator('#forget').isVisible(), true);

    state = { ...stage, revision: '3-0' };
    await page.locator('#draw').tap();
    await page.locator('#cancel').waitFor();
    assert.deepEqual(commands, [{ action: 'console', revision: '1-0' }, { action: 'start', revision: '3-0' }]);
    await page.locator('#forget').tap();
    assert.equal(await page.locator('#setup').isVisible(), true);
  });
}
