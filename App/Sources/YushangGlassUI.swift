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

/// 静态极光背景：底色 + 三团柔光 + 顶部高光，不做漂移动画，避免整屏逐帧重绘拖低帧率。
struct YushangAuroraBackground: View {
    @ObservedObject private var theme = YushangTheme.shared
    @ObservedObject private var yushangBackdrop = YushangBackdropStore.shared

    private var yushangPalette: YushangPalette { theme.yushangPalette }

    var body: some View {
        GeometryReader { yushangGeo in
            let yushangW = yushangGeo.size.width
            let yushangH = yushangGeo.size.height
            let yushangDark = theme.yushangIsDark
            let yushangPreset = yushangBackdrop.preset
            let yushangWarm = yushangPreset.yushangGlowColor(dark: yushangDark)
            let yushangCool = yushangPalette.yushangAccent

            ZStack {
                if let yushangImage = yushangBackdrop.image {
                    // 自定义相册背景：铺满 + 可读性压暗
                    Image(uiImage: yushangImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: yushangW, height: yushangH)
                        .clipped()
                    LinearGradient(colors: [Color.black.opacity(yushangDark ? 0.50 : 0.20),
                                            Color.black.opacity(yushangDark ? 0.70 : 0.34)],
                                   startPoint: .top,
                                   endPoint: .bottom)
                    yushangGlow(yushangWarm, dark: yushangDark, strength: 0.20)
                        .frame(width: yushangW * 1.1, height: yushangW * 1.1)
                        .offset(x: -yushangW * 0.28, y: -yushangH * 0.24)
                } else {
                    LinearGradient(colors: yushangPreset.yushangColors(dark: yushangDark),
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing)

                    yushangGlow(yushangWarm, dark: yushangDark, strength: 0.30)
                        .frame(width: yushangW * 1.15, height: yushangW * 1.15)
                        .offset(x: -yushangW * 0.30, y: -yushangH * 0.26)

                    yushangGlow(yushangCool, dark: yushangDark, strength: 0.20)
                        .frame(width: yushangW * 1.0, height: yushangW * 1.0)
                        .offset(x: yushangW * 0.36, y: -yushangH * 0.02)

                    yushangGlow(Color(red: 0.72, green: 0.52, blue: 0.46),
                                dark: yushangDark, strength: 0.16)
                        .frame(width: yushangW * 0.95, height: yushangW * 0.95)
                        .offset(x: -yushangW * 0.10, y: yushangH * 0.40)
                }

                // 顶部高光，让玻璃卡边缘更透
                LinearGradient(colors: [Color.white.opacity(yushangDark ? 0.07 : 0.40),
                                        Color.white.opacity(0)],
                               startPoint: .top,
                               endPoint: .center)
            }
            .ignoresSafeArea()
        }
    }

