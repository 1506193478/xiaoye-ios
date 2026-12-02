/*!
 * Shim.js — 小野 iOS 版 electronAPI 仿真层
 * 于 atDocumentStart 注入（WKUserScript），先于渲染层 bundle 执行。
 * 渲染层照常调用 window.electronAPI.*，本层把 invoke 桥接到原生 WKScriptMessageHandler。
 */
(function () {
  'use strict';
  if (window.__yushangShimLoaded) return;
  window.__yushangShimLoaded = true;

  // 环境探测：WKWebView 中存在 webkit.messageHandlers
  var yushangHasNative =
    typeof window.webkit !== 'undefined' &&
    window.webkit.messageHandlers &&
    typeof window.webkit.messageHandlers.ysNative !== 'undefined';

  // ---------- 脚本错误上报（捕获期，能抓到资源加载失败） ----------
  function yushangPostLog(msg) {
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.log) {
        window.webkit.messageHandlers.log.postMessage(msg);
      }
    } catch (e) { /* 静默 */ }
  }
  window.addEventListener('error', function (e) {
    var msg = (e && e.message) ? e.message : '';
    var src = (e && e.target && e.target.src) ? e.target.src : '';
    yushangPostLog('error: [yh5err] ' + (msg || ('resource fail ' + src)));
  }, true);
  window.addEventListener('unhandledrejection', function (e) {
    var r = e && e.reason;
    yushangPostLog('error: [yh5rej] ' + (r && r.message ? r.message : String(r)));
  }, true);

  // ---------- invoke 异步桥 ----------
  var yushangNextId = 1;
  var yushangPending = {};   // id -> resolve

  function __invoke(name) {
    var args = Array.prototype.slice.call(arguments, 1);
    if (!yushangHasNative) {
      return Promise.resolve({ ok: false, error: 'no native bridge' });
    }
    return new Promise(function (resolve) {
      var id = yushangNextId++;
      yushangPending[id] = resolve;
      try {
        window.webkit.messageHandlers.ysNative.postMessage({ id: id, name: name, args: args });
      } catch (e) {
        delete yushangPending[id];
        resolve({ ok: false, error: String(e) });
      }
      // 30 秒兜底超时，防止渲染层永久挂起
      setTimeout(function () {
        if (yushangPending[id]) {
          delete yushangPending[id];
          resolve({ ok: false, error: 'native invoke timeout: ' + name });
        }
      }, 30000);
    });
  }

  // 原生回写：第二参可能是 JSON 字符串，也可能已是对象
  window.__ysResolve = function (id, jsonStr) {
    var resolve = yushangPending[id];
    if (!resolve) return;
    delete yushangPending[id];
    var value;
    try {
      value = (typeof jsonStr === 'string') ? JSON.parse(jsonStr) : jsonStr;
    } catch (e) {
      value = { ok: false, error: 'bad native reply: ' + String(e) };
    }
    try { resolve(value); } catch (e) { /* 渲染层回调异常不外泄 */ }
  };

  // ---------- 监听器注册表 ----------
  function yushangMakeListener() {
    var cbs = [];
    function on(cb) {
      if (typeof cb === 'function') cbs.push(cb);
      return function () {
        var i = cbs.indexOf(cb);
        if (i >= 0) cbs.splice(i, 1);
      };
    }
    function fire() {
      var args = arguments;
      cbs.slice().forEach(function (cb) {
        try { cb.apply(null, args); } catch (e) { /* 隔离渲染层回调异常 */ }
      });
    }
    return { on: on, fire: fire };
  }

  var yushangPcapBytesListener = yushangMakeListener();
  var yushangTickListener = yushangMakeListener();
  var yushangCaptureEventListener = yushangMakeListener();
  var yushangFloatStateListener = yushangMakeListener();
  var yushangFloatWinChangedListener = yushangMakeListener();

  // 原生入口：pcap 字节（base64）→ Uint8Array
  window.__ysFeedPcap = function (b64) {
    var bin;
    try { bin = atob(b64); } catch (e) { return; }
    var len = bin.length;
    var bytes = new Uint8Array(len);
    for (var i = 0; i < len; i++) bytes[i] = bin.charCodeAt(i);
    yushangPcapBytesListener.fire(bytes);
  };

  // 原生入口：1 秒 tick
  window.__ysTick = function () {
    yushangTickListener.fire();
  };

  // 原生入口：事件分发
  window.__ysEvent = function (name, payload) {
    switch (name) {
      case 'capture-event': yushangCaptureEventListener.fire(payload); break;
      case 'float-state': yushangFloatStateListener.fire(payload); break;
      case 'floatwin-changed': yushangFloatWinChangedListener.fire(payload); break;
      default: break;
    }
  };

  // ---------- electronAPI ----------
  var electronAPI = {
    isReady: true,

    listDevices: function () {
      return Promise.resolve([
        { id: 'ios0', name: 'iOS VPN', desc: '小野 VPN 隧道' }
      ]);
    },

    startCapture: function (opts) {
      return __invoke('startCapture', opts || {}).then(function (r) {
        // 原生成功返回 {ok:true,linkType:1}
        return r || { ok: false, error: 'empty reply' };
      });
    },

    stopCapture: function () {
      return __invoke('stopCapture').then(function (r) {
        return (r && r.ok !== undefined) ? r : { ok: true };
      });
    },

    capReady: function () {
      return Promise.resolve({ ok: true });
    },

    // iOS 没有 npcap（那是 Windows 抓包驱动），采集由内置 VPN 隧道完成
    checkCapReady: function () {
      return Promise.resolve({
        ready: true,
        npcapReady: true,
        dumpcapPath: 'iOS VPN 隧道',
        linkType: 1
      });
    },

    captureStatus: function () {
      return __invoke('captureStatus').then(function (r) {
        return (r && r.capturing !== undefined) ? r : { capturing: false };
      });
    },

    smartDevices: function () {
      return Promise.resolve({
        devices: [{ id: 'ios0', name: 'iOS VPN', desc: '小野 VPN 隧道', recommend: true }],
        recommendedId: 'ios0'
        // 形状可能需实测微调（未验证）
      });
    },

    detectDevices: function () {
      return Promise.resolve({
        ok: true,
        devices: [{
          id: 'ios0',
          name: 'iOS VPN',
          desc: '小野 VPN 隧道',
          recommend: true,
          probe: { ok: true, port: 8195, hits: 1 }
        }],
        recommendedId: 'ios0',
        recommendedLabel: 'iOS VPN 隧道',
        reason: 'iOS 内置隧道直接采集，无需选网卡'
      });
    },

    probeGamePort: function () {
      return Promise.resolve({ ok: false, error: 'iOS 版无需探测' });
    },

    saveFile: function (opts) {
      return __invoke('saveFile', opts || {}).then(function (r) {
        return (r && r.ok !== undefined) ? r : { ok: true, savedPath: 'iOS-分享' };
      });
    },

    showItemInFolder: function () {
      return Promise.resolve({ ok: true });
    },

    openExternal: function (url) {
      return __invoke('openExternal', url).then(function (r) {
        return (r && r.ok !== undefined) ? r : { ok: true };
      });
    },

    saveResult: function (str) {
      return __invoke('saveResult', String(str)).then(function (r) {
        return (r && r.ok !== undefined) ? r : { ok: true };
      });
    },

    loadResult: function () {
      return __invoke('loadResult').then(function (r) {
        // 返回原始字符串（shim 端原生已把内容序列化为 JSON 字符串字面量）
        return typeof r === 'string' ? r : (r && r.content) || '';
      });
    },

    openNearbyFloat: function () {
      return __invoke('openNearbyFloat').then(function () { return { ok: true }; });
    },
    closeNearbyFloat: function () {
      return __invoke('closeNearbyFloat').then(function () { return { ok: true }; });
    },
    toggleNearbyFloat: function () {
      return __invoke('toggleNearbyFloat').then(function () { return { ok: true }; });
    },
    closeSelfWindow: function () {
      return __invoke('closeSelfWindow').then(function () { return { ok: true }; });
    },
    isNearbyFloatOpen: function () {
      return __invoke('isNearbyFloatOpen').then(function (r) {
        return (r && r.open !== undefined) ? r : { open: false };
      });
    },

    setFloatOpacity: function (p) {
      return __invoke('setFloatOpacity', p).then(function () { return { ok: true }; });
    },
    getFloatOpacity: function () {
      return __invoke('getFloatOpacity').then(function (r) {
        return typeof r === 'number' ? r : 80;
      });
    },

    hotspotOn: function () {
      return Promise.resolve({ ok: false, error: 'iOS 版无需热点' });
    },
    hotspotOff: function () {
      return Promise.resolve({ ok: false, error: 'iOS 版无需热点' });
    },
    hotspotStatus: function () {
      return Promise.resolve({ hotspotActive: false });
    },
    hotspotEnv: function () {
      return Promise.resolve({ hotspotActive: false, clients: [] });
    },

    pcapRecordStart: function () {
      return __invoke('pcapRecordStart').then(function (r) {
        return (r && r.ok !== undefined) ? r : { ok: true, path: 'memory', already: false };
      });
    },
    pcapRecordStop: function () {
      return __invoke('pcapRecordStop').then(function (r) {
        return (r && r.bytes !== undefined) ? r : { ok: true, bytes: 0 };
      });
    },
    pcapRecordStatus: function () {
      return __invoke('pcapRecordStatus').then(function (r) {
        return (r && r.bytes !== undefined) ? r
          : { recording: false, path: 'memory', bytes: 0, error: '', capped: false };
      });
    },

    exportPcap: function () {
      return __invoke('exportPcap').then(function (r) {
        return (r && r.ok !== undefined) ? r : { ok: true, path: '分享面板' };
      });
    },

    notifyCollectionComplete: function (payload) {
      return __invoke('notifyCollectionComplete', payload || {}).then(function () {
        return { ok: true };
      });
    },
    notifyRareSpawn: function (payload) {
      return __invoke('notifyRareSpawn', payload || {}).then(function () {
        return { ok: true };
      });
    },

    getFloatWinState: function () {
      return Promise.resolve({ alwaysOnTop: true, clickThrough: false, hover: false });
    },
    setFloatClickThrough: function () {
      return Promise.resolve({ ok: true });
    },
    setFloatHover: function () {
      return Promise.resolve({ ok: true });
    },
    toggleFloatMini: function () {
      return Promise.resolve({ ok: true });
    },

    // ---------- 监听器（返回取消订阅函数） ----------
    onPcapBytes: function (cb) { return yushangPcapBytesListener.on(cb); },
    onNearbyTick: function (cb) { return yushangTickListener.on(cb); },
    onCaptureEvent: function (cb) { return yushangCaptureEventListener.on(cb); },
    onFloatState: function (cb) { return yushangFloatStateListener.on(cb); },
    onFloatWinChanged: function (cb) { return yushangFloatWinChangedListener.on(cb); },
  };

  window.electronAPI = electronAPI;

  // ---------- 悬浮窗数据轮询（1 秒读 localStorage → floatData） ----------
  // 读 YUSHANG_NEARBY_FLOAT / DUODUO_NEARBY_FLOAT，以及任何以这两个前缀开头的键。
  function yushangCollectFloatJson() {
    try {
      var keys = Object.keys(window.localStorage || {});
      var jsonStr = null;
      // ⚠️ 渲染层实际写入的键是 yushang_NEARBY_FLOAT（小写前缀），必须忽略大小写匹配，
      //    早期按全大写比较导致永远读不到 → 悬浮窗恒为空
      keys.sort();
      keys.forEach(function (k) {
        var lk = String(k).toLowerCase();
        if (lk.indexOf('nearby_float') < 0) return;
        var v = window.localStorage.getItem(k);
        if (typeof v === 'string' && v.length > 0) jsonStr = v;
      });
      if (jsonStr === null) return null;
      return JSON.parse(jsonStr);
    } catch (e) {
      return null;
    }
  }

  if (typeof window.webkit !== 'undefined' &&
      window.webkit.messageHandlers &&
      typeof window.webkit.messageHandlers.floatData !== 'undefined') {
    var yushangLastFloatRaw = '';
    setInterval(function () {
      var obj = yushangCollectFloatJson();
      if (obj === null) return;
      var raw;
      try { raw = JSON.stringify(obj); } catch (e) { return; }
      if (raw === yushangLastFloatRaw) return;   // 无变化不推
      yushangLastFloatRaw = raw;
      try {
        window.webkit.messageHandlers.floatData.postMessage(obj);
      } catch (e) { /* 环境异常静默 */ }
    }, 1000);
  }

  // ---------- iOS 无用 UI 隐藏（PC 工具箱残留：开始之前卡、版本对比卡） ----------
  // H5 是 Vue SPA，元素异步挂载，用 MutationObserver 持续扫描按文本隐藏
  (function () {
    function yushangHideJunk() {
      try {
        // 「开始之前」卡（npcap 安装提示，iOS 用不到）
        document.querySelectorAll('.card').forEach(function (el) {
          var t = el.querySelector('.card-title');
          if (t && t.textContent && t.textContent.indexOf('开始之前') >= 0 &&
              el.style.display !== 'none') {
            el.style.display = 'none';
          }
        });
        // 版本对比卡（夸克网盘「查看最新版本」，iOS 无法用 PC 网盘更新）
        document.querySelectorAll('.eco-row').forEach(function (el) {
          if (el.textContent && el.textContent.indexOf('查看最新版本') >= 0 &&
              el.style.display !== 'none') {
            el.style.display = 'none';
          }
        });
        // 顶部 header 的版本号行（「v6.1.0 · PC」，iOS 版无意义）
        document.querySelectorAll('.app-meta').forEach(function (el) {
          if (el.textContent && el.textContent.indexOf('· PC') >= 0 &&
              el.style.display !== 'none') {
            el.style.display = 'none';
          }
        });
      } catch (e) { /* 静默 */ }
    }
    if (typeof MutationObserver !== 'undefined') {
      var mo = new MutationObserver(function () { yushangHideJunk(); });
      function arm() {
        if (document.body) {
          yushangHideJunk();
          mo.observe(document.body, { childList: true, subtree: true });
        } else {
          setTimeout(arm, 200);
        }
      }
      arm();
    }
    setInterval(yushangHideJunk, 1500);
  })();

  // ---------- 调试日志桥 ----------
  if (typeof window.webkit !== 'undefined' &&
      window.webkit.messageHandlers &&
      typeof window.webkit.messageHandlers.log !== 'undefined') {
    ['error', 'warn'].forEach(function (level) {
      var orig = console[level] && console[level].bind(console);
      console[level] = function () {
        try {
          window.webkit.messageHandlers.log.postMessage(level + ': ' +
            Array.prototype.map.call(arguments, function (a) {
              try { return typeof a === 'string' ? a : JSON.stringify(a); }
              catch (e) { return String(a); }
            }).join(' '));
        } catch (e) { /* 静默 */ }
        if (orig) orig.apply(null, arguments);
      };
    });
  }
})();
