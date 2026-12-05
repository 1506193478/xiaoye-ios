import Foundation

/// 稀有/进战斗播报触发器：对比前后两帧，只对「新出现」的目标播报。
/// 靠 token 去重 + 引擎侧冷却，避免满屏刷报。
final class YushangVoiceTrigger {

    static let shared = YushangVoiceTrigger()

    private var yushangPrevTokens: Set<String> = []
    private var yushangPrevBattleToken: String?
    private var yushangPrevWatchTokens: Set<String> = []
    private var yushangSeenTokens: Set<String> = []
    /// 聚合窗口：短暂缓存新出现的稀有 job，窗口结束合并播报
    private var yushangPending: [YushangVoiceJob] = []
    private var yushangAggregateTimer: Timer?
    private let yushangLock = NSLock()

    /// 关闭悬浮窗/停止采集时调用：清空去重状态，避免下次打开把旧数据当新事件播报。
    func yushangReset() {
        yushangLock.lock()
        yushangPrevTokens.removeAll(keepingCapacity: true)
        yushangSeenTokens.removeAll(keepingCapacity: true)
        yushangPrevBattleToken = nil
        yushangPrevWatchTokens.removeAll(keepingCapacity: true)
        yushangPending.removeAll(keepingCapacity: true)
        yushangLock.unlock()
        yushangAggregateTimer?.invalidate()
        yushangAggregateTimer = nil
    }

    func yushangTrigger(from data: FloatData) {
        guard YushangVoiceSettings.yushangEnabled else { return }

        var current: Set<String> = []
        var jobs: [YushangVoiceJob] = []

        for row in data.rows where row.stale != true && (row.yushangIsRare || YushangFloatSettings.yushangIsShinyOrAlternate(row)) {
            let token = Self.yushangToken(row)
            current.insert(token)

            // 蹲点目标已由高优先级播报覆盖，避免同一只读两遍浪费额度
            if YushangVoiceWatch.yushangEnabled && YushangVoiceWatch.yushangSpeak
                && YushangVoiceWatch.yushangMatches(row) { continue }

            guard let kind = Self.yushangKind(row) else { continue }
            guard YushangVoiceSettings.yushangKindEnabled(kind) else { continue }

            let text = Self.yushangRender(kind, row: row)
            jobs.append(YushangVoiceJob(text: text, kind: kind,
                                         distance: row.distanceM, token: token))
        }

        // 进战斗播报性格：龙棋士与普通野外精灵都适用；读不出性格时跳过（野外默认无性格）
        var battleJob: YushangVoiceJob?
        if YushangVoiceSettings.yushangBattleEnabled,
           let battle = data.battle, battle.name != nil {
            let nature = Self.yushangBattleNature(battle)
            if !nature.isEmpty {
                let bToken = "\(battle.baseConfId ?? 0)-\(battle.name ?? "-")-\(nature)"
                if bToken != yushangPrevBattleToken {
                    let text = Self.yushangBattleText(battle)
                    battleJob = YushangVoiceJob(text: text, kind: .sweet,
                                                distance: nil, token: "battle-\(bToken)",
                                                yushangPriorityOverride: 3)
                    battleJob?.yushangSfxTier = 3
                }
                yushangPrevBattleToken = bToken
            }
        } else if data.battle == nil || data.battle?.name == nil {
            yushangPrevBattleToken = nil
        }

        // 蹲点目标：野外行 + 龙棋士战斗，命中即最高优先级
        var watchJobs: [YushangVoiceJob] = []
        if YushangVoiceWatch.yushangEnabled {
            var watchCurrent: Set<String> = []
            for row in data.rows where row.stale != true && YushangVoiceWatch.yushangMatches(row) {
                let token = "watch-\(Self.yushangToken(row))"
                watchCurrent.insert(token)
                guard !yushangPrevWatchTokens.contains(token) else { continue }
                var job = YushangVoiceJob(text: YushangVoiceWatch.yushangText(row),
                                          kind: .shiny, distance: row.distanceM, token: token,
                                          yushangPriorityOverride: 3)
                job.yushangSfxTier = 3
                watchJobs.append(job)
            }
            if let battle = data.battle, YushangVoiceWatch.yushangMatches(battle) {
                let token = "watchbattle-\(battle.baseConfId ?? 0)-\(battle.name ?? "-")"
                watchCurrent.insert(token)
                if !yushangPrevWatchTokens.contains(token) {
                    var job = YushangVoiceJob(text: YushangVoiceWatch.yushangText(battle),
                                              kind: .shiny, distance: nil, token: token,
                                              yushangPriorityOverride: 3)
                    job.yushangSfxTier = 3
                    watchJobs.append(job)
                }
            }
            yushangPrevWatchTokens = watchCurrent
        }

        yushangLock.lock()
        let replay = YushangVoiceSettings.yushangReplayOnReturn
        let newlyAppeared = jobs.filter { !yushangPrevTokens.contains($0.token) }
        yushangPrevTokens = current
        // 离场重播关闭时，一旦见过就永久记住；先判定本次是否首次出现再更新集合
        let toSpeak = replay ? newlyAppeared : newlyAppeared.filter { !yushangSeenTokens.contains($0.token) }
        if replay {
            // 默认：同精灵离开再进可以重播；集合只保留当前视野，离开即移除
            yushangSeenTokens = current
        } else {
            yushangSeenTokens.formUnion(current)
        }
        yushangLock.unlock()

        // 普通稀有先入队，战斗高优先级最后入队（会插队到队首）
        if YushangVoiceSettings.yushangAggregate, toSpeak.count > 1 {
            yushangQueueAggregate(toSpeak)
        } else {
            for job in toSpeak { YushangVoiceEngine.shared.yushangSpeak(job) }
        }
        if let battleJob { YushangVoiceEngine.shared.yushangSpeak(battleJob) }
        if YushangVoiceWatch.yushangSpeak {
            for job in watchJobs { YushangVoiceEngine.shared.yushangSpeak(job) }
        }
    }

