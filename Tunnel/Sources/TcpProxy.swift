import Foundation
import Darwin
import Network
import NetworkExtension

// MARK: - TCP 标志位与报文构建/解析

enum YushangTcpFlags {
    static let fin: UInt8 = 0x01
    static let syn: UInt8 = 0x02
    static let rst: UInt8 = 0x04
    static let psh: UInt8 = 0x08
    static let ack: UInt8 = 0x10
}

/// IP 层元数据
struct YushangIpMeta {
    var version: Int
    var proto: UInt8
    var srcIP: Data       // 网络序原始字节（4 或 16）
    var dstIP: Data
    var transportOffset: Int
}

enum YushangPacketParser {

    /// 解析 IP 头（IPv4 直接读；IPv6 跳过 Hop-by-Hop(0)/Routing(43)/Destination(60) 扩展头链）。
    /// 找不到 TCP/UDP（例如 ICMPv6 之类的最终协议）时返回的 proto 保留原始值，由上层丢弃。
    static func parseIP(_ packet: Data) -> YushangIpMeta? {
        let bytes = [UInt8](packet)
        guard bytes.count >= 1 else { return nil }
        let version = Int(bytes[0] >> 4)
        if version == 4 {
            guard bytes.count >= 20 else { return nil }
            let ihl = Int(bytes[0] & 0x0f) * 4
            guard ihl >= 20, bytes.count >= ihl else { return nil }
            return YushangIpMeta(version: 4,
                                 proto: bytes[9],
                                 srcIP: Data(bytes[12..<16]),
                                 dstIP: Data(bytes[16..<20]),
                                 transportOffset: ihl)
        }
        if version == 6 {
            guard bytes.count >= 40 else { return nil }
            var nextHeader = bytes[6]
            var offset = 40
            // 走扩展头链：仅跳过对五元组无关的三种，最多 8 跳防畸形包死循环
            var hops = 0
            while nextHeader == 0 || nextHeader == 43 || nextHeader == 60 {
                hops += 1
                guard hops < 8, bytes.count > offset + 1 else { return nil }
                nextHeader = bytes[offset]
                offset += (Int(bytes[offset + 1]) + 1) * 8
            }
            guard bytes.count > offset else { return nil }
            return YushangIpMeta(version: 6,
                                 proto: nextHeader,
                                 srcIP: Data(bytes[8..<24]),
                                 dstIP: Data(bytes[24..<40]),
                                 transportOffset: offset)
        }
        return nil
    }

    /// 解析 TCP 段
    static func parseTCP(_ packet: Data, meta: YushangIpMeta) -> YushangTcpSegmentInfo? {
        let bytes = [UInt8](packet)
        let off = meta.transportOffset
        guard bytes.count >= off + 20 else { return nil }
        func u16(_ i: Int) -> UInt16 { UInt16(bytes[i]) << 8 | UInt16(bytes[i + 1]) }
        func u32(_ i: Int) -> UInt32 {
            UInt32(bytes[i]) << 24 | UInt32(bytes[i + 1]) << 16
                | UInt32(bytes[i + 2]) << 8 | UInt32(bytes[i + 3])
        }
        let dataOffset = Int(bytes[off + 12] >> 4) * 4
        guard dataOffset >= 20, bytes.count >= off + dataOffset else { return nil }
        return YushangTcpSegmentInfo(
            srcIP: meta.srcIP,
            dstIP: meta.dstIP,
            srcPort: u16(off),
            dstPort: u16(off + 2),
            seq: u32(off + 4),
            ackNum: u32(off + 8),
            flags: bytes[off + 13],
            window: u16(off + 14),
            payloadOffset: off + dataOffset,
            ipVersion: meta.version)
    }

    static func yushangIPString(_ data: Data) -> String {
        let b = [UInt8](data)
        if b.count == 4 {
            return b.map { String($0) }.joined(separator: ".")
        }
        if b.count == 16 {
            var parts: [String] = []
            for i in stride(from: 0, to: 16, by: 2) {
                parts.append(String(format: "%x", UInt16(b[i]) << 8 | UInt16(b[i + 1])))
            }
            return parts.joined(separator: ":")
        }
        return "0.0.0.0"
    }
}

