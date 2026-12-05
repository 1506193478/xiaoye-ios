import Foundation
import AVFoundation

// MARK: - 语音播报配置（UserDefaults 持久化，键名保留 yushang 词根）

enum YushangVoiceKind: String, CaseIterable, Identifiable {
    case big, small, sweet, rough, bigSweet, smallSweet, bigRough, smallRough, shiny, alternate

    var id: String { rawValue }

    var yushangTitle: String {
        switch self {
        case .big: return "大块头"
        case .small: return "小不点"
        case .sweet: return "婉转声"
        case .rough: return "粗嗓门"
        case .bigSweet: return "大婉"
        case .smallSweet: return "小婉"
        case .bigRough: return "大粗"
        case .smallRough: return "小粗"
        case .shiny: return "炫彩"
        case .alternate: return "异色"
        }
    }

    var yushangDefaultTemplate: String {
        switch self {
        case .big: return "哇附近{distance}m有只大块头{name}体重有{weight}%呢"
        case .small: return "哇附近{distance}m有只小不点{name}体重有{weight}%呢"
        case .sweet: return "哇附近{distance}m有只婉转声{name}分贝{voice}呢"
        case .rough: return "哇附近{distance}m有只粗嗓门{name}分贝{voice}呢"
        case .bigSweet: return "哇附近{distance}m有只大婉{name}体重{weight}%分贝{voice}呢"
        case .smallSweet: return "哇附近{distance}m有只小婉{name}体重{weight}%分贝{voice}呢"
        case .bigRough: return "哇附近{distance}m有只大粗{name}体重{weight}%分贝{voice}呢"
        case .smallRough: return "哇附近{distance}m有只小粗{name}体重{weight}%分贝{voice}呢"
        case .shiny: return "哇附近{distance}m有只炫彩{name}快来抓呢"
        case .alternate: return "哇附近{distance}m有只异色{name}快来抓呢"
        }
    }

    /// 播报优先级：炫彩/异色/双牌最高，可打断；单牌普通。
    var yushangPriority: Int {
        switch self {
        case .shiny, .alternate, .bigSweet, .smallSweet, .bigRough, .smallRough: return 2
        default: return 1
        }
    }
}

enum YushangVoiceSettings {

    private static let yushangDefaults = UserDefaults.standard

    static var yushangEnabled: Bool {
        get { yushangDefaults.object(forKey: "yushang_voice_enabled") as? Bool ?? false }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_enabled") }
    }

    static var yushangApiKey: String {
        get { yushangDefaults.string(forKey: "yushang_voice_api_key") ?? "" }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_api_key") }
    }

    static var yushangVoiceId: String {
        get { yushangDefaults.string(forKey: "yushang_voice_id") ?? "" }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_id") }
    }

    /// 多音色 ID 列表（用户可添加/切换；项带备注名）
    struct YushangVoicePreset: Codable, Identifiable, Hashable {
        var id: UUID = UUID()
        var label: String
        var voiceId: String
    }

    static var yushangVoicePresets: [YushangVoicePreset] {
        get {
            guard let data = yushangDefaults.data(forKey: "yushang_voice_presets"),
                  let list = try? JSONDecoder().decode([YushangVoicePreset].self, from: data) else { return [] }
            return list
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            yushangDefaults.set(data, forKey: "yushang_voice_presets")
        }
    }

    static func yushangAddVoicePreset(label: String, voiceId: String) {
        var list = yushangVoicePresets
        let cleanId = voiceId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        if let idx = list.firstIndex(where: { $0.voiceId == cleanId }) {
            list[idx].label = label.isEmpty ? list[idx].label : label
        } else {
            list.append(YushangVoicePreset(label: label.isEmpty ? cleanId : label, voiceId: cleanId))
        }
        yushangVoicePresets = list
    }

    static func yushangRemoveVoicePreset(_ preset: YushangVoicePreset) {
        var list = yushangVoicePresets
        list.removeAll { $0.id == preset.id }
        yushangVoicePresets = list
    }

    static var yushangModelId: String {
        get { yushangDefaults.string(forKey: "yushang_voice_model") ?? "breeze-tts-2" }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_model") }
    }

    static var yushangVolume: Float {
        get {
            let v = yushangDefaults.float(forKey: "yushang_voice_volume")
            return v <= 0 ? 1.0 : v
        }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_volume") }
    }

