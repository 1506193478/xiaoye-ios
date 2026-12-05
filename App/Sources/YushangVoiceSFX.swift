import Foundation
import AVFoundation

/// 稀有度音效层：本地合成提示音，先「叮」再读 TTS。
/// 单牌一声、双牌两声、炫彩/异色/蹲点命中三连升调；不产生任何 API 调用。
final class YushangVoiceSFX {

    static let shared = YushangVoiceSFX()

    private let yushangEngine = AVAudioEngine()
    private let yushangPlayer = AVAudioPlayerNode()
    private let yushangSampleRate: Double = 44100
    private var yushangAttached = false
    private var yushangBuffers: [Int: AVAudioPCMBuffer] = [:]

    private init() {}

    /// tier：1 单牌 / 2 双牌 / 3 炫彩异色与蹲点命中
    func yushangPlay(tier: Int) {
        guard YushangVoiceSettings.yushangSfxEnabled, tier >= 1 else { return }
        guard let buffer = yushangBuffer(min(3, tier)) else { return }

        yushangActivateSession()
        if !yushangAttached {
            yushangEngine.attach(yushangPlayer)
            yushangEngine.connect(yushangPlayer,
                                  to: yushangEngine.mainMixerNode,
                                  format: buffer.format)
            yushangAttached = true
        }
        if !yushangEngine.isRunning {
            do { try yushangEngine.start() } catch { return }
        }
        yushangPlayer.volume = max(0, min(1, YushangVoiceSettings.yushangVolume)) * 0.85
        yushangPlayer.stop()
        yushangPlayer.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        yushangPlayer.play()
    }

    private func yushangActivateSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default,
                                                         options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true, options: [])
    }

    private func yushangBuffer(_ tier: Int) -> AVAudioPCMBuffer? {
        if let cached = yushangBuffers[tier] { return cached }

        let tones: [(Double, Double)] = {
            switch tier {
            case 1: return [(880, 0.10)]
            case 2: return [(988, 0.09), (1319, 0.11)]
            default: return [(784, 0.08), (1047, 0.08), (1568, 0.13)]
            }
        }()
        let gap = 0.055
        let total = tones.reduce(0) { $0 + $1.1 } + gap * Double(max(0, tones.count - 1))
        let frameCount = AVAudioFrameCount(total * yushangSampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: yushangSampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var index = 0
        for (toneIndex, tone) in tones.enumerated() {
            let count = Int(tone.1 * yushangSampleRate)
            let frequency = tone.0
            for i in 0..<count {
                let t = Double(i) / yushangSampleRate
                // 起落包络，避免爆音
                let attack = min(1.0, Double(i) / (0.005 * yushangSampleRate))
                let release = min(1.0, Double(count - i) / (0.02 * yushangSampleRate))
                let envelope = attack * release
                channel[index] = Float(sin(2.0 * .pi * frequency * t) * 0.5 * envelope)
                index += 1
            }
            if toneIndex < tones.count - 1 {
                let gapCount = Int(gap * yushangSampleRate)
                for _ in 0..<gapCount where index < Int(frameCount) {
                    channel[index] = 0
                    index += 1
                }
            }
        }

        yushangBuffers[tier] = buffer
        return buffer
    }
}

extension YushangVoiceSettings {
    static var yushangSfxEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_voice_sfx_enabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_voice_sfx_enabled") }
    }
}

extension YushangVoiceKind {
    /// 音效层级：单牌 1 / 双牌 2 / 炫彩异色 3
    var yushangSfxTier: Int {
        switch self {
        case .shiny, .alternate: return 3
        case .bigSweet, .smallSweet, .bigRough, .smallRough: return 2
        default: return 1
        }
    }
}
