import Foundation
import AVFoundation
import AVKit
import SwiftUI
import UIKit

// MARK: - 附近宠物数据（宽容解码：字段可缺、类型可错）

struct FloatData: Decodable {

    struct Row: Decodable {
        var key: String?
        var name: String?
        var weightPct: Double?
        var voice100: Bool?
        var voice100Label: String?
        var stale: Bool?
        var rare: Bool?

        enum RK: String, CodingKey {
            case key, name, weightPct, voice100, voice100Label, stale, rare
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: RK.self)
            key = try? c.decodeIfPresent(String.self, forKey: .key)
            name = try? c.decodeIfPresent(String.self, forKey: .name)
            weightPct = Self.yushangNumber(c, forKey: .weightPct)
            voice100 = Self.yushangBool(c, forKey: .voice100)
            voice100Label = try? c.decodeIfPresent(String.self, forKey: .voice100Label)
            stale = Self.yushangBool(c, forKey: .stale)
            rare = Self.yushangBool(c, forKey: .rare)
        }

        /// Double 或 "98%" 式字符串都接受
        static func yushangNumber(_ c: KeyedDecodingContainer<RK>, forKey k: RK) -> Double? {
            if let d = try? c.decodeIfPresent(Double.self, forKey: k) { return d }
            if let s = try? c.decodeIfPresent(String.self, forKey: k) {
                return Double(s.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
            }
            return nil
        }

        /// Bool 或 0/1 数字都接受
        static func yushangBool(_ c: KeyedDecodingContainer<RK>, forKey k: RK) -> Bool? {
            if let b = try? c.decodeIfPresent(Bool.self, forKey: k) { return b }
            if let n = try? c.decodeIfPresent(Int.self, forKey: k) { return n != 0 }
            return nil
        }
    }

    var name: String?
    var weightPct: Double?
    var voice100: Bool?
    var rare: Bool?
    var rows: [Row] = []

    enum FK: String, CodingKey {
        case name, weightPct, voice100, rare, list, rows
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: FK.self)
        name = try? c.decodeIfPresent(String.self, forKey: .name)
        if let d = try? c.decodeIfPresent(Double.self, forKey: .weightPct) {
            weightPct = d
        } else if let s = try? c.decodeIfPresent(String.self, forKey: .weightPct) {
            weightPct = Double(s.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
        }
        if let b = try? c.decodeIfPresent(Bool.self, forKey: .voice100) {
            voice100 = b
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .voice100) {
            voice100 = n != 0
        }
        rare = try? c.decodeIfPresent(Bool.self, forKey: .rare)
        if let decoded = try? c.decodeIfPresent([Row].self, forKey: .list) {
            rows = decoded
        } else if let decoded = try? c.decodeIfPresent([Row].self, forKey: .rows) {
            rows = decoded
        } else {
            rows = []
        }
    }
}

// MARK: - 悬浮窗画布（PiP 不可用时的 App 内回退面板）

struct FloatCanvas: View {
    var data: FloatData

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18)
                .fill(
                    LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.13),
                                            Color(red: 0.09, green: 0.08, blue: 0.2)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color(red: 0.45, green: 0.5, blue: 1.0))
                        .frame(width: 10, height: 10)
                    Text("小野 · 附近")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color(red: 0.9, green: 0.93, blue: 1.0))
                    Spacer()
                    if data.rare == true {
                        Text("稀有")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color(red: 0.9, green: 0.3, blue: 0.35)))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                if data.rows.isEmpty {
                    Spacer()
                    Text("暂无附近数据")
                        .font(.system(size: 14))
                        .foregroundColor(Color.white.opacity(0.4))
                        .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ForEach(Array(data.rows.prefix(6).enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(row.rare == true
                                      ? Color(red: 0.9, green: 0.3, blue: 0.35)
                                      : (row.stale == true
                                         ? Color.white.opacity(0.25)
                                         : Color(red: 0.45, green: 0.5, blue: 1.0)))
                                .frame(width: 7, height: 7)
                            Text(row.name ?? row.key ?? "-")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(row.stale == true
                                                 ? Color.white.opacity(0.45)
                                                 : Color(red: 0.9, green: 0.93, blue: 1.0))
                                .lineLimit(1)
                            Spacer()
                            if let w = row.weightPct {
                                Text("体重 \(Int(w))%")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color(red: 0.6, green: 0.85, blue: 1.0))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                            }
                            if row.voice100 == true {
                                Text(row.voice100Label ?? "±100dB")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color(red: 1.0, green: 0.8, blue: 0.4))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    Spacer(minLength: 12)
                }
            }
        }
    }
}

// MARK: - PiP 控制器（AVPlayer 视频路径）

