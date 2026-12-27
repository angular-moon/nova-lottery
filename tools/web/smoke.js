'use strict';

// Optional local end-to-end test, isolated browser profile, loopback only.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const { once } = require('node:events');
const { temp, build } = require('../godot');
const { chromium } = require(require.resolve('playwright-core', {paths: [__dirname, path.join(temp, 'web-pc')]}));

async function run(channel) {
  const { serve } = require(path.resolve(process.env.NOVA_TEST_BUILD || build, 'NOVA-Web', 'serve.cjs'));
  const server = serve(0);
  await once(server, 'listening');
  let browser;
  try {
    browser = await chromium.launch({ channel, headless: true, args: ['--enable-gpu'] });
    const scale = process.env.GITHUB_ACTIONS ? 3 : 1.5;
    const context = await browser.newContext({ viewport: {width:1920/scale, height:1080/scale}, acceptDownloads: true });
    const page = await context.newPage();
    const out = path.join(temp, 'web-pc', channel);
    fs.mkdirSync(out, { recursive: true });
    const errors = [];
    page.on('console', msg => {
      if (msg.type() === 'error') errors.push(msg.text());
      if (errors.length < 12) console.log(msg.type(), msg.text().slice(0,250));
    });
    page.on('pageerror', error => errors.push(error.message));
    // Software WebGL can spend several seconds compiling a single frame.
    // Wait for both wall time and enough rendered frames for the engine to advance.
    const wait = (ms, frames = 2) => Promise.all([
      page.waitForTimeout(ms),
      page.evaluate(async count => {
        for (let i = 0; i < count; i++) await new Promise(requestAnimationFrame);
      }, frames),
    ]);
    const hasRevision = (revision, roster=false) => page.evaluate(async ([n, library]) => {
      const request = indexedDB.open('/userfs');
      const db = await new Promise((resolve, reject) => {
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error);
      });
      try {
        const keys = db.transaction('FILE_DATA').objectStore('FILE_DATA').getAllKeys();
        return await new Promise((resolve, reject) => {
          keys.onsuccess = () => resolve(keys.result.some(key =>
            key.includes('/rosters/')===library && key.endsWith('.nova/' + String(n).padStart(10, '0') + '/event.bin')));
          keys.onerror = () => reject(keys.error);
        });
      } finally { db.close(); }
    }, [revision, roster]);
    async function saved(revision, roster=false) {
      // waitForFunction treats a pending Promise as truthy. Poll the resolved
      // IndexedDB read so reloading cannot race an in-flight IDBFS sync.
      const deadline = Date.now() + 45000;
      while (!await hasRevision(revision, roster)) {
        if (Date.now() >= deadline) throw Error('Missing saved revision ' + revision);
        await page.waitForTimeout(200);
      }
      console.log(roster?'Saved roster revision':'Saved event revision', revision, Date.now() - start);
    }
    const shot = async name => {
      await page.screenshot({path:path.join(out, name + '.jpg'), quality:95});
      console.log(name, Date.now() - start);
    };
    const click = (x,y) => page.mouse.click(x/scale,y/scale,{delay:80});
    const key = k => page.keyboard.press(k,{delay:80});
    const start = Date.now();
    async function ready() {
      await page.locator('#status').waitFor({ state: 'detached', timeout: 40000 });
      await wait(2100);
      assert.equal(await page.evaluate(() => window.NOVAWeb.writable), true);
    }
    const download = async (x,y,name,ext='.csv') => {
      const [file] = await Promise.all([page.waitForEvent('download',{timeout:30000}),click(x,y)]);
      assert.ok(file.suggestedFilename().endsWith(ext));
      const target = path.join(out, name + ext);
      await file.saveAs(target);
      return fs.readFileSync(target,'utf8');
    };
    await page.goto('http://127.0.0.1:' + server.address().port + '/');
    await ready();
    await shot('home');
    const duplicate = await context.newPage();
    await duplicate.goto(page.url(), {waitUntil:'domcontentloaded'});
    await duplicate.locator('dialog[open]').waitFor({ timeout:5000 });
    assert.equal(await duplicate.evaluate(() => window.NOVAWeb.writable), false);
    await duplicate.close();
    await page.bringToFront();
    await wait(350);
    await click(1200,76); await wait(420); await shot('settings'); await click(1710,74); await wait(400);
    const fanren = process.env.NOVA_TEST_THEME === 'fanren';
    const selectFanren = async () => {
      await click(1450,194); await wait(360); await click(1230,563); await wait(420);
    };
    if (fanren) await selectFanren();
    await click(260,735); await wait(420); await shot('empty-library');
    const template = await download(810,390,'sample');
    if (fanren) assert.match(template, /男,49/);
    assert.match(template, /编号,姓名,标签/);
    await click(1370,390);
    const codes = ['','0001','0001','0003'];
    const rows = Array.from({length:24},(_,i) => [codes[i] ?? (1000+i), '参与者'+(i+1), i%2 ? '星河组、志愿者' : '晨曦组','',fanren && i===0 ? '107' : ''].join(','));
    const csv = [template.split('\n')[0].trim(), ...rows].join('\n');
    await wait(800);
    await click(495,735); await wait(420);
    await page.keyboard.type('Manual'); await wait(300);
    await click(1210,795); await wait(450); await shot('manual');
    await click(586,553); await wait(400); await shot('edit');
    await click(650,795); await wait(380);
    await click(1180,690); await wait(420);
    await click(260,735); await wait(420);
    const [chooser] = await Promise.all([page.waitForEvent('filechooser',{timeout:8000}),click(1010,390)])
      .catch(async error => {await shot('picker-error');throw error;});
    assert.equal(await chooser.element().getAttribute('accept'),'.xlsx,.csv,.json');
    await chooser.setFiles(process.argv[3] || {name:'Guests.csv',mimeType:'text/csv',buffer:Buffer.from(csv)});
    await wait(900); await shot('csv-preview');
    assert.equal(await hasRevision(1,true),false,'Preview must not write to the library');
    await click(920,710); await wait(700); await shot('import');
    await saved(1,true);
    await click(550,310); await wait(420);
    await click(1180,690); await wait(420); await click(1180,690);
    await saved(2,true);
    assert.equal(await hasRevision(1),false,'Saving a roster must not create an event');
    await page.reload(); await ready();
    if (fanren) await selectFanren();
    await click(260,735); await wait(480); await shot('library');
    await click(1125,550); await wait(420);
    const file = await download(710,623,'roster','.json');
    const transfer = JSON.parse(file);
    assert.equal(transfer.format,'nova-rosters');
    assert.equal(transfer.version,2);
    if (!process.argv[3]) {
      assert.deepEqual(transfer.rosters[0].people[1].tags,['星河组','志愿者']);
      assert.deepEqual(transfer.rosters[0].people.slice(0,4).map(p=>p.code),['0002','0001','0004','0003']);
    }
    assert.equal(transfer.rosters.length,1);
    if (!process.argv[3]) assert.equal(transfer.rosters[0].title,'Guests');
    assert.ok(transfer.rosters[0].people.length);
    if (fanren && !process.argv[3]) assert.equal(transfer.rosters[0].people[0].actor,106);
    await wait(450);
    const [picker] = await Promise.all([page.waitForEvent('filechooser',{timeout:8000}),click(1010,390)]);
    await picker.setFiles({name:'跨设备名单.json',mimeType:'application/json',buffer:Buffer.from(file)});
    await wait(900); await shot('preview-import');
    await click(1180,690); await wait(850); await shot('imported');
    await click(1190,390); await wait(400);
    const bundle = JSON.parse(await download(710,623,'library','.json'));
    assert.equal(bundle.rosters.length,2);
    assert.equal(new Set(bundle.rosters.map(r=>r.title)).size,2);
    for (const item of bundle.rosters) assert.deepEqual(item.people,transfer.rosters[0].people);
    assert.equal(await hasRevision(1),false,'Transferring rosters must not create an event');
    await wait(450); await click(1190,390); await wait(420);
    await download(710,521,'library','.xlsx'); await wait(500);
    const book = fs.readFileSync(path.join(out,'library.xlsx'));
    assert.equal(book.subarray(0,2).toString(),'PK');
    const [excelPicker] = await Promise.all([page.waitForEvent('filechooser',{timeout:8000}),click(1010,390)]);
    await excelPicker.setFiles(path.join(out,'library.xlsx'));
    await wait(1000); await shot('excel-preview');
    await click(1180,690); await wait(800);
    await click(1190,296); await wait(450);
    const restored = JSON.parse(await download(710,623,'restored','.json'));
    assert.equal(restored.rosters.length,4);
    for (const item of restored.rosters) assert.deepEqual(item.people,transfer.rosters[0].people);
    await wait(500); await click(1000,455); await wait(520); await shot('loaded');
    await click(1600,904); await wait(420); await shot('check');
    await click(1174,692); await saved(1); await wait(7000, 12); await shot('formal');
    if (fanren) {
      await key('g'); await wait(1000); await shot('gallery'); await key('Escape'); await wait(400);
    }
    await key('Space'); await wait(1900, 9); await shot('spin'); await key('Space');
    await saved(2);
    // On Chrome, reload during the reveal to test recovery of an interrupted draw.
    await wait(channel === 'chrome' ? 800 : 6800); await shot('locked');
    await page.reload(); await ready();
    assert.ok(await hasRevision(2), 'Locked round must survive navigation');
    await shot('history');
    await click(1550,377); await wait(640); await shot('pending');
    await click(1695,200); await wait(440);
    const pending = await download(1175,690,'pending');
    assert.equal(pending.trimEnd().split('\n').length,5);
    await wait(400); await click(1600,921); await wait(12000, 80); await shot('replay');
    await key('F2'); await wait(1600); await shot('summary');
    const confirmed = await download(1695,200,'confirmed');
    assert.equal(confirmed, pending, 'The same four winners must be retained.');
    assert.equal(new Set(confirmed.trimEnd().split('\n').slice(1).map(row=>row.split(',')[5])).size,4);
    await wait(800);
    await click(1700,594); await wait(400); await page.keyboard.type('void-test'); await wait(200);
    await click(1180,690); await wait(600); await shot('void');
    await click(1600,920); await wait(3500, 10);
    await key('Space'); await wait(1600, 9); await key('Space'); await wait(6800, 32);
    await key('F2'); await wait(1200); await shot('redraw');
    const amended = await download(1695,200,'amended');
    assert.match(amended, /作废,[^,]+,void-test/);
    const records = amended.trimEnd().split('\n').slice(1);
    assert.equal(records.length,8);
    if (fanren) for (const row of records) {
      const actor = Number(row.split(',')[8]);
      assert.ok(Number.isInteger(actor) && actor >= 49 && actor <= 107);
    }
    assert.equal(new Set(records.map(row=>row.split(',')[5])).size,8);
    assert.deepEqual(errors, []);
    console.log('PASS import / lock / reload / replay / confirm / void / redraw / export');
  } finally {
    await browser?.close();
    server.close();
  }
}
run(process.argv[2] || 'chrome').catch(e => {console.error(e); process.exitCode = 1;});
