import Foundation
import AVFoundation
import AVKit
import SwiftUI
import UIKit
#if canImport(ObjectiveC)
import ObjectiveC
#endif

// MARK: - 附近宠物数据（宽容解码：字段可缺、类型可错）

struct FloatData: Decodable {

    struct Row: Decodable {
        var key: String?
        var name: String?
        var cfgId: Int?
        var level: Int?
        var weightPct: Double?
        var heightPct: Double?
        var voice: Double?
        var voice100: Bool?
        var voice100Sign: String?
        var voice100Label: String?
        var stale: Bool?
        var rare: Bool?
        var kindLabels: [String]?
        var distanceM: Double?
        var bearingArrow: String?
        var bearingLabel: String?
        var world: YushangWorldPos?
        var rel: YushangWorldPos?

        enum RK: String, CodingKey {
            case key, name, cfgId, level, weightPct, heightPct, voice, voice100, voice100Sign
            case voice100Label, stale, rare, kindLabels, distanceM
            case bearing
            case world, rel
        }

        struct Bearing: Decodable {
            var arrow: String?
            var label: String?
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: RK.self)
            key = try? c.decodeIfPresent(String.self, forKey: .key)
            name = try? c.decodeIfPresent(String.self, forKey: .name)
            cfgId = try? c.decodeIfPresent(Int.self, forKey: .cfgId)
            level = try? c.decodeIfPresent(Int.self, forKey: .level)
            weightPct = Self.yushangNumber(c, forKey: .weightPct)
            heightPct = Self.yushangNumber(c, forKey: .heightPct)
            voice = Self.yushangNumber(c, forKey: .voice)
            voice100 = Self.yushangBool(c, forKey: .voice100)
            voice100Sign = try? c.decodeIfPresent(String.self, forKey: .voice100Sign)
            voice100Label = try? c.decodeIfPresent(String.self, forKey: .voice100Label)
            stale = Self.yushangBool(c, forKey: .stale)
            rare = Self.yushangBool(c, forKey: .rare)
            kindLabels = try? c.decodeIfPresent([String].self, forKey: .kindLabels)
            distanceM = Self.yushangNumber(c, forKey: .distanceM)
            if let b = try? c.decodeIfPresent(Bearing.self, forKey: .bearing) {
                bearingArrow = b.arrow
                bearingLabel = b.label
            }
            world = try? c.decodeIfPresent(YushangWorldPos.self, forKey: .world)
            rel = try? c.decodeIfPresent(YushangWorldPos.self, forKey: .rel)
        }

        /// H5 判据同源：weightPct>=98 大块头，<=2 小不点
        var yushangIsGiant: Bool { (weightPct ?? 0) >= 98 }
        var yushangIsTiny: Bool { (weightPct ?? 100) <= 2 }

        /// 稀有综合判定（H5 mk() 同源）：rare 或 voice100 或大块头/小不点
        var yushangIsRare: Bool {
            rare == true || voice100 == true || yushangIsGiant || yushangIsTiny
        }

        /// ±100dB 徽标文案
        var yushangVoiceText: String? {
            if voice100 != true { return nil }
            if let l = voice100Label, !l.isEmpty { return l }
            switch voice100Sign {
            case "low": return "-100dB"
            case "high": return "+100dB"
            default: return "±100dB"
            }
        }

        /// 分贝文案（H5 voiceShort 同源：≥96 婉转声 / ≤-96 粗嗓门 / 0 不显示）
        var yushangVoiceShort: String? {
            guard let v = voice, v != 0 else { return nil }
            if v >= 96 { return "婉转声\(Int(v))" }
            if v <= -96 { return "粗嗓门\(Int(v))" }
            return "\(Int(v))"
        }

        /// 体型类标签（大块头/小不点）
        var yushangSizeTag: String? {
            (kindLabels ?? []).first(where: { $0 == "大块头" || $0 == "小不点" })
        }

        /// 声纹类标签（婉转声/粗嗓门，含分贝字段前缀判定）
        var yushangVoiceTag: String? {
            if let t = (kindLabels ?? []).first(where: { $0 == "婉转声" || $0 == "粗嗓门" }) {
                return t
            }
            if let v = yushangVoiceShort {
                if v.hasPrefix("婉转声") { return "婉转声" }
                if v.hasPrefix("粗嗓门") { return "粗嗓门" }
            }
            return nil
        }

        /// 双标签组合（体型 + 声纹同时满足），如「大块头+婉转声」
        var yushangDoubleTags: [String]? {
            guard let s = yushangSizeTag, let v = yushangVoiceTag else { return nil }
            return [s, v]
        }

        /// 最小悬浮窗用：极短标签（大/小/婉/粗；双牌组合「大婉/大粗/小婉/小粗」）
        var yushangRareBadgeText: String? {
            let sizeShort = yushangSizeTag == "大块头" ? "大" : (yushangSizeTag == "小不点" ? "小" : nil)
            let voiceShort = yushangVoiceTag == "婉转声" ? "婉" : (yushangVoiceTag == "粗嗓门" ? "粗" : nil)
            if let s = sizeShort, let v = voiceShort { return s + v }
            if let s = sizeShort { return s }
            if let v = voiceShort { return v }
            // 仅 ±100dB 标记、没有词条名时，按符号给单字
            if let t = yushangVoiceText {
                if t.contains("-") { return "粗" }
                if t.contains("+") { return "婉" }
                return "±"
            }
            return nil
        }

        /// 最小悬浮窗用：分贝/体重补充值（正数带 + 号，如 +100dB）
        var yushangRareBadgeValue: String? {
            if let v = voice, v != 0 {
                return v > 0 ? "+\(Int(v))dB" : "\(Int(v))dB"
            }
            if let w = weightPct { return "\(Int(w))%" }
            return nil
        }

        /// Double 或 "98%" 式字符串都接受
        static func yushangNumber(_ c: KeyedDecodingContainer<RK>, forKey k: RK) -> Double? {
            if let d = try? c.decodeIfPresent(Double.self, forKey: k) { return d }
            if let s = try? c.decodeIfPresent(String.self, forKey: k) {
                return Double(s.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
            }
            return nil
        }

        /// Bool 或 0/1 数字都接受
        static func yushangBool(_ c: KeyedDecodingContainer<RK>, forKey k: RK) -> Bool? {
            if let b = try? c.decodeIfPresent(Bool.self, forKey: k) { return b }
            if let n = try? c.decodeIfPresent(Int.self, forKey: k) { return n != 0 }
            return nil
        }
    }

    var name: String?
    var weightPct: Double?
    var voice100: Bool?
    var rare: Bool?
    var rows: [Row] = []
    /// 战斗对手（H5 payload 的 battle 块，非战斗时为 null 或缺 baseConfId）
    var battle: Battle?
    /// 场景资源 ID（H5 世界地图底图判据用；雷达不需要）
    var sceneRes: Int?
    /// 自己的世界坐标（雷达中心）
    var selfWorld: YushangWorldPos?

    /// 稀有目标计数（H5 同源判定：rare 标记 / ±100dB / 大块头 / 小不点）
    var yushangRareCount: Int {
        let n = rows.filter { $0.yushangIsRare && $0.stale != true }.count
        return max(n, rare == true ? 1 : 0)
    }

    /// 双标签组合行（体型+声纹同时满足，非离屏），置顶横幅与弹窗通知用
    var yushangDoubleTagRow: Row? {
        rows.first(where: { $0.yushangDoubleTags != nil && $0.stale != true })
    }

    /// 渲染顺序：蹲点命中 → 锁定卡（炫彩/异色/双牌）→ 稀有置顶 → 正常 → 离屏
    var yushangSortedRows: [Row] {
        let sorted = rows.sorted { a, b in
            let ra = yushangSortRank(a)
            let rb = yushangSortRank(b)
            return ra < rb
        }
        return sorted
    }

    private func yushangSortRank(_ row: Row) -> Int {
        if YushangVoiceWatch.yushangMatches(row) { return 0 }
        if YushangFloatSettings.yushangLockCard && YushangFloatSettings.yushangIsLockWorthy(row) {
            return 0
        }
        if row.yushangIsRare { return 1 }
        return row.stale == true ? 3 : 2
    }

