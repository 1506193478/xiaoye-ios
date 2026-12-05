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
    @State private var yushangAppeared = false

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    private let yushangColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var yushangCategories: [YushangVoiceCategory] {
        [.basic, .presets, .random, .battle, .style, .watch, .advanced, .history]
    }

    var body: some View {
        ZStack {
            YushangAuroraBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    YushangBackButton(yushangLabel: "设置")
                    yushangHeader
                    yushangHeroCard
                    yushangCategoryGrid
                    yushangFooterNote
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 32)
            }
        }
        .navigationBarHidden(true)
        .yushangSwipeBack()
    }

    // MARK: 头部

    private var yushangHeader: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center) {
                YushangShimmerTitle(yushangText: "声音工作台",
                                    yushangSize: 32,
                                    yushangColor: yushangPalette.yushangText,
                                    yushangHighlight: yushangPalette.yushangAccent)
                Spacer(minLength: 8)
                YushangStatusPill(yushangText: yushangEnabled ? "运行中" : "已暂停",
                                  yushangColor: yushangEnabled ? yushangPalette.yushangSuccess
                                                               : yushangPalette.yushangTextSecondary,
                                  yushangIcon: yushangEnabled ? "dot.radiowaves.left.and.right" : "pause.fill")
            }
            Text("音色 · 词条 · 人格 · 蹲点，一次调好")
                .font(.system(size: 13))
                .foregroundColor(yushangPalette.yushangTextSecondary)
        }
        .opacity(yushangAppeared ? 1 : 0)
        .offset(y: yushangAppeared ? 0 : 10)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.88)) {
                yushangAppeared = true
            }
        }
    }

    // MARK: 总开关

    private var yushangHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                YushangVoiceOrb(yushangActive: yushangEnabled,
                                yushangTint: yushangPalette.yushangAccent)

                VStack(alignment: .leading, spacing: 4) {
                    Text("语音播报")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(yushangPalette.yushangText)
                    Text(yushangEnabled ? "稀有精灵与性格将实时朗读"
                                        : "关闭后不消耗任何语音额度")
                        .font(.system(size: 12))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Toggle("", isOn: $yushangEnabled)
                    .labelsHidden()
                    .tint(yushangPalette.yushangAccent)
                    .scaleEffect(1.06)
                    .onChange(of: yushangEnabled) { yushangNewValue in
                        YushangVoiceSettings.yushangEnabled = yushangNewValue
                        if yushangNewValue { YushangHaptics.yushangSuccess() }
                    }
            }

            Rectangle()
                .fill(LinearGradient(colors: [yushangPalette.yushangLine.opacity(0),
                                              yushangPalette.yushangLine,
                                              yushangPalette.yushangLine.opacity(0)],
                                     startPoint: .leading,
                                     endPoint: .trailing))
                .frame(height: 0.7)

            HStack(spacing: 8) {
                YushangStatusPill(yushangText: "优先级插队",
                                  yushangColor: yushangPalette.yushangAccent,
                                  yushangIcon: "arrow.up.forward")
                YushangStatusPill(yushangText: "距离语气 80 / 300m",
                                  yushangColor: yushangPalette.yushangTextSecondary,
                                  yushangIcon: "ruler")
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .yushangGlassCard(cornerRadius: 24, tint: yushangPalette.yushangAccent)
        .opacity(yushangAppeared ? 1 : 0)
        .offset(y: yushangAppeared ? 0 : 14)
        .animation(.spring(response: 0.6, dampingFraction: 0.88).delay(0.04),
                   value: yushangAppeared)
    }

    // MARK: 分类网格

    private var yushangCategoryGrid: some View {
        VStack(alignment: .leading, spacing: 11) {
            YushangSectionLabel(yushangText: "配置分类",
                                yushangPalette: yushangPalette)

            LazyVGrid(columns: yushangColumns, spacing: 12) {
                ForEach(Array(yushangCategories.enumerated()), id: \.offset) { yushangIndex, cat in
                    NavigationLink {
                        yushangDestination(cat)
                    } label: {
                        YushangCategoryTile(
                            yushangTitle: cat.yushangTitle,
                            yushangSubtitle: cat.yushangSubtitle,
                            yushangIcon: cat.yushangIcon,
                            yushangTint: cat.yushangTint,
                            yushangIndex: yushangIndex,
                            yushangPalette: yushangPalette)
                    }
                    .buttonStyle(YushangPressStyle())
                }
            }
        }
    }

    private var yushangFooterNote: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "lightbulb.fill")
                .font(.system(size: 12))
                .foregroundColor(yushangPalette.yushangAccent.opacity(0.85))
            Text("炫彩 / 异色 / 双牌会打断普通播报；随机播报开启后话术与情绪按稀有度自动变化，避免审美疲劳。")
                .font(.system(size: 12))
                .foregroundColor(yushangPalette.yushangTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .yushangGlassCard(cornerRadius: 18)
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
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(palette.yushangText)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(palette.yushangTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(palette.yushangAccent)
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(palette.yushangPanel.opacity(0.75))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.yushangLine.opacity(0.8), lineWidth: 0.8))
        )
    }
}

/// 分类子页通用外壳（推送式：去掉完成按钮，用系统返回）
struct YushangVoiceSubPage<Content: View>: View {
    @StateObject private var theme = YushangTheme.shared
    @Environment(\.accessibilityReduceMotion) private var yushangReduceMotion
    @State private var yushangEntered = false

    let title: String
    var yushangSubtitle: String? = nil
    var yushangIcon: String? = nil
    let content: Content

    init(title: String,
         yushangSubtitle: String? = nil,
         yushangIcon: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.yushangSubtitle = yushangSubtitle
        self.yushangIcon = yushangIcon
        self.content = content()
    }

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        ZStack {
            YushangAuroraBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    YushangBackButton(yushangLabel: "语音播报")
                    Text(title)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(yushangPalette.yushangText)
                    if let yushangSubtitle {
                        HStack(spacing: 10) {
                            if let yushangIcon {
                                Image(systemName: yushangIcon)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(yushangPalette.yushangAccent)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(yushangPalette.yushangAccent.opacity(0.14)))
                            }
                            Text(yushangSubtitle)
                                .font(.system(size: 13))
                                .foregroundColor(yushangPalette.yushangTextSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 2)
                    }

                    content
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
                .opacity(yushangEntered ? 1 : 0)
                .offset(y: yushangEntered ? 0 : 14)
            }
        }
        .navigationBarHidden(true)
        .yushangSwipeBack()
        .onAppear {
            guard !yushangEntered else { return }
            if yushangReduceMotion {
                yushangEntered = true
            } else {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.88)) {
                    yushangEntered = true
                }
            }
        }
    }
}

/// 隐藏系统导航栏后的自定义返回按钮：玻璃胶囊 + 统一按压反馈
struct YushangBackButton: View {
    @StateObject private var theme = YushangTheme.shared
    @Environment(\.presentationMode) private var yushangPresentation
    var yushangLabel: String = "返回"

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        Button {
            yushangPresentation.wrappedValue.dismiss()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .bold))
                Text(yushangLabel)
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundColor(yushangPalette.yushangText)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(yushangPalette.yushangPanel.opacity(0.9)))
            .overlay(Capsule().strokeBorder(yushangPalette.yushangLine.opacity(0.5), lineWidth: 0.7))
        }
        .buttonStyle(YushangPressStyle())
    }
}
