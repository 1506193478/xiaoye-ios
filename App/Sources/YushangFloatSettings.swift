import Foundation
import SwiftUI
import UIKit

/// 悬浮窗卡片显示设置（存 UserDefaults，渲染前对数据做变换）。
/// 画中画窗口没有交互能力，设置入口在 App 主界面的「悬浮窗设置」。
enum YushangFloatSettings {

    static var yushangShowWeight: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_float_weight") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_weight") }
    }

    static var yushangShowVoice: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_float_voice") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_voice") }
    }

    static var yushangShowRareBadge: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_float_rare") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_rare") }
    }

    /// 只显示稀有精灵：开启后悬浮窗列表与雷达仅保留稀有行
    static var yushangOnlyRare: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_float_only_rare") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_only_rare") }
    }

    /// 最多显示条目数
    static var yushangMaxRows: Int {
        get { UserDefaults.standard.object(forKey: "yushang_float_maxrows") as? Int ?? 6 }
        set { UserDefaults.standard.set(max(1, min(9, newValue)), forKey: "yushang_float_maxrows") }
    }

    /// 悬浮窗高度（PiP 与 App 内浮窗共用）
    static var yushangPipHeight: Int {
        get { UserDefaults.standard.object(forKey: "yushang_pip_height") as? Int ?? 180 }
        set { UserDefaults.standard.set(max(90, min(400, newValue)), forKey: "yushang_pip_height") }
    }

    /// 悬浮窗宽度（v7.0.0 起宽高独立可调，任意比例）
    static var yushangPipWidth: Int {
        get { UserDefaults.standard.object(forKey: "yushang_pip_width") as? Int ?? 320 }
        set { UserDefaults.standard.set(max(100, min(500, newValue)), forKey: "yushang_pip_width") }
    }

    /// 浮窗内容尺寸（宽高独立）
    static var yushangCardSize: CGSize {
        CGSize(width: CGFloat(yushangPipWidth), height: CGFloat(yushangPipHeight))
    }

    /// 雷达图开关（悬浮窗右侧小雷达；世界地图开启时地图优先，无世界坐标时自动不显示）
    static var yushangShowRadar: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_float_radar") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_radar") }
    }

    /// PiP 小窗世界地图开关：开启后右侧/放大模式显示紧凑世界地图，关闭回退圆形雷达。
    static var yushangShowWorldMap: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_float_world_map") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_world_map") }
    }


    /// 稀有离场通知开关（嫌频繁可关）
    static var yushangNotifyRareGone: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_notify_rare_gone") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_notify_rare_gone") }
    }

    /// 仅双标签通知：开启后普通稀有出没通知被过滤，只有双标签组合才弹
    static var yushangNotifyDoubleOnly: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_notify_double_only") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_notify_double_only") }
    }

    /// 按设置变换数据（渲染前调用）。
    /// 只截断行数和稀有角标；体重/±100dB 的显示开关由 FloatCanvas 读取，
    /// 不置 nil——置 nil 会连「大块头/小不点」判定一起毁掉（判定要用原始 pct）。
    static func yushangApply(_ d: FloatData) -> FloatData {
        var out = d
        if !yushangShowRareBadge { out.rare = false }
        var rows = d.rows
        if yushangOnlyRare {
            // 只保留稀有行（H5 同源判定）；离屏稀有也保留，置顶排序仍生效
            rows = rows.filter { $0.yushangIsRare }
        }
        if rows.count > yushangMaxRows {
            // 稀有置顶后再截断，保证稀有事件不被截掉（基于过滤后的行）
            out.rows = rows
            rows = Array(out.yushangSortedRows.prefix(yushangMaxRows))
        }
        out.rows = rows
        return out
    }

    /// H5 kindLabels 中可能带「炫彩/异色」；无专门字段时按标签兜底
    static func yushangIsShinyOrAlternate(_ row: FloatData.Row) -> Bool {
        let labels = row.kindLabels ?? []
        return labels.contains(where: { $0.contains("炫彩") || $0.contains("异色") })
    }

    // MARK: - 高级显示开关（稀有锁定卡 / 词条颜色分级）

    /// 稀有锁定卡：炫彩/异色/双牌置顶常驻 + 脉冲描边
    static var yushangLockCard: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_float_lock_card") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_lock_card") }
    }

    /// 词条颜色分级：普通白 / 双牌金 / 炫彩彩虹
    static var yushangTierColor: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_float_tier_color") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_tier_color") }
    }

    /// 稀有度层级：0 普通 / 1 单牌 / 2 双牌 / 3 炫彩异色
    static func yushangTier(_ row: FloatData.Row) -> Int {
        if yushangIsShinyOrAlternate(row) { return 3 }
        let labels = row.kindLabels ?? []
        let sizeHit = labels.contains { $0.contains("大块头") || $0.contains("小不点") }
        let voiceHit = labels.contains { $0.contains("婉转声") || $0.contains("粗嗓门") }
        let inferred = (row.yushangIsGiant || row.yushangIsTiny) &&
                       ((row.voice ?? 0) >= 96 || (row.voice ?? 0) <= -96)
        if (sizeHit && voiceHit) || inferred { return 2 }
        if row.yushangIsRare { return 1 }
        return 0
    }

    /// 锁定卡判定：炫彩/异色/双牌
    static func yushangIsLockWorthy(_ row: FloatData.Row) -> Bool {
        yushangTier(row) >= 2
    }
}

