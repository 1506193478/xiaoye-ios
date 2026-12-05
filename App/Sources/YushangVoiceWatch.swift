import Foundation

/// 蹲点目标：填想蹲的精灵名 + 想获得的词条/属性。
/// 野外行与龙棋士战斗共用一套匹配；命中后悬浮窗闪烁，可选高优先级播报。
enum YushangVoiceWatch {

    private static let yushangDefaults = UserDefaults.standard

    static var yushangEnabled: Bool {
        get { yushangDefaults.object(forKey: "yushang_voice_watch_enabled") as? Bool ?? false }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_watch_enabled") }
    }

    static var yushangNames: String {
        get { yushangDefaults.string(forKey: "yushang_voice_watch_names") ?? "" }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_watch_names") }
    }

    static var yushangTags: String {
        get { yushangDefaults.string(forKey: "yushang_voice_watch_tags") ?? "" }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_watch_tags") }
    }

    /// 命中后是否播报；关闭则只闪烁高亮
    static var yushangSpeak: Bool {
        get { yushangDefaults.object(forKey: "yushang_voice_watch_speak") as? Bool ?? true }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_watch_speak") }
    }

    static var yushangTemplate: String {
        get {
            let s = yushangDefaults.string(forKey: "yushang_voice_watch_template") ?? ""
            return s.isEmpty ? "目标出现！{name}{tag}，距离{distance}m，快去抓" : s
        }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_watch_template") }
    }

    // MARK: 解析

    private static func yushangTokens(_ raw: String) -> [String] {
        raw.replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "、", with: ",")
            .replacingOccurrences(of: "；", with: ",")
            .replacingOccurrences(of: "。", with: ",")
            .replacingOccurrences(of: "\n", with: ",")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static var yushangNameTokens: [String] { yushangTokens(yushangNames) }
    static var yushangTagTokens: [String] { yushangTokens(yushangTags) }

    static var yushangHasTargets: Bool {
        !yushangNameTokens.isEmpty || !yushangTagTokens.isEmpty
    }

    // MARK: 匹配

    /// 野外行：名称与词条都填时需同时命中；只填一边则按那一边匹配。
    static func yushangMatches(_ row: FloatData.Row) -> Bool {
        guard yushangEnabled, row.stale != true else { return false }
        let names = yushangNameTokens
        let tags = yushangTagTokens
        guard !names.isEmpty || !tags.isEmpty else { return false }

        let name = row.name ?? row.key ?? ""
        let nameHit = names.isEmpty || names.contains { name.localizedCaseInsensitiveContains($0) }
        guard nameHit else { return false }
        guard !tags.isEmpty else { return true }

        let labelText = (row.kindLabels ?? []).joined(separator: " ")
        let voiceText = [row.yushangVoiceText, row.yushangVoiceShort,
                         row.yushangSizeTag, row.yushangVoiceTag]
            .compactMap { $0 }.joined(separator: " ")
        let haystack = labelText + " " + voiceText
        return tags.contains { haystack.localizedCaseInsensitiveContains($0) }
    }

    /// 龙棋士/野外战斗：名称 + 牌子/性格。
    static func yushangMatches(_ battle: FloatData.Battle) -> Bool {
        guard yushangEnabled else { return false }
        let names = yushangNameTokens
        let tags = yushangTagTokens
        guard !names.isEmpty || !tags.isEmpty else { return false }

        let name = battle.name ?? ""
        let nameHit = names.isEmpty || names.contains { name.localizedCaseInsensitiveContains($0) }
        guard nameHit else { return false }
        guard !tags.isEmpty else { return true }

        let haystack = ((battle.medals ?? []) + [battle.yushangNatureText ?? ""])
            .joined(separator: " ")
        return tags.contains { haystack.localizedCaseInsensitiveContains($0) }
    }

    // MARK: 文案

    static func yushangText(_ row: FloatData.Row) -> String {
        let name = row.name ?? row.key ?? "精灵"
        let distance = row.distanceM.map { String(Int($0.rounded())) } ?? "?"
        let tag = (row.kindLabels ?? []).first ?? ""
        return yushangTemplate
            .replacingOccurrences(of: "{name}", with: name)
            .replacingOccurrences(of: "{distance}", with: distance)
            .replacingOccurrences(of: "{tag}", with: tag.isEmpty ? "" : "（\(tag)）")
    }

    static func yushangText(_ battle: FloatData.Battle) -> String {
        let name = battle.name ?? "精灵"
        let tag = (battle.medals ?? []).first ?? battle.yushangNatureText ?? ""
        return yushangTemplate
            .replacingOccurrences(of: "距离{distance}m", with: "就在眼前")
            .replacingOccurrences(of: "{name}", with: name)
            .replacingOccurrences(of: "{distance}", with: "0")
            .replacingOccurrences(of: "{tag}", with: tag.isEmpty ? "" : "（\(tag)）")
    }
}