    /// 把窗口内的多条稀有合成一条播报，一次 API 调用读完。
    private func yushangQueueAggregate(_ jobs: [YushangVoiceJob]) {
        yushangLock.lock()
        yushangPending.append(contentsOf: jobs)
        yushangLock.unlock()
        guard yushangAggregateTimer == nil else { return }
        let window = YushangVoiceSettings.yushangAggregateWindow
        yushangAggregateTimer = Timer.scheduledTimer(withTimeInterval: window, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.yushangLock.lock()
            let batch = self.yushangPending
            self.yushangPending.removeAll(keepingCapacity: true)
            self.yushangLock.unlock()
            self.yushangAggregateTimer = nil
            guard !batch.isEmpty else { return }
            let token = "aggregate-\(batch.map { $0.token }.joined(separator: "|"))"
            // 聚合句子：最多念 3 只，超出报数量
            let names = batch.prefix(3).map { $0.text }.joined(separator: "；")
            let more = batch.count > 3 ? "，还有\(batch.count - 3)只" : ""
            let text = "附近发现\(batch.count)只稀有：\(names)\(more)。"
            let maxPriority = batch.map { $0.yushangPriorityOverride ?? $0.kind.yushangPriority }.max() ?? 1
            var job = YushangVoiceJob(text: text, kind: .sweet, distance: batch.first?.distance,
                                      token: token)
            if maxPriority >= 2 { job.yushangPriorityOverride = maxPriority }
            YushangVoiceEngine.shared.yushangSpeak(job)
        }
    }

    // MARK: 标签判定

    private static func yushangKind(_ row: FloatData.Row) -> YushangVoiceKind? {
        let labels = row.kindLabels ?? []

        // 炫彩 / 异色 最高优先
        if labels.contains(where: { $0.contains("炫彩") }) { return .shiny }
        if labels.contains(where: { $0.contains("异色") }) { return .alternate }

        let sizeIsBig = row.yushangSizeTag == "大块头" || row.yushangIsGiant
        let sizeIsSmall = row.yushangSizeTag == "小不点" || row.yushangIsTiny
        let voiceIsSweet = row.yushangVoiceTag == "婉转声" || (row.voice ?? 0) >= 96
        let voiceIsRough = row.yushangVoiceTag == "粗嗓门" || (row.voice ?? 0) <= -96

        if sizeIsBig && voiceIsSweet { return .bigSweet }
        if sizeIsBig && voiceIsRough { return .bigRough }
        if sizeIsSmall && voiceIsSweet { return .smallSweet }
        if sizeIsSmall && voiceIsRough { return .smallRough }
        if sizeIsBig { return .big }
        if sizeIsSmall { return .small }
        if voiceIsSweet { return .sweet }
        if voiceIsRough { return .rough }
        return nil
    }

    private static func yushangToken(_ row: FloatData.Row) -> String {
        if let k = row.key, !k.isEmpty { return k }
        return "cfg-\(row.cfgId ?? 0)-\(row.name ?? "-")"
    }

    // MARK: 模板渲染

    private static func yushangRender(_ kind: YushangVoiceKind, row: FloatData.Row) -> String {
        let name = row.name ?? row.key ?? "精灵"
        let distance = row.distanceM.map { String(Int($0.rounded())) } ?? "?"
        // weightPct 是 0~100 的体型百分比，模板里已带 %，这里只填数值
        let weight = row.weightPct.map { String(Int($0.rounded())) } ?? "?"
        // 分贝符号：婉转声为 +，粗嗓门为 -；voice 本身带符号时取绝对值后按 kind 定符号
        let voiceValue = Int((row.voice ?? 0).rounded())
        let voiceSigned: String = {
            let absV = abs(voiceValue)
            switch kind {
            case .sweet, .bigSweet, .smallSweet: return "+\(absV)"
            case .rough, .bigRough, .smallRough: return "-\(absV)"
            default: return voiceValue >= 0 ? "+\(absV)" : "-\(absV)"
            }
        }()
        // 完全随机模式：槽位组合，优先于自定义模板
        if let generated = YushangVoiceRandomizer.yushangGenerate(
            kind: kind, name: name, distance: distance, weight: weight, voice: voiceSigned) {
            return generated
        }
        let tpl = YushangVoiceSettings.yushangTemplate(kind)
        return tpl
            .replacingOccurrences(of: "{name}", with: name)
            .replacingOccurrences(of: "{distance}", with: distance)
            .replacingOccurrences(of: "{weight}", with: weight)
            .replacingOccurrences(of: "{voice}", with: voiceSigned)
            .replacingOccurrences(of: "{tag}", with: kind.yushangTitle)
    }

    private static func yushangBattleNature(_ battle: FloatData.Battle) -> String {
        (battle.yushangNatureText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func yushangBattleText(_ battle: FloatData.Battle) -> String {
        let name = battle.name ?? "精灵"
        let nature = yushangBattleNature(battle)
        let badges = (battle.medals ?? []).isEmpty ? "" : "，牌子\((battle.medals ?? []).joined(separator: "、"))"
        return YushangVoiceSettings.yushangBattleTemplate
            .replacingOccurrences(of: "{name}", with: name)
            .replacingOccurrences(of: "{nature}", with: nature)
            .replacingOccurrences(of: "{badges}", with: badges)
    }
}
