import SwiftUI
import UIKit

/// 语音播报设置：分类入口 + 推送式子页。所有配置写入 UserDefaults，键名带 yushang 词根。
struct YushangVoiceSettingsView: View {

    @StateObject private var theme = YushangTheme.shared

    /// 分类子页
    enum YushangVoiceCategory: String, Identifiable {
        case basic, presets, random, battle, style, watch, advanced, history

        var id: String { rawValue }

        var yushangTitle: String {
            switch self {
            case .basic: return "基础与音色"
            case .presets: return "播报词条"
            case .random: return "随机播报"
            case .battle: return "进战斗播报"
            case .style: return "人格与音效"
            case .watch: return "蹲点目标"
            case .advanced: return "高级增强"
            case .history: return "播报历史"
            }
        }

        var yushangIcon: String {
            switch self {
            case .basic: return "waveform"
            case .presets: return "text.bubble"
            case .random: return "dice"
            case .battle: return "diamond"
            case .style: return "theatermasks"
            case .watch: return "scope"
            case .advanced: return "sparkles"
            case .history: return "clock.arrow.circlepath"
            }
        }

        var yushangSubtitle: String {
            switch self {
            case .basic: return "总开关 · API Key · 音色 · 音量 · 冷却"
            case .presets: return "10 项标签的开关与预设词"
            case .random: return "话术随机 · 情绪阶梯 · 连播试听"
            case .battle: return "进战斗后播报性格与稀有牌子"
            case .style: return "播报人格 · 稀有度提示音"
            case .watch: return "蹲精灵名与词条，命中闪烁并播报"
            case .advanced: return "聚合播报 · 离场重播 · 锁定卡 · 颜色分级"
            case .history: return "试听结果与失败回查"
            }
        }

        var yushangTint: Color {
            switch self {
            case .basic: return .blue
            case .presets: return .green
            case .random: return .pink
            case .battle: return .orange
            case .style: return .indigo
            case .watch: return .cyan
            case .advanced: return .teal
            case .history: return .purple
            }
        }
    }

    @State private var yushangEnabled = YushangVoiceSettings.yushangEnabled

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        ZStack {
            LinearGradient(colors: [yushangPalette.yushangBgTop, yushangPalette.yushangBgBottom],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 总开关：大卡 + 状态徽标
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(yushangEnabled ? yushangPalette.yushangAccent.opacity(0.22)
                                                     : yushangPalette.yushangPanelAlt)
                                .frame(width: 46, height: 46)
                            Image(systemName: "waveform")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(yushangEnabled ? yushangPalette.yushangAccent
                                                                : yushangPalette.yushangTextSecondary)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("语音播报")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(yushangPalette.yushangText)
                            Text(yushangEnabled ? "已开启 · 稀有精灵与性格将朗读" : "已关闭")
                                .font(.system(size: 12))
                                .foregroundColor(yushangPalette.yushangTextSecondary)
                        }
                        Spacer()
                        Toggle("", isOn: $yushangEnabled)
                            .labelsHidden()
                            .tint(yushangPalette.yushangAccent)
                            .onChange(of: yushangEnabled) { YushangVoiceSettings.yushangEnabled = $0 }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(yushangPalette.yushangGlass)
                            .overlay(RoundedRectangle(cornerRadius: 18)
                                .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                    )

                    // 分类入口
                    VStack(alignment: .leading, spacing: 10) {
                        Text("配置分类")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                            .padding(.horizontal, 4)

                        ForEach([YushangVoiceCategory.basic, .presets, .random, .battle,
                                 .style, .watch, .advanced, .history]) { cat in
                            NavigationLink {
                                yushangDestination(cat)
                            } label: {
                                HStack(spacing: 14) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(cat.yushangTint.opacity(0.16))
                                            .frame(width: 40, height: 40)
                                        Image(systemName: cat.yushangIcon)
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundColor(cat.yushangTint)
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(cat.yushangTitle)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(yushangPalette.yushangText)
                                        Text(cat.yushangSubtitle)
                                            .font(.system(size: 12))
                                            .foregroundColor(yushangPalette.yushangTextSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(yushangPalette.yushangTextSecondary)
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(yushangPalette.yushangPanel)
                                        .overlay(RoundedRectangle(cornerRadius: 14)
                                            .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("优先级插队已内置：炫彩 / 异色 / 双牌最高，会打断普通播报；距离分级语气按 80m / 300m 切分，贴合实际采集范围。随机播报开启后话术与情绪按词条稀有度自动变化，避免审美疲劳。")
                        .font(.system(size: 12))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("语音播报")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func yushangDestination(_ cat: YushangVoiceCategory) -> some View {
        switch cat {
        case .basic: YushangVoiceBasicView()
        case .presets: YushangVoicePresetsView()
        case .random: YushangVoiceRandomView()
        case .battle: YushangVoiceBattleView()
        case .style: YushangVoiceStyleView()
        case .watch: YushangVoiceWatchView()
        case .advanced: YushangVoiceAdvancedView()
        case .history: YushangVoiceHistoryView()
        }
    }
}

/// 通用开关行（供语音子页复用）
struct YushangVoiceToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    let palette: YushangPalette

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15))
                    .foregroundColor(palette.yushangText)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(palette.yushangTextSecondary)
                }
            }
        }
        .tint(palette.yushangAccent)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(palette.yushangPanel)
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(palette.yushangLine, lineWidth: 1))
        )
    }
}

/// 分类子页通用外壳（推送式：去掉完成按钮，用系统返回）
struct YushangVoiceSubPage<Content: View>: View {
    @StateObject private var theme = YushangTheme.shared
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        ZStack {
            LinearGradient(colors: [yushangPalette.yushangBgTop, yushangPalette.yushangBgBottom],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            ScrollView {
                content
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
