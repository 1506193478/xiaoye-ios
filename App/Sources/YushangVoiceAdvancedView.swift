import SwiftUI

// MARK: - 高级增强：聚合播报 / 离场重播 / 稀有锁定卡 / 词条颜色分级

struct YushangVoiceAdvancedView: View {
    @StateObject private var theme = YushangTheme.shared

    @State private var yushangAggregate = YushangVoiceSettings.yushangAggregate
    @State private var yushangWindow = YushangVoiceSettings.yushangAggregateWindow
    @State private var yushangReplay = YushangVoiceSettings.yushangReplayOnReturn
    @State private var yushangLock = YushangFloatSettings.yushangLockCard
    @State private var yushangTier = YushangFloatSettings.yushangTierColor

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        YushangVoiceSubPage(title: "高级增强") {
            VStack(alignment: .leading, spacing: 14) {
                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangSectionTitle("省额度")
                        Toggle(isOn: $yushangAggregate) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("聚合播报")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(yushangPalette.yushangText)
                                Text("窗口内多只稀有合并成一句，只调用一次 API")
                                    .font(.system(size: 12))
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                            }
                        }
                        .tint(yushangPalette.yushangAccent)
                        .onChange(of: yushangAggregate) { YushangVoiceSettings.yushangAggregate = $0 }

                        if yushangAggregate {
                            HStack {
                                Text("聚合窗口").font(.system(size: 14))
                                    .foregroundColor(yushangPalette.yushangText)
                                Spacer()
                                Text("\(Int(yushangWindow))s")
                                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                    .foregroundColor(yushangPalette.yushangAccent)
                            }
                            Slider(value: $yushangWindow, in: 1...10, step: 1)
                                .tint(yushangPalette.yushangAccent)
                                .onChange(of: yushangWindow) { YushangVoiceSettings.yushangAggregateWindow = $0 }
                        }

                        Divider().background(yushangPalette.yushangLine)
                        Toggle(isOn: $yushangReplay) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("离场重播")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(yushangPalette.yushangText)
                                Text("关闭后同一只精灵离开再进不再播报，进一步省额度")
                                    .font(.system(size: 12))
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                            }
                        }
                        .tint(yushangPalette.yushangAccent)
                        .onChange(of: yushangReplay) { YushangVoiceSettings.yushangReplayOnReturn = $0 }
                    }
                }

                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangSectionTitle("悬浮窗显示")
                        Toggle(isOn: $yushangLock) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("稀有锁定卡")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(yushangPalette.yushangText)
                                Text("炫彩/异色/双牌置顶常驻 + 脉冲描边，避免一闪而过")
                                    .font(.system(size: 12))
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                            }
                        }
                        .tint(yushangPalette.yushangAccent)
                        .onChange(of: yushangLock) { YushangFloatSettings.yushangLockCard = $0 }

                        Divider().background(yushangPalette.yushangLine)
                        Toggle(isOn: $yushangTier) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("词条颜色分级")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(yushangPalette.yushangText)
                                Text("普通白 / 双牌金 / 炫彩紫，一眼分辨稀有度")
                                    .font(.system(size: 12))
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                            }
                        }
                        .tint(yushangPalette.yushangAccent)
                        .onChange(of: yushangTier) { YushangFloatSettings.yushangTierColor = $0 }
                    }
                }

                yushangCard {
                    VStack(alignment: .leading, spacing: 8) {
                        yushangSectionTitle("说明")
                        Text("聚合播报会把检测到的多只稀有合并朗读，最多念前 3 只名称，其余报数量。离场重播关闭后，同一只精灵整个会话只播一次。稀有锁定卡只影响悬浮窗显示，不改变语音触发。")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func yushangCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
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
