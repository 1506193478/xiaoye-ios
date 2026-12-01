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
        // H5 实际负载用 list；rows 为兼容旧格式保留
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

// MARK: - 悬浮窗画布（640x360 深色玻璃卡）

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

// MARK: - PiP 承载视图

/// 指定 layerClass 为 AVSampleBufferDisplayLayer
final class YushangPipLayerView: UIView {
    override static var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var yushangDisplayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }
}

// MARK: - PiP 控制器

/// sample-buffer 模式 PiP：SwiftUI 卡片离屏渲染到 640x360 BGRA 像素池，
/// 10fps enqueue 到 AVSampleBufferDisplayLayer，由系统 PiP 窗口置顶悬浮。
/// PiP 不可用时回退为 App 内悬浮面板（RootView 监听 yushangFloatUpdate 展示）。
final class FloatPiPController: NSObject, ObservableObject {

    static let shared = FloatPiPController()

    @Published var isActive = false
    @Published var fallbackActive = false
    private(set) var currentData = FloatData()

    private var yushangHosting: UIHostingController<FloatCanvas>?
    private weak var yushangCanvasView: UIView?
    private var yushangLayerHost: YushangPipLayerView?
    private var yushangPipController: AVPictureInPictureController?
    private var yushangRenderTimer: Timer?
    private var yushangPipPossibleObservation: NSKeyValueObservation?
    private var yushangLoggedEnqueueError = false
    private var yushangTimebase: CMTimebase?
    private var yushangFrameIndex: Int64 = 0
    private var yushangEnqueuedFrames = 0

    // MARK: 数据入口（WebShell floatData 消息）

    func update(from dict: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(dict),
              let data = try? JSONSerialization.data(withJSONObject: dict),
              let parsed = try? JSONDecoder().decode(FloatData.self, from: data) else { return }
        currentData = parsed
        DispatchQueue.main.async {
            self.yushangHosting?.rootView = FloatCanvas(data: self.currentData)
        }
    }

    // MARK: 开关

    func start() {
        DispatchQueue.main.async { self.yushangStart() }
    }

    func stop() {
        DispatchQueue.main.async { self.yushangStop() }
    }

    func toggle() {
        DispatchQueue.main.async {
            if self.isActive { self.yushangStop() } else { self.yushangStart() }
        }
    }

    private func yushangStart() {
        guard yushangPipController == nil else { return }

        // 音频会话：PiP 的硬性前置条件（缺了 startPictureInPicture 直接失败）
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            YushangDiag.shared.log("系统不支持 PiP，走 App 内回退面板")
            yushangFallbackStart()
            return
        }

