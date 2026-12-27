extends RefCounted

# Static page shared by the desktop listener and the PC browser's local server.
# The roster and capability must never appear in this public response.
const HTML := """<!doctype html>
<html lang="zh-CN"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer"><title>NOVA · 接收名单</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#080d1d;color:#ecf1ff;font:16px/1.65 system-ui,sans-serif}
main{max-width:460px;margin:8vh auto;padding:20px}header{letter-spacing:.25em;font-weight:700;color:#ffda89}
section{background:#101b33;border:1px solid #2d3b56;border-radius:22px;padding:22px;margin:18px 0}
h1{font-size:25px;margin:0;overflow-wrap:anywhere}p,small{color:#b7c5dd}small{display:block;font-size:14px}
button,textarea{font:inherit;border-radius:12px;padding:12px;border:1px solid #455574;background:#192745;color:white;width:100%;margin-top:12px}
button.primary{color:#12172b;font-weight:650;background:#ffda89;border-color:#ffda89}button:disabled{opacity:.55}
#status{color:#82e2d4;margin:10px 0}textarea{height:86px}
</style></head><body>
<main><header>NOVA</header><section>
<h1 id="name">接收电脑名单</h1>
<p id="app">使用 Android 应用时，可直接在 NOVA 的「名单库」点「扫码接收」，对准电脑上的二维码。</p>
<p id="status" role="status">仅可领取一次，请确认这是你电脑上的二维码。</p>
<button id="receive" class="primary">接收名单</button>
<div id="result" hidden>
<p>点「复制名单」，返回 NOVA，打开「名单库」→「扫码接收」，粘贴并确认导入。</p>
<button id="copy" class="primary">复制名单</button>
<textarea readonly hidden id="fallback" aria-label="名单内容" spellcheck="false" autocomplete="off"></textarea>
<button id="save">下载 JSON</button>
<p>无法复制时，可下载文件，再在名单库点「导入名单」。</p>
</div></section>
<small>仅在可信局域网使用。人员信息为明文，请勿转发二维码。导入后请关闭本页并清理剪贴板或下载文件。</small></main>
<script>
'use strict';
const el=id=>document.getElementById(id);
let key=location.hash.slice(1), data='';
history.replaceState(null,'',location.pathname);
const expire=()=>{
  el('status').textContent='二维码无效、已领取或已过期，请在电脑端重新分享。';
  el('receive').hidden=true;
};
if(!/^[A-Za-z0-9_-]{12}$/.test(key)) expire();
el('receive').onclick=async()=>{
  el('app').hidden=true;
  el('receive').disabled=true;
  const timer=new AbortController();
  const limit=setTimeout(()=>timer.abort(),15000);
  try{
    const res=await fetch('/roster',{method:'POST',headers:{'X-Nova-Key':key},credentials:'omit',redirect:'error',signal:timer.signal});
    key='';
    if(!res.ok) return expire();
    const text=await res.text(), packet=JSON.parse(text);
    if(packet.format!=='nova-rosters'||packet.version!==2||packet.rosters.length!==1) return expire();
    const roster=packet.rosters[0];
    el('name').textContent=roster.title;
    el('status').textContent='已接收 '+roster.people.length+' 人 · 二维码已失效';
    data=text;
    el('receive').hidden=true;
    el('result').hidden=false;
  }catch{expire()}finally{clearTimeout(limit)}
};
el('copy').onclick=async()=>{
  const box=el('fallback');
  box.value='NOVA1:'+data;
  let done=false;
  try{
    if(navigator.clipboard){await navigator.clipboard.writeText(box.value);done=true}
    else{box.hidden=false;box.focus();box.select();box.setSelectionRange(0,box.value.length);done=document.execCommand('copy')}
  }catch{}
  box.hidden=done;
  if(!done){box.focus();box.select()}
  el('status').textContent=done?'已复制，请返回 NOVA 的「扫码接收」':'请长按全选并复制，或下载 JSON 文件。';
};
el('save').onclick=()=>{
  const link=document.createElement('a');
  link.href=URL.createObjectURL(new Blob([data],{type:'application/json'}));
  link.download='NOVA-名单-扫码接收.json';
  document.body.append(link);link.click();link.remove();
  setTimeout(()=>URL.revokeObjectURL(link.href),30000);
};
addEventListener('pagehide',()=>{key='';data='';el('fallback').value='';el('name').textContent='接收电脑名单';el('result').hidden=true;expire()});
</script></body></html>"""