// MARK: - 设置面板

struct YushangFloatSettingsView: View {

    @Environment(\.dismiss) private var yushangDismiss
    @StateObject private var theme = YushangTheme.shared

    @State private var yushangWeight = YushangFloatSettings.yushangShowWeight
    @State private var yushangVoice = YushangFloatSettings.yushangShowVoice
    @State private var yushangRare = YushangFloatSettings.yushangShowRareBadge
    @State private var yushangOnlyRare = YushangFloatSettings.yushangOnlyRare
    @State private var yushangMaxRows = YushangFloatSettings.yushangMaxRows
    @State private var yushangRadar = YushangFloatSettings.yushangShowRadar
    @State private var yushangNotifyGone = YushangFloatSettings.yushangNotifyRareGone
    @State private var yushangNotifyDoubleOnly = YushangFloatSettings.yushangNotifyDoubleOnly
    @State private var yushangWidth = YushangFloatSettings.yushangPipWidth
    @State private var yushangHeight = YushangFloatSettings.yushangPipHeight
    @State private var yushangShowLog = false
    @StateObject private var yushangDiag = YushangDiag.shared

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    private var yushangAppearanceBinding: Binding<YushangAppearance> {
        Binding(
            get: { theme.appearance },
            set: { theme.yushangSetAppearance($0) }
        )
    }

