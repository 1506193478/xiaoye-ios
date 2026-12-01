import Foundation
import Network
import NetworkExtension

// MARK: - UDP 透明 NAT 中继
// 每个 5 元组一个 NWConnection（UDP），转发 payload 到真实目标；
// 回程报文重建 IP+UDP 头（src=真实服务器=原 dst），v4/v6 都重算校验和后写回 packetFlow。

final class YushangUdpRelay {

    private var yushangSessions: [String: YushangUdpSession] = [:]
    private let yushangQueue: DispatchQueue
    private weak var yushangPacketFlow: NEPacketTunnelFlow?
    private var yushangIPID: UInt16 = 0
    private var yushangSweepTimer: DispatchSourceTimer?
    private var yushangStopped = false

    /// 统计（仅诊断用）：入包数 / 回包数 / 活跃会话
    private(set) var yushangInPackets = 0
    private(set) var yushangOutPackets = 0

    var yushangSnapshot: (inPackets: Int, outPackets: Int, sessions: Int) {
        (yushangInPackets, yushangOutPackets, yushangSessions.count)
    }

    private final class YushangUdpSession {
        let ipVersion: Int
        let clientIP: Data
        let serverIP: Data
        let clientPort: UInt16
        let serverPort: UInt16
        let conn: NWConnection
        var lastActivity = Date()

        init(ipVersion: Int, clientIP: Data, serverIP: Data,
             clientPort: UInt16, serverPort: UInt16, conn: NWConnection) {
            self.ipVersion = ipVersion
            self.clientIP = clientIP
            self.serverIP = serverIP
            self.clientPort = clientPort
            self.serverPort = serverPort
            self.conn = conn
        }
    }

    init(queue: DispatchQueue) {
        self.yushangQueue = queue
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 15, repeating: 15)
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
        for s in yushangSessions.values { s.conn.cancel() }
        yushangSessions.removeAll()
    }

    /// 处理客户端发来的 UDP 包（meta.proto == 17）
    func handleClientPacket(_ packet: Data, meta: YushangIpMeta) {
        let bytes = [UInt8](packet)
        let off = meta.transportOffset
        guard bytes.count >= off + 8 else { return }
        let srcPort = UInt16(bytes[off]) << 8 | UInt16(bytes[off + 1])
        let dstPort = UInt16(bytes[off + 2]) << 8 | UInt16(bytes[off + 3])
        let udpLen = Int(UInt16(bytes[off + 4]) << 8 | UInt16(bytes[off + 5]))
        guard srcPort != 0, dstPort != 0 else { return }
        // ⚠️ udpLen 是「传输层报文总长（含 8 字节头）」，终点必须加 IP 头偏移 off；
        //    早期写成 min(udpLen, ...) 会把 DNS 等载荷截掉 20/40 字节 → 客户端收到畸形应答 → 断网
        let payloadStart = off + 8
        let payloadEnd = udpLen >= 8 ? min(off + udpLen, bytes.count) : bytes.count
        guard payloadEnd > payloadStart else { return }   // 纯头无负载：忽略
        let payload = packet.subdata(in: payloadStart..<payloadEnd)

        let key = "\(meta.version)|\(YushangPacketParser.yushangIPString(meta.srcIP))|\(srcPort)|\(YushangPacketParser.yushangIPString(meta.dstIP))|\(dstPort)"

        yushangQueue.async { [weak self] in
            guard let self, !self.yushangStopped else { return }
            self.yushangInPackets += 1
            var session = self.yushangSessions[key]
            if session == nil {
                let hostStr = YushangPacketParser.yushangIPString(meta.dstIP)
                guard let port = NWEndpoint.Port(rawValue: dstPort) else { return }
                let conn = NWConnection(host: NWEndpoint.Host(hostStr), port: port, using: NWParameters.udp)
                let s = YushangUdpSession(ipVersion: meta.version,
                                          clientIP: meta.srcIP, serverIP: meta.dstIP,
                                          clientPort: srcPort, serverPort: dstPort,
                                          conn: conn)
                conn.stateUpdateHandler = { [weak self] state in
                    guard let self else { return }
                    self.yushangQueue.async {
                        if case .failed = state { self.yushangSessions[key] = nil }
                    }
                }
                conn.start(queue: self.yushangQueue)
                self.yushangSessions[key] = s
                session = s
                self.yushangReceiveLoop(s)
            }
            guard let s = session else { return }
            s.lastActivity = Date()
            s.conn.send(content: payload, completion: .contentProcessed { _ in })
        }
    }

    private func yushangReceiveLoop(_ session: YushangUdpSession) {
        session.conn.receiveMessage { [weak self] data, _, _, error in
            guard let self else { return }
            self.yushangQueue.async {
                if self.yushangStopped { return }
                if let data = data, !data.isEmpty {
                    session.lastActivity = Date()
                    let pkt = YushangPacketBuilder.buildUDP(
                        ipVersion: session.ipVersion,
                        srcIP: session.serverIP, dstIP: session.clientIP,
                        srcPort: session.serverPort, dstPort: session.clientPort,
                        payload: data, ipID: &self.yushangIPID)
                    self.yushangPacketFlow?.writePackets(
                        [pkt],
                        withProtocols: [NSNumber(value: session.ipVersion == 4 ? AF_INET : AF_INET6)])
                    self.yushangOutPackets += 1
                }
                if error != nil {
                    self.yushangSessions.removeValue(forKey: self.yushangSessionKey(session))
                    session.conn.cancel()
                    return
                }
                self.yushangReceiveLoop(session)
            }
        }
    }

    private func yushangSessionKey(_ s: YushangUdpSession) -> String {
        "\(s.ipVersion)|\(YushangPacketParser.yushangIPString(s.clientIP))|\(s.clientPort)|\(YushangPacketParser.yushangIPString(s.serverIP))|\(s.serverPort)"
    }

    /// 15 秒扫描：60 秒空闲的 UDP 会话回收
    private func yushangSweep() {
        guard !yushangStopped else { return }
        let now = Date()
        let expired = yushangSessions.filter { _, s in
            now.timeIntervalSince(s.lastActivity) > 60
        }
        for (key, s) in expired {
            s.conn.cancel()
            yushangSessions[key] = nil
        }
    }
}