    private func yushangGlow(_ color: Color, dark: Bool, strength: Double) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(dark ? strength * 0.42 : strength * 0.55),
                                          color.opacity(0)],
                                 center: .center,
                                 startRadius: 0,
                                 endRadius: 320))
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
                    // 用半透明渐变代替实时材质：视觉接近，滚动时不再逐帧重算模糊
                    shape.fill(
                        LinearGradient(colors: [theme.yushangPalette.yushangPanel.opacity(yushangDark ? 0.72 : 0.82),
                                                theme.yushangPalette.yushangPanelAlt.opacity(yushangDark ? 0.55 : 0.64)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing)
                    )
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
            // 阴影压薄：卡片多时逐帧重算阴影是滚动掉帧的主要来源之一
            .shadow(color: theme.yushangPalette.yushangShadow.opacity(yushangDark ? 0.30 : 0.12),
                    radius: 5, x: 0, y: 3)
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
            // 只扫两遍：持续 repeatForever 会让标题文字逐帧重新栅格化，明显掉帧
            withAnimation(.easeInOut(duration: 2.4).repeatCount(2, autoreverses: false)) {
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
    @State private var yushangPulse = false

    var body: some View {
        ZStack {
            // 静态光环：不再用 TimelineView 每帧重算，避免语音页持续掉帧
            ForEach(0..<3) { yushangIndex in
                Circle()
                    .stroke(yushangTint.opacity(yushangActive ? 0.16 : 0.08), lineWidth: 1)
                    .scaleEffect(0.88 + CGFloat(yushangIndex) * 0.2)
            }

            // 呼吸脉冲交给 Core Animation 渲染服务器，SwiftUI body 不参与逐帧重算
            if yushangActive && !yushangReduceMotion {
                Circle()
                    .stroke(yushangTint.opacity(0.32), lineWidth: 1)
                    .scaleEffect(yushangPulse ? 1.34 : 0.88)
                    .opacity(yushangPulse ? 0 : 1)
                    .animation(.easeOut(duration: 2.0).repeatForever(autoreverses: false),
                               value: yushangPulse)
                    .onAppear { yushangPulse = true }
                    .onDisappear { yushangPulse = false }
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

// MARK: - 自定义背景

/// 内置背景预设：暗色 / 浅色各一套渐变，选中即全局生效。
enum YushangBackdropPreset: String, CaseIterable, Identifiable {
    case aurora, dawn, forest, ocean, graphite, rose

    var id: String { rawValue }

    var yushangTitle: String {
        switch self {
        case .aurora: return "极光"
        case .dawn: return "晨曦"
        case .forest: return "森林"
        case .ocean: return "深海"
        case .graphite: return "石墨"
        case .rose: return "玫瑰"
        }
    }

    func yushangColors(dark: Bool) -> [Color] {
        switch self {
        case .aurora:
            return dark ? [Color(red: 0.055, green: 0.082, blue: 0.149),
                           Color(red: 0.102, green: 0.141, blue: 0.220)]
                        : [Color(red: 0.933, green: 0.953, blue: 1.0),
                           Color(red: 0.863, green: 0.902, blue: 0.973)]
        case .dawn:
            return dark ? [Color(red: 0.102, green: 0.078, blue: 0.125),
                           Color(red: 0.165, green: 0.106, blue: 0.141)]
                        : [Color(red: 1.0, green: 0.945, blue: 0.925),
                           Color(red: 0.965, green: 0.875, blue: 0.847)]
        case .forest:
            return dark ? [Color(red: 0.051, green: 0.102, blue: 0.082),
                           Color(red: 0.086, green: 0.157, blue: 0.122)]
                        : [Color(red: 0.925, green: 0.969, blue: 0.937),
                           Color(red: 0.851, green: 0.929, blue: 0.886)]
        case .ocean:
            return dark ? [Color(red: 0.039, green: 0.094, blue: 0.133),
                           Color(red: 0.071, green: 0.165, blue: 0.220)]
                        : [Color(red: 0.914, green: 0.965, blue: 0.984),
                           Color(red: 0.835, green: 0.918, blue: 0.953)]
        case .graphite:
            return dark ? [Color(red: 0.067, green: 0.071, blue: 0.078),
                           Color(red: 0.110, green: 0.118, blue: 0.133)]
                        : [Color(red: 0.949, green: 0.953, blue: 0.961),
                           Color(red: 0.894, green: 0.902, blue: 0.918)]
        case .rose:
            return dark ? [Color(red: 0.122, green: 0.071, blue: 0.094),
                           Color(red: 0.173, green: 0.102, blue: 0.133)]
                        : [Color(red: 1.0, green: 0.941, blue: 0.957),
                           Color(red: 0.969, green: 0.863, blue: 0.898)]
        }
    }

    func yushangGlowColor(dark: Bool) -> Color {
        switch self {
        case .aurora: return dark ? Color(red: 0.86, green: 0.72, blue: 0.52)
                                  : Color(red: 0.55, green: 0.40, blue: 0.22)
        case .dawn: return dark ? Color(red: 0.92, green: 0.55, blue: 0.40)
                                : Color(red: 0.88, green: 0.45, blue: 0.32)
        case .forest: return dark ? Color(red: 0.36, green: 0.78, blue: 0.55)
                                  : Color(red: 0.20, green: 0.55, blue: 0.38)
        case .ocean: return dark ? Color(red: 0.35, green: 0.70, blue: 0.88)
                                 : Color(red: 0.18, green: 0.48, blue: 0.70)
        case .graphite: return dark ? Color(red: 0.66, green: 0.70, blue: 0.78)
                                    : Color(red: 0.42, green: 0.46, blue: 0.54)
        case .rose: return dark ? Color(red: 0.92, green: 0.52, blue: 0.66)
                                : Color(red: 0.78, green: 0.32, blue: 0.48)
        }
    }
}

/// 背景设置存储：预设持久化到 UserDefaults，相册图写入沙盒文件。
final class YushangBackdropStore: ObservableObject {
    static let shared = YushangBackdropStore()

    @Published private(set) var preset: YushangBackdropPreset
    @Published private(set) var image: UIImage?

    private let yushangPresetKey = "yushang_backdrop_preset"
    private let yushangImageName = "yushang_backdrop.jpg"

    private var yushangImageURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent(yushangImageName)
    }

    private init() {
        let raw = UserDefaults.standard.string(forKey: "yushang_backdrop_preset") ?? ""
        preset = YushangBackdropPreset(rawValue: raw) ?? .aurora
        image = UIImage(contentsOfFile: yushangImageURL.path)
    }

    func yushangSetPreset(_ value: YushangBackdropPreset) {
        preset = value
        UserDefaults.standard.set(value.rawValue, forKey: yushangPresetKey)
        yushangClearImage()
    }

    func yushangSetImage(_ source: UIImage) {
        let image = yushangDownscaled(source)
        guard let data = image.jpegData(compressionQuality: 0.86) else { return }
        try? data.write(to: yushangImageURL, options: .atomic)
        self.image = image
        YushangDiag.shared.log("自定义背景已更新")
    }

    func yushangReset() {
        preset = .aurora
        UserDefaults.standard.set(YushangBackdropPreset.aurora.rawValue, forKey: yushangPresetKey)
        yushangClearImage()
        YushangDiag.shared.log("自定义背景已恢复默认")
    }

    private func yushangClearImage() {
        if FileManager.default.fileExists(atPath: yushangImageURL.path) {
            try? FileManager.default.removeItem(at: yushangImageURL)
        }
        image = nil
    }

    private func yushangDownscaled(_ image: UIImage, maxSide: CGFloat = 1600) -> UIImage {
        let side = max(image.size.width, image.size.height)
        guard side > maxSide, side > 0 else { return image }
        let scale = maxSide / side
        let target = CGSize(width: image.size.width * scale,
                            height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// 相册选图（UIImagePickerController，兼容 iOS 15）。
struct YushangPhotoPicker: UIViewControllerRepresentable {
    var yushangOnPick: (UIImage) -> Void

    @Environment(\.presentationMode) private var yushangPresentation

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.delegate = context.coordinator
        // 关闭系统正方形裁剪：直接导入整张原图
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let yushangParent: YushangPhotoPicker

        init(_ parent: YushangPhotoPicker) {
            yushangParent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.editedImage] as? UIImage ?? info[.originalImage] as? UIImage {
                yushangParent.yushangOnPick(image)
            }
            yushangParent.yushangPresentation.wrappedValue.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            yushangParent.yushangPresentation.wrappedValue.dismiss()
        }
    }
}

// MARK: - 全局左滑返回

/// 让隐藏导航栏的 NavigationView 重新获得系统边缘左滑返回手势。
/// 放在被 push 的页面根视图上即可，导航栈只有一页时自动禁用，避免根页误触发。
final class YushangSwipeBackCoordinator: NSObject, UIGestureRecognizerDelegate {
    weak var yushangNavigation: UINavigationController?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        (yushangNavigation?.viewControllers.count ?? 0) > 1
    }
}

final class YushangSwipeBackHost: UIViewController {
    weak var yushangCoordinator: YushangSwipeBackCoordinator?

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        yushangAttach()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        yushangAttach()
    }

    func yushangAttach() {
        var yushangCursor: UIViewController? = self
        while let yushangCurrent = yushangCursor {
            if let yushangNav = yushangCurrent.navigationController {
                yushangCoordinator?.yushangNavigation = yushangNav
                yushangNav.interactivePopGestureRecognizer?.delegate = yushangCoordinator
                yushangNav.interactivePopGestureRecognizer?.isEnabled = true
                return
            }
            yushangCursor = yushangCurrent.parent
        }
    }
}

struct YushangSwipeBackEnabler: UIViewControllerRepresentable {
    func makeCoordinator() -> YushangSwipeBackCoordinator { YushangSwipeBackCoordinator() }

    func makeUIViewController(context: Context) -> YushangSwipeBackHost {
        let yushangHost = YushangSwipeBackHost()
        yushangHost.view.backgroundColor = .clear
        yushangHost.yushangCoordinator = context.coordinator
        DispatchQueue.main.async { yushangHost.yushangAttach() }
        return yushangHost
    }

    func updateUIViewController(_ uiViewController: YushangSwipeBackHost, context: Context) {
        uiViewController.yushangCoordinator = context.coordinator
        DispatchQueue.main.async { uiViewController.yushangAttach() }
    }
}

extension View {
    /// 全局左滑返回：加到被 push 页面的根视图上。
    func yushangSwipeBack() -> some View {
        background(YushangSwipeBackEnabler().frame(width: 1, height: 1))
    }
}

// MARK: - 远程图标（精灵头像 / 蛋 / 色卡）

/// 图标缓存：内存 NSCache + 磁盘 URLCache。滚动列表时不重复下载，也不会闪白。
final class YushangIconCache {
    static let shared = YushangIconCache()

    private let yushangMemory = NSCache<NSURL, UIImage>()
    private let yushangSession: URLSession

    private init() {
        let yushangConfig = URLSessionConfiguration.default
        yushangConfig.requestCachePolicy = .returnCacheDataElseLoad
        yushangConfig.urlCache = URLCache(memoryCapacity: 16 * 1024 * 1024,
                                          diskCapacity: 128 * 1024 * 1024,
                                          diskPath: "yushang_icons")
        yushangSession = URLSession(configuration: yushangConfig)
        yushangMemory.countLimit = 500
    }

    func yushangCached(_ url: URL) -> UIImage? {
        yushangMemory.object(forKey: url as NSURL)
    }

    func yushangLoad(_ url: URL, completion: @escaping (UIImage?) -> Void) {
        if let yushangHit = yushangCached(url) {
            completion(yushangHit)
            return
        }
        yushangSession.dataTask(with: url) { [weak self] data, _, _ in
            let yushangImage = data.flatMap { UIImage(data: $0) }
            if let yushangImage {
                self?.yushangMemory.setObject(yushangImage, forKey: url as NSURL)
            }
            DispatchQueue.main.async { completion(yushangImage) }
        }.resume()
    }
}

/// 固定尺寸的远程图标；加载失败或未命中时显示 SF Symbol 兜底，避免行高跳动。
struct YushangRemoteIcon: View {
    let yushangURL: URL?
    let yushangTint: Color
    let yushangFallback: String
    var yushangSize: CGFloat = 40

    @State private var yushangImage: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: yushangSize * 0.28, style: .continuous)
                .fill(yushangTint.opacity(0.12))
            RoundedRectangle(cornerRadius: yushangSize * 0.28, style: .continuous)
                .strokeBorder(yushangTint.opacity(0.22), lineWidth: 0.6)
            if let yushangImage {
                Image(uiImage: yushangImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(2)
            } else {
                Image(systemName: yushangFallback)
                    .font(.system(size: yushangSize * 0.4, weight: .semibold))
                    .foregroundColor(yushangTint.opacity(0.55))
            }
        }
        .frame(width: yushangSize, height: yushangSize)
        .onAppear { yushangLoadIfNeeded() }
        .onChange(of: yushangURL) { _ in
            yushangImage = nil
            yushangLoadIfNeeded()
        }
    }

    private func yushangLoadIfNeeded() {
        guard yushangImage == nil, let yushangURL else { return }
        if let yushangHit = YushangIconCache.shared.yushangCached(yushangURL) {
            yushangImage = yushangHit
            return
        }
        YushangIconCache.shared.yushangLoad(yushangURL) { yushangLoaded in
            if let yushangLoaded { yushangImage = yushangLoaded }
        }
    }
}
