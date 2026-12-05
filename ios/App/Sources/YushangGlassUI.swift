import SwiftUI
import UIKit

// MARK: - 磨砂玻璃设计系统
// 统一背景、玻璃卡、按压动效、分段控件与分类磁贴。
// 全部标识符沿用 yushang 词根；兼容 iOS 15（不使用 iOS 16+ API）。

/// 轻触反馈：只在真机上有感，模拟器静默。
enum YushangHaptics {
    static func yushangTap() {
        let g = UIImpactFeedbackGenerator(style: .light)
        g.impactOccurred()
    }

    static func yushangSoft() {
        let g = UIImpactFeedbackGenerator(style: .soft)
        g.impactOccurred(intensity: 0.7)
    }

    static func yushangSuccess() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - 极光背景

/// 渐变极光背景：底色 + 三团缓慢漂移的柔光 + 顶部高光。
/// 尊重「减弱动态效果」，开启时静态呈现。
struct YushangAuroraBackground: View {
    @ObservedObject private var theme = YushangTheme.shared
    @Environment(\.accessibilityReduceMotion) private var yushangReduceMotion
    @State private var yushangDrift: CGFloat = 0

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        GeometryReader { yushangGeo in
            let yushangW = yushangGeo.size.width
            let yushangH = yushangGeo.size.height
            let yushangDark = theme.yushangIsDark
            let yushangWarm = yushangPalette.yushangAccent
            let yushangCool = Color(red: 0.42, green: 0.62, blue: 0.74)
            let yushangRose = Color(red: 0.72, green: 0.52, blue: 0.46)

            ZStack {
                LinearGradient(colors: [yushangPalette.yushangBgTop,
                                        yushangPalette.yushangBgBottom],
                               startPoint: .topLeading,
                               endPoint: .bottomTrailing)

                yushangGlow(yushangWarm, dark: yushangDark, strength: 0.30)
                    .frame(width: yushangW * 1.15, height: yushangW * 1.15)
                    .offset(x: -yushangW * 0.30 + sin(yushangDrift) * 26,
                            y: -yushangH * 0.26 + cos(yushangDrift) * 20)

                yushangGlow(yushangCool, dark: yushangDark, strength: 0.24)
                    .frame(width: yushangW * 1.0, height: yushangW * 1.0)
                    .offset(x: yushangW * 0.36 + cos(yushangDrift * 0.8) * 22,
                            y: -yushangH * 0.02 + sin(yushangDrift * 0.9) * 26)

                yushangGlow(yushangRose, dark: yushangDark, strength: 0.18)
                    .frame(width: yushangW * 0.95, height: yushangW * 0.95)
                    .offset(x: -yushangW * 0.10 + sin(yushangDrift * 0.7) * 30,
                            y: yushangH * 0.40 + cos(yushangDrift * 0.6) * 18)

                // 顶部高光，让玻璃卡边缘更透
                LinearGradient(colors: [Color.white.opacity(yushangDark ? 0.07 : 0.40),
                                        Color.white.opacity(0)],
                               startPoint: .top,
                               endPoint: .center)
            }
            .ignoresSafeArea()
        }
        .onAppear {
            guard !yushangReduceMotion else { return }
            withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) {
                yushangDrift = .pi
            }
        }
    }

    private func yushangGlow(_ color: Color, dark: Bool, strength: Double) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(dark ? strength * 0.42 : strength * 0.55),
                                          color.opacity(0)],
                                 center: .center,
                                 startRadius: 0,
                                 endRadius: 240))
            .blur(radius: 46)
    }
}

// MARK: - 玻璃卡

struct YushangGlassCardModifier: ViewModifier {
    @ObservedObject private var theme = YushangTheme.shared

    var yushangRadius: CGFloat = 22
    var yushangTint: Color? = nil

    private var yushangDark: Bool { theme.yushangIsDark }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: yushangRadius, style: .continuous)
        content
            .background(
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let yushangTint {
                        shape.fill(
                            LinearGradient(colors: [yushangTint.opacity(yushangDark ? 0.22 : 0.16),
                                                    yushangTint.opacity(0.015)],
                                           startPoint: .topLeading,
                                           endPoint: .bottomTrailing)
                        )
                    }
                    // 内层顶部柔光，模拟玻璃厚度
                    shape.fill(
                        LinearGradient(colors: [Color.white.opacity(yushangDark ? 0.08 : 0.30),
                                                Color.white.opacity(0)],
                                       startPoint: .top,
                                       endPoint: .center)
                    )
                }
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(yushangDark ? 0.30 : 0.65),
                                            Color.white.opacity(yushangDark ? 0.04 : 0.10)],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing),
                    lineWidth: 0.9)
            )
            .overlay(
                shape.strokeBorder(theme.yushangPalette.yushangLine.opacity(0.45), lineWidth: 0.6)
            )
            .shadow(color: theme.yushangPalette.yushangShadow.opacity(yushangDark ? 0.55 : 0.22),
                    radius: 18, x: 0, y: 10)
    }
}

