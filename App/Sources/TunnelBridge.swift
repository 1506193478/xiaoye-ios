import Foundation
import UIKit

/// 主 App 与隧道扩展之间的桥：
/// - UnixSocketClient 连接扩展（帧协议见 TunnelIPC.swift）
/// - pcap 帧 → 50ms/256KB 合流 → WebShell（base64 喂给渲染层解析器）
/// - 事件帧 → WebShell + 状态广播
/// - 1 秒 tick（渲染层后台节流修复，对齐 PC 版 main.js）
/// - result.json 存取（App Group 文件）
/// - pcap 导出缓冲（≤128MB）+ 分享面板
final class TunnelBridge {

    static let shared = TunnelBridge()

    private(set) var tunnelConnected = false
    private(set) var capturing = false

    private let yushangClient: UnixSocketClient
    private var yushangPcapBuffer: [UInt8] = []
    private let yushangPcapFlushLimit = 256 * 1024
    private var yushangFlushTimer: DispatchSourceTimer?
    private let yushangStateLock = NSLock()

    /// pcap 导出累计（≤128MB，超限丢最旧）
    private var yushangExportBuffer: [UInt8] = []
    private let yushangExportCap = 128 * 1024 * 1024
    private(set) var yushangPcapBytes = 0
    private var yushangRecording = false

    private var yushangTickTimer: Timer?
    private var yushangLastStatsLine = ""

