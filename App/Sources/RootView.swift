import SwiftUI
import UIKit
import NetworkExtension

// MARK: - 解析结果快照（结果页 / 试炼页）

struct YushangParseResult: Equatable {
    struct GrassLayer: Identifiable, Equatable {
        var id: String { logId }
        var logId: String
        var name: String
        var tier: String
        var total: Int
        var clearedCount: Int
        var chapterNames: [String]
        var milestoneTexts: [String]
    }

    var boxes: [[String: Any]]
    var eggs: [[String: Any]]
    var handbooks: [[String: Any]]
    var grassLayers: [GrassLayer]

    init(boxes: [[String: Any]] = [],
         eggs: [[String: Any]] = [],
         handbooks: [[String: Any]] = [],
         grassTrial: [String: Any]? = nil) {
        self.boxes = boxes
        self.eggs = eggs
        self.handbooks = handbooks
        self.grassLayers = Self.yushangLayers(grassTrial)
    }

    static func == (lhs: YushangParseResult, rhs: YushangParseResult) -> Bool {
        lhs.boxes.map { YushangParseResult.yushangFingerprint($0) } == rhs.boxes.map { YushangParseResult.yushangFingerprint($0) } &&
        lhs.eggs.map { YushangParseResult.yushangFingerprint($0) } == rhs.eggs.map { YushangParseResult.yushangFingerprint($0) } &&
        lhs.handbooks.map { YushangParseResult.yushangFingerprint($0) } == rhs.handbooks.map { YushangParseResult.yushangFingerprint($0) } &&
        lhs.grassLayers == rhs.grassLayers
    }

    private static func yushangLayers(_ trial: [String: Any]?) -> [GrassLayer] {
        guard let trial,
              let layers = trial["layers"] as? [[String: Any]] else { return [] }
        return layers.enumerated().compactMap { index, item in
            let logId = Self.yushangString(item["log_id"] ?? item["id"])
            let chapters = (item["chapters"] as? [[String: Any]]) ?? []
            let milestones = (item["milestones"] as? [[String: Any]]) ?? []
            return GrassLayer(
                logId: logId.isEmpty ? "layer-\(index + 1)" : logId,
                name: Self.yushangString(item["name"]).isEmpty ? "第 \(index + 1) 层" : Self.yushangString(item["name"]),
                tier: Self.yushangString(item["tier"]),
                total: Int(Self.yushangDouble(item["total"])),
                clearedCount: (item["cleared"] as? [Any])?.count ?? Int(Self.yushangDouble(item["cleared_count"])),
                chapterNames: chapters.compactMap { Self.yushangString($0["name"]) }.filter { !$0.isEmpty },
                milestoneTexts: milestones.compactMap { milestone in
                    let state = Self.yushangString(milestone["state"])
                    let reward = Self.yushangString(milestone["reward_item_id"])
                    let unlock = Self.yushangString(milestone["unlock_num"])
                    if !state.isEmpty { return "解锁 \(unlock) · \(state)" }
                    if !reward.isEmpty { return "奖励 \(reward)" }
                    return nil
                }
            )
        }
    }

    static func yushangString(_ value: Any?) -> String {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    static func yushangDouble(_ value: Any?) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) ?? 0 }
        return 0
    }

    /// 精灵 / 蛋 / 色卡图标地址：优先 iconUrl，其次按 base_id 拼；异色走 icon_yise.png
    static func yushangIconURL(_ item: [String: Any]) -> String {
        let direct = yushangString(item["iconUrl"] ?? item["icon_url"])
        if !direct.isEmpty { return direct }
        var value = Int(yushangDouble(item["base_id"] ?? item["base_conf_id"] ?? item["conf_id"]
            ?? item["pet_base_id"] ?? item["petConfId"] ?? item["pet_conf_id"] ?? item["petId"]))
        if value >= 100_000 { value /= 1000 }
        guard value > 0 else { return "" }
        let shiny = (item["shiny"] as? Bool) == true
            || (item["is_shiny"] as? Bool) == true
            || (item["isShiny"] as? Bool) == true
        return "https://game.gtimg.cn/images/rocom/rocodata/jingling/\(value)/\(shiny ? "icon_yise.png" : "icon.png")"
    }

    private static func yushangFingerprint(_ dict: [String: Any]) -> String {
        let keys = dict.keys.sorted()
        return keys.compactMap { key in
            guard let value = dict[key] else { return nil }
            return "\(key)=\(String(describing: value))"
        }.joined(separator: "|")
    }
}

final class YushangParseResultStore: ObservableObject {
    static let shared = YushangParseResultStore()
    @Published var current = YushangParseResult()
}

