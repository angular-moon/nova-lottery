'use strict';

window.NOVAWeb = {
  writable: false,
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