    /// App Group 容器目录；不可得时退回临时目录
    static var yushangGroupDir: URL {
        if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.yushang.xiaoye") {
            return dir
        }
        return URL(fileURLWithPath: NSTemporaryDirectory())
    }

    private init() {
        yushangClient = UnixSocketClient(port: YushangIPC.yushangPort)
        yushangClient.onFrame = { [weak self] type, payload in
            guard let self else { return }
            DispatchQueue.main.async {
                self.yushangHandleFrame(type: type, payload: payload)
            }
        }
        yushangClient.onConnectChange = { [weak self] connected in
            guard let self else { return }
            self.yushangStateLock.lock()
            self.tunnelConnected = connected
            self.yushangStateLock.unlock()
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .yushangTunnelChanged, object: nil)
                if connected {
                    // 原生兜底发 start（幂等）：H5 的「开始获取」按钮不保证触发 startCapture，
                    // 缺 start 命令时隧道侧 yushangCapturing 恒为 false，pcap 不生成，PiP 无数据。
                    _ = self.sendStart()
                    if WebShell.shared.yushangH5Loaded {
                        WebShell.shared.yushangTriggerAutoStart()
                    }
                }
            }
        }
    }

    /// 启动桥（App 启动即连，隧道未起时每 2 秒自动重试）
    func start() {
        yushangClient.start()
        if yushangFlushTimer == nil {
            let t = DispatchSource.makeTimerSource(queue: DispatchQueue.main)
            t.schedule(deadline: .now() + 0.05, repeating: 0.05)
            t.setEventHandler { [weak self] in
                self?.yushangFlushPcap(force: false)
            }
            t.resume()
            yushangFlushTimer = t
        }
        if yushangTickTimer == nil {
            let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.yushangTick()
            }
            RunLoop.main.add(t, forMode: .common)
            yushangTickTimer = t
        }
    }

    // MARK: 命令

    @discardableResult
    func sendStart(port: Int = 8195) -> Bool {
        guard yushangClient.isConnected else { return false }
        let payload = try? JSONSerialization.data(withJSONObject: ["cmd": "start", "port": port])
        yushangClient.send(type: YushangFrameType.command, payload: payload ?? Data())
        return true
    }

    @discardableResult
    func sendStop() -> Bool {
        guard yushangClient.isConnected else { return false }
        let payload = try? JSONSerialization.data(withJSONObject: ["cmd": "stop"])
        yushangClient.send(type: YushangFrameType.command, payload: payload ?? Data())
        return true
    }

    @discardableResult
    func sendStatus() -> Bool {
        guard yushangClient.isConnected else { return false }
        let payload = try? JSONSerialization.data(withJSONObject: ["cmd": "status"])
        yushangClient.send(type: YushangFrameType.command, payload: payload ?? Data())
        return true
    }

    // MARK: 帧处理

    private func yushangHandleFrame(type: UInt8, payload: Data) {
        switch type {
        case YushangFrameType.pcap:
            yushangOnPcapFrame(payload)
        case YushangFrameType.event:
            yushangOnEventFrame(payload)
        case YushangFrameType.status:
            yushangOnStatusFrame(payload)
        default:
            break
        }
    }

    private func yushangOnPcapFrame(_ payload: Data) {
        yushangStateLock.lock()
        yushangPcapBuffer.append(contentsOf: [UInt8](payload))
        yushangPcapBytes += payload.count
        // 导出缓冲
        yushangExportBuffer.append(contentsOf: [UInt8](payload))
        let over = yushangExportBuffer.count - yushangExportCap
        if over > 0 { yushangExportBuffer.removeFirst(over) }
        let shouldFlush = yushangPcapBuffer.count >= yushangPcapFlushLimit
        yushangStateLock.unlock()
        if shouldFlush {
            yushangFlushPcap(force: true)
        }
    }

    /// 合流后喂 WebView（≤256KB / 50ms）
    private func yushangFlushPcap(force: Bool) {
        yushangStateLock.lock()
        guard !yushangPcapBuffer.isEmpty else {
            yushangStateLock.unlock()
            return
        }
        let chunk = Data(yushangPcapBuffer)
        yushangPcapBuffer.removeAll(keepingCapacity: true)
        yushangStateLock.unlock()
        let b64 = chunk.base64EncodedString()
        WebShell.shared.feedPcap(base64: b64)
        _ = force
    }

    private func yushangOnEventFrame(_ payload: Data) {
        guard let json = String(data: payload, encoding: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: payload) as? [String: Any],
              let type = obj["type"] as? String else { return }
        // 隧道流量统计：只进诊断日志，不转给 H5（变化时才打印，避免刷屏）
        if type == "stats" {
            let line = "隧道流量 tcp流=\(obj["tcpFlows"] as? Int ?? 0)"
                + " tcp收=\(obj["tcpIn"] as? Int ?? 0)"
                + " tcp发=\(obj["tcpOut"] as? Int ?? 0)"
                + " 8195包=\(obj["taps"] as? Int ?? 0)"
                + " udp会话=\(obj["udpSessions"] as? Int ?? 0)"
                + " udp收=\(obj["udpIn"] as? Int ?? 0)"
                + " udp发=\(obj["udpOut"] as? Int ?? 0)"
                + " 抓包=\((obj["capturing"] as? Bool ?? false) ? "开" : "关")"
            if line != yushangLastStatsLine {
                yushangLastStatsLine = line
                YushangDiag.shared.log(line)
            }
            return
        }
        switch type {
        case "capture-restarted":
            yushangStateLock.lock()
            capturing = true
            yushangExportBuffer.removeAll(keepingCapacity: true)
            yushangPcapBytes = 0
            yushangRecording = true
            yushangStateLock.unlock()
            YushangDiag.shared.log("抓包已启动（隧道侧）")
        case "capture-stopped":
            yushangStateLock.lock()
            capturing = false
            yushangRecording = false
            yushangStateLock.unlock()
            YushangVoiceTrigger.shared.yushangReset()
            YushangVoiceEngine.shared.yushangReset()
            YushangDiag.shared.log("抓包已停止（隧道侧）")
        case "capture-failed", "capture-error":
            yushangStateLock.lock()
            capturing = false
            yushangStateLock.unlock()
            YushangVoiceTrigger.shared.yushangReset()
            YushangVoiceEngine.shared.yushangReset()
        default:
            break
        }
        WebShell.shared.dispatchCaptureEvent(jsonString: json)
        NotificationCenter.default.post(name: .yushangCaptureChanged, object: nil)
    }

    private func yushangOnStatusFrame(_ payload: Data) {
        guard let obj = try? JSONSerialization.jsonObject(with: payload) as? [String: Any],
              let capturingValue = obj["capturing"] as? Bool else { return }
        yushangStateLock.lock()
        capturing = capturingValue
        yushangStateLock.unlock()
        NotificationCenter.default.post(name: .yushangCaptureChanged, object: nil)
    }

    private func yushangTick() {
        WebShell.shared.tick()
        // 结果快照刷新不能只靠附近数据变化驱动（内容不变时 floatData 不推）
        WebShell.shared.yushangPushParseResultIfNeeded()
    }

    // MARK: result.json 存取（renderer saveResult/loadResult 的原生兜底）

    func saveResult(_ content: String) {
        let url = TunnelBridge.yushangGroupDir.appendingPathComponent("result.json")
        do {
            try content.data(using: .utf8)?.write(to: url, options: .atomic)
        } catch {
            NSLog("yushang saveResult error: \(error)")
        }
    }

    func loadResult() -> String {
        let url = TunnelBridge.yushangGroupDir.appendingPathComponent("result.json")
        guard let data = try? Data(contentsOf: url) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: 录制状态（渲染层 pcapRecord* 系列的原生侧）

    func recordStatus() -> (bytes: Int, capped: Bool) {
        yushangStateLock.lock()
        defer { yushangStateLock.unlock() }
        return (yushangPcapBytes, yushangExportBuffer.count >= yushangExportCap)
    }

    // MARK: pcap 导出分享

    /// 写临时 pcap 文件并弹分享面板
    func exportPcapViaShareSheet() {
        yushangStateLock.lock()
        let data = Data(yushangExportBuffer)
        yushangStateLock.unlock()
        guard !data.isEmpty else { return }
        let stamp = Int(Date().timeIntervalSince1970)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("xiaoye-\(stamp).pcap")
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("yushang exportPcap error: \(error)")
            return
        }
        yushangPresentShareSheet(items: [url])
    }

    /// 保存任意文本（saveFile 带 content 时）到临时文件并分享
    func shareTextFile(content: String, filename: String) {
        let safeName = filename.isEmpty ? "xiaoye-export.txt" : filename
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
        do {
            try content.data(using: .utf8)?.write(to: url, options: .atomic)
        } catch {
            NSLog("yushang shareTextFile error: \(error)")
            return
        }
        yushangPresentShareSheet(items: [url])
    }

    func yushangPresentShareSheet(items: [Any]) {
        guard let root = yushangTopViewController() else { return }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if UIDevice.current.userInterfaceIdiom == .pad, let view = root.view {
            vc.popoverPresentationController?.sourceView = view
            vc.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        root.present(vc, animated: true)
    }

    private func yushangTopViewController() -> UIViewController? {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap({ $0.windows })
            .first(where: { $0.isKeyWindow }) ?? UIApplication.shared.keyWindow,
            let root = window.rootViewController else { return nil }
        var top = root
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
}
