import Foundation
import Network

/// 极简本地 HTTP 服务：把包内 h5 目录以 http://127.0.0.1:38999 暴露给 WKWebView。
/// 为什么必须走 HTTP：WKWebView 在 file:// 下禁止 ES module（CORS）且 localStorage 常被
/// 安全策略拒绝，直接导致页面白屏、悬浮窗数据永远写不进去。
final class YushangLocalHTTPServer {

    static let shared = YushangLocalHTTPServer()
    static let yushangPort: UInt16 = 38999

    private var yushangListener: NWListener?
    private let yushangQueue = DispatchQueue(label: "yushang.local.http")
    private var yushangRoot: URL?
    private var yushangStarted = false

    func start(root: URL) {
        yushangRoot = root
        guard !yushangStarted else { return }
        yushangStarted = true
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            guard let port = NWEndpoint.Port(rawValue: Self.yushangPort) else { return }
            params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: port)
            let listener = try NWListener(using: params)
            listener.newConnectionHandler = { [weak self] conn in
                self?.yushangAccept(conn)
            }
            listener.stateUpdateHandler = { state in
                NSLog("yushang http listener: \(state)")
            }
            listener.start(queue: yushangQueue)
            yushangListener = listener
            NSLog("yushang http root: \(root.path)")
        } catch {
            NSLog("yushang http start failed: \(error)")
        }
    }

    // MARK: 连接处理

    private func yushangAccept(_ conn: NWConnection) {
        conn.start(queue: yushangQueue)
        yushangRead(conn, buffer: Data())
    }

    private func yushangRead(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            if buf.range(of: Data("\r\n\r\n".utf8)) != nil {
                self.yushangRespond(conn, request: buf)
                return
            }
            if isComplete || error != nil || buf.count > 256 * 1024 {
                conn.cancel()
                return
            }
            self.yushangRead(conn, buffer: buf)
        }
    }

    private func yushangRespond(_ conn: NWConnection, request: Data) {
        let head = String(data: request, encoding: .utf8) ?? ""
        let firstLine = head.split(separator: "\r\n").first.map(String.init) ?? ""
        let parts = firstLine.split(separator: " ")
        var path = parts.count > 1 ? String(parts[1]) : "/"
        if let q = path.firstIndex(of: "?") { path = String(path[..<q]) }
        if path == "/" || path.isEmpty { path = "/index.html" }
        let decoded = (path.removingPercentEncoding ?? path)

        guard let root = yushangRoot else {
            yushangSend(conn, status: "500 Internal Server Error", mime: "text/plain", body: Data("no root".utf8))
            return
        }
        let rel = String(decoded.dropFirst())
        let fileURL = root.appendingPathComponent(rel)
        // 目录穿越防护
        guard fileURL.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path) else {
            yushangSend(conn, status: "403 Forbidden", mime: "text/plain", body: Data("forbidden".utf8))
            return
        }
        guard let body = try? Data(contentsOf: fileURL) else {
            yushangSend(conn, status: "404 Not Found", mime: "text/plain", body: Data("not found".utf8))
            return
        }
        yushangSend(conn, status: "200 OK", mime: Self.yushangMime(fileURL.pathExtension), body: body)
    }

    private func yushangSend(_ conn: NWConnection, status: String, mime: String, body: Data) {
        var header = "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: \(mime)\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += "Cache-Control: no-store\r\n"
        header += "Access-Control-Allow-Origin: *\r\n"
        header += "Connection: close\r\n\r\n"
        var out = Data(header.utf8)
        out.append(body)
        conn.send(content: out, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }

    private static func yushangMime(_ ext: String) -> String {
        switch ext.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "application/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "svg": return "image/svg+xml"
        case "webp": return "image/webp"
        case "ico": return "image/x-icon"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "ttf": return "font/ttf"
        case "otf": return "font/otf"
        case "wasm": return "application/wasm"
        case "map": return "application/json"
        case "mp3": return "audio/mpeg"
        case "mp4": return "video/mp4"
        default: return "application/octet-stream"
        }
    }
}
