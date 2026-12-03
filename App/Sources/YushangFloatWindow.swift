import UIKit
import SwiftUI

/// App 内可拖拽悬浮窗（独立 UIWindow）。
/// 用途：系统 PiP 不可用/启动失败时的常驻浮窗；整卡可拖动，位置与高度都记忆。
final class YushangFloatWindow {

    static let shared = YushangFloatWindow()

    private var yushangWin: UIWindow?
    private var yushangHost: UIHostingController<FloatCanvas>?
    private(set) var visible = false
    /// 当前紧凑模式（由 FloatPiPController 按尺寸判定后同步）
    private var yushangCompactMode = false
    /// 防误触锁定：锁定后拖动/捏合禁用（记忆）
    private var yushangLocked = UserDefaults.standard.bool(forKey: "yushang_float_locked")
    /// 双击切换的雷达放大模式（不记忆，默认列表）
    private var yushangRadarBig = false
    private var yushangPanGesture: UIPanGestureRecognizer?
    private var yushangPinchGesture: UIPinchGestureRecognizer?

    /// 卡片内容视图（有渲染内容）。PiP 的 activeVideoCallSourceView 需要非空内容的在屏视图，
    /// 空透明 UIView 会导致 startPictureInPicture 静默失败——App 内浮窗本体就是 source。
    var yushangHostView: UIView? {
        yushangHost?.view
    }

