//
//  CustomDatasetViewController.swift
//  NNPlayground
//
//  手绘数据分布编辑器：支持蓝/橙两类样本绘制、橡皮擦、三档散布笔刷、撤销/清空与实时缩略图。
//

import UIKit

private func drawLocalized(_ key: String) -> String {
    return NSLocalizedString(key, comment: "")
}

private enum CustomDrawTool: Int {
    case blue = 0
    case orange = 1
    case eraser = 2
}

private enum CustomBrushSpread: Int {
    case fine = 0
    case medium = 1
    case wide = 2

    var tapCount: Int {
        switch self {
        case .fine: return 1
        case .medium: return 2
        case .wide: return 4
        }
    }

    var dragCount: Int {
        switch self {
        case .fine: return 1
        case .medium: return 2
        case .wide: return 3
        }
    }

    var sigma: Double {
        switch self {
        case .fine: return 0.0
        case .medium: return 0.045
        case .wide: return 0.10
        }
    }

    var dragStep: Double {
        switch self {
        case .fine: return 0.055
        case .medium: return 0.055
        case .wide: return 0.06
        }
    }

    var eraserRadius: Double {
        switch self {
        case .fine: return 0.08
        case .medium: return 0.12
        case .wide: return 0.18
        }
    }
}

private struct CustomDataPoint: Equatable {
    var x1: Double
    var x2: Double
    var y: Double
}

// MARK: - 坐标转换、缩略图渲染与持久化工具

@objcMembers final class CustomDatasetHelper: NSObject {
    static let maxPointCount = 600
    static let coordinateLimit: Double = 0.98
    private static let storageKey = "NNPlayground.CustomDatasetPoints.v1"

    private static let blueColor = UIColor(red: 8/255.0, green: 119/255.0, blue: 189/255.0, alpha: 1.0)
    private static let orangeColor = UIColor(red: 245/255.0, green: 147/255.0, blue: 34/255.0, alpha: 1.0)
    private static let accentDarkColor = UIColor(red: 24/255.0, green: 61/255.0, blue: 78/255.0, alpha: 1.0)

    static func normalizedPoint(from location: CGPoint, in bounds: CGRect) -> CGPoint {
        guard bounds.width > 0, bounds.height > 0 else {
            return .zero
        }
        let halfW = Double(bounds.width) / 2.0
        let halfH = Double(bounds.height) / 2.0
        let rawX1 = (Double(location.x - bounds.minX) - halfW) / halfW
        let rawX2 = (halfH - Double(location.y - bounds.minY)) / halfH
        let x1 = max(-coordinateLimit, min(coordinateLimit, rawX1))
        let x2 = max(-coordinateLimit, min(coordinateLimit, rawX2))
        return CGPoint(x: x1, y: x2)
    }

    static func viewPoint(fromX1 x1: Double, x2: Double, in bounds: CGRect) -> CGPoint {
        let halfW = Double(bounds.width) / 2.0
        let halfH = Double(bounds.height) / 2.0
        let px = Double(bounds.minX) + halfW * (1.0 + x1)
        let py = Double(bounds.minY) + halfH * (1.0 - x2)
        return CGPoint(x: px, y: py)
    }

    static func renderThumbnail(x1: [NSNumber], x2: [NSNumber], y: [NSNumber], size: CGFloat = 200) -> UIImage {
        let side = max(60, size)
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: rect.size, format: format)
        let count = min(x1.count, min(x2.count, y.count))

        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor.white.setFill()
            cg.fill(rect)

            // 淡色网格与坐标轴
            cg.setStrokeColor(UIColor(white: 0.90, alpha: 1.0).cgColor)
            cg.setLineWidth(max(1.0, side * 0.008))
            for i in 1...3 {
                let offset = side * CGFloat(i) / 4.0
                cg.move(to: CGPoint(x: offset, y: 0))
                cg.addLine(to: CGPoint(x: offset, y: side))
                cg.move(to: CGPoint(x: 0, y: offset))
                cg.addLine(to: CGPoint(x: side, y: offset))
            }
            cg.strokePath()

            cg.setStrokeColor(UIColor(white: 0.78, alpha: 1.0).cgColor)
            cg.setLineWidth(max(1.2, side * 0.01))
            cg.move(to: CGPoint(x: side / 2.0, y: 0))
            cg.addLine(to: CGPoint(x: side / 2.0, y: side))
            cg.move(to: CGPoint(x: 0, y: side / 2.0))
            cg.addLine(to: CGPoint(x: side, y: side / 2.0))
            cg.strokePath()