/// 悬浮窗实现：把卡片画成图 → 编码成 3 秒循环视频 → AVPlayer 播放 → 系统画中画。
/// 之前用 AVSampleBufferDisplayLayer 自定义播放源，入队成功（status=1/err=nil）但画中画
/// 始终停在加载转圈，判定该路径在 iOS 16 不可用，故改走播放器 + 视频。
final class FloatPiPController: NSObject, ObservableObject {

    static let shared = FloatPiPController()

    @Published var isActive = false
    @Published var fallbackActive = false
    private(set) var currentData = FloatData()

    private var yushangPlayer: AVQueuePlayer?
    private var yushangLooper: AVPlayerLooper?
    private var yushangPlayerLayer: AVPlayerLayer?
    private var yushangLayerHost: UIView?
    private var yushangPip: AVPictureInPictureController?
    private var yushangPossibleObs: NSKeyValueObservation?
    private var yushangPipRequested = false
    private var yushangVideoURL: URL?
    private var yushangStarted = false
    private var yushangRendering = false
    private var yushangPendingRefresh = false
    private var yushangLastSignature = ""
    private var yushangLastRenderAt = Date.distantPast
    private var yushangVideoSeq = 0

    // MARK: 数据入口

    func update(from dict: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(dict),
              let data = try? JSONSerialization.data(withJSONObject: dict),
              let parsed = try? JSONDecoder().decode(FloatData.self, from: data) else { return }
        let applied = YushangFloatSettings.yushangApply(parsed)
        let signature = Self.yushangSignature(applied)
        currentData = applied
        guard signature != yushangLastSignature else { return }
        yushangLastSignature = signature
        yushangScheduleRefresh()
    }

    /// 设置面板改动后调用：重算签名并强制重渲染
    func yushangSettingsChanged() {
        let applied = YushangFloatSettings.yushangApply(currentData)
        yushangLastSignature = Self.yushangSignature(applied)
        currentData = applied
        if yushangStarted {
            yushangLastRenderAt = .distantPast
            yushangScheduleRefresh()
        }
    }

    private static func yushangSignature(_ d: FloatData) -> String {
        var s = (d.rare == true ? "R" : "-")
        for r in d.rows.prefix(6) {
            s += "|" + (r.name ?? r.key ?? "-") + ":" + String(r.weightPct ?? -1) + (r.voice100 == true ? "v" : "")
        }
        return s
    }

    // MARK: 开关

    func start() { DispatchQueue.main.async { self.yushangStart() } }
    func stop() { DispatchQueue.main.async { self.yushangStop() } }

    func toggle() {
        DispatchQueue.main.async {
            if self.isActive { self.yushangStop() } else { self.yushangStart() }
        }
    }

