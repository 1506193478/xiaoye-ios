import SwiftUI

// MARK: - 人格与音效

struct YushangVoiceStyleView: View {
    @StateObject private var theme = YushangTheme.shared
    @State private var yushangPersonaOn = YushangVoiceSettings.yushangPersonaEnabled
    @State private var yushangPersona = YushangVoiceSettings.yushangPersona
    @State private var yushangSfxOn = YushangVoiceSettings.yushangSfxEnabled
    @Namespace private var yushangPersonaNS

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        YushangVoiceSubPage(title: "人格与音效") {
            VStack(alignment: .leading, spacing: 14) {
                yushangStyleCard(yushangPalette) {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangStyleTitle("播报人格", yushangPalette)
                        YushangVoiceToggleRow(
                            title: "叠加人格口吻",
                            subtitle: "同一句事件换一种说话的人，不影响额度",
                            isOn: $yushangPersonaOn,
                            palette: yushangPalette)
                            .onChange(of: yushangPersonaOn) {
                                YushangVoiceSettings.yushangPersonaEnabled = $0
                            }

                        ForEach(YushangVoicePersona.allCases) { persona in
                            Button {
                                YushangHaptics.yushangTap()
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                                    yushangPersona = persona
                                }
                                YushangVoiceSettings.yushangPersona = persona
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: yushangPersona == persona
                                          ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(yushangPersona == persona
                                                         ? yushangPalette.yushangAccent
                                                         : yushangPalette.yushangTextSecondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(persona.yushangTitle)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundColor(yushangPalette.yushangText)
                                        Text(persona.yushangSubtitle)
                                            .font(.system(size: 11))
                                            .foregroundColor(yushangPalette.yushangTextSecondary)
                                    }
                                    Spacer()
                                }
                                .padding(10)
                                .background(
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(yushangPalette.yushangPanel.opacity(0.65))
                                        if yushangPersona == persona {
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(LinearGradient(
                                                    colors: [yushangPalette.yushangAccent.opacity(0.22),
                                                             yushangPalette.yushangAccent.opacity(0.04)],
                                                    startPoint: .leading,
                                                    endPoint: .trailing))
                                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .strokeBorder(yushangPalette.yushangAccent.opacity(0.35),
                                                                  lineWidth: 0.8))
                                                .matchedGeometryEffect(id: "yushangPersonaSel",
                                                                       in: yushangPersonaNS)
                                        }
                                    }
                                )
                            }
                            .buttonStyle(YushangPressStyle())
                            .disabled(!yushangPersonaOn)
                            .opacity(yushangPersonaOn ? 1 : 0.5)
                        }

                        Button {
                            YushangVoiceEngine.shared.yushangPreview(
                                "附近56m有只大块头恶魔狼体重有56%呢")
                        } label: {
                            HStack {
                                Image(systemName: "speaker.wave.2")
                                Text("用当前人格试听")
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangText)
                            .frame(maxWidth: .infinity)
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(LinearGradient(
                                        colors: [yushangPalette.yushangAccent.opacity(0.22),
                                                 yushangPalette.yushangPanel.opacity(0.7)],
                                        startPoint: .top,
                                        endPoint: .bottom))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(yushangPalette.yushangAccent.opacity(0.28),
                                                      lineWidth: 0.8))
                            )
                        }
                        .buttonStyle(YushangPressStyle())
                        .disabled(!yushangPersonaOn)
                    }
                }

                yushangStyleCard(yushangPalette) {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangStyleTitle("稀有度提示音", yushangPalette)
                        YushangVoiceToggleRow(
                            title: "播报前先响提示音",
                            subtitle: "本地合成，不消耗 API；音量跟随基础页",
                            isOn: $yushangSfxOn,
                            palette: yushangPalette)
                            .onChange(of: yushangSfxOn) {
                                YushangVoiceSettings.yushangSfxEnabled = $0
                            }

                        HStack(spacing: 8) {
                            yushangSfxTestButton("单牌 叮", tier: 1)
                            yushangSfxTestButton("双牌 叮叮", tier: 2)
                            yushangSfxTestButton("炫彩 三连", tier: 3)
                        }
                        .disabled(!yushangSfxOn)
                        .opacity(yushangSfxOn ? 1 : 0.5)
                    }
                }

                Text("人格只改变 TTS 的语气描述；提示音在本地合成，单牌一声、双牌两声、炫彩/异色/蹲点命中三连升调。")
                    .font(.system(size: 12))
                    .foregroundColor(yushangPalette.yushangTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func yushangSfxTestButton(_ title: String, tier: Int) -> some View {
        Button {
            YushangVoiceSFX.shared.yushangPlay(tier: tier)
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(yushangPalette.yushangText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(LinearGradient(
                            colors: [yushangPalette.yushangAccent.opacity(tier == 3 ? 0.22 : 0.10),
                                     yushangPalette.yushangPanel.opacity(0.7)],
                            startPoint: .top,
                            endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(yushangPalette.yushangLine, lineWidth: 0.8))
                )
        }
        .buttonStyle(YushangPressStyle())
    }
}

// MARK: - 蹲点目标

struct YushangVoiceWatchView: View {
    @StateObject private var theme = YushangTheme.shared
    @State private var yushangWatchOn = YushangVoiceWatch.yushangEnabled
    @State private var yushangNames = YushangVoiceWatch.yushangNames
    @State private var yushangTags = YushangVoiceWatch.yushangTags
    @State private var yushangSpeakOn = YushangVoiceWatch.yushangSpeak
    @State private var yushangTemplate = YushangVoiceWatch.yushangTemplate

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        YushangVoiceSubPage(title: "蹲点目标") {
            VStack(alignment: .leading, spacing: 14) {
                yushangStyleCard(yushangPalette) {
                    VStack(alignment: .leading, spacing: 10) {
                        YushangVoiceToggleRow(
                            title: "蹲点模式",
                            subtitle: "命中后悬浮窗闪烁；可单独控制是否播报",
                            isOn: $yushangWatchOn,
                            palette: yushangPalette)
                            .onChange(of: yushangWatchOn) {
                                YushangVoiceWatch.yushangEnabled = $0
                            }

                        yushangStyleTitle("想蹲的精灵名", yushangPalette)
                        TextEditor(text: $yushangNames)
                            .frame(height: 64)
                            .font(.system(size: 14))
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(yushangPalette.yushangPanel.opacity(0.6)))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(yushangPalette.yushangLine, lineWidth: 0.8))
                            .onChange(of: yushangNames) {
                                YushangVoiceWatch.yushangNames = $0
                            }
                        Text("多个用逗号或换行分隔，支持部分匹配，例如：恶魔、龙棋士")
                            .font(.system(size: 11))
                            .foregroundColor(yushangPalette.yushangTextSecondary)

                        yushangStyleTitle("想获得的词条 / 属性", yushangPalette)
                        TextEditor(text: $yushangTags)
                            .frame(height: 64)
                            .font(.system(size: 14))
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(yushangPalette.yushangPanel.opacity(0.6)))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(yushangPalette.yushangLine, lineWidth: 0.8))
                            .onChange(of: yushangTags) {
                                YushangVoiceWatch.yushangTags = $0
                            }
                        Text("例如：炫彩、异色、大块头、婉转声、粗嗓门。名称和词条都填时需同时命中；只填一边则按那一边匹配。")
                            .font(.system(size: 11))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                }

                yushangStyleCard(yushangPalette) {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangStyleTitle("命中播报", yushangPalette)
                        YushangVoiceToggleRow(
                            title: "命中时播报",
                            subtitle: "关闭则只在悬浮窗闪烁高亮",
                            isOn: $yushangSpeakOn,
                            palette: yushangPalette)
                            .onChange(of: yushangSpeakOn) {
                                YushangVoiceWatch.yushangSpeak = $0
                            }

                        TextEditor(text: $yushangTemplate)
                            .frame(height: 64)
                            .font(.system(size: 14))
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(yushangPalette.yushangPanel.opacity(0.6)))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(yushangPalette.yushangLine, lineWidth: 0.8))
                            .onChange(of: yushangTemplate) {
                                YushangVoiceWatch.yushangTemplate = $0
                            }
                        Text("可用占位符：{name} 精灵名、{tag} 词条、{distance} 距离（龙棋士为「就在眼前」）")
                            .font(.system(size: 11))
                            .foregroundColor(yushangPalette.yushangTextSecondary)

                        Button {
                            YushangVoiceEngine.shared.yushangPreview(
                                yushangTemplate
                                    .replacingOccurrences(of: "{name}", with: "恶魔狼")
                                    .replacingOccurrences(of: "{tag}", with: "（炫彩）")
                                    .replacingOccurrences(of: "{distance}", with: "56"))
                        } label: {
                            HStack {
                                Image(systemName: "speaker.wave.2")
                                Text("试听命中播报")
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangText)
                            .frame(maxWidth: .infinity)
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(LinearGradient(
                                        colors: [yushangPalette.yushangAccent.opacity(0.22),
                                                 yushangPalette.yushangPanel.opacity(0.7)],
                                        startPoint: .top,
                                        endPoint: .bottom))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(yushangPalette.yushangAccent.opacity(0.28),
                                                      lineWidth: 0.8))
                            )
                        }
                        .buttonStyle(YushangPressStyle())
                    }
                }

                Text("蹲点命中的播报优先级最高，会打断普通稀有播报；同一只不会重复播，离开再进可再次触发。")
                    .font(.system(size: 12))
                    .foregroundColor(yushangPalette.yushangTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

// MARK: - 通用卡片

private func yushangStyleCard<Content: View>(_ palette: YushangPalette,
                                             @ViewBuilder _ content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 10) { content() }
        .padding(14)
        .yushangGlassCard(cornerRadius: 18)
}

private func yushangStyleTitle(_ text: String, _ palette: YushangPalette) -> some View {
    YushangSectionLabel(yushangText: text, yushangPalette: palette)
}
