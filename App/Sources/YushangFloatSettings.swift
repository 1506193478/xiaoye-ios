import Foundation
import SwiftUI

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

    /// 雷达图开关（悬浮窗右侧小雷达，无世界坐标时自动不显示）
    static var yushangShowRadar: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_float_radar") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_radar") }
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
        if rows.count > yushangMaxRows {
            // 稀有置顶后再截断，保证稀有事件不被截掉
            let sorted = out.yushangSortedRows
            rows = Array(sorted.prefix(yushangMaxRows))
        }
        out.rows = rows
        return out
    }
}

// MARK: - 设置面板

struct YushangFloatSettingsView: View {

    @Environment(\.dismiss) private var yushangDismiss
    @State private var yushangWeight = YushangFloatSettings.yushangShowWeight
    @State private var yushangVoice = YushangFloatSettings.yushangShowVoice
    @State private var yushangRare = YushangFloatSettings.yushangShowRareBadge
    @State private var yushangMaxRows = YushangFloatSettings.yushangMaxRows
    @State private var yushangRadar = YushangFloatSettings.yushangShowRadar
    @State private var yushangNotifyGone = YushangFloatSettings.yushangNotifyRareGone
    @State private var yushangNotifyDoubleOnly = YushangFloatSettings.yushangNotifyDoubleOnly
    @State private var yushangWidth = YushangFloatSettings.yushangPipWidth
    @State private var yushangHeight = YushangFloatSettings.yushangPipHeight

    private let yushangText = Color(red: 0.9, green: 0.93, blue: 1.0)
    private let yushangAccent = Color(red: 0.45, green: 0.5, blue: 1.0)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.13),
                                    Color(red: 0.09, green: 0.07, blue: 0.19)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("悬浮窗设置")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(yushangText)
                    Spacer()
                    Button {
                        yushangDismiss()
                    } label: {
                        Text("完成")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(yushangAccent)
                    }
                }
                .padding(.top, 18)

                // 设置项可滚动：项多时不被 sheet 底部截断，滚动也避开下滑关闭手势误触
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("画中画窗口没有交互能力，这里改的会直接反映到悬浮窗卡片（最多 2 秒后生效）。")
                            .font(.system(size: 12))
                            .foregroundColor(yushangText.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)

                        yushangToggleRow("显示体重百分比", binding: $yushangWeight)
                        yushangToggleRow("显示 ±100dB 标记", binding: $yushangVoice)
                        yushangToggleRow("稀有角标（整卡）", binding: $yushangRare)
                        yushangToggleRow("显示雷达图", binding: $yushangRadar)

                        Text("通知")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(yushangText.opacity(0.45))
                            .padding(.top, 2)
                        yushangToggleRow("稀有离场通知", binding: $yushangNotifyGone)
                        yushangToggleRow("仅双标签通知（过滤普通稀有）", binding: $yushangNotifyDoubleOnly)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("最多显示条目")
                                .font(.system(size: 15))
                                .foregroundColor(yushangText)
                            yushangNumGrid
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 14)
                            .fill(Color.white.opacity(0.06))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)))

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("悬浮窗宽度")
                                    .font(.system(size: 15))
                                    .foregroundColor(yushangText)
                                Spacer()
                                Text("\(yushangWidth) pt")
                                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                    .foregroundColor(yushangAccent)
                            }
                            Slider(value: Binding(
                                get: { Double(yushangWidth) },
                                set: { yushangWidth = Int($0.rounded()) }
                            ), in: 100...500, step: 10)
                            HStack {
                                Text("悬浮窗高度")
                                    .font(.system(size: 15))
                                    .foregroundColor(yushangText)
                                Spacer()
                                Text("\(yushangHeight) pt")
                                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                    .foregroundColor(yushangAccent)
                            }
                            Slider(value: Binding(
                                get: { Double(yushangHeight) },
                                set: { yushangHeight = Int($0.rounded()) }
                            ), in: 90...400, step: 10)
                            Text("宽高可独立调节，任意比例；画中画与 App 内浮窗共用，改动即时生效并记忆。App 内浮窗支持双指捏合整体缩放。")
                                .font(.system(size: 12))
                                .foregroundColor(yushangText.opacity(0.55))
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 14)
                            .fill(Color.white.opacity(0.06))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)))
                    }
                    .padding(.bottom, 24)
                }
            }
            .padding(.horizontal, 20)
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

    /// 叠卡选择器：1~9 每个数字一张卡，点选高亮
    @ViewBuilder
    private var yushangNumGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(1...9, id: \.self) { n in
                Button {
                    yushangMaxRows = n
                } label: {
                    Text("\(n)")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundColor(n == yushangMaxRows ? .white : yushangText.opacity(0.7))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(n == yushangMaxRows
                                      ? AnyShapeStyle(LinearGradient(colors: [yushangAccent, Color(red: 0.6, green: 0.4, blue: 0.95)],
                                                                     startPoint: .top, endPoint: .bottom))
                                      : AnyShapeStyle(Color.white.opacity(0.06)))
                                .overlay(RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(n == yushangMaxRows
                                                  ? Color.white.opacity(0.4)
                                                  : Color.white.opacity(0.12),
                                                  lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func yushangToggleRow(_ title: String, binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) {
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(yushangText)
        }
        .tint(yushangAccent)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14)
            .fill(Color.white.opacity(0.06))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)))
    }
}