    private func yushangStart() {
        // 已初始化过：PiP 被关掉时重新拉起即可，不必重建播放器
        if yushangStarted, let _ = yushangPip {
            yushangPlayer?.play()
            yushangPipRequested = false
            yushangTryStartPip()
            YushangDiag.shared.log("PiP 重新拉起")
            return
        }
        yushangStarted = true

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)
        // 视频无音轨：静音循环保活，否则切后台进程被挂起，画中画会被系统收回
        YushangSilenceLoop.shared.start()

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            YushangDiag.shared.log("系统不支持 PiP，走 App 内回退面板")
            yushangFallbackStart()
            return
        }

        let player = AVQueuePlayer()
        player.isMuted = true
        yushangPlayer = player

        let layer = AVPlayerLayer(player: player)
        layer.frame = CGRect(x: 0, y: 0, width: 640, height: 360)
        layer.videoGravity = .resizeAspect
        yushangPlayerLayer = layer

        if let window = Self.yushangKeyWindow() {
            let host = UIView(frame: CGRect(x: 0, y: 0, width: 640, height: 360))
            host.backgroundColor = .clear
            host.isUserInteractionEnabled = false
            host.layer.addSublayer(layer)
            // 置于最底层：被 App 不透明背景遮住，用户看不见，但层在屏可见
            window.insertSubview(host, at: 0)
            yushangLayerHost = host
            YushangDiag.shared.log("PiP 播放层已挂载 onScreen=\(host.window != nil)")
        } else {
            YushangDiag.shared.log("PiP 挂载失败：拿不到窗口")
        }

        let pip = AVPictureInPictureController(playerLayer: layer)
        pip?.delegate = self
        pip?.canStartPictureInPictureAutomaticallyFromInline = true
        yushangPip = pip
        yushangPossibleObs = pip?.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] _, change in
            DispatchQueue.main.async {
                guard let self, self.yushangStarted else { return }
                YushangDiag.shared.log("PiP possible=\(change.newValue ?? false)")
                if change.newValue == true { self.yushangTryStartPip() }
            }
        }

        yushangRenderVideo { [weak self] ok in
            guard let self, self.yushangStarted else { return }
            if !ok {
                YushangDiag.shared.log("PiP 视频生成失败，走 App 内回退面板")
                self.yushangFallbackStart()
                return
            }
            self.yushangSwapItem()
            self.yushangPlayer?.play()
            YushangDiag.shared.log("PiP 视频就绪 possible=\(self.yushangPip?.isPictureInPicturePossible ?? false)")
            self.yushangTryStartPip()
        }
    }

    /// 等系统报告 possible=true 再拉起，过早调用会直接失败
    private func yushangTryStartPip() {
        guard yushangStarted, let pip = yushangPip else { return }
        guard pip.isPictureInPicturePossible else { return }
        guard !pip.isPictureInPictureActive, !yushangPipRequested else { return }
        yushangPipRequested = true
        pip.startPictureInPicture()
        YushangDiag.shared.log("PiP startPictureInPicture 已调用")
    }

    private func yushangStop() {
        yushangStarted = false
        yushangPipRequested = false
        yushangPossibleObs?.invalidate()
        yushangPossibleObs = nil
        yushangPip?.stopPictureInPicture()
        yushangPip?.delegate = nil
        yushangPip = nil
        yushangLooper?.disableLooping()
        yushangLooper = nil
        yushangPlayer?.pause()
        yushangPlayer?.removeAllItems()
        yushangPlayer = nil
        yushangPlayerLayer?.removeFromSuperlayer()
        yushangPlayerLayer = nil
        yushangLayerHost?.removeFromSuperview()
        yushangLayerHost = nil
        if let url = yushangVideoURL { try? FileManager.default.removeItem(at: url) }
        yushangVideoURL = nil
        YushangSilenceLoop.shared.stop()
        yushangLastSignature = ""
        isActive = false
        fallbackActive = false
        yushangNotifyState()
    }

    // MARK: 视频生成与换片

    private func yushangScheduleRefresh() {
        guard yushangStarted else { return }
        guard !yushangRendering else {
            yushangPendingRefresh = true
            return
        }
        // 编码限流：附近数据可能每秒变，2 秒内的变化合并到下一次
        let since = Date().timeIntervalSince(yushangLastRenderAt)
        if since < 2 {
            guard !yushangPendingRefresh else { return }
            yushangPendingRefresh = true
            DispatchQueue.main.asyncAfter(deadline: .now() + (2 - since)) { [weak self] in
                self?.yushangPendingRefresh = false
                self?.yushangScheduleRefresh()
            }
            return
        }
        yushangLastRenderAt = Date()
        yushangRenderVideo { [weak self] ok in
            guard let self, self.yushangStarted else { return }
            if ok {
                self.yushangSwapItem()
                self.yushangPlayer?.play()
            }
        }
    }

    private func yushangRenderVideo(completion: @escaping (Bool) -> Void) {
        guard !yushangRendering else { completion(false); return }
        yushangRendering = true
        yushangVideoSeq += 1
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("yushang-pip-\(yushangVideoSeq).mp4")
        let image = YushangCardRenderer.yushangImage(data: currentData)
        let oldURL = yushangVideoURL
        YushangPiPVideoWriter.yushangWrite(image: image, to: url) { [weak self] ok in
            guard let self else { return }
            self.yushangRendering = false
            if ok {
                self.yushangVideoURL = url
                if let old = oldURL { try? FileManager.default.removeItem(at: old) }
                YushangDiag.shared.log("PiP 视频已生成 \(self.yushangVideoSeq)")
            }
            completion(ok)
        }
    }

    private func yushangSwapItem() {
        guard let player = yushangPlayer, let url = yushangVideoURL else { return }
        yushangLooper?.disableLooping()
        let item = AVPlayerItem(url: url)
        yushangLooper = AVPlayerLooper(player: player, templateItem: item)
    }

    private static func yushangKeyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })
            ?? scenes.flatMap { $0.windows }.first
    }

    // MARK: fallback（PiP 不可用 → App 内面板）

    private func yushangFallbackStart() {
        isActive = true
        fallbackActive = true
        yushangNotifyState()
    }

    private func yushangNotifyState() {
        NotificationCenter.default.post(name: .yushangPipChanged, object: nil)
        WebShell.shared.pushFloatState(open: isActive)
    }
}

// MARK: - AVPictureInPictureControllerDelegate

extension FloatPiPController: AVPictureInPictureControllerDelegate {

    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        isActive = true
        fallbackActive = false
        yushangNotifyState()
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 系统悬浮窗已出现")
        isActive = true
        fallbackActive = false
        yushangNotifyState()
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        YushangDiag.shared.log("PiP 启动失败: " + error.localizedDescription + " possible=\(pictureInPictureController.isPictureInPicturePossible)")
        yushangPipRequested = false
        yushangFallbackStart()
    }

    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 即将关闭")
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 已关闭")
        yushangPipRequested = false
        isActive = false
        fallbackActive = false
        yushangNotifyState()
    }
}
