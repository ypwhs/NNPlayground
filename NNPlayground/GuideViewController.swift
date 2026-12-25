//
//  GuideViewController.swift
//  NNPlayground
//
//  纯原生离线内置使用说明页：100% 复刻原 GitBook 四页文案与两张原始配图，零外链与零网络请求。
//

import UIKit

private func localized(_ key: String) -> String {
    return NSLocalizedString(key, comment: "")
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

// MARK: - 原图全屏缩放查看器

private final class GuideImageZoomViewController: UIViewController, UIScrollViewDelegate {
    private let image: UIImage
    private let imageTitle: String
    private let scrollView = UIScrollView()
    private let imageView = UIImageView()

    init(image: UIImage, title: String) {
        self.image = image
        self.imageTitle = title
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        title = imageTitle

        let doneButton = UIBarButtonItem(
            title: localized("guide.done"),
            style: .done,
            target: self,
            action: #selector(closeZoom)
        )
        doneButton.accessibilityIdentifier = "guideZoomDone"
        navigationItem.rightBarButtonItem = doneButton

        scrollView.delegate = self
        scrollView.minimumZoomScale = 1.0
        scrollView.maximumZoomScale = 4.0
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.backgroundColor = .white
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        imageView.image = image
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .white
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)

        let safe = view.safeAreaLayoutGuide
        let frameGuide = scrollView.frameLayoutGuide
        let contentGuide = scrollView.contentLayoutGuide
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: safe.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),

            imageView.topAnchor.constraint(equalTo: contentGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentGuide.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentGuide.trailingAnchor),
            imageView.widthAnchor.constraint(equalTo: frameGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: frameGuide.heightAnchor),
        ])

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > 1.05 {
            scrollView.setZoomScale(1.0, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let targetScale: CGFloat = 2.5
            let w = scrollView.bounds.width / targetScale
            let h = scrollView.bounds.height / targetScale
            let rect = CGRect(x: point.x - w / 2, y: point.y - h / 2, width: w, height: h)
            scrollView.zoom(to: rect, animated: true)
        }
    }

    @objc private func closeZoom() {
        dismiss(animated: true)
    }
}

// MARK: - 内置说明主页面

@objcMembers final class GuideViewController: UIViewController {
    private let segmentedControl = UISegmentedControl()
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private var cardViews: [UIView] = []

    private(set) var currentSectionIndex: Int = 0
    var sectionCount: Int { return 4 }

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
            localized("guide.tab.activation"),
            localized("guide.tab.regularization"),
            localized("guide.tab.learning_rate"),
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
            contentStack.bottomAnchor.constraint(equalTo: contentGuide.bottomAnchor, constant: -20),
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

