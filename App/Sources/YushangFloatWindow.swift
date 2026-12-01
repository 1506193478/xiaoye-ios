import UIKit
import SwiftUI

/// App 内可拖拽悬浮窗（独立 UIWindow）。
/// 用途：系统 PiP 不可用/启动失败时的常驻浮窗；整卡可拖动，位置与高度都记忆。
final class YushangFloatWindow {

    static let shared = YushangFloatWindow()

    private var yushangWin: UIWindow?
    private var yushangHost: UIHostingController<FloatCanvas>?
    private(set) var visible = false

    /// 卡片内容视图（有渲染内容）。PiP 的 activeVideoCallSourceView 需要非空内容的在屏视图，
    /// 空透明 UIView 会导致 startPictureInPicture 静默失败——App 内浮窗本体就是 source。
    var yushangHostView: UIView? {
        yushangHost?.view
    }

    /// PiP 活动期间压住 App 内浮窗（保留窗口层级不销毁，source 仍有效）
    func yushangSetSuppressed(_ sup: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let win = self.yushangWin else { return }
            self.yushangSuppressed = sup
            win.alpha = sup ? 0 : 1
            win.isUserInteractionEnabled = !sup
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

    private var yushangSuppressed = false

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
            self.yushangHost?.rootView = FloatCanvas(data: data)
        }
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

        let host = UIHostingController(rootView: FloatCanvas(
            data: FloatPiPController.shared.currentData))
        host.view.frame = CGRect(origin: .zero, size: size)
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        win.rootViewController = UIViewController()
        win.rootViewController?.view.backgroundColor = .clear
        win.rootViewController?.view.addSubview(host.view)

        // 整卡拖动：pan 改 window 位置；松手时保存位置
        let pan = UIPanGestureRecognizer(target: self, action: #selector(yushangPan(_:)))
        win.addGestureRecognizer(pan)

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
