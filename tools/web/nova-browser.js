'use strict';

window.NOVAWeb = {
  writable: false,
  sharing: '',
  share(action,body) {
    // Only the bundled, loopback-only server implements the control endpoint.
    const request={result:''};
    if (location.hostname!=='127.0.0.1' || !this.writable) {
      request.result=JSON.stringify({issue:'请从本机 NOVA 服务打开电脑版网页'});
      return request;
    }
    const code=JSON.parse(body).code;
    if(action==='start') this.sharing=code;
    if(action==='stop' && this.sharing===code) this.sharing='';
    const controller=new AbortController();
    const timer=setTimeout(()=>controller.abort(),7000);
    fetch('/share/'+action,{method:'POST',headers:{'X-NOVA-Share':'1','Content-Type':'application/json'},
      body, redirect:'error',credentials:'omit',mode:'same-origin',keepalive:action==='stop',signal:controller.signal})
      .then(r=>r.json()).then(data=>{
        if(action==='start' && data.url && this.sharing!==code) this.share('stop',JSON.stringify({code}));
        if(this.sharing===code && (data.active===false || (action==='start' && data.issue))) this.sharing='';
        request.result=JSON.stringify(data);
      }).catch(()=>request.result=JSON.stringify({issue:'无法连接本机 NOVA 服务，请重新启动服务。'}))
      .finally(()=>clearTimeout(timer));
    return request;
  },
  pick(accept, maxBytes, done) {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = accept;
    input.oncancel = () => done('');
    input.onchange = async () => {
      const file = input.files[0];
      if (!file) return done('');
      if (file.size > maxBytes) return done('', '文件超过 ' + (maxBytes / 1048576) + ' MB');
      let data;
      try { data = await file.arrayBuffer(); }
      catch { return done('', '无法读取文件，请重试'); }
      done(file.name, '', data);
    };
    input.click();
  },
};
window.addEventListener('pagehide',()=>{
  if (NOVAWeb.sharing) NOVAWeb.share('stop',JSON.stringify({code:NOVAWeb.sharing}));
});

// IDBFS is a per-tab snapshot. Never let two tabs commit different results.
if (navigator.locks) {
  navigator.locks.request('nova-lottery-events', { ifAvailable: true }, lock => {
    if (!lock) {
      // Music and quality preferences use the same virtual drive as the draw log.
      // Keep a second instance from writing an older snapshot over this one.
      const block = () => {
        const dialog = document.createElement('dialog');
        dialog.style.cssText = 'max-width:28em;padding:2em;border:1px solid #455380;border-radius:18px;background:#101b37;color:#f0f3ff;font:18px/1.7 sans-serif';
        dialog.textContent = '另一个标签页已打开 NOVA。请在原标签页继续，或关闭原页面后刷新此页。';
        dialog.addEventListener('cancel', e => e.preventDefault());
        document.body.appendChild(dialog);
        dialog.showModal();
      };
      if (document.body) block();
      else document.addEventListener('DOMContentLoaded', block, { once: true });
      return;
    }
    window.NOVAWeb.writable = true;
    return new Promise(() => {}); // Released by the browser on navigation or close.
  });
}
window.addEventListener('pageshow', e => { if (e.persisted) location.reload(); });
