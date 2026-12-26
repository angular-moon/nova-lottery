'use strict';

const $ = id => document.getElementById(id);
const esc = val => String(val ?? '').replace(/[&<>"']/g, c =>
  ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const grades = ['SP','UR','SSR','SR'];
const motions = ['星轨汇聚','双星螺旋','流星飞雨','新星迸发'];
const draft = {title:'星耀盛典', brand:'NOVA', message:'', logo:'', roleTheme:'nova', motion:0, people:[], prizes:[]};
let defaults, summary, archives = [], stage, info, page, edited = false, busy = false;
let enabled = false, music = 35, sfx = 80, timer, submitAction;
let channel, response;
const button = (a, label, cls = '', attrs = '') =>
  '<button type="button" class="'+cls+'" data-action="'+a+'" '+attrs+'>'+label+'</button>';
const options = (items, selected, offset=0) => items.map((v,i) =>
  '<option value="'+(i+offset)+'" '+(selected===i+offset?'selected':'')+'>'+v+'</option>').join('');
function notify(text) {
  clearTimeout(timer);
  const el = $('notice');
  ($('sheet').open ? $('sheet') : document.body).appendChild(el);
  el.textContent = text;
  el.hidden = false;
  timer = setTimeout(() => el.hidden = true, 4600);
}
function request(action, fields={}, bytes) {
  return new Promise((resolve, reject) => {
    if (response) return reject(new Error('操作进行中，请稍候'));
    response = resolve;
    try {
      const message = JSON.stringify({...fields, action});
      if (bytes) channel(message, bytes);
      else channel(message);
    } catch (err) { response = null; reject(err); }
  });
}

async function send(action, fields, bytes) {
  let result = await request(action,fields,bytes);
  if (result.write) {
    try {
      await mobileDB.change(result.write);
    } catch (error) {
      await request('failed');
      closeSheet();
      await historyPage().catch(() => draftPage());
      throw error;
    }
    result = await request('saved');
  }
  if (result.error) throw Error(result.error);
  if (result.screen==='stage') enterStage(result);
  if (result.screen==='draft') draftPage();
  if (result.screen==='summary' && action!=='records') summaryPage(result);
  return result;
}
async function run(fn) {
  if (busy) return;
  busy = true;
  try { await fn(); }
  catch (err) { notify(err.message || '操作未完成，请重试'); }
  finally { busy = false; }
}
window.NovaPhone = {
  connectGame(fn, initial) {
    channel = fn;
    defaults = JSON.parse(initial);
    draft.prizes = defaults.map(p=>({...p}));
    $('loading').hidden = true;
    draftPage();
    mobileDB.list().then(rows => {
      if (page==='draft' && rows.some(r=>r.pending)) notify('历史活动中有待揭晓的轮次，可载入后重播。');
    }).catch(()=>notify('浏览器存储不可用，仍可使用彩排。'));
  },
  reply(json) { const resolve = response; response = null; resolve(JSON.parse(json)); },
  update(json) { stage = JSON.parse(json); if (page==='stage') drawStage(); },
  interrupted(message) {
    run(async()=>{if (info.practice) draftPage(); else await historyPage(); notify(message);});
  }
};

function closeSheet() {
  $('sheet').close();
  $('notice').hidden = true;
  $('fields').replaceChildren();
  submitAction = null;
}
function sheet(title, html, confirm='', callback=null, danger=false) {
  closeSheet();
  $('caption').textContent = title;
  $('fields').innerHTML = html;
  $('fields').scrollTop = 0;
  $('submitBar').innerHTML = confirm ? '<button type="submit" class="'+(danger?'danger':'gold')+'">'+confirm+'</button>' : '';
  submitAction = callback;
  $('sheet').showModal();
}
$('editor').onsubmit = e => {
  e.preventDefault();
  if (!submitAction) return;
  run(async()=>{
    const fn = submitAction;
    await fn(new FormData(e.target));
    if (fn===submitAction) closeSheet();
  });
};
function route(next, html, bar) {
  closeSheet();
  page = next;
  $('desk').hidden = false;
  $('show').hidden = true;
  $('page').innerHTML = html;
  $('bar').innerHTML = bar;
  document.body.classList.remove('onstage');
  window.scrollTo(0,0);
}
const badge = tier => '<span class="badge t'+tier+'">'+grades[tier]+'</span>';
function prizesHTML() {
  const total = draft.prizes.reduce((n,p)=>n+p.quota,0);
  $('total').textContent = total+' 个名额';
  $('prizes').innerHTML = draft.prizes.map((p,i) =>
    button('prize',badge(p.tier)+'<span class="item"><strong>'+esc(p.name)+'</strong><small>'+
      esc([p.gift,p.teams?.length ? p.teams.map(t=>t||'未填部门').join('、') : '所有人',p.allow_repeat?'可复中':''].filter(Boolean).join(' · '))+
      '</small></span><span class="quota">'+(p.quota?p.quota+' 人':'已停用')+'<small>每轮 '+p.batch+' 人</small></span><i>›</i>',
      'row','data-i="'+i+'"')).join('');
}
function draftPage() {
  const count = draft.people.length;
  route('draft',
    '<div class="sectionHead"><h1>新建活动</h1>'+button('brand','品牌设置','link')+'</div>'+
    '<label class="entry"><span>活动名称</span><input id="title" maxlength="32" value="'+esc(draft.title)+'"></label>'+
    '<label class="entry"><span>角色主题</span><select id="roleTheme"><option value="nova">NOVA 原版</option><option value="fanren">凡人修仙传 · 人界篇</option></select></label>'+
    '<div class="sectionHead"><h2>参与名单</h2><div>'+(count?button('paste','粘贴名单','link'):'')+button('template','下载模板','link')+'</div></div>'+
    '<div class="box roster">'+(count ?
      button('people','<b>'+count+' 人</b><small>'+esc(draft.source||'参与名单')+' · 点此核对</small>','grow')+
      button('choose','重新导入','link') : button('choose','<span class="uploadIcon">↑</span><span><strong>导入名单</strong><small>Excel / CSV · 最多 1,024 人</small></span>','grow')+button('paste','粘贴名单','sub'))+
      '</div><input type="file" id="roster" accept=".csv,.xlsx" hidden>'+
    '<div class="sectionHead"><h2>奖项设置 <small id="total"></small></h2>'+button('add','＋ 添加','link')+'</div>'+
    '<div class="box" id="prizes"></div><label class="entry bottom"><span>默认动画</span><select id="motion">'+
    options(motions,draft.motion)+'</select></label><p class="hint">'+
    (count?'正式活动仅保存在当前手机浏览器，请及时导出结果。':'无需导入即可使用 1,000 位虚拟员工彩排。')+'</p>',
    button('practice','进入彩排','sub')+button('create','创建正式活动','gold',count?'':'disabled'));
  $('title').oninput = e=>draft.title=e.target.value;
  $('roleTheme').value = draft.roleTheme;
  $('roleTheme').onchange = e=>draft.roleTheme=e.target.value;
  $('motion').onchange = e=>draft.motion=+e.target.value;
  $('roster').onchange = e=>run(async()=>{
    const file=e.target.files[0]; e.target.value='';
    if (file) await importRoster(file);
  });
  prizesHTML();
}
async function importRoster(file) {
  if (file.size>8388608) throw Error('名单超过 8 MB');
  const result = await send('import',{roleTheme:draft.roleTheme,ext:file.name.split('.').pop().toLowerCase()},await file.arrayBuffer());
  draft.people = result.people;
  draft.source = file.name;
  if (!edited) draft.prizes = result.defaults;
  draftPage();
  notify('已导入 '+draft.people.length+' 人，请核对名单');
}
function rosterList(people) {
  const render = query => {
    $('peopleList').innerHTML = people.filter(p=>[p.title,p.code,p.team].join(' ').toLowerCase().includes(query))
      .map(p=>'<div class="line"><b>'+esc(p.title)+'</b><span>'+esc(p.code)+' · '+esc(p.team||'未填部门')+'</span></div>').join('') || '<p>未找到匹配人员</p>';
  };
  sheet('参与名单 · '+people.length+' 人','<input type="search" id="query" placeholder="搜索姓名、工号、部门"><div id="peopleList"></div>');
  $('query').oninput=e=>render(e.target.value.trim().toLowerCase());
  render('');
}
function editPrize(i) {
  const p = draft.prizes[i] || {name:'',quota:1,batch:1,gift:'',motion:-1,teams:[],tier:3,allow_repeat:false};
  const teams = [...new Set(draft.people.map(x=>x.team))];
  sheet(draft.prizes[i]?'编辑奖项':'添加奖项',
    '<label>奖项名称<input required maxlength="8" name="name" value="'+esc(p.name)+'" placeholder="如 幸运奖"></label>'+
    '<label>奖品<input maxlength="24" name="gift" value="'+esc(p.gift)+'" placeholder="选填"></label>'+
    '<div class="split"><label>总名额<input required type="number" inputmode="numeric" min="0" max="1024" name="quota" value="'+p.quota+'"></label>'+
    '<label>每轮人数<select name="batch">'+options(['1 人','2 人','3 人','4 人'],p.batch,1)+'</select></label></div>'+
    '<div class="split"><label>揭晓特效<select name="tier">'+options(grades,p.tier)+'</select></label>'+
    '<label>抽奖动画<select name="motion">'+options(['跟随默认',...motions],p.motion??-1,-1)+'</select></label></div>'+
    '<label class="check"><input type="checkbox" name="repeat" '+(p.allow_repeat?'checked':'')+'>允许已中过其他奖项的人员参与</label>'+
    (teams.length ? '<p>候选部门 · 不勾选即所有人</p>'+teams.map((t,j)=>
      '<label class="check"><input type="checkbox" name="team" value="'+j+'" '+(p.teams?.includes(t)?'checked':'')+'>'+esc(t||'未填部门')+'</label>').join(''):'')+
    (draft.prizes.length>1 && draft.prizes[i]?button('remove','删除此奖项','danger','data-i="'+i+'"'):''),
    '保存奖项', f=>{
      const name=f.get('name').trim();
      if (!name || draft.prizes.some((x,j)=>j!==i && x.name===name)) throw Error('请填写不重复的奖项名称');
      draft.prizes[i]={name,gift:f.get('gift').trim(),quota:+f.get('quota'),batch:+f.get('batch'),
        tier:+f.get('tier'),motion:+f.get('motion'),allow_repeat:f.has('repeat'),teams:f.getAll('team').map(j=>teams[j])};
      edited=true; prizesHTML();
    });
}
function brandSettings() {
  sheet('品牌设置','<label>品牌名称<input required maxlength="16" name="name" value="'+esc(draft.brand)+'"></label>'+
    '<label>活动文案<input maxlength="48" name="message" value="'+esc(draft.message)+'"></label>'+
    '<label>品牌图标 · PNG、JPG、WebP<input type="file" name="icon" accept=".jpg,.jpeg,.webp,.png"></label>'+
    (draft.logo?'<label class="check"><input type="checkbox" name="clear">恢复默认图标</label>':''),
    '应用设置',async f=>{
      const file=f.get('icon');
      if (file?.size) {
        if (file.size>8388608) throw Error('图标不能超过 8 MB');
        draft.logo=(await send('logo',{ext:file.name.split('.').pop().toLowerCase()},await file.arrayBuffer())).logo;
      } else if(f.has('clear')) { await send('clear_logo'); draft.logo=''; }
      draft.brand=f.get('name').trim(); draft.message=f.get('message').trim();
    });
}
function audioSheet() {
  if (!window.NovaPhone.audio) return notify('当前浏览器未能启用音频，可继续静音抽奖。');
  sheet('音乐与音效','<label class="check"><input type="checkbox" name="sound" '+(enabled?'checked':'')+'>开启声音</label>'+
    '<label>音乐音量<input name="music" type="range" min="0" max="100" value="'+music+'"></label>'+
    '<label>音效音量<input name="sfx" type="range" min="0" max="100" value="'+sfx+'"></label>'+
    '<label>更换音乐<select name="cue">'+options(['待场音乐','抽奖音乐','中奖音乐'],0)+'</select></label>'+
    '<input type="file" name="track" accept=".mp3,.ogg,.wav"><p class="hint">选填 · 单曲最多 64 MB</p>'+
    button('resetMusic','恢复内置音乐','sub'),'保存设置',async f=>{
      const file=f.get('track');
      if (file?.size) {
        if (file.size>67108864) throw Error('音乐超过 64 MB');
        await send('track',{index:+f.get('cue'),ext:file.name.split('.').pop().toLowerCase()},await file.arrayBuffer());
      }
      music=+f.get('music');sfx=+f.get('sfx');enabled=f.has('sound');
      await send('mix',{music,sfx}); await send('sound',{enabled});
    });
}
async function begin(practice) {
  if (!practice && !draft.people.length) throw Error('请先导入名单');
  if (!practice) await mobileDB.list();
  await send('create',{practice,title:draft.title.trim(),brand:draft.brand,message:draft.message,
    prizes:draft.prizes,motion:draft.motion,roleTheme:draft.roleTheme});
}
async function historyPage() {
  archives=await mobileDB.list();
  route('history','<h1>历史活动</h1><p class="hint">仅保存在当前浏览器，清除网站数据会移除存档。</p>'+
    (archives.map((r,i)=>'<div class="box archive">'+button('load','<strong>'+esc(r.title)+'</strong>'+
      '<small>'+r.count+' 人 · '+esc(r.updated)+'</small>'+(r.pending?'<em>有待揭晓轮次</em>':''),
      'grow','data-i="'+i+'"')+button('delete','删除','textRed','data-i="'+i+'"')+'</div>').join('')||
      '<p class="empty">还没有正式活动</p>'),button('draft','返回活动设置','gold'));
}
function recordsHTML(data, allowVoid) {
  return data.records.map(r=>{
    const who=data.people[r.id], award=data.prizes[r.rank];
    return '<div class="result"><div class="item"><strong>'+esc(who.title)+' · '+esc(award.name)+'</strong>'+
      '<small>'+esc(who.code)+'　'+esc(who.team)+'　 第 '+r.round+' 轮</small>'+
      (r.void_reason?'<small class="textRed">已作废 · '+esc(r.void_reason)+'</small>':'')+'</div>'+
      (allowVoid&&!data.pending&&!r.void_reason?button('void','作废','textRed','data-i="'+r.index+'"'):'')+'</div>';
  }).join('') || '<p class="empty">暂无已确认的中奖记录</p>';
}
function summaryPage(data) {
  summary=data;
  route('summary','<h1>'+esc(data.title)+'</h1><p class="hint">已保存 · '+esc(data.updated)+'</p>'+
    (data.pending?'<p class="pending">已锁定待揭晓轮次，重播将显示原结果。</p>':'')+
    '<div class="box">'+data.prizes.map((p,i)=>'<div class="row">'+badge(p.tier)+'<span class="item">'+esc(p.name)+
      '<small>'+esc(p.gift)+'</small></span><b>'+data.counts[i]+' / '+p.quota+'</b></div>').join('')+'</div>'+
    '<div class="sectionHead"><h2>中奖明细</h2>'+button('people','参与名单','link')+'</div><div class="box">'+
    recordsHTML(data,true)+'</div><div class="sectionHead">'+button('copy','复用为新场','link')+button('new','新建活动','link')+'</div>',
    button('export','导出明细','sub')+button('resume',data.pending?'重播原结果':'继续抽奖','gold'));
}
async function download(template) {
  const data=await send(template?'template':'export',{roleTheme:draft.roleTheme});
  const bytes=Uint8Array.from(atob(data.csv), c=>c.charCodeAt(0));
  const url=URL.createObjectURL(new Blob([bytes],{type:'text/csv;charset=utf-8'}));
  const a=document.createElement('a');
  a.href=url; a.download=template?'NOVA-名单模板.csv':'NOVA-中奖明细-'+summary.key.slice(0,8)+'.csv';
  document.body.append(a); a.click(); a.remove();
  setTimeout(()=>URL.revokeObjectURL(url),60000);
}

function enterStage(data) {
  info=data;
  closeSheet();
  page='stage'; stage=null;
  $('desk').hidden=true;
  $('show').hidden=false;
  document.body.classList.add('onstage');
  window.scrollTo(0,0);
  $('identity').innerHTML=(data.logo?'<img src="data:image/png;base64,'+data.logo+'" alt="">':'')+
    esc(data.brand)+' · '+esc(data.title)+(data.practice?'　彩排':'');
  $('rank').innerHTML='';
  $('panel').innerHTML='<p class="pending">正在准备舞台特效…</p>';
  $('show').dataset.phase='loading';
  $('show').querySelector('[data-action="exit"]').disabled=true;
  soundLabel();
}
function soundLabel() {
  $('show').querySelector('[data-action="mute"]').textContent=window.NovaPhone.audio?(enabled?'静音':'开启声音'):'声音不可用';
}
const chevron = '<svg width="20" height="20" viewBox="0 0 20 20" aria-hidden="true">'+
  '<path d="M12.5 4 7.5 10 12.5 16" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>';
function drawStage() {
  const s=stage;
  const idle=s.phase==='idle', spin=s.phase==='spin', win=s.phase==='win';
  $('show').dataset.phase=s.phase;
  $('show').classList.toggle('solo',s.count===1);
  $('show').classList.toggle('pair',s.count===2);
  $('show').querySelector('[data-action="exit"]').disabled=!(idle || (win && s.enabled));
  const switcher=idle&&s.switchable;
  $('rank').innerHTML=button('prevPrize',chevron,'arrow','aria-label="上一个奖项" '+(switcher?'':'disabled'))+
    '<div><b class="t'+s.tier+'">'+grades[s.tier]+'</b><h1>'+esc(s.prize)+'</h1><small>'+esc(s.gift || (idle && info.message) || '')+'</small></div>'+
    button('nextPrize',chevron,'arrow','aria-label="下一个奖项" '+(switcher?'':'disabled'));
  const primary=idle?button('start',s.enabled?'开始抽奖':'本档暂无可抽人员','gold',s.enabled?'':'disabled'):
    spin?button('lock','锁定揭晓','gold',s.enabled?'':'disabled'):
    win?button('next','确认 · 下一轮','gold',s.enabled?'':'disabled'):
    '<div class="pending">'+(s.phase==='reset'?'准备下一轮':'正在揭晓')+'…</div>';
  $('panel').innerHTML='<div class="winlist">'+s.winners.map(w=>'<div><strong>'+esc(w.title)+'</strong><small>'+
    esc(w.code)+(w.team?' · '+esc(w.team):'')+'</small></div>').join('')+'</div>'+
    '<div class="controls"><div class="stats">已抽 '+s.awarded+' / '+s.quota+'　·　本轮 '+s.count+' 人</div>'+primary+
    '<div class="aux">'+(spin?button('cancel','取消本轮','link'):idle?
      button('changeMotion',motions[s.motion]+' ▾','link')+button('wall','中奖名单','link'):
      win?button('wall','中奖名单','link'):'')+'</div></div>';
}
async function action(name,i) {
  switch(name) {
    case 'close': closeSheet(); break;
    case 'choose': $('roster').click(); break;
    case 'template': await download(true); break;
    case 'paste':
      sheet('粘贴名单','<p>每行一人，填写姓名即可。也可以直接粘贴含工号、姓名表头的 Excel 表格。</p>'+
        '<textarea name="names" rows="7" required placeholder="林雨桐\n何沐阳\n叶星辰"></textarea>','导入名单',async f=>{
        const lines=f.get('names').trim().split(/\r?\n/).filter(v=>v.trim());
        if(!lines.length) throw Error('请填写姓名');
        const quote=s=>'"'+s.replaceAll('"','""')+'"';
        const csv=lines[0].includes('\t')?lines.map(l=>l.split('\t').map(quote).join(',')).join('\n'):
          '工号,姓名\n'+lines.map((s,j)=>String(j+1).padStart(4,'0')+','+quote(s.trim())).join('\n');
        await importRoster(new File([csv],'粘贴名单.csv',{type:'text/csv'}));
      });
      break;
    case 'prize': editPrize(i); break;
    case 'add': editPrize(draft.prizes.length); break;
    case 'remove': draft.prizes.splice(i,1); edited=true; prizesHTML(); closeSheet(); break;
    case 'brand': brandSettings(); break;
    case 'audio': audioSheet(); break;
    case 'resetMusic': await send('reset_music'); closeSheet(); break;
    case 'mute':
      if (!window.NovaPhone.audio) return notify('当前浏览器未能启用音频，可继续静音抽奖。');
      enabled=!enabled; await send('sound',{enabled}); soundLabel(); break;
    case 'history': await historyPage(); break;
    case 'draft': draftPage(); break;
    case 'people': rosterList(page==='summary'?summary.people:draft.people); break;
    case 'practice': await begin(true); break;
    case 'create':
      sheet('创建正式活动','<h3>'+esc(draft.title)+'</h3><p>'+draft.people.length+' 人参与，共 '+
        draft.prizes.reduce((n,p)=>n+p.quota,0)+' 个名额。</p><p>确认后名单和奖项将锁定。活动保存在当前手机浏览器，清除网站数据会删除存档。</p>',
        '确认并进入舞台',()=>begin(false)); break;
    case 'load': await send('restore',{record:await mobileDB.get(archives[i].key)}); break;
    case 'delete':
      sheet('删除历史活动','<p>确认永久删除「'+esc(archives[i].title)+'」的名单与抽奖记录？此操作无法撤销。</p>',
        '确认删除',async()=>{await mobileDB.change(archives[i],true);await historyPage();},true); break;
    case 'void':
      sheet('作废中奖记录','<p>将退回该档一个名额，保留原记录。该工号本场不再参与。</p>'+
        '<input name="reason" required maxlength="80" placeholder="填写作废原因">','确认作废',
        f=>send('void',{index:i,reason:f.get('reason')}),true); break;
    case 'export':
      if(summary.pending) sheet('包含未揭晓结果','<p>导出文件包含已锁定但尚未确认的中奖人。</p>','继续导出',()=>download(false));
      else await download(false); break;
    case 'new':
      Object.assign(draft,{title:'星耀盛典',brand:'NOVA',message:'',logo:'',roleTheme:'nova',motion:0,people:[],source:''},await send('new'));
      edited=false; draftPage(); break;
    case 'copy': Object.assign(draft,await send('copy'),{source:'复用名单'}); edited=true; draftPage(); break;
    case 'changeMotion':
      sheet('抽奖动画',motions.map((m,j)=>button('motion',m+(j===stage.motion?'　✓':''),'row','data-i="'+j+'"')).join(''));break;
    case 'motion': await send('motion',{index:i}); closeSheet(); break;
    case 'wall': sheet('已确认中奖名单',recordsHTML(await send('records'),false));break;
    case 'exit':case 'resume':case 'next':case 'lock':case 'start':case 'cancel':case 'nextPrize':case 'prevPrize':
      await send(name); break;
  }
}
document.addEventListener('click',e=>{
  const btn=e.target.closest('button[data-action]');
  const ctx=window.NovaPhone.audio;
  if(ctx && ctx.state!=='running') ctx.resume().catch(()=>notify('声音未能启动，请再次点按开启声音。'));
  if (btn && !btn.disabled) run(()=>action(btn.dataset.action,+btn.dataset.i));
});
$('retry').onclick=()=>location.reload();
function failLoad(err) {
  console.error(err);
  $('loading').hidden=false;
  $('loadInfo').textContent='舞台未能加载。请检查网络，使用支持 WebGL 2 的 Chrome 或 Safari 重试。';
  $('retry').hidden=false;
}
$('canvas').addEventListener('webglcontextlost',()=>{
  $('show').hidden=true;
  failLoad('WebGL context lost');
  $('loadInfo').textContent='浏览器释放了图形资源。请重新加载，从历史活动恢复。';
});
async function boot() {
  const missing=Engine.getMissingFeatures({threads:false});
  if(missing.length) throw Error(missing.join(', '));
  const engine=new Engine(engineConfig);
  await engine.startGame({canvas:$('canvas'),onProgress:(current,total)=>{
    if(total>0){
      $('progress').value=current/total;
      $('loadInfo').textContent=current===total?'正在初始化舞台…':'加载舞台与角色图集　'+Math.floor(100*current/total)+'%';
    }
  }});
}
boot().catch(failLoad);