/// TCP 段信息（主机序端口/序号）
struct YushangTcpSegmentInfo {
    var srcIP: Data
    var dstIP: Data
    var srcPort: UInt16
    var dstPort: UInt16
    var seq: UInt32
    var ackNum: UInt32
    var flags: UInt8
    var window: UInt16
    var payloadOffset: Int
    var ipVersion: Int
}

// MARK: - IP/TCP/UDP 报文构建（含校验和）

enum YushangPacketBuilder {

    /// 反码求和校验和
    static func checksum(_ bytes: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        var i = 0
        while i + 1 < bytes.count {
            sum += UInt32(bytes[i]) << 8 | UInt32(bytes[i + 1])
            i += 2
        }
        if i < bytes.count {
            sum += UInt32(bytes[i]) << 8
        }
        while (sum >> 16) != 0 {
            sum = (sum & 0xffff) + (sum >> 16)
        }
        return UInt16(~sum & 0xffff)
    }

    private static func u16be(_ v: UInt16) -> [UInt8] {
        [UInt8(v >> 8), UInt8(v & 0xff)]
    }
    private static func u32be(_ v: UInt32) -> [UInt8] {
        [UInt8(v >> 24 & 0xff), UInt8(v >> 16 & 0xff), UInt8(v >> 8 & 0xff), UInt8(v & 0xff)]
    }

    /// 传输层伪头 + 传输层数据 的校验和
    private static func transportChecksum(ipVersion: Int, srcIP: Data, dstIP: Data,
                                          proto: UInt8, segment: [UInt8]) -> UInt16 {
        var pseudo: [UInt8] = []
        pseudo.append(contentsOf: [UInt8](srcIP))
        pseudo.append(contentsOf: [UInt8](dstIP))
        if ipVersion == 4 {
            pseudo += [0, proto]
            let len = UInt16(segment.count)
            pseudo += u16be(len)
        } else {
            let len = UInt32(segment.count)
            pseudo += u32be(len)
            pseudo += [0, 0, 0, proto]
        }
        pseudo.append(contentsOf: segment)
        return checksum(pseudo)
    }

    /// 构建完整 IP+TCP 包
    static func buildTCP(ipVersion: Int, srcIP: Data, dstIP: Data,
                         srcPort: UInt16, dstPort: UInt16,
                         seq: UInt32, ackNum: UInt32, flags: UInt8, window: UInt16,
                         payload: Data, options: Data, ipID: inout UInt16) -> Data {
        var tcp: [UInt8] = []
        tcp += u16be(srcPort)
        tcp += u16be(dstPort)
        tcp += u32be(seq)
        tcp += u32be(ackNum)
        let dataOffset = UInt8((20 + options.count) / 4) << 4
        tcp.append(dataOffset)
        tcp.append(flags)
        tcp += u16be(window)
        tcp += [0, 0]     // checksum 占位
        tcp += [0, 0]     // urgent pointer = 0
        tcp.append(contentsOf: [UInt8](options))
        tcp.append(contentsOf: [UInt8](payload))

        let csum = transportChecksum(ipVersion: ipVersion, srcIP: srcIP, dstIP: dstIP,
                                     proto: 6, segment: tcp)
        tcp[16] = UInt8(csum >> 8)
        tcp[17] = UInt8(csum & 0xff)

        var out: [UInt8] = []
        if ipVersion == 4 {
            let totalLen = UInt16(20 + tcp.count)
            var ip: [UInt8] = [0x45, 0x00]
            ip += u16be(totalLen)
            ipID &+= 1
            ip += u16be(ipID)
            ip += [0x40, 0x00]          // DF，不分片
            ip += [64, 6]               // TTL, proto TCP
            ip += [0, 0]                // 头校验和占位
            ip.append(contentsOf: [UInt8](srcIP))
            ip.append(contentsOf: [UInt8](dstIP))
            let ipc = checksum(ip)
            ip[10] = UInt8(ipc >> 8)
            ip[11] = UInt8(ipc & 0xff)
            out = ip
        } else {
            out = [0x60, 0x00, 0x00, 0x00]                    // version/tc/flowlabel
            out += u16be(UInt16(tcp.count))                   // payload length
            out += [6, 64]                                    // nextHeader=TCP, hopLimit
            out.append(contentsOf: [UInt8](srcIP))
            out.append(contentsOf: [UInt8](dstIP))
        }
        out.append(contentsOf: tcp)
        return Data(out)
    }

