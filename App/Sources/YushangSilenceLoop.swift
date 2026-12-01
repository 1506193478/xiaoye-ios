import Foundation
import AVFoundation

/// 静音音频保活：生成的画中画视频没有音轨，切后台时 AVPlayer 不算「正在播放媒体」，
/// iOS 会把进程挂起，画中画随之销毁。循环播放一段 1 秒静音 WAV 让音频会话持续活跃。
final class YushangSilenceLoop {

    static let shared = YushangSilenceLoop()

    private var yushangPlayer: AVAudioPlayer?
    private var yushangURL: URL?

    func start() {
        if let p = yushangPlayer {
            p.play()
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("yushang-silence.wav")
        if !FileManager.default.fileExists(atPath: url.path) {
            guard let data = Self.yushangSilentWav(seconds: 1.0) else {
                YushangDiag.shared.log("静音保活：生成失败")
                return
            }
            try? data.write(to: url)
        }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = -1
            p.volume = 0
            p.prepareToPlay()
            p.play()
            yushangPlayer = p
            yushangURL = url
            YushangDiag.shared.log("静音保活已启动")
        } catch {
            YushangDiag.shared.log("静音保活启动失败: \(error.localizedDescription)")
        }
    }

    func stop() {
        yushangPlayer?.stop()
        yushangPlayer = nil
        if let url = yushangURL { try? FileManager.default.removeItem(at: url) }
        yushangURL = nil
    }

    /// 手工拼一个 16-bit PCM 单声道 WAV（无第三方依赖）
    private static func yushangSilentWav(seconds: Double) -> Data? {
        let sampleRate = 22050
        let channels = 1
        let bits = 16
        let byteRate = sampleRate * channels * bits / 8
        let blockAlign = channels * bits / 8
        let dataSize = Int(Double(sampleRate) * seconds) * blockAlign

        var d = Data()
        func append(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func append32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func append16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }

        append("RIFF")
        append32(UInt32(36 + dataSize))
        append("WAVE")
        append("fmt ")
        append32(16)
        append16(1)                       // PCM
        append16(UInt16(channels))
        append32(UInt32(sampleRate))
        append32(UInt32(byteRate))
        append16(UInt16(blockAlign))
        append16(UInt16(bits))
        append("data")
        append32(UInt32(dataSize))
        d.append(Data(count: dataSize))   // 全零 = 静音
        return d
    }
}
