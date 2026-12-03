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

// MARK: - 五页签

enum YushangTab: String, CaseIterable, Identifiable {
    case collect, nearby, codex, result, settings
    var id: String { rawValue }
    var yushangTitle: String {
        switch self {
        case .collect: return "采集"
        case .nearby: return "附近"
        case .codex: return "图鉴"
        case .result: return "结果"
        case .settings: return "设置"
        }
    }
    var yushangIcon: String {
        switch self {
        case .collect: return "bolt.fill"
        case .nearby: return "location.viewfinder"
        case .codex: return "leaf.fill"
        case .result: return "square.grid.2x2.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

// MARK: - 主界面

struct RootView: View {

    @StateObject private var status = YushangStatusModel()
    @StateObject private var diag = YushangDiag.shared
    @StateObject private var theme = YushangTheme.shared
    @State private var yushangTab: YushangTab = .collect
    @State private var yushangShowConsole = false
    @State private var yushangShowSettings = false
    @State private var yushangShowLog = false
    @State private var yushangBusy = false
    @State private var yushangTaps = 0

    private var yushangPalette: YushangPalette { theme.yushangPalette }
    private var yushangBgTop: Color { yushangPalette.yushangBgTop }
    private var yushangBgBottom: Color { yushangPalette.yushangBgBottom }
    private var yushangText: Color { yushangPalette.yushangText }
    private var yushangAccent: Color { yushangPalette.yushangAccent }
    private var yushangAccent2: Color { yushangPalette.yushangAccentSoft }

    var body: some View {
        ZStack {
            LinearGradient(colors: [yushangBgTop, yushangBgBottom],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            // H5 解析器常驻：不显示也要加载，保证采集解析链路不断
            YushangWebViewContainer()
                .frame(width: 1, height: 1)
                .opacity(0.001)
                .allowsHitTesting(false)

            TabView(selection: $yushangTab) {
                yushangCollectPage
                    .tabItem { Label("采集", systemImage: "bolt.fill") }
                    .tag(YushangTab.collect)
                yushangNearbyPage
                    .tabItem { Label("附近", systemImage: "location.viewfinder") }
                    .tag(YushangTab.nearby)
                yushangCodexPage
                    .tabItem { Label("图鉴", systemImage: "leaf.fill") }
                    .tag(YushangTab.codex)
                yushangResultPage
                    .tabItem { Label("结果", systemImage: "square.grid.2x2.fill") }
                    .tag(YushangTab.result)
                yushangSettingsPage
                    .tabItem { Label("设置", systemImage: "gearshape.fill") }
                    .tag(YushangTab.settings)
            }
            .tint(yushangAccent)
        }
        .tint(yushangAccent)
        .onAppear {
            diag.log("RootView 出现")
            TunnelBridge.shared.start()
            // H5 解析器必须常驻：不打开控制台也要加载，否则永远解析不到数据
            WebShell.shared.loadHome()
            NotifyCenter.shared.requestAuthorization()
            // 读已有配置（含上次安装残留），顺便拿到真实状态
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
        .sheet(isPresented: $yushangShowLog) {
            YushangDiagnosticLogView()
        }
    }

    // MARK: 页 1 · 采集（总览）

    private var yushangCollectPage: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("小野")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(yushangText)
                    Text("状态总览")
                        .font(.system(size: 13))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 16)

                yushangStatusCard()
                yushangActions()
                yushangTapRow()
                if let err = status.lastErrorText { yushangErrorBox(err) }
                yushangLogEntry()
            }
            .padding(.bottom, 30)
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: 页 2 · 附近

    private var yushangNearbyPage: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("附近精灵")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(yushangText)
                    Text(status.capturing ? "采集中 · 实时刷新" : "未开始采集")
                        .font(.system(size: 13))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 16)

                yushangGlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "location.viewfinder")
                                .foregroundColor(yushangAccent)
                            Text("附近雷达 / 世界地图")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(yushangText)
                        }
                        Text("开始采集后显示附近精灵雷达、世界坐标分布与精灵图标；PiP 小窗同步紧凑显示。")
                            .font(.system(size: 13))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                        yushangOpenConsoleButton("进入附近控制台")
                    }
                }
                .padding(.horizontal, 20)

                yushangGlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("附近条目（PiP 同步）")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(yushangText)
                        let rows = Array(status.floatData.yushangSortedRows.prefix(6))
                        if rows.isEmpty {
                            Text("暂无数据，去采集页开启 VPN 并开始获取后自动显示。")
                                .font(.system(size: 13))
                                .foregroundColor(yushangPalette.yushangTextSecondary)
                        } else {
                            ForEach(rows, id: \.key) { row in
                                HStack {
                                    Circle()
                                        .fill(row.yushangIsRare ? yushangPalette.yushangDanger : yushangAccent)
                                        .frame(width: 8, height: 8)
                                    Text(row.name ?? "未知精灵")
                                        .font(.system(size: 14))
                                        .foregroundColor(yushangText)
                                    Spacer()
                                    if let d = row.distanceM {
                                        Text("\(Int(d))m")
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundColor(yushangPalette.yushangTextSecondary)
                                    }
                                }
                                .padding(.vertical, 3)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 30)
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: 页 3 · 图鉴

    private var yushangCodexPage: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("图鉴")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(yushangText)
                    Text("草系徽章 / 试炼进度")
                        .font(.system(size: 13))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 16)

                yushangGlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "leaf.fill").foregroundColor(yushangAccent)
                            Text("草系徽章")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(yushangText)
                        }
                        Text("进入 H5 图鉴页查看本次刷新、三选一候选、三层进度与当前信息。")
                            .font(.system(size: 13))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                        yushangOpenConsoleButton("打开图鉴解析页")
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 30)
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: 页 4 · 结果

    private var yushangResultPage: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("结果")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(yushangText)
                    Text("精灵盒子 / 蛋仓 / 炫彩色卡")
                        .font(.system(size: 13))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 16)

                yushangGlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.grid.2x2.fill").foregroundColor(yushangAccent)
                            Text("解析结果")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(yushangText)
                        }
                        Text("采集数据经 H5 解析后填入结果页；未捕获时显示返回重新获取入口。")
                            .font(.system(size: 13))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                        yushangOpenConsoleButton("打开结果控制台")
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 30)
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: 页 5 · 设置

    private var yushangSettingsPage: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("设置")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(yushangText)
                    Text("外观 · 悬浮窗 · 通知 · 调试")
                        .font(.system(size: 13))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 16)

                yushangStatusCard()

                VStack(spacing: 10) {
                    Button {
                        diag.log("点击: 悬浮窗设置")
                        yushangShowSettings = true
                    } label: {
                        HStack {
                            Image(systemName: "gearshape.fill")
                            Text("悬浮窗设置（外观 / 悬浮窗 / 通知）")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundColor(yushangText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 14).fill(yushangPalette.yushangGlass))
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                    }

                    yushangOpenConsoleButton("打开控制台（H5 解析界面）")

                    yushangGlassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("诊断日志")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(yushangText)
                                Spacer()
                                Button("导出") { diag.yushangExportLogFile() }
                                    .foregroundColor(yushangAccent)
                                Button("详细") { yushangShowLog = true }
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                            }
                            Text("完整日志请在详细日志中查看或复制；导出为 txt 文件发送。")
                                .font(.system(size: 12))
                                .foregroundColor(yushangPalette.yushangTextSecondary)
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 30)
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: 通用玻璃卡 / 控制台按钮

    @ViewBuilder
    private func yushangGlassCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18).fill(yushangPalette.yushangGlass))
            .overlay(RoundedRectangle(cornerRadius: 18)
                .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
    }

    @ViewBuilder
    private func yushangOpenConsoleButton(_ title: String) -> some View {
        Button {
            diag.log("点击: \(title)")
            yushangShowConsole = true
        } label: {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(theme.yushangIsDark ? yushangPalette.yushangBgBottom : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12).fill(yushangAccent))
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
                .fill(yushangPalette.yushangGlass)
                .overlay(RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
        )
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func yushangStatusRow(title: String, value: String, ok: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(yushangPalette.yushangTextSecondary)
            Spacer()
            Circle()
                .fill(ok ? yushangPalette.yushangSuccess : yushangPalette.yushangLine)
                .frame(width: 8, height: 8)
            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(ok ? yushangText : yushangPalette.yushangTextSecondary)
        }
    }

    // MARK: 操作区

    @ViewBuilder
    private func yushangActions() -> some View {
        VStack(spacing: 10) {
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
                        ProgressView().tint(theme.yushangIsDark ? .black : .white)
                    }
                    Text(yushangVPNActive ? "关闭 VPN" : "开启 VPN")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(theme.yushangIsDark ? yushangPalette.yushangBgBottom : .white)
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
                diag.log("点击: 打开控制台")
                yushangShowConsole = true
            } label: {
                Text("打开控制台")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(yushangText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(yushangPalette.yushangGlass)
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                    )
            }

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
                            .fill(yushangPalette.yushangGlass)
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                    )
            }

            Button {
                diag.log("点击: 悬浮窗设置")
                yushangShowSettings = true
            } label: {
                HStack {
                    Image(systemName: "gearshape.fill")
                    Text("悬浮窗设置")
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(yushangText)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(yushangPalette.yushangGlass)
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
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
                    .fill(yushangPalette.yushangGlass)
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
            )
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func yushangErrorBox(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("错误")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(yushangPalette.yushangDanger)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(yushangPalette.yushangDanger.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(yushangPalette.yushangDanger.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(yushangPalette.yushangDanger.opacity(0.4), lineWidth: 1))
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

    @ViewBuilder
    private func yushangLogEntry() -> some View {
        HStack(spacing: 10) {
            Button {
                diag.yushangExportLogFile()
            } label: {
                HStack {
                    Image(systemName: "square.and.arrow.up")
                    Text("导出日志")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(yushangText)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 12).fill(yushangPalette.yushangGlass))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
            }
            Button {
                yushangShowLog = true
            } label: {
                HStack {
                    Image(systemName: "doc.text.magnifyingglass")
                    Text("详细日志")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(yushangText)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 12).fill(yushangPalette.yushangGlass))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
            }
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
