import SwiftUI

// MARK: - 基础与音色

struct YushangVoiceBasicView: View {
    @StateObject private var theme = YushangTheme.shared
    @State private var yushangApiKey = YushangVoiceSettings.yushangApiKey
    @State private var yushangVoiceId = YushangVoiceSettings.yushangVoiceId
    @State private var yushangModelId = YushangVoiceSettings.yushangModelId
    @State private var yushangVolume = YushangVoiceSettings.yushangVolume
    @State private var yushangCooldown = Double(YushangVoiceSettings.yushangCooldown)
    @State private var yushangTesting = false

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        YushangVoiceSubPage(title: "基础与音色") {
            VStack(alignment: .leading, spacing: 14) {
                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangSectionTitle("BreezeBlue 凭据")
                        SecureField("API Key（xi-api-key）", text: $yushangApiKey)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .onChange(of: yushangApiKey) { YushangVoiceSettings.yushangApiKey = $0 }
                        TextField("Voice ID（voc_xxx）", text: $yushangVoiceId)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .onChange(of: yushangVoiceId) { YushangVoiceSettings.yushangVoiceId = $0 }
                        TextField("模型 ID", text: $yushangModelId)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .onChange(of: yushangModelId) { YushangVoiceSettings.yushangModelId = $0 }
                        Text("Key 只保存在本机 UserDefaults；model 默认 breeze-tts-2。")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                }

                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangSectionTitle("试听")
                        Button {
                            yushangTesting = true
                            YushangVoiceEngine.shared.yushangPreview("哇附近56m有只大块头婉转声恶魔狼体重有56kg呢")
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { yushangTesting = false }
                        } label: {
                            HStack {
                                Image(systemName: yushangTesting ? "waveform" : "speaker.wave.2")
                                Text(yushangTesting ? "正在试听…" : "试听当前音色")
                            }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangText)
                            .frame(maxWidth: .infinity)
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

                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangSectionTitle("音量与冷却")
                        HStack {
                            Text("播报音量")
                                .font(.system(size: 15))
                                .foregroundColor(yushangPalette.yushangText)
                            Spacer()
                            Text("\(Int(yushangVolume * 100))%")
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundColor(yushangPalette.yushangAccent)
                        }
                        Slider(value: $yushangVolume, in: 0...1, step: 0.05)
                            .tint(yushangPalette.yushangAccent)
                            .onChange(of: yushangVolume) { YushangVoiceSettings.yushangVolume = $0 }

                        HStack {
                            Text("重复播报冷却")
                                .font(.system(size: 15))
                                .foregroundColor(yushangPalette.yushangText)
                            Spacer()
                            Text("\(Int(yushangCooldown))s")
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundColor(yushangPalette.yushangAccent)
                        }
                        Slider(value: $yushangCooldown, in: 0...60, step: 1)
                            .tint(yushangPalette.yushangAccent)
                            .onChange(of: yushangCooldown) { YushangVoiceSettings.yushangCooldown = $0 }
                        Text("同一只精灵在冷却时间内只播报一次；插队的高优先级同样受冷却约束。")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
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

// MARK: - 播报词条

struct YushangVoicePresetsView: View {
    @StateObject private var theme = YushangTheme.shared

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        YushangVoiceSubPage(title: "播报词条") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(YushangVoiceKind.allCases) { kind in
                    YushangVoicePresetRow(kind: kind, palette: yushangPalette)
                }
            }
        }
    }
}

struct YushangVoicePresetRow: View {
    let kind: YushangVoiceKind
    let palette: YushangPalette

    @State private var yushangEnabled: Bool
    @State private var yushangTemplate: String

    init(kind: YushangVoiceKind, palette: YushangPalette) {
        self.kind = kind
        self.palette = palette
        _yushangEnabled = State(initialValue: YushangVoiceSettings.yushangKindEnabled(kind))
        _yushangTemplate = State(initialValue: YushangVoiceSettings.yushangTemplate(kind))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $yushangEnabled) {
                HStack {
                    Text(kind.yushangTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(palette.yushangText)
                    if kind.yushangPriority >= 2 {
                        Text("插队")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(palette.yushangAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.yushangPanelAlt))
                    }
                }
            }
            .tint(palette.yushangAccent)
            .onChange(of: yushangEnabled) { YushangVoiceSettings.yushangSetKindEnabled($0, for: kind) }