            if count >= 2 {
                let radius = max(3.2, side * 0.025)
                let border = max(0.9, side * 0.007)
                for i in 0..<count {
                    let vx1 = x1[i].doubleValue
                    let vx2 = x2[i].doubleValue
                    let vy = y[i].doubleValue
                    guard vx1.isFinite, vx2.isFinite, vy.isFinite else { continue }
                    let p = viewPoint(fromX1: vx1, x2: vx2, in: rect)
                    let outer = CGRect(x: p.x - radius - border, y: p.y - radius - border, width: (radius + border) * 2, height: (radius + border) * 2)
                    UIColor(white: 0.92, alpha: 1.0).setFill()
                    cg.fillEllipse(in: outer)
                    let inner = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                    (vy > 0 ? blueColor : orangeColor).setFill()
                    cg.fillEllipse(in: inner)
                }

                // 右下角叠小画笔角标表示可再次编辑
                let badgeSize = side * 0.28
                let badgeMargin = side * 0.05
                let badgeRect = CGRect(x: side - badgeSize - badgeMargin, y: side - badgeSize - badgeMargin, width: badgeSize, height: badgeSize)
                UIColor.white.withAlphaComponent(0.94).setFill()
                cg.fillEllipse(in: badgeRect)
                accentDarkColor.withAlphaComponent(0.22).setStroke()
                cg.setLineWidth(max(1.2, side * 0.012))
                cg.strokeEllipse(in: badgeRect.insetBy(dx: 1, dy: 1))
                drawBrushSymbol(in: badgeRect.insetBy(dx: badgeSize * 0.2, dy: badgeSize * 0.2), color: accentDarkColor)
            } else {
                // 空态默认图标：蓝橙示意波浪散点 + 中心画笔标志
                let sampleBlue: [(Double, Double)] = [
                    (-0.62, 0.36), (-0.42, 0.56), (-0.18, 0.42), (-0.50, 0.14),
                    (0.18, -0.34), (0.44, -0.52), (0.64, -0.26)
                ]
                let sampleOrange: [(Double, Double)] = [
                    (0.20, 0.50), (0.46, 0.34), (0.62, 0.58),
                    (-0.64, -0.36), (-0.40, -0.56), (-0.18, -0.34), (-0.50, -0.14)
                ]
                let r = side * 0.042
                for (sx, sy) in sampleBlue {
                    let p = viewPoint(fromX1: sx, x2: sy, in: rect)
                    blueColor.withAlphaComponent(0.85).setFill()
                    cg.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                }
                for (sx, sy) in sampleOrange {
                    let p = viewPoint(fromX1: sx, x2: sy, in: rect)
                    orangeColor.withAlphaComponent(0.85).setFill()
                    cg.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                }

                let badgeSize = side * 0.42
                let badgeRect = CGRect(x: (side - badgeSize) / 2.0, y: (side - badgeSize) / 2.0, width: badgeSize, height: badgeSize)
                UIColor.white.withAlphaComponent(0.95).setFill()
                cg.fillEllipse(in: badgeRect)
                accentDarkColor.withAlphaComponent(0.25).setStroke()
                cg.setLineWidth(max(2.0, side * 0.015))
                cg.strokeEllipse(in: badgeRect)
                drawBrushSymbol(in: badgeRect.insetBy(dx: badgeSize * 0.22, dy: badgeSize * 0.22), color: accentDarkColor)
            }
        }
    }

    private static func drawBrushSymbol(in rect: CGRect, color: UIColor) {
        let config = UIImage.SymbolConfiguration(pointSize: rect.width * 0.9, weight: .semibold)
        let symbol = UIImage(systemName: "hand.draw", withConfiguration: config)
            ?? UIImage(systemName: "scribble.variable", withConfiguration: config)
            ?? UIImage(systemName: "pencil", withConfiguration: config)
        guard let img = symbol?.withTintColor(color, renderingMode: .alwaysOriginal) else { return }
        let aspect = img.size.height > 0 ? img.size.width / img.size.height : 1.0
        var drawRect = rect
        if aspect > 1.0 {
            let h = rect.width / aspect
            drawRect = CGRect(x: rect.minX, y: rect.midY - h / 2.0, width: rect.width, height: h)
        } else {
            let w = rect.height * aspect
            drawRect = CGRect(x: rect.midX - w / 2.0, y: rect.minY, width: w, height: rect.height)
        }
        img.draw(in: drawRect)
    }

    static func savePoints(x1: [NSNumber], x2: [NSNumber], y: [NSNumber]) {
        guard x1.count == x2.count, x1.count == y.count else { return }
        let count = min(x1.count, maxPointCount)
        var savedX1: [Double] = []
        var savedX2: [Double] = []
        var savedY: [Double] = []
        savedX1.reserveCapacity(count)
        savedX2.reserveCapacity(count)
        savedY.reserveCapacity(count)
        for i in 0..<count {
            let vx1 = x1[i].doubleValue
            let vx2 = x2[i].doubleValue
            let vy = y[i].doubleValue
            guard vx1.isFinite, vx2.isFinite, vy.isFinite else { continue }
            savedX1.append(max(-coordinateLimit, min(coordinateLimit, vx1)))
            savedX2.append(max(-coordinateLimit, min(coordinateLimit, vx2)))
            savedY.append(vy > 0 ? 1.0 : -1.0)
        }
        let payload: [String: [Double]] = ["x1": savedX1, "x2": savedX2, "y": savedY]
        UserDefaults.standard.set(payload, forKey: storageKey)
    }

    static func loadSavedPoints() -> [String: [NSNumber]]? {
        guard let raw = UserDefaults.standard.dictionary(forKey: storageKey),
              let rawX1 = raw["x1"] as? [Double],
              let rawX2 = raw["x2"] as? [Double],
              let rawY = raw["y"] as? [Double],
              rawX1.count == rawX2.count,
              rawX1.count == rawY.count,
              !rawX1.isEmpty else {
            return nil
        }
        let count = min(rawX1.count, maxPointCount)
        var x1: [NSNumber] = []
        var x2: [NSNumber] = []
        var y: [NSNumber] = []
        x1.reserveCapacity(count)
        x2.reserveCapacity(count)
        y.reserveCapacity(count)
        for i in 0..<count {
            let vx1 = rawX1[i]
            let vx2 = rawX2[i]
            let vy = rawY[i]
            guard vx1.isFinite, vx2.isFinite, vy.isFinite else { return nil }
            x1.append(NSNumber(value: max(-coordinateLimit, min(coordinateLimit, vx1))))
            x2.append(NSNumber(value: max(-coordinateLimit, min(coordinateLimit, vx2))))
            y.append(NSNumber(value: vy > 0 ? 1.0 : -1.0))
        }
        return ["x1": x1, "x2": x2, "y": y]
    }
}

