//
//  GuideViewController.swift
//  NNPlayground
//
//  纯原生离线内置使用说明页，零网络请求与零外部网页引用。
//

import UIKit

private enum GuidePalette {
    static let primaryBlue = UIColor(red: 8.0 / 255.0, green: 119.0 / 255.0, blue: 189.0 / 255.0, alpha: 1.0)
    static let primaryOrange = UIColor(red: 245.0 / 255.0, green: 147.0 / 255.0, blue: 34.0 / 255.0, alpha: 1.0)
    static let reluRed = UIColor(red: 229.0 / 255.0, green: 57.0 / 255.0, blue: 53.0 / 255.0, alpha: 1.0)
    static let sigmoidGreen = UIColor(red: 46.0 / 255.0, green: 125.0 / 255.0, blue: 50.0 / 255.0, alpha: 1.0)
    static let linearPurple = UIColor(red: 123.0 / 255.0, green: 31.0 / 255.0, blue: 162.0 / 255.0, alpha: 1.0)
}

private func localized(_ key: String) -> String {
    return NSLocalizedString(key, comment: "")
}

// MARK: - 矢量示意图视图

private final class GuideChartLegendItem: UIView {
    init(color: UIColor, title: String) {
        super.init(frame: .zero)
        let swatch = UIView()
        swatch.backgroundColor = color
        swatch.layer.cornerRadius = 2
        swatch.translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel()
        label.text = title
        label.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabel
        label.adjustsFontForContentSizeCategory = true
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(swatch)
        addSubview(label)
        NSLayoutConstraint.activate([
            swatch.leadingAnchor.constraint(equalTo: leadingAnchor),
            swatch.centerYAnchor.constraint(equalTo: centerYAnchor),
            swatch.widthAnchor.constraint(equalToConstant: 14),
            swatch.heightAnchor.constraint(equalToConstant: 3.5),

            label.leadingAnchor.constraint(equalTo: swatch.trailingAnchor, constant: 5),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.topAnchor.constraint(equalTo: topAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private func makeLegendRow(_ items: [(UIColor, String)]) -> UIStackView {
    let row = UIStackView()
    row.axis = .horizontal
    row.alignment = .center
    row.spacing = 14
    row.distribution = .fillProportionally
    for (color, title) in items {
        row.addArrangedSubview(GuideChartLegendItem(color: color, title: title))
    }
    let container = UIStackView(arrangedSubviews: [row, UIView()])
    container.axis = .horizontal
    container.alignment = .center
    return container
}

private class BaseChartView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: BaseChartView, _) in
            view.setNeedsDisplay()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func drawText(_ text: String, at point: CGPoint, alignment: NSTextAlignment = .left,
                  color: UIColor = .secondaryLabel, font: UIFont = .systemFont(ofSize: 10)) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        var origin = point
        switch alignment {
        case .center:
            origin.x -= size.width / 2
        case .right:
            origin.x -= size.width
        default:
            break
        }
        origin.y -= size.height / 2
        (text as NSString).draw(at: origin, withAttributes: attrs)
    }
}

/// 学习率对照示意图：蓝线稳步收敛，橙线因步长过大而振荡。
private final class LearningRateChartView: BaseChartView {
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let plot = CGRect(x: 42, y: 12, width: max(10, bounds.width - 54), height: max(10, bounds.height - 34))

        // 背景网格
        ctx.setStrokeColor(UIColor.separator.withAlphaComponent(0.35).cgColor)
        ctx.setLineWidth(0.5)
        for i in 0...4 {
            let y = plot.minY + plot.height * CGFloat(i) / 4.0
            ctx.move(to: CGPoint(x: plot.minX, y: y))
            ctx.addLine(to: CGPoint(x: plot.maxX, y: y))
        }
        ctx.strokePath()

        // 坐标轴
        ctx.setStrokeColor(UIColor.secondaryLabel.cgColor)
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: plot.minX, y: plot.minY))
        ctx.addLine(to: CGPoint(x: plot.minX, y: plot.maxY))
        ctx.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY))
        ctx.strokePath()

        drawText(localized("guide.chart.loss"), at: CGPoint(x: 19, y: plot.midY), alignment: .center)
        drawText(localized("guide.chart.epoch"), at: CGPoint(x: plot.midX, y: plot.maxY + 13), alignment: .center)

        let steps = 160
        let mapX: (Double) -> CGFloat = { t in plot.minX + plot.width * CGFloat(t / 30.0) }
        let mapY: (Double) -> CGFloat = { v in plot.maxY - plot.height * CGFloat(v) }

        ctx.saveGState()
        ctx.clip(to: plot)

        // 橙线：过大学习率产生剧烈抖动
        ctx.setStrokeColor(GuidePalette.primaryOrange.cgColor)
        ctx.setLineWidth(2.0)
        for i in 0...steps {
            let t = Double(i) / Double(steps) * 30.0
            let raw = 0.54 + 0.34 * cos(1.45 * t) * exp(-0.012 * t) - 0.11 * sin(2.7 * t)
            let v = max(0.08, min(0.96, raw))
            let pt = CGPoint(x: mapX(t), y: mapY(v))
            if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
        }
        ctx.strokePath()

        // 蓝线：合适学习率平稳收敛
        ctx.setStrokeColor(GuidePalette.primaryBlue.cgColor)
        ctx.setLineWidth(2.2)
        for i in 0...steps {
            let t = Double(i) / Double(steps) * 30.0
            let v = 0.90 * exp(-0.17 * t) + 0.05
            let pt = CGPoint(x: mapX(t), y: mapY(v))
            if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
        }
        ctx.strokePath()
        ctx.restoreGState()
    }
}

