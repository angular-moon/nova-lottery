'use strict';

const $ = id => document.getElementById(id);
const esc = val => String(val ?? '').replace(/[&<>"']/g, c =>
  ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const grades = ['SP','UR','SSR','SR'];
const excelMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const motions = ['星轨汇聚','双星螺旋','流星飞雨','新星迸发'];
const qualityKey = 'nova-phone-quality';
const defaultQuality = {key:'ultra', title:'极致', width:1600, height:900, fps:60};
const qualities = [
  defaultQuality,
  {key:'hd', title:'高清', width:1024, height:576, fps:30},
  {key:'smooth', title:'流畅', width:768, height:432, fps:30}
];
const draft = {title:'星耀盛典', brand:'NOVA', message:'', logo:'', roleTheme:'nova', motion:0, people:[], prizes:[]};
let defaults, summary, archives = [], savedRosters = [], stage, info, page, edited = false, busy = false;
let enabled = false, music = 35, sfx = 80, timer, submitAction;
let channel, response, transferLimits, roleThemes, quality;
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
  get stageFPS() { return quality.fps; },
  connectGame(fn, initial, bytes, rosters, people, novaCount, fanrenCount) {
    channel = fn;
    transferLimits = {bytes,rosters,people};
    roleThemes = {
      nova:{title:'NOVA 原版',first:1,last:novaCount},
      fanren:{title:'凡人修仙传 · 人界篇',first:novaCount+1,last:novaCount+fanrenCount}
    };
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
function choice(action, index, selected, title, detail) {
  return button(action,'<span><strong>'+title+'</strong><small>'+detail+'</small></span><i aria-hidden="true"></i>',
    'choice','data-i="'+index+'" aria-pressed="'+selected+'"'+(selected?' autofocus':''));
}
function themeSheet() {
  sheet('角色主题',Object.entries(roleThemes).map(([key,t],i)=>
    choice('chooseTheme',i,key===draft.roleTheme,t.title,'角色编号 '+t.first+'–'+t.last)).join(''));
}
async function chooseTheme(key) {
  if (key!==draft.roleTheme) {
    const result=await send('change_theme',{roleTheme:key});
    draft.people=result.people;
    draft.roleTheme=key;
    $('roleTheme').querySelector('strong').textContent=roleThemes[key].title;
  }
  closeSheet();
}
function qualitySheet() {
  sheet('舞台画质',qualities.map((q,i)=>
    choice('chooseQuality',i,q===quality,q.title,q.width+' × '+q.height+' · 最高 '+q.fps+' 帧')).join(''));
}
function applyQuality(preset) {
  quality=preset;
  // Godot follows the WebGL buffer with canvasResizePolicy=0. CSS keeps the
  // same 16:9 framing and touch targets at every rendering resolution.
  const canvas=$('canvas');
  if (canvas.width!==preset.width) canvas.width=preset.width;
  if (canvas.height!==preset.height) canvas.height=preset.height;
  for (const btn of document.querySelectorAll('[data-action="quality"]')) btn.textContent=preset.title+'画质';
}
async function chooseQuality(preset) {
  if (preset!==quality) {
    applyQuality(preset);
    if (page==='stage') await send('quality');
  }
  closeSheet();
  try { localStorage.setItem(qualityKey,preset.key); }
  catch { notify('画质已切换，但无法保存到本机。下次打开时请重新选择。'); }
}
$('editor').onsubmit = e => {
  e.preventDefault();
  if (!submitAction) return;
  run(async()=>{
    const fn = submitAction;
    await fn(new FormData(e.target),e.submitter?.value);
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
const tagName = tag => tag==='无标签'?'标签『无标签』':tag||'无标签';
const tagText = p => p.tags.map(tagName).join('、') || '无标签';
function scopeText(prize) {
  if (!prize.tags?.length) return '所有人';
  const prefix=prize.tags.length===1?'':(prize.match_all?'满足全部标签 · ':'满足任一标签 · ');
  return prefix+tagText(prize);
}
function prizesHTML() {
  const total = draft.prizes.reduce((n,p)=>n+p.quota,0);
  $('total').textContent = total+' 个名额';
  $('prizes').innerHTML = draft.prizes.map((p,i) =>
    button('prize',badge(p.tier)+'<span class="item"><strong>'+esc(p.name)+'</strong><small>'+
      esc([p.gift,scopeText(p),p.allow_repeat?'可复中':''].filter(Boolean).join(' · '))+
      '</small></span><span class="quota">'+(p.quota?p.quota+' 人':'已停用')+'<small>每轮 '+p.batch+' 人</small></span><i>›</i>',
      'row','data-i="'+i+'"')).join('');
}
function draftPage() {
  const count = draft.people.length;
  route('draft',
    '<div class="sectionHead"><h1>新建活动</h1>'+button('brand','品牌设置','link')+'</div>'+
    '<label class="entry"><span>活动名称</span><input id="title" maxlength="32" value="'+esc(draft.title)+'"></label>'+
    button('roleTheme','<span>角色主题</span><strong>'+roleThemes[draft.roleTheme].title+'</strong>',
      'entry roleTheme','id="roleTheme" aria-haspopup="dialog"')+
    '<div class="sectionHead"><h2>参与名单</h2><div>'+button('paste','粘贴名单','link')+button('addPerson','＋ 添加人员','link',count>=1024?'disabled':'')+'</div></div>'+
    '<div class="box">'+(count?'<div class="roster">'+button('people','<b>'+count+' 人 · 编辑名单</b><small>'+esc(draft.source)+'</small>','grow')+
      button('saveRoster','保存名单','sub')+'</div>':'')+
    button('library','<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 6a2 2 0 0 1 2-2h5l2 3h7a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2ZM3 10h18"/></svg>'+
      '<span><strong>名单库</strong><small>导入 Excel / CSV 或选用已有名单</small></span><i>›</i>','library')+'</div>'+
    '<div class="sectionHead"><h2>奖项设置 <small id="total"></small></h2>'+button('add','＋ 添加','link')+'</div>'+
    '<div class="box" id="prizes"></div><label class="entry bottom"><span>默认动画</span><select id="motion">'+
    options(motions,draft.motion)+'</select></label><p class="hint">'+
    (count?'正式活动仅保存在当前手机浏览器，请及时导出结果。':'无需导入即可使用 1,000 位虚拟参与者彩排。')+'</p>',
    button('practice','进入彩排','sub')+button('create','创建正式活动','gold',count?'':'disabled'));
  $('title').oninput = e=>draft.title=e.target.value;
  $('motion').onchange = e=>draft.motion=+e.target.value;
  prizesHTML();
}
function applyRoster(result,source='已编辑名单') {
  draft.people = result.people;
  draft.source = source;
  if (!edited) draft.prizes = result.defaults;
  draftPage();
  notify('名单已更新，共 '+draft.people.length+' 人，请核对名单和名额');
}
function saveRoster() {
  sheet('保存名单','<label>名单名称<input required name="rosterTitle" maxlength="32" autocomplete="off" placeholder="例如 星光聚会"></label>'+
    '<p>保存当前 '+draft.people.length+' 人的副本，仅在本机浏览器可用。之后编辑草稿不会改动副本。</p>','保存到本机',async f=>{
      const record=await send('save_roster',{title:f.get('rosterTitle').trim()});
      const previous=await rosterDB.get(record.key,true);
      const save=async()=>{
        await rosterDB.change(record,false,previous?.revision??0);
        closeSheet();
        notify('已将「'+record.key+'」保存到名单库');
      };
      if (previous) sheet('覆盖同名名单','<p>确认用当前 '+record.count+' 人的名单覆盖「'+esc(record.key)+'」（'+esc(previous.count)+' 人）？</p>',
        '确认覆盖',save,true);
      else await save();
    });
}
async function rosterLibrary() {
  savedRosters=await rosterDB.list();
  const rows=savedRosters.map((item,i)=>
    '<div class="line savedRoster"><span><b>'+esc(item.key)+'</b><small>'+esc(item.count)+' 人 · '+new Date(item.stamp).toLocaleString('zh-CN')+'</small></span>'+
    button('useRoster','选用','sub','data-i="'+i+'"')+button('exportRoster','导出','link','data-i="'+i+'"')+
    button('deleteRoster','删除','textRed','data-i="'+i+'"')+'</div>'
  ).join('');
  sheet('名单库','<div class="transferActions">'+button('importRosters','导入名单','gold')+button('scanRoster','扫码接收','sub')+
    button('template','下载模板','sub')+button('exportRosters','导出全部','sub',rows?'':'disabled')+'</div>'+
    '<p class="hint">支持 Excel（.xlsx）、UTF-8 CSV 和 NOVA JSON。表格只需「姓名」列，每份最多 1,024 人。文件含明文个人信息，请妥善保管。</p>'+
    (rows||'<p>还没有保存的名单。可从其他设备导入，也可在草稿中点「保存名单」。</p>'));
  const input=document.createElement('input');
  input.id='transferFile';
  input.type='file';
  input.accept='.xlsx,.csv,.json,text/csv,application/json,'+excelMime;
  input.hidden=true;
  $('fields').append(input);
  input.onchange=e=>run(async()=>{
    const file=e.target.files[0]; e.target.value='';
    if (file) await previewRosters(file);
  });
}
function scanSheet() {
  sheet('扫码接收','<p>请拍摄提供本网页的电脑上显示的名单二维码。识别后自动领取一次，照片仅在本机处理。</p>'+
    '<div class="split">'+button('scanCamera','拍摄二维码','gold')+button('scanAlbum','从相册选择','sub')+'</div>'+
    '<input id="scanCamera" type="file" accept="image/*" capture="environment" hidden>'+
    '<input id="scanAlbum" type="file" accept="image/*" hidden>'+
    '<p class="hint" role="status" id="scanStatus">仅在可信局域网使用。请勿转发二维码。</p>'+
    '<p>也可用系统相机扫码，依次点「接收名单」「复制名单」，再返回此处长按粘贴。</p>'+
    '<textarea required rows="2" name="scan" placeholder="粘贴以 NOVA1: 开头的名单" autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false"></textarea>'+
    button('backToLibrary','已下载文件？返回名单库导入','link'),
    '预览粘贴内容',f=>receiveScan(f.get('scan')));
  for (const id of ['scanCamera','scanAlbum']) {
    $(id).onchange=e=>run(async()=>{
      const file=e.target.files[0]; e.target.value='';
      if (!file) return;
      const status=$('scanStatus');
      status.textContent='正在识别二维码…';
      try {
        const qr=await readQR(file);
        status.textContent='正在从电脑接收名单…';
        const json=await fetchRoster(qr);
        await receiveScan('NOVA1:'+json);
      } finally { status.textContent='请确保照片清晰，完整拍入二维码和周围白边。'; }
    });
  }
}
async function readQR(file) {
  if (!file.size || file.size>12*1024*1024 || !/^image\/(jpeg|png|webp|heic|heif|avif)$/i.test(file.type)) {
    throw Error('请选择 12 MB 以内的照片或截图');
  }
  let image;
  try { image=await createImageBitmap(file); }
  catch { throw Error('无法读取照片，请换用 JPG 或 PNG 截图'); }
  try {
    if (image.width*image.height>50000000) throw Error('照片分辨率过高，请裁剪二维码区域后再试');
    const scale=Math.min(1,1280/Math.max(image.width,image.height));
    const canvas=document.createElement('canvas');
    const w=canvas.width=Math.ceil(image.width*scale);
    const h=canvas.height=Math.ceil(image.height*scale);
    const ctx=canvas.getContext('2d');
    ctx.fillStyle='white';
    ctx.fillRect(0,0,w,h);
    ctx.drawImage(image,0,0,w,h);
    const qr=jsQR(ctx.getImageData(0,0,w,h).data,w,h);
    if (!qr) throw Error('未识别到二维码，请靠近并对焦后重拍');
    return qr.data;
  } finally { image.close(); }
}
async function fetchRoster(qr) {
  // Treat a photo as untrusted input. Never navigate to the scanned URL or
  // send its one-time key anywhere except the same PC's dedicated endpoint.
  const parts=/^http:\/\/(\d{1,3}(?:\.\d{1,3}){3}):([1-9]\d{0,4})\/#([a-zA-Z0-9_-]{12})$/.exec(qr);
  if (!parts || +parts[2]>65535 || !/^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|127\.0\.0\.1$)/.test(parts[1])) {
    throw Error('请选择电脑名单库的分享二维码');
  }
  if (location.protocol!=='http:' || parts[1]!==location.hostname) {
    throw Error('二维码和手机网页来自不同电脑，请改用系统相机扫码');
  }
  const controller=new AbortController();
  const timer=setTimeout(()=>controller.abort(),15000);
  try {
    const origin='http://'+parts[1]+':'+parts[2];
    const res=await fetch(origin+'/roster',{method:'POST',headers:{'X-Nova-Key':parts[3]},credentials:'omit',
      redirect:'error',referrerPolicy:'no-referrer',signal:controller.signal});
    if (!res.ok || !/^application\/json(?:;|$)/i.test(res.headers.get('Content-Type'))) throw Error();
    const reader=res.body.getReader();
    const decoder=new TextDecoder('utf-8',{fatal:true});
    let bytes=0, text='';
    for (;;) {
      const {done,value}=await reader.read();
      if (done) break;
      bytes+=value.length;
      if (bytes>2*1024*1024) throw Error();
      text+=decoder.decode(value,{stream:true});
    }
    text+=decoder.decode();
    const packet=JSON.parse(text);
    if (packet.format!=='nova-rosters' || packet.version!==2 || packet.rosters?.length!==1) throw Error();
    return text;
  } catch {
    throw Error('未能接收名单，请检查局域网连接并让电脑重新分享二维码');
  } finally {
    clearTimeout(timer);
    controller.abort();
  }
}
async function receiveScan(text) {
  const value=String(text??'').trim();
  if (!value.startsWith('NOVA1:')) throw Error('请从扫码打开的网页复制以 NOVA1: 开头的完整名单');
  return previewRosters(new File([value.slice(6)],'NOVA.json',{type:'application/json'}),true);
}
async function previewRosters(file,scan=false) {
  if (file.size>transferLimits.bytes) throw Error('名单文件超过 8 MB，请逐份导出后再导入');
  const existing=(await rosterDB.list()).map(item=>item.key);
  const preview=await send('preview_rosters',{existing,filename:file.name,scan},await file.arrayBuffer());
  if (preview.duplicates.length) {
    sheet('核对同名人员','<p>同一人重复报名会增加中奖机会。请核对以下记录，如有误，请取消并修改原名单。</p>'+
      '<p style="white-space:pre-wrap">'+esc(preview.duplicates.join('\n'))+'</p>',
      '确认是不同的人',()=>showRosterPreview(preview));
    return;
  }
  showRosterPreview(preview);
}
function showRosterPreview({titles,records,notices}) {
  const total=records.reduce((n,r)=>n+r.count,0);
  const renamed=records.filter((r,i)=>r.key!==titles[i]).length;
  const canUse=records.length===1 && !draft.people.length;
  sheet('导入名单','<p>将新增 '+records.length+' 份名单，共 '+total+' 人次。'+
    (canUse?'可只存入名单库，也可同时用于本场。':'当前草稿和历史活动不受影响。')+'</p>'+
    notices.map(text=>'<p>'+esc(text)+'</p>').join('')+
    (renamed?'<p>'+renamed+' 份同名名单将自动另存，原名单保留。</p>':'')+
    records.map((r,i)=>'<div class="line"><span>'+(r.key===titles[i]?'':esc(titles[i])+' → ')+
      '<b>'+esc(r.key)+'</b></span><small>'+r.count+' 人</small></div>').join(''),'确认导入',async(_,choice)=>{
      await rosterDB.insertAll(records);
      if (choice==='use' && canUse && !draft.people.length) return useRoster(records[0]);
      await rosterLibrary();
      notify('已导入 '+records.length+' 份名单，点「选用」添加到草稿');
    });
  if (canUse) {
    $('submitBar').firstElementChild.className='sub';
    $('submitBar').insertAdjacentHTML('beforeend','<button type="submit" class="gold" value="use">导入并选用</button>');
  }
}
async function readRoster(item) {
  const record=await rosterDB.get(item.key);
  if (record.key!==item.key || record.revision!==item.revision) throw Error('名单已在另一页面更新，请重新打开名单库。');
  return record;
}
async function exportRosters(items) {
  const total=items.reduce((n,item)=>n+item.count,0);
  if (items.length>transferLimits.rosters || total>transferLimits.people) throw Error('名单数量或总人数超出单个文件上限，请逐份导出');
  const records=await Promise.all(items.map(readRoster));
  sheet('导出名单','<p>将导出 '+(items.length===1?'「'+esc(items[0].key)+'」':items.length+' 份名单')+'，共 '+total+' 人次。</p>'+
    '<label>文件格式<select name="transferFormat"><option value="xlsx">Excel 工作簿（.xlsx）</option>'+
    '<option value="json">NOVA 名单文件（.json）</option></select></label>'+
    '<p>Excel 中每份名单对应一张工作表。</p><p class="hint">文件含明文个人信息，请妥善保管，仅通过可信渠道传输。</p>',
    '确认导出',async f=>{
      const excel=f.get('transferFormat')==='xlsx';
      const file=await send('export_rosters',{records,excel});
      downloadFile(excel?decodeBase64(file.data):file.data,excel?excelMime:'application/json;charset=utf-8',file.filename);
    });
}
async function useRoster(item) {
  const load=async()=>{
    applyRoster(await send('load_roster',{record:await readRoster(item),roleTheme:draft.roleTheme}),item.key);
  };
  if (!draft.people.length) return load();
  sheet('替换当前名单','<p>选用「'+esc(item.key)+'」（'+esc(item.count)+' 人）将替换草稿中的 '+draft.people.length+' 人。尚未保存的名单修改将丢失。</p>',
    '确认替换',load);
}
function rosterList(people) {
  const render = query => {
    $('peopleList').innerHTML = people.map((p,i)=>{
      if (![p.title,p.code,tagText(p)].join(' ').toLowerCase().includes(query)) return '';
      const row = '<span><b>'+esc(p.title)+'</b><small>'+esc(p.code)+' · '+esc(tagText(p))+'</small></span>';
      return page==='draft' ? button('editPerson',row+'<span class="link">编辑</span>','line row','data-i="'+i+'"') :
        '<div class="line">'+row+'</div>';
    }).join('') || '<p>未找到匹配人员</p>';
  };
  sheet('参与名单 · '+people.length+' 人','<input type="search" id="query" placeholder="搜索姓名、编号、标签"><div id="peopleList"></div>');
  $('query').oninput=e=>render(e.target.value.trim().toLowerCase());
  render('');
}
function editPerson(i) {
  const p = draft.people[i];
  const {first,last} = roleThemes[draft.roleTheme];
  sheet(p?'编辑人员':'添加人员',
    '<label>姓名<input required maxlength="64" name="title" value="'+esc(p?.title)+'" placeholder="填写姓名或昵称"></label>'+
    '<label>编号<input maxlength="64" name="code" value="'+esc(p?.code)+'" '+(p?'required':'placeholder="留空自动生成"')+'></label>'+
    '<label>标签（选填，多个用逗号分隔）<input maxlength="128" name="tags" value="'+esc(p?.tags.join('、'))+'" placeholder="例如 星河组，志愿者"></label>'+
    '<div class="split"><label>性别<select name="sex"><option value="">不填</option>'+
    ['男','女'].map(s=>'<option '+(s===p?.sex?'selected':'')+'>'+s+'</option>').join('')+'</select></label>'+
    '<label>角色编号 '+first+'–'+last+'<input type="number" inputmode="numeric" name="role" min="'+first+'" max="'+last+'" placeholder="自动分配" value="'+(p?p.actor+1:'')+'"></label></div>'+
    (p?button('removePerson','删除此人','danger','data-i="'+i+'"'):''),
    p?'保存修改':'添加人员',async f=>applyRoster(await send('edit_person',{index:i,person:Object.fromEntries(f),roleTheme:draft.roleTheme})));
}
function editPrize(i) {
  const p = draft.prizes[i] || {name:'',quota:1,batch:1,gift:'',motion:-1,tags:[],tier:3,allow_repeat:false};
  const counts = new Map();
  for (const {tags} of draft.people) {
    for (const tag of tags.length ? tags : ['']) counts.set(tag,(counts.get(tag)||0)+1);
  }
  const tags = [...(p.tags||[]).filter(t=>!counts.has(t)), ...Array.from(counts.keys()).sort()];
  const selectedTags = f => f.getAll('tag').map(j=>tags[j]);
  sheet(draft.prizes[i]?'编辑奖项':'添加奖项',
    '<label>奖项名称<input required maxlength="8" name="name" value="'+esc(p.name)+'" placeholder="如 幸运奖"></label>'+
    '<label>奖品<input maxlength="24" name="gift" value="'+esc(p.gift)+'" placeholder="选填"></label>'+
    '<div class="split"><label>总名额<input required type="number" inputmode="numeric" min="0" max="1024" name="quota" value="'+p.quota+'"></label>'+
    '<label>每轮人数<select name="batch">'+options(['1 人','2 人','3 人','4 人'],p.batch,1)+'</select></label></div>'+
    '<div class="split"><label>揭晓特效<select name="tier">'+options(grades,p.tier)+'</select></label>'+
    '<label>抽奖动画<select name="motion">'+options(['跟随默认',...motions],p.motion??-1,-1)+'</select></label></div>'+
    '<label class="check"><input type="checkbox" name="repeat" '+(p.allow_repeat?'checked':'')+'>允许已中过其他奖项的人员参与</label>'+
    (tags.length ? '<div id="tagScope"><div class="sectionHead"><strong>参与范围</strong>'+
      '<button type="button" class="link" id="clearTags">恢复所有人</button></div>'+
      '<p class="hint">不选标签时所有人都可参与。每人只计一次。</p>'+
      '<div class="scopeRule"><select name="match_all" aria-label="匹配方式">'+
      options(['满足任一标签','满足全部标签'],p.match_all?1:0)+'</select><output id="matchCount" aria-live="polite"></output></div>'+
      tags.map((t,j)=>
        '<label class="check"><input type="checkbox" name="tag" value="'+j+'" '+(p.tags?.includes(t)?'checked':'')+'>'+
        (counts.has(t)?esc(tagName(t))+' · '+counts.get(t)+' 人':'已失效，请取消 · '+esc(tagName(t)))+'</label>'
      ).join('')+'</div>':'')+
    (draft.prizes.length>1 && draft.prizes[i]?button('remove','删除此奖项','danger','data-i="'+i+'"'):''),
    '保存奖项', f=>{
      const name=f.get('name').trim();
      if (!name || draft.prizes.some((x,j)=>j!==i && x.name===name)) throw Error('请填写不重复的奖项名称');
      const selected=selectedTags(f);
      if (selected.some(t=>!counts.has(t))) throw Error('请取消已失效的标签并核对参与范围');
      draft.prizes[i]={name,gift:f.get('gift').trim(),quota:+f.get('quota'),batch:+f.get('batch'),
        tier:+f.get('tier'),motion:+f.get('motion'),allow_repeat:f.has('repeat'),tags:selected,match_all:f.get('match_all')==='1'};
      edited=true; prizesHTML();
    });
  if (!tags.length) return;
  const refresh=()=>{
    const form=new FormData($('editor'));
    const selected=new Set(selectedTags(form));
    const all=form.get('match_all')==='1';
    const count=draft.people.filter(person=>{
      if (!selected.size) return true;
      const labels=person.tags.length?person.tags:[''];
      if (!all) return labels.some(t=>selected.has(t));
      return labels.filter(t=>selected.has(t)).length===selected.size;
    }).length;
    $('matchCount').textContent=count+' 人可参与';
    $('matchCount').classList.toggle('textRed',!count);
  };
  $('tagScope').onchange=refresh;
  $('clearTags').onclick=()=>{
    for (const box of $('tagScope').querySelectorAll('input:checked')) box.checked=false;
    refresh();
  };
  refresh();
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
  if (!practice && !draft.people.length) throw Error('请先添加人员或导入名单');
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
      '<small>'+esc(who.code)+'　'+esc(tagText(who))+'　 第 '+r.round+' 轮</small>'+
      (r.void_reason?'<small class="textRed">已作废 · '+esc(r.void_reason)+'</small>':'')+'</div>'+
      (allowVoid&&!data.pending&&!r.void_reason?button('void','作废','textRed','data-i="'+r.index+'"'):'')+'</div>';
  }).join('') || '<p class="empty">暂无已确认的中奖记录</p>';
}
function summaryPage(data) {
  summary=data;
  route('summary','<h1>'+esc(data.title)+'</h1><p class="hint">已保存 · '+esc(data.updated)+'</p>'+
    (data.pending?'<p class="pending">已锁定待揭晓轮次，重播将显示原结果。</p>':'')+
    '<div class="box">'+data.prizes.map((p,i)=>'<div class="row">'+badge(p.tier)+'<span class="item">'+esc(p.name)+
      '<small>'+esc([p.gift,scopeText(p)].filter(Boolean).join(' · '))+'</small></span><b>'+data.counts[i]+' / '+p.quota+'</b></div>').join('')+'</div>'+
    '<div class="sectionHead"><h2>中奖明细</h2>'+button('people','参与名单','link')+'</div><div class="box">'+
    recordsHTML(data,true)+'</div><div class="sectionHead">'+button('copy','复用为新场','link')+button('new','新建活动','link')+'</div>',
    button('export','导出明细','sub')+button('resume',data.pending?'重播原结果':'继续抽奖','gold'));
}
async function download(template) {
  const data=await send(template?'template':'export',{roleTheme:draft.roleTheme});
  downloadFile(decodeBase64(data.csv),'text/csv;charset=utf-8',template?'NOVA-名单模板.csv':'NOVA-中奖明细-'+summary.key.slice(0,8)+'.csv');
}
function decodeBase64(data) {
  const binary=atob(data);
  const bytes=new Uint8Array(binary.length);
  for (let i=0;i<binary.length;i++) bytes[i]=binary.charCodeAt(i);
  return bytes;
}
function downloadFile(data,type,filename) {
  const url=URL.createObjectURL(new Blob([data],{type}));
  const a=document.createElement('a');
  a.href=url; a.download=filename;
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
  $('identity').innerHTML=(data.practice?'<em>彩排</em> ':'')+
    (data.logo?'<img src="data:image/png;base64,'+data.logo+'" alt="">':'')+
    esc(data.brand)+'<span>'+esc(data.title)+'</span>';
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
    esc(w.code)+(w.tags.length?' · '+esc(tagText(w)):'')+'</small></div>').join('')+'</div>'+
    '<div class="controls"><div class="stats">已抽 '+s.awarded+' / '+s.quota+'　·　本轮 '+s.count+' 人</div>'+primary+
    '<div class="aux">'+(spin?button('cancel','取消本轮','link'):idle?
      button('changeMotion',motions[s.motion]+' ▾','link')+button('wall','中奖名单','link'):
      win?button('wall','中奖名单','link'):'')+'</div></div>';
}
async function action(name,i) {
  switch(name) {
    case 'close': closeSheet(); break;
    case 'roleTheme': themeSheet(); break;
    case 'chooseTheme': await chooseTheme(Object.keys(roleThemes)[i]); break;
    case 'quality': qualitySheet(); break;
    case 'chooseQuality': await chooseQuality(qualities[i]); break;
    case 'template': await download(true); break;
    case 'saveRoster': saveRoster(); break;
    case 'library': case 'backToLibrary': await rosterLibrary(); break;
    case 'scanRoster': scanSheet(); break;
    case 'scanCamera': case 'scanAlbum': $(name).click(); break;
    case 'importRosters': $('transferFile').click(); break;
    case 'exportRosters': await exportRosters(savedRosters); break;
    case 'exportRoster': await exportRosters([savedRosters[i]]); break;
    case 'useRoster': await useRoster(savedRosters[i]); break;
    case 'deleteRoster': {
      const item=savedRosters[i];
      sheet('删除名单','<p>删除名单库中的「'+esc(item.key)+'」（'+esc(item.count)+' 人）？当前草稿和历史活动不受影响。</p>',
        '确认删除',async()=>{await rosterDB.change(item,true);await rosterLibrary();},true);
      break;
    }
    case 'paste':
      sheet('粘贴名单','<p>每行填写一个姓名或昵称，自动分配编号。也可以粘贴含编号、姓名表头的 Excel 表格。</p>'+
        (draft.people.length?'<label class="check"><input type="checkbox" name="replace">替换现有名单（默认追加）</label>':'')+
        '<textarea name="names" rows="7" required placeholder="林雨桐\n何沐阳\n叶星辰"></textarea>','导入名单',
        async f=>applyRoster(await send('paste',{text:f.get('names'),replace:f.has('replace'),roleTheme:draft.roleTheme}),'粘贴名单'));
      break;
    case 'addPerson': editPerson(draft.people.length); break;
    case 'editPerson': editPerson(i); break;
    case 'removePerson': {
      const p=draft.people[i];
      sheet('删除人员','<p>确认从本场名单中删除「'+esc(p.title)+' · '+esc(p.code)+'」？</p>',
        '确认删除',async()=>applyRoster(await send('remove_person',{index:i})),true);
      break;
    }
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
      sheet('作废中奖记录','<p>将退回该档一个名额，保留原记录。此人本场不再参与抽奖。</p>'+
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
  if (e.target===$('sheet') && $('fields').querySelector('.choice')) return closeSheet();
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
  let saved;
  try { saved=localStorage.getItem(qualityKey); } catch { /* Storage is optional for rehearsals. */ }
  applyQuality(qualities.find(q=>q.key===saved) || defaultQuality);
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