// MARK: - 1:1 交互绘图画布

private final class DrawDataCanvasView: UIView {
    private static let maxUndoDepth = 30
    private let blueColor = UIColor(red: 8/255.0, green: 119/255.0, blue: 189/255.0, alpha: 1.0)
    private let orangeColor = UIColor(red: 245/255.0, green: 147/255.0, blue: 34/255.0, alpha: 1.0)

    var tool: CustomDrawTool = .blue
    var brushSpread: CustomBrushSpread = .medium
    var onPointsChanged: (() -> Void)?

    private(set) var points: [CustomDataPoint] = []
    private var undoStack: [[CustomDataPoint]] = []
    private var lastTouchNormalized: CGPoint?
    private var lastIndicatorPoint: CGPoint?
    private var strokeStartSnapshot: [CustomDataPoint]?
    private var strokeMutated = false

    var canUndo: Bool {
        return !undoStack.isEmpty
    }

    var blueCount: Int {
        return points.reduce(0) { $0 + ($1.y > 0 ? 1 : 0) }
    }

    var orangeCount: Int {
        return points.reduce(0) { $0 + ($1.y <= 0 ? 1 : 0) }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        isMultipleTouchEnabled = false
        layer.cornerRadius = 10
        layer.borderWidth = 1.5
        layer.borderColor = UIColor(white: 0.15, alpha: 0.28).cgColor
        clipsToBounds = true
        accessibilityIdentifier = "drawCanvasView"
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func loadInitialPoints(x1: [NSNumber], x2: [NSNumber], y: [NSNumber]) {
        let count = min(min(x1.count, min(x2.count, y.count)), CustomDatasetHelper.maxPointCount)
        points = []
        points.reserveCapacity(count)
        for i in 0..<count {
            let vx1 = x1[i].doubleValue
            let vx2 = x2[i].doubleValue
            let vy = y[i].doubleValue
            guard vx1.isFinite, vx2.isFinite, vy.isFinite else { continue }
            points.append(CustomDataPoint(
                x1: max(-CustomDatasetHelper.coordinateLimit, min(CustomDatasetHelper.coordinateLimit, vx1)),
                x2: max(-CustomDatasetHelper.coordinateLimit, min(CustomDatasetHelper.coordinateLimit, vx2)),
                y: vy > 0 ? 1.0 : -1.0
            ))
        }
        undoStack.removeAll()
        setNeedsDisplay()
        onPointsChanged?()
    }

    @discardableResult
    func addSinglePoint(x1: Double, x2: Double, y: Double, pushUndo: Bool) -> Bool {
        guard points.count < CustomDatasetHelper.maxPointCount, x1.isFinite, x2.isFinite, y.isFinite else {
            return false
        }
        if pushUndo {
            pushUndoSnapshot(points)
        }
        let clampedX1 = max(-CustomDatasetHelper.coordinateLimit, min(CustomDatasetHelper.coordinateLimit, x1))
        let clampedX2 = max(-CustomDatasetHelper.coordinateLimit, min(CustomDatasetHelper.coordinateLimit, x2))
        points.append(CustomDataPoint(x1: clampedX1, x2: clampedX2, y: y > 0 ? 1.0 : -1.0))
        setNeedsDisplay()
        onPointsChanged?()
        return true
    }

    @discardableResult
    func erasePoints(nearX1 x1: Double, x2: Double, radius: Double, pushUndo: Bool) -> Int {
        guard x1.isFinite, x2.isFinite, radius > 0 else { return 0 }
        let before = points
        let remaining = points.filter { hypot($0.x1 - x1, $0.x2 - x2) > radius }
        let removed = before.count - remaining.count
        if removed > 0 {
            if pushUndo {
                pushUndoSnapshot(before)
            }
            points = remaining
            setNeedsDisplay()
            onPointsChanged?()
        }
        return removed
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        points = previous
        setNeedsDisplay()
        onPointsChanged?()
    }

    func clear() {
        guard !points.isEmpty else { return }
        pushUndoSnapshot(points)
        points.removeAll()
        setNeedsDisplay()
        onPointsChanged?()
    }

    private func pushUndoSnapshot(_ snapshot: [CustomDataPoint]) {
        undoStack.append(snapshot)
        if undoStack.count > Self.maxUndoDepth {
            undoStack.removeFirst(undoStack.count - Self.maxUndoDepth)
        }
    }

    private func gaussianRandom(sigma: Double) -> Double {
        guard sigma > 0 else { return 0 }
        let u1 = max(1e-7, Double.random(in: 0..<1))
        let u2 = Double.random(in: 0..<1)
        return sqrt(-2.0 * log(u1)) * cos(2.0 * .pi * u2) * sigma
    }

    private func stampPoints(at norm: CGPoint, count: Int, label: Double) -> Bool {
        var added = false
        for idx in 0..<count {
            if points.count >= CustomDatasetHelper.maxPointCount { break }
            let jitterX = (idx == 0 && brushSpread == .fine) ? 0.0 : gaussianRandom(sigma: brushSpread.sigma)
            let jitterY = (idx == 0 && brushSpread == .fine) ? 0.0 : gaussianRandom(sigma: brushSpread.sigma)
            let x1 = max(-CustomDatasetHelper.coordinateLimit, min(CustomDatasetHelper.coordinateLimit, Double(norm.x) + jitterX))
            let x2 = max(-CustomDatasetHelper.coordinateLimit, min(CustomDatasetHelper.coordinateLimit, Double(norm.y) + jitterY))
            points.append(CustomDataPoint(x1: x1, x2: x2, y: label))
            added = true
        }
        return added
    }

    private func eraseAlongSegment(from start: CGPoint, to end: CGPoint, radius: Double) -> Bool {
        let sx = Double(start.x), sy = Double(start.y)
        let ex = Double(end.x), ey = Double(end.y)
        let dx = ex - sx, dy = ey - sy
        let lenSq = dx * dx + dy * dy
        let beforeCount = points.count
        points.removeAll { pt in
            let t: Double
            if lenSq > 1e-12 {
                t = max(0.0, min(1.0, ((pt.x1 - sx) * dx + (pt.x2 - sy) * dy) / lenSq))
            } else {
                t = 0.0
            }
            let cx = sx + t * dx
            let cy = sy + t * dy
            return hypot(pt.x1 - cx, pt.x2 - cy) <= radius
        }
        return points.count != beforeCount
    }

    // MARK: - 触摸处理

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let loc = touch.location(in: self)
        let norm = CustomDatasetHelper.normalizedPoint(from: loc, in: bounds)
        strokeStartSnapshot = points
        strokeMutated = false
        lastTouchNormalized = norm
        lastIndicatorPoint = loc

        switch tool {
        case .blue:
            if stampPoints(at: norm, count: brushSpread.tapCount, label: 1.0) {
                strokeMutated = true
            }
        case .orange:
            if stampPoints(at: norm, count: brushSpread.tapCount, label: -1.0) {
                strokeMutated = true
            }
        case .eraser:
            if eraseAlongSegment(from: norm, to: norm, radius: brushSpread.eraserRadius) {
                strokeMutated = true
            }
        }
        setNeedsDisplay()
        if strokeMutated {
            onPointsChanged?()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let loc = touch.location(in: self)
        let norm = CustomDatasetHelper.normalizedPoint(from: loc, in: bounds)
        let prev = lastTouchNormalized ?? norm
        lastIndicatorPoint = loc

        var changed = false
        switch tool {
        case .blue, .orange:
            let label = (tool == .blue) ? 1.0 : -1.0
            let dist = hypot(Double(norm.x - prev.x), Double(norm.y - prev.y))
            let step = brushSpread.dragStep
            if dist >= step {
                let segments = max(1, Int(floor(dist / step)))
                for i in 1...segments {
                    let frac = Double(i) / Double(segments)
                    let ix = Double(prev.x) + Double(norm.x - prev.x) * frac
                    let iy = Double(prev.y) + Double(norm.y - prev.y) * frac
                    if stampPoints(at: CGPoint(x: ix, y: iy), count: brushSpread.dragCount, label: label) {
                        changed = true
                    }
                }
                lastTouchNormalized = norm
            }
        case .eraser:
            if eraseAlongSegment(from: prev, to: norm, radius: brushSpread.eraserRadius) {
                changed = true
            }
            lastTouchNormalized = norm
        }

        if changed {
            strokeMutated = true
            onPointsChanged?()
        }
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishStroke()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishStroke()
    }

    private func finishStroke() {
        if strokeMutated, let snapshot = strokeStartSnapshot {
            pushUndoSnapshot(snapshot)
            onPointsChanged?()
        }
        strokeStartSnapshot = nil
        strokeMutated = false
        lastTouchNormalized = nil
        lastIndicatorPoint = nil
        setNeedsDisplay()
    }

    // MARK: - 绘制

    override func draw(_ rect: CGRect) {
        guard let cg = UIGraphicsGetCurrentContext() else { return }
        UIColor.white.setFill()
        cg.fill(bounds)

        let w = bounds.width
        let h = bounds.height

        // 4×4 淡网格
        cg.setStrokeColor(UIColor(white: 0.92, alpha: 1.0).cgColor)
        cg.setLineWidth(1.0)
        for i in 1...3 {
            let x = w * CGFloat(i) / 4.0
            let y = h * CGFloat(i) / 4.0
            cg.move(to: CGPoint(x: x, y: 0))
            cg.addLine(to: CGPoint(x: x, y: h))
            cg.move(to: CGPoint(x: 0, y: y))
            cg.addLine(to: CGPoint(x: w, y: y))
        }
        cg.strokePath()

        // 中心坐标轴
        cg.setStrokeColor(UIColor(white: 0.72, alpha: 1.0).cgColor)
        cg.setLineWidth(1.2)
        cg.move(to: CGPoint(x: w / 2.0, y: 0))
        cg.addLine(to: CGPoint(x: w / 2.0, y: h))
        cg.move(to: CGPoint(x: 0, y: h / 2.0))
        cg.addLine(to: CGPoint(x: w, y: h / 2.0))
        cg.strokePath()

        // 微弱坐标标签
        let axisAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: 10, weight: .regular),
            .foregroundColor: UIColor(white: 0.55, alpha: 1.0),
        ]
        ("x₁" as NSString).draw(at: CGPoint(x: w - 18, y: h / 2.0 + 3), withAttributes: axisAttrs)
        ("+1" as NSString).draw(at: CGPoint(x: w - 18, y: h / 2.0 - 15), withAttributes: axisAttrs)
        ("-1" as NSString).draw(at: CGPoint(x: 4, y: h / 2.0 + 3), withAttributes: axisAttrs)
        ("x₂" as NSString).draw(at: CGPoint(x: w / 2.0 + 4, y: 4), withAttributes: axisAttrs)
        ("+1" as NSString).draw(at: CGPoint(x: w / 2.0 - 18, y: 4), withAttributes: axisAttrs)
        ("-1" as NSString).draw(at: CGPoint(x: w / 2.0 - 18, y: h - 16), withAttributes: axisAttrs)

