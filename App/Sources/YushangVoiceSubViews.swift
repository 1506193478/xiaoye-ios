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
    @State private var yushangPreviewText = "哇附近56m有只大块头婉转声恶魔狼体重有56%呢"
    @State private var yushangPresets = YushangVoiceSettings.yushangVoicePresets
    @State private var yushangNewLabel = ""
    @State private var yushangNewVoiceId = ""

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
                        yushangSectionTitle("音色 ID（点击切换，长按或点 ✕ 删除）")
                        HStack(spacing: 8) {
                            TextField("备注名（可选）", text: $yushangNewLabel)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 100)
                            TextField("voc_xxx", text: $yushangNewVoiceId)
                                .textFieldStyle(.roundedBorder)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                            Button {
                                YushangVoiceSettings.yushangAddVoicePreset(
                                    label: yushangNewLabel, voiceId: yushangNewVoiceId)
                                yushangPresets = YushangVoiceSettings.yushangVoicePresets
                                yushangNewLabel = ""
                                yushangNewVoiceId = ""
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(yushangPalette.yushangAccent)
                            }
                            .disabled(yushangNewVoiceId.trimmingCharacters(in: .whitespaces).isEmpty)
                        }

                        if yushangPresets.isEmpty {
                            Text("还没有音色，先填 Voice ID 添加；当前使用下方输入框里的 ID。")
                                .font(.system(size: 12))
                                .foregroundColor(yushangPalette.yushangTextSecondary)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(yushangPresets) { preset in
                                    HStack(spacing: 10) {
                                        Button {
                                            yushangVoiceId = preset.voiceId
                                            YushangVoiceSettings.yushangVoiceId = preset.voiceId
                                        } label: {
                                            HStack(spacing: 8) {
                                                Image(systemName: yushangVoiceId == preset.voiceId
                                                      ? "checkmark.circle.fill" : "circle")
                                                    .foregroundColor(yushangVoiceId == preset.voiceId
                                                                     ? yushangPalette.yushangAccent
                                                                     : yushangPalette.yushangTextSecondary)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(preset.label)
                                                        .font(.system(size: 14, weight: .medium))
                                                        .foregroundColor(yushangPalette.yushangText)
                                                    Text(preset.voiceId)
                                                        .font(.system(size: 11, design: .monospaced))
                                                        .foregroundColor(yushangPalette.yushangTextSecondary)
                                                        .lineLimit(1)
                                                }
                                            }
                                        }
                                        .buttonStyle(.plain)
                                        Spacer()
                                        Button {
                                            YushangVoiceSettings.yushangRemoveVoicePreset(preset)
                                            yushangPresets = YushangVoiceSettings.yushangVoicePresets
                                            if yushangVoiceId == preset.voiceId {
                                                yushangVoiceId = ""
                                                YushangVoiceSettings.yushangVoiceId = ""
                                            }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(yushangPalette.yushangTextSecondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(yushangVoiceId == preset.voiceId
                                                  ? yushangPalette.yushangAccent.opacity(0.12)
                                                  : yushangPalette.yushangPanel)
                                    )
                                }
                            }
                        }

                        TextField("当前 Voice ID（voc_xxx）", text: $yushangVoiceId)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .onChange(of: yushangVoiceId) { YushangVoiceSettings.yushangVoiceId = $0 }
                    }
                }

                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangSectionTitle("试听")
                        TextEditor(text: $yushangPreviewText)
                            .frame(height: 70)
                            .font(.system(size: 14))
                            .overlay(RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(yushangPalette.yushangLine, lineWidth: 1))
                        Button {
                            yushangTesting = true
                            YushangVoiceEngine.shared.yushangPreview(
                                yushangPreviewText.isEmpty ? "试听" : yushangPreviewText)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { yushangTesting = false }
                        } label: {
                            HStack {
                                Image(systemName: yushangTesting ? "waveform" : "speaker.wave.2")
                                Text(yushangTesting ? "正在试听…" : "试听自定义文字")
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
                        yushangSectionTitle("A/B 音色对比（同一句依次朗读，挑最顺耳的）")
                        Button {
                            let voices = YushangVoiceSettings.yushangVoicePresets.map { $0.voiceId }
                            YushangVoiceEngine.shared.yushangCompare(
                                voices: voices,
                                text: yushangPreviewText.isEmpty ? "附近发现稀有精灵，快去抓呢" : yushangPreviewText)
                        } label: {
                            HStack {
                                Image(systemName: "waveform.and.magnifyingglass")
                                Text("依次朗读全部 \(YushangVoiceSettings.yushangVoicePresets.count) 个音色")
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
                        Text("按上方音色列表顺序逐个播放，句子前会带「音色N」编号。")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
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
        .onAppear {
            yushangPresets = YushangVoiceSettings.yushangVoicePresets
            yushangVoiceId = YushangVoiceSettings.yushangVoiceId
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
                        YushangVoiceRandomizer.yushangDemo(kind))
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

// MARK: - 随机播报

struct YushangVoiceRandomView: View {
    @StateObject private var theme = YushangTheme.shared
    @State private var yushangEnabled = YushangVoiceRandomizer.yushangEnabled
    @State private var yushangLevel = YushangVoiceRandomizer.yushangLevel
    @State private var yushangTesting = false

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    private let yushangDemoKinds: [YushangVoiceKind] = [.big, .bigSweet, .shiny, .alternate]

    var body: some View {
        YushangVoiceSubPage(title: "随机播报") {
            VStack(alignment: .leading, spacing: 14) {
                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: $yushangEnabled) {
                            Text("随机播报")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(yushangPalette.yushangText)
                        }
                        .tint(yushangPalette.yushangAccent)
                        .onChange(of: yushangEnabled) { YushangVoiceRandomizer.yushangEnabled = $0 }

                        Text("开启后不再固定念同一句，话术按槽位自由组合，语气按稀有度自动分层。")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)

                        Picker("随机强度", selection: $yushangLevel) {
                            ForEach(YushangVoiceRandomLevel.allCases) { level in
                                Text(level.yushangTitle).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: yushangLevel) { YushangVoiceRandomizer.yushangLevel = $0 }

                        Text(yushangLevel.yushangSubtitle)
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                }

                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangSectionTitle("话术槽位（每行一句，留空则用内置池）")
                        ForEach(YushangVoiceSlot.allCases) { slot in
                            YushangVoiceSlotRow(slot: slot, palette: yushangPalette)
                        }
                    }
                }

                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangSectionTitle("情绪阶梯（自动按稀有度）")
                        HStack(spacing: 8) {
                            yushangMoodChip("普通", color: .green, text: "自然陈述")
                            yushangMoodChip("双牌", color: .orange, text: "兴奋急切")
                            yushangMoodChip("炫彩/异色", color: .pink, text: "惊喜尖叫")
                        }
                        Text("再叠加距离：<80m 语速加快，80–300m 轻快，>300m 舒缓。")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                }

                yushangCard {
                    VStack(alignment: .leading, spacing: 10) {
                        yushangSectionTitle("连播试听（随机 5 句，检验效果）")
                        Button {
                            yushangTesting = true
                            for i in 0..<5 {
                                let kind = yushangDemoKinds[i % yushangDemoKinds.count]
                                let text = YushangVoiceRandomizer.yushangDemo(kind)
                                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.35) {
                                    YushangVoiceEngine.shared.yushangPreview(text)
                                }
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { yushangTesting = false }
                        } label: {
                            HStack {
                                Image(systemName: yushangTesting ? "waveform" : "shuffle")
                                Text(yushangTesting ? "连播中…" : "连播 5 句")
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
                        .disabled(yushangTesting)
                        Text("连播按当前随机强度生成；固定模式下按词条模板逐句播放。")
                            .font(.system(size: 12))
                            .foregroundColor(yushangPalette.yushangTextSecondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func yushangMoodChip(_ title: String, color: Color, text: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(color)
            Text(text)
                .font(.system(size: 11))
                .foregroundColor(yushangPalette.yushangTextSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(yushangPalette.yushangPanel))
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

struct YushangVoiceSlotRow: View {
    let slot: YushangVoiceSlot
    let palette: YushangPalette

    @State private var yushangText = ""

    init(slot: YushangVoiceSlot, palette: YushangPalette) {
        self.slot = slot
        self.palette = palette
        _yushangText = State(initialValue: YushangVoiceRandomizer.yushangRawLines(slot))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(slot.yushangTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(palette.yushangText)
                Spacer()
                Button("恢复默认") {
                    YushangVoiceRandomizer.yushangResetLines(slot)
                    yushangText = ""
                }
                .font(.system(size: 12))
                .foregroundColor(palette.yushangAccent)
            }
            TextEditor(text: $yushangText)
                .frame(minHeight: 64)
                .font(.system(size: 13))
                .onChange(of: yushangText) { YushangVoiceRandomizer.yushangSetRawLines($0, for: slot) }
            Text(slot.yushangHint)
                .font(.system(size: 11))
                .foregroundColor(palette.yushangTextSecondary)
            Text("内置池 \(YushangVoiceRandomizer.yushangBuiltinLines(slot).count) 句 + 自定义 \(yushangText.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count) 句")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(palette.yushangTextSecondary)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(palette.yushangPanel))
        .onAppear { yushangText = YushangVoiceRandomizer.yushangRawLines(slot) }
    }
}

// MARK: - 进战斗播报

struct YushangVoiceBattleView: View {
    @StateObject private var theme = YushangTheme.shared
    @State private var yushangEnabled = YushangVoiceSettings.yushangBattleEnabled
    @State private var yushangTemplate = YushangVoiceSettings.yushangBattleTemplate

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        YushangVoiceSubPage(title: "进战斗播报") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: $yushangEnabled) {
                    HStack {
                        Text("进战斗播报性格")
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

                Text("进入战斗后播报性格；有稀有牌子会一起读出。野外精灵默认读不出性格，会自动跳过。")
                    .font(.system(size: 12))
                    .foregroundColor(yushangPalette.yushangTextSecondary)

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