/// 激活函数曲线对比图：精确绘制 ReLU、Tanh、Sigmoid 与 Linear。
private final class ActivationCurvesChartView: BaseChartView {
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let plot = CGRect(x: 34, y: 12, width: max(10, bounds.width - 46), height: max(10, bounds.height - 32))
        let xMin = -3.2, xMax = 3.2
        let yMin = -1.4, yMax = 2.2

        let mapX: (Double) -> CGFloat = { x in plot.minX + plot.width * CGFloat((x - xMin) / (xMax - xMin)) }
        let mapY: (Double) -> CGFloat = { y in plot.maxY - plot.height * CGFloat((y - yMin) / (yMax - yMin)) }

        // 网格线
        ctx.setStrokeColor(UIColor.separator.withAlphaComponent(0.35).cgColor)
        ctx.setLineWidth(0.5)
        for gx in -3...3 {
            let px = mapX(Double(gx))
            ctx.move(to: CGPoint(x: px, y: plot.minY))
            ctx.addLine(to: CGPoint(x: px, y: plot.maxY))
        }
        for gy in -1...2 {
            let py = mapY(Double(gy))
            ctx.move(to: CGPoint(x: plot.minX, y: py))
            ctx.addLine(to: CGPoint(x: plot.maxX, y: py))
        }
        ctx.strokePath()

        // 坐标轴 x=0, y=0
        ctx.setStrokeColor(UIColor.secondaryLabel.cgColor)
        ctx.setLineWidth(1.0)
        let originX = mapX(0)
        let originY = mapY(0)
        ctx.move(to: CGPoint(x: plot.minX, y: originY))
        ctx.addLine(to: CGPoint(x: plot.maxX, y: originY))
        ctx.move(to: CGPoint(x: originX, y: plot.minY))
        ctx.addLine(to: CGPoint(x: originX, y: plot.maxY))
        ctx.strokePath()

        // 刻度数字
        for gx in [-3, -2, -1, 1, 2, 3] {
            drawText("\(gx)", at: CGPoint(x: mapX(Double(gx)), y: plot.maxY + 11), alignment: .center)
        }
        for gy in [-1, 0, 1, 2] {
            drawText("\(gy)", at: CGPoint(x: plot.minX - 6, y: mapY(Double(gy))), alignment: .right)
        }

        let curves: [(UIColor, CGFloat, (Double) -> Double)] = [
            (GuidePalette.linearPurple, 1.8, { $0 }),
            (GuidePalette.sigmoidGreen, 2.1, { 1.0 / (1.0 + exp(-$0)) }),
            (GuidePalette.primaryBlue, 2.2, { tanh($0) }),
            (GuidePalette.reluRed, 2.2, { max(0.0, $0) }),
        ]

        ctx.saveGState()
        ctx.clip(to: plot)
        let samples = 220
        for (color, lineWidth, fn) in curves {
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(lineWidth)
            for i in 0...samples {
                let x = xMin + (xMax - xMin) * Double(i) / Double(samples)
                let pt = CGPoint(x: mapX(x), y: mapY(fn(x)))
                if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
            }
            ctx.strokePath()
        }
        ctx.restoreGState()
    }
}

