import SwiftUI
import UIKit

/// 语音播报设置：分类入口 + 子页。所有配置写入 UserDefaults，键名带 yushang 词根。
struct YushangVoiceSettingsView: View {

    @Environment(\.dismiss) private var yushangDismiss
    @StateObject private var theme = YushangTheme.shared

    /// 分类子页
    enum YushangVoiceCategory: String, Identifiable {
        case basic, presets, battle, history

        var id: String { rawValue }

        var yushangTitle: String {
            switch self {
            case .basic: return "基础与音色"
            case .presets: return "播报词条"
            case .battle: return "龙棋士"
            case .history: return "播报历史"
            }
        }

        var yushangIcon: String {
            switch self {
            case .basic: return "waveform"
            case .presets: return "text.bubble"
            case .battle: return "diamond"
            case .history: return "clock.arrow.circlepath"
            }
        }

        var yushangSubtitle: String {
            switch self {
            case .basic: return "总开关 · API Key · 音色 · 音量 · 冷却"
            case .presets: return "10 项标签的开关与预设词"
            case .battle: return "播报性格与稀有牌子"
            case .history: return "试听结果与失败回查"
            }
        }
    }

    @State private var yushangCategory: YushangVoiceCategory?

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        ZStack {
            LinearGradient(colors: [yushangPalette.yushangBgTop, yushangPalette.yushangBgBottom],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("语音播报")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(yushangPalette.yushangText)
                        Text("稀有精灵 · 龙棋士性格 · 分类配置")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                    Spacer()
                    Button {
                        yushangDismiss()
                    } label: {
                        Text("完成")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(yushangPalette.yushangGlass)
                                    .overlay(Capsule().strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 18)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {

                        // 总开关常驻顶层
                        YushangVoiceToggleRow(
                            title: "启用语音播报",
                            subtitle: "开启后稀有精灵与龙棋士性格会按下方配置朗读",
                            isOn: Binding(
                                get: { YushangVoiceSettings.yushangEnabled },
                                set: { YushangVoiceSettings.yushangEnabled = $0 }
                            ),
                            palette: yushangPalette
                        )

                        yushangCard {
                            VStack(alignment: .leading, spacing: 10) {
                                yushangSectionTitle("配置分类")
                                ForEach([YushangVoiceCategory.basic, .presets, .battle, .history]) { cat in
                                    Button {
                                        yushangCategory = cat
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: cat.yushangIcon)
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundColor(yushangPalette.yushangAccent)
                                                .frame(width: 28)
                                            VStack(alignment: .leading, spacing: 2) {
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
                                            RoundedRectangle(cornerRadius: 12)
                                                .fill(yushangPalette.yushangPanel)
                                                .overlay(RoundedRectangle(cornerRadius: 12)
                                                    .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Text("优先级插队已内置：炫彩 / 异色 / 双牌最高，会打断普通播报；距离分级语气按 80m / 300m 切分，贴合实际采集范围。")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, 24)
                }
            }
            .padding(.horizontal, 20)
        }
        .sheet(item: $yushangCategory) { cat in
            Group {
                switch cat {
                case .basic: YushangVoiceBasicView()
                case .presets: YushangVoicePresetsView()
                case .battle: YushangVoiceBattleView()
                case .history: YushangVoiceHistoryView()
                }
            }
        }
    }

    @ViewBuilder
    private func yushangCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(yushangPalette.yushangGlass)
                .overlay(RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
        )
    }

    @ViewBuilder
    private func yushangSectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(yushangPalette.yushangTextSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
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

/// 分类子页通用外壳
struct YushangVoiceSubPage<Content: View>: View {
    @Environment(\.dismiss) private var yushangDismiss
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
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(yushangPalette.yushangText)
                        Text("语音播报 · 分类配置")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                    Spacer()
                    Button {
                        yushangDismiss()
                    } label: {
                        Text("返回")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(yushangPalette.yushangGlass)
                                    .overlay(Capsule().strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 18)
                ScrollView { content.padding(.bottom, 24) }
            }
            .padding(.horizontal, 20)
        }
    }
}