/// 结果页单行：名称 + 副标题 + 图标地址（精灵头像 / 蛋 / 色卡）
private struct YushangResultRow: Identifiable {
    let id: Int
    let name: String
    let detail: String
    let iconURL: URL?
    let fallbackIcon: String
}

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
    /// 只有采集/附近页需要附近数据；其它页不刷新，避免采集期间每秒重建结果列表
    var yushangFloatNeeded = true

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
                guard let self, self.yushangFloatNeeded else { return }
                self.floatData = FloatPiPController.shared.currentData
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
        case .codex: return "试炼"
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
    /// 只写不读：不用 @StateObject，否则每写一条日志都会让整棵界面重绘一次
    private let diag = YushangDiag.shared
    @StateObject private var theme = YushangTheme.shared
    @StateObject private var parseResult = YushangParseResultStore.shared
    @StateObject private var yushangBackdrop = YushangBackdropStore.shared
    @State private var yushangTab: YushangTab = .collect
    @State private var yushangShowSettings = false
    @State private var yushangShowLog = false
    @State private var yushangBusy = false
    @State private var yushangTaps = 0
    @State private var yushangShowPhotoPicker = false
    @State private var yushangLayerIndex = 0
    @State private var yushangResultFilter = 0
    /// 控制台外环旋转：交给 Core Animation，避免 TimelineView 每帧重算 body
    @State private var yushangSpin = false
    /// 附近雷达扫描：同样交给 Core Animation，替代原先 12fps 的 TimelineView
    @State private var yushangRadarSpin = false
    @Namespace private var yushangDockNamespace

    private var yushangPalette: YushangPalette { theme.yushangPalette }
    private var yushangBgBottom: Color { yushangPalette.yushangBgBottom }
    private var yushangText: Color { yushangPalette.yushangText }
    private var yushangAccent: Color { yushangPalette.yushangAccent }
    private var yushangAccent2: Color { yushangPalette.yushangAccentSoft }

    /// 外观直接绑定全局主题，手动深浅色会同步 preferredColorScheme，系统色一并刷新。
    private var yushangAppearanceBinding: Binding<YushangAppearance> {
        Binding(
            get: { theme.appearance },
            set: { theme.yushangSetAppearance($0) }
        )
    }

    private var yushangPreferredScheme: ColorScheme? {
        switch theme.appearance {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            YushangAuroraBackground()

            // H5 解析器常驻：不显示也要加载，保证采集解析链路不断
            YushangWebViewContainer()
                .frame(width: 1, height: 1)
                .opacity(0.001)
                .allowsHitTesting(false)

            yushangCurrentPage
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            yushangDock
        }
        .tint(yushangAccent)
        .preferredColorScheme(yushangPreferredScheme)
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
        .onChange(of: yushangTab) { tab in
            let yushangNeedsFloat = (tab == .collect || tab == .nearby)
            status.yushangFloatNeeded = yushangNeedsFloat
            if yushangNeedsFloat {
                status.floatData = FloatPiPController.shared.currentData
            }
            switch tab {
            case .result:
                WebShell.shared.yushangRefreshResultNow()
            case .codex:
                WebShell.shared.yushangSetResultVisible(true)
                WebShell.shared.yushangPushParseResultIfNeeded(force: true)
            default:
                WebShell.shared.yushangSetResultVisible(false)
                WebShell.shared.yushangSetLiveMode(false)
            }
        }
        .sheet(isPresented: $yushangShowSettings) {
            YushangFloatSettingsView()
        }
        .sheet(isPresented: $yushangShowLog) {
            YushangDiagnosticLogView()
        }
        .sheet(isPresented: $yushangShowPhotoPicker) {
            YushangPhotoPicker { image in
                yushangBackdrop.yushangSetImage(image)
            }
        }
    }

    // MARK: - 页面路由与底部玻璃坞

    @ViewBuilder
    private var yushangCurrentPage: some View {
        switch yushangTab {
        case .collect: yushangCollectPage
        case .nearby: yushangNearbyPage
        case .codex: yushangCodexPage
        case .result: yushangResultPage
        case .settings: yushangSettingsPage
        }
    }

    private var yushangDock: some View {
        HStack(spacing: 4) {
            ForEach(YushangTab.allCases) { tab in
                let yushangSelected = tab == yushangTab
                Button {
                    guard !yushangSelected else { return }
                    YushangHaptics.yushangTap()
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                        yushangTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.yushangIcon)
                            .font(.system(size: 16, weight: .semibold))
                        if yushangSelected {
                            Text(tab.yushangTitle)
                                .font(.system(size: 13, weight: .semibold))
                                .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        }
                    }
                    .foregroundColor(yushangSelected
                                     ? (theme.yushangIsDark ? Color.black : Color.white)
                                     : yushangPalette.yushangTextSecondary)
                    .padding(.horizontal, yushangSelected ? 15 : 12)
                    .frame(height: 44)
                    .background(
                        ZStack {
                            if yushangSelected {
                                Capsule(style: .continuous)
                                    .fill(LinearGradient(colors: [yushangAccent, yushangAccent2],
                                                         startPoint: .topLeading,
                                                         endPoint: .bottomTrailing))
                                    .shadow(color: yushangAccent.opacity(0.35),
                                            radius: 8, x: 0, y: 4)
                                    .matchedGeometryEffect(id: "yushangDockPill",
                                                           in: yushangDockNamespace)
                            }
                        }
                    )
                }
                .buttonStyle(YushangPressStyle(yushangScale: 0.92))
            }
        }
        .padding(6)
        .background(
            Capsule(style: .continuous)
                // 用静态半透明渐变替代实时模糊：底部栏常驻，ultraThinMaterial 会逐帧重算背后内容，是全局滚动掉帧主因
                .fill(
                    LinearGradient(colors: [yushangPalette.yushangPanel.opacity(theme.yushangIsDark ? 0.94 : 0.96),
                                            yushangPalette.yushangPanelAlt.opacity(theme.yushangIsDark ? 0.90 : 0.93)],
                                   startPoint: .top,
                                   endPoint: .bottom)
                )
                .overlay(Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(theme.yushangIsDark ? 0.26 : 0.55),
                                                yushangPalette.yushangLine.opacity(0.35)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing),
                        lineWidth: 0.9))
                .shadow(color: Color.black.opacity(theme.yushangIsDark ? 0.30 : 0.10),
                        radius: 9, x: 0, y: 5)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    // MARK: 页 1 · 采集（总览）

    private var yushangCollectPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("小野 · LIVE")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.6)
                            .foregroundColor(yushangAccent)
                        YushangShimmerTitle(yushangText: "控制台",
                                            yushangSize: 32,
                                            yushangColor: yushangText,
                                            yushangHighlight: yushangAccent)
                    }
                    Spacer()
                    YushangStatusPill(
                        yushangText: status.vpnStatusText,
                        yushangColor: yushangVPNActive ? yushangPalette.yushangSuccess
                                                       : yushangPalette.yushangTextSecondary,
                        yushangIcon: yushangVPNActive ? "shield.fill" : "shield.slash.fill")
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)

                yushangStatusOrb()
                yushangDeckGrid()

                if let err = status.lastErrorText { yushangErrorBox(err) }

                yushangPrimaryVPNButton()
                yushangSecondaryRow()
            }
            .padding(.bottom, 112)
        }
    }

    // MARK: 控制台组件

    private func yushangStatusOrb() -> some View {
        let active = yushangVPNActive
        let tint = active
            ? yushangPalette.yushangSuccess
            : (status.vpnStatus == .connecting ? yushangAccent
                                               : yushangPalette.yushangTextSecondary)
        let rare = status.floatData.rows.filter { $0.yushangIsRare }.count

        return Button {
            YushangHaptics.yushangSoft()
            if active {
                yushangDisableVPN()
            } else {
                yushangEnableVPN()
            }
        } label: {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [tint.opacity(0.22), Color.clear],
                                         center: .center,
                                         startRadius: 24,
                                         endRadius: 150))
                    .frame(width: 246, height: 246)

                Circle()
                    .strokeBorder(tint.opacity(0.14), lineWidth: 1)
                    .frame(width: 236, height: 236)

                Circle()
                    .strokeBorder(
                        LinearGradient(colors: [tint.opacity(0.60),
                                                yushangPalette.yushangLine.opacity(0.22)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing),
                        lineWidth: 1.3)
                    .frame(width: 196, height: 196)

                if active && !UIAccessibility.isReduceMotionEnabled {
                    Circle()
                        .strokeBorder(tint.opacity(0.55),
                                      style: StrokeStyle(lineWidth: 1, dash: [3, 9]))
                        .frame(width: 214, height: 214)
                        .rotationEffect(.degrees(yushangSpin ? 360 : 0))
                        .animation(.linear(duration: 8).repeatForever(autoreverses: false),
                                   value: yushangSpin)
                        .onAppear { yushangSpin = true }
                        .onDisappear { yushangSpin = false }
                }

                VStack(spacing: 8) {
                    Image(systemName: active ? "shield.fill" : "shield.slash.fill")
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundColor(tint)
                    Text(status.vpnStatusText)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(yushangText)
                    Text(active ? "隧道已建立 · 点击断开" : "点击建立安全隧道")
                        .font(.system(size: 12))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                    HStack(spacing: 8) {
                        yushangOrbChip("场内 \(status.floatData.rows.count)", tint: yushangAccent)
                        yushangOrbChip("稀有 \(rare)", tint: yushangPalette.yushangDanger)
                    }
                    .padding(.top, 2)
                }
            }
        }
        .buttonStyle(YushangPressStyle(yushangScale: 0.97))
        .disabled(yushangBusy)
    }

    private func yushangOrbChip(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(tint.opacity(0.12)))
            .overlay(Capsule(style: .continuous)
                .strokeBorder(tint.opacity(0.30), lineWidth: 0.7))
    }

    private func yushangDeckGrid() -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                yushangDeckTile(icon: "dot.radiowaves.left.and.right",
                                title: "附近条目",
                                value: "\(status.floatData.rows.count)",
                                tint: yushangAccent) {
                    withAnimation { yushangTab = .nearby }
                }
                yushangDeckTile(icon: "sparkles",
                                title: "稀有目标",
                                value: "\(status.floatData.rows.filter { $0.yushangIsRare }.count)",
                                tint: yushangPalette.yushangDanger) {
                    withAnimation { yushangTab = .nearby }
                }
            }
            HStack(spacing: 10) {
                yushangDeckTile(icon: "rectangle.on.rectangle",
                                title: "悬浮窗",
                                value: status.pipActive ? "已开启" : "未开启",
                                tint: yushangPalette.yushangSuccess) {
                    FloatPiPController.shared.toggle()
                }
                yushangDeckTile(icon: "doc.text.magnifyingglass",
                                title: "诊断日志",
                                value: "查看",
                                tint: yushangAccent2) {
                    yushangShowLog = true
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func yushangDeckTile(icon: String,
                                 title: String,
                                 value: String,
                                 tint: Color,
                                 action: @escaping () -> Void) -> some View {
        Button {
            YushangHaptics.yushangTap()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(tint)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(tint.opacity(0.14)))
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(yushangPalette.yushangTextSecondary.opacity(0.6))
                }
                Text(value)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(yushangText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(yushangPalette.yushangTextSecondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .yushangGlassCard(cornerRadius: 18, tint: tint)
        }
        .buttonStyle(YushangPressStyle())
    }

    private func yushangPrimaryVPNButton() -> some View {
        Button {
            YushangHaptics.yushangSoft()
            if yushangVPNActive {
                yushangDisableVPN()
            } else {
                yushangEnableVPN()
            }
        } label: {
            HStack(spacing: 8) {
                if yushangBusy {
                    ProgressView().tint(theme.yushangIsDark ? .black : .white)
                }
                Image(systemName: yushangVPNActive ? "stop.circle.fill" : "bolt.fill")
                Text(yushangVPNActive ? "断开安全隧道" : "开启安全隧道")
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(theme.yushangIsDark ? yushangPalette.yushangBgBottom : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: [yushangAccent, yushangAccent2],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
                    .shadow(color: yushangAccent.opacity(0.38), radius: 16, x: 0, y: 8)
            )
        }
        .buttonStyle(YushangPressStyle())
        .disabled(yushangBusy)
        .padding(.horizontal, 20)
    }

    private func yushangSecondaryRow() -> some View {
        HStack(spacing: 10) {
            Button {
                YushangHaptics.yushangTap()
                yushangShowSettings = true
            } label: {
                Label("悬浮窗设置", systemImage: "gearshape.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(yushangText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .yushangGlassCard(cornerRadius: 16)
            }
            .buttonStyle(YushangPressStyle())

            Button {
                YushangHaptics.yushangTap()
                yushangTaps += 1
                diag.log("触摸自检 \(yushangTaps)")
            } label: {
                Label("自检 \(yushangTaps)", systemImage: "hand.tap.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(yushangPalette.yushangTextSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .yushangGlassCard(cornerRadius: 16)
            }
            .buttonStyle(YushangPressStyle())
        }
        .padding(.horizontal, 20)
    }

            // MARK: 页 2 · 附近

    private var yushangNearbyPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("RADAR · 实时扫描")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.6)
                            .foregroundColor(yushangAccent)
                        YushangShimmerTitle(yushangText: "附近",
                                            yushangSize: 32,
                                            yushangColor: yushangText,
                                            yushangHighlight: yushangAccent)
                    }
                    Spacer()
                    YushangStatusPill(
                        yushangText: status.capturing ? "LIVE" : "待机",
                        yushangColor: status.capturing ? yushangPalette.yushangSuccess
                                                       : yushangPalette.yushangTextSecondary,
                        yushangIcon: status.capturing ? "dot.radiowaves.left.and.right" : "pause.fill")
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)

                yushangRadarHero()

                VStack(spacing: 10) {
                    YushangSectionLabel(yushangText: "附近条目 · \(status.floatData.rows.count)",
                                        yushangPalette: yushangPalette)
                        .padding(.horizontal, 20)

                    let rows = status.floatData.yushangSortedRows
                    if rows.isEmpty {
                        yushangEmptyState("暂无数据，去采集页开启 VPN 并开始获取后自动显示。")
                            .padding(.horizontal, 20)
                    } else {
                        LazyVStack(spacing: 9) {
                            ForEach(rows, id: \.key) { row in
                                yushangNearbyRow(row)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
            }
            .padding(.bottom, 112)
        }
    }

    private func yushangRadarHero() -> some View {
        VStack(spacing: 0) {
            yushangNearbyRadar()
                .padding(.top, 4)
            HStack(spacing: 8) {
                yushangRadarStat("场内", "\(status.floatData.rows.count)")
                yushangRadarStat("稀有", "\(status.floatData.yushangRareCount)")
                yushangRadarStat("坐标", status.floatData.selfWorld == nil ? "近似" : "精准")
            }
            .padding(.top, 12)
        }
        .padding(14)
        .yushangGlassCard(cornerRadius: 26, tint: yushangAccent)
        .padding(.horizontal, 20)
    }

    private func yushangNearbyRadar() -> some View {
        let rows = status.floatData.yushangSortedRows
        // ScrollView 里 GeometryReader 没有固有高度，直接用屏幕宽度算固定尺寸
        let size = min(UIScreen.main.bounds.width - 68, 260)
        return ZStack {
                Circle()
                    .fill(
                        RadialGradient(colors: [yushangAccent.opacity(0.12),
                                                yushangPalette.yushangPanelAlt.opacity(0.72)],
                                       center: .center,
                                       startRadius: 0,
                                       endRadius: size / 2)
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Circle().strokeBorder(
                            LinearGradient(colors: [yushangAccent.opacity(0.55),
                                                    yushangPalette.yushangLine.opacity(0.30)],
                                           startPoint: .topLeading,
                                           endPoint: .bottomTrailing),
                            lineWidth: 1.2)
                    )
                    .shadow(color: yushangAccent.opacity(0.22), radius: 14, x: 0, y: 6)
                ForEach([0.25, 0.5, 0.75], id: \.self) { scale in
                    Circle()
                        .strokeBorder(yushangPalette.yushangLine.opacity(0.65), lineWidth: 0.8)
                        .frame(width: size * scale, height: size * scale)
                }
                Path { path in
                    path.move(to: CGPoint(x: size / 2, y: 8))
                    path.addLine(to: CGPoint(x: size / 2, y: size - 8))
                    path.move(to: CGPoint(x: 8, y: size / 2))
                    path.addLine(to: CGPoint(x: size - 8, y: size / 2))
                }
                .stroke(yushangPalette.yushangLine.opacity(0.55), lineWidth: 0.8)

                // 旋转扫描扇形：采集中才转，减弱动态效果时保持静止。
                // 交给 Core Animation 旋转，替代 TimelineView（后者每帧重算整棵 body）。
                if status.capturing && !UIAccessibility.isReduceMotionEnabled {
                    Circle()
                        .fill(AngularGradient(colors: [yushangAccent.opacity(0),
                                                       yushangAccent.opacity(0.03),
                                                       yushangAccent.opacity(0.26),
                                                       yushangAccent.opacity(0)],
                                              center: .center))
                        .frame(width: size, height: size)
                        .rotationEffect(.degrees(yushangRadarSpin ? 360 : 0))
                        .animation(.linear(duration: 3.6).repeatForever(autoreverses: false),
                                   value: yushangRadarSpin)
                        .onAppear { yushangRadarSpin = true }
                        .onDisappear { yushangRadarSpin = false }
                        .allowsHitTesting(false)
                }
                ForEach(Array(rows.prefix(24).enumerated()), id: \.offset) { _, row in
                    let point = yushangRadarPoint(row, size: size)
                    Circle()
                        .fill(row.yushangIsRare ? yushangPalette.yushangDanger : yushangAccent)
                        .frame(width: row.yushangIsRare ? 10 : 7, height: row.yushangIsRare ? 10 : 7)
                        .position(point)
                        .overlay(
                            Circle()
                                .stroke(yushangPalette.yushangText.opacity(0.5), lineWidth: 1)
                                .frame(width: row.yushangIsRare ? 16 : 11, height: row.yushangIsRare ? 16 : 11)
                                .position(point)
                        )
                }
                Circle()
                    .fill(yushangAccent)
                    .frame(width: 9, height: 9)
                    .position(x: size / 2, y: size / 2)
                if status.capturing {
                    Circle()
                        .stroke(yushangAccent.opacity(0.65), lineWidth: 2)
                        .frame(width: 20, height: 20)
                        .position(x: size / 2, y: size / 2)
                }
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity)
    }

    private func yushangRadarPoint(_ row: FloatData.Row, size: CGFloat) -> CGPoint {
        let center = size / 2
        let radius = max(size / 2 - 16, 10)
        if let world = row.world, let selfWorld = status.floatData.selfWorld,
           let wx = world.x, let wy = world.y, let sx = selfWorld.x, let sy = selfWorld.y {
            let dx = wx - sx
            let dy = wy - sy
            let maxAbs = max(abs(dx), abs(dy), 1)
            return CGPoint(x: center + CGFloat(dx / maxAbs) * radius * 0.82,
                           y: center + CGFloat(dy / maxAbs) * radius * 0.82)
        }
        if let rel = row.rel, let rx = rel.x, let ry = rel.y {
            let maxAbs = max(abs(rx), abs(ry), 1)
            return CGPoint(x: center + CGFloat(rx / maxAbs) * radius * 0.82,
                           y: center + CGFloat(ry / maxAbs) * radius * 0.82)
        }
        let hash = abs(Double(row.key?.hashValue ?? 0))
        let fallbackAngle = hash.truncatingRemainder(dividingBy: 360)
        let angle: Double
        switch row.bearingArrow {
        case "↑": angle = -90
        case "↗": angle = -45
        case "→": angle = 0
        case "↘": angle = 45
        case "↓": angle = 90
        case "↙": angle = 135
        case "←": angle = 180
        case "↖": angle = 225
        default: angle = fallbackAngle
        }
        let distance = row.distanceM ?? 20
        let ratio = min(max(distance / 80, 0.12), 0.85)
        let rad = angle * .pi / 180
        return CGPoint(x: center + cos(rad) * radius * ratio,
                       y: center + sin(rad) * radius * ratio)
    }

    private func yushangRadarStat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(yushangText)
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(yushangPalette.yushangTextSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [yushangPalette.yushangPanel,
                                              yushangPalette.yushangPanelAlt.opacity(0.7)],
                                     startPoint: .topLeading,
                                     endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(yushangPalette.yushangLine.opacity(0.6), lineWidth: 0.7))
        )
    }

    private func yushangNearbyRow(_ row: FloatData.Row) -> some View {
        let tags = row.kindLabels ?? []
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle()
                    .fill(row.yushangIsRare ? yushangPalette.yushangDanger : yushangAccent)
                    .frame(width: 8, height: 8)
                Text(row.name ?? "未知精灵")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(yushangText)
                if row.stale == true {
                    Text("离屏")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(yushangPalette.yushangPanelAlt))
                }
                Spacer()
                Text(row.bearingLabel ?? row.bearingArrow ?? "")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(yushangAccent)
            }
            HStack(spacing: 8) {
                if let level = row.level { yushangInfoChip("Lv.\(level)") }
                if let d = row.distanceM { yushangInfoChip("\(Int(d))m") }
                if let weight = row.weightPct { yushangInfoChip("体重 \(Int(weight))%") }
                if let voice = row.yushangVoiceShort { yushangInfoChip(voice) }
                if let voiceBadge = row.yushangVoiceText { yushangInfoChip(voiceBadge, highlight: true) }
            }
            if !tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(yushangAccent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(yushangAccent.opacity(0.12)))
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [yushangPalette.yushangPanel.opacity(0.95),
                                              yushangPalette.yushangPanelAlt.opacity(0.72)],
                                     startPoint: .topLeading,
                                     endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [row.yushangIsRare
                                            ? yushangPalette.yushangDanger.opacity(0.55)
                                            : Color.white.opacity(0.20),
                                            yushangPalette.yushangLine.opacity(0.45)],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing),
                    lineWidth: 0.8)
        )
    }

    private func yushangInfoChip(_ text: String, highlight: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(highlight ? yushangPalette.yushangDanger : yushangPalette.yushangTextSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(highlight ? yushangPalette.yushangDanger.opacity(0.12) : yushangPalette.yushangPanelAlt))
    }

    private func yushangEmptyState(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundColor(yushangPalette.yushangTextSecondary)
            .frame(maxWidth: .infinity, minHeight: 70)
            .multilineTextAlignment(.center)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(yushangPalette.yushangPanelAlt.opacity(0.62))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(yushangPalette.yushangLine.opacity(0.55), lineWidth: 0.8))
            )
    }

    // MARK: 页 3 · 试炼

    private var yushangCodexPage: some View {
        let layers = parseResult.current.grassLayers
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TRIAL · 草系徽章")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.6)
                            .foregroundColor(yushangAccent)
                        YushangShimmerTitle(yushangText: "试炼",
                                            yushangSize: 32,
                                            yushangColor: yushangText,
                                            yushangHighlight: yushangAccent)
                    }
                    Spacer()
                    YushangStatusPill(
                        yushangText: layers.isEmpty ? "未捕获" : "\(layers.count) 层",
                        yushangColor: layers.isEmpty ? yushangPalette.yushangTextSecondary
                                                     : yushangPalette.yushangSuccess,
                        yushangIcon: "leaf.fill")
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)

                if layers.isEmpty {
                    yushangEmptyState("暂未捕获到草系徽章数据。进入试炼后，服务器下发冒险日志即可在这里查看每层进度。")
                        .padding(.horizontal, 20)
                } else {
                    TabView(selection: $yushangLayerIndex) {
                        ForEach(Array(layers.enumerated()), id: \.offset) { index, layer in
                            yushangLayerCard(layer, index: index, total: layers.count)
                                .padding(.horizontal, 20)
                                .tag(index)
                        }
                    }
                    .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                    .frame(height: 330)

                    HStack(spacing: 6) {
                        ForEach(0..<layers.count, id: \.self) { index in
                            Capsule(style: .continuous)
                                .fill(index == yushangLayerIndex ? yushangAccent
                                                                 : yushangPalette.yushangLine.opacity(0.8))
                                .frame(width: index == yushangLayerIndex ? 20 : 6, height: 6)
                        }
                    }
                    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: yushangLayerIndex)

                    Text("左右滑动切换层级")
                        .font(.system(size: 11))
                        .foregroundColor(yushangPalette.yushangTextSecondary.opacity(0.7))
                }
            }
            .padding(.bottom, 112)
        }
        .onChange(of: layers.count) { _ in
            if yushangLayerIndex >= layers.count { yushangLayerIndex = 0 }
        }
        .onAppear {
            WebShell.shared.yushangPushParseResultIfNeeded(force: true)
        }
    }

    private func yushangLayerCard(_ layer: YushangParseResult.GrassLayer,
                                  index: Int,
                                  total: Int) -> some View {
        let progress = layer.total > 0
            ? min(1, max(0, Double(layer.clearedCount) / Double(layer.total)))
            : 0

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(yushangPalette.yushangLine.opacity(0.45), lineWidth: 8)
                        .frame(width: 78, height: 78)
                    Circle()
                        .trim(from: 0, to: CGFloat(progress))
                        .stroke(LinearGradient(colors: [yushangAccent, yushangPalette.yushangSuccess],
                                               startPoint: .top,
                                               endPoint: .bottom),
                                style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .frame(width: 78, height: 78)
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(Int(progress * 100))%")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(yushangText)
                        Text("\(layer.clearedCount)/\(layer.total)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("第 \(index + 1) 层 · 共 \(total) 层")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.2)
                        .foregroundColor(yushangAccent)
                    Text(layer.name)
                        .font(.system(size: 21, weight: .bold))
                        .foregroundColor(yushangText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if !layer.tier.isEmpty {
                        Text(layer.tier)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(yushangAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(yushangAccent.opacity(0.13)))
                    }
                }
                Spacer(minLength: 0)
            }

            if !layer.chapterNames.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("章节")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                    Text(layer.chapterNames.joined(separator: " · "))
                        .font(.system(size: 12))
                        .foregroundColor(yushangText.opacity(0.82))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !layer.milestoneTexts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(layer.milestoneTexts, id: \.self) { text in
                            yushangInfoChip(text)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .yushangGlassCard(cornerRadius: 24, tint: yushangAccent)
    }

    // MARK: 页 4 · 结果

    private var yushangResultPage: some View {
        let boxes = parseResult.current.boxes
        let eggs = parseResult.current.eggs
        let cards = parseResult.current.handbooks

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("COLLECTION · 已捕获")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.6)
                            .foregroundColor(yushangAccent)
                        YushangShimmerTitle(yushangText: "结果",
                                            yushangSize: 32,
                                            yushangColor: yushangText,
                                            yushangHighlight: yushangAccent)
                    }
                    Spacer()
                    YushangStatusPill(yushangText: "\(boxes.count + eggs.count + cards.count) 项",
                                      yushangColor: yushangAccent,
                                      yushangIcon: "square.grid.2x2.fill")
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)

                HStack(spacing: 10) {
                    yushangResultStatTile("精灵盒子", count: boxes.count,
                                          icon: "shippingbox.fill", tint: yushangAccent)
                    yushangResultStatTile("蛋仓", count: eggs.count,
                                          icon: "seal.fill", tint: yushangPalette.yushangSuccess)
                    yushangResultStatTile("炫彩色卡", count: cards.count,
                                          icon: "square.on.circle", tint: yushangPalette.yushangDanger)
                }
                .padding(.horizontal, 20)

                YushangGlassSegmented(
                    yushangOptions: [(0, "精灵盒子"), (1, "蛋仓"), (2, "色卡")],
                    yushangValue: $yushangResultFilter,
                    yushangPalette: yushangPalette)
                    .padding(.horizontal, 20)

                yushangResultList(boxes: boxes, eggs: eggs, cards: cards)
                    .padding(.horizontal, 20)
            }
            .padding(.bottom, 112)
        }
        .onAppear {
            WebShell.shared.yushangRefreshResultNow()
        }
        .onDisappear {
            WebShell.shared.yushangSetLiveMode(false)
        }
    }

    private func yushangResultStatTile(_ title: String,
                                       count: Int,
                                       icon: String,
                                       tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(tint)
            Text("\(count)")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(yushangText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(yushangPalette.yushangTextSecondary)
                .lineLimit(1)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .yushangGlassCard(cornerRadius: 18, tint: tint)
    }

    @ViewBuilder
    private func yushangResultList(boxes: [[String: Any]],
                                   eggs: [[String: Any]],
                                   cards: [[String: Any]]) -> some View {
        let rows: [YushangResultRow] = {
            let items: [[String: Any]]
            let fallback: String
            switch yushangResultFilter {
            case 0: items = boxes; fallback = "pawprint.fill"
            case 1: items = eggs; fallback = "seal.fill"
            default: items = cards; fallback = "square.on.circle"
            }
            return items.enumerated().map { index, item in
                let name: String
                let detail: String
                switch yushangResultFilter {
                case 0:
                    name = YushangParseResult.yushangString(item["name"])
                    let level = Int(YushangParseResult.yushangDouble(item["level"]))
                    let box = Int(YushangParseResult.yushangDouble(item["boxNumber"]))
                    detail = box > 0 ? "Lv.\(level) · 盒 \(box)" : "Lv.\(level)"
                case 1:
                    let rawName = YushangParseResult.yushangString(item["name"])
                    let eggBase = Int(YushangParseResult.yushangDouble(item["base_id"]))
                    name = rawName.isEmpty ? (eggBase > 0 ? "蛋 · \(eggBase)" : "未命名蛋") : rawName
                    detail = YushangParseResult.yushangString(item["date"])
                default:
                    name = YushangParseResult.yushangString(item["petName"] ?? item["name"])
                    detail = YushangParseResult.yushangString(item["cardName"] ?? item["particleType"])
                }
                let iconText = YushangParseResult.yushangIconURL(item)
                return YushangResultRow(id: index,
                                        name: name,
                                        detail: detail,
                                        iconURL: iconText.isEmpty ? nil : URL(string: iconText),
                                        fallbackIcon: fallback)
            }
        }()

        if rows.isEmpty {
            yushangEmptyState("暂无采集数据，去采集页开启 VPN 后自动解析。")
        } else {
            LazyVStack(spacing: 8) {
                ForEach(rows) { row in
                    HStack(spacing: 11) {
                        YushangRemoteIcon(yushangURL: row.iconURL,
                                          yushangTint: yushangAccent,
                                          yushangFallback: row.fallbackIcon)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.name.isEmpty ? "未命名" : row.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(yushangText)
                                .lineLimit(1)
                            if !row.detail.isEmpty {
                                Text(row.detail)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 6)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(yushangPalette.yushangPanel.opacity(0.82))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(yushangPalette.yushangLine.opacity(0.4), lineWidth: 0.7)
                    )
                }
            }
        }
    }

    // MARK: 页 5 · 设置

    private var yushangSettingsPage: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("SYSTEM · 偏好")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.6)
                        .foregroundColor(yushangAccent)
                    YushangShimmerTitle(yushangText: "设置",
                                        yushangSize: 32,
                                        yushangColor: yushangText,
                                        yushangHighlight: yushangAccent)
                    Text("外观 · 悬浮窗 · 通知 · 调试")
                        .font(.system(size: 13))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 18)

                // 自定义背景：预设渐变 + 相册图
                yushangBackdropCard()

                // 外观切换（跟随系统 / 深色 / 浅色）
                yushangGlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("外观")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(yushangText)
                        YushangGlassSegmented(
                            yushangOptions: YushangAppearance.allCases.map { ($0, $0.yushangTitle) },
                            yushangValue: yushangAppearanceBinding,
                            yushangPalette: yushangPalette)
                            .onChange(of: theme.appearance) { newValue in
                                diag.log("外观切换: \(newValue.yushangTitle)")
                            }
                    }
                }
                .padding(.horizontal, 20)

                yushangGlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "doc.text.magnifyingglass")
                                .foregroundColor(yushangAccent)
                            Text("诊断日志")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(yushangText)
                        }
                        Text("导出为 txt，或在详细日志中查看、复制、清空。")
                            .font(.system(size: 13))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                        HStack(spacing: 10) {
                            Button {
                                YushangHaptics.yushangTap()
                                diag.yushangExportLogFile()
                            } label: {
                                Text("导出日志")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(yushangAccent)
                                    .padding(.horizontal, 14)
                                    .frame(height: 36)
                                    .yushangGlassCard(cornerRadius: 12, tint: yushangAccent)
                            }
                            .buttonStyle(YushangPressStyle())

                            Button {
                                YushangHaptics.yushangTap()
                                yushangShowLog = true
                            } label: {
                                Text("详细日志")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                                    .padding(.horizontal, 14)
                                    .frame(height: 36)
                                    .yushangGlassCard(cornerRadius: 12)
                            }
                            .buttonStyle(YushangPressStyle())
                        }
                    }
                }
                .padding(.horizontal, 20)

                // 语音播报（点击进入分类配置）
                NavigationLink {
                    YushangVoiceSettingsView()
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(LinearGradient(
                                    colors: [yushangAccent.opacity(0.30),
                                             yushangAccent.opacity(0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing))
                                .frame(width: 40, height: 40)
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(yushangAccent.opacity(0.30), lineWidth: 0.8))
                            Image(systemName: "waveform")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(yushangAccent)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("语音播报")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(yushangText)
                            Text("音色 · 词条 · 人格 · 蹲点")
                                .font(.system(size: 12))
                                .foregroundColor(yushangPalette.yushangTextSecondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(yushangPalette.yushangTextSecondary.opacity(0.8))
                            .padding(7)
                            .background(Circle().fill(yushangPalette.yushangPanel.opacity(0.7)))
                    }
                    .padding(14)
                    .yushangGlassCard(cornerRadius: 18, tint: yushangAccent)
                }
                .buttonStyle(YushangPressStyle())
                .padding(.horizontal, 20)

                yushangTapRow()
            }
            .padding(.bottom, 112)
            }
            .background(YushangAuroraBackground())
            .navigationBarHidden(true)
        }
        .navigationViewStyle(.stack)
    }

    // MARK: 自定义背景卡

    @ViewBuilder
    private func yushangBackdropCard() -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 8) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(yushangAccent)
                Text("自定义背景")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(yushangText)
                Spacer()
                Text(yushangBackdrop.image == nil ? yushangBackdrop.preset.yushangTitle : "相册图")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(yushangPalette.yushangTextSecondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(YushangBackdropPreset.allCases) { preset in
                        yushangBackdropSwatch(preset)
                    }
                }
                .padding(.vertical, 2)
                .padding(.horizontal, 1)
            }

            HStack(spacing: 10) {
                Button {
                    YushangHaptics.yushangTap()
                    yushangShowPhotoPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle")
                        Text("从相册选择")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(yushangAccent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .yushangGlassCard(cornerRadius: 12, tint: yushangAccent)
                }
                .buttonStyle(YushangPressStyle())

                Button {
                    YushangHaptics.yushangSoft()
                    withAnimation(.easeInOut(duration: 0.3)) {
                        yushangBackdrop.yushangReset()
                    }
                } label: {
                    Text("恢复默认")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .yushangGlassCard(cornerRadius: 12)
                }
                .buttonStyle(YushangPressStyle())
            }
        }
        .padding(16)
        .yushangGlassCard(cornerRadius: 20)
        .padding(.horizontal, 20)
    }

    private func yushangBackdropSwatch(_ preset: YushangBackdropPreset) -> some View {
        let yushangSelected = yushangBackdrop.image == nil && yushangBackdrop.preset == preset
        return Button {
            YushangHaptics.yushangTap()
            withAnimation(.easeInOut(duration: 0.3)) {
                yushangBackdrop.yushangSetPreset(preset)
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: preset.yushangColors(dark: theme.yushangIsDark),
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                        .frame(width: 46, height: 46)
                    Circle()
                        .strokeBorder(yushangSelected ? yushangAccent : Color.white.opacity(0.22),
                                      lineWidth: yushangSelected ? 2 : 0.8)
                        .frame(width: 46, height: 46)
                    if yushangSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 1)
                    }
                }
                Text(preset.yushangTitle)
                    .font(.system(size: 11, weight: yushangSelected ? .semibold : .regular))
                    .foregroundColor(yushangSelected ? yushangText : yushangPalette.yushangTextSecondary)
            }
            .frame(width: 54)
        }
        .buttonStyle(YushangPressStyle(yushangScale: 0.94))
    }

    // MARK: 通用玻璃卡 / 控制台按钮

    @ViewBuilder
    private func yushangGlassCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .yushangGlassCard(cornerRadius: 20)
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
        .yushangGlassCard(cornerRadius: 20)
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
                YushangHaptics.yushangSoft()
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
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [yushangAccent, yushangAccent2],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
                        .shadow(color: yushangAccent.opacity(0.38), radius: 14, x: 0, y: 7)
                )
            }
            .buttonStyle(YushangPressStyle())
            .disabled(yushangBusy)

            Button {
                YushangHaptics.yushangTap()
                diag.log("点击: 悬浮窗 toggle（当前 isActive=\(FloatPiPController.shared.isActive)）")
                FloatPiPController.shared.toggle()
            } label: {
                Text(status.pipActive ? "关悬浮窗" : "开悬浮窗")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(yushangText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .yushangGlassCard(cornerRadius: 16,
                                      tint: status.pipActive ? yushangAccent : nil)
            }
            .buttonStyle(YushangPressStyle())

            Button {
                YushangHaptics.yushangTap()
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
                .yushangGlassCard(cornerRadius: 16)
            }
            .buttonStyle(YushangPressStyle())
        }
        .padding(.horizontal, 20)
    }

    /// 触摸自检：数字变化说明 UI 线程与触摸链路正常
    @ViewBuilder
    private func yushangTapRow() -> some View {
        Button {
            YushangHaptics.yushangTap()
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
            .yushangGlassCard(cornerRadius: 14)
        }
        .buttonStyle(YushangPressStyle())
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
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(yushangPalette.yushangDanger.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [yushangPalette.yushangDanger.opacity(0.55),
                                                yushangPalette.yushangDanger.opacity(0.18)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing),
                        lineWidth: 0.9))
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
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(yushangPalette.yushangLogBackground.opacity(0.9))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(yushangPalette.yushangLine.opacity(0.7), lineWidth: 0.8))
            )
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func yushangLogEntry() -> some View {
        HStack(spacing: 10) {
            Button {
                YushangHaptics.yushangTap()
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
                .yushangGlassCard(cornerRadius: 14)
            }
            .buttonStyle(YushangPressStyle())
            Button {
                YushangHaptics.yushangTap()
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
                .yushangGlassCard(cornerRadius: 14)
            }
            .buttonStyle(YushangPressStyle())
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

            // 顶部压暗渐变：网页内容千差万别，保证标题栏始终可读
            LinearGradient(colors: [Color.black.opacity(0.45), Color.black.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 140)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)

            HStack(spacing: 10) {
                Text("控制台")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button {
                    YushangHaptics.yushangTap()
                    YushangDiag.shared.log("关闭控制台")
                    yushangDismiss()
                } label: {
                    Text("关闭")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.16)))
                        .overlay(Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
                }
                .buttonStyle(YushangPressStyle(yushangScale: 0.9))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8))
            )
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
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.red.opacity(0.62))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                        )
                        .padding(.horizontal, 16)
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