/// 正则化惩罚项对比图：L1（|w|）与 L2（0.5 * w²）。
private final class RegularizationChartView: BaseChartView {
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let plot = CGRect(x: 42, y: 12, width: max(10, bounds.width - 54), height: max(10, bounds.height - 34))
        let wMin = -2.2, wMax = 2.2
        let rMin = 0.0, rMax = 2.4

        let mapX: (Double) -> CGFloat = { w in plot.minX + plot.width * CGFloat((w - wMin) / (wMax - wMin)) }
        let mapY: (Double) -> CGFloat = { r in plot.maxY - plot.height * CGFloat((r - rMin) / (rMax - rMin)) }

        ctx.setStrokeColor(UIColor.separator.withAlphaComponent(0.35).cgColor)
        ctx.setLineWidth(0.5)
        for gw in -2...2 {
            let px = mapX(Double(gw))
            ctx.move(to: CGPoint(x: px, y: plot.minY))
            ctx.addLine(to: CGPoint(x: px, y: plot.maxY))
        }
        for gr in [0.0, 0.5, 1.0, 1.5, 2.0] {
            let py = mapY(gr)
            ctx.move(to: CGPoint(x: plot.minX, y: py))
            ctx.addLine(to: CGPoint(x: plot.maxX, y: py))
        }
        ctx.strokePath()

        ctx.setStrokeColor(UIColor.secondaryLabel.cgColor)
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: plot.minX, y: plot.maxY))
        ctx.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY))
        ctx.move(to: CGPoint(x: mapX(0), y: plot.minY))
        ctx.addLine(to: CGPoint(x: mapX(0), y: plot.maxY))
        ctx.strokePath()

        for gw in -2...2 {
            drawText("\(gw)", at: CGPoint(x: mapX(Double(gw)), y: plot.maxY + 11), alignment: .center)
        }
        for gr in [0, 1, 2] {
            drawText("\(gr)", at: CGPoint(x: plot.minX - 6, y: mapY(Double(gr))), alignment: .right)
        }
        drawText("R(w)", at: CGPoint(x: 16, y: plot.midY), alignment: .center)
        drawText("w", at: CGPoint(x: plot.maxX - 4, y: plot.maxY + 11), alignment: .right)

        ctx.saveGState()
        ctx.clip(to: plot)
        let samples = 180

        // L1：|w|
        ctx.setStrokeColor(GuidePalette.primaryOrange.cgColor)
        ctx.setLineWidth(2.2)
        for i in 0...samples {
            let w = wMin + (wMax - wMin) * Double(i) / Double(samples)
            let pt = CGPoint(x: mapX(w), y: mapY(abs(w)))
            if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
        }
        ctx.strokePath()

        // L2：0.5 * w²
        ctx.setStrokeColor(GuidePalette.primaryBlue.cgColor)
        ctx.setLineWidth(2.2)
        for i in 0...samples {
            let w = wMin + (wMax - wMin) * Double(i) / Double(samples)
            let pt = CGPoint(x: mapX(w), y: mapY(0.5 * w * w))
            if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
        }
        ctx.strokePath()
        ctx.restoreGState()
    }
}

// MARK: - 导航控制器（沿用应用方向策略）

@objcMembers final class GuideNavigationController: UINavigationController {
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return AppDelegate.supportedOrientations(for: viewIfLoaded?.window?.windowScene)
    }

    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        if let current = viewIfLoaded?.window?.windowScene?.interfaceOrientation,
           current != .unknown,
           supportedInterfaceOrientations.contains(mask(for: current)) {
            return current
        }
        return .landscapeRight
    }

    private func mask(for orientation: UIInterfaceOrientation) -> UIInterfaceOrientationMask {
        switch orientation {
        case .portrait: return .portrait
        case .portraitUpsideDown: return .portraitUpsideDown
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        default: return []
        }
    }
}

// MARK: - 内置说明主页面

@objcMembers final class GuideViewController: UIViewController {
    private let segmentedControl = UISegmentedControl()
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private var cardViews: [UIView] = []

    private(set) var currentSectionIndex: Int = 0
    var sectionCount: Int { return 5 }

    @objc class func makeNavigationController() -> UINavigationController {
        let guide = GuideViewController()
        let nav = GuideNavigationController(rootViewController: guide)
        if UIDevice.current.userInterfaceIdiom == .pad {
            nav.modalPresentationStyle = .pageSheet
            nav.preferredContentSize = CGSize(width: 760, height: 640)
        } else {
            nav.modalPresentationStyle = .fullScreen
        }
        return nav
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        title = localized("guide.title")