    static var yushangCooldown: TimeInterval {
        get {
            let v = yushangDefaults.double(forKey: "yushang_voice_cooldown")
            return v <= 0 ? 10 : v
        }
        set { yushangDefaults.set(Self.yushangClampedCooldown(newValue), forKey: "yushang_voice_cooldown") }
    }

    private static func yushangClampedCooldown(_ v: TimeInterval) -> TimeInterval { max(0, min(120, v)) }

    /// 聚合播报：窗口内多只新稀有合并为一次朗读，省 API 额度
    static var yushangAggregate: Bool {
        get { yushangDefaults.object(forKey: "yushang_voice_aggregate") as? Bool ?? false }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_aggregate") }
    }

    /// 聚合窗口秒数
    static var yushangAggregateWindow: TimeInterval {
        get {
            let v = yushangDefaults.double(forKey: "yushang_voice_aggregate_window")
            return v <= 0 ? 3 : min(10, max(1, v))
        }
        set { yushangDefaults.set(min(10, max(1, newValue)), forKey: "yushang_voice_aggregate_window") }
    }

    /// 离场重播开关：开启后同精灵离开再进不再播报
    static var yushangReplayOnReturn: Bool {
        get { yushangDefaults.object(forKey: "yushang_voice_replay") as? Bool ?? true }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_replay") }
    }

    /// 进战斗播报（性格 + 稀有牌子）
    static var yushangBattleEnabled: Bool {
        get { yushangDefaults.object(forKey: "yushang_voice_battle") as? Bool ?? false }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_battle") }
    }

    static var yushangBattleTemplate: String {
        get {
            let s = yushangDefaults.string(forKey: "yushang_voice_battle_template") ?? ""
            return s.isEmpty ? "进入战斗{name}，性格{nature}{badges}" : s
        }
        set { yushangDefaults.set(newValue, forKey: "yushang_voice_battle_template") }
    }

    static func yushangKindEnabled(_ kind: YushangVoiceKind) -> Bool {
        yushangDefaults.object(forKey: "yushang_voice_kind_\(kind.rawValue)") as? Bool ?? true
    }

    static func yushangSetKindEnabled(_ enabled: Bool, for kind: YushangVoiceKind) {
        yushangDefaults.set(enabled, forKey: "yushang_voice_kind_\(kind.rawValue)")
    }

    static func yushangTemplate(_ kind: YushangVoiceKind) -> String {
        let s = yushangDefaults.string(forKey: "yushang_voice_tpl_\(kind.rawValue)") ?? ""
        return s.isEmpty ? kind.yushangDefaultTemplate : s
    }

    static func yushangSetTemplate(_ text: String, for kind: YushangVoiceKind) {
        yushangDefaults.set(text, forKey: "yushang_voice_tpl_\(kind.rawValue)")
    }

    static var yushangHistory: [YushangVoiceHistoryItem] {
        get {
            guard let data = yushangDefaults.data(forKey: "yushang_voice_history") else { return [] }
            return (try? JSONDecoder().decode([YushangVoiceHistoryItem].self, from: data)) ?? []
        }
        set {
            let capped = Array(newValue.prefix(60))
            guard let data = try? JSONEncoder().encode(capped) else { return }
            yushangDefaults.set(data, forKey: "yushang_voice_history")
        }
    }

    static func yushangAppendHistory(_ item: YushangVoiceHistoryItem) {
        var h = yushangHistory
        h.insert(item, at: 0)
        yushangHistory = h
    }

    static func yushangClearHistory() {
        yushangDefaults.removeObject(forKey: "yushang_voice_history")
    }
}

struct YushangVoiceHistoryItem: Codable, Identifiable {
    var id: UUID = UUID()
    var date: Date = Date()
    var name: String
    var kind: String
    var text: String
    var status: String
}

// MARK: - 播报任务

struct YushangVoiceJob {
    var text: String
    var kind: YushangVoiceKind
    var distance: Double?
    var token: String
    /// 战斗播报等场景强制最高优先级（插队）
    var yushangPriorityOverride: Int? = nil
    /// 指定音色 ID（A/B 对比时逐个音色播放），为空则用当前默认音色
    var yushangVoiceId: String? = nil
    /// 覆盖音效层级（蹲点命中/战斗用 3）；为空则按词条稀有度取
    var yushangSfxTier: Int? = nil
    /// 试听/对比不播提示音，避免连续噪声
    var yushangNoSFX: Bool = false
    /// 网络类失败自动重试次数（只重试一次，避免长时间占住队列）
    var yushangRetry: Int = 0
    var id: UUID = UUID()
}

