import Foundation
import UIKit
import WebKit
import SwiftUI

/// WKWebView 壳：加载打包好的 uni-app H5 构建，注入 Shim.js 仿真 window.electronAPI，
/// 通过 3 个 messageHandler（ysNative / floatData / log）与渲染层双向通信。
final class WebShell: NSObject, ObservableObject {

    static let shared = WebShell()

    @Published var lastError: String?
    /// H5 是否已完成首屏加载（用于「隧道已连但 H5 未就绪」时延后自动开抓）
    private(set) var yushangH5Loaded = false

    private var yushangWebView: WKWebView?
    private var yushangShimInjected = false
    private var yushangLastBattleLog = ""
    /// 结果快照限频：localStorage 大对象 JSON.parse 每秒一次会拖慢主线程
    private var yushangLastParsePush: TimeInterval = 0
    private let yushangParsePushInterval: TimeInterval = 4
    /// 仅结果/试炼页可见时才搬运结果快照，避免采集期间后台反复传输大 JSON
    private var yushangParsePushEnabled = false

    private var yushangThemeObserver: NSObjectProtocol?

    override init() {
        super.init()
        yushangThemeObserver = NotificationCenter.default.addObserver(
            forName: .yushangAppearanceChanged, object: nil, queue: .main) { [weak self] _ in
                self?.yushangApplyTheme()
            }
    }

    deinit {
        if let obs = yushangThemeObserver { NotificationCenter.default.removeObserver(obs) }
    }

    /// 把当前主题写进已加载的 H5；WKUserScript 只负责首屏，切换时走这里。
    func yushangApplyTheme() {
        guard yushangH5Loaded, let w = yushangWebView else { return }
        w.evaluateJavaScript(YushangTheme.shared.yushangH5ThemeScript, completionHandler: nil)
    }

    // MARK: WebView 构建

    /// 惰性创建（必须主线程调用）
    func ensureWebView() -> WKWebView {
        if let w = yushangWebView { return w }
        let config = WKWebViewConfiguration()
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.websiteDataStore = .default()

        // Shim.js：atDocumentStart 注入，保证先于渲染层 bundle 执行
        if let shimURL = Bundle.main.url(forResource: "Shim", withExtension: "js"),
           let shimSource = try? String(contentsOf: shimURL, encoding: .utf8) {
            let script = WKUserScript(source: shimSource,
                                      injectionTime: .atDocumentStart,
                                      forMainFrameOnly: true)
            config.userContentController.addUserScript(script)
            yushangShimInjected = true
        }
        // 主题脚本：atDocumentEnd 注入，设置 data-ys-theme 供内联 CSS 切换深浅色
        let themeScript = WKUserScript(source: YushangTheme.shared.yushangH5ThemeScript,
                                       injectionTime: .atDocumentEnd,
                                       forMainFrameOnly: true)
        config.userContentController.addUserScript(themeScript)
        config.userContentController.add(self, name: "ysNative")
        config.userContentController.add(self, name: "floatData")
        config.userContentController.add(self, name: "log")

        let w = WKWebView(frame: .zero, configuration: config)
        w.navigationDelegate = self
        // Safari 远程调试默认开启（isInspectable 需 iOS 16.4+）
        if #available(iOS 16.4, *) {
            w.isInspectable = true
        }
        yushangWebView = w
        return w
    }

    func loadHome() {
        // 常驻页面：已加载过就不重复 reload
        guard !yushangH5Loaded else {
            yushangApplyTheme()
            return
        }
        let w = ensureWebView()
        // 未展示时也给一个正常尺寸，避免 uni-app 因 0x0 视口不初始化
        if w.frame.width < 1 || w.frame.height < 1 {
            w.frame = CGRect(x: 0, y: 0, width: 1024, height: 768)
        }
        // H5 构建被复制进 bundle 的 h5 目录
        if let index = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "h5") {
            let dir = index.deletingLastPathComponent()
            // 必须走本地 HTTP：file:// 下 ES module 与 localStorage 都会被 WKWebView 拒绝
            YushangLocalHTTPServer.shared.start(root: dir)
            guard let url = URL(string: "http://127.0.0.1:\(YushangLocalHTTPServer.yushangPort)/index.html") else { return }
            YushangDiag.shared.log("加载 h5(http): " + url.absoluteString)
            w.load(URLRequest(url: url))
        } else {
            lastError = "未找到内嵌 H5 构建（App/Resources/h5/index.html）"
            YushangDiag.shared.log(lastError ?? "")
        }
    }

    var yushangShimReady: Bool { yushangShimInjected }

    // MARK: 原生 → 渲染层 推送

    /// pcap 字节（base64）→ 渲染层解析器
    func feedPcap(base64: String) {
        guard !base64.isEmpty else { return }
        yushangWebView?.evaluateJavaScript("window.__ysFeedPcap && window.__ysFeedPcap('\(base64)')",
                                           completionHandler: nil)
    }

    /// 1 秒 tick（渲染层后台节流修复）
    func tick() {
        yushangWebView?.evaluateJavaScript("window.__ysTick && window.__ysTick()",
                                           completionHandler: nil)
    }

    /// 抓包事件推送
    func dispatchCaptureEvent(jsonString: String) {
        yushangWebView?.evaluateJavaScript("window.__ysEvent && window.__ysEvent('capture-event', \(jsonString))",
                                           completionHandler: nil)
    }

    /// 悬浮窗开关状态推送
    func pushFloatState(open: Bool) {
        yushangWebView?.evaluateJavaScript("window.__ysEvent && window.__ysEvent('float-state', \(open ? "true" : "false"))",
                                           completionHandler: nil)
    }

    /// 悬浮窗窗口形态变化推送
    func pushFloatWinChanged(jsonString: String) {
        yushangWebView?.evaluateJavaScript("window.__ysEvent && window.__ysEvent('floatwin-changed', \(jsonString))",
                                           completionHandler: nil)
    }
}