        // 空画布提示
        if points.isEmpty {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineSpacing = 4
            let hintAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14, weight: .medium),
                .foregroundColor: UIColor(white: 0.52, alpha: 1.0),
                .paragraphStyle: paragraph,
            ]
            let hint = drawLocalized("draw.empty_hint") as NSString
            let textSize = hint.boundingRect(
                with: CGSize(width: w - 36, height: h - 36),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: hintAttrs,
                context: nil
            ).size
            let textRect = CGRect(
                x: (w - textSize.width) / 2.0,
                y: (h - textSize.height) / 2.0,
                width: textSize.width,
                height: textSize.height
            )
            hint.draw(in: textRect, withAttributes: hintAttrs)
        }

        // 样本点（白边 + 蓝/橙圆心，与 HeatMapView 一致）
        let pointRadius: CGFloat = 4.5
        let borderWidth: CGFloat = 1.4
        let borderColor = UIColor(red: 232/255.0, green: 234/255.0, blue: 235/255.0, alpha: 1.0)
        for pt in points {
            let center = CustomDatasetHelper.viewPoint(fromX1: pt.x1, x2: pt.x2, in: bounds)
            borderColor.setFill()
            let outer = CGRect(
                x: center.x - pointRadius - borderWidth,
                y: center.y - pointRadius - borderWidth,
                width: (pointRadius + borderWidth) * 2,
                height: (pointRadius + borderWidth) * 2
            )
            cg.fillEllipse(in: outer)
            (pt.y > 0 ? blueColor : orangeColor).setFill()
            let inner = CGRect(
                x: center.x - pointRadius,
                y: center.y - pointRadius,
                width: pointRadius * 2,
                height: pointRadius * 2
            )
            cg.fillEllipse(in: inner)
        }

        // 拖动时显示画笔或橡皮范围指示圈
        if let indicator = lastIndicatorPoint {
            let normRadius: Double
            let strokeColor: UIColor
            let fillColor: UIColor
            switch tool {
            case .blue:
                normRadius = max(0.04, brushSpread.sigma * 1.4)
                strokeColor = blueColor.withAlphaComponent(0.75)
                fillColor = blueColor.withAlphaComponent(0.12)
            case .orange:
                normRadius = max(0.04, brushSpread.sigma * 1.4)
                strokeColor = orangeColor.withAlphaComponent(0.75)
                fillColor = orangeColor.withAlphaComponent(0.12)
            case .eraser:
                normRadius = brushSpread.eraserRadius
                strokeColor = UIColor.darkGray.withAlphaComponent(0.85)
                fillColor = UIColor.gray.withAlphaComponent(0.18)
            }
            let r = CGFloat(normRadius) * (min(w, h) / 2.0)
            let circleRect = CGRect(x: indicator.x - r, y: indicator.y - r, width: r * 2, height: r * 2)
            fillColor.setFill()
            cg.fillEllipse(in: circleRect)
            strokeColor.setStroke()
            cg.setLineWidth(1.5)
            cg.strokeEllipse(in: circleRect)
        }
    }
}

