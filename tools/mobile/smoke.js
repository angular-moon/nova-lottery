'use strict';

// Fresh contexts, synthetic participants, touch input and real WebGL rendering.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const { once } = require('node:events');
const root = path.resolve(__dirname, '../..');
const scratch = path.join(root, '.tmp', 'mobile-test');
const local = path.join(scratch, 'browsers');
if (fs.existsSync(local)) process.env.PLAYWRIGHT_BROWSERS_PATH ||= local;
const pw = require(require.resolve('playwright-core',{paths:[__dirname,scratch,path.join(root,'.tmp/web-pc')]}));
const engine = process.argv[2] || 'chrome';
const iphone = engine==='webkit';
const profile = pw.devices[iphone ? 'iPhone 15' : 'Pixel 7'];
const practice = process.argv.includes('--practice');
const record = practice && process.argv.includes('--record');
const software = process.env.GITHUB_ACTIONS === 'true' && !record;
const dir = path.join(scratch,engine);
fs.mkdirSync(dir,{recursive:true});

async function main() {
  const output = process.env.NOVA_TEST_BUILD || path.join(root,'build');
  const server = process.env.NOVA_TEST_URL ? null : require(path.resolve(output,'NOVA-Mobile','serve.cjs')).serve(0);
  if (server) await once(server,'listening');
  const url = process.env.NOVA_TEST_URL || 'http://127.0.0.1:'+server.address().port+'/';
  let browser, page;
  const errors = [];
  const snap = name=>page.screenshot({path:path.join(dir,name+'.jpg'),scale:'css',type:'jpeg',quality:93});
  try {
    const virtualDisplay = software && process.platform === 'linux' && !!process.env.DISPLAY;
    const args = virtualDisplay ? ['--enable-gpu', '--ignore-gpu-blocklist', '--use-angle=gl'] : ['--enable-gpu'];
    // Xvfb has no window manager to resize WebKit's native GTK window on rotation.
    browser = await (iphone ? pw.webkit.launch() :
      pw.chromium.launch({channel:'chrome',args,headless:!virtualDisplay}));
    const recordVideo=record ? {dir:path.join(scratch,'recordings'), size:{
      width:profile.viewport.width + profile.viewport.width % 2, height:profile.viewport.height + profile.viewport.height % 2
    }} : undefined;
    const context = await browser.newContext({...profile,deviceScaleFactor:software ? 1 : profile.deviceScaleFactor,acceptDownloads:true,recordVideo});
    page = await context.newPage();
    const startTime=Date.now();
    page.setDefaultTimeout(software ? 90000 : 25000);
    if (software) {
      // Only reduce the WebGL backing buffer on CPU-only runners. Keep the
      // device viewport, touch targets, CSS layout and exported files intact.
      await page.addInitScript(() => document.addEventListener('DOMContentLoaded', () => {
        const canvas = document.querySelector('#canvas');
        canvas.width = 384;
        canvas.height = 216;
      }, { once: true }));
    }
    let msgs = 0;
    page.on('console',msg=>{
      const text=msg.text().slice(0,300);
      if (msg.type()==='error' || /SCRIPT ERROR|^ERROR:/.test(text)) errors.push(text);
      if (msgs++<15 || (errors.length>0 && errors.length<4 && msgs<35)) console.log(text);
    });
    page.on('pageerror',e=>{errors.push(e.message);if(errors.length<6)console.error(e.message)});
    page.on('crash',()=>console.error('page crashed'));
    const btn = (a,i)=>page.locator('[data-action="'+a+'"]'+(i==null?'':'[data-i="'+i+'"]'));
    const rotate = async viewport=>{
      await page.setViewportSize(viewport);
      await page.waitForFunction(({width,height})=>innerWidth===width && innerHeight===height,viewport);
    };
    const tap = (a,i)=>btn(a,i).tap();
    const submit = ()=>page.locator('#submitBar button').tap();
    const phase = async name=>{
      await page.locator('#show[data-phase="'+name+'"]').waitFor({timeout:software ? 120000 : 45000});
      console.log(name,await page.locator('#rank').innerText());
    };
    const csv = async pending=>{
      const download=page.waitForEvent('download');
      await tap('export');
      if(pending) await submit();
      const file=await download;
      const text=fs.readFileSync(await file.path(),'utf8');
      console.log('download',file.suggestedFilename(),text.slice(0,150));
      return text;
    };
    console.log(engine,browser.version(),profile.viewport);
    await page.goto(url);
    await page.locator('#desk').waitFor({timeout:software ? 90000 : 35000});
    await snap('home');
    console.log('boot',await page.evaluate(()=>[innerWidth,innerHeight,devicePixelRatio,canvas.width,canvas.height]));
    if(practice) {
      if(record) console.log('home ms',Date.now()-startTime);
      await tap('practice');
      await phase('idle');
      if(record) console.log('ready ms',Date.now()-startTime);
      await snap('practice');
      await tap('start');
      await phase('spin');
      await tap('cancel');
      await phase('idle');
      for (const [i, prize] of ['三等奖','二等奖','一等奖','特等奖'].entries()) {
        if(i) await tap('prevPrize');
        await page.locator('#rank h1').filter({hasText:prize}).waitFor();
        await tap('changeMotion');
        await tap('motion',i);
        await tap('start');
        await phase('spin');
        await tap('lock');
        await phase('win');
        assert.equal(await page.locator('.winlist strong').count(),[4,2,1,1][i]);
        if(record) await page.waitForTimeout(1700);
        await snap('tier-'+i);
        await tap('next');
        await phase('idle');
      }
      if(record) console.log('end ms',Date.now()-startTime);
      await tap('exit');
      await tap('history');
      await page.locator('.empty').waitFor();
      await tap('draft');
      await tap('paste');
      await page.locator('textarea').fill('夏星\n赵月\n李云\n陈鹏');
      await submit();
      await btn('people').filter({hasText:'4 人'}).waitFor();
      await tap('prize',3);
      await page.locator('input[name=gift]').fill('演示奖品');
      await submit();
      await btn('prize',3).filter({hasText:'演示奖品'}).waitFor();
      assert.deepEqual(errors.slice(0,4),[]);
      if(record) {
        const video=page.video();
        await context.close();
        await video.saveAs(path.join(dir,'rehearsal.webm'));
        await video.delete();
      }
      console.log('PASS 1000 / cancel / all tiers / all motions / paste / prize edit',engine);
      return;
    }
    await page.locator('#title').fill('星耀盛典 · 测试场');
    const roster=Array.from({length:24},(_,i)=>String(1+i).padStart(4,'0')+',星辰'+(i+1)+','+(i%2?'产品部':'设计部'));
    await page.locator('#roster').setInputFiles(process.env.NOVA_TEST_XLSX ||
      {name:'测试名单.csv',mimeType:'text/csv',buffer:Buffer.from(['工号,姓名,部门',...roster].join('\n'))});
    await btn('people').waitFor();
    await tap('people');
    assert.equal(await page.locator('#peopleList .line').count(),24);
    await tap('close');
    await tap('create');
    await submit();
    await phase('idle');
    console.log('initial motion',await btn('changeMotion').innerText());
    assert.match(await btn('changeMotion').innerText(),/星轨汇聚/);
    if(await page.evaluate(()=>Boolean(window.NovaPhone.audio))) {
      await tap('mute');
      await page.waitForFunction(()=>window.NovaPhone.audio.state==='running');
      await tap('mute');
      console.log('Web Audio resumed');
    } else {
      console.log('No engine audio, AudioContext:',await page.evaluate(()=>typeof window.AudioContext));
      assert.equal(await btn('mute').innerText(),'声音不可用');
    }
    await snap('ready');
    await tap('start');
    await phase('spin');
    await page.waitForTimeout(1400);
    await snap('spin');
    await tap('lock');
    await phase('win');
    await page.waitForTimeout(1700);
    await snap('win');
    const winners=await page.locator('.winlist strong').allTextContents();
    assert.ok(winners.length);
    console.log('winners',winners);
    await page.reload();
    await tap('history');
    await tap('load',0);
    await page.locator('#page .pending').waitFor();
    const locked=await csv(true);
    const stale=await page.evaluate(async()=>{
      const [item]=await mobileDB.list();
      const previous=await mobileDB.get(item.key);
      try { await mobileDB.change(previous); return false; }
      catch(e) { return e.message.includes('另一页面更新'); }
    });
    assert.ok(stale,'Refuse a stale tab writing the same revision twice');
    await rotate({width:844,height:390});
    await tap('resume');
    await phase('win');
    await page.waitForTimeout(1800);
    await snap('replay');
    assert.deepEqual(await page.locator('.winlist strong').allTextContents(),winners);
    await tap('exit');
    await rotate(profile.viewport);
    await btn('resume').waitFor();
    await snap('summary');
    const confirmed=await csv(false);
    assert.equal(locked,confirmed);
    for (const name of winners) assert.ok(locked.includes(name) && confirmed.includes(name));
    await btn('void').first().tap();
    await page.locator('[name=reason]').fill('未到场');
    await submit();
    await page.locator('.result').filter({hasText:'未到场'}).waitFor();
    await tap('resume');
    await phase('idle');
    await tap('wall');
    await page.locator('#sheet .result').first().waitFor();
    await tap('close');
    await tap('nextPrize');
    await page.waitForTimeout(400);
    await tap('changeMotion');
    await tap('motion',3);
    await tap('start');
    await phase('spin');
    await tap('lock');
    await phase('win');
    await page.waitForTimeout(1800);
    await snap('special');
    await tap('next');
    await phase('idle');
    await tap('exit');
    await tap('copy');
    await tap('history');
    await tap('delete',0);
    await submit();
    await page.locator('.empty').waitFor();
    assert.deepEqual(errors.slice(0,4),[]);
    console.log('PASS',engine);
  } catch(e) {
    if(page && !page.isClosed()) {
      console.log((await page.locator('body').innerText({timeout:2000}).catch(()=>'' )).slice(0,500));
      await snap('failure').catch(()=>{});
    }
    throw e;
  } finally {
    if(browser) await browser.close();
    server?.close();
  }
}
main().catch(err=>{console.error(err);process.exitCode=1;});
