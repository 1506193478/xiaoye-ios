import Foundation
import SwiftUI
import UIKit

/// 外观模式：跟随系统 / 强制深色 / 强制浅色。
enum YushangAppearance: String, CaseIterable, Identifiable {
    case system
    case dark
    case light

    var id: String { rawValue }

    var yushangTitle: String {
        switch self {
        case .system: return "跟随系统"
        case .dark: return "深色"
        case .light: return "浅色"
        }
    }

    var yushangSymbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .dark: return "moon.fill"
        case .light: return "sun.max.fill"
        }
    }
}

extension Notification.Name {
    static let yushangAppearanceChanged = Notification.Name("yushangAppearanceChanged")
}

/// 全局主题：原生与 H5 共用的中性石墨 / 暖白色板。
final class YushangTheme: ObservableObject {

    static let shared = YushangTheme()

    private let yushangAppearanceKey = "yushang_appearance"

    @Published var appearance: YushangAppearance
    @Published private(set) var yushangSystemIsDark: Bool

    private init() {
        let raw = UserDefaults.standard.string(forKey: "yushang_appearance") ?? YushangAppearance.system.rawValue
        appearance = YushangAppearance(rawValue: raw) ?? .system
        yushangSystemIsDark = Self.yushangCurrentSystemIsDark()
    }

    var yushangIsDark: Bool {
        switch appearance {
        case .system: return yushangSystemIsDark
        case .dark: return true
        case .light: return false
        }
    }

    var yushangThemeAttribute: String { yushangIsDark ? "dark" : "light" }

    /// H5 主题标记脚本：写入 html/body 属性，供 index.html 内联 CSS 变量切换。
    var yushangH5ThemeScript: String {
        let theme = yushangThemeAttribute
        return "document.documentElement.setAttribute('data-ys-theme','\(theme)');" +
               "document.body&&document.body.setAttribute('data-ys-theme','\(theme)');"
    }

    var yushangPalette: YushangPalette {
        yushangIsDark ? YushangPalette.yushangDark : YushangPalette.yushangLight
    }

    func yushangSetAppearance(_ newValue: YushangAppearance) {
        guard appearance != newValue else { return }
        appearance = newValue
        UserDefaults.standard.set(newValue.rawValue, forKey: yushangAppearanceKey)
        yushangBroadcast()
    }

    func yushangUpdateSystemStyle(_ isDark: Bool) {
        guard yushangSystemIsDark != isDark else { return }
        yushangSystemIsDark = isDark
        if appearance == .system { yushangBroadcast() }
    }

    private func yushangBroadcast() {
        NotificationCenter.default.post(name: .yushangAppearanceChanged, object: self)
    }

    private static func yushangCurrentSystemIsDark() -> Bool {
        if Thread.isMainThread {
            let scenes = UIApplication.shared.connectedScenes
            let windows = scenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
            if let style = windows.first(where: { $0.isKeyWindow })?.traitCollection.userInterfaceStyle {
                return style == .dark
            }
        }
        return UITraitCollection.current.userInterfaceStyle == .dark
    }
}

/// 中性石墨 / 暖白色板。去掉蓝紫主色，强调色退化为石墨或暖白。
struct YushangPalette {
    let yushangBgTop: Color
    let yushangBgBottom: Color
    let yushangText: Color
    let yushangTextSecondary: Color
    let yushangGlass: Color
    let yushangGlassStrong: Color
    let yushangLine: Color
    let yushangAccent: Color
    let yushangAccentSoft: Color
    let yushangShadow: Color
    let yushangPanel: Color
    let yushangPanelAlt: Color
    let yushangLogBackground: Color
    let yushangDanger: Color
    let yushangSuccess: Color

    static let yushangDark = YushangPalette(
        yushangBgTop: Color(red: 0.065, green: 0.068, blue: 0.072),
        yushangBgBottom: Color(red: 0.115, green: 0.113, blue: 0.11),
        yushangText: Color(red: 0.94, green: 0.93, blue: 0.90),
        yushangTextSecondary: Color(red: 0.70, green: 0.69, blue: 0.67),
        yushangGlass: Color.white.opacity(0.07),
        yushangGlassStrong: Color(red: 0.12, green: 0.12, blue: 0.118).opacity(0.92),
        yushangLine: Color.white.opacity(0.14),
        yushangAccent: Color(red: 0.86, green: 0.84, blue: 0.80),
        yushangAccentSoft: Color.white.opacity(0.14),
        yushangShadow: Color.black.opacity(0.42),
        yushangPanel: Color.white.opacity(0.06),
        yushangPanelAlt: Color.white.opacity(0.09),
        yushangLogBackground: Color.black.opacity(0.32),
        yushangDanger: Color(red: 0.88, green: 0.42, blue: 0.38),
        yushangSuccess: Color(red: 0.55, green: 0.72, blue: 0.58)
    )

    static let yushangLight = YushangPalette(
        yushangBgTop: Color(red: 0.965, green: 0.955, blue: 0.93),
        yushangBgBottom: Color(red: 0.90, green: 0.89, blue: 0.86),
        yushangText: Color(red: 0.16, green: 0.16, blue: 0.155),
        yushangTextSecondary: Color(red: 0.40, green: 0.39, blue: 0.37),
        yushangGlass: Color.white.opacity(0.58),
        yushangGlassStrong: Color(red: 0.98, green: 0.975, blue: 0.955).opacity(0.94),
        yushangLine: Color.black.opacity(0.10),
        yushangAccent: Color(red: 0.22, green: 0.22, blue: 0.21),
        yushangAccentSoft: Color.black.opacity(0.08),
        yushangShadow: Color.black.opacity(0.12),
        yushangPanel: Color.white.opacity(0.58),
        yushangPanelAlt: Color.white.opacity(0.72),
        yushangLogBackground: Color.black.opacity(0.045),
        yushangDanger: Color(red: 0.68, green: 0.24, blue: 0.22),
        yushangSuccess: Color(red: 0.24, green: 0.46, blue: 0.30)
    )
}

/// 把 SwiftUI 系统深浅色同步进全局主题，系统模式变化时广播给原生与 H5。
struct YushangThemeUpdater: ViewModifier {
    @Environment(\.colorScheme) private var yushangColorScheme

    func body(content: Content) -> some View {
        content
            .onAppear {
                YushangTheme.shared.yushangUpdateSystemStyle(yushangColorScheme == .dark)
            }
            .onChange(of: yushangColorScheme) { newValue in
                YushangTheme.shared.yushangUpdateSystemStyle(newValue == .dark)
            }
    }
}

extension View {
    func yushangThemeAware() -> some View {
        modifier(YushangThemeUpdater())
    }
}
