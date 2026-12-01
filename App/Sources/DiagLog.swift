import Foundation
import UIKit

/// 极简诊断日志：主界面实时显示 + 落盘到 App Group（便于引导用户回传）。
/// 目的：真机上「点了没反应」时，能直接看到每一步的返回值/错误码。
final class YushangDiag: ObservableObject {

    static let shared = YushangDiag()

    @Published private(set) var lines: [String] = []

    private let yushangLock = NSLock()
    private let yushangFileURL: URL

    private static let yushangTimeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private init() {
        yushangFileURL = TunnelBridge.yushangGroupDir.appendingPathComponent("diag.log")
        log("启动 " + yushangEnvSummary())
        log("h5 入口: " + (Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "h5")?.path ?? "缺失"))
        log("IPC: 127.0.0.1:" + String(YushangIPC.yushangPort))
    }

    func log(_ text: String) {
        let line = Self.yushangTimeFmt.string(from: Date()) + "  " + text
        if Thread.isMainThread {
            append(line)
        } else {
            DispatchQueue.main.async { self.append(line) }
        }
        yushangLock.lock()
        defer { yushangLock.unlock() }
        let data = (line + "\n").data(using: .utf8) ?? Data()
        if let h = try? FileHandle(forWritingTo: yushangFileURL) {
            h.seekToEndOfFile()
            h.write(data)
            try? h.close()
        } else {
            try? data.write(to: yushangFileURL)
        }
    }

    func clear() {
        DispatchQueue.main.async { self.lines.removeAll() }
    }

    var allText: String {
        // App Group 文件常是空文件（容器拿不到时），空则回退内存行，避免「复制出来没字」
        let fileText = (try? String(contentsOf: yushangFileURL, encoding: .utf8)) ?? ""
        if !fileText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return fileText
        }
        if Thread.isMainThread {
            return lines.joined(separator: "\n")
        }
        var joined = ""
        DispatchQueue.main.sync { joined = self.lines.joined(separator: "\n") }
        return joined
    }

    private func append(_ line: String) {
        lines.append(line)
        if lines.count > 300 { lines.removeFirst(lines.count - 300) }
    }

    private func yushangEnvSummary() -> String {
        let info = Bundle.main.infoDictionary
        let ver = (info?["CFBundleShortVersionString"] as? String) ?? "?"
        let bid = (info?["CFBundleIdentifier"] as? String) ?? "?"
        return "bid=\(bid) v\(ver) iOS=\(UIDevice.current.systemVersion)"
    }
}
