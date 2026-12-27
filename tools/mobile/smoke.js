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
    const submit = ()=>page.locator('#submitBar button:first-child').tap();
    const closed = ()=>page.locator('#sheet').waitFor({state:'hidden'});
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
    const fanren = process.env.NOVA_TEST_THEME === 'fanren';
    const themeIndex = fanren ? 1 : 0;
    const theme = page.locator('button#roleTheme');
    const themeNames = ['NOVA 原版','凡人修仙传 · 人界篇'];
    const chooseTheme = async index=>{
      await theme.tap();
      await tap('chooseTheme',index);
      await closed();
      assert.ok((await theme.textContent()).includes(themeNames[index]));
    };
    const quality = page.locator('[data-action="quality"]:visible');
    const checkQuality = async (name,width,height,fps)=>{
      await quality.filter({hasText:name+'画质'}).waitFor();
      assert.equal(await page.evaluate(()=>NovaPhone.stageFPS),fps);
      if (!software) assert.deepEqual(await page.locator('#canvas').evaluate(canvas=>{
        const gl=canvas.getContext('webgl2');
        return [gl.drawingBufferWidth,gl.drawingBufferHeight];
      }),[width,height]);
    };
    await checkQuality('极致',1600,900,60);
    assert.equal(await theme.evaluate(el=>getComputedStyle(el).borderTop),'1px solid rgb(255, 221, 150)');
    if (fanren) await chooseTheme(1);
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
      await tap('paste');
      await page.locator('textarea').fill('陈林');
      await submit();
      await btn('people').filter({hasText:'5 人'}).waitFor();
      await tap('paste');
      await page.locator('[name=replace]').check();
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
    await theme.tap();
    assert.equal(await page.locator('#sheet[open] #caption').innerText(),'角色主题');
    assert.equal(await btn('chooseTheme',themeIndex).getAttribute('aria-pressed'),'true');
    assert.equal(await btn('chooseTheme',1-themeIndex).getAttribute('aria-pressed'),'false');
    assert.match(await btn('chooseTheme',0).innerText(),/角色编号 1–48/);
    assert.match(await btn('chooseTheme',1).innerText(),/角色编号 49–107/);
    await snap('role-theme');
    await tap('close');
    await closed();
    assert.ok((await theme.textContent()).includes(themeNames[themeIndex]));
    await quality.tap();
    assert.equal(await page.locator('#sheet[open] #caption').innerText(),'舞台画质');
    assert.equal(await btn('chooseQuality',0).getAttribute('aria-pressed'),'true');
    await snap('quality');
    await tap('close');
    await closed();
    await checkQuality('极致',1600,900,60);
    if (!software) {
      await quality.tap();
      await tap('chooseQuality',1);
      await closed();
      await checkQuality('高清',1024,576,30);
    }
    await page.locator('#title').fill('星耀盛典 · 测试场');
    const personName=page.locator('#fields [name=title]');
    const total=page.locator('#total');
    const initialTotal=await total.innerText();
    const previewFile=async (file,heading='导入名单')=>{
      await page.locator('#transferFile').setInputFiles(file);
      await page.locator('#caption').filter({hasText:heading}).waitFor();
    };
    const importAndUse=page.locator('#submitBar button[value=use]');
    const savedRow=text=>page.locator('.savedRoster').filter({hasText:text});
    const cancelImport=async title=>{
      await tap('close');
      await tap('library');
      await btn('template').waitFor();
      assert.equal(await savedRow(title).count(),0);
    };
    const removeFromLibrary=async text=>{
      await savedRow(text).locator('[data-action=deleteRoster]').tap();
      await submit();
      await page.locator('#caption').filter({hasText:'名单库'}).waitFor();
    };
    const saveRoster=async title=>{
      await tap('saveRoster');
      await page.locator('[name=rosterTitle]').fill(title);
      await submit();
    };
    await tap('addPerson');
    await personName.fill('林夏');
    await submit();
    await btn('people').filter({hasText:'1 人'}).waitFor();
    assert.equal(await total.innerText(),'1 个名额');
    await saveRoster('  现场测试  ');
    await closed();
    const original=await page.evaluate(async()=>(await rosterDB.list())[0]);
    assert.equal(original.key,'现场测试');
    assert.equal(await page.evaluate(async()=>(await mobileDB.list()).length),0);
    await tap('addPerson');
    await personName.fill('晓雨');
    await page.locator('[name=code]').fill('0001');
    await submit();
    await page.locator('#notice').filter({hasText:'重复'}).waitFor();
    assert.equal(await personName.inputValue(),'晓雨');
    await tap('close');
    await tap('people');
    await tap('editPerson',0);
    await tap('removePerson',0);
    await submit();
    await btn('people').waitFor({state:'detached'});
    assert.ok(await btn('create').isDisabled());
    assert.equal(await total.innerText(),initialTotal);
    assert.equal(await page.locator('#roster,[data-action=template],[data-action=importRosters]').count(),0);
    assert.match(await btn('library').innerText(),/Excel \/ CSV/);
    await tap('library');
    await btn('template').waitFor();
    assert.deepEqual(await page.locator('.transferActions button').allTextContents(),['导入名单','扫码接收','下载模板','导出全部']);
    assert.match(await page.locator('#transferFile').getAttribute('accept'),/\.csv/);
    const sameName={name:'同名校对.csv',mimeType:'text/csv',
      buffer:Buffer.from('姓名,编号\n小<b>雨,A1\n小<b>雨\u00a0,A1\n小林,\n\u3000小林,A2')};
    await previewFile(sameName,'核对同名人员');
    const names=await page.locator('#fields').innerText();
    assert.match(names,/「同名校对」\s*小<b>雨\s*第 2、3 行/);
    assert.match(names,/「同名校对」\s*小林\s*第 4、5 行/);
    assert.deepEqual(await page.locator('#submitBar button').allTextContents(),['确认是不同的人']);
    await cancelImport('同名校对');
    await previewFile(sameName,'核对同名人员');
    await submit();
    await page.locator('#caption').filter({hasText:'导入名单'}).waitFor();
    const adjusted=await page.locator('#fields').innerText();
    assert.match(adjusted,/共 4 人次/);
    assert.match(adjusted,/已补全 1 个缺失编号/);
    assert.match(adjusted,/已重新分配 1 个重复编号/);
    assert.deepEqual(await page.locator('#submitBar button').allTextContents(),['确认导入','导入并选用']);
    await cancelImport('同名校对');
    await previewFile({name:'角色校对.csv',mimeType:'text/csv',
      buffer:Buffer.from('姓名,性别,角色编号\n小雨,女,01\n小林,男,108')});
    assert.match(await page.locator('#fields').innerText(),/已自动调整 2 人次的角色/);
    await cancelImport('角色校对');
    const downloading=page.waitForEvent('download');
    await tap('template');
    const template=await downloading;
    assert.match(template.suggestedFilename(),/\.csv$/);
    const buffer=fs.readFileSync(await template.path());
    assert.match(buffer.toString('utf8'),/编号,姓名,标签/);
    if (fanren) assert.match(buffer.toString('utf8'),/男,49/);
    await previewFile({name:'临时名单.csv',mimeType:'text/csv',buffer});
    assert.match(await page.locator('#fields').innerText(),/临时名单/);
    assert.doesNotMatch(await page.locator('#fields').innerText(),/已自动调整|已补全|已重新分配/);
    assert.deepEqual(await page.locator('#submitBar button').allTextContents(),['确认导入','导入并选用']);
    await importAndUse.tap();
    await btn('people').filter({hasText:'4 人'}).waitFor();
    assert.match(await btn('people').innerText(),/临时名单/);
    for (const index of [1-themeIndex,themeIndex]) {
      await chooseTheme(index);
      await tap('people');
      await tap('editPerson',0);
      const actor=Number(await page.locator('[name=role]').inputValue());
      assert.ok(index ? actor>=49 && actor<=107 : actor>=1 && actor<=48);
      if (index===themeIndex) assert.equal(actor,fanren?49:1);
      await tap('close');
    }
    await tap('library');
    await removeFromLibrary('临时名单');
    const roster=Array.from({length:24},(_,i)=>String(1+i).padStart(4,'0')+',星辰'+(i+1)+','+(i%2?'星河组、志愿者':'晨曦组'));
    await previewFile(process.env.NOVA_TEST_XLSX ||
      {name:'测试名单.csv',mimeType:'text/csv',buffer:Buffer.from(['编号,姓名,标签',...roster].join('\n'))});
    assert.equal(await importAndUse.count(),0);
    await submit();
    await savedRow('24 人').waitFor();
    assert.match(await btn('people').innerText(),/临时名单/);
    await savedRow('24 人').locator('[data-action=useRoster]').tap();
    await page.locator('#caption').filter({hasText:'替换当前名单'}).waitFor();
    await submit();
    await btn('people').filter({hasText:'24 人'}).waitFor();
    await tap('library');
    await removeFromLibrary('24 人');
    await tap('close');
    await tap('people');
    assert.equal(await page.locator('#peopleList .line').count(),24);
    await page.locator('#query').fill(await btn('editPerson',23).locator('b').textContent());
    await tap('editPerson',23);
    const role=await page.locator('[name=role]').inputValue();
    assert.ok(fanren ? +role>=49 && +role<=107 : +role>=1 && +role<=48);
    await personName.fill('星辰 · 校对');
    await page.locator('[name=tags]').fill('星光夜场，特邀嘉宾;星光夜场');
    await submit();
    await closed();
    await tap('people');
    await page.locator('#query').fill('特邀嘉宾');
    assert.equal(await page.locator('#peopleList .line').count(),1);
    assert.match(await btn('editPerson',23).innerText(),/星光夜场、特邀嘉宾/);
    await page.locator('#query').fill('');
    await tap('editPerson',22);
    await page.locator('[name=tags]').fill('星光夜场');
    await submit();
    await closed();
    await tap('prize',2);
    const matchCount=page.locator('#matchCount');
    const matchMode=page.locator('[name=match_all]');
    const tagOption=name=>page.locator('#tagScope label').filter({hasText:name}).locator('input');
    assert.equal(await matchCount.innerText(),'24 人可参与');
    await tagOption('星光夜场').check();
    await tagOption('特邀嘉宾').check();
    assert.equal(await matchCount.innerText(),'2 人可参与');
    await matchMode.selectOption('1');
    assert.equal(await matchCount.innerText(),'1 人可参与');
    await page.locator('[name=quota]').fill('1');
    await page.locator('[name=repeat]').check();
    await submit();
    await closed();
    assert.match(await btn('prize',2).innerText(),/满足全部标签/);
    assert.equal(await page.evaluate(async()=>(await rosterDB.list())[0].count),1);
    await saveRoster('现场测试');
    await page.locator('#caption').filter({hasText:'覆盖同名名单'}).waitFor();
    await submit();
    await closed();
    assert.ok(await page.evaluate(async item=>{
      try { await rosterDB.change(item,true); return false; }
      catch(e) { return e.message.includes('另一页面更新'); }
    },original),'An old confirmation cannot delete a newer roster');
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
    if (!software) {
      const rank=await page.locator('#rank h1').innerText();
      await checkQuality('高清',1024,576,30);
      await quality.tap();
      assert.equal(await btn('chooseQuality',1).getAttribute('aria-pressed'),'true');
      await tap('chooseQuality',2);
      await closed();
      await checkQuality('流畅',768,432,30);
      assert.equal(await page.locator('#show').getAttribute('data-phase'),'spin');
      assert.equal(await page.locator('#rank h1').innerText(),rank);
    }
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
    if (!software) await checkQuality('流畅',768,432,30);
    if (fanren) await chooseTheme(1);
    await tap('library');
    await tap('useRoster',0);
    await btn('people').filter({hasText:'24 人'}).waitFor();
    await tap('people');
    await tap('editPerson',23);
    assert.equal(await personName.inputValue(),'星辰 · 校对');
    assert.equal(await page.locator('[name=tags]').inputValue(),'星光夜场、特邀嘉宾');
    assert.equal(await page.locator('[name=role]').inputValue(),role);
    await tap('close');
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
    await quality.tap();
    assert.equal(await btn('chooseQuality',software?0:2).getAttribute('aria-pressed'),'true');
    await tap('close');
    await closed();
    assert.deepEqual(await page.locator('.winlist strong').allTextContents(),winners);
    await tap('exit');
    await rotate(profile.viewport);
    await btn('resume').waitFor();
    await snap('summary');
    await tap('people');
    await page.locator('#peopleList .line').nth(23).filter({hasText:'星辰 · 校对'}).waitFor();
    assert.equal(await btn('editPerson').count(),0);
    await tap('close');
    const confirmed=await csv(false);
    assert.equal(locked,confirmed);
    if (fanren) for (const row of locked.trimEnd().split('\n').slice(1)) {
      const actor = Number(row.split(',')[8]);
      assert.ok(Number.isInteger(actor) && actor >= 49 && actor <= 107);
    }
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
    await theme.filter({hasText:themeNames[themeIndex]}).waitFor();
    await tap('prize',2);
    assert.equal(await matchMode.inputValue(),'1');
    assert.equal(await matchCount.innerText(),'1 人可参与');
    await page.locator('#clearTags').tap();
    assert.equal(await matchCount.innerText(),'24 人可参与');
    await tap('close');
    await tap('people');
    await tap('editPerson',23);
    assert.equal(await page.locator('[name=role]').inputValue(),role);
    await tap('close');
    await tap('library');
    await tap('useRoster',0);
    await page.locator('#caption').filter({hasText:'替换当前名单'}).waitFor();
    await submit();
    await closed();
    await tap('library');
    const exportFile=async (action,index,format='json')=>{
      await tap(action,index);
      await page.locator('#caption').filter({hasText:'导出名单'}).waitFor();
      await page.locator('[name=transferFormat]').selectOption(format);
      const download=page.waitForEvent('download');
      await submit();
      const file=await download;
      assert.ok(file.suggestedFilename().endsWith('.'+format));
      await closed();
      const mimeType=format==='xlsx'?'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet':'application/json';
      return {name:file.suggestedFilename(),mimeType,buffer:fs.readFileSync(await file.path())};
    };
    const backup=await exportFile('exportRoster',0);
    const saved=JSON.parse(backup.buffer);
    assert.equal(saved.format,'nova-rosters');
    assert.equal(saved.rosters.length,1);
    assert.equal(saved.rosters[0].people[23].title,'星辰 · 校对');
    assert.deepEqual(saved.rosters[0].people[23].tags,['星光夜场','特邀嘉宾']);
    assert.equal(saved.rosters[0].people[23].actor,+role-1);
    await tap('library');
    await tap('deleteRoster',0);
    await submit();
    await page.locator('#fields').filter({hasText:'还没有保存的名单'}).waitFor();
    await previewFile(backup);
    assert.equal(await page.evaluate(async()=>(await rosterDB.list()).length),0);
    await submit();
    await btn('useRoster',0).waitFor();
    const single=await exportFile('exportRoster',0,'xlsx');
    assert.equal(single.buffer.toString('ascii',0,2),'PK');
    await tap('library');
    await previewFile(single);
    await page.locator('#fields').filter({hasText:'同名名单'}).waitFor();
    await submit();
    await btn('useRoster',1).waitFor();
    const all=await exportFile('exportRosters');
    const entries=JSON.parse(all.buffer).rosters;
    assert.deepEqual(entries.map(r=>r.title).sort(),['现场测试','现场测试（2）']);
    for (const r of entries) assert.deepEqual(r.people,saved.rosters[0].people);
    await tap('library');
    const workbook=await exportFile('exportRosters',null,'xlsx');
    await tap('library');
    await previewFile(workbook);
    await page.locator('#fields').filter({hasText:'新增 2 份名单'}).waitFor();
    assert.equal(await importAndUse.count(),0);
    await submit();
    await btn('useRoster',3).waitFor();
    await tap('scanRoster');
    const scan=page.locator('textarea[name=scan]');
    await scan.fill('无效内容');
    await submit();
    await page.locator('#notice').filter({hasText:'NOVA1:'}).waitFor();
    await scan.fill('NOVA1:编号,姓名\n0001,林夏');
    await submit();
    await page.locator('#notice').filter({hasText:'无法识别扫码内容'}).waitFor();
    assert.equal(await page.locator('#caption').innerText(),'扫码接收');
    await scan.fill('NOVA1:'+all.buffer.toString('utf8'));
    await submit();
    await page.locator('#caption').filter({hasText:'导入名单'}).waitFor();
    assert.equal(await page.evaluate(async()=>(await rosterDB.list()).length),4);
    await submit();
    await btn('useRoster',5).waitFor();
    if (new URL(url).hostname==='127.0.0.1') {
      // Exercise the real image decoder without contacting a sharing server.
      const fixture=path.join(root,'tests','roster-qr.png');
      const blocked='http://127.0.0.1:21943/**';
      await page.route(blocked,route=>route.abort());
      const rejected=await page.evaluate(async json=>{
        const probe=window.scanTest={original:window.fetch,calls:0,valid:true};
        window.fetch=async (url,options)=>{
          probe.calls++;
          probe.valid &&= url==='http://127.0.0.1:21943/roster' && options.method==='POST' &&
            options.headers['X-Nova-Key']==='QmFzZTY0dGVz' && options.credentials==='omit' &&
            options.redirect==='error' && options.referrerPolicy==='no-referrer' && !!options.signal;
          return new Response(json,{headers:{'Content-Type':'application/json; charset=utf-8'}});
        };
        for (const invalid of ['http://127.0.0.1:21943/?extra=1#QmFzZTY0dGVz','http://192.168.1.8:21943/#QmFzZTY0dGVz',
          'http://127.0.0.1:21943/#short','http://example.org:21943/#QmFzZTY0dGVz']) {
          try { await fetchRoster(invalid); return false; } catch {}
        }
        return probe.calls===0;
      },backup.buffer.toString('utf8'));
      assert.ok(rejected,'Reject unexpected QR destinations before fetching');
      await tap('scanRoster');
      assert.equal(await page.locator('#scanCamera').getAttribute('capture'),'environment');
      await page.locator('#scanCamera').setInputFiles(fixture);
      await page.locator('#caption').filter({hasText:'导入名单'}).waitFor();
      assert.ok(await page.evaluate(()=>{
        const probe=window.scanTest;
        window.fetch=probe.original;
        delete window.scanTest;
        return probe.calls===1 && probe.valid;
      }));
      await page.unroute(blocked);
      assert.equal(await page.evaluate(async()=>(await rosterDB.list()).length),6);
      await submit();
      await btn('useRoster',6).waitFor();
    }
    assert.ok(await page.evaluate(async()=>{
      const [current]=await rosterDB.list();
      const extra=await request('save_roster',{title:'事务测试'});
      try { await rosterDB.insertAll([extra,await rosterDB.get(current.key)]); return false; }
      catch(e) { return e.message.includes('名称已被占用') && !(await rosterDB.get(extra.key,true)); }
    }),'A late name collision rolls back the whole import');
    await tap('close');
    assert.match(await btn('people').innerText(),/24 人/);
    assert.equal(await page.evaluate(async()=>(await mobileDB.list()).length),1);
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