extension WebShell: WKNavigationDelegate {

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        yushangH5Loaded = true
        yushangApplyTheme()
        YushangDiag.shared.log("h5 加载完成: " + (webView.url?.lastPathComponent ?? "-"))
        // 隧道已连才由 H5 自己点开始（H5 的解析器只认自己的状态机）
        if TunnelBridge.shared.tunnelConnected {
            // 原生兜底：确保隧道侧 yushangCapturing=true，否则 pcap 不生成、PiP 无数据
            _ = TunnelBridge.shared.sendStart()
            yushangTriggerAutoStart()
        }
    }

    /// 在 H5 页面里自动点击「开始抓包/开始获取/开始采集」按钮。
    /// 可重复调用：隧道每次重新连上都重新触发（H5 侧按钮文字会变化，扫描找不到就自动放弃）。
    func yushangTriggerAutoStart() {
        let js = """
        (function(){
          window.__ysAutoStartToken = (window.__ysAutoStartToken || 0) + 1;
          var token = window.__ysAutoStartToken;
          var tries = 0;
          var timer = setInterval(function(){
            if (token !== window.__ysAutoStartToken) { clearInterval(timer); return; }
            tries++;
            var all = document.querySelectorAll('button, uni-button, [class*=btn], [class*=Btn], [class*=button], span, div');
            for (var i = 0; i < all.length; i++) {
              var el = all[i];
              var txt = (el.innerText || '').trim();
              if (!txt || txt.length > 12) continue;
              if (txt.indexOf('开始') !== 0) continue;
              if (el.offsetParent === null) continue;
              try { el.click(); console.warn('[autoStart] clicked: ' + txt); } catch (e) { console.warn('[autoStart] click error'); }
              clearInterval(timer);
              return;
            }
            // 无「开始」按钮：已是停止/重连状态。找任何采集控制按钮点一下，
            // 让 VPN 重连后引擎能自愈（否则二次开 VPN 抓包永远起不来）。
            for (var j = 0; j < all.length; j++) {
              var e2 = all[j];
              var t2 = (e2.innerText || '').trim();
              if (!t2 || t2.length > 12 || e2.offsetParent === null) continue;
              if (t2.indexOf('停止') === 0) continue;   // 已在跑，不点，避免停掉
              if (t2.indexOf('获取') < 0 && t2.indexOf('采集') < 0 && t2.indexOf('抓包') < 0) continue;
              try { e2.click(); console.warn('[autoStart] re-click: ' + t2); } catch (e) { console.warn('[autoStart] re-click error'); }
              clearInterval(timer);
              return;
            }
            if (tries >= 25) { console.warn('[autoStart] button not found'); clearInterval(timer); }
          }, 600);
        })();
        """
        yushangWebView?.evaluateJavaScript(js, completionHandler: nil)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        lastError = "h5 加载失败: " + error.localizedDescription
        YushangDiag.shared.log(lastError ?? "")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        lastError = "h5 初载失败: \((error as NSError).domain) #\((error as NSError).code)"
        YushangDiag.shared.log(lastError ?? "")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        YushangDiag.shared.log("h5 渲染进程被系统终止（内存压力）")
    }
}

