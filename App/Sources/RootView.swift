import SwiftUI
import UIKit
import NetworkExtension

// MARK: - 状态模型

/// NETunnelProviderManager 必须持有引用：状态通知里要读它的 connection
enum YushangVPN {
    static var yushangManager: NETunnelProviderManager?
}

final class YushangStatusModel: ObservableObject {

    @Published var vpnStatus: NEVPNStatus = .disconnected
    @Published var tunnelConnected = false
    @Published var capturing = false
    @Published var pipActive = false
    @Published var pipFallback = false
    @Published var floatData = FloatData()
    @Published var lastErrorText: String?

    private var yushangObservers: [NSObjectProtocol] = []

    init() {
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main) { [weak self] _ in
                let s = YushangVPN.yushangManager?.connection.status ?? .invalid
                self?.vpnStatus = s
                YushangDiag.shared.log("VPN 状态变化: \(s.rawValue) " + YushangStatusModel.yushangName(s))
            })
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .yushangTunnelChanged, object: nil, queue: .main) { [weak self] _ in
                self?.tunnelConnected = TunnelBridge.shared.tunnelConnected
            })
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .yushangCaptureChanged, object: nil, queue: .main) { [weak self] _ in
                self?.capturing = TunnelBridge.shared.capturing
            })
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .yushangPipChanged, object: nil, queue: .main) { [weak self] _ in
                self?.pipActive = FloatPiPController.shared.isActive
                self?.pipFallback = FloatPiPController.shared.fallbackActive
            })
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .yushangFloatUpdate, object: nil, queue: .main) { [weak self] _ in
                self?.floatData = FloatPiPController.shared.currentData
            })
    }

    static func yushangName(_ s: NEVPNStatus) -> String {
        switch s {
        case .connected: return "已连接"
        case .connecting: return "连接中"
        case .disconnecting: return "断开中"
        case .reasserting: return "重新协商"
        case .invalid: return "无效"
        default: return "未启用"
        }
    }

    var vpnStatusText: String { YushangStatusModel.yushangName(vpnStatus) }

    var vpnConnected: Bool { vpnStatus == .connected }

    func yushangSetError(_ text: String?) {
        lastErrorText = text
        if let text { YushangDiag.shared.log("错误: " + text) }
    }

    func yushangSetError(_ error: Error, prefix: String) {
        let ns = error as NSError
        yushangSetError("\(prefix): \(ns.domain) #\(ns.code) \(ns.localizedDescription)")
    }
}

// MARK: - 主界面

struct RootView: View {

    @StateObject private var status = YushangStatusModel()
    @StateObject private var diag = YushangDiag.shared
    @State private var yushangShowConsole = false
    @State private var yushangShowSettings = false
    @State private var yushangBusy = false
    @State private var yushangTaps = 0

    // 深蓝紫玻璃风
    private let yushangBgTop = Color(red: 0.05, green: 0.06, blue: 0.13)
    private let yushangBgBottom = Color(red: 0.09, green: 0.07, blue: 0.19)
    private let yushangText = Color(red: 0.9, green: 0.93, blue: 1.0)
    private let yushangAccent = Color(red: 0.45, green: 0.5, blue: 1.0)
    private let yushangAccent2 = Color(red: 0.6, green: 0.4, blue: 0.95)