// MARK: - 手绘数据编辑器主页面

@objcMembers final class CustomDatasetViewController: UIViewController {
    typealias ApplyHandler = ([NSNumber], [NSNumber], [NSNumber], Bool) -> Void

    private let blueColor = UIColor(red: 8/255.0, green: 119/255.0, blue: 189/255.0, alpha: 1.0)
    private let orangeColor = UIColor(red: 245/255.0, green: 147/255.0, blue: 34/255.0, alpha: 1.0)
    private let accentDarkColor = UIColor(red: 24/255.0, green: 61/255.0, blue: 78/255.0, alpha: 1.0)

    private let canvasView = DrawDataCanvasView()
    private let toolScrollView = UIScrollView()
    private let toolStack = UIStackView()
    private let blueButton = UIButton(type: .system)
    private let orangeButton = UIButton(type: .system)
    private let eraserButton = UIButton(type: .system)
    private let brushControl = UISegmentedControl()
    private let countLabel = UILabel()
    private let statusLabel = UILabel()
    private let undoButton = UIButton(type: .system)
    private let clearButton = UIButton(type: .system)
    private let applyAndTrainButton = UIButton(type: .system)
    private var applyBarButton: UIBarButtonItem?

    private var landscapeConstraints: [NSLayoutConstraint] = []
    private var portraitConstraints: [NSLayoutConstraint] = []
    private var isPortraitLayout: Bool?

