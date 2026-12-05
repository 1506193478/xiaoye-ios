import Foundation

// MARK: - 随机播报：槽位话术池 + 情绪阶梯

enum YushangVoiceSlot: String, CaseIterable, Identifiable {
    case opening, distance, desc, data, ending

    var id: String { rawValue }

    var yushangTitle: String {
        switch self {
        case .opening: return "开场"
        case .distance: return "距离"
        case .desc: return "描述"
        case .data: return "数据"
        case .ending: return "结尾"
        }
    }

    var yushangHint: String {
        switch self {
        case .opening: return "语气开场，逗号结尾。例：哇，"
        case .distance: return "可用 {distance}。例：就在{distance}m外"
        case .desc: return "可用 {tag} {name}。例：有只{tag}{name}"
        case .data: return "可用 {data}（按词条自动填体重/分贝）。例：{data}"
        case .ending: return "逗号开头更顺口。例：，快去抓呢。"
        }
    }
}

enum YushangVoiceRandomLevel: String, CaseIterable, Identifiable {
    case fixed, light, full

    var id: String { rawValue }

    var yushangTitle: String {
        switch self {
        case .fixed: return "固定"
        case .light: return "轻度"
        case .full: return "完全"
        }
    }

    var yushangSubtitle: String {
        switch self {
        case .fixed: return "只用自定义模板，情绪按距离"
        case .light: return "保留模板，情绪词随机"
        case .full: return "话术槽位自由组合，情绪随机"
        }
    }
}

enum YushangVoiceMood: Int {
    case calm = 0, excited = 1, surprised = 2
}

enum YushangVoiceRandomizer {

    private static let yushangDefaults = UserDefaults.standard

    // MARK: 内置话术池

    private static let yushangBuiltin: [YushangVoiceSlot: [String]] = [
        .opening: [
            "哇，", "注意啦，", "快看，", "发现目标，", "提示，"
        ],
        .distance: [
            "在{distance}m外", "就在附近{distance}m", "距离{distance}m", "前方约{distance}m"
        ],
        .desc: [
            "有只{tag}{name}", "出现了一只{tag}{name}", "{name}是只{tag}", "发现{tag}{name}"
        ],
        .data: [
            "{data}", "数据{data}", "（{data}）", "就是{data}"
        ],
        .ending: [
            "，快去抓呢。", "，别错过。", "哦。", "呢。", "，机会难得。", "！"
        ]
    ]

    private static let yushangMoodLines: [YushangVoiceMood: [String]] = [
        .calm: [
            "用自然清晰的中文播报", "用平稳的语气清楚播报",
            "用轻松的语气介绍", "用日常聊天的口吻播报"
        ],
        .excited: [
            "用兴奋急切的中文播报", "用激动的语气提醒",
            "用惊喜的语气快速播报", "用雀跃的声音喊出"
        ],
        .surprised: [
            "用惊喜激动的中文播报，像发现宝藏", "用难以置信的惊喜语气播报",
            "用极度兴奋的语气喊出来", "用发现稀世珍宝般的惊喜口吻播报"
        ]
    ]

    // MARK: 配置

    static var yushangEnabled: Bool {
        get { yushangDefaults.object(forKey: "yushang_voice_random_enabled") as? Bool ?? false }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_random_enabled") }
    }

    static var yushangLevel: YushangVoiceRandomLevel {
        get {
            let s = yushangDefaults.string(forKey: "yushang_voice_random_level") ?? ""
            return YushangVoiceRandomLevel(rawValue: s) ?? .full
        }
        set { yushangDefaults.set(newValue.rawValue, forKey: "yushang_voice_random_level") }
    }

    /// 用户编辑框里的原始多行文本
    static func yushangRawLines(_ slot: YushangVoiceSlot) -> String {
        yushangDefaults.string(forKey: "yushang_voice_slot_\(slot.rawValue)") ?? ""
    }

    static func yushangSetRawLines(_ text: String, for slot: YushangVoiceSlot) {
        yushangDefaults.set(text, forKey: "yushang_voice_slot_\(slot.rawValue)")
    }

    static func yushangResetLines(_ slot: YushangVoiceSlot) {
        yushangDefaults.removeObject(forKey: "yushang_voice_slot_\(slot.rawValue)")
    }