    enum FK: String, CodingKey {
        case name, weightPct, voice100, rare, list, rows, battle
        case sceneRes, selfWorld
    }

    struct Battle: Decodable {
        var baseConfId: Int?
        var name: String?
        var level: Int?
        var height: Double?
        var heightPct: Double?
        var weight: Double?
        var weightPct: Double?
        var voice: Double?
        var voiceText: String?
        var natureName: String?
        /// 性格编号（野生战斗敌方单位包下发，1~31，H5 df 表同源）
        var nature: Int?
        var medals: [String]?

        enum BK: String, CodingKey {
            case baseConfId, name, level, height, heightPct, weight, weightPct, voice, voiceText
            case natureName, medals, nature
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: BK.self)
            baseConfId = try? c.decodeIfPresent(Int.self, forKey: .baseConfId)
            name = try? c.decodeIfPresent(String.self, forKey: .name)
            level = try? c.decodeIfPresent(Int.self, forKey: .level)
            height = Self.yushangNum(c, .height)
            heightPct = Self.yushangNum(c, .heightPct)
            weight = Self.yushangNum(c, .weight)
            weightPct = Self.yushangNum(c, .weightPct)
            voice = Self.yushangNum(c, .voice)
            voiceText = try? c.decodeIfPresent(String.self, forKey: .voiceText)
            natureName = try? c.decodeIfPresent(String.self, forKey: .natureName)
            nature = { Self.yushangNum(c, .nature).map { Int($0) } }()
            medals = try? c.decodeIfPresent([String].self, forKey: .medals)
        }

        static func yushangNum(_ c: KeyedDecodingContainer<BK>, _ k: BK) -> Double? {
            if let d = try? c.decodeIfPresent(Double.self, forKey: k) { return d }
            if let s = try? c.decodeIfPresent(String.self, forKey: k) {
                return Double(s.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
            }
            return nil
        }

        /// H5 侧判据：有 baseConfId 才算战斗中
        var yushangActive: Bool { baseConfId != nil }

        /// 性格显示文本：natureName 优先（龙棋士字符串），否则 nature 编号映射（野生战斗）
        var yushangNatureText: String? {
            if let n = natureName, !n.isEmpty { return n }
            if let id = nature, id >= 1, id <= yushangNatureNames.count {
                return yushangNatureNames[id - 1]
            }
            return nil
        }

        /// 性格 + 加成属性（如「急躁+速度」）；缺编号时退回性格名
        var yushangNatureBadgeText: String? {
            let base = yushangNatureText
            guard let id = nature, id >= 1, id <= yushangNaturePlus.count else { return base }
            let plus = yushangNaturePlus[id - 1]
            if let b = base, !b.isEmpty { return "\(b)+\(plus)" }
            return plus
        }
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: FK.self)
        name = try? c.decodeIfPresent(String.self, forKey: .name)
        if let d = try? c.decodeIfPresent(Double.self, forKey: .weightPct) {
            weightPct = d
        } else if let s = try? c.decodeIfPresent(String.self, forKey: .weightPct) {
            weightPct = Double(s.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
        }
        if let b = try? c.decodeIfPresent(Bool.self, forKey: .voice100) {
            voice100 = b
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .voice100) {
            voice100 = n != 0
        }
        // H5 顶层 rare 是「稀有数量」(payload.rare > 0 判定)，Bool 或数字都接受
        if let b = try? c.decodeIfPresent(Bool.self, forKey: .rare) {
            rare = b
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .rare) {
            rare = n > 0
        }
        if let decoded = try? c.decodeIfPresent([Row].self, forKey: .list) {
            rows = decoded
        } else if let decoded = try? c.decodeIfPresent([Row].self, forKey: .rows) {
            rows = decoded
        } else {
            rows = []
        }
        battle = try? c.decodeIfPresent(Battle.self, forKey: .battle)
        if let n = try? c.decodeIfPresent(Int.self, forKey: .sceneRes) {
            sceneRes = n
        } else if let s = try? c.decodeIfPresent(String.self, forKey: .sceneRes) {
            sceneRes = Int(s)
        }
        selfWorld = try? c.decodeIfPresent(YushangWorldPos.self, forKey: .selfWorld)
    }
}

// MARK: - 世界坐标（H5 payload：selfWorld 与 rows[].world，单位未公开，雷达自适应缩放）

struct YushangWorldPos: Decodable {
    var x: Double?
    var y: Double?