    /// 构建完整 IP+UDP 包（UDP NAT 回程用；v4/v6 都重算校验和——v4 也可以置 0，此处统一计算更稳）
    static func buildUDP(ipVersion: Int, srcIP: Data, dstIP: Data,
                         srcPort: UInt16, dstPort: UInt16, payload: Data, ipID: inout UInt16) -> Data {
        var udp: [UInt8] = []
        udp += u16be(srcPort)
        udp += u16be(dstPort)
        udp += u16be(UInt16(8 + payload.count))
        udp += [0, 0]     // checksum 占位
        udp.append(contentsOf: [UInt8](payload))

        let csum = transportChecksum(ipVersion: ipVersion, srcIP: srcIP, dstIP: dstIP,
                                     proto: 17, segment: udp)
        udp[6] = UInt8(csum >> 8)
        udp[7] = UInt8(csum & 0xff)

        var out: [UInt8] = []
        if ipVersion == 4 {
            let totalLen = UInt16(20 + udp.count)
            var ip: [UInt8] = [0x45, 0x00]
            ip += u16be(totalLen)
            ipID &+= 1
            ip += u16be(ipID)
            ip += [0x00, 0x00]
            ip += [64, 17]
            ip += [0, 0]
            ip.append(contentsOf: [UInt8](srcIP))
            ip.append(contentsOf: [UInt8](dstIP))
            let ipc = checksum(ip)
            ip[10] = UInt8(ipc >> 8)
            ip[11] = UInt8(ipc & 0xff)
            out = ip
        } else {
            out = [0x60, 0x00, 0x00, 0x00]
            out += u16be(UInt16(udp.count))
            out += [17, 64]
            out.append(contentsOf: [UInt8](srcIP))
            out.append(contentsOf: [UInt8](dstIP))
        }
        out.append(contentsOf: udp)
        return Data(out)
    }

    /// SYN-ACK 的 MSS 选项：kind 2, len 4, value 1380
    static let yushangMssOption: Data = Data([0x02, 0x04, 0x05, 0xb4])
}

// MARK: - 单条 TCP 流

final class YushangTcpFlow {
    let ipVersion: Int
    let clientIP: Data
    let serverIP: Data
    let clientPort: UInt16
    let serverPort: UInt16
    /// 是否为 8195 tap 流
    let tapped: Bool

    var myISN: UInt32 = 0
    var sndNxt: UInt32 = 0
    var clientRcvNxt: UInt32 = 0
    var lastClientAck: UInt32 = 0
    var clientWindow: UInt16 = 1380
    var synAckSent = false
    var established = false
    var clientFinSeen = false
    var serverFinSent = false
    /// 主动关闭标记：避免 conn.cancel() 触发的 cancelled 事件被当作故障回 RST
    var intentionalClose = false
    var earlyClientData = Data()
    var lastUnackedSeq: UInt32 = 0
    var lastUnackedPayload: Data?
    var pendingToClient: [Data] = []
    var cleanupDeadline: Date?
    var lastActivity = Date()
    var conn: NWConnection?
    var connReady = false

    init(ipVersion: Int, clientIP: Data, serverIP: Data, clientPort: UInt16,
         serverPort: UInt16, tapped: Bool) {
        self.ipVersion = ipVersion
        self.clientIP = clientIP
        self.serverIP = serverIP
        self.clientPort = clientPort
        self.serverPort = serverPort
        self.tapped = tapped
    }
}