    /// 内置池 + 用户池合并（混合模式）；用户每行一句，空行忽略。
    static func yushangLines(_ slot: YushangVoiceSlot) -> [String] {
        let custom = yushangRawLines(slot)
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return (yushangBuiltin[slot] ?? []) + custom
    }

    static func yushangBuiltinLines(_ slot: YushangVoiceSlot) -> [String] {
        yushangBuiltin[slot] ?? []
    }

    // MARK: 随机抽取

    private static var yushangLastIndex: [String: Int] = [:]
    private static let yushangPickLock = NSLock()

    private static func yushangPick(_ lines: [String]) -> String {
        guard !lines.isEmpty else { return "" }
        yushangPickLock.lock()
        defer { yushangPickLock.unlock() }
        let key = lines[0]
        var idx = Int.random(in: 0..<lines.count)
        if lines.count > 1, yushangLastIndex[key] == idx {
            idx = (idx + 1 + Int.random(in: 0..<(lines.count - 1))) % lines.count
        }
        yushangLastIndex[key] = idx
        return lines[idx]
    }

    // MARK: 情绪阶梯

    static func yushangMood(_ kind: YushangVoiceKind) -> YushangVoiceMood {
        switch kind {
        case .shiny, .alternate: return .surprised
        case .bigSweet, .smallSweet, .bigRough, .smallRough: return .excited
        default: return .calm
        }
    }

    private static func yushangDistanceFlavor(_ distance: Double?) -> String {
        guard let d = distance else { return "" }
        if d < 80 { return "，语速稍快，语气警觉" }
        if d <= 300 { return "，语气轻快" }
        return "，语气舒缓"
    }

    /// 返回 nil 表示沿用引擎原有距离语气逻辑
    static func yushangInstructions(kind: YushangVoiceKind, distance: Double?) -> String? {
        guard yushangEnabled, yushangLevel != .fixed else { return nil }
        guard let pool = yushangMoodLines[yushangMood(kind)], !pool.isEmpty else { return nil }
        return yushangPick(pool) + yushangDistanceFlavor(distance)
    }

    // MARK: 文本随机（槽位组合）

    private static func yushangData(_ kind: YushangVoiceKind, weight: String, voice: String) -> String {
        switch kind {
        case .big, .small: return "体重\(weight)%"
        case .sweet, .rough: return "分贝\(voice)"
        case .bigSweet, .smallSweet, .bigRough, .smallRough: return "体重\(weight)%、分贝\(voice)"
        case .shiny, .alternate: return ""
        }
    }

    /// 返回 nil 表示沿用用户自定义单句模板
    static func yushangGenerate(kind: YushangVoiceKind,
                                name: String,
                                distance: String,
                                weight: String,
                                voice: String) -> String? {
        guard yushangEnabled, yushangLevel == .full else { return nil }
        var parts: [String] = [
            yushangPick(yushangLines(.opening)),
            yushangPick(yushangLines(.distance)),
            yushangPick(yushangLines(.desc))
        ]
        let data = yushangData(kind, weight: weight, voice: voice)
        if !data.isEmpty {
            parts.append(yushangPick(yushangLines(.data))
                .replacingOccurrences(of: "{data}", with: data))
        }
        parts.append(yushangPick(yushangLines(.ending)))

        return parts.joined()
            .replacingOccurrences(of: "{name}", with: name)
            .replacingOccurrences(of: "{distance}", with: distance)
            .replacingOccurrences(of: "{weight}", with: weight)
            .replacingOccurrences(of: "{voice}", with: voice)
            .replacingOccurrences(of: "{tag}", with: kind.yushangTitle)
    }

    /// 试听用：直接生成一句带示例数据的随机播报
    static func yushangDemo(_ kind: YushangVoiceKind) -> String {
        let demoVoice = (kind == .rough || kind == .bigRough || kind == .smallRough) ? "-100" : "+100"
        return yushangGenerate(kind: kind, name: "恶魔狼", distance: "56",
                               weight: "56", voice: demoVoice)
            ?? YushangVoiceSettings.yushangTemplate(kind)
                .replacingOccurrences(of: "{name}", with: "恶魔狼")
                .replacingOccurrences(of: "{distance}", with: "56")
                .replacingOccurrences(of: "{weight}", with: "56")
                .replacingOccurrences(of: "{voice}", with: demoVoice)
                .replacingOccurrences(of: "{tag}", with: kind.yushangTitle)
    }
}