    enum WK: String, CodingKey { case x, y }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: WK.self)
        x = Self.yushangNum(c, .x)
        y = Self.yushangNum(c, .y)
    }

    static func yushangNum(_ c: KeyedDecodingContainer<WK>, _ k: WK) -> Double? {
        if let d = try? c.decodeIfPresent(Double.self, forKey: k) { return d }
        if let s = try? c.decodeIfPresent(String.self, forKey: k) {
            return Double(s.trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    var yushangValid: Bool { x != nil && y != nil }
}

// MARK: - 性格编号表（H5 df 同源，1~31）

let yushangNatureNames = ["大胆", "固执", "调皮", "勇敢", "逞强", "稳重", "天真", "懒散",
                          "悠闲", "坦率", "聪明", "专注", "偏执", "冷静", "理性", "警惕",
                          "温顺", "害羞", "慎重", "焦虑", "胆小", "急躁", "开朗", "莽撞",
                          "热情", "沉默", "忧郁", "平和", "粗心", "踏实", "平和"]

/// 性格加成属性表（H5 wf 同源，1~31）：与编号表一一对应
let yushangNaturePlus = ["物攻", "物攻", "物攻", "物攻", "物攻", "物防", "物防", "物防",
                         "物防", "物防", "魔攻", "魔攻", "魔攻", "魔攻", "魔攻", "魔防",
                         "魔防", "魔防", "魔防", "魔防", "速度", "速度", "速度", "速度",
                         "速度", "生命", "生命", "生命", "生命", "生命", "速度"]

// MARK: - 悬浮窗卡片视图（PiP 内容 = 活 UIView，App 内回退面板也用它）

struct FloatCanvas: View {
    var data: FloatData
    /// 紧凑模式（小窗自动切换）：战斗只显示龙棋士一行，无战斗显示最近 3 条单行
    var yushangCompact: Bool = false
    /// App 内浮窗专用：右上角锁钮（PiP 内不可交互，不显示）
    var yushangLockBtn: Bool = false
    var yushangLocked: Bool = false
    var yushangOnLockToggle: (() -> Void)? = nil
    /// PiP 内容层整幅铺满：系统画中画窗口四角由系统裁切，卡片自身必须画满整幅，
    /// 否则圆角四角透出宿主背景，浅色/深色下都会有色差。App 内浮窗保持圆角玻璃。
    var yushangFillFull: Bool = false
    /// 双击切换的雷达放大模式（App 内浮窗专用）
    var yushangRadarBig: Bool = false

    /// 悬浮窗常驻游戏之上，固定中性石墨玻璃底：深/浅系统模式下都保证数据可读、不遮挡游戏。
    private var yushangPalette: YushangPalette { .yushangDark }
    private var yushangText: Color { yushangPalette.yushangText }
    private var yushangAccent: Color { yushangPalette.yushangAccent }

    /// PiP 宿主背景与卡片背景同一色源：统一为石墨渐变起点色，任何模式下都无色差。
    static var yushangHostBackgroundColor: UIColor {
        UIColor(red: 0.065, green: 0.068, blue: 0.072, alpha: 1)
    }

    /// 紧凑窗附近条目上限（战斗态 2 条避免挤压；非战斗态 6 条网格）
    private var yushangCompactNearbyMax: Int { 2 }

    /// 世界地图优先：开启后侧栏/放大模式显示世界坐标分布图，关闭则回到圆形雷达。
    /// 只影响渲染，不改数据解码与刷新链路。
    /// PiP 只显示雷达：世界地图在小窗里显示效果差，统一关闭。
    private var yushangWorldMapOn: Bool { false }

    var body: some View {
        ZStack {
            if yushangFillFull {
                // PiP：整幅同色铺满，无圆角、无边框（四角由系统裁切）
                Rectangle().fill(yushangPalette.yushangBgTop)
                Rectangle().fill(
                    RadialGradient(colors: [Color.white.opacity(0.07), Color.clear],
                                   center: .topLeading,
                                   startRadius: 0,
                                   endRadius: 320)
                )
                .allowsHitTesting(false)
            } else {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(colors: [yushangPalette.yushangBgTop,
                                                yushangPalette.yushangBgBottom],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [Color.white.opacity(0.22),
                                                        yushangPalette.yushangLine.opacity(0.40)],
                                               startPoint: .topLeading,
                                               endPoint: .bottomTrailing),
                                lineWidth: 0.9)
                    )
                    .shadow(color: Color.black.opacity(0.42), radius: 16, x: 0, y: 8)
                // 顶部柔光：石墨底上做出玻璃厚度
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Color.white.opacity(0.06), Color.clear],
                                       startPoint: .top, endPoint: .center)
                    )
                    .allowsHitTesting(false)
            }
            if yushangCompact {
                yushangCompactBody
            } else if yushangRadarBig {
                yushangRadarBigBody
            } else {
                yushangFullBody
            }
            if yushangLockBtn {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            YushangHaptics.yushangTap()
                            yushangOnLockToggle?()
                        } label: {
                            Image(systemName: yushangLocked ? "lock.fill" : "lock.open.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(yushangLocked ? Color(red: 1.0, green: 0.8, blue: 0.25) : .white)
                                .padding(6)
                                .background(
                                    Circle()
                                        .fill(.ultraThinMaterial)
                                        .overlay(Circle()
                                            .fill(Color.black.opacity(0.28)))
                                )
                                .overlay(Circle()
                                    .strokeBorder(Color.white.opacity(0.26), lineWidth: 0.7))
                                .shadow(color: Color.black.opacity(0.35), radius: 5, x: 0, y: 2)
                        }
                        .buttonStyle(YushangPressStyle(yushangScale: 0.86))
                        .padding(.top, 6)
                        .padding(.trailing, 8)
                    }
                    Spacer()
                }
            }
        }
    }

    // MARK: 完整卡片（大窗）

    @ViewBuilder
    private var yushangFullBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            yushangHeader
            if let row = data.yushangDoubleTagRow {
                yushangDoubleTagBanner(row)
            } else if data.yushangRareCount > 0 {
                yushangRareBanner(data.yushangRareCount)
            }
            if let battle = data.battle, battle.yushangActive {
                yushangBattle(battle)
            }
            if data.rows.isEmpty {
                yushangEmpty
            } else if yushangHasWorldCoords,
                      YushangFloatSettings.yushangShowRadar {
                // 地图模式：左侧列表 + 右侧紧凑图（世界坐标自适应缩放）
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 8) {
                        yushangRows
                    }
                    Group {
                        if yushangWorldMapOn {
                            yushangWorldMapCompact
                                .frame(width: 92, height: 66)
                        } else {
                            yushangRadarCircle
                        }
                    }
                    .padding(.trailing, 10)
                    .padding(.top, 2)
                }
            } else {
                yushangRows
            }
        }
    }

    // MARK: 紧凑卡片（小窗）：保证最小 PiP 也能看全关键数据

    @ViewBuilder
    private var yushangCompactBody: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(yushangAccent).frame(width: 7, height: 7)
                Text("小野")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(yushangText)
                if let battle = data.battle, battle.yushangActive {
                    Text("战斗中")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color(red: 0.9, green: 0.3, blue: 0.35)))
                } else if let row = data.yushangDoubleTagRow {
                    Text("双标签 \(row.yushangDoubleTags?.joined(separator: "+") ?? "")")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color(red: 0.95, green: 0.45, blue: 0.15)))
                } else if data.yushangRareCount > 0 {
                    Text("稀有×\(data.yushangRareCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color(red: 0.85, green: 0.55, blue: 0.15)))
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)

            if let battle = data.battle, battle.yushangActive {
                // 战斗中：上方战斗横条（单行紧凑，不再双栏挤压）+ 下方两列附近网格
                yushangCompactBattleLine(battle)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)

                let yushangNearby = Array(data.yushangSortedRows.prefix(yushangCompactNearbyMax))
                if yushangNearby.isEmpty {
                    Text("附近无精灵")
                        .font(.system(size: 10))
                        .foregroundColor(Color.white.opacity(0.35))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.bottom, 8)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6),
                                        GridItem(.flexible(), spacing: 6)],
                              spacing: 4) {
                        ForEach(Array(yushangNearby.enumerated()), id: \.offset) { _, row in
                            yushangCompactCell(row)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                }
            } else if data.rows.isEmpty {
                Spacer()
                Text("暂无附近数据")
                    .font(.system(size: 11))
                    .foregroundColor(Color.white.opacity(0.4))
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                // 无战斗：两列网格 6 条，最小窗也能看到一半的列表
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6),
                                    GridItem(.flexible(), spacing: 6)],
                          spacing: 4) {
                    ForEach(Array(data.yushangSortedRows.prefix(6).enumerated()), id: \.offset) { _, row in
                        yushangCompactCell(row)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }
        }
    }

    /// 双栏/网格通用小卡：两行（名字+Lv / 体重%+距离），稀有描边、离屏淡化
    @ViewBuilder
    private func yushangCompactCell(_ row: FloatData.Row) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Text(row.name ?? row.key ?? "-")
                    .font(.system(size: 10.5, weight: row.yushangIsRare ? .semibold : .regular))
                    .foregroundColor(row.stale == true ? Color.white.opacity(0.45)
                                     : row.yushangIsRare ? Color(red: 1.0, green: 0.75, blue: 0.4)
                                     : yushangText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let lv = row.level {
                    Text("Lv\(lv)")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.5))
                        .layoutPriority(1)
                }
            }
            .frame(height: 13)
            HStack(spacing: 3) {
                if let w = row.weightPct {
                    Text("\(Int(w))%")
                        .font(.system(size: 9, weight: row.yushangIsGiant || row.yushangIsTiny ? .bold : .regular))
                        .foregroundColor(row.yushangIsGiant ? Color(red: 0.95, green: 0.5, blue: 0.5)
                                         : row.yushangIsTiny ? Color(red: 0.85, green: 0.72, blue: 0.42)
                                         : Color.white.opacity(0.6))
                        .frame(minWidth: 26, alignment: .leading)
                } else {
                    Spacer().frame(minWidth: 26)
                }
                if let badge = row.yushangRareBadgeText {
                    HStack(spacing: 2) {
                        Text(badge)
                        if let value = row.yushangRareBadgeValue {
                            Text(value)
                                .font(.system(size: 7, weight: .semibold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.9))
                        }
                    }
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 2.5)
                    .padding(.vertical, 0.5)
                    .background(Capsule().fill(Self.yushangMedalColor(row.yushangSizeTag ?? row.yushangVoiceTag ?? badge)))
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
                }
                if let d = row.distanceM {
                    Text((row.bearingArrow ?? "") + (d < 1000 ? "\(Int(d))m" : String(format: "%.1fkm", d / 1000)))
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.4))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .frame(height: 12)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6)
            .fill(Color.white.opacity(0.05))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .strokeBorder(row.yushangIsRare ? Color(red: 1.0, green: 0.75, blue: 0.4).opacity(0.5)
                              : Color.white.opacity(0.08), lineWidth: 0.8)))
    }

    /// 紧凑战斗横条：名字+Lv+性格一行，身高/体重/声纹一行（均不换行、不挤压）
    @ViewBuilder
    private func yushangCompactBattleLine(_ b: FloatData.Battle) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text("战斗")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color(red: 0.9, green: 0.3, blue: 0.35)))
                Text(b.name ?? (b.baseConfId.map { "#\($0)" } ?? "-"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(yushangText)
                    .lineLimit(1)
                if let lv = b.level {
                    Text("Lv.\(lv)")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.6))
                }
                if let nat = b.yushangNatureBadgeText {
                    Text(nat)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(Color(red: 1.0, green: 0.85, blue: 0.5))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                if let h = b.height {
                    Text(String(format: "%.2fm", h / 100) + yushangPctSuffix(b.heightPct))
                        .font(.system(size: 9))
                        .foregroundColor(Color.white.opacity(0.55))
                        .lineLimit(1)
                }
                if let w = b.weight {
                    Text(String(format: "%.2fkg", w / 1000) + yushangPctSuffix(b.weightPct))
                        .font(.system(size: 9))
                        .foregroundColor(Color.white.opacity(0.55))
                        .lineLimit(1)
                }
                if let vt = b.voiceText {
                    Text(vt)
                        .font(.system(size: 9))
                        .foregroundColor(Color(red: 1.0, green: 0.8, blue: 0.4))
                        .lineLimit(1)
                }
                ForEach((b.medals ?? []).prefix(2), id: \.self) { m in
                    Text(m)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Self.yushangMedalColor(m)))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 7)
            .fill(Color(red: 0.9, green: 0.3, blue: 0.35).opacity(0.10))
            .overlay(RoundedRectangle(cornerRadius: 7)
                .strokeBorder(Color(red: 0.9, green: 0.3, blue: 0.35).opacity(0.35), lineWidth: 0.8)))
    }

    /// 双标签组合横幅（体型+声纹同时满足，最高优先级：金红渐变 ⚡）
    @ViewBuilder
    private func yushangDoubleTagBanner(_ row: FloatData.Row) -> some View {
        HStack(spacing: 8) {
            Text("⚡")
                .font(.system(size: 14, weight: .bold))
            Text("双标签！")
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
            Text(row.name ?? row.key ?? "-")
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
            ForEach(row.yushangDoubleTags ?? [], id: \.self) { tag in
                Text(tag)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.35)))
            }
            Spacer()
        }
        .foregroundColor(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            LinearGradient(colors: [Color(red: 0.95, green: 0.45, blue: 0.15),
                                    Color(red: 0.9, green: 0.3, blue: 0.35)],
                           startPoint: .leading, endPoint: .trailing)
        )
    }

    /// 稀有事件置顶横幅：rare 行存在时卡片顶部弹提示（大块头/小不点/±100dB 同源判定）
    @ViewBuilder
    private func yushangRareBanner(_ count: Int) -> some View {
        HStack(spacing: 8) {
            Text("⚠")
                .font(.system(size: 13, weight: .bold))
            Text(count == 1 ? "稀有精灵出现！" : "稀有精灵 ×\(count)")
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
            Spacer()
            if let first = data.rows.first(where: { $0.yushangIsRare }) {
                Text(first.name ?? "")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            LinearGradient(colors: [Color(red: 0.85, green: 0.55, blue: 0.15),
                                    Color(red: 0.9, green: 0.3, blue: 0.35)],
                           startPoint: .leading, endPoint: .trailing)
                .opacity(0.9)
        )
    }

    /// 战斗对手块：红标「战斗中」+ 名字 + Lv + 身高/体重/声纹/性格/牌子
    @ViewBuilder
    private func yushangBattle(_ b: FloatData.Battle) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Color(red: 0.9, green: 0.3, blue: 0.35))
                .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("战斗中")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 0.9, green: 0.3, blue: 0.35)))
                    Text(b.name.map { "\($0)" } ?? (b.baseConfId.map { "#\($0)" } ?? "-"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(yushangText)
                        .lineLimit(1)
                    if let lv = b.level {
                        Text("Lv.\(lv)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Color.white.opacity(0.6))
                    }
                    Spacer()
                }
                HStack(spacing: 8) {
                    if let h = b.height {
                        Text(String(format: "%.2fm", h / 100) + yushangPctSuffix(b.heightPct))
                            .font(.system(size: 12))
                            .foregroundColor(Color.white.opacity(0.55))
                    }
                    if let w = b.weight {
                        // H5 payload 的 weight 单位是克（如 91293 = 91.29kg），换算后显示
                        Text("体重 \(String(format: "%.2f", w / 1000))kg" + yushangPctSuffix(b.weightPct))
                            .font(.system(size: 12))
                            .foregroundColor(Color.white.opacity(0.55))
                    }
                    if let vt = b.voiceText {
                        Text(vt)
                            .font(.system(size: 12))
                            .foregroundColor(Color(red: 1.0, green: 0.8, blue: 0.4))
                            .lineLimit(1)
                    }
                    Spacer()
                }
                if b.yushangNatureBadgeText != nil || (b.medals?.isEmpty == false) {
                    HStack(spacing: 6) {
                        if let nat = b.yushangNatureBadgeText {
                            Text(nat)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(Color.white.opacity(0.75))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.white.opacity(0.10)))
                        }
                        ForEach(b.medals ?? [], id: \.self) { m in
                            Text(m)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Self.yushangMedalColor(m)))
                        }
                        Spacer()
                    }
                    .padding(.top, 1)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }

    private func yushangPctSuffix(_ pct: Double?) -> String {
        guard let pct else { return "" }
        return "（\(Int(pct))%）"
    }

    /// 牌子配色：大块头红 / 小不点蓝 / 婉转声金 / 粗嗓门紫
    static func yushangMedalColor(_ medal: String) -> Color {
        switch medal {
        case "大块头": return Color(red: 0.85, green: 0.35, blue: 0.4)
        case "小不点": return Color(red: 0.82, green: 0.68, blue: 0.52)
        case "婉转声": return Color(red: 0.9, green: 0.65, blue: 0.25)
        case "粗嗓门": return Color(red: 0.5, green: 0.42, blue: 0.62)
        default: return Color.white.opacity(0.2)
        }
    }

    @ViewBuilder
    private var yushangHeader: some View {        HStack(spacing: 8) {
            Circle()
                .fill(yushangAccent)
                .frame(width: 10, height: 10)
            Text("小野 · 附近")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(yushangText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer()
            if data.rare == true {
                Text("稀有")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color(red: 0.9, green: 0.3, blue: 0.35)))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    @ViewBuilder
    private var yushangEmpty: some View {
        Spacer()
        Text("暂无附近数据")
            .font(.system(size: 14))
            .foregroundColor(Color.white.opacity(0.4))
            .frame(maxWidth: .infinity)
        Spacer()
    }

    @ViewBuilder
    private var yushangRows: some View {
        // 行数上限由 YushangFloatSettings.yushangApply 已截断，这里不再二次截断
        ForEach(Array(data.yushangSortedRows.enumerated()), id: \.offset) { _, row in
            yushangRow(row)
        }
        Spacer(minLength: 12)
    }

    // MARK: 雷达图（原生 Canvas，selfWorld 居中，world 坐标自适应缩放）

    /// 有没有可用的世界坐标（selfWorld 有效 + 至少一行带 world）
    private var yushangHasWorldCoords: Bool {
        guard let selfPos = data.selfWorld, selfPos.yushangValid else { return false }
        return data.rows.contains { $0.world?.yushangValid == true }
    }

    @ViewBuilder
    private var yushangRadarCircle: some View {
        yushangRadarCanvas(66)
    }

    /// 世界地图小窗：矩形底图，用世界坐标展平成小地图。只显示自己与有效精灵点。
    @ViewBuilder
    private var yushangWorldMapCompact: some View {
        yushangWorldMapCanvas(92, 66)
    }

    /// 世界地图 Canvas：按 world 坐标包围盒自适应铺满，不依赖底图资源。
    @ViewBuilder
    private func yushangWorldMapCanvas(_ width: CGFloat, _ height: CGFloat) -> some View {
        Canvas { ctx, size in
            let pad: CGFloat = 6
            let area = CGRect(x: pad, y: pad, width: max(size.width - pad * 2, 1),
                              height: max(size.height - pad * 2, 1))

            // 中性底图：矩形 + 经纬线，保证 PiP 小窗也有地图语义
            var base = Path()
            base.addRoundedRect(in: area, cornerSize: CGSize(width: 6, height: 6))
            ctx.fill(base, with: .color(Color.white.opacity(0.05)))
            ctx.stroke(base, with: .color(Color.white.opacity(0.16)), lineWidth: 1)
            for i in 1..<4 {
                let x = area.minX + area.width * CGFloat(i) / 4
                var line = Path()
                line.move(to: CGPoint(x: x, y: area.minY))
                line.addLine(to: CGPoint(x: x, y: area.maxY))
                ctx.stroke(line, with: .color(Color.white.opacity(0.08)), lineWidth: 1)
            }
            for i in 1..<3 {
                let y = area.minY + area.height * CGFloat(i) / 3
                var line = Path()
                line.move(to: CGPoint(x: area.minX, y: y))
                line.addLine(to: CGPoint(x: area.maxX, y: y))
                ctx.stroke(line, with: .color(Color.white.opacity(0.08)), lineWidth: 1)
            }

            let selfPos = data.selfWorld
            let valid = data.rows.filter { $0.world?.yushangValid == true }
            guard let selfPos, selfPos.yushangValid else { return }
            let allX = valid.compactMap { $0.world?.x } + [selfPos.x ?? 0]
            let allY = valid.compactMap { $0.world?.y } + [selfPos.y ?? 0]
            let minX = allX.min() ?? 0
            let maxX = allX.max() ?? 1
            let minY = allY.min() ?? 0
            let maxY = allY.max() ?? 1
            let spanX = max(maxX - minX, 0.001)
            let spanY = max(maxY - minY, 0.001)
            func point(_ p: YushangWorldPos) -> CGPoint {
                CGPoint(x: area.minX + CGFloat(((p.x ?? 0) - minX) / spanX) * area.width,
                        y: area.minY + CGFloat(((p.y ?? 0) - minY) / spanY) * area.height)
            }
            let me = point(selfPos)
            var mePath = Path()
            mePath.addEllipse(in: CGRect(x: me.x - 3, y: me.y - 3, width: 6, height: 6))
            ctx.fill(mePath, with: .color(.white))
            for row in valid {
                guard let p = row.world else { continue }
                let q = point(p)
                let isDouble = row.yushangDoubleTags != nil
                let r: CGFloat = isDouble ? 4.5 : (row.yushangIsRare ? 4 : 3)
                var dot = Path()
                dot.addEllipse(in: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2))
                ctx.fill(dot, with: .color(isDouble
                                           ? Color(red: 1.0, green: 0.8, blue: 0.25)
                                           : Self.yushangDotColor(row)))
                if isDouble {
                    var halo = Path()
                    let hr = r + 3
                    halo.addEllipse(in: CGRect(x: q.x - hr, y: q.y - hr, width: hr * 2, height: hr * 2))
                    ctx.stroke(halo, with: .color(Color(red: 1.0, green: 0.8, blue: 0.25).opacity(0.7)),
                               lineWidth: 1.5)
                }
            }
        }
        .frame(width: width, height: height)
    }

    /// 雷达放大模式（App 内浮窗双击切换）：标题 + 居中大雷达
    @ViewBuilder
    private var yushangRadarBigBody: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(yushangAccent).frame(width: 8, height: 8)
                Text(yushangWorldMapOn ? "小野 · 地图" : "小野 · 雷达")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(yushangText)
                if let row = data.yushangDoubleTagRow {
                    Text(row.yushangDoubleTags?.joined(separator: "+") ?? "双标签")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 0.95, green: 0.45, blue: 0.15)))
                }
                Spacer()
                if data.yushangRareCount > 0 {
                    Text("稀有×\(data.yushangRareCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 0.85, green: 0.55, blue: 0.15)))
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            if data.selfWorld?.yushangValid == true {
                Spacer()
                GeometryReader { g in
                    let side = min(g.size.width, g.size.height) - 20
                    if yushangWorldMapOn {
                        yushangWorldMapCanvas(side, side)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        yushangRadarCanvas(side)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                Spacer()
            } else {
                Spacer()
                Text("暂无世界坐标，等待数据…")
                    .font(.system(size: 12))
                    .foregroundColor(Color.white.opacity(0.4))
                Spacer()
            }
        }
    }

    /// 雷达 Canvas（尺寸参数化，内容自适应）
    @ViewBuilder
    private func yushangRadarCanvas(_ diameter: CGFloat) -> some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - 3

            // 外圈 + 内圈 + 十字
            for r in [radius, radius * 0.55] {
                var ring = Path()
                ring.addEllipse(in: CGRect(x: center.x - r, y: center.y - r,
                                           width: r * 2, height: r * 2))
                ctx.stroke(ring, with: .color(Color.white.opacity(0.14)), lineWidth: 1)
            }
            var cross = Path()
            cross.move(to: CGPoint(x: center.x - radius, y: center.y))
            cross.addLine(to: CGPoint(x: center.x + radius, y: center.y))
            cross.move(to: CGPoint(x: center.x, y: center.y - radius))
            cross.addLine(to: CGPoint(x: center.x, y: center.y + radius))
            ctx.stroke(cross, with: .color(Color.white.opacity(0.08)), lineWidth: 1)

            // 自己：中心点
            var me = Path()
            me.addEllipse(in: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6))
            ctx.fill(me, with: .color(.white))

            // 精灵点：偏移归一化到外圈（自适应，无需知道 world 单位）
            guard let selfPos = data.selfWorld, selfPos.yushangValid else { return }
            let valid = data.rows.filter { $0.world?.yushangValid == true }
            let maxDist = max(valid.reduce(0.0) { m, row in
                max(m, Self.yushangWorldDist(selfPos, row.world))
            }, 1)
            for row in valid {
                let d = Self.yushangWorldDist(selfPos, row.world)
                let f = min(d / maxDist, 1) * radius
                let dx = (row.world?.x ?? 0) - (selfPos.x ?? 0)
                let dy = (row.world?.y ?? 0) - (selfPos.y ?? 0)
                let len = max(sqrt(dx * dx + dy * dy), 0.001)
                let px = center.x + dx / len * f
                let py = center.y + dy / len * f
                let isDouble = row.yushangDoubleTags != nil
                let r: CGFloat = isDouble ? 5 : (row.yushangIsRare ? 4 : 3)
                var dot = Path()
                dot.addEllipse(in: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2))
                ctx.fill(dot, with: .color(isDouble
                                           ? Color(red: 1.0, green: 0.8, blue: 0.25)  // 双标签金色
                                           : Self.yushangDotColor(row)))
                // 双标签外圈光环
                if isDouble {
                    var halo = Path()
                    let hr = r + 4
                    halo.addEllipse(in: CGRect(x: px - hr, y: py - hr, width: hr * 2, height: hr * 2))
                    ctx.stroke(halo, with: .color(Color(red: 1.0, green: 0.8, blue: 0.25).opacity(0.7)),
                               lineWidth: 2)
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .background(Circle().fill(Color.white.opacity(0.05)))
        .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }

    private static func yushangWorldDist(_ a: YushangWorldPos?, _ b: YushangWorldPos?) -> Double {
        guard let a, a.yushangValid, let b, b.yushangValid else { return 0 }
        let dx = (b.x! - a.x!), dy = (b.y! - a.y!)
        return sqrt(dx * dx + dy * dy)
    }

    private static func yushangDotColor(_ row: FloatData.Row) -> Color {
        if row.rare == true { return Color(red: 0.9, green: 0.3, blue: 0.35) }
        if row.yushangIsGiant { return Color(red: 0.95, green: 0.5, blue: 0.5) }
        if row.yushangIsTiny { return Color(red: 0.85, green: 0.72, blue: 0.42) }
        if row.stale == true { return Color.white.opacity(0.3) }
        return Color(red: 0.78, green: 0.76, blue: 0.72)
    }

    @ViewBuilder
    private func yushangRow(_ row: FloatData.Row) -> some View {
        let locked = YushangFloatSettings.yushangLockCard &&
                     YushangFloatSettings.yushangIsLockWorthy(row)
        let watchHit = YushangVoiceWatch.yushangMatches(row)
        let tier = YushangFloatSettings.yushangTier(row)
        let tierEnabled = YushangFloatSettings.yushangTierColor && tier >= 2
        let tierColor: Color = tierEnabled ? yushangTierColor(row) : .clear
        let watchColor = Color(red: 0.25, green: 0.9, blue: 1.0)
        let highlight = locked || watchHit
        let highlightColor: Color = watchHit ? watchColor : tierColor
        HStack(spacing: 6) {
            yushangDot(row)
            Text(row.name ?? row.key ?? "-")
                .font(.system(size: 14, weight: row.yushangIsRare || watchHit ? .semibold : .medium))
                .foregroundColor(row.stale == true ? Color.white.opacity(0.45) :
                                 (watchHit ? watchColor : (tierEnabled ? tierColor : yushangText)))
                .lineLimit(1)
            if let lv = row.level {
                Text("Lv.\(lv)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(Color.white.opacity(0.55))
            }
            yushangKindLabels(row)
            Spacer()
            yushangWeightBadge(row)
            yushangVoiceBadge(row)
            yushangDistanceLabel(row)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, highlight ? 2 : 0)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(highlight ? highlightColor.opacity(0.9) : Color.clear,
                              lineWidth: highlight ? 1.5 : 0)
                .padding(.horizontal, 10)
        )
        .modifier(YushangPulseModifier(active: highlight, color: highlightColor))
    }

    /// 词条颜色分级：普通白 / 双牌金 / 炫彩彩虹（取紫粉渐变首色）
    private func yushangTierColor(_ row: FloatData.Row) -> Color {
        switch YushangFloatSettings.yushangTier(row) {
        case 3: return Color(red: 0.85, green: 0.45, blue: 0.95)
        case 2: return Color(red: 1.0, green: 0.8, blue: 0.3)
        default: return Color.clear
        }
    }

    /// 标签胶囊（大块头/小不点/婉转声/粗嗓门等，H5 medalTextOf 同源）
    @ViewBuilder
    private func yushangKindLabels(_ row: FloatData.Row) -> some View {
        ForEach((row.kindLabels ?? []).prefix(3), id: \.self) { label in
            let tier = YushangFloatSettings.yushangTier(row)
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(tier >= 2 ? Color.black : .white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(
                    YushangFloatSettings.yushangTierColor
                        ? yushangTierFill(tier, label: label) : Self.yushangMedalColor(label)))
        }
    }

    private func yushangTierFill(_ tier: Int, label: String) -> Color {
        switch tier {
        case 3: return Color(red: 0.85, green: 0.45, blue: 0.95)
        case 2: return Color(red: 1.0, green: 0.8, blue: 0.3)
        default: return Self.yushangMedalColor(label)
        }
    }

    /// 距离/方位（H5 dk() 同源：箭头 + 方位 + 距离）
    @ViewBuilder
    private func yushangDistanceLabel(_ row: FloatData.Row) -> some View {
        if let d = row.distanceM {
            let arrow = row.bearingArrow ?? ""
            let text = arrow + (d < 1000 ? "\(Int(d))m" : String(format: "%.1fkm", d / 1000))
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(Color.white.opacity(0.45))
        }
    }

    @ViewBuilder
    private func yushangDot(_ row: FloatData.Row) -> some View {
        if row.rare == true {
            Circle().fill(Color(red: 0.9, green: 0.3, blue: 0.35)).frame(width: 7, height: 7)
        } else if row.stale == true {
            Circle().fill(Color.white.opacity(0.25)).frame(width: 7, height: 7)
        } else {
            Circle().fill(yushangAccent).frame(width: 7, height: 7)
        }
    }

    @ViewBuilder
    private func yushangWeightBadge(_ row: FloatData.Row) -> some View {
        if let w = row.weightPct, YushangFloatSettings.yushangShowWeight {
            Text("体重 \(Int(w))%")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(row.yushangIsGiant || row.yushangIsTiny
                                 ? .white
                                 : Color(red: 0.78, green: 0.76, blue: 0.72))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 6)
                    .fill(row.yushangIsGiant || row.yushangIsTiny
                          ? Self.yushangMedalColor(row.yushangIsGiant ? "大块头" : "小不点")
                          : Color.white.opacity(0.08)))
        }
    }

    @ViewBuilder
    private func yushangVoiceBadge(_ row: FloatData.Row) -> some View {
        if YushangFloatSettings.yushangShowVoice {
            // ±100dB 优先；普通分贝值也显示（H5 voiceShort 同源）
            if let t = row.yushangVoiceText {
                Text(t)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(red: 1.0, green: 0.45, blue: 0.45))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6)
                        .fill(Color(red: 0.9, green: 0.3, blue: 0.35).opacity(0.25)))
            } else if let v = row.yushangVoiceShort {
                Text(v)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(v.hasPrefix("婉转声") || v.hasPrefix("粗嗓门")
                                     ? Color(red: 1.0, green: 0.8, blue: 0.4)
                                     : Color.white.opacity(0.7))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
            }
        }
    }
}