            TextEditor(text: $yushangTemplate)
                .frame(minHeight: 70)
                .font(.system(size: 14))
                .onChange(of: yushangTemplate) { YushangVoiceSettings.yushangSetTemplate($0, for: kind) }

            HStack {
                Text("{name} {distance} {weight} {voice} {tag}")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(palette.yushangTextSecondary)
                Spacer()
                Button("试听") {
                    YushangVoiceEngine.shared.yushangPreview(
                        YushangVoiceSettings.yushangTemplate(kind)
                            .replacingOccurrences(of: "{name}", with: "恶魔狼")
                            .replacingOccurrences(of: "{distance}", with: "56")
                            .replacingOccurrences(of: "{weight}", with: "56")
                            .replacingOccurrences(of: "{voice}", with: "100")
                            .replacingOccurrences(of: "{tag}", with: kind.yushangTitle)
                    )
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(palette.yushangAccent)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(palette.yushangGlass)
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(palette.yushangLine, lineWidth: 1))
        )
    }
}

// MARK: - 龙棋士

struct YushangVoiceBattleView: View {
    @StateObject private var theme = YushangTheme.shared
    @State private var yushangEnabled = YushangVoiceSettings.yushangBattleEnabled
    @State private var yushangTemplate = YushangVoiceSettings.yushangBattleTemplate

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        YushangVoiceSubPage(title: "龙棋士") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $yushangEnabled) {
                    HStack {
                        Text("龙棋士")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangText)
                        Text("插队")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(yushangPalette.yushangAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(yushangPalette.yushangPanelAlt))
                    }
                }
                .tint(yushangPalette.yushangAccent)
                .onChange(of: yushangEnabled) { YushangVoiceSettings.yushangBattleEnabled = $0 }

                TextEditor(text: $yushangTemplate)
                    .frame(minHeight: 90)
                    .font(.system(size: 14))
                    .onChange(of: yushangTemplate) { YushangVoiceSettings.yushangBattleTemplate = $0 }

                HStack {
                    Text("{name} {nature} {badges}")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                    Spacer()
                    Button("试听") {
                        YushangVoiceEngine.shared.yushangPreview(
                            YushangVoiceSettings.yushangBattleTemplate
                                .replacingOccurrences(of: "{name}", with: "恶魔狼")
                                .replacingOccurrences(of: "{nature}", with: "开朗")
                                .replacingOccurrences(of: "{badges}", with: "，牌子大块头、婉转声")
                        )
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(yushangPalette.yushangAccent)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(yushangPalette.yushangGlass)
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
            )
        }
    }
}

// MARK: - 播报历史

struct YushangVoiceHistoryView: View {
    @StateObject private var theme = YushangTheme.shared
    @State private var yushangHistory = YushangVoiceSettings.yushangHistory

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    private static let yushangTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        YushangVoiceSubPage(title: "播报历史") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("最近 \(yushangHistory.count) 条")
                        .font(.system(size: 12))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                    Spacer()
                    Button("清空") {
                        YushangVoiceSettings.yushangClearHistory()
                        yushangHistory = []
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(yushangPalette.yushangAccent)
                }

                if yushangHistory.isEmpty {
                    Text("暂无播报记录")
                        .font(.system(size: 14))
                        .foregroundColor(yushangPalette.yushangTextSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else {
                    ForEach(yushangHistory) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.kind)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(yushangPalette.yushangAccent)
                                Spacer()
                                Text(Self.yushangTimeFormatter.string(from: item.date))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(yushangPalette.yushangTextSecondary)
                            }
                            Text(item.text)
                                .font(.system(size: 14))
                                .foregroundColor(yushangPalette.yushangText)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(item.status)
                                .font(.system(size: 11))
                                .foregroundColor(yushangPalette.yushangTextSecondary)
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(paletteSafe)
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                        )
                    }
                }
            }
        }
    }

    private var paletteSafe: Color {
        yushangPalette.yushangPanel
    }
}