// MARK: - Packet Tunnel Provider

/// 透明代理隧道：接管全部流量，TCP 全端口转发、8195 端口双向 pcap tap，UDP 走 NAT 中继。
/// ICMPv4/ICMPv6 直接丢弃（v1 可接受：ping 不通不影响业务，且 ICMP 翻译复杂度高）。
class PacketTunnelProvider: NEPacketTunnelProvider {

    private let yushangQueue = DispatchQueue(label: "yushang.tunnel.engine")
    private var yushangIpc: UnixSocketServer?
    private var yushangProxy: TcpProxy?
    private var yushangUdp: YushangUdpRelay?
    private var yushangPcap = PcapWriter()
    private var yushangPort: Int = 8195
    private var yushangCapturing = false
    private var yushangStatsTimer: DispatchSourceTimer?

    override func startTunnel(options: [String: NSObject]?,
                              completionHandler: @escaping (Error?) -> Void) {
        // 读端口配置（providerConfiguration 来自 App 侧写入的协议配置）
        if let proto = protocolConfiguration as? NETunnelProviderProtocol,
           let cfg = proto.providerConfiguration,
           let num = cfg["port"] as? NSNumber {
            yushangPort = num.intValue
        }

        // 虚拟网：IPv4 10.77.0.1/24 默认路由；IPv6 fd00:6b6b::1/64 默认路由；国内公共 DNS
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "10.77.0.1")
        let v4 = NEIPv4Settings(addresses: ["10.77.0.1"], subnetMasks: ["255.255.255.0"])
        v4.includedRoutes = [NEIPv4Route(destinationAddress: "0.0.0.0", subnetMask: "0.0.0.0")]
        v4.excludedRoutes = []
        settings.ipv4Settings = v4
        let dns = NEDNSSettings(servers: ["223.5.5.5", "114.114.114.114"])
        settings.dnsSettings = dns
        let v6 = NEIPv6Settings(addresses: ["fd00:6b6b::1"], networkPrefixLengths: [64])
        v6.includedRoutes = [NEIPv6Route(destinationAddress: "::", networkPrefixLength: 0)]
        v6.excludedRoutes = []
        settings.ipv6Settings = v6
        settings.mtu = NSNumber(value: 1500)

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else { return }
            if let error {
                completionHandler(error)
                return
            }
            self.yushangBoot()
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason,
                             completionHandler: @escaping () -> Void) {
        yushangStatsTimer?.cancel()
        yushangStatsTimer = nil
        yushangIpc?.stop()
        yushangIpc = nil
        yushangProxy?.stopAll()
        yushangProxy = nil
        yushangUdp?.stopAll()
        yushangUdp = nil
        completionHandler()
    }

    // MARK: 启动引擎

    private func yushangBoot() {
        yushangProxy = TcpProxy(queue: yushangQueue)
        yushangProxy?.attach(packetFlow: packetFlow)
        yushangUdp = YushangUdpRelay(queue: yushangQueue)
        yushangUdp?.attach(packetFlow: packetFlow)

        // tap 输出 → pcap 流 → IPC 帧（≤64KB/帧）
        yushangProxy?.onTapPacket = { [weak self] packetData in
            guard let self, self.yushangCapturing else { return }
            self.yushangQueue.async {
                self.yushangPcap.append(packetData: packetData)
                while self.yushangPcap.pendingCount > 0 {
                    let chunk = self.yushangPcap.take(maxBytes: YushangFrameCodec.yushangMaxPayload)
                    guard !chunk.isEmpty else { break }
                    self.yushangIpc?.send(type: YushangFrameType.pcap, payload: chunk)
                }
            }
        }

        // IPC 服务端：接收 App 命令（本机回环 TCP，不依赖 App Group 容器）
        let server = UnixSocketServer(port: YushangIPC.yushangPort)
        server.onFrame = { [weak self] type, payload in
            guard let self else { return }
            if type == YushangFrameType.command {
                self.yushangQueue.async { self.yushangHandleCommand(payload) }
            }
        }
        yushangIpc = server
        server.start()

        // 每 3 秒回报一次流量统计（诊断：证明隧道确实在转发）
        let stats = DispatchSource.makeTimerSource(queue: yushangQueue)
        stats.schedule(deadline: .now() + 3, repeating: 3)
        stats.setEventHandler { [weak self] in self?.yushangSendStats() }
        stats.resume()
        yushangStatsTimer = stats

        yushangReadLoop()
    }

    // MARK: 包读取循环

    private func yushangReadLoop() {
        packetFlow.readPacketObjects { [weak self] packets in
            guard let self else { return }
            for p in packets {
                self.yushangHandlePacket(p.data)
            }
            self.yushangReadLoop()
        }
    }

    private func yushangHandlePacket(_ packet: Data) {
        guard let meta = YushangPacketParser.parseIP(packet) else { return }
        switch meta.proto {
        case 6:
            if let seg = YushangPacketParser.parseTCP(packet, meta: meta) {
                yushangProxy?.handleClientPacket(seg, originalPacket: packet)
            }
        case 17:
            yushangUdp?.handleClientPacket(packet, meta: meta)
        default:
            // ICMP 及其它协议 v1 直接丢弃
            break
        }
    }

    // MARK: IPC 命令

    private func yushangHandleCommand(_ payload: Data) {
        guard let obj = try? JSONSerialization.jsonObject(with: payload),
              let dict = obj as? [String: Any],
              let cmd = dict["cmd"] as? String else { return }
        switch cmd {
        case "start":
            let wasCapturing = yushangCapturing
            if wasCapturing {
                yushangSendEvent(type: "capture-restarting")
            }
            yushangCapturing = true
            yushangPcap.reset()
            yushangSendEvent(type: "capture-restarted")
        case "stop":
            yushangCapturing = false
            yushangSendEvent(type: "capture-stopped")
        case "status":
            let reply: [String: Any] = ["capturing": yushangCapturing, "port": yushangPort]
            if let data = try? JSONSerialization.data(withJSONObject: reply) {
                yushangIpc?.send(type: YushangFrameType.status, payload: data)
            }
        default:
            break
        }
    }

    /// 3 秒一次：把流量计数推给 App，日志面板能直接看出隧道是否真的在转发
    private func yushangSendStats() {
        let tcp: (flows: Int, inSeg: Int, outSeg: Int, taps: Int) = yushangProxy?.yushangSnapshot ?? (0, 0, 0, 0)
        let udp: (inPackets: Int, outPackets: Int, sessions: Int) = yushangUdp?.yushangSnapshot ?? (0, 0, 0)
        let dict: [String: Any] = [
            "type": "stats",
            "tcpFlows": tcp.flows,
            "tcpIn": tcp.inSeg,
            "tcpOut": tcp.outSeg,
            "taps": tcp.taps,
            "udpSessions": udp.sessions,
            "udpIn": udp.inPackets,
            "udpOut": udp.outPackets,
            "capturing": yushangCapturing,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: dict) {
            yushangIpc?.send(type: YushangFrameType.event, payload: data)
        }
    }

    private func yushangSendEvent(type: String, code: Int? = nil, error: String? = nil) {
        var dict: [String: Any] = ["type": type]
        if let code { dict["code"] = code }
        if let error { dict["error"] = error }
        if let data = try? JSONSerialization.data(withJSONObject: dict) {
            yushangIpc?.send(type: YushangFrameType.event, payload: data)
        }
    }
}
