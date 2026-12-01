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
        set { UserDefaults.standard.set(newValue, forKey: "yushang_float_maxrows") }
    }

    /// 悬浮窗高度（PiP 与 App 内浮窗共用；宽度按 16:9 推算；90~400pt，捏合可自由调）
    static var yushangPipHeight: Int {
        get { UserDefaults.standard.object(forKey: "yushang_pip_height") as? Int ?? 180 }
        set { UserDefaults.standard.set(max(90, min(400, newValue)), forKey: "yushang_pip_height") }
    }

    /// 浮窗内容尺寸（高 → 16:9）
    static var yushangCardSize: CGSize {
        let h = CGFloat(yushangPipHeight)
        return CGSize(width: round(h * 16 / 9), height: h)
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

                Text("画中画窗口没有交互能力，这里改的会直接反映到悬浮窗卡片（最多 2 秒后生效）。")
                    .font(.system(size: 12))
                    .foregroundColor(yushangText.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)

                yushangToggleRow("显示体重百分比", binding: $yushangWeight)
                yushangToggleRow("显示 ±100dB 标记", binding: $yushangVoice)
                yushangToggleRow("稀有角标（整卡）", binding: $yushangRare)

                VStack(alignment: .leading, spacing: 8) {
                    Text("最多显示条目")
                        .font(.system(size: 15))
                        .foregroundColor(yushangText)
                    Picker("", selection: $yushangMaxRows) {
                        Text("3 条").tag(3)
                        Text("6 条").tag(6)
                        Text("9 条").tag(9)
                        Text("12 条").tag(12)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white.opacity(0.06))
                    .overlay(RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)))

                VStack(alignment: .leading, spacing: 8) {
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
                    Text("宽度按 16:9 自动匹配；App 内浮窗可双指捏合直接缩放，改动即时生效并记忆。小窗自动切换单行紧凑模式。")
                        .font(.system(size: 12))
                        .foregroundColor(yushangText.opacity(0.55))
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white.opacity(0.06))
                    .overlay(RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)))

                Spacer()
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
        .onChange(of: yushangMaxRows) { v in
            YushangFloatSettings.yushangMaxRows = v
            FloatPiPController.shared.yushangSettingsChanged()
        }
        .onChange(of: yushangHeight) { v in
            YushangFloatSettings.yushangPipHeight = v
            FloatPiPController.shared.yushangSettingsChanged()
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