// MARK: - 稀有锁定卡脉冲描边

private struct YushangPulseModifier: ViewModifier {
    let active: Bool
    let color: Color

    func body(content: Content) -> some View {
        // 固定描边光晕：脉冲会逐帧重算 shadow，PiP 活视图里明显掉帧
        content
            .shadow(color: active ? color.opacity(0.55) : .clear,
                    radius: active ? 8 : 0)
    }
}

// MARK: - PiP 控制器（VideoCall 内容源路线）

/// 参照 GlobalRefresh-PiP 的默认路线：
///   ContentSource(activeVideoCallSourceView: contentViewController:)
///   + 自定义 UIView 挂进 AVPictureInPictureVideoCallViewController。
/// PiP 窗口显示的是活视图（系统自动渲染），不再编码视频帧；
/// 「通话」语义不会被系统因无媒体内容挂起，切后台/切 App 保持。
final class FloatPiPController: NSObject, ObservableObject {

    static let shared = FloatPiPController()

    @Published var isActive = false
    @Published var fallbackActive = false
    private(set) var currentData = FloatData()
    /// 最近一次原始上游数据（设置变更时基于它重新过滤，避免只显示稀有要等下次推送）
    private var yushangRawData = FloatData()
    /// 上一帧原始数据签名：H5 每秒都会推同一份数据，未变化时不再触发 SwiftUI 整树重绘
    private var yushangLastRawSignature = ""