/// SwiftUI 容器
struct YushangWebViewContainer: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        WebShell.shared.ensureWebView()
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

// MARK: - WKScriptMessageHandler：invoke 路由

extension WebShell: WKScriptMessageHandler {

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        switch message.name {
        case "log":
            let text = "\(message.body)"
            if text.contains("[autoStart]") || text.hasPrefix("error:") || text.contains("[yh5") {
                YushangDiag.shared.log("h5: " + text.prefix(300))
            } else {
                NSLog("yushang[h5] %@", text)
            }
        case "floatData":
            // Shim 1 秒读 localStorage 附近数据推上来
            if let dict = message.body as? [String: Any] {
                if let battle = dict["battle"], let bDict = battle as? [String: Any] {
                    // 诊断：战斗块字段直出（限频，battle 变化时记一次，定位野生性格缺失）
                    if let raw = try? JSONSerialization.data(withJSONObject: bDict, options: [.sortedKeys]),
                       let text = String(data: raw, encoding: .utf8), text != yushangLastBattleLog {
                        yushangLastBattleLog = text
                    }
                } else if yushangLastBattleLog != "none" {
                    yushangLastBattleLog = "none"
                }
                // 只在数据真正变化时通知：H5 每秒推同一份数据，无变化还发通知会让整棵界面每秒重绘
                if FloatPiPController.shared.update(from: dict) {
                    NotificationCenter.default.post(name: .yushangFloatUpdate, object: nil)
                }
                self.yushangPushParseResultIfNeeded()
            }
        case "ysNative":
            guard let dict = message.body as? [String: Any],
                  let id = dict["id"] as? Int,
                  let name = dict["name"] as? String else { return }
            let args = (dict["args"] as? [Any]) ?? []
            yushangDispatchInvoke(id: id, name: name, args: args)
        default:
            break
        }
    }

    /// 进入结果页时调用：打开 H5 实时同步（liveMode），立刻物化一次当前结果，
    /// 再强制拉一次快照。离开时关掉，避免后台每 1.5s 重建大 JSON。
    func yushangRefreshResultNow() {
        yushangParsePushEnabled = true
        yushangWebView?.evaluateJavaScript(
            "window.__ysSetLiveMode && window.__ysSetLiveMode(true); window.__ysFlushLive && window.__ysFlushLive();",
            completionHandler: { _, _ in
                WebShell.shared.yushangPushParseResultIfNeeded(force: true)
            })
    }

    /// 结果页离开后停止周期搬运
    func yushangSetResultVisible(_ on: Bool) {
        yushangParsePushEnabled = on
    }

    func yushangSetLiveMode(_ on: Bool) {
        yushangWebView?.evaluateJavaScript(
            "window.__ysSetLiveMode && window.__ysSetLiveMode(\(on ? "true" : "false"))",
            completionHandler: nil)
    }

    /// 采集过程中 H5 把解析结果留在内存 ResultStore 里，只有解析完成才落盘；
    /// uni 的 setStorageSync 还会把值包成 {type,data}。这里按
    /// 内存 → uni/localStorage（解包）→ 原生 result.json 的顺序取快照。
    /// 用 revision 门控：没变化时只回一个 {unchanged:true}，不搬运大 JSON。
    func yushangPushParseResultIfNeeded(force: Bool = false) {
        guard force || yushangParsePushEnabled else { return }
        let yushangNow = Date().timeIntervalSinceReferenceDate
        guard force || yushangNow - yushangLastParsePush >= yushangParsePushInterval else { return }
        yushangLastParsePush = yushangNow
        let js = """
        (function(){
          try { if (window.__ysFlushLive) window.__ysFlushLive(); } catch(errFlush) {}
          function unwrap(v){
            if (v && typeof v === 'object' && !Array.isArray(v) && ('type' in v) && ('data' in v)) return v.data;
            return v;
          }
          function parseAny(v){
            var d = unwrap(v);
            if (typeof d === 'string') { try { return JSON.parse(d); } catch(e) { return null; } }
            return (d && typeof d === 'object') ? d : null;
          }
          function readStore(k){
            try {
              if (window.uni && typeof uni.getStorageSync === 'function') {
                var u = uni.getStorageSync(k);
                if (u !== '' && u !== null && u !== undefined) {
                  var p = parseAny(u);
                  if (p) return p;
                }
              }
            } catch(e) {}
            try {
              var raw = window.localStorage.getItem(k);
              if (raw) { var p2 = parseAny(raw); if (p2) return p2; }
            } catch(e) {}
            return null;
          }
          var rev = 0;
          try { rev = (typeof window.__ysResultRev === 'function') ? (Number(window.__ysResultRev()) || 0) : 0; } catch(e) { rev = 0; }
          if (window.__ysLastPushedRev === rev) return { unchanged: true };
          window.__ysLastPushedRev = rev;
          var e = null;
          try {
            if (typeof window.__ysGetResultJson === 'function') {
              var mem = window.__ysGetResultJson();
              if (mem) e = JSON.parse(mem);
            }
          } catch(err) { e = null; }
          if (!e) e = readStore('EXPORT_JSON') || readStore('PARSED_EXPORT_JSON') || readStore('RESULT_JSON') || {};
          // 图标 URL：优先用 H5 已算好的 icon_url；缺失时按 base_id 现拼（异色走 icon_yise.png）
          function iconOf(o){
            if (!o || typeof o !== 'object') return '';
            var direct = o.iconUrl || o.icon_url || '';
            if (direct) return direct;
            var b = o.base_id || o.base_conf_id || o.conf_id || o.pet_base_id || o.petConfId || o.pet_conf_id || o.petId || 0;
            var n = Number(b) || 0;
            if (n >= 100000) n = Math.floor(n / 1000);
            if (!(n > 0)) return '';
            var shiny = !!(o.is_shiny || o.isShiny);
            return 'https://game.gtimg.cn/images/rocom/rocodata/jingling/' + n + '/' + (shiny ? 'icon_yise.png' : 'icon.png');
          }
          function withIcon(list){
            var out = [];
            for (var i = 0; i < list.length; i++) {
              var it = list[i];
              if (!it || typeof it !== 'object') continue;
              var url = iconOf(it);
              if (url) it.iconUrl = url;
              out.push(it);
            }
            return out;
          }
          var pets = withIcon(Array.isArray(e.pets) ? e.pets : []);
          var eggs = withIcon(Array.isArray(e.eggs) ? e.eggs : []);
          var groups = Array.isArray(e.handbooks) ? e.handbooks : [];
          var cards = [];
          for (var gi = 0; gi < groups.length; gi++) {
            var g = groups[gi] || {};
            var recs = Array.isArray(g.records) ? g.records : [];
            for (var ri = 0; ri < recs.length; ri++) {
              var rec = recs[ri] || {};
              var pid = (rec.pet_base_id !== null && rec.pet_base_id !== undefined) ? rec.pet_base_id : g.handbook_id;
              var glass = Array.isArray(rec.glass_infos) ? rec.glass_infos.length : 0;
              var shine = Array.isArray(rec.shine_glass_infos) ? rec.shine_glass_infos.length : 0;
              var nm = '';
              try { nm = (typeof window.__ysPetName === 'function') ? window.__ysPetName(pid) : ''; } catch(err2) {}
              var cardShiny = shine > 0;
              cards.push({
                petName: nm || ('图鉴 ' + pid),
                cardName: (glass + shine) + ' 色卡' + (cardShiny ? ' · 炫彩 ' + shine : ''),
                baseId: pid,
                shiny: cardShiny,
                iconUrl: iconOf({ pet_base_id: pid, is_shiny: cardShiny })
              });
            }
          }
          return {
            revision: rev,
            boxes: pets,
            eggs: eggs,
            handbooks: cards,
            grassTrial: e.grass_trial || readStore('PARSED_GRASS_TRIAL') || null
          };
        })()
        """
        evaluateJavaScript(js) { result, _ in
            guard let dict = result as? [String: Any] else { return }
            if (dict["unchanged"] as? Bool) == true { return }
            var yushangResult = YushangParseResult(
                boxes: Self.yushangArray(dict["boxes"]),
                eggs: Self.yushangArray(dict["eggs"]),
                handbooks: Self.yushangArray(dict["handbooks"]),
                grassTrial: dict["grassTrial"] as? [String: Any]
            )
            if yushangResult.boxes.isEmpty, yushangResult.eggs.isEmpty, yushangResult.handbooks.isEmpty {
                if force, let saved = Self.yushangResultFromDisk() {
                    // 冷启动 / 采集已结束：退回原生 result.json
                    yushangResult = saved
                } else {
                    // 空快照不覆盖已有数据（H5 内存被 clear 时避免结果页闪回 0）
                    let yushangCurrent = YushangParseResultStore.shared.current
                    guard yushangCurrent.boxes.isEmpty,
                          yushangCurrent.eggs.isEmpty,
                          yushangCurrent.handbooks.isEmpty else { return }
                }
            }
            if yushangResult != YushangParseResultStore.shared.current {
                YushangParseResultStore.shared.current = yushangResult
                YushangDiag.shared.log("结果快照: 精灵\(yushangResult.boxes.count) 蛋\(yushangResult.eggs.count) 卡\(yushangResult.handbooks.count) 草层\(yushangResult.grassLayers.count)")
                NotificationCenter.default.post(name: .yushangParseResultUpdate, object: nil)
            }
        }
    }

    /// result.json 兜底解析（saveResult 在采集完成时写入）
    private static func yushangResultFromDisk() -> YushangParseResult? {
        let raw = TunnelBridge.shared.loadResult()
        guard !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let any = try? JSONSerialization.jsonObject(with: data),
              let obj = any as? [String: Any] else { return nil }
        let pets = yushangArray(obj["pets"])
        let eggs = yushangArray(obj["eggs"])
        let groups = yushangArray(obj["handbooks"])
        guard !pets.isEmpty || !eggs.isEmpty || !groups.isEmpty else { return nil }
        var cards: [[String: Any]] = []
        for group in groups {
            let handbookId = group["handbook_id"].map { "\($0)" } ?? ""
            let records = yushangArray(group["records"])
            if records.isEmpty {
                cards.append(["petName": "图鉴 \(handbookId)",
                              "cardName": "色卡",
                              "baseId": handbookId,
                              "shiny": false,
                              "iconUrl": Self.yushangIconURL(["pet_base_id": handbookId])])
                continue
            }
            for record in records {
                let petId = record["pet_base_id"].map { "\($0)" } ?? handbookId
                let glass = (record["glass_infos"] as? [Any])?.count ?? 0
                let shine = (record["shine_glass_infos"] as? [Any])?.count ?? 0
                let cardShiny = shine > 0
                cards.append(["petName": "图鉴 \(petId)",
                              "cardName": "\(glass + shine) 色卡" + (cardShiny ? " · 炫彩 \(shine)" : ""),
                              "baseId": petId,
                              "shiny": cardShiny,
                              "iconUrl": Self.yushangIconURL(["pet_base_id": petId, "shiny": cardShiny])])
            }
        }
        return YushangParseResult(boxes: pets.map { Self.yushangAttachIcon($0) },
                                  eggs: eggs.map { Self.yushangAttachIcon($0) },
                                  handbooks: cards,
                                  grassTrial: obj["grass_trial"] as? [String: Any])
    }

    private func evaluateJavaScript(_ js: String, completionHandler: @escaping (Any?, Error?) -> Void) {
        yushangWebView?.evaluateJavaScript(js, completionHandler: completionHandler)
    }

    private static func yushangArray(_ value: Any?) -> [[String: Any]] {
        guard let array = value as? [Any] else { return [] }
        return array.compactMap { $0 as? [String: Any] }
    }

    /// 由 base_id / pet_base_id 拼精灵头像；异色走 icon_yise.png
    private static func yushangIconURL(_ item: [String: Any]) -> String {
        let direct = YushangParseResult.yushangString(item["iconUrl"] ?? item["icon_url"])
        if !direct.isEmpty { return direct }
        var value = Int(YushangParseResult.yushangDouble(
            item["base_id"] ?? item["base_conf_id"] ?? item["conf_id"] ?? item["pet_base_id"]
                ?? item["petConfId"] ?? item["pet_conf_id"] ?? item["petId"]))
        if value >= 100_000 { value /= 1000 }
        guard value > 0 else { return "" }
        let shiny = (item["shiny"] as? Bool) == true
            || (item["is_shiny"] as? Bool) == true
            || (item["isShiny"] as? Bool) == true
        return "https://game.gtimg.cn/images/rocom/rocodata/jingling/\(value)/\(shiny ? "icon_yise.png" : "icon.png")"
    }

    private static func yushangAttachIcon(_ item: [String: Any]) -> [String: Any] {
        guard YushangParseResult.yushangString(item["iconUrl"] ?? item["icon_url"]).isEmpty else { return item }
        var out = item
        let url = yushangIconURL(item)
        if !url.isEmpty { out["iconUrl"] = url }
        return out
    }

    private static func yushangJSString(_ raw: String) -> String {
        var out = "\""
        for ch in raw.unicodeScalars {
            switch ch.value {
            case 0x22: out += "\\\""
            case 0x5c: out += "\\\\"
            case 0x0a: out += "\\n"
            case 0x0d: out += "\\r"
            case 0x09: out += "\\t"
            case 0x08: out += "\\b"
            case 0x0c: out += "\\f"
            default:
                if ch.value < 0x20 {
                    out += String(format: "\\u%04x", ch.value)
                } else {
                    out.unicodeScalars.append(ch)
                }
            }
        }
        return out + "\""
    }

    // MARK: invoke 路由（electronAPI 契约）

    private func yushangDispatchInvoke(id: Int, name: String, args: [Any]) {
        let result: Any
        switch name {
        case "isReady":
            result = true
        case "listDevices":
            result = [["id": "ios0", "name": "iOS VPN", "desc": "小野 VPN 隧道"]]
        case "startCapture":
            var port = 8195
            if let opts = args.first as? [String: Any], let p = opts["port"] as? Int { port = p }
            if TunnelBridge.shared.sendStart(port: port) {
                result = ["ok": true, "linkType": 1]
            } else {
                result = ["ok": false, "error": "隧道未连接，请先启用 VPN"]
            }
        case "stopCapture":
            result = ["ok": TunnelBridge.shared.sendStop()]
        case "capReady":
            result = ["ok": true]
        case "captureStatus":
            result = ["capturing": TunnelBridge.shared.capturing]
        case "smartDevices":
            // 设备形状可能需实测微调（未验证），先按 PC 版结构给
            result = ["devices": [["id": "ios0", "name": "iOS VPN", "desc": "小野 VPN 隧道", "recommend": true]],
                      "recommendedId": "ios0"]
        case "detectDevices":
            result = ["ok": false, "error": "iOS 版无需选卡"]
        case "probeGamePort":
            result = ["ok": false, "error": "iOS 版无需探测"]
        case "saveFile":
            // PC 版按 path 保存；opts 的确切形状未验证，实测微调。
            // 有 content → 写临时文件分享；无 content → 分享 pcap 导出缓冲。
            let opts = (args.first as? [String: Any]) ?? [:]
            if let content = opts["content"] as? String {
                let filename = (opts["filename"] as? String) ?? (opts["path"] as? String) ?? "xiaoye-export.txt"
                TunnelBridge.shared.shareTextFile(content: content, filename: filename)
            } else {
                TunnelBridge.shared.exportPcapViaShareSheet()
            }
            result = ["ok": true, "savedPath": "iOS-分享"]
        case "showItemInFolder":
            result = ["ok": true]
        case "openExternal":
            if let raw = args.first as? String, let url = URL(string: raw) {
                UIApplication.shared.open(url)
                result = ["ok": true]
            } else if let dict = args.first as? [String: Any],
                      let raw = dict["url"] as? String, let url = URL(string: raw) {
                UIApplication.shared.open(url)
                result = ["ok": true]
            } else {
                result = ["ok": false, "error": "invalid url"]
            }
        case "saveResult":
            var content = (args.first as? String) ?? ""
            if content.isEmpty, let opts = args.first as? [String: Any] {
                content = (opts["content"] as? String) ?? (opts["json"] as? String) ?? ""
            }
            if !content.isEmpty {
                TunnelBridge.shared.saveResult(content)
                // H5 结果页优先用内存 EXPORT_JSON；原生同步写 localStorage 供结果快照读取
                let escaped = WebShell.yushangJSString(content)
                _ = yushangWebView?.evaluateJavaScript("try{localStorage.setItem('EXPORT_JSON',\(escaped))}catch(e){}", completionHandler: nil)
                yushangPushParseResultIfNeeded()
            }
            result = ["ok": true, "success": true]
        case "loadResult":
            let saved = TunnelBridge.shared.loadResult()
            if !saved.isEmpty {
                let escaped = WebShell.yushangJSString(saved)
                _ = yushangWebView?.evaluateJavaScript("try{localStorage.setItem('EXPORT_JSON',\(escaped))}catch(e){}", completionHandler: nil)
            }
            result = saved
        case "openNearbyFloat", "toggleNearbyFloat":
            FloatPiPController.shared.requestStart(fromUser: false)
            result = ["ok": true]
        case "openFloatSettings":
            DispatchQueue.main.async {
                if let scene = UIApplication.shared.connectedScenes
                    .compactMap({ $0 as? UIWindowScene }).first,
                   let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController {
                    let vc = UIHostingController(rootView: YushangFloatSettingsView())
                    root.yushangTopMost().present(vc, animated: true)
                }
            }
            result = ["ok": true]
        case "closeNearbyFloat", "closeSelfWindow":
            FloatPiPController.shared.stop()
            result = ["ok": true]
        case "isNearbyFloatOpen":
            result = ["open": FloatPiPController.shared.isActive]
        case "setFloatOpacity":
            let p = (args.first as? Int) ?? (args.first as? Double).map({ Int($0) }) ?? 80
            UserDefaults.standard.set(p, forKey: "yushang.float.opacity")
            result = ["ok": true]
        case "getFloatOpacity":
            result = UserDefaults.standard.integer(forKey: "yushang.float.opacity")
        case "hotspotOn", "hotspotOff":
            result = ["ok": false, "error": "iOS 版无需热点"]
        case "hotspotStatus":
            result = ["hotspotActive": false]
        case "hotspotEnv":
            result = ["hotspotActive": false, "clients": []]
        case "pcapRecordStart":
            let st = TunnelBridge.shared.recordStatus()
            result = ["ok": true, "path": "memory", "already": st.bytes > 0]
        case "pcapRecordStop":
            let st = TunnelBridge.shared.recordStatus()
            result = ["ok": true, "bytes": st.bytes]
        case "pcapRecordStatus":
            let st = TunnelBridge.shared.recordStatus()
            result = ["recording": TunnelBridge.shared.capturing, "path": "memory",
                      "bytes": st.bytes, "error": "", "capped": st.capped]
        case "exportPcap":
            TunnelBridge.shared.exportPcapViaShareSheet()
            result = ["ok": true, "path": "分享面板"]
        case "notifyCollectionComplete":
            if let payload = args.first as? [String: Any] {
                NotifyCenter.shared.notifyCollection(payload: payload)
                // 采集完成时立即刷新结果页快照（不依赖附近数据下次刷新）
                yushangPushParseResultIfNeeded()
            }
            result = ["ok": true]
        case "notifyRareSpawn":
            if let payload = args.first as? [String: Any] {
                NotifyCenter.shared.notifyRare(payload: payload)
            }
            result = ["ok": true]
        case "getFloatWinState":
            result = ["alwaysOnTop": true, "clickThrough": false, "hover": false]
        case "setFloatClickThrough", "setFloatHover", "toggleFloatMini":
            result = ["ok": true]
        default:
            result = ["ok": false, "error": "unknown invoke: \(name)"]
        }

        yushangResolve(id: id, value: result)
    }

    /// 回写 invoke 结果：__ysResolve(id, jsonText)
    private func yushangResolve(id: Int, value: Any) {
        guard JSONSerialization.isValidJSONObject(value) ||
              value is String || value is NSNumber || value is Bool else {
            NSLog("yushang invoke result not serializable for id \(id)")
            return
        }
        var jsonText: String
        if JSONSerialization.isValidJSONObject(value) {
            guard let data = try? JSONSerialization.data(withJSONObject: value) else { return }
            jsonText = String(data: data, encoding: .utf8) ?? "null"
        } else if let s = value as? String {
            // 返回字符串时序列化成 JSON 字符串字面量（shim 端 parse 后得到原字符串）
            guard let data = try? JSONSerialization.data(withJSONObject: [s]) else { return }
            // data 形如 ["..."]，剥掉首尾的 [ ] 得到 "..."
            let inner = String(data: data, encoding: .utf8) ?? "\"\""
            jsonText = String(inner.dropFirst().dropLast())
        } else {
            jsonText = "\(value)"
        }
        yushangWebView?.evaluateJavaScript("window.__ysResolve(\(id), \(jsonText))",
                                           completionHandler: nil)
    }
}

extension UIViewController {
    /// 沿 presented 链找最顶层 VC（present 设置面板用）
    func yushangTopMost() -> UIViewController {
        var top: UIViewController = self
        while let p = top.presentedViewController { top = p }
        return top
    }
}