    var body: some View {
        ZStack {
            LinearGradient(colors: [yushangBgTop, yushangBgBottom],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 12) {
                    Text("小野")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(yushangText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)

                    yushangStatusCard()
                    yushangActions()
                    yushangTapRow()
                    if let err = status.lastErrorText {
                        yushangErrorBox(err)
                    }
                    yushangLogPanel()
                }
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            diag.log("RootView 出现")
            TunnelBridge.shared.start()
            // H5 解析器必须常驻：不打开控制台也要加载，否则永远解析不到数据
            WebShell.shared.loadHome()
            NotifyCenter.shared.requestAuthorization()            // 读已有配置（含上次安装残留），顺便拿到真实状态
            NETunnelProviderManager.loadAllFromPreferences { managers, error in
                DispatchQueue.main.async {
                    if let error {
                        diag.log("loadAllFromPreferences 失败: " + error.localizedDescription)
                    }
                    if let m = managers?.first {
                        YushangVPN.yushangManager = m
                        status.vpnStatus = m.connection.status
                        diag.log("已有配置 isEnabled=\(m.isEnabled) status=\(status.vpnStatusText)")
                    } else {
                        diag.log("初始 VPN 状态=" + status.vpnStatusText + "（无既有配置）")
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $yushangShowConsole) {
            YushangConsoleView()
        }
        .sheet(isPresented: $yushangShowSettings) {
            YushangFloatSettingsView()
        }
    }

    // MARK: 状态卡

    @ViewBuilder
    private func yushangStatusCard() -> some View {
        VStack(spacing: 10) {
            yushangStatusRow(title: "VPN 状态",
                             value: status.vpnStatusText,
                             ok: status.vpnConnected)
            yushangStatusRow(title: "隧道连接",
                             value: status.tunnelConnected ? "已连接" : "未连接",
                             ok: status.tunnelConnected)
            yushangStatusRow(title: "抓包中",
                             value: status.capturing ? "进行中" : "停止",
                             ok: status.capturing)
            yushangStatusRow(title: "PiP 开",
                             value: status.pipActive ? "开启" : "关闭",
                             ok: status.pipActive)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        )
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func yushangStatusRow(title: String, value: String, ok: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(yushangText.opacity(0.75))
            Spacer()
            Circle()
                .fill(ok ? Color.green : Color.white.opacity(0.3))
                .frame(width: 8, height: 8)
            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(ok ? yushangText : yushangText.opacity(0.55))
        }
    }

    // MARK: 操作区（开关 / 设置 / 调试 三组）

    @ViewBuilder
    private func yushangSectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(yushangText.opacity(0.45))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.top, 2)
    }

    @ViewBuilder
    private func yushangActions() -> some View {
        VStack(spacing: 10) {
            // ── 开关 ──
            yushangSectionTitle("开关")
            Button {
                if yushangVPNActive {
                    diag.log("点击: 关闭 VPN")
                    yushangDisableVPN()
                } else {
                    diag.log("点击: 开启 VPN")
                    yushangEnableVPN()
                }
            } label: {
                HStack {
                    if yushangBusy {
                        ProgressView().tint(.white)
                    }
                    Text(yushangVPNActive ? "关闭 VPN" : "开启 VPN")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(LinearGradient(colors: [yushangAccent, yushangAccent2],
                                             startPoint: .leading, endPoint: .trailing))
                )
            }
            .disabled(yushangBusy)

            Button {
                diag.log("点击: 悬浮窗 toggle（当前 isActive=\(FloatPiPController.shared.isActive)）")
                FloatPiPController.shared.toggle()
            } label: {
                Text(status.pipActive ? "关悬浮窗" : "开悬浮窗")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(yushangText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color.white.opacity(0.08))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    )
            }

            // ── 设置 ──
            yushangSectionTitle("设置")
            Button {
                diag.log("点击: 悬浮窗设置")
                yushangShowSettings = true
            } label: {
                HStack {
                    Image(systemName: "gearshape.fill")
                    Text("悬浮窗设置（高度 / 条目 / 徽标）")
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(yushangText)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.white.opacity(0.05))
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                )
            }

            // ── 调试 ──
            yushangSectionTitle("调试")
            Button {
                diag.log("点击: 打开控制台")
                yushangShowConsole = true
            } label: {
                Text("打开控制台（H5 解析界面）")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(yushangText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color.white.opacity(0.05))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    )
            }
        }
        .padding(.horizontal, 20)
    }

    /// 触摸自检：数字变化说明 UI 线程与触摸链路正常
    @ViewBuilder
    private func yushangTapRow() -> some View {
        Button {
            yushangTaps += 1
            diag.log("触摸自检 \(yushangTaps)")
        } label: {
            HStack {
                Text("触摸自检")
                    .font(.system(size: 14))
                    .foregroundColor(yushangText.opacity(0.7))
                Spacer()
                Text("\(yushangTaps) 次")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(yushangAccent)
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(0.05))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            )
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func yushangErrorBox(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("错误")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Color(red: 1, green: 0.45, blue: 0.45))
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(Color(red: 1, green: 0.75, blue: 0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 0.4, green: 0.1, blue: 0.12).opacity(0.5))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color(red: 1, green: 0.4, blue: 0.4).opacity(0.4), lineWidth: 1))
        )
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func yushangLogPanel() -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("诊断日志")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(yushangText.opacity(0.6))
                Spacer()
                Button {
                    UIPasteboard.general.string = diag.allText
                    diag.log("日志已复制到剪贴板")
                } label: {
                    Text("复制")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(yushangAccent)
                }
                Button {
                    diag.clear()
                } label: {
                    Text("清空")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(yushangText.opacity(0.5))
                        .padding(.leading, 10)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(diag.lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(yushangText.opacity(0.72))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(8)
            }
            .frame(height: 150)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.35))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
            )
        }
        .padding(.horizontal, 20)
    }

    private var yushangVPNActive: Bool {
        switch status.vpnStatus {
        case .connected, .connecting, .reasserting, .disconnecting: return true
        default: return false
        }
    }

    // MARK: VPN 启用

    private func yushangEnableVPN() {
        yushangBusy = true
        status.yushangSetError(nil)
        // ⚠️ NETunnelProviderProtocol 只能挂在 NETunnelProviderManager 上；
        //    用 NEVPNManager.shared() 会报 #1 Missing protocol or protocol has invalid type
        yushangLogAppexProbe()
        YushangDiag.shared.log("loadAllFromPreferences…")
        NETunnelProviderManager.loadAllFromPreferences { managers, error in
            DispatchQueue.main.async {
                if let error {
                    status.yushangSetError(error, prefix: "loadAllFromPreferences 失败")
                    yushangBusy = false
                    return
                }
                let existing = managers ?? []
                // 复用同 bundle id 的既有配置：不再每次删除重建，避免每次点开启都弹「添加 VPN 配置」
                if let reusable = existing.first(where: { m in
                    (m.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == "com.yushang.xiaoye.tunnel"
                }) {
                    YushangDiag.shared.log("复用既有配置（已有=" + String(existing.count) + "），直接启动")
                    YushangVPN.yushangManager = reusable
                    reusable.isEnabled = true
                    reusable.saveToPreferences { saveError in
                        DispatchQueue.main.async {
                            if let saveError {
                                status.yushangSetError(saveError, prefix: "保存配置失败")
                                yushangBusy = false
                                return
                            }
                            yushangStartTunnel(reusable)
                        }
                    }
                    return
                }
                YushangDiag.shared.log("无可用配置（已有=" + String(existing.count) + "），清理后新建")
                // 上一次失败可能留下半残配置，复用它会持续 #1，先全部移除
                yushangRemoveAll(existing, index: 0) {
                    yushangCreateFresh()
                }
            }
        }
    }

    /// 诊断：扩展 appex 是否真的在包内、CFBundleIdentifier 能否读到
    private func yushangLogAppexProbe() {
        guard let plugins = Bundle.main.builtInPlugInsPath else {
            YushangDiag.shared.log("appex 探测: builtInPlugInsPath=nil")
            return
        }
        let path = plugins + "/XiaoyeTunnel.appex"
        let exists = FileManager.default.fileExists(atPath: path)
        let bid = Bundle(path: path)?.bundleIdentifier ?? "nil"
        YushangDiag.shared.log("appex 存在=" + String(exists) + " bid=" + bid)
    }

    private func yushangRemoveAll(_ list: [NETunnelProviderManager],
                                  index: Int,
                                  done: @escaping () -> Void) {
        guard index < list.count else { done(); return }
        list[index].removeFromPreferences { error in
            DispatchQueue.main.async {
                if let error {
                    YushangDiag.shared.log("移除旧配置#" + String(index) + " 失败: " + error.localizedDescription)
                }
                yushangRemoveAll(list, index: index + 1, done: done)
            }
        }
    }

    private func yushangCreateFresh() {
        let manager = NETunnelProviderManager()
        YushangVPN.yushangManager = manager

        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = "com.yushang.xiaoye.tunnel"
        proto.serverAddress = "Xiaoye"
        proto.providerConfiguration = ["port": 8195]
        manager.protocolConfiguration = proto
        manager.isEnabled = true
        manager.localizedDescription = "小野"

        YushangDiag.shared.log("协议=" + String(describing: type(of: proto))
                               + " bid=" + (proto.providerBundleIdentifier ?? "nil"))

        manager.saveToPreferences { saveError in
            DispatchQueue.main.async {
                if let saveError {
                    status.yushangSetError(saveError, prefix: "saveToPreferences 失败")
                    yushangBusy = false
                    return
                }
                YushangDiag.shared.log("saveToPreferences OK，重载并启动")
                yushangStartTunnel(manager)
            }
        }
    }

    private func yushangStartTunnel(_ manager: NETunnelProviderManager) {
        manager.loadFromPreferences { reloadError in
            DispatchQueue.main.async {
                if let reloadError {
                    status.yushangSetError(reloadError, prefix: "重载配置失败")
                    yushangBusy = false
                    return
                }
                YushangDiag.shared.log("isEnabled=\(manager.isEnabled) status=\(manager.connection.status.rawValue)")
                do {
                    try manager.connection.startVPNTunnel()
                    YushangDiag.shared.log("startVPNTunnel 已调用")
                } catch {
                    status.yushangSetError(error, prefix: "startVPNTunnel 抛出")
                }
                yushangBusy = false
            }
        }
    }

    private func yushangDisableVPN() {
        yushangBusy = true
        let stop = {
            YushangVPN.yushangManager?.connection.stopVPNTunnel()
            YushangDiag.shared.log("stopVPNTunnel 已调用")
            yushangBusy = false
        }
        if YushangVPN.yushangManager != nil { stop(); return }
        NETunnelProviderManager.loadAllFromPreferences { managers, _ in
            DispatchQueue.main.async {
                if let m = managers?.first { YushangVPN.yushangManager = m }
                stop()
            }
        }
    }
}

// MARK: - 控制台全屏页

struct YushangConsoleView: View {
    @Environment(\.dismiss) private var yushangDismiss
    @StateObject private var shell = WebShell.shared

    var body: some View {
        ZStack(alignment: .top) {
            YushangWebViewContainer()
                .ignoresSafeArea()

            HStack {
                Text("控制台")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button {
                    YushangDiag.shared.log("关闭控制台")
                    yushangDismiss()
                } label: {
                    Text("关闭")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if let err = shell.lastError {
                VStack {
                    Spacer()
                    Text(err)
                        .font(.system(size: 12))
                        .foregroundColor(.white)
                        .padding(10)
                        .frame(maxWidth: .infinity)
                        .background(Color.red.opacity(0.65))
                        .padding(.bottom, 40)
                }
            }
        }
        .onAppear {
            YushangDiag.shared.log("控制台出现，开始加载 h5")
            WebShell.shared.loadHome()
        }
    }
}
