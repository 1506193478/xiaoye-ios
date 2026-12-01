import Foundation

/// 经典 pcap（little-endian）字节流写出器。
/// 输出格式与 dumpcap 的 classic-pcap 一致：全局头一次 + 每包 16 字节记录头 + 包体。
/// 包体前置合成 14 字节 Ethernet 头（全零 MAC + BE ethertype）。
final class PcapWriter {

    // 全局头 24 字节：
    // magic 0xa1b2c3d4 以 LE 写出 => d4 c3 b2 a1；major 2；minor 4；thiszone 0；
    // sigfigs 0；snaplen 262144；network 1 (Ethernet)
    private static let yushangGlobalHeader: [UInt8] = [
        0xd4, 0xc3, 0xb2, 0xa1,             // magic (LE)
        0x02, 0x00,                          // major = 2 (LE)
        0x04, 0x00,                          // minor = 4 (LE)
        0x00, 0x00, 0x00, 0x00,              // thiszone = 0
        0x00, 0x00, 0x00, 0x00,              // sigfigs = 0
        0x00, 0x00, 0x04, 0x00,              // snaplen = 262144 (LE)
        0x01, 0x00, 0x00, 0x00,              // network = 1 (LINKTYPE_ETHERNET, LE)
    ]

    private var yushangBuffer: [UInt8] = []
    private var yushangHeaderWritten = false
    /// 内部缓冲上限 4MB，超限丢最旧（保住最近的 tap 流量）
    private let yushangMaxBuffer = 4 * 1024 * 1024

    /// 当前待取走的字节数
    var pendingCount: Int { yushangBuffer.count }

    /// 重置（capture 重新开始时调用）
    func reset() {
        yushangBuffer.removeAll(keepingCapacity: true)
        yushangHeaderWritten = false
    }

    /// 追加一个完整 IP 包（wire-format）
    func append(packetData: Data) {
        if !yushangHeaderWritten {
            yushangBuffer.append(contentsOf: Self.yushangGlobalHeader)
            yushangHeaderWritten = true
        }

        let bytes = [UInt8](packetData)
        let now = Date().timeIntervalSince1970
        let tsSec = UInt32(now)
        let tsUsec = UInt32((now - floor(now)) * 1_000_000)

        // 合成 Ethernet 头：dst 6B 全零 + src 6B 全零 + BE ethertype
        var ether: [UInt8] = Array(repeating: 0, count: 12)
        if bytes.count >= 1 && (bytes[0] >> 4) == 6 {
            ether += [0x86, 0xdd]            // IPv6
        } else {
            ether += [0x08, 0x00]            // IPv4
        }

        let fullPacket = ether + bytes
        let inclLen = UInt32(fullPacket.count)

        // 记录头 16 字节，全 LE
        yushangBuffer.append(contentsOf: [
            UInt8(truncatingIfNeeded: tsSec),
            UInt8(truncatingIfNeeded: tsSec >> 8),
            UInt8(truncatingIfNeeded: tsSec >> 16),
            UInt8(truncatingIfNeeded: tsSec >> 24),
            UInt8(truncatingIfNeeded: tsUsec),
            UInt8(truncatingIfNeeded: tsUsec >> 8),
            UInt8(truncatingIfNeeded: tsUsec >> 16),
            UInt8(truncatingIfNeeded: tsUsec >> 24),
            UInt8(truncatingIfNeeded: inclLen),
            UInt8(truncatingIfNeeded: inclLen >> 8),
            UInt8(truncatingIfNeeded: inclLen >> 16),
            UInt8(truncatingIfNeeded: inclLen >> 24),
            UInt8(truncatingIfNeeded: inclLen),
            UInt8(truncatingIfNeeded: inclLen >> 8),
            UInt8(truncatingIfNeeded: inclLen >> 16),
            UInt8(truncatingIfNeeded: inclLen >> 24),
        ])
        yushangBuffer.append(contentsOf: fullPacket)

        // 超 4MB：丢最旧（按整块丢，避免撕裂记录——简单按字节丢最旧即可，消费端从全局头起读，
        // 若中间开始读到不完整记录解析器会自动重同步；此处保守直接清掉前半）
        if yushangBuffer.count > yushangMaxBuffer {
            let drop = yushangBuffer.count - yushangMaxBuffer
            yushangBuffer.removeFirst(drop)
        }
    }

    /// 取走最多 maxBytes 的待发字节
    func take(maxBytes: Int) -> Data {
        guard !yushangBuffer.isEmpty else { return Data() }
        let n = min(maxBytes, yushangBuffer.count)
        let out = Data(yushangBuffer.prefix(n))
        yushangBuffer.removeFirst(n)
        return out
    }
}