    private let initialX1: [NSNumber]
    private let initialX2: [NSNumber]
    private let initialY: [NSNumber]
    private let onApply: ApplyHandler?

    @objc class func makeNavigationController(
        initialX1: [NSNumber],
        initialX2: [NSNumber],
        initialY: [NSNumber],
        onApply: @escaping ApplyHandler
    ) -> UINavigationController {
        let editor = CustomDatasetViewController(
            initialX1: initialX1,
            initialX2: initialX2,
            initialY: initialY,
            onApply: onApply
        )
        let nav = GuideNavigationController(rootViewController: editor)
        if UIDevice.current.userInterfaceIdiom == .pad {
            nav.modalPresentationStyle = .pageSheet
            nav.preferredContentSize = CGSize(width: 780, height: 580)
        } else {
            nav.modalPresentationStyle = .fullScreen
        }
        return nav
    }

    init(initialX1: [NSNumber], initialX2: [NSNumber], initialY: [NSNumber], onApply: ApplyHandler?) {
        self.initialX1 = initialX1
        self.initialX2 = initialX2
        self.initialY = initialY
        self.onApply = onApply
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        title = drawLocalized("draw.title")

        let cancelItem = UIBarButtonItem(
            title: drawLocalized("draw.cancel"),
            style: .plain,
            target: self,
            action: #selector(cancelTapped)
        )
        cancelItem.accessibilityIdentifier = "drawCancelButton"
        navigationItem.leftBarButtonItem = cancelItem

        let applyItem = UIBarButtonItem(
            title: drawLocalized("draw.apply"),
            style: .done,
            target: self,
            action: #selector(applyTapped)
        )
        applyItem.accessibilityIdentifier = "drawDoneButton"
        navigationItem.rightBarButtonItem = applyItem
        applyBarButton = applyItem

        setupSubviews()
        setupConstraints()
        updateToolSelectionUI()
        canvasView.onPointsChanged = { [weak self] in
            self?.refreshStatsAndActions()
        }
        canvasView.loadInitialPoints(x1: initialX1, x2: initialX2, y: initialY)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let portrait = view.bounds.height > view.bounds.width
        if isPortraitLayout != portrait {
            isPortraitLayout = portrait
            if portrait {
                NSLayoutConstraint.deactivate(landscapeConstraints)
                NSLayoutConstraint.activate(portraitConstraints)
            } else {
                NSLayoutConstraint.deactivate(portraitConstraints)
                NSLayoutConstraint.activate(landscapeConstraints)
            }
        }
    }

    // MARK: - 控件搭建

    private func setupSubviews() {
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(canvasView)

        toolScrollView.translatesAutoresizingMaskIntoConstraints = false
        toolScrollView.alwaysBounceVertical = false
        toolScrollView.showsVerticalScrollIndicator = true
        view.addSubview(toolScrollView)

        toolStack.axis = .vertical
        toolStack.spacing = 6
        toolStack.alignment = .fill
        toolStack.translatesAutoresizingMaskIntoConstraints = false
        toolScrollView.addSubview(toolStack)

        // 工具选择行
        let toolTitle = makeSectionLabel(drawLocalized("draw.tool_title"))
        configureToolButton(blueButton, title: drawLocalized("draw.tool.blue"), tag: CustomDrawTool.blue.rawValue, id: "drawToolBlue", dotColor: blueColor)
        configureToolButton(orangeButton, title: drawLocalized("draw.tool.orange"), tag: CustomDrawTool.orange.rawValue, id: "drawToolOrange", dotColor: orangeColor)
        configureToolButton(eraserButton, title: drawLocalized("draw.tool.eraser"), tag: CustomDrawTool.eraser.rawValue, id: "drawToolEraser", dotColor: nil)

        let toolRow = UIStackView(arrangedSubviews: [blueButton, orangeButton, eraserButton])
        toolRow.axis = .horizontal
        toolRow.spacing = 8
        toolRow.distribution = .fillEqually

        // 笔刷散布
        let brushTitle = makeSectionLabel(drawLocalized("draw.brush_title"))
        brushControl.insertSegment(withTitle: drawLocalized("draw.brush.fine"), at: 0, animated: false)
        brushControl.insertSegment(withTitle: drawLocalized("draw.brush.medium"), at: 1, animated: false)
        brushControl.insertSegment(withTitle: drawLocalized("draw.brush.wide"), at: 2, animated: false)
        brushControl.selectedSegmentIndex = CustomBrushSpread.medium.rawValue
        brushControl.accessibilityIdentifier = "drawBrushControl"
        brushControl.addTarget(self, action: #selector(brushChanged(_:)), for: .valueChanged)

        // 统计与引导卡片
        let statsCard = UIView()
        statsCard.backgroundColor = .secondarySystemGroupedBackground
        statsCard.layer.cornerRadius = 10
        statsCard.layer.borderWidth = 0.5
        statsCard.layer.borderColor = UIColor.separator.withAlphaComponent(0.6).cgColor

        countLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .semibold)
        countLabel.textColor = .label
        countLabel.numberOfLines = 0
        countLabel.accessibilityIdentifier = "drawCountLabel"

        statusLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .regular)
        statusLabel.textColor = .secondaryLabel
        statusLabel.numberOfLines = 0