    /// PiP 内容尺寸：高度来自设置（记忆），宽度按 16:9
    static var yushangContentSize: CGSize { YushangFloatSettings.yushangCardSize }

    private var yushangSourceView: UIView?
    private var yushangContentController: AVPictureInPictureVideoCallViewController?
    private var yushangHosting: UIHostingController<FloatCanvas>?
    private var yushangPip: AVPictureInPictureController?
    private var yushangPossibleObs: NSKeyValueObservation?
    private var yushangStartWork: DispatchWorkItem?
    private var yushangWatchdog: DispatchWorkItem?
    private var yushangStarted = false
    private var yushangPipRequested = false
    private var yushangAttempt = 0
    /// 用户手动关闭的时间戳：H5 的 openNearbyFloat 自动拉起要尊重它
    private var yushangUserStoppedAt: Date?

    private static let yushangMaxAttempts = 20

    /// 系统 PiP 外壳缩放（巨魔）：隐藏原生播放控件后，系统按 preferredContentSize 接受自由比例。
    /// 只读观察 + 方法交换 getter，不改 frame、不挂手势、不动采集/数据链路。
    private enum YushangPipShell {
        static let yushangHiddenStyle = 5
        static var yushangAssociationKey: UInt8 = 0
        static var yushangInstalled = false
        static let yushangSelector = NSSelectorFromString("_proxyControlsStyle")
        static let yushangAdapterName = "AVPictureInPicturePlatformAdapter"
        typealias Getter = @convention(c) (AnyObject, Selector) -> Int

