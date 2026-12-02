import UIKit

/// PiP 卡片绘制器：不走 SwiftUI 视图快照（drawHierarchy 在 iOS 16 半透明离屏挂载下常取到空内容），
/// 直接用 Core Graphics/UIKit 文本绘制 640x360 位图，确定性最高。
enum YushangCardRenderer {

    static let yushangWidth: CGFloat = 640
    static let yushangHeight: CGFloat = 360

    static func yushangImage(data: FloatData) -> UIImage {
        let size = CGSize(width: yushangWidth, height: yushangHeight)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            yushangDraw(data: data, size: size)
        }
    }

    static func yushangDraw(data: FloatData, size: CGSize) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let bounds = CGRect(origin: .zero, size: size)

        // 背景渐变：中性石墨（PiP 常驻游戏之上，固定深色玻璃底）
        let colors = [UIColor(red: 0.065, green: 0.068, blue: 0.072, alpha: 1).cgColor,
                      UIColor(red: 0.115, green: 0.113, blue: 0.11, alpha: 1).cgColor]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: colors as CFArray,
                                     locations: [0, 1]) {
            ctx.saveGState()
            let path = UIBezierPath(roundedRect: bounds, cornerRadius: 18)
            path.addClip()
            ctx.drawLinearGradient(gradient,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: size.width, y: size.height),
                                   options: [])
            ctx.restoreGState()
        }

        // 边框
        let border = UIBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 18)
        UIColor.white.withAlphaComponent(0.14).setStroke()
        border.lineWidth = 1
        border.stroke()

        // 标题行
        let accent = UIColor(red: 0.85, green: 0.72, blue: 0.42, alpha: 1)
        accent.setFill()
        UIBezierPath(ovalIn: CGRect(x: 16, y: 22, width: 10, height: 10)).fill()

        let titleAttr: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 17, weight: .semibold),
            .foregroundColor: UIColor(red: 0.94, green: 0.93, blue: 0.90, alpha: 1)
        ]
        ("小野 · 附近" as NSString).draw(at: CGPoint(x: 34, y: 17), withAttributes: titleAttr)

        if data.rare == true {
            yushangDrawBadge(ctx: ctx,
                             text: "稀有",
                             rightEdge: size.width - 16,
                             y: 18,
                             background: UIColor(red: 0.9, green: 0.3, blue: 0.35, alpha: 1),
                             foreground: .white,
                             font: UIFont.systemFont(ofSize: 12, weight: .bold))
        }

        // 行区
        if data.rows.isEmpty {
            let emptyAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14),
                .foregroundColor: UIColor.white.withAlphaComponent(0.4)
            ]
            let text = "暂无附近数据" as NSString
            let sz = text.size(withAttributes: emptyAttr)
            text.draw(at: CGPoint(x: (size.width - sz.width) / 2,
                                  y: (size.height - sz.height) / 2),
                      withAttributes: emptyAttr)
            return
        }

        let nameAttr: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 14, weight: .medium),
            .foregroundColor: UIColor(red: 0.94, green: 0.93, blue: 0.90, alpha: 1)
        ]
        let staleNameAttr: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 14, weight: .medium),
            .foregroundColor: UIColor.white.withAlphaComponent(0.45)
        ]

        var y: CGFloat = 52
        for row in data.rows.prefix(6) {
            let dotRect = CGRect(x: 16, y: y + 8, width: 7, height: 7)
            let dotColor: UIColor
            if row.rare == true {
                dotColor = UIColor(red: 0.9, green: 0.3, blue: 0.35, alpha: 1)
            } else if row.stale == true {
                dotColor = UIColor.white.withAlphaComponent(0.25)
            } else {
                dotColor = accent
            }
            dotColor.setFill()
            UIBezierPath(ovalIn: dotRect).fill()

            let name = (row.name ?? row.key ?? "-") as NSString
            let attr = (row.stale == true) ? staleNameAttr : nameAttr
            name.draw(at: CGPoint(x: 32, y: y + 2), withAttributes: attr)

            var right: CGFloat = size.width - 16
            if row.voice100 == true {
                let label = (row.voice100Label ?? "±100dB")
                let w = yushangDrawBadge(ctx: ctx,
                                         text: label,
                                         rightEdge: right,
                                         y: y + 3,
                                         background: UIColor.white.withAlphaComponent(0.08),
                                         foreground: UIColor(red: 1.0, green: 0.8, blue: 0.4, alpha: 1),
                                         font: UIFont.systemFont(ofSize: 12, weight: .semibold))
                right -= (w + 8)
            }
            if let weight = row.weightPct {
                let w = yushangDrawBadge(ctx: ctx,
                                         text: "体重 \(Int(weight))%",
                                         rightEdge: right,
                                         y: y + 3,
                                         background: UIColor.white.withAlphaComponent(0.08),
                                         foreground: UIColor(red: 0.82, green: 0.68, blue: 0.52, alpha: 1),
                                         font: UIFont.systemFont(ofSize: 12, weight: .semibold))
                right -= (w + 8)
            }
            y += 36
        }
    }

    /// 右对齐胶囊标签，返回其宽度
    @discardableResult
    static func yushangDrawBadge(ctx: CGContext,
                                 text: String,
                                 rightEdge: CGFloat,
                                 y: CGFloat,
                                 background: UIColor,
                                 foreground: UIColor,
                                 font: UIFont) -> CGFloat {
        let attr: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: foreground]
        let str = text as NSString
        let sz = str.size(withAttributes: attr)
        let padH: CGFloat = 7
        let w = sz.width + padH * 2
        let h = sz.height + 4
        let rect = CGRect(x: rightEdge - w, y: y, width: w, height: h)
        background.setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: 6).fill()
        str.draw(at: CGPoint(x: rect.minX + padH, y: rect.minY + 2), withAttributes: attr)
        return w
    }
}
