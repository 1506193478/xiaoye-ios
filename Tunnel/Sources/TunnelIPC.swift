import Foundation
import Darwin

// MARK: - 帧编解码
// 帧格式：1 字节 type + UInt32 LE length + payload
// 0x01 pcap 字节流（tunnel→app，每帧 ≤64KB）
// 0x02 事件 JSON（tunnel→app）
// 0x03 命令 JSON（app→tunnel）
// 0x04 状态应答 JSON（tunnel→app）

enum YushangFrameType {
    static let pcap: UInt8 = 0x01
    static let event: UInt8 = 0x02
    static let command: UInt8 = 0x03
    static let status: UInt8 = 0x04
}

/// 本机回环 TCP 端口（扩展侧 listen，主 App 侧 connect）。
/// 为什么不用 App Group 里的 Unix socket：巨魔/自签场景下 App Group 容器常常拿不到，
/// 两端会各自落到自己的 tmp 目录，永远连不上；回环 TCP 不依赖任何容器，稳定得多。
enum YushangIPC {
    static let yushangPort: UInt16 = 38998
    static let yushangLoopback = "127.0.0.1"
}

enum YushangFrameCodec {

    static let yushangHeaderSize = 5
    /// 单帧 payload 上限（pcap 帧 ≤64KB）
    static let yushangMaxPayload = 64 * 1024

    /// 编码为一帧
    static func encode(type: UInt8, payload: Data) -> [UInt8] {
        let n = UInt32(payload.count)
        var frame: [UInt8] = [type,
                              UInt8(truncatingIfNeeded: n),
                              UInt8(truncatingIfNeeded: n >> 8),
                              UInt8(truncatingIfNeeded: n >> 16),
                              UInt8(truncatingIfNeeded: n >> 24)]
        frame.append(contentsOf: [UInt8](payload))
        return frame
    }

    /// 从累积缓冲中尽力解析出完整帧（一次 receive 可能合并多帧）
    static func extractFrames(from buffer: inout [UInt8],
                              handler: (UInt8, [UInt8]) -> Void) {
        while buffer.count >= yushangHeaderSize {
            let type = buffer[0]
            let len = UInt32(buffer[1])
                | UInt32(buffer[2]) << 8
                | UInt32(buffer[3]) << 16
                | UInt32(buffer[4]) << 24
            // 协议错位防护：单帧不可能超过 1MB
            guard len <= 1024 * 1024 else {
                buffer.removeAll(keepingCapacity: true)
                return
            }
            let total = yushangHeaderSize + Int(len)
            guard buffer.count >= total else { break }
            let payload = Array(buffer[5..<total])
            buffer.removeFirst(total)
            handler(type, payload)
        }
    }
}

// MARK: - POSIX 帮助函数

enum YushangPosix {

    /// 对 fd 设置 SO_NOSIGPIPE（写已关闭 socket 不触发 SIGPIPE）
    static func yushangSetNoSigPipe(_ fd: Int32) {
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
    }

    /// 构造 127.0.0.1 的 sockaddr_in
    static func yushangLoopbackAddr(_ port: UInt16) -> sockaddr_in {
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = inet_addr(YushangIPC.yushangLoopback)
        return addr
    }

    /// 阻塞式全量发送一帧（线程外层自持锁）
    static func yushangSendAll(_ fd: Int32, _ bytes: [UInt8]) -> Bool {
        guard fd >= 0, !bytes.isEmpty else { return false }
        var offset = 0
        while offset < bytes.count {
            let n = bytes.withUnsafeBufferPointer { buf -> Int in
                send(fd, buf.baseAddress! + offset, bytes.count - offset, 0)
            }
            if n > 0 {
                offset += n
            } else if n < 0 && errno == EINTR {
                continue
            } else {
                return false
            }
        }
        return true
    }
}

// MARK: - 回环 TCP 服务端（Tunnel 扩展侧）

final class UnixSocketServer {

    let yushangPort: UInt16
    /// 收到一帧（来自主 App）
    var onFrame: ((UInt8, Data) -> Void)?
    /// 客户端连接状态变化
    var onClientChange: ((Bool) -> Void)?

    private var yushangServerFD: Int32 = -1
    private var yushangClientFD: Int32 = -1
    private var yushangRunning = false
    private let yushangSendLock = NSLock()
    private var yushangThread: Thread?

    init(port: UInt16) {
        self.yushangPort = port
    }

    var isClientConnected: Bool { yushangClientFD >= 0 }

    func start() {
        guard !yushangRunning else { return }
        yushangRunning = true
        let t = Thread { [weak self] in
            self?.yushangRunServer()
        }
        t.name = "yushang-ipc-server"
        t.stackSize = 512 * 1024
        t.start()
        yushangThread = t
    }

    func stop() {
        yushangRunning = false
        if yushangServerFD >= 0 { close(yushangServerFD); yushangServerFD = -1 }
        let c = yushangClientFD
        yushangClientFD = -1
        if c >= 0 { close(c) }
    }

    /// 线程安全发送
    func send(type: UInt8, payload: Data) {
        let fd = yushangClientFD
        guard fd >= 0 else { return }
        let frame = YushangFrameCodec.encode(type: type, payload: payload)
        yushangSendLock.lock()
        defer { yushangSendLock.unlock() }
        _ = YushangPosix.yushangSendAll(fd, frame)
    }