        yushangEnsureAttached()
        guard let layerHost = yushangLayerHost else {
            YushangDiag.shared.log("PiP 源视图挂载失败，走 App 内回退面板")
            yushangFallbackStart()
            return
        }
        let displayLayer = layerHost.yushangDisplayLayer
        displayLayer.frame = CGRect(x: 0, y: 0, width: 640, height: 360)
        displayLayer.preventsDisplaySleepDuringVideoPlayback = false
        yushangSetupTimebase(displayLayer)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(yushangLayerDecodeFailed(_:)),
                                               name: .AVSampleBufferDisplayLayerFailedToDecode,
                                               object: displayLayer)

        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: displayLayer,
            playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self                     // 之前漏赋值：没有代理收不到启动失败回调
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        yushangPipController = controller
        yushangPipPossibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.new]) { [weak self] _, change in
            guard let self else { return }
            if change.newValue == false && self.isActive {
                self.yushangFallbackStart()
            }
        }

        yushangRequireTimer()
        // 必须先塞入至少一帧再启动，否则系统判定「无内容」拒绝拉起
        yushangRenderFrame()
        YushangDiag.shared.log("PiP 首帧已入队，possible=\(controller.isPictureInPicturePossible)")
        controller.startPictureInPicture()
        YushangDiag.shared.log("PiP startPictureInPicture 已调用，possible=\(controller.isPictureInPicturePossible)")
    }

    private func yushangStop() {
        NotificationCenter.default.removeObserver(self, name: .AVSampleBufferDisplayLayerFailedToDecode, object: nil)
        yushangTimebase = nil
        yushangRenderTimer?.invalidate()
        yushangRenderTimer = nil
        yushangPipController?.stopPictureInPicture()
        yushangPipController = nil
        yushangPipPossibleObservation?.invalidate()
        yushangPipPossibleObservation = nil
        yushangLayerHost?.yushangDisplayLayer.flushAndRemoveImage()
        yushangLayerHost?.removeFromSuperview()
        yushangLayerHost = nil
        yushangHosting?.willMove(toParent: nil)
        yushangHosting?.view.removeFromSuperview()
        yushangHosting?.removeFromParent()
        yushangHosting = nil
        yushangCanvasView = nil
        isActive = false
        fallbackActive = false
        yushangNotifyState()
    }

    // MARK: 源视图挂载

    /// 把「画布源视图」和「显示层视图」挂到主窗口最底层（被 App 自身界面完全遮挡，用户不可见）。
    /// 关键点：源视图必须在屏幕上的真实窗口层级里，drawHierarchy 才画得出内容；
    /// 之前用独立 UIWindow 且没设 windowScene，等于没上屏，抓出来必然是空白。
    private func yushangEnsureAttached() {
        if yushangLayerHost != nil { return }
        guard let rootVC = Self.yushangActiveRootViewController(),
              let rootView = rootVC.view else {
            YushangDiag.shared.log("PiP 挂载失败：拿不到根视图")
            return
        }
        let host = UIHostingController(rootView: FloatCanvas(data: currentData))
        host.view.frame = CGRect(x: 0, y: 0, width: 640, height: 360)
        host.view.backgroundColor = .clear
        // 放到最上层且 alpha=0.01：用户几乎看不见，但对系统是「在屏可见」。
        // 若被不透明界面完全遮挡，CoreAnimation 会中断渲染器（Operation Interrupted），PiP 一直转圈。
        host.view.alpha = 0.01
        host.view.isUserInteractionEnabled = false
        rootVC.addChild(host)
        rootView.addSubview(host.view)
        host.didMove(toParent: rootVC)
        yushangHosting = host
        yushangCanvasView = host.view

        let lv = YushangPipLayerView(frame: CGRect(x: 0, y: 0, width: 640, height: 360))
        lv.backgroundColor = .clear
        lv.alpha = 0.01
        lv.isUserInteractionEnabled = false
        rootView.addSubview(lv)
        yushangLayerHost = lv

        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        YushangDiag.shared.log("PiP 源视图已挂载 onScreen=\(lv.window != nil)")
    }

    private static func yushangActiveRootViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })
            ?? scenes.flatMap { $0.windows }.first
        guard var top = window?.rootViewController else { return nil }
        while let p = top.presentedViewController { top = p }
        return top
    }

    // MARK: 帧定时器

    /// AVSampleBufferDisplayLayer 必须先有控制时间基并处于「播放」状态，
    /// 否则系统判定无时间轴推进，PiP 永远停在转圈占位图。
    private func yushangSetupTimebase(_ layer: AVSampleBufferDisplayLayer) {
        var tb: CMTimebase?
        let status = CMTimebaseCreateWithMasterClock(allocator: kCFAllocatorDefault,
                                                     masterClock: CMClockGetHostTimeClock(),
                                                     timebaseOut: &tb)
        guard status == noErr, let timebase = tb else {
            YushangDiag.shared.log("PiP 时间基创建失败 status=\(status)")
            return
        }
        CMTimebaseSetTime(timebase, time: .zero)
        CMTimebaseSetRate(timebase, rate: 1.0)
        layer.controlTimebase = timebase
        yushangTimebase = timebase
        yushangFrameIndex = 0
        YushangDiag.shared.log("PiP 时间基已就绪")
    }

    @objc private func yushangLayerDecodeFailed(_ note: Notification) {
        let key = AVSampleBufferDisplayLayerFailedToDecodeNotificationErrorKey
        let err = note.userInfo?[key] as? Error
        YushangDiag.shared.log("PiP 解码失败: " + (err?.localizedDescription ?? "未知"))
        yushangLayerHost?.yushangDisplayLayer.flush()
    }

    private func yushangRequireTimer() {
        guard yushangRenderTimer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.yushangRenderFrame()
        }
        RunLoop.main.add(t, forMode: .common)
        yushangRenderTimer = t
    }

    // MARK: 离屏渲染 → CMSampleBuffer

    private func yushangRenderFrame() {
        guard let layerHost = yushangLayerHost else { return }
        let displayLayer = layerHost.yushangDisplayLayer
        // 系统打断（切后台/PiP 转场）后层会要求 flush，不 flush 就一直不恢复渲染
        if displayLayer.requiresFlushToResumeDecoding { displayLayer.flush() }
        guard displayLayer.isReadyForMoreMediaData else { return }
        guard let hostView = yushangHosting?.view, hostView.bounds.width > 0 else { return }

        var pixelBuffer: CVPixelBuffer?
        // ⚠️ AVSampleBufferDisplayLayer 只接受 IOSurface 背书的像素缓冲，缺这个键会入队后不渲染（一直转圈）
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        let status = CVPixelBufferCreate(kCFAllocatorDefault, 640, 360,
                                         kCVPixelFormatType_32BGRA,
                                         attrs as CFDictionary, &pixelBuffer)
        guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: 640, height: 360,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return }

        UIGraphicsPushContext(ctx)
        hostView.drawHierarchy(in: hostView.bounds, afterScreenUpdates: false)
        UIGraphicsPopContext()

        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil,
                                                     imageBuffer: buffer,
                                                     formatDescriptionOut: &format)
        guard let format else { return }
        yushangFrameIndex += 1
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 10),
            presentationTimeStamp: CMTime(value: yushangFrameIndex, timescale: 10),
            decodeTimeStamp: CMTime.invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateForImageBuffer(allocator: nil,
                                           imageBuffer: buffer,
                                           dataReady: true,
                                           makeDataReadyCallback: nil,
                                           refcon: nil,
                                           formatDescription: format,
                                           sampleTiming: &timing,
                                           sampleBufferOut: &sample)
        if let sample {
            // 实时卡：要求立即上屏，否则层会攒帧等时间轴（表现为一直转圈）
            if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
               CFArrayGetCount(attachments) > 0 {
                let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
                CFDictionarySetValue(dict,
                                     Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                     Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
            }
            displayLayer.enqueue(sample)
            yushangEnqueuedFrames += 1
            if yushangEnqueuedFrames % 30 == 1 {
                YushangDiag.shared.log("PiP 已入队 \(yushangEnqueuedFrames) 帧")
            }
            if let err = displayLayer.error, !yushangLoggedEnqueueError {
                yushangLoggedEnqueueError = true
                YushangDiag.shared.log("PiP 层错误: " + err.localizedDescription)
            }
        }
    }

    // MARK: fallback（PiP 不可用 → App 内面板）

    private func yushangFallbackStart() {
        isActive = true
        fallbackActive = true
        yushangRequireTimer()
        yushangNotifyState()
    }

    private func yushangNotifyState() {
        NotificationCenter.default.post(name: .yushangPipChanged, object: nil)
        WebShell.shared.pushFloatState(open: isActive)
    }
}