        let doneButton = UIBarButtonItem(
            title: localized("guide.done"),
            style: .done,
            target: self,
            action: #selector(closeGuide)
        )
        doneButton.accessibilityIdentifier = "guideDone"
        navigationItem.rightBarButtonItem = doneButton

        setupSegmentedControl()
        setupScrollView()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (controller: GuideViewController, _) in
            controller.updateCardBorders()
        }
        selectSection(0)
    }

    private func setupSegmentedControl() {
        let titles = [
            localized("guide.tab.overview"),
            localized("guide.tab.learning_rate"),
            localized("guide.tab.activation"),
            localized("guide.tab.regularization"),
            localized("guide.tab.privacy"),
        ]
        for (idx, title) in titles.enumerated() {
            segmentedControl.insertSegment(withTitle: title, at: idx, animated: false)
        }
        segmentedControl.selectedSegmentIndex = 0
        segmentedControl.apportionsSegmentWidthsByContent = true
        segmentedControl.accessibilityIdentifier = "guideSegmentedControl"
        segmentedControl.addTarget(self, action: #selector(segmentChanged(_:)), for: .valueChanged)
        segmentedControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmentedControl)

        let safe = view.safeAreaLayoutGuide
        let centerWidth = segmentedControl.widthAnchor.constraint(equalToConstant: 720)
        centerWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            segmentedControl.topAnchor.constraint(equalTo: safe.topAnchor, constant: 10),
            segmentedControl.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            segmentedControl.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor, constant: 16),
            segmentedControl.trailingAnchor.constraint(lessThanOrEqualTo: safe.trailingAnchor, constant: -16),
            centerWidth,
        ])
    }

    private func setupScrollView() {
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .onDrag
        scrollView.accessibilityIdentifier = "guideScrollView"
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.alignment = .fill
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        let safe = view.safeAreaLayoutGuide
        let frameGuide = scrollView.frameLayoutGuide
        let contentGuide = scrollView.contentLayoutGuide
        let preferredWidth = contentStack.widthAnchor.constraint(equalToConstant: 720)
        preferredWidth.priority = .defaultHigh

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: segmentedControl.bottomAnchor, constant: 10),
            scrollView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: contentGuide.topAnchor, constant: 8),
            contentStack.bottomAnchor.constraint(equalTo: contentGuide.bottomAnchor, constant: -(20)),
            contentStack.centerXAnchor.constraint(equalTo: frameGuide.centerXAnchor),
            contentStack.leadingAnchor.constraint(greaterThanOrEqualTo: frameGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(lessThanOrEqualTo: frameGuide.trailingAnchor, constant: -16),
            contentStack.leadingAnchor.constraint(greaterThanOrEqualTo: contentGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(lessThanOrEqualTo: contentGuide.trailingAnchor, constant: -16),
            preferredWidth,
        ])
    }

    @objc private func segmentChanged(_ sender: UISegmentedControl) {
        selectSection(sender.selectedSegmentIndex)
    }

    @objc private func closeGuide() {
        dismiss(animated: true)
    }

    func selectSection(_ index: Int) {
        let clamped = max(0, min(sectionCount - 1, index))
        currentSectionIndex = clamped
        segmentedControl.selectedSegmentIndex = clamped
        loadViewIfNeeded()

        for view in contentStack.arrangedSubviews {
            contentStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        cardViews.removeAll()

        let cards: [UIView]
        switch clamped {
        case 0: cards = buildOverviewCards()
        case 1: cards = buildLearningRateCards()
        case 2: cards = buildActivationCards()
        case 3: cards = buildRegularizationCards()
        default: cards = buildPrivacyCards()
        }

        for card in cards {
            contentStack.addArrangedSubview(card)
            cardViews.append(card)
        }
        scrollView.setContentOffset(CGPoint(x: 0, y: -scrollView.adjustedContentInset.top), animated: false)
    }

    func renderedTextsForCurrentSection() -> [String] {
        loadViewIfNeeded()
        var texts: [String] = []
        func collect(from view: UIView) {
            if let label = view as? UILabel, let text = label.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                texts.append(text)
            }
            for sub in view.subviews {
                collect(from: sub)
            }
        }
        collect(from: contentStack)
        return texts
    }

    private func updateCardBorders() {
        let borderColor = UIColor.separator.withAlphaComponent(0.6).cgColor
        for card in cardViews {
            card.layer.borderColor = borderColor
        }
    }

    // MARK: - 卡片构造工具

    private func makeCard(title: String? = nil, accentColor: UIColor? = nil, views: [UIView]) -> UIView {
        let card = UIView()
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 12
        card.layer.borderWidth = 0.5
        card.layer.borderColor = UIColor.separator.withAlphaComponent(0.6).cgColor

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        if let title = title {
            let header = UIStackView()
            header.axis = .horizontal
            header.alignment = .center
            header.spacing = 8
            if let accent = accentColor {
                let dot = UIView()
                dot.backgroundColor = accent
                dot.layer.cornerRadius = 4
                dot.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([
                    dot.widthAnchor.constraint(equalToConstant: 8),
                    dot.heightAnchor.constraint(equalToConstant: 8),
                ])
                header.addArrangedSubview(dot)
            }
            let titleLabel = UILabel()
            titleLabel.text = title
            titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
            titleLabel.textColor = .label
            titleLabel.numberOfLines = 0
            header.addArrangedSubview(titleLabel)
            stack.addArrangedSubview(header)
        }

        for sub in views {
            stack.addArrangedSubview(sub)
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
        ])
        return card
    }

    private func makeBodyLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        label.textColor = .label
        label.numberOfLines = 0
        return label
    }

    private func makeFormulaBox(_ lines: [String]) -> UIView {
        let box = UIView()
        box.backgroundColor = .tertiarySystemGroupedBackground
        box.layer.cornerRadius = 8

        let label = UILabel()
        label.text = lines.joined(separator: "\n")
        label.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .medium)
        label.textColor = .label
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
            label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
        ])
        return box
    }

    private func makeColorBadgeRow() -> UIView {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 16
        stack.alignment = .center
        stack.addArrangedSubview(GuideChartLegendItem(color: GuidePalette.primaryBlue, title: localized("guide.overview.color_positive")))
        stack.addArrangedSubview(GuideChartLegendItem(color: GuidePalette.primaryOrange, title: localized("guide.overview.color_negative")))
        stack.addArrangedSubview(UIView())
        return stack
    }

    // MARK: - 5 个分段内容

    private func buildOverviewCards() -> [UIView] {
        return [
            makeCard(
                title: localized("guide.overview.intro_title"),
                accentColor: GuidePalette.primaryBlue,
                views: [makeBodyLabel(localized("guide.overview.intro_body"))]
            ),
            makeCard(
                title: localized("guide.overview.principle_title"),
                views: [makeBodyLabel(localized("guide.overview.principle_body"))]
            ),
            makeCard(
                title: localized("guide.overview.visual_title"),
                views: [makeColorBadgeRow(), makeBodyLabel(localized("guide.overview.visual_body"))]
            ),
        ]
    }

    private func buildLearningRateCards() -> [UIView] {
        let chart = LearningRateChartView()
        chart.translatesAutoresizingMaskIntoConstraints = false
        chart.heightAnchor.constraint(equalToConstant: 148).isActive = true

        let legend = makeLegendRow([
            (GuidePalette.primaryBlue, localized("guide.lr.legend_good")),
            (GuidePalette.primaryOrange, localized("guide.lr.legend_high")),
        ])

        return [
            makeCard(
                title: localized("guide.lr.formula_title"),
                accentColor: GuidePalette.primaryBlue,
                views: [
                    makeFormulaBox(["w ← w − α · ∂J / ∂w"]),
                    makeBodyLabel(localized("guide.lr.intro_body")),
                ]
            ),
            makeCard(
                title: localized("guide.lr.chart_title"),
                views: [legend, chart]
            ),
            makeCard(
                title: localized("guide.lr.tips_title"),
                views: [makeBodyLabel(localized("guide.lr.tips_body"))]
            ),
        ]
    }

    private func buildActivationCards() -> [UIView] {
        let chart = ActivationCurvesChartView()
        chart.translatesAutoresizingMaskIntoConstraints = false
        chart.heightAnchor.constraint(equalToConstant: 176).isActive = true

        let legend = makeLegendRow([
            (GuidePalette.reluRed, "ReLU"),
            (GuidePalette.primaryBlue, "Tanh"),
            (GuidePalette.sigmoidGreen, "Sigmoid"),
            (GuidePalette.linearPurple, "Linear"),
        ])

        return [
            makeCard(
                title: localized("guide.act.intro_title"),
                views: [makeBodyLabel(localized("guide.act.intro_body"))]
            ),
            makeCard(
                title: localized("guide.act.chart_title"),
                views: [legend, chart]
            ),
            makeCard(
                title: localized("guide.act.relu_title"),
                accentColor: GuidePalette.reluRed,
                views: [
                    makeFormulaBox([
                        "f(x)  = max(0, x)",
                        "f'(x) = 1 (x > 0),  0 (x ≤ 0)",
                    ]),
                    makeBodyLabel(localized("guide.act.relu_body")),
                ]
            ),
            makeCard(
                title: localized("guide.act.tanh_title"),
                accentColor: GuidePalette.primaryBlue,
                views: [
                    makeFormulaBox([
                        "f(x)  = (eˣ − e⁻ˣ) / (eˣ + e⁻ˣ)",
                        "f'(x) = 1 − f(x)²",
                    ]),
                    makeBodyLabel(localized("guide.act.tanh_body")),
                ]
            ),
            makeCard(
                title: localized("guide.act.sigmoid_title"),
                accentColor: GuidePalette.sigmoidGreen,
                views: [
                    makeFormulaBox([
                        "f(x)  = 1 / (1 + e⁻ˣ)",
                        "f'(x) = f(x) · (1 − f(x))",
                    ]),
                    makeBodyLabel(localized("guide.act.sigmoid_body")),
                ]
            ),
            makeCard(
                title: localized("guide.act.linear_title"),
                accentColor: GuidePalette.linearPurple,
                views: [
                    makeFormulaBox([
                        "f(x)  = x",
                        "f'(x) = 1",
                    ]),
                    makeBodyLabel(localized("guide.act.linear_body")),
                ]
            ),
        ]
    }

    private func buildRegularizationCards() -> [UIView] {
        let chart = RegularizationChartView()
        chart.translatesAutoresizingMaskIntoConstraints = false
        chart.heightAnchor.constraint(equalToConstant: 148).isActive = true

        let legend = makeLegendRow([
            (GuidePalette.primaryOrange, "L1: |w|"),
            (GuidePalette.primaryBlue, "L2: ½w²"),
        ])

        return [
            makeCard(
                title: localized("guide.reg.intro_title"),
                accentColor: GuidePalette.primaryOrange,
                views: [
                    makeFormulaBox([
                        "weight -= lr × (accErrorDer + regRate × regulDer)",
                        "          / numAccumulatedDers",
                    ]),
                    makeBodyLabel(localized("guide.reg.intro_body")),
                ]
            ),
            makeCard(
                title: localized("guide.reg.chart_title"),
                views: [legend, chart]
            ),
            makeCard(
                title: localized("guide.reg.l1_title"),
                accentColor: GuidePalette.primaryOrange,
                views: [
                    makeFormulaBox([
                        "R(w)  = |w|",
                        "R'(w) = sign(w)",
                    ]),
                    makeBodyLabel(localized("guide.reg.l1_body")),
                ]
            ),
            makeCard(
                title: localized("guide.reg.l2_title"),
                accentColor: GuidePalette.primaryBlue,
                views: [
                    makeFormulaBox([
                        "R(w)  = ½ w²",
                        "R'(w) = w",
                    ]),
                    makeBodyLabel(localized("guide.reg.l2_body")),
                ]
            ),
            makeCard(
                title: localized("guide.reg.none_title"),
                views: [makeBodyLabel(localized("guide.reg.none_body"))]
            ),
        ]
    }

    private func buildPrivacyCards() -> [UIView] {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "-"
        let build = info?["CFBundleVersion"] as? String ?? "-"
        let versionText = String(format: localized("guide.privacy.version_format"), version, build)

        return [
            makeCard(
                title: localized("guide.privacy.offline_title"),
                accentColor: GuidePalette.primaryBlue,
                views: [makeBodyLabel(localized("guide.privacy.offline_body"))]
            ),
            makeCard(
                title: localized("guide.privacy.permission_title"),
                views: [makeBodyLabel(localized("guide.privacy.permission_body"))]
            ),
            makeCard(
                title: localized("guide.privacy.credits_title"),
                views: [
                    makeBodyLabel(localized("guide.privacy.credits_body")),
                    makeFormulaBox([versionText]),
                ]
            ),
        ]
    }
}
