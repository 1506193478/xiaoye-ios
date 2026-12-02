/*!
 * Shim.js — 小野 iOS 版 electronAPI 仿真层
 * 于 atDocumentStart 注入（WKUserScript），先于渲染层 bundle 执行。
 * 渲染层照常调用 window.electronAPI.*，本层把 invoke 桥接到原生 WKScriptMessageHandler。
 */
(function () {
  'use strict';
  if (window.__yushangShimLoaded) return;
  window.__yushangShimLoaded = true;
  window.__yushangFields = [];   // 战斗包字段转储（bundle 里 UE 解码时写入，诊断用）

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
    onNearbyTick: function (cb) {
      // H5 在 tick 回调里同步 flushToFloat 写 localStorage；
      // 回调返回后立刻直推 floatData——后台页面 setInterval 挂起时悬浮窗照常更新
      return yushangTickListener.on(function (p) {
        cb(p);
        yushangPushFloat();
      });
    },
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

  // 直推一次 floatData（内容有变化才推）。两条驱动链：
  //   ① 页面 setInterval 1 秒（前台兜底，后台会被 WKWebView 挂起）
  //   ② 原生 tick → onNearbyTick 回调后立刻推（evaluateJavaScript 驱动，后台保活）
  //    —— H5 的 tick 回调里同步 flushToFloat 写 localStorage，回调返回时数据已新鲜
  var yushangLastFloatRaw = '';
  function yushangPushFloat() {
    try {
      if (typeof window.webkit === 'undefined' ||
          !window.webkit.messageHandlers ||
          typeof window.webkit.messageHandlers.floatData === 'undefined') return;
      var obj = yushangCollectFloatJson();
      if (obj === null) return;
      // 诊断：战斗包字段转储（一次战斗只吐一次，定位真实性格字段号）
      if (obj.battle && obj.battle.baseConfId && !window.__yushangFieldsDumped) {
        var f = (window.__yushangFields || []).slice();
        if (f.length) {
          window.__yushangFieldsDumped = true;
          var seen = {}, uniq = [];
          for (var fi = 0; fi < f.length; fi++) {
            var sig = f[fi][15] + ':' + f[fi][26] + ':' + f[fi][27];
            if (!seen[sig]) { seen[sig] = 1; uniq.push(f[fi]); }
          }
          yushangPostLog('[ysfields] ' + JSON.stringify(uniq.slice(-4)));
        }
      }
      var raw = JSON.stringify(obj);
      if (raw === yushangLastFloatRaw) return;   // 无变化不推
      yushangLastFloatRaw = raw;
      window.webkit.messageHandlers.floatData.postMessage(obj);
    } catch (e) { /* 环境异常静默 */ }
  }

  if (typeof window.webkit !== 'undefined' &&
      window.webkit.messageHandlers &&
      typeof window.webkit.messageHandlers.floatData !== 'undefined') {
    setInterval(yushangPushFloat, 1000);
  }

  // ---------- iOS 无用 UI 隐藏 + 直达按钮条 ----------
  // H5 是 uni-app Vue SPA（PC/iOS 同源），元素异步挂载：
  //   隐藏层：MutationObserver 持续扫描，按文本关键词藏 PC 专属卡
  //   注入层：顶部固定按钮条（结果页 / 附近 / 设置）
  (function () {
    // PC 专属卡关键词（命中标题或整卡文本即藏）
    var yushangJunkTitles = [
      '开始之前', '查看最新版本', '选择网卡', '智能检测', '游戏端口',
      '手机模式', '开启热点', '热点名称', '手机采集', '持续模式',
      '系统通知', '提示音', '声音', '使用教程', '常见问题', '常见疑问',
      '免费使用声明', '打赏', '支持小野', '喝杯咖啡', '交流与研究',
      '夸克网盘', '打开网盘', '群文件', '付费', '授权码'
    ];
    // FAQ 条目级 PC 关键词（弹层里逐条藏）
    var yushangFaqJunk = [
      'npcap', 'Npcap', 'NPCAP', '驱动', '管理员', '杀毒', '杀软', '白名单',
      '热点', '移动数据', '网卡', '端口', '虚拟机', '电脑', 'PC'
    ];

    function yushangTextOf(el) {
      return (el && el.textContent) ? el.textContent : '';
    }

    // 采集卡保活：卡内含 开始/停止/抓包/采集 字样的按钮就不整卡藏
    // （整卡藏掉采集控制卡会让 H5 引擎起不来 → 悬浮窗数据冻结）
    function yushangHasVitalButton(el) {
      var vital = false;
      try {
        el.querySelectorAll('button,uni-button,[class*=btn],[class*=Btn]').forEach(function (b) {
          var bt = (b.textContent || '').trim();
          if (bt && bt.length <= 12 && /开始|停止|抓包|采集/.test(bt)) vital = true;
        });
      } catch (e2) { /* 静默 */ }
      return vital;
    }

    function yushangHitAny(t, words) {
      for (var i = 0; i < words.length; i++) {
        if (t.indexOf(words[i]) >= 0) return true;
      }
      return false;
    }

    function yushangHideJunk() {
      try {
        // ① PC 专属整卡：card 标题命中 / eco-row / 底部说明区文本命中
        document.querySelectorAll('.card, .eco-row, .footer, .note, .tips').forEach(function (el) {
          if (el.style.display === 'none') return;
          if (yushangHasVitalButton(el)) return;   // 采集控制卡不藏
          var t = yushangTextOf(el);
          if (t.length > 600) return;              // 太长的容器不整卡藏
          if (yushangHitAny(t, yushangJunkTitles)) el.style.display = 'none';
        });
        // card-title 命中的卡（标题文本短、精确）
        document.querySelectorAll('.card').forEach(function (el) {
          if (el.style.display === 'none') return;
          if (yushangHasVitalButton(el)) return;   // 采集控制卡不藏
          var t = yushangTextOf(el.querySelector('.card-title'));
          if (t && yushangHitAny(t, yushangJunkTitles)) el.style.display = 'none';
        });
        // header 版本号行
        document.querySelectorAll('.app-meta').forEach(function (el) {
          if (el.style.display !== 'none' && yushangTextOf(el).indexOf('· PC') >= 0) {
            el.style.display = 'none';
          }
        });
        // 「控制台」孤立标题（压在 logo 上，iOS 无意义）
        document.querySelectorAll('div,p,span,uni-view,uni-text').forEach(function (el) {
          if (el.style.display === 'none') return;
          if (el.children && el.children.length > 0) return;
          var t = yushangTextOf(el).trim();
          if (t === '控制台') el.style.display = 'none';
        });
        // ② FAQ/弹层条目级过滤：仅限 FAQ 弹层内部，按条目文本藏 PC 词条目
        var faqRoots = [];
        document.querySelectorAll('div,uni-view').forEach(function (el) {
          var t = yushangTextOf(el);
          // FAQ 弹层根：文本含标题词且不算太大（整页容器排除）
          if (t.length > 40 && t.length < 8000 &&
              (t.indexOf('常见问题') >= 0 || t.indexOf('常见疑问') >= 0)) {
            faqRoots.push(el);
          }
        });
        faqRoots.forEach(function (root) {
          root.querySelectorAll('div,p,li,uni-view,uni-text').forEach(function (el) {
            if (el.style.display === 'none') return;
            // 只处理叶子（无子元素文本）避免误藏整个弹层
            var kids = el.children ? el.children.length : 0;
            if (kids > 0) {
              var kidHasText = false;
              for (var k = 0; k < kids; k++) {
                var kt = yushangTextOf(el.children[k]).trim();
                if (kt.length > 0) { kidHasText = true; break; }
              }
              if (kidHasText) return;
            }
            var t = yushangTextOf(el).trim();
            if (t.length < 4 || t.length > 220) return;
            if (yushangHitAny(t, yushangFaqJunk)) el.style.display = 'none';
          });
        });
      } catch (e) { /* 静默 */ }
    }

    // ③ 注入直达按钮条：结果页 / 附近 / 设置
    var yushangBar = null;
    function yushangEnsureBar() {
      if (yushangBar && document.body.contains(yushangBar)) return;
      if (!document.body) return;
      yushangBar = document.createElement('div');
      yushangBar.id = 'yushang-quickbar';
      // 右下（tab 栏上方）：不与 H5 header 原生按钮重叠
      yushangBar.style.cssText =
        'position:fixed;bottom:calc(env(safe-area-inset-bottom,0px) + 92px);right:8px;z-index:99999;' +
        'display:flex;gap:6px;pointer-events:auto;';
      var links = [
        { label: '结果页', hash: '#/pages/result/index' },
        { label: '附近', hash: '#/pages/nearby/nearby' },
        { label: '设置', act: function () {
            if (window.webkit && window.webkit.messageHandlers.ysNative) {
              window.webkit.messageHandlers.ysNative.postMessage({ id: 0, name: 'openFloatSettings', args: [] });
            }
          } }
      ];
      links.forEach(function (l) {
        var b = document.createElement('button');
        b.textContent = l.label;
        b.style.cssText =
          'background:rgba(40,44,80,0.92);color:#dde2ff;border:1px solid rgba(255,255,255,0.2);' +
          'border-radius:14px;padding:4px 12px;font-size:12px;';
        if (l.hash) {
          b.onclick = function () {
            if (location.hash !== l.hash) location.hash = l.hash;
          };
        } else {
          b.onclick = l.act;
        }
        yushangBar.appendChild(b);
      });
      document.body.appendChild(yushangBar);
    }

    if (typeof MutationObserver !== 'undefined') {
      var mo = new MutationObserver(function () {
        yushangHideJunk();
        yushangEnsureBar();
      });
      function arm() {
        if (document.body) {
          yushangHideJunk();
          yushangEnsureBar();
          mo.observe(document.body, { childList: true, subtree: true });
        } else {
          setTimeout(arm, 200);
        }
      }
      arm();
    }
    setInterval(function () { yushangHideJunk(); yushangEnsureBar(); }, 1500);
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