        let statsInner = UIStackView(arrangedSubviews: [countLabel, statusLabel])
        statsInner.axis = .vertical
        statsInner.spacing = 2
        statsInner.translatesAutoresizingMaskIntoConstraints = false
        statsCard.addSubview(statsInner)
        NSLayoutConstraint.activate([
            statsInner.topAnchor.constraint(equalTo: statsCard.topAnchor, constant: 7),
            statsInner.bottomAnchor.constraint(equalTo: statsCard.bottomAnchor, constant: -7),
            statsInner.leadingAnchor.constraint(equalTo: statsCard.leadingAnchor, constant: 12),
            statsInner.trailingAnchor.constraint(equalTo: statsCard.trailingAnchor, constant: -12),
        ])

        // 撤销 / 清空行
        configureSecondaryButton(undoButton, title: drawLocalized("draw.undo"), symbol: "arrow.uturn.backward", id: "drawUndoButton", action: #selector(undoTapped))
        configureSecondaryButton(clearButton, title: drawLocalized("draw.clear"), symbol: "trash", id: "drawClearButton", action: #selector(clearTapped))

        let editRow = UIStackView(arrangedSubviews: [undoButton, clearButton])
        editRow.axis = .horizontal
        editRow.spacing = 8
        editRow.distribution = .fillEqually

        // 主按钮：应用并开始训练
        applyAndTrainButton.setTitle(drawLocalized("draw.apply_and_train"), for: .normal)
        applyAndTrainButton.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        applyAndTrainButton.setTitleColor(.white, for: .normal)
        applyAndTrainButton.setTitleColor(UIColor.white.withAlphaComponent(0.65), for: .disabled)
        applyAndTrainButton.backgroundColor = accentDarkColor
        applyAndTrainButton.layer.cornerRadius = 10
        applyAndTrainButton.accessibilityIdentifier = "drawApplyTrainButton"
        applyAndTrainButton.addTarget(self, action: #selector(applyAndTrainTapped), for: .touchUpInside)
        applyAndTrainButton.heightAnchor.constraint(equalToConstant: 40).isActive = true

        [
            toolTitle,
            toolRow,
            brushTitle,
            brushControl,
            statsCard,
            editRow,
            applyAndTrainButton,
        ].forEach { toolStack.addArrangedSubview($0) }
    }

    private func setupConstraints() {
        let safe = view.safeAreaLayoutGuide
        let frameGuide = toolScrollView.frameLayoutGuide
        let contentGuide = toolScrollView.contentLayoutGuide

        NSLayoutConstraint.activate([
            canvasView.widthAnchor.constraint(equalTo: canvasView.heightAnchor),

            toolStack.topAnchor.constraint(equalTo: contentGuide.topAnchor, constant: 2),
            toolStack.bottomAnchor.constraint(equalTo: contentGuide.bottomAnchor, constant: -8),
            toolStack.leadingAnchor.constraint(equalTo: contentGuide.leadingAnchor),
            toolStack.trailingAnchor.constraint(equalTo: contentGuide.trailingAnchor),
            toolStack.widthAnchor.constraint(equalTo: frameGuide.widthAnchor),
        ])

        let landscapeCanvasHeight = canvasView.heightAnchor.constraint(equalTo: safe.heightAnchor, constant: -24)
        landscapeCanvasHeight.priority = .defaultHigh
        let landscapeCanvasMaxWidth = canvasView.widthAnchor.constraint(lessThanOrEqualTo: safe.widthAnchor, multiplier: 0.56)

        landscapeConstraints = [
            canvasView.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 14),
            canvasView.centerYAnchor.constraint(equalTo: safe.centerYAnchor),
            canvasView.topAnchor.constraint(greaterThanOrEqualTo: safe.topAnchor, constant: 10),
            canvasView.bottomAnchor.constraint(lessThanOrEqualTo: safe.bottomAnchor, constant: -10),
            landscapeCanvasHeight,
            landscapeCanvasMaxWidth,

            toolScrollView.leadingAnchor.constraint(equalTo: canvasView.trailingAnchor, constant: 16),
            toolScrollView.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -14),
            toolScrollView.topAnchor.constraint(equalTo: safe.topAnchor, constant: 6),
            toolScrollView.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -6),
        ]