// MARK: - TCP 代理引擎

/// 用户态透明 TCP 代理：代理全部 TCP 流量，仅对 8195 端口流做双向 pcap tap。
/// v1 简化：重传队列只保留最后一个未确认段（窗口小、8195 报文小，够用）；忽略窗口缩放选项。
final class TcpProxy {

    private var yushangFlows: [String: YushangTcpFlow] = [:]
    private let yushangQueue: DispatchQueue
    private weak var yushangPacketFlow: NEPacketTunnelFlow?
    private var yushangIPID: UInt16 = 0
    private var yushangSweepTimer: DispatchSourceTimer?
    private var yushangStopped = false

    /// 统计（仅诊断用）：客户端段数 / 服务端段数 / 活跃流 / 8195 tap 包数
    private(set) var yushangClientSegments = 0
    private(set) var yushangServerSegments = 0
    private(set) var yushangTapPackets = 0

    var yushangSnapshot: (flows: Int, inSeg: Int, outSeg: Int, taps: Int) {
        (yushangFlows.count, yushangClientSegments, yushangServerSegments, yushangTapPackets)
    }

    /// tap 输出（完整 IP 包，pcap 层再加 Ethernet 头）
    var onTapPacket: ((Data) -> Void)?

    init(queue: DispatchQueue) {
        self.yushangQueue = queue
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 10, repeating: 10)
        t.setEventHandler { [weak self] in
            self?.yushangSweep()
        }
        t.resume()
        yushangSweepTimer = t
    }

    func attach(packetFlow: NEPacketTunnelFlow) {
        yushangPacketFlow = packetFlow
    }

    func stopAll() {
        yushangStopped = true
        yushangSweepTimer?.cancel()
        for flow in yushangFlows.values {
            flow.conn?.cancel()
        }
        yushangFlows.removeAll()
    }

    // MARK: 客户端方向

    func handleClientPacket(_ seg: YushangTcpSegmentInfo, originalPacket: Data) {
        yushangQueue.async { [weak self] in
            self?.yushangHandleClient(seg, originalPacket: originalPacket)
        }
    }

    private func yushangHandleClient(_ seg: YushangTcpSegmentInfo, originalPacket: Data) {
        guard !yushangStopped else { return }
        let key = "\(seg.ipVersion)|\(YushangPacketParser.yushangIPString(seg.srcIP))|\(seg.srcPort)|\(seg.dstPort)"
        let tapped = seg.dstPort == 8195

        var flow = yushangFlows[key]
        if flow == nil {
            if seg.flags & YushangTcpFlags.syn == 0 { return }   // 非 SYN 起始的未知流：丢弃
            flow = YushangTcpFlow(ipVersion: seg.ipVersion,
                                  clientIP: seg.srcIP, serverIP: seg.dstIP,
                                  clientPort: seg.srcPort, serverPort: seg.dstPort,
                                  tapped: tapped)
            yushangFlows[key] = flow
        }
        guard let f = flow else { return }
        f.lastActivity = Date()
        yushangClientSegments += 1

        if seg.flags & YushangTcpFlags.rst != 0 {
            f.conn?.cancel()
            f.conn = nil
            yushangFlows[key] = nil
            return
        }

        // 客户端宣告窗口（忽略 window scaling）
        if seg.window > 0 { f.clientWindow = seg.window }

        if seg.flags & YushangTcpFlags.syn != 0 {
            // 收到客户端 SYN：分配 ISN，回 SYN-ACK（带 MSS 1380）
            f.myISN = UInt32.random(in: 1...0xffffffff)
            f.sndNxt = f.myISN &+ 1
            f.clientRcvNxt = seg.seq &+ 1
            f.lastClientAck = f.myISN
            yushangWriteSegment(f, flags: YushangTcpFlags.syn | YushangTcpFlags.ack,
                                payload: Data(), options: YushangPacketBuilder.yushangMssOption)
            f.synAckSent = true
            if seg.payloadOffset < originalPacket.count {
                // SYN 带数据（TFO 场景，罕见）：缓存，握手后发
                f.earlyClientData = originalPacket.subdata(in: seg.payloadOffset..<originalPacket.count)
            }
            // 懒连接真实服务器放在收到握手 ACK 后
            return
        }

        if seg.flags & YushangTcpFlags.ack == 0 { return }
        let payloadLen = max(0, originalPacket.count - seg.payloadOffset)

        // 握手 ACK：确认我方 SYN-ACK → established
        if !f.established, seg.ackNum == f.sndNxt {
            f.established = true
            yushangConnectServer(f)
            if !f.earlyClientData.isEmpty {
                let d = f.earlyClientData
                f.earlyClientData = Data()
                yushangSendToServer(f, data: d)
            }
            if payloadLen == 0 { return }
        }

        // 累计确认推进（无符号环绕下用阈值防远回退误判）
        if let lastPayload = f.lastUnackedPayload {
            let passed = seg.ackNum &- f.lastUnackedSeq
            if passed > 0 && passed < 0x80000000 && passed >= UInt32(lastPayload.count) {
                f.lastUnackedPayload = nil
            }
        }
        let ackAdvance = seg.ackNum &- f.lastClientAck
        if ackAdvance > 0 && ackAdvance < 0x80000000 {
            f.lastClientAck = seg.ackNum
            yushangFlushPending(f)
        }

        // dup-ACK（ack 落后于 sndNxt）→ 重传最后未确认段（v1 只保留最后一段）
        let ackLag = f.sndNxt &- seg.ackNum
        if ackLag > 0 && ackLag < 0x40000000 {
            if let lastPayload = f.lastUnackedPayload {
                let pkt = YushangPacketBuilder.buildTCP(
                    ipVersion: f.ipVersion,
                    srcIP: f.serverIP, dstIP: f.clientIP,
                    srcPort: f.serverPort, dstPort: f.clientPort,
                    seq: f.lastUnackedSeq, ackNum: f.clientRcvNxt,
                    flags: YushangTcpFlags.psh | YushangTcpFlags.ack,
                    window: 65535, payload: lastPayload,
                    options: Data(), ipID: &yushangIPID)
                yushangWrite(pkt, ipVersion: f.ipVersion)
                if f.tapped { onTapPacket?(pkt) }
            }
        }

        if payloadLen == 0 { return }

        let seqLag = f.clientRcvNxt &- seg.seq
        // 纯重传：起点落后且终点恰好等于 rcvNxt（无符号环绕语义）
        let retransmit = seqLag > 0 && seqLag < 0x40000000
            && (seg.seq &+ UInt32(payloadLen)) &- f.clientRcvNxt == 0
        let seqOk = seg.seq == f.clientRcvNxt

        if seqOk || retransmit {
            // 按序接受（或纯重传）：ACK rcvNxt
            if seg.seq == f.clientRcvNxt {
                f.clientRcvNxt &+= UInt32(payloadLen)
                // tap：client→server 方向直接吃原始线格式包
                if f.tapped { yushangTapPackets += 1; onTapPacket?(originalPacket) }
                if f.established {
                    yushangSendToServer(f, data: originalPacket.subdata(in: seg.payloadOffset..<originalPacket.count))
                } else {
                    f.earlyClientData.append(contentsOf: originalPacket.subdata(in: seg.payloadOffset..<originalPacket.count))
                }
            }
            yushangWriteSegment(f, flags: YushangTcpFlags.ack, payload: Data(), options: Data())
        } else {
            // 乱序：dup-ACK rcvNxt，丢弃
            yushangWriteSegment(f, flags: YushangTcpFlags.ack, payload: Data(), options: Data())
        }

        if seg.flags & YushangTcpFlags.fin != 0
            && !f.clientFinSeen
            && (seg.seq &+ UInt32(payloadLen)) == f.clientRcvNxt {
            f.clientRcvNxt &+= 1
            yushangWriteSegment(f, flags: YushangTcpFlags.fin | YushangTcpFlags.ack,
                                payload: Data(), options: Data())
            f.clientFinSeen = true
            f.cleanupDeadline = Date().addingTimeInterval(3)
            // 主动半关闭：服务器侧收到关闭 → 触发 isComplete；取消事件走 intentionalClose 静默清理
            f.intentionalClose = true
            f.conn?.cancel()
        }
    }

    // MARK: 服务器方向

    private func yushangConnectServer(_ flow: YushangTcpFlow) {
        guard flow.conn == nil else { return }
        let hostStr = YushangPacketParser.yushangIPString(flow.serverIP)
        guard let port = NWEndpoint.Port(rawValue: flow.serverPort) else {
            yushangSendRstToClient(flow)
            yushangTeardown(flow)
            return
        }
        let conn = NWConnection(host: NWEndpoint.Host(hostStr), port: port, using: NWParameters.tcp)
        conn.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            self.yushangQueue.async {
                switch state {
                case .ready:
                    flow.connReady = true
                    self.yushangReceiveLoop(conn, flow: flow)
                    if !flow.earlyClientData.isEmpty {
                        let d = flow.earlyClientData
                        flow.earlyClientData = Data()
                        self.yushangSendToServer(flow, data: d)
                    }
                case .failed:
                    if flow.conn != nil {
                        flow.conn = nil
                        flow.connReady = false
                        self.yushangSendRstToClient(flow)
                        self.yushangTeardown(flow)
                    }
                case .cancelled:
                    if flow.intentionalClose {
                        // 正常半关闭路径：静默清理
                        flow.conn = nil
                        flow.connReady = false
                        self.yushangTeardown(flow)
                    } else if flow.conn != nil {
                        flow.conn = nil
                        flow.connReady = false
                        self.yushangSendRstToClient(flow)
                        self.yushangTeardown(flow)
                    }
                default:
                    break
                }
            }
        }
        flow.conn = conn
        conn.start(queue: yushangQueue)
    }

    private func yushangSendToServer(_ flow: YushangTcpFlow, data: Data) {
        guard let conn = flow.conn else {
            flow.earlyClientData.append(data)
            return
        }
        conn.send(content: data, completion: .contentProcessed { [weak self] error in
            guard let self else { return }
            if error != nil {
                self.yushangQueue.async {
                    self.yushangSendRstToClient(flow)
                    self.yushangTeardown(flow)
                }
            }
        })
    }

    private func yushangReceiveLoop(_ conn: NWConnection, flow: YushangTcpFlow) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1360) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            self.yushangQueue.async {
                if let data = data, !data.isEmpty {
                    self.yushangServerData(flow, data: data)
                    self.yushangReceiveLoop(conn, flow: flow)
                } else if error != nil || isComplete {
                    self.yushangServerClosed(flow)
                    // 服务器已关/出错：释放本地连接
                    conn.cancel()
                } else {
                    self.yushangReceiveLoop(conn, flow: flow)
                }
            }
        }
    }

    private func yushangServerData(_ flow: YushangTcpFlow, data: Data) {
        guard flow.established, !flow.clientFinSeen else { return }
        flow.lastActivity = Date()
        yushangServerSegments += 1
        let inFlight = flow.sndNxt &- flow.lastClientAck
        let avail = Int(flow.clientWindow) - Int(inFlight)
        if data.count <= max(0, avail) {
            yushangWriteSegment(flow, flags: YushangTcpFlags.psh | YushangTcpFlags.ack, payload: data, options: Data())
        } else {
            // 超出客户端窗口：入队，等 ACK 排空
            flow.pendingToClient.append(data)
        }
    }

    private func yushangFlushPending(_ flow: YushangTcpFlow) {
        guard flow.established, !flow.clientFinSeen else { return }
        while !flow.pendingToClient.isEmpty {
            let inFlight = flow.sndNxt &- flow.lastClientAck
            let avail = Int(flow.clientWindow) - Int(inFlight)
            if avail <= 0 { return }
            var chunk = flow.pendingToClient[0]
            if chunk.count > avail {
                chunk = chunk.prefix(avail)
                flow.pendingToClient[0] = flow.pendingToClient[0].dropFirst(avail)
            } else {
                flow.pendingToClient.removeFirst()
            }
            yushangWriteSegment(flow, flags: YushangTcpFlags.psh | YushangTcpFlags.ack,
                                payload: Data(chunk), options: Data())
        }
    }

    private func yushangServerClosed(_ flow: YushangTcpFlow) {
        guard !flow.serverFinSent else { return }
        flow.serverFinSent = true
        yushangWriteSegment(flow, flags: YushangTcpFlags.fin | YushangTcpFlags.ack,
                            payload: Data(), options: Data())
        flow.cleanupDeadline = Date().addingTimeInterval(3)
        flow.conn = nil
    }

    private func yushangSendRstToClient(_ flow: YushangTcpFlow) {
        yushangWriteSegmentRaw(flow: flow, flags: YushangTcpFlags.rst | YushangTcpFlags.ack)
    }

    // MARK: 发送工具

    private func yushangWriteSegment(_ flow: YushangTcpFlow, flags: UInt8, payload: Data, options: Data) {
        let seq = flow.sndNxt
        let pkt = YushangPacketBuilder.buildTCP(
            ipVersion: flow.ipVersion,
            srcIP: flow.serverIP, dstIP: flow.clientIP,
            srcPort: flow.serverPort, dstPort: flow.clientPort,
            seq: seq, ackNum: flow.clientRcvNxt,
            flags: flags, window: 65535,
            payload: payload, options: options, ipID: &yushangIPID)
        yushangWrite(pkt, ipVersion: flow.ipVersion)
        if flow.tapped { yushangTapPackets += 1; onTapPacket?(pkt) }
        if flags & YushangTcpFlags.syn != 0 {
            flow.sndNxt &+= 1
        }
        if !payload.isEmpty && flags & YushangTcpFlags.syn == 0 {
            flow.lastUnackedSeq = seq
            flow.lastUnackedPayload = payload
            flow.sndNxt &+= UInt32(payload.count)
        }
        if flags & YushangTcpFlags.fin != 0 {
            flow.sndNxt &+= 1
        }
    }

    /// 发 RST 不推进任何序号状态
    private func yushangWriteSegmentRaw(flow: YushangTcpFlow, flags: UInt8) {
        let pkt = YushangPacketBuilder.buildTCP(
            ipVersion: flow.ipVersion,
            srcIP: flow.serverIP, dstIP: flow.clientIP,
            srcPort: flow.serverPort, dstPort: flow.clientPort,
            seq: flow.sndNxt, ackNum: flow.clientRcvNxt,
            flags: flags, window: 65535,
            payload: Data(), options: Data(), ipID: &yushangIPID)
        yushangWrite(pkt, ipVersion: flow.ipVersion)
    }

    private func yushangWrite(_ packet: Data, ipVersion: Int) {
        guard let pf = yushangPacketFlow else { return }
        pf.writePackets([packet],
                        withProtocols: [NSNumber(value: ipVersion == 4 ? AF_INET : AF_INET6)])
    }

    // MARK: 清理

    /// 10 秒扫描：空闲 120 秒或 FIN 后超过清理时限的流回收
    private func yushangSweep() {
        guard !yushangStopped else { return }
        let now = Date()
        let expired = yushangFlows.filter { _, f in
            if let dl = f.cleanupDeadline, dl < now { return true }
            return now.timeIntervalSince(f.lastActivity) > 120
        }
        for (key, f) in expired {
            // cleanupDeadline 已过期 = FIN 交换完成，静默清理；否则按空闲超时回 RST
            if f.cleanupDeadline == nil {
                yushangWriteSegmentRaw(flow: f, flags: YushangTcpFlags.rst | YushangTcpFlags.ack)
            }
            f.conn?.cancel()
            yushangFlows[key] = nil
        }
    }

    private func yushangTeardown(_ flow: YushangTcpFlow) {
        flow.conn?.cancel()
        flow.conn = nil
        yushangFlows = yushangFlows.filter { $0.value !== flow }
    }
}