        static func yushangSuppress(on pip: AVPictureInPictureController) {
            guard let yushangAdapterClass = NSClassFromString(yushangAdapterName) else { return }
            if !yushangInstalled {
                guard let yushangMethod = class_getInstanceMethod(yushangAdapterClass, yushangSelector),
                      method_getNumberOfArguments(yushangMethod) == 2 else { return }
                // 对齐参考项目已验证写法：method_copyReturnType 为非可选，defer 释放
                let yushangReturnType = method_copyReturnType(yushangMethod)
                defer { free(yushangReturnType) }
                guard String(cString: yushangReturnType) == "q" else { return }
                let yushangOriginal = unsafeBitCast(method_getImplementation(yushangMethod), to: Getter.self)
                let yushangStyle = yushangHiddenStyle
                let yushangBlock: @convention(block) (AnyObject) -> Int = { yushangObject in
                    guard let yushangTarget = yushangObject as? NSObject else {
                        return yushangOriginal(yushangObject, yushangSelector)
                    }
                    if objc_getAssociatedObject(yushangTarget, &yushangAssociationKey) != nil { return yushangStyle }
                    return yushangOriginal(yushangObject, yushangSelector)
                }
                let yushangReplacement = imp_implementationWithBlock(yushangBlock)
                if !class_addMethod(yushangAdapterClass, yushangSelector, yushangReplacement, method_getTypeEncoding(yushangMethod)) {
                    method_setImplementation(yushangMethod, yushangReplacement)
                }
                yushangInstalled = true
            }
            guard let yushangPipClass = object_getClass(pip),
                  let yushangIvar = class_getInstanceVariable(yushangPipClass, "_platformAdapter"),
                  let yushangAdapter = object_getIvar(pip, yushangIvar) as? NSObject else { return }
            objc_setAssociatedObject(yushangAdapter, &yushangAssociationKey, NSNumber(value: true), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            YushangDiag.shared.log("系统 PiP 外壳：原生控件已隐藏，preferredContentSize 自由比例生效")
        }
    }