        let portraitCanvasWidth = canvasView.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -32)
        portraitCanvasWidth.priority = .defaultHigh
        let portraitCanvasMaxHeight = canvasView.heightAnchor.constraint(lessThanOrEqualTo: safe.heightAnchor, multiplier: 0.58)

        portraitConstraints = [
            canvasView.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            canvasView.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            canvasView.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor, constant: 16),
            canvasView.trailingAnchor.constraint(lessThanOrEqualTo: safe.trailingAnchor, constant: -16),
            portraitCanvasWidth,
            portraitCanvasMaxHeight,

            toolScrollView.topAnchor.constraint(equalTo: canvasView.bottomAnchor, constant: 14),
            toolScrollView.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            toolScrollView.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            toolScrollView.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -10),
        ]
    }

    private func makeSectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .secondaryLabel
        return label
    }

    private func configureToolButton(_ button: UIButton, title: String, tag: Int, id: String, dotColor: UIColor?) {
        var config = UIButton.Configuration.plain()
        config.title = title
        config.imagePadding = 5
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 6, bottom: 8, trailing: 6)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var attrs = incoming
            attrs.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
            return attrs
        }
        if let color = dotColor {
            let dot = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in
                color.setFill()
                UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 10, height: 10)).fill()
            }
            config.image = dot.withRenderingMode(.alwaysOriginal)
        } else {
            config.image = UIImage(systemName: "eraser.fill")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 12, weight: .medium))
        }
        button.configuration = config
        button.tag = tag
        button.layer.cornerRadius = 9
        button.layer.borderWidth = 1.5
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.78
        button.accessibilityIdentifier = id
        button.addTarget(self, action: #selector(toolTapped(_:)), for: .touchUpInside)
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
    }

    private func configureSecondaryButton(_ button: UIButton, title: String, symbol: String, id: String, action: Selector) {
        var config = UIButton.Configuration.tinted()
        config.title = title
        config.image = UIImage(systemName: symbol)?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 12, weight: .medium))
        config.imagePadding = 5
        config.baseBackgroundColor = .secondarySystemFill
        config.baseForegroundColor = .label
        config.cornerStyle = .medium
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        button.configuration = config
        button.accessibilityIdentifier = id
        button.addTarget(self, action: action, for: .touchUpInside)
        button.heightAnchor.constraint(equalToConstant: 32).isActive = true
    }

    private func updateToolSelectionUI() {
        let items: [(UIButton, CustomDrawTool, UIColor)] = [
            (blueButton, .blue, blueColor),
            (orangeButton, .orange, orangeColor),
            (eraserButton, .eraser, .label),
        ]
        for (button, itemTool, accent) in items {
            let selected = (canvasView.tool == itemTool)
            button.backgroundColor = selected ? accent.withAlphaComponent(0.14) : .secondarySystemGroupedBackground
            button.layer.borderColor = selected ? accent.cgColor : UIColor.separator.withAlphaComponent(0.55).cgColor
            button.tintColor = selected ? accent : .secondaryLabel
            button.configuration?.baseForegroundColor = selected ? accent : .label
        }
    }

    private func refreshStatsAndActions() {
        let total = canvasView.points.count
        let blue = canvasView.blueCount
        let orange = canvasView.orangeCount
        countLabel.text = String(format: drawLocalized("draw.count_format"), blue, orange, total, CustomDatasetHelper.maxPointCount)

        if total == 0 {
            statusLabel.text = drawLocalized("draw.status.empty")
            statusLabel.textColor = .secondaryLabel
        } else if total < 2 {
            statusLabel.text = drawLocalized("draw.status.need_more")
            statusLabel.textColor = .systemOrange
        } else if total >= CustomDatasetHelper.maxPointCount {
            statusLabel.text = String(format: drawLocalized("draw.status.full"), CustomDatasetHelper.maxPointCount)
            statusLabel.textColor = .systemOrange
        } else if blue == 0 || orange == 0 {
            statusLabel.text = drawLocalized("draw.status.single_class")
            statusLabel.textColor = .systemOrange
        } else {
            statusLabel.text = drawLocalized("draw.status.ready")
            statusLabel.textColor = .secondaryLabel
        }

        let canApply = total >= 2
        applyBarButton?.isEnabled = canApply
        applyAndTrainButton.isEnabled = canApply
        applyAndTrainButton.alpha = canApply ? 1.0 : 0.45
        undoButton.isEnabled = canvasView.canUndo
        clearButton.isEnabled = total > 0
    }

    // MARK: - 交互动作

    @objc private func toolTapped(_ sender: UIButton) {
        guard let selected = CustomDrawTool(rawValue: sender.tag) else { return }
        canvasView.tool = selected
        updateToolSelectionUI()
    }

    @objc private func brushChanged(_ sender: UISegmentedControl) {
        if let spread = CustomBrushSpread(rawValue: sender.selectedSegmentIndex) {
            canvasView.brushSpread = spread
        }
    }

    @objc private func undoTapped() {
        canvasView.undo()
    }

    @objc private func clearTapped() {
        canvasView.clear()
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func applyTapped() {
        finishAndApply(autoTrain: false)
    }

    @objc private func applyAndTrainTapped() {
        finishAndApply(autoTrain: true)
    }

    private func finishAndApply(autoTrain: Bool) {
        let pts = canvasView.points
        guard pts.count >= 2 else { return }
        let x1 = pts.map { NSNumber(value: $0.x1) }
        let x2 = pts.map { NSNumber(value: $0.x2) }
        let y = pts.map { NSNumber(value: $0.y) }
        let callback = onApply
        dismiss(animated: true) {
            callback?(x1, x2, y, autoTrain)
        }
    }

    // MARK: - 单元测试辅助接口

    var currentPointCount: Int {
        return canvasView.points.count
    }

    func testAddPoint(x1: Double, x2: Double, y: Double) {
        loadViewIfNeeded()
        canvasView.addSinglePoint(x1: x1, x2: x2, y: y, pushUndo: true)
    }

    func testEraseNear(x1: Double, x2: Double, radius: Double) -> Int {
        loadViewIfNeeded()
        return canvasView.erasePoints(nearX1: x1, x2: x2, radius: radius, pushUndo: true)
    }

    func testUndo() {
        loadViewIfNeeded()
        canvasView.undo()
    }

    func testClear() {
        loadViewIfNeeded()
        canvasView.clear()
    }

    func testTriggerApply(autoTrain: Bool) {
        loadViewIfNeeded()
        let pts = canvasView.points
        guard pts.count >= 2 else { return }
        onApply?(
            pts.map { NSNumber(value: $0.x1) },
            pts.map { NSNumber(value: $0.x2) },
            pts.map { NSNumber(value: $0.y) },
            autoTrain
        )
    }
}
