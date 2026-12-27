'use strict';

// IDB serializes read/write transactions across tabs, including non-HTTPS LAN
// previews where Web Locks cannot be used. Resolve only after commit.
function mobileArchive(database, collection, label) {
  let opening;
  function open() {
    if (!opening) opening = new Promise((resolve, reject) => {
      const req = indexedDB.open(database, 1);
      req.onupgradeneeded = () => req.result.createObjectStore(collection, {keyPath:'key'});
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(new Error('无法打开手机存档，请允许网站存储'));
    });
    return opening;
  }

  async function transact(mode, work) {
    const db = await open();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(collection, mode);
      let output, issue;
      tx.oncomplete = () => resolve(output);
      tx.onabort = () => reject(new Error(issue || '存档未写入，请检查手机可用空间和网站存储权限'));
      work(tx.objectStore(collection), v => { output = v; }, message => { issue = message; tx.abort(); });
    });
  }

  const get = (key, optional=false) => transact('readonly', (store, done, fail) => {
    const req = store.get(key);
    req.onsuccess = () => req.result || optional ? done(req.result) : fail(label+'已删除，请刷新后重试');
  });
  function change(record, remove=false, expected=remove ? record.revision : record.revision-1) {
    return transact('readwrite', (store, done, fail) => {
      const req = store.get(record.key);
      req.onsuccess = () => {
        const current = req.result?.revision || 0;
        if (current !== expected) {
          fail(label+'已在另一页面更新，请重新载入。');
          return;
        }
        if (remove) store.delete(record.key);
        else store.put({...record, stamp: Date.now()});
      };
    });
  }
  // Imported names were previewed earlier. Never replace a name that another
  // tab claimed in the meantime, even if it conflicts only with the last row.
  const insertAll = records => transact('readwrite', (store, done, fail) => {
    const stamp = Date.now();
    try {
      for (const record of records) {
        const req = store.add({...record,stamp});
        req.onerror = () => {
          if (req.error.name==='ConstraintError') fail(label+'名称已被占用，请重新导入。');
        };
      }
    } catch { fail(label+'未写入，请检查可用空间和网站存储权限'); }
  });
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
  return {get, list, change, insertAll};
}

const mobileDB = mobileArchive('nova-phone-v1', 'events', '活动');
const rosterDB = mobileArchive('nova-phone-rosters-v1', 'rosters', '名单');