    private func yushangApplySystemPipScalingIfAvailable(_ pip: AVPictureInPictureController) {
        guard #available(iOS 16.0, *) else { return }
        YushangPipShell.yushangSuppress(on: pip)
    }

    /// 当前尺寸下的紧凑判定：高度 < 150pt 时切单行模式
    private var yushangIsCompact: Bool { Self.yushangContentSize.height < 150 }

    /// 按当前设置重建卡片（含紧凑模式判定）。PiP 内容层整幅铺满，与宿主同色。
    private func yushangRebuildCards() {
        let compact = yushangIsCompact
        yushangHosting?.rootView = FloatCanvas(data: currentData,
                                               yushangCompact: compact,
                                               yushangFillFull: true)
        YushangFloatWindow.shared.yushangRebuild(compact: compact)
    }

    // MARK: 稀有离场跟踪 + 角标

    /// 上帧在场稀有（key → 名字），用未截断数据判定
    private var yushangPrevRare: [String: String] = [:]

    private func yushangTrackRareGone(_ d: FloatData) {
        // 空列表视为数据中断，不动集合（防止未进大世界时误报）
        guard !d.rows.isEmpty else { return }
        var cur: [String: String] = [:]
        for row in d.rows where row.yushangIsRare && row.stale != true {
            let fallback = "unknown-\(row.cfgId ?? 0)-\(cur.count)"
            let key = row.key ?? row.name ?? fallback
            cur[key] = row.name ?? row.key ?? "-"
        }
        for (k, name) in yushangPrevRare where cur[k] == nil {
            // 稀有离场通知可关（设置面板开关）
            if YushangFloatSettings.yushangNotifyRareGone {
                NotifyCenter.shared.notifyRareGone(name: name)
            }
        }
        yushangPrevRare = cur
    }

    private func yushangUpdateBadge(_ d: FloatData) {
        // 角标已取消：始终清零，附近稀有只靠系统通知/PiP 提醒
        if !Self.yushangBadgeHookDone {
            Self.yushangBadgeHookDone = true
            NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification,
                                                   object: nil, queue: .main) { _ in
                UIApplication.shared.applicationIconBadgeNumber = 0
            }
            UIApplication.shared.applicationIconBadgeNumber = 0
        }
    }

    private static var yushangBadgeHookDone = false

    // MARK: 数据入口（设置面板已应用变换）