    var body: some View {
        ZStack {
            YushangAuroraBackground()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        YushangShimmerTitle(yushangText: "设置",
                                            yushangSize: 26,
                                            yushangColor: yushangPalette.yushangText,
                                            yushangHighlight: yushangPalette.yushangAccent)
                        Text("外观 · 悬浮窗 · 通知")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                    Spacer()
                    Button {
                        YushangHaptics.yushangSoft()
                        yushangDismiss()
                    } label: {
                        Text("完成")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangText)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(LinearGradient(
                                        colors: [yushangPalette.yushangAccent.opacity(0.22),
                                                 yushangPalette.yushangPanel.opacity(0.8)],
                                        startPoint: .top,
                                        endPoint: .bottom))
                                    .overlay(Capsule(style: .continuous)
                                        .strokeBorder(yushangPalette.yushangAccent.opacity(0.3),
                                                      lineWidth: 0.8))
                            )
                    }
                    .buttonStyle(YushangPressStyle())
                }
                .padding(.top, 18)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        yushangCard {
                            VStack(alignment: .leading, spacing: 10) {
                                yushangSectionTitle("外观")
                                YushangGlassSegmented(
                                    yushangOptions: YushangAppearance.allCases.map { ($0, $0.yushangTitle) },
                                    yushangValue: yushangAppearanceBinding,
                                    yushangPalette: yushangPalette)

                                Text("跟随系统会随系统深浅色自动切换；手动选择会覆盖系统设置。原生界面与控制台同步生效。")
                                    .font(.system(size: 12))
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        yushangCard {
                            VStack(alignment: .leading, spacing: 10) {
                                yushangSectionTitle("悬浮窗显示")
                                yushangToggleRow("显示体重百分比", binding: $yushangWeight)
                                yushangToggleRow("显示 ±100dB 标记", binding: $yushangVoice)
                                yushangToggleRow("稀有角标（整卡）", binding: $yushangRare)
                                yushangToggleRow("只显示稀有精灵", binding: $yushangOnlyRare)
                                yushangToggleRow("显示雷达图", binding: $yushangRadar)
                            }
                        }

                        yushangCard {
                            VStack(alignment: .leading, spacing: 10) {
                                yushangSectionTitle("通知")
                                yushangToggleRow("稀有离场通知", binding: $yushangNotifyGone)
                                yushangToggleRow("仅双标签通知（过滤普通稀有）", binding: $yushangNotifyDoubleOnly)
                            }
                        }

                        yushangCard {
                            VStack(alignment: .leading, spacing: 10) {
                                yushangSectionTitle("诊断日志")
                                Text("首页只保留导出入口；详细日志需点击后进入查看，可复制或导出 txt。")
                                    .font(.system(size: 12))
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                                Button {
                                    yushangDiag.yushangExportLogFile()
                                } label: {
                                    HStack {
                                        Image(systemName: "square.and.arrow.up")
                                        Text("导出日志")
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                    }
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(yushangPalette.yushangText)
                                    .padding(12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(LinearGradient(
                                                colors: [yushangPalette.yushangAccent.opacity(0.12),
                                                         yushangPalette.yushangPanel.opacity(0.75)],
                                                startPoint: .leading,
                                                endPoint: .trailing))
                                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(yushangPalette.yushangLine, lineWidth: 0.8))
                                    )
                                }
                                Button {
                                    yushangShowLog = true
                                } label: {
                                    HStack {
                                        Image(systemName: "doc.text.magnifyingglass")
                                        Text("详细日志")
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                    }
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(yushangPalette.yushangText)
                                    .padding(12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(LinearGradient(
                                                colors: [yushangPalette.yushangAccent.opacity(0.12),
                                                         yushangPalette.yushangPanel.opacity(0.75)],
                                                startPoint: .leading,
                                                endPoint: .trailing))
                                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(yushangPalette.yushangLine, lineWidth: 0.8))
                                    )
                                }
                            }
                        }

                        yushangCard {
                            VStack(alignment: .leading, spacing: 12) {
                                yushangSectionTitle("布局")
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("最多显示条目")
                                        .font(.system(size: 15))
                                        .foregroundColor(yushangPalette.yushangText)
                                    yushangNumGrid
                                }

                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("悬浮窗宽度")
                                            .font(.system(size: 15))
                                            .foregroundColor(yushangPalette.yushangText)
                                        Spacer()
                                        Text("\(yushangWidth) pt")
                                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                            .foregroundColor(yushangPalette.yushangAccent)
                                    }
                                    Slider(value: Binding(
                                        get: { Double(yushangWidth) },
                                        set: { yushangWidth = Int($0.rounded()) }
                                    ), in: 100...500, step: 10)
                                        .tint(yushangPalette.yushangAccent)

                                    HStack {
                                        Text("悬浮窗高度")
                                            .font(.system(size: 15))
                                            .foregroundColor(yushangPalette.yushangText)
                                        Spacer()
                                        Text("\(yushangHeight) pt")
                                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                            .foregroundColor(yushangPalette.yushangAccent)
                                    }
                                    Slider(value: Binding(
                                        get: { Double(yushangHeight) },
                                        set: { yushangHeight = Int($0.rounded()) }
                                    ), in: 90...400, step: 10)
                                        .tint(yushangPalette.yushangAccent)

                                    Text("宽高可独立调节；App 内浮窗可拖动、捏合。系统画中画会按这里的宽高比显示，原生控件已隐藏，巨魔环境下系统外壳跟随比例自由缩放。")
                                        .font(.system(size: 12))
                                        .foregroundColor(yushangPalette.yushangTextSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .padding(.horizontal, 20)
        }
        .sheet(isPresented: $yushangShowLog) {
            YushangDiagnosticLogView()
        }
        .onChange(of: yushangWeight) { v in
            YushangFloatSettings.yushangShowWeight = v
            FloatPiPController.shared.yushangSettingsChanged()
        }
        .onChange(of: yushangVoice) { v in
            YushangFloatSettings.yushangShowVoice = v
            FloatPiPController.shared.yushangSettingsChanged()
        }
        .onChange(of: yushangRare) { v in
            YushangFloatSettings.yushangShowRareBadge = v
            FloatPiPController.shared.yushangSettingsChanged()
        }
        .onChange(of: yushangOnlyRare) { v in
            YushangFloatSettings.yushangOnlyRare = v
            FloatPiPController.shared.yushangSettingsChanged()
        }
        .onChange(of: yushangRadar) { v in
            YushangFloatSettings.yushangShowRadar = v
            FloatPiPController.shared.yushangSettingsChanged()
        }
        .onChange(of: yushangNotifyGone) { v in
            YushangFloatSettings.yushangNotifyRareGone = v
        }
        .onChange(of: yushangNotifyDoubleOnly) { v in
            YushangFloatSettings.yushangNotifyDoubleOnly = v
        }
        .onChange(of: yushangMaxRows) { v in
            YushangFloatSettings.yushangMaxRows = v
            FloatPiPController.shared.yushangSettingsChanged()
        }
        .onChange(of: yushangHeight) { v in
            YushangFloatSettings.yushangPipHeight = v
            FloatPiPController.shared.yushangSettingsChanged()
        }
        .onChange(of: yushangWidth) { v in
            YushangFloatSettings.yushangPipWidth = v
            FloatPiPController.shared.yushangSettingsChanged()
        }
    }

    @ViewBuilder
    private func yushangCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(14)
        .yushangGlassCard(cornerRadius: 18)
    }

    @ViewBuilder
    private func yushangSectionTitle(_ text: String) -> some View {
        YushangSectionLabel(yushangText: text, yushangPalette: yushangPalette)
    }

    /// 叠卡选择器：1~9 每个数字一张卡，点选高亮
    @ViewBuilder
    private var yushangNumGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(1...9, id: \.self) { n in
                Button {
                    YushangHaptics.yushangTap()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.75)) {
                        yushangMaxRows = n
                    }
                } label: {
                    Text("\(n)")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundColor(n == yushangMaxRows
                                         ? (theme.yushangIsDark ? yushangPalette.yushangBgBottom : .white)
                                         : yushangPalette.yushangText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(n == yushangMaxRows
                                      ? AnyShapeStyle(LinearGradient(
                                            colors: [yushangPalette.yushangAccent,
                                                     yushangPalette.yushangAccent.opacity(0.72)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing))
                                      : AnyShapeStyle(yushangPalette.yushangPanelAlt.opacity(0.8)))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(n == yushangMaxRows
                                                  ? Color.white.opacity(0.35)
                                                  : yushangPalette.yushangLine.opacity(0.6),
                                                  lineWidth: 0.8))
                        )
                        .shadow(color: n == yushangMaxRows
                                ? yushangPalette.yushangAccent.opacity(0.35)
                                : Color.clear,
                                radius: 8, x: 0, y: 3)
                }
                .buttonStyle(YushangPressStyle(yushangScale: 0.9))
            }
        }
    }

    @ViewBuilder
    private func yushangToggleRow(_ title: String, binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) {
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(yushangPalette.yushangText)
        }
        .tint(yushangPalette.yushangAccent)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(yushangPalette.yushangPanel.opacity(0.7))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(yushangPalette.yushangLine.opacity(0.8), lineWidth: 0.8))
        )
    }
}

