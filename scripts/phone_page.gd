extends RefCounted

# The same static page is served to every phone. Pairing credentials are
# supplied by the user or URL fragment and live only in the page's memory.
static func html() -> String:
	return r"""<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<meta name="theme-color" content="#080d20">
<meta name="referrer" content="no-referrer">
<link rel="icon" href="data:,">
<title>NOVA · 主持人遥控器</title>
<style>
:root{color-scheme:dark;--gold:#ffdb93;--edge:#344465;--muted:#acbad8;--tone:#ffdb93}
*{box-sizing:border-box}
[hidden]{display:none!important}
body{margin:0;color:#f4f6ff;font:16px/1.4 system-ui,"PingFang SC","Microsoft YaHei",sans-serif;
 background:radial-gradient(ellipse at 90% 28%,#391e553d,transparent 58%),radial-gradient(ellipse at 0% 40%,#1d4b863d,transparent 58%),#080d20}
main{min-height:100vh;min-height:100svh;max-width:504px;margin:auto;display:flex;flex-direction:column;
 padding:14px 20px;padding:max(12px,env(safe-area-inset-top)) max(16px,env(safe-area-inset-right)) max(16px,env(safe-area-inset-bottom)) max(16px,env(safe-area-inset-left))}
header,footer,.row,.brand,.link,.sound,.switch,.prize{display:flex;align-items:center}
header,footer,.row{justify-content:space-between;gap:10px}
header{min-height:54px;border-bottom:1px solid #2c3955}
.brand{gap:9px;color:var(--gold);font-size:19px;font-weight:650;letter-spacing:.22em}
.link{gap:8px;color:var(--muted);font-size:13px}
.link:before{content:"";width:7px;height:7px;border-radius:50%;background:currentColor;box-shadow:0 0 10px currentColor}
.on{color:#75ebc7}
.warn{color:#ffb79d}
button,input{font:inherit;color:inherit}
button{display:block;cursor:pointer;touch-action:manipulation;user-select:none;-webkit-user-select:none;
 background:#16223e;border:1px solid var(--edge);border-radius:15px;min-height:48px;padding:0 14px}
button:not(:disabled):active{filter:brightness(.83);transform:scale(.97)}
button:disabled{cursor:default;opacity:.38}
button:focus-visible,input:focus{outline:2px solid var(--gold);outline-offset:3px}
button svg{width:22px;height:22px;fill:none;stroke:currentColor;stroke-linecap:round;stroke-linejoin:round;stroke-width:1.8}
.main{width:100%;min-height:72px;color:#3e250a;border-color:#fff0bd;letter-spacing:.08em;font-size:22px;font-weight:750;
 background:linear-gradient(113deg,#ffedba,#ffd587 55%,#f3ae58);box-shadow:0 8px 34px #ffc87821}
.main:disabled{color:#b7c7e2;opacity:1;background:#1b2846;border-color:var(--edge);box-shadow:none}
section{margin:auto 0;text-align:center}
.field{color:var(--muted);font-size:14px}
.orbit{color:var(--tone);width:100%;height:100%;overflow:visible;pointer-events:none}
#setup{padding:22px 10px}
#setup .orbit{height:clamp(90px,19vh,154px)}
h1{font-size:26px;letter-spacing:.04em;margin:18px 0 8px}
form{margin:26px auto 0;max-width:340px}
input{width:100%;height:60px;text-align:center;background:#0d1630;border:1px solid #43547a;border-radius:15px;
 font:600 21px ui-monospace,monospace;text-transform:uppercase;letter-spacing:.18em;padding-left:.18em}
input::placeholder{font:400 16px system-ui;letter-spacing:.05em;color:#95a8cd}
form .main{margin-top:16px;min-height:60px;font-size:19px}
#deck{padding:16px 0 0}
.row{text-align:left;padding:0 3px}
#event{display:block;overflow-wrap:anywhere;font-weight:600;font-size:17px}
#mode{display:inline-block;margin-top:4px;font-size:13px;letter-spacing:.08em;color:var(--gold)}
#mode.practice{color:#94e8ff}
.sound{flex:none;gap:5px;font-size:14px;padding:0 11px}
.sound svg{width:18px}
.prize{position:relative;flex-direction:column;justify-content:center;min-height:clamp(210px,38vh,322px);
 margin:14px 0 18px;padding:16px 0;border:1px solid #364361;border-radius:24px;
 background:radial-gradient(ellipse at center,#273758 0%,#132041 50%,#0c152c 90%);overflow:hidden}
.prize .orbit{position:absolute;width:125%;height:auto;opacity:.35;
 mask-image:radial-gradient(ellipse 43% 48%,#0003,#0007 45%,#000 85%)}
.grade{position:relative;font-weight:750;letter-spacing:.15em;color:var(--tone);font-size:16px}
.switch{position:relative;width:100%;padding:0 9px;gap:5px;margin:12px 0;justify-content:space-between}
.switch button{min-width:46px;height:52px;display:grid;place-items:center;padding:0;border-radius:16px;color:var(--tone)}
#prize{font-size:clamp(21px,6.8vw,32px);font-weight:750;letter-spacing:.025em;text-wrap:balance;overflow-wrap:anywhere;
 text-shadow:0 2px 12px #050921;line-height:1.28}
#gift{position:relative;max-width:90%;overflow-wrap:anywhere;color:#ecf1ff;font-size:16px}
#counter{position:relative;color:var(--tone);margin-top:14px;font-size:14px;letter-spacing:.06em}
#hint,#note{min-height:24px;font-size:14px;margin:0 auto 11px;color:var(--muted)}
#note{color:#ffca99;margin:12px auto 0}
#note:empty{display:none}
/* Reserve the cancel slot so the main control stays under the thumb across phases. */
.secondary{height:60px;padding-top:12px}
#cancel{background:none;border:0;color:#ffb8a9;width:100%}
footer{min-height:46px;font-size:13px;color:#96a9cc;padding-left:3px}
#forget{color:var(--muted);background:none;border:0;font-size:14px;padding:0 6px}
@media(max-height:675px){
 .prize{min-height:186px;margin:11px 0;padding:10px 0}.main{min-height:60px}#deck{padding-top:10px}header{min-height:44px}
 .secondary{height:50px;padding-top:2px}#counter{margin-top:8px}#event{font-size:15px;line-height:1.24}.switch{margin:8px 0}
}
@media(max-height:450px) and (min-width:600px){
 main{max-width:810px;padding-top:4px;padding-bottom:4px}header{min-height:40px}
 #deck{display:grid;grid-template-columns:1fr 1fr;grid-template-rows:auto 1fr;gap:6px 20px;padding-top:8px}
 .row{grid-column:2}.prize{grid-column:1;grid-row:1/3;margin:0;min-height:164px}
 .actions{align-self:center}.main{min-height:54px}#hint{margin-bottom:4px}
 #prize{font-size:24px}#setup .orbit{display:none}#setup{padding:4px 0}h1,form{margin:6px auto}
}
</style>
</head>
<body>
<svg width="0" height="0" style="position:absolute" aria-hidden="true">
 <symbol id="nova" viewBox="-23 -23 46 46">
  <path fill="currentColor" d="M0-21 3-4 16 0 3 3 0 21-3 4-16 0-3-4Z"/>
  <ellipse rx="22" ry="6.5" stroke="currentColor" stroke-width="1.4" transform="rotate(-29)" fill="none"/>
  <path fill="#fff" d="M13-20 14-16 18-15 14-14 13-10 12-14 8-15 12-16Z"/>
 </symbol>
 <symbol id="rings" viewBox="-190 -102 380 204">
  <defs><radialGradient id="sun"><stop offset="55%" stop-color="#080d20"/><stop offset="58%" stop-color="currentColor"/><stop offset="67%" stop-color="currentColor" stop-opacity=".28"/><stop offset="100%" stop-color="currentColor" stop-opacity="0"/></radialGradient></defs>
  <circle r="88" fill="url(#sun)"/>
  <g fill="none" stroke="currentColor" transform="rotate(-19)">
   <ellipse rx="181" ry="41" opacity=".42"/><ellipse rx="153" ry="34" opacity=".66"/>
   <ellipse rx="126" ry="25" stroke-width="2"/><ellipse rx="109" ry="18" opacity=".6"/>
   <path d="M-155 0Q0 49 155 0Q0 57-155 0" fill="currentColor"/>
  </g>
  <g fill="currentColor"><circle cx="147" cy="-21" r="3"/><circle cx="-111" cy="68" r="3"/><circle cx="-116" cy="-46" r="1.5"/><circle cx="111" cy="50" r="1.5"/></g>
  <use href="#nova" x="-89" y="-79" width="24" height="24"/><use href="#nova" x="69" y="52" width="31" height="31"/>
 </symbol>
</svg>
<main>
 <header>
  <div class="brand"><svg width="35" height="35" aria-hidden="true"><use href="#nova"/></svg>NOVA</div>
  <span id="link" class="link" role="status">等待配对</span>
 </header>
 <section id="setup">
  <svg class="orbit" aria-hidden="true"><use href="#rings"/></svg>
  <h1>主持人遥控器</h1>
  <div class="field">与电脑连接同一局域网<br>输入控制台显示的配对码</div>
  <form id="pair" autocomplete="off">
   <input id="code" type="password" inputmode="text" maxlength="14" required placeholder="10 位配对码" aria-label="配对码" autocomplete="off" spellcheck="false" autocapitalize="characters">
   <button class="main" id="join">连接舞台</button>
  </form>
 </section>
 <section id="deck" hidden>
  <div class="row">
   <div><span id="event"></span><span id="mode"></span></div>
   <button id="audio" class="sound" disabled>
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 9h4l6-5v16l-6-5H3Z"/><path id="wave"/></svg><span id="sound"></span>
   </button>
  </div>
  <div class="prize" aria-live="polite">
   <svg class="orbit" viewBox="-190 -102 380 204" aria-hidden="true"><use href="#rings" x="-190" y="-102" width="380" height="204"/></svg>
   <div id="grade" class="grade"></div>
   <div class="switch">
    <button id="prev" aria-label="上一奖项" disabled><svg viewBox="0 0 24 24"><path d="m15 5-7 7 7 7"/></svg></button>
    <div id="prize"></div>
    <button id="next" aria-label="下一奖项" disabled><svg viewBox="0 0 24 24"><path d="m9 5 7 7-7 7"/></svg></button>
   </div>
   <div id="gift"></div><div id="counter"></div>
  </div>
  <div class="actions">
   <div id="hint" role="status"></div>
   <button class="main" id="draw" disabled>请稍候</button>
   <div class="secondary"><button id="cancel" hidden disabled>取消本轮</button></div>
  </div>
 </section>
 <div id="note" role="status"></div>
 <footer><span>星耀盛典 · 手机遥控</span><button id="forget" hidden>断开连接</button></footer>
</main>
<script>
(() => {
 'use strict';
 const el = id => document.getElementById(id);
 const write = (id, value) => {
   const node = el(id);
   if (node.textContent !== value) node.textContent = value;
 };
 const phases = {
   paused: ['等待舞台', '请在电脑上进入抽奖舞台'],
   loading: ['准备中', '舞台正在准备'],
   idle: ['开始抽奖', '确认奖项和人数后开始', 'start'],
   spin: ['锁定并揭晓', '穿梭中，锁定后无法取消', 'lock'],
   reveal: ['正在开奖', '请等待卡牌翻面'],
   win: ['下一轮', '确认本轮结果后进入下一轮', 'advance'],
   reset: ['切换中', '正在准备下一轮']
 };
 let key = '', state = null, request = null, timer, cooldown, guardUntil = 0;
 let ready = false, sending = false, pressed = null, statusUntil = 0, reconnecting = false;
 function status(text, style = '') {
   write('link', text);
   el('link').className = 'link ' + style;
 }
 function notice(text) {
   write('note', text);
   statusUntil = Date.now() + 2500;
 }
 function update() {
   const active = !!key;
   el('setup').hidden = !!state;
   el('deck').hidden = !state;
   el('forget').hidden = !active;
   el('join').disabled = el('code').disabled = active;
   write('join', active ? '正在连接…' : '连接舞台');
   if (!state) return;
   const s = state, phase = s.phase;
   const [main, hint, action] = phases[phase];
   const live = ready && !sending && !document.hidden && Date.now() >= guardUntil;
   const stage = !['paused','loading'].includes(phase);
   const tone = {SP:'#ffcd75', UR:'#ffe091', SSR:'#dfacff', SR:'#97eaff'}[s.grade];
   document.documentElement.style.setProperty('--tone', tone || '#ffdb93');
   write('event', s.title || 'NOVA');
   write('mode', stage ? (s.rehearsal ? '彩排模式' : '正式活动') : '主持人遥控器');
   el('mode').className = s.rehearsal ? 'practice' : '';
   write('grade', stage ? s.grade : 'NOVA');
   write('prize', stage ? s.prize : main);
   write('gift', stage ? s.gift : '');
   write('counter', stage && s.count > 0 ? '本轮 ' + s.count + ' 人' : '');
   write('sound', s.muted ? '开音效' : '静音');
   el('wave').setAttribute('d', s.muted ? 'M17 9l5 6m-5 0 5-6' : 'M17 9q3 3 0 6M20 6q6 6 0 12');
   el('audio').disabled = !live || !stage;
   el('prev').disabled = el('next').disabled = !live || !s.switchable || phase !== 'idle';
   el('cancel').hidden = phase !== 'spin';
   el('cancel').disabled = !live || phase !== 'spin';
   el('draw').disabled = !live || !action || !s.available;
   write('draw', main);
   write('hint', !ready ? '等待同步，请勿重复操作' :
     phase === 'idle' && !s.available ? '本档暂无可抽名额，请核对奖项' : hint);
 }
 function suspend() {
   clearTimeout(timer);
   clearTimeout(cooldown);
   if (request) request.abort();
   request = null;
   sending = ready = false;
   pressed = null;
 }
 function disconnect(message) {
   suspend();
   key = '';
   state = null;
   guardUntil = 0;
   reconnecting = false;
   el('code').value = '';
   status('等待配对');
   notice(message);
   update();
 }
 // Keep only the latest request. Commands are never queued or retried.
 async function sync(action) {
   if (!key || document.hidden || sending) return;
   clearTimeout(timer);
   if (request) request.abort();
   const ticket = request = new AbortController();
   const timeout = setTimeout(() => ticket.abort(), 2800);
   const options = {headers:{'X-Nova-Key':key}, cache:'no-store', mode:'same-origin',
     credentials:'omit', redirect:'error', signal:ticket.signal};
   let delay = 850;
   if (action) {
     sending = true;
     options.method = 'POST';
     options.headers['Content-Type'] = 'application/json';
     options.body = JSON.stringify({action, revision:state.revision});
     update();
   }
   try {
     const reply = await fetch(action ? '/command' : '/state', options);
     if (request !== ticket) return;
     if (reply.status === 401 || reply.status === 403) {
       disconnect('配对码无效或已过期，请重新配对');
       return;
     }
     if (reply.status === 409 && action) {
       ready = false;
       status('正在同步');
       notice('舞台状态已变化，本次操作未执行');
       delay = 50;
       return;
     }
     if (!reply.ok) throw Error();
     const next = await reply.json();
     if (request !== ticket) return;
     if (!next || !Object.prototype.hasOwnProperty.call(phases, next.phase) || typeof next.revision !== 'string') throw Error();
     state = next;
     ready = true;
     status('已连接', 'on');
     if (reconnecting || Date.now() >= statusUntil) write('note', '');
     reconnecting = false;
     if (['spin','reveal','reset','loading','win'].includes(next.phase)) delay = 450;
   } catch (_) {
     if (request !== ticket) return;
     ready = false;
     reconnecting = true;
     status('重新连接中', 'warn');
     notice(action ? '未收到确认，请先核对舞台结果' : '连接中断，请检查局域网与电脑端遥控开关');
     delay = 1500;
   } finally {
     clearTimeout(timeout);
     if (request === ticket) {
       request = null;
       sending = false;
       update();
       timer = setTimeout(() => sync(), delay);
     }
   }
 }
 for (const id of ['draw','prev','next','cancel','audio']) {
   const button = el(id);
   button.onpointerdown = () => { pressed = {id, revision:button.disabled ? null : state.revision}; };
   button.onpointercancel = () => { pressed = null; };
   button.onclick = event => {
     const stale = pressed && event.detail && (pressed.id !== id || pressed.revision !== state.revision);
     pressed = null;
     if (stale || !ready || button.disabled || sending || Date.now() < guardUntil) return;
     const action = id === 'draw' ? phases[state.phase][2] : id;
     if (!action) return;
     const guard = id === 'draw' || id === 'cancel' ? 720 : 260;
     guardUntil = Date.now() + guard;
     clearTimeout(cooldown);
     cooldown = setTimeout(update, guard + 5);
     sync(action);
   };
 }
 function pair(input) {
   if (key) return;
   const candidate = input.replace(/[\s-]/g,'').toUpperCase();
   if (!/^[0-9A-F]{10}$/.test(candidate)) {
     notice('请填写完整的 10 位配对码');
     return;
   }
   key = candidate;
   el('code').value = '';
   notice('');
   status('连接中');
   update();
   sync();
 }
 el('pair').onsubmit = event => {event.preventDefault(); pair(el('code').value);};
 el('forget').onclick = () => disconnect('已断开本机连接');
 function resume() {
   if (!key) return;
   suspend();
   status('正在同步');
   update();
   if (!document.hidden) sync();
 }
 document.addEventListener('visibilitychange', resume);
 window.addEventListener('pagehide', suspend);
 window.addEventListener('pageshow', event => {if (event.persisted) resume();});
 function scan() {
   if (!location.hash) return;
   const fragment = location.hash.slice(1);
   history.replaceState(null, '', location.pathname);
   disconnect('');
   pair(fragment);
 }
 window.addEventListener('hashchange', scan);
 scan();
})();
</script>
</body>
</html>"""