// MARK: - AVPictureInPictureSampleBufferPlaybackDelegate

extension FloatPiPController: AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    setPlaying playing: Bool) {
        // 静态数据卡：渲染由外部 10fps Timer 手动 enqueue，无需 requestMediaDataWhenReady
        // （该 API 每次invalidate前一次回调，重复调用会冲突，故留空）
    }

    /// 时间轴：静态卡片给一个无限时长区间，系统才不会判定「已播完」
    /// 注意方法名以 SDK 实际导入为准：pictureInPictureControllerTimeRangeForPlayback(_:)
    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: .positiveInfinity)
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    didTransitionToRenderSize newRenderSize: CMVideoDimensions) {
        // PiP 尺寸变化：无需处理，层内容自动缩放
    }

    /// 新版 SDK 把该 getter 导入为方法而非属性，名字以编译提示为准
    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        false
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    skipByInterval skipInterval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    setRequiresLinearPlayback requiresLinearPlayback: Bool) {
        // 静态卡片无需线性播放约束
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        YushangDiag.shared.log("PiP 启动失败: " + error.localizedDescription)
        yushangFallbackStart()
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 系统悬浮窗已出现")
        isActive = true
        fallbackActive = false
        yushangNotifyState()
    }

    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        isActive = true
        fallbackActive = false
        yushangNotifyState()
    }

    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 即将关闭")
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        yushangStop()
    }
}