/// 诊断日志详情：完整文本按需进入查看，支持单独复制且不放在首页长列表里。
struct YushangDiagnosticLogView: View {
    @Environment(\.dismiss) private var yushangDismiss
    @StateObject private var theme = YushangTheme.shared
    @StateObject private var diag = YushangDiag.shared
    @State private var yushangCopied = false
    @State private var yushangCopyNotice = false
    @State private var yushangLogText = "正在读取日志…"
    @State private var yushangLogLines: [String] = []

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    private func yushangLoadLog() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.yushangLoadLog() }
            return
        }
        let text = diag.yushangReadSnapshot().trimmingCharacters(in: .whitespacesAndNewlines)
        let content = text.isEmpty ? "（暂无诊断日志）" : text
        yushangLogText = content
        yushangLogLines = content.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    var body: some View {
        ZStack {
            YushangAuroraBackground()

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        YushangShimmerTitle(yushangText: "详细日志",
                                            yushangSize: 22,
                                            yushangColor: yushangPalette.yushangText,
                                            yushangHighlight: yushangPalette.yushangAccent)
                        Text("完整诊断文本 · 可复制或导出")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                    Spacer()
                    Button {
                        YushangHaptics.yushangTap()
                        yushangDismiss()
                    } label: {
                        Text("完成")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .yushangGlassCard(cornerRadius: 14)
                    }
                    .buttonStyle(YushangPressStyle(yushangScale: 0.92))
                }

                HStack(spacing: 10) {
                    Button {
                        YushangHaptics.yushangSuccess()
                        UIPasteboard.general.string = yushangLogText
                        yushangCopied = true
                        yushangCopyNotice = true
                        diag.log("详细日志已复制")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            yushangCopyNotice = false
                        }
                    } label: {
                        HStack {
                            Image(systemName: yushangCopied ? "checkmark.circle.fill" : "doc.on.doc")
                            Text(yushangCopied ? "已复制" : "复制")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(theme.yushangIsDark
                                         ? yushangPalette.yushangBgBottom
                                         : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(LinearGradient(colors: [yushangPalette.yushangAccent,
                                                              yushangPalette.yushangAccent.opacity(0.72)],
                                                     startPoint: .topLeading,
                                                     endPoint: .bottomTrailing))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.26), lineWidth: 0.8))
                                .shadow(color: yushangPalette.yushangAccent.opacity(0.30),
                                        radius: 10, x: 0, y: 5)
                        )
                    }
                    .buttonStyle(YushangPressStyle())

                    Button {
                        YushangHaptics.yushangTap()
                        diag.yushangExportLogFile()
                    } label: {
                        HStack {
                            Image(systemName: "square.and.arrow.up")
                            Text("导出日志")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(yushangPalette.yushangText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .yushangGlassCard(cornerRadius: 14)
                    }
                    .buttonStyle(YushangPressStyle())

                    Button {
                        YushangHaptics.yushangSoft()
                        diag.clear()
                        yushangCopied = false
                        yushangLoadLog()
                    } label: {
                        HStack {
                            Image(systemName: "trash")
                            Text("清除日志")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(yushangPalette.yushangDanger)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(yushangPalette.yushangDanger.opacity(0.12))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(yushangPalette.yushangDanger.opacity(0.42),
                                                  lineWidth: 0.8))
                        )
                    }
                    .buttonStyle(YushangPressStyle())
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(yushangLogLines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(yushangPalette.yushangTextSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(12)
                    .yushangGlassCard(cornerRadius: 16,
                                      tint: yushangPalette.yushangLogBackground)
                }
                if yushangCopyNotice {
                    Text("已复制到剪贴板")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(yushangPalette.yushangText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(yushangPalette.yushangGlassStrong))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
            .onAppear { yushangLoadLog() }
        }
    }
}
