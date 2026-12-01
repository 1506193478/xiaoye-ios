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
    /// 战斗对手（H5 payload 的 battle 块，非战斗时为 null 或缺 baseConfId）
    var battle: Battle?

    enum FK: String, CodingKey {
        case name, weightPct, voice100, rare, list, rows, battle
    }

    struct Battle: Decodable {
        var baseConfId: Int?
        var name: String?
        var level: Int?
        var height: Double?
        var heightPct: Double?
        var weight: Double?
        var weightPct: Double?
        var voice: Double?
        var voiceText: String?

        enum BK: String, CodingKey {
            case baseConfId, name, level, height, heightPct, weight, weightPct, voice, voiceText
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: BK.self)
            baseConfId = try? c.decodeIfPresent(Int.self, forKey: .baseConfId)
            name = try? c.decodeIfPresent(String.self, forKey: .name)
            level = try? c.decodeIfPresent(Int.self, forKey: .level)
            height = Self.yushangNum(c, .height)
            heightPct = Self.yushangNum(c, .heightPct)
            weight = Self.yushangNum(c, .weight)
            weightPct = Self.yushangNum(c, .weightPct)
            voice = Self.yushangNum(c, .voice)
            voiceText = try? c.decodeIfPresent(String.self, forKey: .voiceText)
        }

        static func yushangNum(_ c: KeyedDecodingContainer<BK>, _ k: BK) -> Double? {
            if let d = try? c.decodeIfPresent(Double.self, forKey: k) { return d }
            if let s = try? c.decodeIfPresent(String.self, forKey: k) {
                return Double(s.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
            }
            return nil
        }

        /// H5 侧判据：有 baseConfId 才算战斗中
        var yushangActive: Bool { baseConfId != nil }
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

// MARK: - 悬浮窗卡片视图（PiP 内容 = 活 UIView，App 内回退面板也用它）

struct FloatCanvas: View {
    var data: FloatData

    private let yushangText = Color(red: 0.9, green: 0.93, blue: 1.0)
    private let yushangAccent = Color(red: 0.45, green: 0.5, blue: 1.0)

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
                yushangHeader
                if let battle = data.battle, battle.yushangActive {
                    yushangBattle(battle)
                }
                if data.rows.isEmpty {
                    yushangEmpty
                } else {
                    yushangRows
                }
            }
        }
    }

    /// 战斗对手块：红标「战斗中」+ 名字 + Lv + 身高/体重/声纹
    @ViewBuilder
    private func yushangBattle(_ b: FloatData.Battle) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Color(red: 0.9, green: 0.3, blue: 0.35))
                .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("战斗中")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 0.9, green: 0.3, blue: 0.35)))
                    Text(b.name.map { "\($0)" } ?? (b.baseConfId.map { "#\($0)" } ?? "-"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(yushangText)
                        .lineLimit(1)
                    if let lv = b.level {
                        Text("Lv.\(lv)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Color.white.opacity(0.6))
                    }
                    Spacer()
                }
                HStack(spacing: 8) {
                    if let h = b.height {
                        Text(String(format: "%.2fm", h / 100) + yushangPctSuffix(b.heightPct))
                            .font(.system(size: 12))
                            .foregroundColor(Color.white.opacity(0.55))
                    }
                    if let w = b.weight {
                        Text("体重 \(String(format: "%.2f", w))kg" + yushangPctSuffix(b.weightPct))
                            .font(.system(size: 12))
                            .foregroundColor(Color.white.opacity(0.55))
                    }
                    if let vt = b.voiceText {
                        Text(vt)
                            .font(.system(size: 12))
                            .foregroundColor(Color(red: 1.0, green: 0.8, blue: 0.4))
                            .lineLimit(1)
                    }
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }

    private func yushangPctSuffix(_ pct: Double?) -> String {
        guard let pct else { return "" }
        return "（\(Int(pct))%）"
    }

    @ViewBuilder
    private var yushangHeader: some View {        HStack(spacing: 8) {
            Circle()
                .fill(yushangAccent)
                .frame(width: 10, height: 10)
            Text("小野 · 附近")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(yushangText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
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
    }

    @ViewBuilder
    private var yushangEmpty: some View {
        Spacer()
        Text("暂无附近数据")
            .font(.system(size: 14))
            .foregroundColor(Color.white.opacity(0.4))
            .frame(maxWidth: .infinity)
        Spacer()
    }

    @ViewBuilder
    private var yushangRows: some View {
        ForEach(Array(data.rows.prefix(6).enumerated()), id: \.offset) { _, row in
            yushangRow(row)
        }
        Spacer(minLength: 12)
    }

    @ViewBuilder
    private func yushangRow(_ row: FloatData.Row) -> some View {
        HStack(spacing: 10) {
            yushangDot(row)
            Text(row.name ?? row.key ?? "-")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(row.stale == true ? Color.white.opacity(0.45) : yushangText)
                .lineLimit(1)
            Spacer()
            yushangWeightBadge(row)
            yushangVoiceBadge(row)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func yushangDot(_ row: FloatData.Row) -> some View {
        if row.rare == true {
            Circle().fill(Color(red: 0.9, green: 0.3, blue: 0.35)).frame(width: 7, height: 7)
        } else if row.stale == true {
            Circle().fill(Color.white.opacity(0.25)).frame(width: 7, height: 7)
        } else {
            Circle().fill(yushangAccent).frame(width: 7, height: 7)
        }
    }

    @ViewBuilder
    private func yushangWeightBadge(_ row: FloatData.Row) -> some View {
        if let w = row.weightPct {
            Text("体重 \(Int(w))%")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(red: 0.6, green: 0.85, blue: 1.0))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
        }
    }

    @ViewBuilder
    private func yushangVoiceBadge(_ row: FloatData.Row) -> some View {
        if row.voice100 == true {
            Text(row.voice100Label ?? "±100dB")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(red: 1.0, green: 0.8, blue: 0.4))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
        }
    }
}

// MARK: - PiP 控制器（VideoCall 内容源路线）

/// 参照 GlobalRefresh-PiP 的默认路线：
///   ContentSource(activeVideoCallSourceView: contentViewController:)
///   + 自定义 UIView 挂进 AVPictureInPictureVideoCallViewController。
/// PiP 窗口显示的是活视图（系统自动渲染），不再编码视频帧；
/// 「通话」语义不会被系统因无媒体内容挂起，切后台/切 App 保持。
final class FloatPiPController: NSObject, ObservableObject {

    static let shared = FloatPiPController()

    @Published var isActive = false
    @Published var fallbackActive = false
    private(set) var currentData = FloatData()

    /// PiP 内容尺寸：高度来自设置（记忆），宽度按 16:9
    static var yushangContentSize: CGSize { YushangFloatSettings.yushangCardSize }

    private var yushangSourceView: UIView?
    private var yushangContentController: AVPictureInPictureVideoCallViewController?
    private var yushangHosting: UIHostingController<FloatCanvas>?
    private var yushangPip: AVPictureInPictureController?
    private var yushangPossibleObs: NSKeyValueObservation?
    private var yushangStartWork: DispatchWorkItem?
    private var yushangStarted = false
    private var yushangPipRequested = false
    private var yushangAttempt = 0

    private static let yushangMaxAttempts = 20

    // MARK: 数据入口（设置面板已应用变换）

    func update(from dict: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(dict),
              let data = try? JSONSerialization.data(withJSONObject: dict),
              let parsed = try? JSONDecoder().decode(FloatData.self, from: data) else { return }
        let applied = YushangFloatSettings.yushangApply(parsed)
        currentData = applied
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.yushangHosting?.rootView = FloatCanvas(data: self.currentData)
            self.yushangHosting?.view.setNeedsLayout()
            self.yushangHosting?.view.layoutIfNeeded()
            // App 内浮窗同步刷数据
            YushangFloatWindow.shared.yushangRefresh(data: self.currentData)
        }
    }

    /// 设置面板改动后调用：活视图重刷 + 尺寸同步（高度滑条即时生效）
    func yushangSettingsChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let size = Self.yushangContentSize
            self.yushangHosting?.rootView = FloatCanvas(data: self.currentData)
            self.yushangHosting?.view.frame = CGRect(origin: .zero, size: size)
            self.yushangHosting?.view.setNeedsLayout()
            self.yushangHosting?.view.layoutIfNeeded()
            self.yushangContentController?.preferredContentSize = size
            self.yushangSourceView?.frame = CGRect(origin: .zero, size: size)
            if self.isActive {
                YushangDiag.shared.log("PiP 尺寸已更新 \(Int(size.width))x\(Int(size.height))")
            }
            // App 内浮窗同步（存在即调，PiP 模式下它未显示时内部直接忽略）
            YushangFloatWindow.shared.yushangApplySize(size)
        }
    }

    // MARK: 开关

    func start() { DispatchQueue.main.async { self.yushangStart() } }
    func stop() { DispatchQueue.main.async { self.yushangStop() } }

    func toggle() {
        DispatchQueue.main.async {
            if self.isActive || self.yushangStarted { self.yushangStop() } else { self.yushangStart() }
        }
    }

    // MARK: 启动（VideoCall 路线）

    private func yushangStart() {
        guard !yushangStarted else { return }
        yushangStarted = true
        yushangAttempt = 0
        yushangPipRequested = false

        // VideoCall PiP 的音频前置：playback + mixWithOthers（不抢别的 App 音频）
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
            try session.setActive(true)
        } catch {
            YushangDiag.shared.log("音频会话失败: \(error.localizedDescription)")
        }
        // 静音循环保底（VideoCall 本身保活，这是兜底）
        YushangSilenceLoop.shared.start()

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            YushangDiag.shared.log("系统不支持 PiP，走 App 内回退面板")
            yushangFallbackStart()
            return
        }

        // 1) 源 view：必须在屏、bounds 非空（系统启动 PiP 的硬条件）
        let source = UIView(frame: CGRect(origin: .zero, size: Self.yushangContentSize))
        source.backgroundColor = .clear
        source.isOpaque = false
        source.isUserInteractionEnabled = false
        source.layer.cornerRadius = 18
        source.layer.cornerCurve = .continuous
        source.clipsToBounds = true
        guard let window = Self.yushangKeyWindow() else {
            YushangDiag.shared.log("PiP 挂载失败：拿不到窗口")
            yushangFallbackStart()
            return
        }
        window.addSubview(source)
        yushangSourceView = source

        // 2) 通话内容控制器：装活卡片视图
        let content = AVPictureInPictureVideoCallViewController()
        content.preferredContentSize = Self.yushangContentSize
        content.view.backgroundColor = .clear
        content.view.isOpaque = false
        content.view.clipsToBounds = true
        let host = UIHostingController(rootView: FloatCanvas(data: currentData))
        host.view.frame = CGRect(origin: .zero, size: Self.yushangContentSize)
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        content.addChild(host)
        content.view.addSubview(host.view)
        host.didMove(toParent: content)
        yushangContentController = content
        yushangHosting = host

        // 3) 内容源 + 控制器
        let source2 = AVPictureInPictureController.ContentSource(
            activeVideoCallSourceView: source,
            contentViewController: content
        )
        let pip = AVPictureInPictureController(contentSource: source2)
        pip.delegate = self
        pip.requiresLinearPlayback = true
        yushangPip = pip

        yushangPossibleObs = pip.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] _, change in
            DispatchQueue.main.async {
                guard let self else { return }
                YushangDiag.shared.log("PiP possible=\(change.newValue ?? false)")
                self.yushangPollStart()
            }
        }

        YushangDiag.shared.log("PiP VideoCall 路线已构建 size=\(Int(Self.yushangContentSize.width))x\(Int(Self.yushangContentSize.height)) onScreen=\(source.window != nil)")
        yushangPollStart()
    }

    /// 轮询就绪再 start（源在屏 + possible），最多 20 次 × 0.5s
    private func yushangPollStart() {
        guard yushangStarted, !yushangPipRequested, let pip = yushangPip else { return }
        yushangStartWork?.cancel()
        guard let source = yushangSourceView else { return }
        let sourceReady = !source.bounds.isEmpty && source.window != nil
        if sourceReady && pip.isPictureInPicturePossible {
            yushangPipRequested = true
            pip.startPictureInPicture()
            YushangDiag.shared.log("PiP startPictureInPicture 已调用 attempt=\(yushangAttempt)")
            return
        }
        guard yushangAttempt < Self.yushangMaxAttempts else {
            YushangDiag.shared.log("PiP 就绪轮询超时（sourceReady=\(sourceReady) possible=\(pip.isPictureInPicturePossible)），走 App 内回退面板")
            yushangFallbackStart()
            return
        }
        yushangAttempt += 1
        let work = DispatchWorkItem { [weak self] in self?.yushangPollStart() }
        yushangStartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func yushangStop() {
        yushangStarted = false
        yushangPipRequested = false
        yushangStartWork?.cancel()
        yushangStartWork = nil
        yushangPossibleObs?.invalidate()
        yushangPossibleObs = nil
        yushangPip?.stopPictureInPicture()
        yushangPip?.delegate = nil
        yushangPip = nil
        yushangHosting?.willMove(toParent: nil)
        yushangHosting?.view.removeFromSuperview()
        yushangHosting?.removeFromParent()
        yushangHosting = nil
        yushangContentController = nil
        yushangSourceView?.removeFromSuperview()
        yushangSourceView = nil
        YushangSilenceLoop.shared.stop()
        YushangFloatWindow.shared.hide()
        isActive = false
        fallbackActive = false
        yushangNotifyState()
    }

    private func yushangFallbackStart() {
        isActive = true
        fallbackActive = true
        YushangFloatWindow.shared.show()
        YushangDiag.shared.log("App 内浮窗已显示（可拖动）")
        yushangNotifyState()
    }

    private func yushangFallbackStop() {
        fallbackActive = false
        isActive = false
        YushangFloatWindow.shared.hide()
        yushangNotifyState()
    }

    private func yushangNotifyState() {
        NotificationCenter.default.post(name: .yushangPipChanged, object: nil)
        WebShell.shared.pushFloatState(open: isActive)
    }

    private static func yushangKeyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })
            ?? scenes.flatMap { $0.windows }.first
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
        YushangDiag.shared.log("PiP 启动失败: " + error.localizedDescription)
        yushangPipRequested = false
        yushangFallbackStart()
    }

    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 即将关闭")
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 已关闭")
        if yushangStarted { yushangStop() }
        isActive = false
        fallbackActive = false
        yushangNotifyState()
    }
}
