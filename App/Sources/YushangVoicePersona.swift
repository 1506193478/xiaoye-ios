import Foundation

/// 播报人格：在随机话术 / 距离语气之上再叠一层「说话的人是谁」。
/// 只影响 TTS 的 instructions，不改播报文本，因此不额外消耗额度。
enum YushangVoicePersona: String, CaseIterable, Identifiable {
    case narrator, teammate, assistant, anchor, genki, steady

    var id: String { rawValue }

    var yushangTitle: String {
        switch self {
        case .narrator: return "旁白"
        case .teammate: return "队友"
        case .assistant: return "助手"
        case .anchor: return "播报员"
        case .genki: return "元气少女"
        case .steady: return "沉稳大叔"
        }
    }

    var yushangSubtitle: String {
        switch self {
        case .narrator: return "冷静旁观，像纪录片旁白"
        case .teammate: return "一起蹲点的同伴，口语、带点催促"
        case .assistant: return "礼貌利落，像语音助手"
        case .anchor: return "新闻播报腔，字正腔圆"
        case .genki: return "活泼跳跃，尾音上扬"
        case .steady: return "低沉稳重，不慌不忙"
        }
    }

    /// 叠在情绪/距离语气前面的口吻描述
    var yushangInstruction: String {
        switch self {
        case .narrator: return "用纪录片旁白的口吻，冷静、克制、有画面感"
        case .teammate: return "用一起蹲点的队友口吻，口语化、亲近、带点催促"
        case .assistant: return "用智能语音助手的口吻，礼貌、利落、吐字清晰"
        case .anchor: return "用新闻播报员的口吻，字正腔圆、节奏稳健"
        case .genki: return "用元气少女的口吻，活泼、跳跃、尾音上扬"
        case .steady: return "用沉稳大叔的口吻，低沉、稳重、不慌不忙"
        }
    }
}

extension YushangVoiceSettings {

    static var yushangPersonaEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "yushang_voice_persona_enabled") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "yushang_voice_persona_enabled") }
    }

    static var yushangPersona: YushangVoicePersona {
        get {
            let s = UserDefaults.standard.string(forKey: "yushang_voice_persona") ?? ""
            return YushangVoicePersona(rawValue: s) ?? .teammate
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "yushang_voice_persona") }
    }
}