// MARK: - 播报引擎：BreezeBlue + 本地兜底 + 串行队列 + 优先级插队

final class YushangVoiceEngine: NSObject, AVAudioPlayerDelegate {

    static let shared = YushangVoiceEngine()

    private let yushangSynth = AVSpeechSynthesizer()
    private var yushangPlayer: AVAudioPlayer?
    private var yushangQueue: [YushangVoiceJob] = []
    private var yushangPlaying = false
    /// 被高优先级抢占的当前播报，等新播报结束后恢复
    private var yushangPlayingJob: YushangVoiceJob?
    private var yushangSuspendedJob: YushangVoiceJob?
    /// 当前系统合成语句，用对象身份判定 delegate 是否属于已废弃播报
    private var yushangCurrentUtterance: AVSpeechUtterance?
    /// 播放代次：高优先级打断后让在途网络回调失效，避免旧播报复活
    private var yushangGeneration: UInt64 = 0
    private var yushangLastByToken: [String: Date] = [:]
    private var yushangCache: [String: URL] = [:]
    private let yushangCacheLock = NSLock()
    private let yushangURLSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        // 隧道内首包建立较慢，3 秒会误判超时直接掉到人机音
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 30
        cfg.waitsForConnectivity = true
        return URLSession(configuration: cfg)
    }()

    private override init() {
        super.init()
        yushangSynth.delegate = self
    }

    /// 播放前激活音频会话（App 内试听时游戏会话未必处于激活态）
    private func yushangActivateSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default,
                                                         options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true, options: [])
    }

    /// 稀有/战斗事件入口；重复 token 在冷却期内只播一次。
    func yushangSpeak(_ job: YushangVoiceJob) {
        yushangEnqueue(job, force: false)
    }

    /// 关闭悬浮窗/停止采集时调用：停掉当前播报，清空队列与冷却记录。
    func yushangReset() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.yushangQueue.removeAll(keepingCapacity: true)
            self.yushangLastByToken.removeAll(keepingCapacity: true)
            self.yushangGeneration &+= 1
            self.yushangPlayer?.delegate = nil
            self.yushangPlayer?.stop()
            self.yushangPlayer = nil
            self.yushangPlayingJob = nil
            self.yushangSuspendedJob = nil
            self.yushangCurrentUtterance = nil
            self.yushangSynth.stopSpeaking(at: .immediate)
            self.yushangPlaying = false
        }
    }

    /// A/B 音色对比：同一句话依次用多个音色朗读，一次入队全部。
    func yushangCompare(voices: [String], text: String) {
        for (index, voiceId) in voices.enumerated() {
            var job = YushangVoiceJob(
                text: "音色\(index + 1)：\(text)", kind: .sweet, distance: nil,
                token: "compare-\(UUID().uuidString)")
            job.yushangVoiceId = voiceId
            job.yushangNoSFX = true
            yushangEnqueue(job, force: true)
        }
    }

    /// 试听：绕过总开关和冷却，强制插队打断当前播报，确保一定出声。
    func yushangPreview(_ text: String) {
        var job = YushangVoiceJob(text: text, kind: .sweet, distance: nil,
                                  token: "preview-\(UUID().uuidString)")
        job.yushangPriorityOverride = 3
        job.yushangNoSFX = true
        yushangEnqueue(job, force: true)
    }

    private func yushangEnqueue(_ job: YushangVoiceJob, force: Bool) {
        // 播报状态（playing / player / synth）全部在主线程读写，避免与 delegate 竞争
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if !force, !YushangVoiceSettings.yushangEnabled { return }
            let now = Date()
            if !force, let last = self.yushangLastByToken[job.token],
               now.timeIntervalSince(last) < YushangVoiceSettings.yushangCooldown {
                return
            }
            self.yushangLastByToken[job.token] = now
            if self.yushangLastByToken.count > 200 { self.yushangLastByToken.removeAll() }

            let priority = job.yushangPriorityOverride ?? job.kind.yushangPriority
            if priority >= 2 {
                // 高优先级插队：炫彩/异色/双牌可打断当前普通播报
                if self.yushangPlaying {
                    // 先失效在途回调，再清掉当前播放与队列里尚未开始的低优先级任务
                    self.yushangGeneration &+= 1
                    self.yushangPlayer?.delegate = nil
                    self.yushangPlayer?.stop()
                    if let current = self.yushangPlayingJob {
                        self.yushangSuspendedJob = current
                    }
                    self.yushangPlayer = nil
                    self.yushangPlayingJob = nil
                    self.yushangCurrentUtterance = nil
                    self.yushangSynth.stopSpeaking(at: .immediate)
                    self.yushangPlaying = false
                }
                let stale = self.yushangQueue.filter { ($0.yushangPriorityOverride ?? $0.kind.yushangPriority) < 2 }
                self.yushangQueue.removeAll { job in stale.contains { $0.id == job.id } }
                self.yushangQueue.insert(job, at: 0)
            } else {
                self.yushangQueue.append(job)
            }
            YushangDiag.shared.log("语音入队 \(job.kind.yushangTitle) \(job.text)")
            self.yushangPump()
        }
    }

    private func yushangPump() {
        guard !yushangPlaying, let job = yushangQueue.first else { return }
        yushangQueue.removeFirst()
        let generation = yushangGeneration
        yushangPlaying = true
        yushangPlayingJob = job
        if !job.yushangNoSFX {
            YushangVoiceSFX.shared.yushangPlay(tier: job.yushangSfxTier ?? job.kind.yushangSfxTier)
        }
        yushangPlay(job, generation: generation)
    }

    private func yushangPlay(_ job: YushangVoiceJob, generation: UInt64) {
        let voice = job.yushangVoiceId ?? YushangVoiceSettings.yushangVoiceId
        let cacheKey = "\(voice)|\(job.text)"
        yushangCacheLock.lock()
        let cached = yushangCache[cacheKey]
        yushangCacheLock.unlock()
        if let cached, FileManager.default.fileExists(atPath: cached.path) {
            yushangPlayFile(cached, job: job, source: "缓存", generation: generation)
            return
        }
        let key = YushangVoiceSettings.yushangApiKey
        guard !key.isEmpty, !voice.isEmpty else {
            yushangFallback(job, reason: "未配置 API Key 或 Voice ID", generation: generation)
            return
        }
        guard let url = URL(string: "https://api.breeze.blue/v1/text-to-speech/\(voice)?output_format=mp3&delivery=sync") else {
            yushangFallback(job, reason: "API URL 无效", generation: generation)
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(key, forHTTPHeaderField: "xi-api-key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "text": job.text,
            "model_id": YushangVoiceSettings.yushangModelId,
            "language_code": "zh",
            "instructions": yushangInstructions(job)
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        yushangURLSession.dataTask(with: req) { [weak self] data, response, error in
            guard let self else { return }
            guard self.yushangGeneration == generation else { return }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let error = error {
                let ns = error as NSError
                let yushangRetryable = ns.domain == NSURLErrorDomain &&
                    [NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost,
                     NSURLErrorCannotConnectToHost, NSURLErrorNotConnectedToInternet,
                     NSURLErrorDNSLookupFailed, NSURLErrorCannotFindHost].contains(ns.code)
                if yushangRetryable && job.yushangRetry < 1 {
                    var retryJob = job
                    retryJob.yushangRetry += 1
                    YushangDiag.shared.log("语音重试(\(retryJob.yushangRetry))：\(error.localizedDescription)")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                        guard let self, self.yushangGeneration == generation else { return }
                        self.yushangPlay(retryJob, generation: generation)
                    }
                    return
                }
                self.yushangFallback(job, reason: "网络错误 \(error.localizedDescription)", generation: generation)
                return
            }
            guard status == 200, let data = data, data.count > 1024 else {
                let detail = String(data: data ?? Data(), encoding: .utf8)?.prefix(120) ?? ""
                self.yushangFallback(job, reason: "API 状态 \(status) \(detail)", generation: generation)
                return
            }
            let file = FileManager.default.temporaryDirectory
                .appendingPathComponent("yushang-voice-\(UUID().uuidString).mp3")
            do {
                try data.write(to: file, options: .atomic)
                DispatchQueue.main.async {
                    guard self.yushangGeneration == generation else { return }
                    self.yushangCacheLock.lock()
                    self.yushangCache[cacheKey] = file
                    self.yushangCacheLock.unlock()
                    self.yushangPlayFile(file, job: job, source: "BreezeBlue", generation: generation)
                }
            } catch {
                self.yushangFallback(job, reason: "音频写盘失败", generation: generation)
            }
        }.resume()
    }

    private func yushangInstructions(_ job: YushangVoiceJob) -> String {
        let base: String
        if let random = YushangVoiceRandomizer.yushangInstructions(
            kind: job.kind, distance: job.distance) {
            base = random
        } else if let d = job.distance {
            // 采集范围常见 0~500m；近距离 80m 内急促插队语气，中距自然，远距平静
            if d < 80 { base = "用急促、兴奋、警觉的中文播报，像发现稀有精灵。" }
            else if d <= 300 { base = "用自然、清晰、兴奋的中文播报。" }
            else { base = "用平静、舒缓、清晰的中文播报。" }
        } else {
            base = "用自然、兴奋的中文播报。"
        }
        // 人格层：只改口吻描述，不额外调用 API
        if YushangVoiceSettings.yushangPersonaEnabled {
            return YushangVoiceSettings.yushangPersona.yushangInstruction + "。" + base
        }
        return base
    }

    private func yushangPlayFile(_ file: URL, job: YushangVoiceJob, source: String, generation: UInt64) {
        do {
            yushangActivateSession()
            let player = try AVAudioPlayer(contentsOf: file)
            player.delegate = self
            player.volume = YushangVoiceSettings.yushangVolume
            player.prepareToPlay()
            guard self.yushangGeneration == generation else { return }
            yushangPlayer = player
            guard player.play() else {
                yushangFallback(job, reason: "播放器启动失败", generation: generation)
                return
            }
            YushangDiag.shared.log("语音播放[\(source)] \(job.text)")
            YushangVoiceSettings.yushangAppendHistory(
                YushangVoiceHistoryItem(name: job.text, kind: job.kind.yushangTitle,
                                        text: job.text, status: "成功·\(source)"))
        } catch {
            yushangFallback(job, reason: "播放器初始化失败", generation: generation)
        }
    }

    /// 本地兜底音色：优先中文增强音质，降低机械感。
    private func yushangBestLocalVoice() -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("zh") }
        if let voice = voices.first(where: { $0.language == "zh-CN" && $0.quality == .enhanced }) {
            return voice
        }
        if let voice = voices.first(where: { $0.language == "zh-CN" }) {
            return voice
        }
        if let voice = voices.first(where: { $0.quality == .enhanced }) {
            return voice
        }
        return AVSpeechSynthesisVoice(language: "zh-CN")
    }

    private func yushangFallback(_ job: YushangVoiceJob, reason: String, generation: UInt64) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.yushangGeneration == generation else { return }
            YushangDiag.shared.log("语音兜底：\(reason)")
            yushangActivateSession()
            let utterance = AVSpeechUtterance(string: job.text)
            utterance.voice = yushangBestLocalVoice()
            // 稍慢 + 轻微升调，比默认播音腔更接近真人
            utterance.rate = 0.46
            utterance.pitchMultiplier = 1.04
            utterance.preUtteranceDelay = 0
            utterance.postUtteranceDelay = 0.05
            utterance.volume = YushangVoiceSettings.yushangVolume
            yushangCurrentUtterance = utterance
            self.yushangSynth.speak(utterance)
            YushangVoiceSettings.yushangAppendHistory(
                YushangVoiceHistoryItem(name: job.text, kind: job.kind.yushangTitle,
                                        text: job.text, status: "本地兜底·\(reason)"))
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard yushangPlayer === player else { return }
        yushangDidFinishCurrent()
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        guard yushangPlayer === player else { return }
        yushangDidFinishCurrent()
    }

    private func yushangDidFinishCurrent() {
        yushangPlayer = nil
        yushangPlaying = false
        yushangPlayingJob = nil
        yushangCurrentUtterance = nil
        // 先恢复被抢占的播报，再走普通队列
        if let suspended = yushangSuspendedJob {
            yushangSuspendedJob = nil
            if let last = yushangLastByToken[suspended.token] {
                yushangLastByToken[suspended.token] = Date().addingTimeInterval(-YushangVoiceSettings.yushangCooldown)
            }
            yushangSpeak(suspended)
        }
        yushangPump()
    }
}

extension YushangVoiceEngine: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didFinish utterance: AVSpeechUtterance) {
        guard yushangCurrentUtterance === utterance else { return }
        yushangDidFinishCurrent()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didCancel utterance: AVSpeechUtterance) {
        guard yushangCurrentUtterance === utterance else { return }
        yushangDidFinishCurrent()
    }
}
