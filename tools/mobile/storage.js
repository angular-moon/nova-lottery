'use strict';

// IDB serializes read/write transactions across tabs, including non-HTTPS LAN
// previews where Web Locks cannot be used. Resolve only after commit.
const mobileDB = (() => {
  let opening;
  function open() {
    if (!opening) opening = new Promise((resolve, reject) => {
      const req = indexedDB.open('nova-phone-v1', 1);
      req.onupgradeneeded = () => req.result.createObjectStore('events', {keyPath:'key'});
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(new Error('无法打开手机存档，请允许网站存储'));
    });
    return opening;
  }

  async function transact(mode, work) {
    const db = await open();
    return new Promise((resolve, reject) => {
      const tx = db.transaction('events', mode);
      let output, issue;
      tx.oncomplete = () => resolve(output);
      tx.onabort = () => reject(new Error(issue || '存档未写入，请检查手机可用空间和网站存储权限'));
      work(tx.objectStore('events'), v => { output = v; }, message => { issue = message; tx.abort(); });
    });
  }

  const get = key => transact('readonly', (store, done, fail) => {
    const req = store.get(key);
    req.onsuccess = () => req.result ? done(req.result) : fail('此活动已删除，请刷新历史活动');
  });
  function change(record, remove = false) {
    return transact('readwrite', (store, done, fail) => {
      const req = store.get(record.key);
      req.onsuccess = () => {
        const current = req.result?.revision || 0;
        if (current !== record.revision - (remove ? 0 : 1)) {
          fail('活动已在另一页面更新，操作已停止。请从历史活动重新载入。');
          return;
        }
        if (remove) store.delete(record.key);
        else store.put({...record, stamp: Date.now()});
      };
    });
  }
  const list = () => transact('readonly', (store, done) => {
    const entries = [];
    const cursor = store.openCursor();
    cursor.onsuccess = () => {
      const c = cursor.result;
      if (!c) { done(entries.sort((a,b) => b.stamp - a.stamp)); return; }
      const {payload, ...summary} = c.value;
      entries.push(summary);
      c.continue();
    };
  });
  return {get, list, change};
})();