extension View {
    /// 统一磨砂玻璃卡：可指定圆角与色调。
    func yushangGlassCard(cornerRadius: CGFloat = 22, tint: Color? = nil) -> some View {
        modifier(YushangGlassCardModifier(yushangRadius: cornerRadius, yushangTint: tint))
    }
}

// MARK: - 按压动效

/// 弹性按压：轻微缩放 + 高光提亮，松开回弹。
struct YushangPressStyle: ButtonStyle {
    var yushangScale: CGFloat = 0.965

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? yushangScale : 1)
            .brightness(configuration.isPressed ? 0.045 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.72),
                       value: configuration.isPressed)
    }
}

// MARK: - 分段控件

/// 玻璃分段控件：选中项用滑动胶囊指示，切换带弹簧。
struct YushangGlassSegmented<T: Hashable>: View {
    let yushangOptions: [(T, String)]
    @Binding var yushangValue: T
    let yushangPalette: YushangPalette

    @Namespace private var yushangNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(yushangOptions.enumerated()), id: \.offset) { _, yushangOption in
                let yushangSelected = yushangOption.0 == yushangValue
                Button {
                    guard !yushangSelected else { return }
                    YushangHaptics.yushangTap()
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                        yushangValue = yushangOption.0
                    }
                } label: {
                    Text(yushangOption.1)
                        .font(.system(size: 13, weight: yushangSelected ? .semibold : .medium))
                        .foregroundColor(yushangSelected
                                         ? yushangPalette.yushangText
                                         : yushangPalette.yushangTextSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            ZStack {
                                if yushangSelected {
                                    Capsule(style: .continuous)
                                        .fill(yushangPalette.yushangAccent.opacity(0.16))
                                        .overlay(Capsule(style: .continuous)
                                            .strokeBorder(yushangPalette.yushangAccent.opacity(0.28),
                                                          lineWidth: 0.8))
                                        .matchedGeometryEffect(id: "yushangSegPill",
                                                               in: yushangNamespace)
                                }
                            }
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            Capsule(style: .continuous)
                .fill(yushangPalette.yushangPanel.opacity(0.85))
                .overlay(Capsule(style: .continuous)
                    .strokeBorder(yushangPalette.yushangLine, lineWidth: 0.8))
        )
    }
}

// MARK: - 标题与标签

/// 扫光标题：白/暖白高光缓慢扫过。
struct YushangShimmerTitle: View {
    let yushangText: String
    var yushangSize: CGFloat = 30
    var yushangColor: Color
    var yushangHighlight: Color = .white

    @Environment(\.accessibilityReduceMotion) private var yushangReduceMotion
    @State private var yushangSweep = false

    var body: some View {
        ZStack(alignment: .leading) {
            Text(yushangText)
                .font(.system(size: yushangSize, weight: .bold))
                .foregroundColor(yushangColor)

            if !yushangReduceMotion {
                LinearGradient(colors: [.clear,
                                        yushangHighlight.opacity(0.65),
                                        .clear],
                               startPoint: .leading,
                               endPoint: .trailing)
                    .rotationEffect(.degrees(16))
                    .offset(x: yushangSweep ? 340 : -340)
                    .mask(
                        Text(yushangText)
                            .font(.system(size: yushangSize, weight: .bold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    )
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            guard !yushangReduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: false)) {
                yushangSweep = true
            }
        }
    }
}

/// 小节标题：左侧强调竖条 + 字距。
struct YushangSectionLabel: View {
    let yushangText: String
    let yushangPalette: YushangPalette

    var body: some View {
        HStack(spacing: 7) {
            Capsule()
                .fill(LinearGradient(colors: [yushangPalette.yushangAccent,
                                              yushangPalette.yushangAccent.opacity(0.25)],
                                     startPoint: .top,
                                     endPoint: .bottom))
                .frame(width: 3, height: 12)
            Text(yushangText)
                .font(.system(size: 12, weight: .semibold))
                .tracking(0.6)
                .foregroundColor(yushangPalette.yushangTextSecondary)
            Spacer(minLength: 0)
        }
    }
}

/// 状态胶囊。
struct YushangStatusPill: View {
    let yushangText: String
    let yushangColor: Color
    var yushangIcon: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let yushangIcon {
                Image(systemName: yushangIcon)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(yushangText)
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundColor(yushangColor)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule(style: .continuous).fill(yushangColor.opacity(0.14)))
        .overlay(Capsule(style: .continuous).strokeBorder(yushangColor.opacity(0.26), lineWidth: 0.7))
    }
}

