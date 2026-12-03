import Foundation
import UIKit

/// 极简诊断日志：内存只保留最近 300 行供首页显示，完整日志落盘到 App Group。
/// 目的：真机上「点了没反应」时，能直接看到每一步的返回值/错误码，并可导出 txt 回传。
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
        yushangLock.lock()
        try? Data().write(to: yushangFileURL)
        yushangLock.unlock()
        DispatchQueue.main.async { self.lines.removeAll() }
        log("日志已清空")
    }

    /// 导出为独立文本文件，避免复制长串日志在聊天窗口发送失败。
    func yushangExportLogFile() {
        let text = yushangReadSnapshot().trimmingCharacters(in: .whitespacesAndNewlines)
        let content = text.isEmpty ? "（暂无诊断日志）" : text
        let stamp = Self.yushangFileStampFmt.string(from: Date())
        TunnelBridge.shared.shareTextFile(content: content, filename: "小野诊断日志-\(stamp).txt")
        log("诊断日志已导出为文本文件")
    }

    private static let yushangFileStampFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()

    /// 详情页读取用：后台快照，避免主线程整文件读盘和 main.sync 死锁。
    func yushangReadSnapshot(maxBytes: Int = 200_000) -> String {
        yushangLock.lock()
        let fileURL = yushangFileURL
        let memoryLines = Array(lines.suffix(300))
        yushangLock.unlock()
        if let text = try? String(contentsOf: fileURL, encoding: .utf8),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(text.suffix(maxBytes))
        }
        let text = memoryLines.joined(separator: "\n")
        return String(text.suffix(maxBytes))
    }

    var allText: String {
        // App Group 文件常是空文件（容器拿不到时），空则回退内存行，避免「复制出来没字」
        let fileText = (try? String(contentsOf: yushangFileURL, encoding: .utf8)) ?? ""
        if !fileText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return fileText
        }
        return lines.joined(separator: "\n")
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