    // MARK: 私有

    private func yushangRunServer() {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { yushangRunning = false; return }
        YushangPosix.yushangSetNoSigPipe(fd)
        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = YushangPosix.yushangLoopbackAddr(yushangPort)
        let bindResult = withUnsafePointer(to: &addr) { p -> Int32 in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                bind(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            close(fd)
            yushangRunning = false
            return
        }
        guard listen(fd, 2) == 0 else {
            close(fd)
            yushangRunning = false
            return
        }
        yushangServerFD = fd

        // 服务端主循环：一次服务一个客户端（主 App 只有一个），断开后回到 accept
        while yushangRunning {
            let c = accept(fd, nil, nil)
            if c < 0 {
                if errno == EINTR { continue }
                break
            }
            YushangPosix.yushangSetNoSigPipe(c)
            // 替换旧连接
            let old = yushangClientFD
            yushangClientFD = c
            if old >= 0 { close(old) }
            onClientChange?(true)
            yushangServeConnection(c)
            if yushangClientFD == c {
                yushangClientFD = -1
                onClientChange?(false)
            }
        }
        if yushangServerFD >= 0 { close(yushangServerFD); yushangServerFD = -1 }
        let c = yushangClientFD
        yushangClientFD = -1
        if c >= 0 { close(c) }
    }

    private func yushangServeConnection(_ fd: Int32) {
        var buffer: [UInt8] = []
        buffer.reserveCapacity(128 * 1024)
        var rbuf = [UInt8](repeating: 0, count: 64 * 1024)
        while yushangRunning && yushangClientFD == fd {
            let n = recv(fd, &rbuf, rbuf.count, 0)
            if n <= 0 {
                if n < 0 && errno == EINTR { continue }
                return
            }
            buffer.append(contentsOf: rbuf[0..<n])
            YushangFrameCodec.extractFrames(from: &buffer) { [weak self] type, payload in
                self?.onFrame?(type, Data(payload))
            }
        }
    }
}

// MARK: - 回环 TCP 客户端（主 App 侧，2 秒自动重连）

final class UnixSocketClient {

    let yushangPort: UInt16
    var onFrame: ((UInt8, Data) -> Void)?
    var onConnectChange: ((Bool) -> Void)?

    private var yushangFD: Int32 = -1
    private var yushangRunning = false
    private let yushangSendLock = NSLock()

    init(port: UInt16) {
        self.yushangPort = port
    }

    var isConnected: Bool { yushangFD >= 0 }

    func start() {
        guard !yushangRunning else { return }
        yushangRunning = true
        let t = Thread { [weak self] in
            self?.yushangRunClient()
        }
        t.name = "yushang-ipc-client"
        t.stackSize = 512 * 1024
        t.start()
    }

    func stop() {
        yushangRunning = false
        let fd = yushangFD
        yushangFD = -1
        if fd >= 0 { close(fd) }
    }

    func send(type: UInt8, payload: Data) {
        let fd = yushangFD
        guard fd >= 0 else { return }
        let frame = YushangFrameCodec.encode(type: type, payload: payload)
        yushangSendLock.lock()
        defer { yushangSendLock.unlock() }
        _ = YushangPosix.yushangSendAll(fd, frame)
    }

    // MARK: 私有

    private func yushangRunClient() {
        while yushangRunning {
            let fd = socket(AF_INET, SOCK_STREAM, 0)
            guard fd >= 0 else { yushangYield(); continue }
            YushangPosix.yushangSetNoSigPipe(fd)
            var addr = YushangPosix.yushangLoopbackAddr(yushangPort)
            let ok = withUnsafePointer(to: &addr) { p -> Int32 in
                p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    connect(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            if ok != 0 {
                close(fd)
                yushangYield()   // 2 秒后重试
                continue
            }
            yushangFD = fd
            onConnectChange?(true)
            yushangReadLoop(fd)
            let wasCurrent = (yushangFD == fd)
            yushangFD = -1
            close(fd)
            if wasCurrent { onConnectChange?(false) }
            if yushangRunning { yushangYield() }
        }
    }

    private func yushangReadLoop(_ fd: Int32) {
        var buffer: [UInt8] = []
        buffer.reserveCapacity(128 * 1024)
        var rbuf = [UInt8](repeating: 0, count: 64 * 1024)
        while yushangRunning && yushangFD == fd {
            let n = recv(fd, &rbuf, rbuf.count, 0)
            if n <= 0 {
                if n < 0 && errno == EINTR { continue }
                return
            }
            buffer.append(contentsOf: rbuf[0..<n])
            YushangFrameCodec.extractFrames(from: &buffer) { [weak self] type, payload in
                self?.onFrame?(type, Data(payload))
            }
        }
    }

    private func yushangYield() {
        // 2 秒重连间隔；期间保持可被 stop() 唤醒（短切片睡眠）
        var waited = 0
        while yushangRunning && waited < 2000 {
            Thread.sleep(forTimeInterval: 0.05)
            waited += 50
        }
    }
}