// MARK: - 声波光球

/// 声波光球：呼吸光环 + 中心波形，用于语音总开关。
struct YushangVoiceOrb: View {
    let yushangActive: Bool
    let yushangTint: Color

    @Environment(\.accessibilityReduceMotion) private var yushangReduceMotion

    var body: some View {
        ZStack {
            if yushangActive && !yushangReduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { yushangContext in
                    let yushangTime = yushangContext.date.timeIntervalSinceReferenceDate
                    ZStack {
                        ForEach(0..<3) { yushangIndex in
                            let yushangPhase = (yushangTime / 2.4
                                                + Double(yushangIndex) / 3.0)
                                .truncatingRemainder(dividingBy: 1.0)
                            Circle()
                                .stroke(yushangTint.opacity((1 - yushangPhase) * 0.45),
                                        lineWidth: 1)
                                .scaleEffect(0.92 + CGFloat(yushangPhase) * 0.42)
                        }
                    }
                }
            } else {
                ForEach(0..<3) { yushangIndex in
                    Circle()
                        .stroke(yushangTint.opacity(yushangActive ? 0.16 : 0.08), lineWidth: 1)
                        .scaleEffect(0.88 + CGFloat(yushangIndex) * 0.2)
                }
            }

            Circle()
                .fill(RadialGradient(colors: [yushangTint.opacity(yushangActive ? 0.42 : 0.12),
                                              yushangTint.opacity(0.02)],
                                     center: .center,
                                     startRadius: 0,
                                     endRadius: 40))
                .frame(width: 58, height: 58)
                .overlay(Circle().strokeBorder(yushangTint.opacity(0.28), lineWidth: 0.8))

            Image(systemName: "waveform")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(yushangActive ? yushangTint : yushangTint.opacity(0.5))
        }
        .frame(width: 62, height: 62)
    }
}

// MARK: - 分类磁贴

/// 分类入口磁贴：玻璃底 + 色调渐变 + 错峰入场 + 按压回弹。
struct YushangCategoryTile: View {
    let yushangTitle: String
    let yushangSubtitle: String
    let yushangIcon: String
    let yushangTint: Color
    let yushangIndex: Int
    let yushangPalette: YushangPalette

    @Environment(\.accessibilityReduceMotion) private var yushangReduceMotion
    @State private var yushangShown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(LinearGradient(colors: [yushangTint.opacity(0.34),
                                                      yushangTint.opacity(0.10)],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                        .frame(width: 36, height: 36)
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(yushangTint.opacity(0.32), lineWidth: 0.7))
                    Image(systemName: yushangIcon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(yushangTint)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(yushangPalette.yushangTextSecondary.opacity(0.7))
                    .padding(6)
                    .background(Circle().fill(yushangPalette.yushangPanel.opacity(0.7)))
            }

            Text(yushangTitle)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(yushangPalette.yushangText)

            Text(yushangSubtitle)
                .font(.system(size: 11))
                .foregroundColor(yushangPalette.yushangTextSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
        .yushangGlassCard(cornerRadius: 20, tint: yushangTint)
        .opacity(yushangShown ? 1 : 0)
        .offset(y: yushangShown ? 0 : 16)
        .onAppear {
            guard !yushangShown else { return }
            let yushangDelay = yushangReduceMotion ? 0 : Double(yushangIndex) * 0.045
            withAnimation(.spring(response: 0.55, dampingFraction: 0.86)
                .delay(yushangDelay)) {
                yushangShown = true
            }
        }
    }
}

// MARK: - 系统栏玻璃化

/// 底部页签栏透明化：让极光背景透上来，保持整屏玻璃质感。
/// 只改 UITabBar 外观，不动导航与业务逻辑。
enum YushangChrome {
    static func yushangApplyTabBar() {
        let yushangAppearance = UITabBarAppearance()
        yushangAppearance.configureWithTransparentBackground()
        yushangAppearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterial)
        yushangAppearance.backgroundColor = UIColor.clear
        yushangAppearance.shadowColor = UIColor.clear

        UITabBar.appearance().standardAppearance = yushangAppearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = yushangAppearance
        }
    }
}
