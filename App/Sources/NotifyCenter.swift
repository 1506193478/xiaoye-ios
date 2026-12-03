import Foundation
import UserNotifications

// App 内共用通知名
extension Notification.Name {
    /// 抓包状态变化（capturing 等来自隧道 status 应答/事件）
    static let yushangCaptureChanged = Notification.Name("yushang.capture.changed")
    /// 隧道 IPC 连接状态变化
    static let yushangTunnelChanged = Notification.Name("yushang.tunnel.changed")
    /// PiP 悬浮窗开关状态变化
    static let yushangPipChanged = Notification.Name("yushang.pip.changed")
    /// 附近宠物数据更新（PiP fallback 面板用）
    static let yushangFloatUpdate = Notification.Name("yushang.float.update")
    /// H5 解析结果更新（结果页/试炼页原生 UI 用）
    static let yushangParseResultUpdate = Notification.Name("yushang.parse.result.update")
}

/// 本地通知中心：采集完成通知 + 稀有出没通知（60 秒去重）
/// 前台也要弹横幅（默认前台静默，靠 delegate 打开 banner）——
/// 游戏切后台时，稀有出没提醒就是靠这条横幅做到「置顶弹窗」效果。
final class NotifyCenter: NSObject, UNUserNotificationCenterDelegate {

    static let shared = NotifyCenter()

    /// 稀有通知去重：key(title+body) → 上次发送时间戳
    private var yushangDedup: [String: TimeInterval] = [:]
    private let yushangDedupWindow: TimeInterval = 60

    override private init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// 前台横幅展示（iOS 14+ banner）
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    /// 采集完成通知。payload 字段宽容解析（title/body 或 content/title 等）
    func notifyCollection(payload: [String: Any]) {
        let title = Self.yushangString(payload, keys: ["title", "title_cn"]) ?? "小野"
        let body = Self.yushangString(payload, keys: ["body", "content", "message", "desc"]) ?? "采集完成"
        yushangPost(title: title, body: body)
    }

    /// 稀有出没通知（H5 notifyRareSpawn），60 秒内相同 title+body 去重；
    /// 「仅双标签通知」开启时普通稀有通知被过滤
    func notifyRare(payload: [String: Any]) {
        if YushangFloatSettings.yushangNotifyDoubleOnly { return }
        let title = Self.yushangString(payload, keys: ["title", "name"]) ?? "稀有出没"
        let body = Self.yushangString(payload, keys: ["body", "content", "message", "desc"]) ?? "发现稀有宠物"
        yushangPostDeduped(title: title, body: body)
    }

    /// 双标签组合通知（体型+声纹同时满足），独立去重
    func notifyDoubleTag(name: String, tags: [String], level: Int?, weightPct: Double?) {
        let lv = level.map { " Lv.\($0)" } ?? ""
        let w = weightPct.map { " 体重\(Int($0))%" } ?? ""
        let title = "⚡双标签稀有！" + tags.joined(separator: "+")
        let body = "\(name)\(lv)\(w) 同时满足双标签，速去查看"
        yushangPostDeduped(title: title, body: body)
    }

    /// 稀有离场通知：已在上场名单的稀有从附近列表消失
    func notifyRareGone(name: String) {
        yushangPostDeduped(title: "稀有已离开", body: "\(name) 已从附近消失，别再等了")
    }

    private func yushangPostDeduped(title: String, body: String) {
        let key = title + "|" + body
        let now = Date().timeIntervalSince1970
        if let last = yushangDedup[key], now - last < yushangDedupWindow {
            return
        }
        yushangDedup[key] = now
        // 顺手清理过期项，防止字典无限增长
        yushangDedup = yushangDedup.filter { now - $0.value < yushangDedupWindow * 4 }
        yushangPost(title: title, body: body)
    }

    // MARK: 私有

    private func yushangPost(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.5, repeats: false)
        let request = UNNotificationRequest(identifier: UUID().uuidString,
                                            content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    private static func yushangString(_ dict: [String: Any], keys: [String]) -> String? {
        for k in keys {
            if let s = dict[k] as? String, !s.isEmpty { return s }
            if let n = dict[k] as? NSNumber { return n.stringValue }
        }
        return nil
    }
}