    /// PiP 活动期间把 source 缩到极小渲染面，但绝不清 alpha、不移除窗口。
    /// 参考 GlobalRefresh-PiP：source 必须保持「在屏且有渲染内容」；alpha=0 会让
    /// 系统判定 source 已消失，切 App 时 PiP 随即被回收。保留 2 物理像素渲染面。
    func yushangSetSuppressed(_ sup: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let win = self.yushangWin else { return }
            self.yushangSuppressed = sup
            if sup {
                let scale = win.screen.scale
                let side = max(1, 2 / scale)
                var f = win.frame
                f.size = CGSize(width: side, height: side)
                win.frame = f
                win.alpha = 1
                win.isHidden = false
                win.isUserInteractionEnabled = false
                self.yushangHost?.view.frame = CGRect(origin: .zero, size: f.size)
                self.yushangHost?.view.setNeedsLayout()
                self.yushangHost?.view.layoutIfNeeded()
            } else {
                win.alpha = 1
                win.isHidden = false
                win.isUserInteractionEnabled = !self.yushangLocked
                win.frame = self.yushangInitialFrame(CGSize(width: CGFloat(YushangFloatSettings.yushangPipWidth),
                                                              height: CGFloat(YushangFloatSettings.yushangPipHeight)))
                let size = win.frame.size
                self.yushangHost?.view.frame = CGRect(origin: .zero, size: size)
                self.yushangHost?.view.setNeedsLayout()
                self.yushangHost?.view.layoutIfNeeded()
            }
        }
    }

    // MARK: 显示 / 隐藏

    func show() {
        DispatchQueue.main.async { [weak self] in self?.yushangShow() }
    }

    func hide() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // PiP 正在使用卡片视图作 source 时只压暗，不销毁
            if self.yushangSuppressed { return }
            self.yushangWin?.isHidden = true
            self.yushangWin = nil
            self.yushangHost = nil
            self.visible = false
            UserDefaults.standard.set(false, forKey: "yushang_float_win_visible")
        }
    }

    /// PiP 活动期间是否压制 App 内浮窗（source 缩为极小渲染面）
    private(set) var yushangSuppressed = false

    func toggle() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.visible { self.hide() } else { self.show() }
        }
    }

    // MARK: 数据 / 尺寸同步（由 FloatPiPController 调）

    func yushangRefresh(data: FloatData) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.visible else { return }
            self.yushangHost?.rootView = self.yushangMakeRootView(data)
        }
    }

    /// 按紧凑模式重建卡片（FloatPiPController 尺寸/设置变化时调用）
    func yushangRebuild(compact: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.visible else { return }
            self.yushangCompactMode = compact
            self.yushangHost?.rootView = self.yushangMakeRootView(FloatPiPController.shared.currentData)
        }
    }

    /// 统一 rootView 构造（App 内浮窗带锁钮；锁定状态与雷达放大模式一并带上）
    private func yushangMakeRootView(_ data: FloatData) -> FloatCanvas {
        FloatCanvas(data: data,
                    yushangCompact: yushangCompactMode,
                    yushangLockBtn: true,
                    yushangLocked: yushangLocked,
                    yushangOnLockToggle: { [weak self] in self?.yushangToggleLock() },
                    yushangRadarBig: yushangRadarBig)
    }

    /// 锁定切换：锁后拖动/捏合禁用
    private func yushangToggleLock() {
        yushangLocked.toggle()
        UserDefaults.standard.set(yushangLocked, forKey: "yushang_float_locked")
        yushangPanGesture?.isEnabled = !yushangLocked
        yushangPinchGesture?.isEnabled = !yushangLocked
        yushangHost?.rootView = yushangMakeRootView(FloatPiPController.shared.currentData)
        YushangDiag.shared.log("浮窗锁定=\(yushangLocked)")
    }

    func yushangApplySize(_ size: CGSize) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.visible, let win = self.yushangWin else { return }
            var f = win.frame
            f.origin.y -= (size.height - f.height)   // 底边不动，向上长高
            f.size = size
            self.yushangClamp(&f)
            win.frame = f
            self.yushangHost?.view.frame = CGRect(origin: .zero, size: size)
            UserDefaults.standard.set(Int(size.height), forKey: "yushang_pip_height")
            UserDefaults.standard.set(Int(size.width), forKey: "yushang_pip_width")
        }
    }

    // MARK: 实现

    private func yushangShow() {
        guard yushangWin == nil else { return }
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).first else {
            YushangDiag.shared.log("浮窗窗口建立失败：无 scene")
            return
        }
        let size = FloatPiPController.yushangContentSize
        let win = UIWindow(windowScene: scene)
        win.windowLevel = .alert + 100
        win.backgroundColor = .clear
        win.frame = yushangInitialFrame(size)
        win.layer.cornerRadius = 18
        win.layer.cornerCurve = .continuous
        win.clipsToBounds = true
        win.layer.shadowColor = UIColor.black.cgColor
        win.layer.shadowOpacity = 0.5
        win.layer.shadowRadius = 10

        let host = UIHostingController(rootView: yushangMakeRootView(
            FloatPiPController.shared.currentData))
        host.view.frame = CGRect(origin: .zero, size: size)
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        win.rootViewController = UIViewController()
        win.rootViewController?.view.backgroundColor = .clear
        win.rootViewController?.view.addSubview(host.view)

        // 整卡拖动：pan 改 window 位置；松手时保存位置
        let pan = UIPanGestureRecognizer(target: self, action: #selector(yushangPan(_:)))
        win.addGestureRecognizer(pan)
        yushangPanGesture = pan

        // 双指捏合缩放：实时改 window 尺寸（保持比例），松手记忆并同步 PiP
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(yushangPinch(_:)))
        win.addGestureRecognizer(pinch)
        yushangPinchGesture = pinch

        // 双击：列表 ↔ 雷达放大切换（锁定状态下禁用）
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(yushangDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        win.addGestureRecognizer(doubleTap)

        // 恢复记忆的锁定状态
        if yushangLocked {
            pan.isEnabled = false
            pinch.isEnabled = false
        }

        win.isHidden = false
        win.makeKeyAndVisible()
        win.resignKey()
        // 让主窗口保持 key（浮窗只显示，不抢输入）
        scene.windows.first(where: { $0 != win })?.makeKey()

        yushangWin = win
        yushangHost = host
        visible = true
        UserDefaults.standard.set(true, forKey: "yushang_float_win_visible")
        YushangDiag.shared.log("浮窗窗口已建立 \(Int(size.width))x\(Int(size.height))")
    }

    private var yushangPanOrigin: CGPoint = .zero

    /// 双指捏合缩放：began 记基准尺寸，changed 按捏合比例等比缩放（保持当前宽高比），
    /// ended 存宽高并通知控制器重刷（紧凑模式切换 + PiP 尺寸同步，系统画中画窗口跟随 preferredContentSize）
    private var yushangPinchBase: CGSize = .zero

    @objc private func yushangPinch(_ g: UIPinchGestureRecognizer) {
        guard let win = yushangWin else { return }
        switch g.state {
        case .began:
            yushangPinchBase = win.frame.size
        case .changed:
            guard yushangPinchBase.width > 0, yushangPinchBase.height > 0 else { return }
            let w = max(100, min(500, yushangPinchBase.width * g.scale))
            let h = max(90, min(400, yushangPinchBase.height * g.scale))
            let size = CGSize(width: round(w), height: round(h))
            var f = win.frame
            // 以窗口中心为锚缩放
            let cx = f.midX, cy = f.midY
            f.size = size
            f.origin = CGPoint(x: cx - size.width / 2, y: cy - size.height / 2)
            yushangClamp(&f)
            win.frame = f
            yushangHost?.view.frame = CGRect(origin: .zero, size: size)
        case .ended, .cancelled:
            let w = Int(win.frame.width.rounded())
            let h = Int(win.frame.height.rounded())
            UserDefaults.standard.set(h, forKey: "yushang_pip_height")
            UserDefaults.standard.set(w, forKey: "yushang_pip_width")
            FloatPiPController.shared.yushangSettingsChanged()
            YushangDiag.shared.log("浮窗捏合缩放 → \(w)x\(h)")
        default:
            break
        }
    }

    @objc private func yushangPan(_ g: UIPanGestureRecognizer) {
        guard let win = yushangWin else { return }
        switch g.state {
        case .began:
            yushangPanOrigin = win.frame.origin
        case .changed:
            let t = g.translation(in: win)
            var f = win.frame
            f.origin = CGPoint(x: yushangPanOrigin.x + t.x, y: yushangPanOrigin.y + t.y)
            yushangClamp(&f)
            win.frame = f
        case .ended:
            let x = Int(win.frame.origin.x)
            let y = Int(win.frame.origin.y)
            UserDefaults.standard.set(["x": x, "y": y], forKey: "yushang_float_win_pos")
        default:
            break
        }
    }

    /// 双击：列表 ↔ 雷达放大（有世界坐标才生效）
    @objc private func yushangDoubleTap(_ g: UITapGestureRecognizer) {
        guard FloatPiPController.shared.currentData.selfWorld?.yushangValid == true else { return }
        yushangRadarBig.toggle()
        yushangHost?.rootView = yushangMakeRootView(FloatPiPController.shared.currentData)
        YushangDiag.shared.log("浮窗双击 → 雷达放大=\(yushangRadarBig)")
    }

    private func yushangInitialFrame(_ size: CGSize) -> CGRect {
        let screen = UIScreen.main.bounds
        let saved = UserDefaults.standard.dictionary(forKey: "yushang_float_win_pos") as? [String: Int]
        let x = CGFloat(saved?["x"] ?? Int((screen.width - size.width) / 2))
        let y = CGFloat(saved?["y"] ?? Int(screen.height - size.height - 130))
        var f = CGRect(origin: CGPoint(x: x, y: y), size: size)
        yushangClamp(&f)
        return f
    }

    /// 限制窗口始终留 40pt 在屏幕内
    private func yushangClamp(_ f: inout CGRect) {
        let screen = UIScreen.main.bounds
        f.origin.x = max(-f.width + 40, min(screen.width - 40, f.origin.x))
        f.origin.y = max(0, min(screen.height - 40, f.origin.y))
    }
}