    @objc private func jumpToSection(_ sender: UIButton) {
        selectSection(sender.tag)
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
        case 1: cards = buildActivationCards()
        case 2: cards = buildRegularizationCards()
        default: cards = buildLearningRateCards()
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
            if let label = view as? UILabel,
               let text = label.text,
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                texts.append(text)
            }
            for sub in view.subviews {
                collect(from: sub)
            }
        }
        collect(from: contentStack)
        return texts
    }

    /// 返回当前分页每个 UIImageView 的渲染宽高比与原图宽高比之差绝对值，用于单测断言零拉伸。
    func renderedImageAspectRatioDiffsForCurrentSection() -> [NSNumber] {
        loadViewIfNeeded()
        view.layoutIfNeeded()
        var diffs: [NSNumber] = []
        func collect(from view: UIView) {
            if let imageView = view as? UIImageView,
               let image = imageView.image,
               imageView.bounds.height > 0,
               image.size.height > 0 {
                let rendered = imageView.bounds.width / imageView.bounds.height
                let natural = image.size.width / image.size.height
                diffs.append(NSNumber(value: Double(abs(rendered - natural))))
            }
            for sub in view.subviews {
                collect(from: sub)
            }
        }
        collect(from: contentStack)
        return diffs
    }

    private func updateCardBorders() {
        let borderColor = UIColor.separator.withAlphaComponent(0.6).cgColor
        for card in cardViews {
            card.layer.borderColor = borderColor
        }
    }

    // MARK: - 通用排版组件

    private func makeCard(title: String? = nil, views: [UIView]) -> UIView {
        let card = UIView()
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 12
        card.layer.borderWidth = 0.5
        card.layer.borderColor = UIColor.separator.withAlphaComponent(0.6).cgColor

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        if let title = title {
            let titleLabel = UILabel()
            titleLabel.text = title
            titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
            titleLabel.textColor = .label
            titleLabel.numberOfLines = 0
            stack.addArrangedSubview(titleLabel)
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

    private func makeSectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFont.systemFont(ofSize: 14.5, weight: .semibold)
        label.textColor = .label
        label.numberOfLines = 0
        return label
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

    private func makeMoreButton(targetSection: Int, accessibilityId: String) -> UIView {
        let button = UIButton(type: .system)
        button.setTitle(localized("guide.more"), for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        button.contentHorizontalAlignment = .leading
        button.tag = targetSection
        button.accessibilityIdentifier = accessibilityId
        button.addTarget(self, action: #selector(jumpToSection(_:)), for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [button, UIView()])
        row.axis = .horizontal
        row.alignment = .center
        return row
    }

    private var zoomImages: [String: (image: UIImage, title: String)] = [:]

    private func makeOriginalImageView(named name: String, accessibilityId: String, title: String) -> UIView {
        let container = UIStackView()
        container.axis = .vertical
        container.spacing = 6

        let wrapper = UIView()
        wrapper.backgroundColor = .white
        wrapper.layer.cornerRadius = 8
        wrapper.layer.borderWidth = 0.5
        wrapper.layer.borderColor = UIColor.separator.withAlphaComponent(0.5).cgColor
        wrapper.clipsToBounds = true

        let image = UIImage(named: name)
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .white
        imageView.isUserInteractionEnabled = true
        imageView.accessibilityIdentifier = accessibilityId
        imageView.accessibilityHint = localized("guide.zoom_hint")
        imageView.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(imageView)

        if let image = image {
            zoomImages[accessibilityId] = (image: image, title: title)
            let tap = UITapGestureRecognizer(target: self, action: #selector(openZoomedImage(_:)))
            imageView.addGestureRecognizer(tap)
        }

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 4),
            imageView.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -4),
            imageView.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 4),
            imageView.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -4),
        ])

        if let image = imageView.image, image.size.width > 0 {
            let ratio = image.size.height / image.size.width
            imageView.heightAnchor.constraint(equalTo: imageView.widthAnchor, multiplier: ratio).isActive = true
        }

        let hint = UILabel()
        hint.text = localized("guide.zoom_hint")
        hint.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        hint.textColor = .secondaryLabel
        hint.textAlignment = .right

        container.addArrangedSubview(wrapper)
        container.addArrangedSubview(hint)
        return container
    }

    @objc private func openZoomedImage(_ gesture: UITapGestureRecognizer) {
        guard let id = gesture.view?.accessibilityIdentifier,
              let entry = zoomImages[id],
              presentedViewController == nil else {
            return
        }
        let zoomVC = GuideImageZoomViewController(image: entry.image, title: entry.title)
        let nav = GuideNavigationController(rootViewController: zoomVC)
        nav.overrideUserInterfaceStyle = .light
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }

    private func makeLegendDotItem(color: UIColor, text: String) -> UIView {
        let container = UIView()
        let swatch = UIView()
        swatch.backgroundColor = color
        swatch.layer.cornerRadius = 2
        swatch.translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel()
        label.text = text
        label.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
        label.textColor = .label
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(swatch)
        container.addSubview(label)
        NSLayoutConstraint.activate([
            swatch.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            swatch.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            swatch.widthAnchor.constraint(equalToConstant: 14),
            swatch.heightAnchor.constraint(equalToConstant: 4),

            label.leadingAnchor.constraint(equalTo: swatch.trailingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            label.topAnchor.constraint(equalTo: container.topAnchor),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return container
    }

    private func makeDivider() -> UIView {
        let line = UIView()
        line.backgroundColor = .separator.withAlphaComponent(0.5)
        line.translatesAutoresizingMaskIntoConstraints = false
        line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return line
    }

    // MARK: - 4 个原版分页（100% 复刻原 GitBook 结构与顺序）

    private func buildOverviewCards() -> [UIView] {
        return [
            makeCard(
                title: localized("guide.overview.intro_title"),
                views: [
                    makeBodyLabel(localized("guide.overview.intro_p1")),
                    makeBodyLabel(localized("guide.overview.intro_p2")),
                ]
            ),
            makeCard(
                title: localized("guide.overview.principle_title"),
                views: [
                    makeBodyLabel(localized("guide.overview.principle_body")),
                ]
            ),
            makeCard(
                title: localized("guide.overview.params_title"),
                views: [
                    makeSectionTitle(localized("guide.overview.lr_title")),
                    makeBodyLabel(localized("guide.overview.lr_body")),
                    makeMoreButton(targetSection: 3, accessibilityId: "guideMoreLearningRate"),
                    makeDivider(),
                    makeSectionTitle(localized("guide.overview.act_title")),
                    makeBodyLabel(localized("guide.overview.act_body")),
                    makeMoreButton(targetSection: 1, accessibilityId: "guideMoreActivation"),
                    makeDivider(),
                    makeSectionTitle(localized("guide.overview.reg_title")),
                    makeBodyLabel(localized("guide.overview.reg_body")),
                    makeMoreButton(targetSection: 2, accessibilityId: "guideMoreRegularization"),
                ]
            ),
        ]
    }

    private func buildActivationCards() -> [UIView] {
        let legend = UIStackView(arrangedSubviews: [
            makeLegendDotItem(color: UIColor(red: 184/255, green: 90/255, blue: 88/255, alpha: 1), text: localized("guide.act.legend_relu")),
            makeLegendDotItem(color: UIColor(red: 111/255, green: 155/255, blue: 194/255, alpha: 1), text: localized("guide.act.legend_tanh")),
            makeLegendDotItem(color: UIColor(red: 165/255, green: 196/255, blue: 121/255, alpha: 1), text: localized("guide.act.legend_sigmoid")),
            makeLegendDotItem(color: UIColor(red: 145/255, green: 112/255, blue: 168/255, alpha: 1), text: localized("guide.act.legend_linear")),
        ])
        legend.axis = .vertical
        legend.spacing = 6

        return [
            makeCard(
                title: localized("guide.act.image_title"),
                views: [
                    makeOriginalImageView(named: "GuideActivation", accessibilityId: "guideActivationImage", title: localized("guide.act.image_title")),
                    legend,
                ]
            ),
            makeCard(
                title: localized("guide.act.relu_title"),
                views: [
                    makeBodyLabel(localized("guide.act.relu_body")),
                    makeFormulaBox([
                        "f(x)  = x (x > 0),  0 (x ≤ 0)",
                        "f'(x) = 1 (x > 0),  0 (x ≤ 0)",
                    ]),
                ]
            ),
            makeCard(
                title: localized("guide.act.sigmoid_title"),
                views: [
                    makeBodyLabel(localized("guide.act.sigmoid_body")),
                    makeFormulaBox([
                        "f(x)  = 1 / (1 + e⁻ˣ)",
                        "f'(x) = f(x)(1 − f(x))",
                    ]),
                ]
            ),
            makeCard(
                title: localized("guide.act.tanh_title"),
                views: [
                    makeBodyLabel(localized("guide.act.tanh_body")),
                    makeFormulaBox([
                        "f(x)  = (eˣ − e⁻ˣ) / (eˣ + e⁻ˣ)",
                        "f'(x) = 1 − f²(x)",
                    ]),
                ]
            ),
            makeCard(
                title: localized("guide.act.linear_title"),
                views: [
                    makeBodyLabel(localized("guide.act.linear_body")),
                    makeFormulaBox([
                        "f(x)  = x",
                        "f'(x) = 1",
                    ]),
                ]
            ),
        ]
    }

    private func buildRegularizationCards() -> [UIView] {
        return [
            makeCard(
                title: localized("guide.reg.intro_title"),
                views: [
                    makeBodyLabel(localized("guide.reg.intro_p1")),
                    makeFormulaBox([
                        "link->weight -= learningRate * (link->accErrorDer + regularizationRate * regulDer) / link->numAccumulatedDers;",
                    ]),
                    makeBodyLabel(localized("guide.reg.intro_p2")),
                ]
            ),
            makeCard(
                title: localized("guide.reg.l1_title"),
                views: [
                    makeBodyLabel(localized("guide.reg.l1_body")),
                    makeFormulaBox([
                        "f(x)  = abs(x)",
                        "f'(x) = sign(x)",
                    ]),
                ]
            ),
            makeCard(
                title: localized("guide.reg.l2_title"),
                views: [
                    makeBodyLabel(localized("guide.reg.l2_body")),
                    makeFormulaBox([
                        "f(x)  = ½ x²",
                        "f'(x) = x",
                    ]),
                ]
            ),
        ]
    }

    private func buildLearningRateCards() -> [UIView] {
        return [
            makeCard(
                title: localized("guide.lr.title"),
                views: [
                    makeFormulaBox([
                        "Wᵢⱼ⁽ˡ⁾ = Wᵢⱼ⁽ˡ⁾ − α · ∂J(W, b) / ∂Wᵢⱼ⁽ˡ⁾",
                    ]),
                    makeBodyLabel(localized("guide.lr.body")),
                ]
            ),
            makeCard(
                views: [
                    makeOriginalImageView(named: "GuideLearningRate", accessibilityId: "guideLearningRateImage", title: localized("guide.lr.title")),
                    makeBodyLabel(localized("guide.lr.caption")),
                ]
            ),
        ]
    }
}