    /// 返回是否真的产生了变化；未变化时调用方不要发通知，避免每秒重绘整个界面。
    @discardableResult
    func update(from dict: [String: Any]) -> Bool {
        // H5 每秒都会带上新的 at 时间戳，直接比原始 JSON 永远不相等；
        // 先剔除易变字段再算签名，内容真没变就不触发整树重绘。
        var yushangStable = dict
        for yushangKey in ["at", "ts", "timestamp", "updatedAt", "updated_at", "time"] {
            yushangStable.removeValue(forKey: yushangKey)
        }
        guard JSONSerialization.isValidJSONObject(yushangStable),
              let data = try? JSONSerialization.data(withJSONObject: yushangStable, options: [.sortedKeys]),
              let signature = String(data: data, encoding: .utf8) else { return false }
        if signature == yushangLastRawSignature { return false }
        guard let parsed = try? JSONDecoder().decode(FloatData.self, from: data) else { return false }
        yushangLastRawSignature = signature
        let applied = YushangFloatSettings.yushangApply(parsed)
        yushangRawData = parsed
        currentData = applied
        // 双标签组合（体型+声纹同时满足）：置顶横幅由渲染层画，这里发系统通知
        if let row = applied.yushangDoubleTagRow, let tags = row.yushangDoubleTags {
            NotifyCenter.shared.notifyDoubleTag(name: row.name ?? row.key ?? "-",
                                                tags: tags,
                                                level: row.level,
                                                weightPct: row.weightPct)
        }
        yushangTrackRareGone(parsed)
        yushangUpdateBadge(parsed)
        YushangVoiceTrigger.shared.yushangTrigger(from: parsed)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.yushangRebuildCards()
        }
        return true
    }

    /// 设置面板改动后调用：活视图重刷 + 尺寸同步（高度滑条即时生效）
    func yushangSettingsChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // 基于最新原始数据重新应用设置（只显示稀有等开关立即生效）
            self.currentData = YushangFloatSettings.yushangApply(self.yushangRawData)
            NotificationCenter.default.post(name: .yushangFloatUpdate, object: nil)
            let size = Self.yushangContentSize
            self.yushangRebuildCards()
            self.yushangHosting?.view.frame = CGRect(origin: .zero, size: size)
            self.yushangHosting?.view.setNeedsLayout()
            self.yushangHosting?.view.layoutIfNeeded()
            self.yushangContentController?.preferredContentSize = size
            self.yushangSourceView?.frame = CGRect(origin: .zero, size: size)
            if self.isActive {
                YushangDiag.shared.log("PiP 尺寸已更新 \(Int(size.width))x\(Int(size.height)) compact=\(self.yushangIsCompact)")
            }
            // App 内浮窗同步（存在即调，PiP 模式下它未显示时内部直接忽略）
            YushangFloatWindow.shared.yushangApplySize(size)
        }
    }

    // MARK: 开关

    /// H5 openNearbyFloat 走这里：用户刚手动关闭（60 秒内）时不自动拉起，避免和 toggle 打架
    func requestStart(fromUser: Bool) {
        DispatchQueue.main.async {
            if !fromUser, let at = self.yushangUserStoppedAt,
               Date().timeIntervalSince(at) < 60 {
                YushangDiag.shared.log("H5 自动拉起被忽略（用户刚关闭）")
                return
            }
            self.yushangStart()
        }
    }

    func start() { requestStart(fromUser: true) }
    func stop() { DispatchQueue.main.async { self.yushangStop(userInitiated: true) } }

    func toggle() {
        DispatchQueue.main.async {
            if self.isActive || self.yushangStarted {
                self.yushangStop(userInitiated: true)
            } else {
                self.yushangStart()
            }
        }
    }

    // MARK: 启动（VideoCall 路线，source = App 内浮窗卡片）

    private func yushangStart() {
        guard !yushangStarted else { return }
        yushangStarted = true
        yushangAttempt = 0
        yushangPipRequested = false
        yushangUserStoppedAt = nil
        // 每次开启都从空数据开始，杜绝上次残留触发语音播报
        yushangRawData = FloatData()
        currentData = FloatData()
        yushangLastRawSignature = ""
        YushangVoiceTrigger.shared.yushangReset()
        YushangVoiceEngine.shared.yushangReset()

        // VideoCall PiP 的音频前置：playback + mixWithOthers（不抢别的 App 音频）
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
            try session.setActive(true)
        } catch {
            YushangDiag.shared.log("音频会话失败: \(error.localizedDescription)")
        }
        // 静音循环保底（VideoCall 本身保活，这是兜底）
        YushangSilenceLoop.shared.start()

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            YushangDiag.shared.log("系统不支持 PiP，走 App 内浮窗")
            yushangFallbackStart()
            return
        }

        // 1) 先把 App 内浮窗亮出来——它就是 source（有渲染内容的在屏视图）。
        //    空/透明的 source view 会让 startPictureInPicture 静默失败（无任何回调）。
        YushangFloatWindow.shared.show()
        DispatchQueue.main.async { [weak self] in self?.yushangBuildPip() }
    }

    private func yushangBuildPip() {
        guard let source = YushangFloatWindow.shared.yushangHostView,
              !source.bounds.isEmpty, source.window != nil else {
            YushangDiag.shared.log("PiP source 不可用（浮窗未建立），走 App 内浮窗")
            yushangFallbackStart()
            return
        }
        yushangSourceView = source
        isActive = true          // App 内浮窗先算作活动形态
        fallbackActive = true
        yushangNotifyState()

        // 2) 通话内容控制器：装 PiP 窗口里的活卡片（独立实例，数据由 update() 同步刷）
        let content = AVPictureInPictureVideoCallViewController()
        content.preferredContentSize = Self.yushangContentSize
        // 宿主背景与 PiP 卡片同色源：不再跟随系统深浅，避免四角/边缘透出不同色。
        content.view.backgroundColor = FloatCanvas.yushangHostBackgroundColor
        content.view.clipsToBounds = true
        let host = UIHostingController(rootView: FloatCanvas(
            data: currentData,
            yushangCompact: yushangIsCompact,
            yushangFillFull: true))
        host.view.frame = CGRect(origin: .zero, size: Self.yushangContentSize)
        host.view.backgroundColor = FloatCanvas.yushangHostBackgroundColor
        host.view.isOpaque = true
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        content.addChild(host)
        content.view.addSubview(host.view)
        host.didMove(toParent: content)
        yushangContentController = content
        yushangHosting = host

        // 3) 内容源 + 控制器
        let source2 = AVPictureInPictureController.ContentSource(
            activeVideoCallSourceView: source,
            contentViewController: content
        )
        let pip = AVPictureInPictureController(contentSource: source2)
        pip.delegate = self
        pip.requiresLinearPlayback = true
        pip.canStartPictureInPictureAutomaticallyFromInline = true
        yushangPip = pip
        yushangApplySystemPipScalingIfAvailable(pip)

        yushangPossibleObs = pip.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] _, change in
            DispatchQueue.main.async {
                guard let self else { return }
                YushangDiag.shared.log("PiP possible=\(change.newValue ?? false)")
                self.yushangPollStart()
            }
        }

        YushangDiag.shared.log("PiP VideoCall 路线已构建 size=\(Int(Self.yushangContentSize.width))x\(Int(Self.yushangContentSize.height)) onScreen=\(source.window != nil)")
        yushangPollStart()
    }

    /// 轮询就绪再 start（源在屏 + possible），最多 20 次 × 0.5s
    private func yushangPollStart() {
        guard yushangStarted, !yushangPipRequested, let pip = yushangPip else { return }
        yushangStartWork?.cancel()
        guard let source = yushangSourceView else { return }
        let sourceReady = !source.bounds.isEmpty && source.window != nil
        if sourceReady && pip.isPictureInPicturePossible {
            yushangPipRequested = true
            pip.startPictureInPicture()
            YushangDiag.shared.log("PiP startPictureInPicture 已调用 attempt=\(yushangAttempt)")
            yushangArmWatchdog()
            return
        }
        guard yushangAttempt < Self.yushangMaxAttempts else {
            YushangDiag.shared.log("PiP 就绪轮询超时（sourceReady=\(sourceReady) possible=\(pip.isPictureInPicturePossible)），保持 App 内浮窗")
            return
        }
        yushangAttempt += 1
        let work = DispatchWorkItem { [weak self] in self?.yushangPollStart() }
        yushangStartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// start 调用后 6 秒无 willStart 回调 = 系统静默失败：保住 App 内浮窗，不再等
    private func yushangArmWatchdog() {
        yushangWatchdog?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.yushangStarted, self.yushangPipRequested, !self.isActive else { return }
            YushangDiag.shared.log("PiP 无回调（静默失败），保持 App 内浮窗")
        }
        yushangWatchdog = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }

    private func yushangStop(userInitiated: Bool = false) {
        if userInitiated { yushangUserStoppedAt = Date() }
        yushangStarted = false
        yushangPipRequested = false
        yushangStartWork?.cancel()
        yushangStartWork = nil
        yushangWatchdog?.cancel()
        yushangWatchdog = nil
        yushangPossibleObs?.invalidate()
        yushangPossibleObs = nil
        yushangPip?.stopPictureInPicture()
        yushangPip?.delegate = nil
        yushangPip = nil
        yushangHosting?.willMove(toParent: nil)
        yushangHosting?.view.removeFromSuperview()
        yushangHosting?.removeFromParent()
        yushangHosting = nil
        yushangContentController = nil
        yushangSourceView = nil
        YushangSilenceLoop.shared.stop()
        YushangFloatWindow.shared.hide()
        // 清空悬浮窗数据与语音去重，避免下次打开重放上次数据、浪费播报额度
        yushangRawData = FloatData()
        currentData = FloatData()
        yushangLastRawSignature = ""
        YushangVoiceTrigger.shared.yushangReset()
        YushangVoiceEngine.shared.yushangReset()
        isActive = false
        fallbackActive = false
        yushangNotifyState()
    }

    private func yushangFallbackStart() {
        YushangFloatWindow.shared.show()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isActive = true
            self.fallbackActive = true
            self.yushangNotifyState()
        }
        YushangDiag.shared.log("App 内浮窗已显示（可拖动）")
    }

    private func yushangNotifyState() {
        NotificationCenter.default.post(name: .yushangPipChanged, object: nil)
        WebShell.shared.pushFloatState(open: isActive)
    }
}

// MARK: - AVPictureInPictureControllerDelegate

extension FloatPiPController: AVPictureInPictureControllerDelegate {

    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 即将出现")
        isActive = true
        fallbackActive = false
        YushangFloatWindow.shared.yushangSetSuppressed(true)   // 缩为极小渲染面，保证 source 仍在屏
        yushangNotifyState()
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 系统悬浮窗已出现")
        isActive = true
        fallbackActive = false
        yushangApplySystemPipScalingIfAvailable(pictureInPictureController)
        yushangNotifyState()
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        YushangDiag.shared.log("PiP 启动失败: " + error.localizedDescription + "，保持 App 内浮窗")
        yushangPipRequested = false
        YushangFloatWindow.shared.yushangSetSuppressed(false)
        isActive = true
        fallbackActive = true
        yushangNotifyState()
    }

    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 即将关闭")
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        YushangDiag.shared.log("PiP 已关闭")
        YushangFloatWindow.shared.yushangSetSuppressed(false)
        if yushangStarted {
            // 用户从 PiP 窗口点了关闭：回退到 App 内浮窗继续显示
            isActive = true
            fallbackActive = true
        } else {
            isActive = false
            fallbackActive = false
        }
        yushangNotifyState()
    }
}
