//
//  SpreadView.swift
//  UIPlayground
//
//  Created by 陈禹志 on 16/4/26.
//  Copyright © 2016年 com.insta. All rights reserved.
//

import UIKit

@objcMembers class SpreadView: UIView {
    
    var layers = 3
    let minLayers = 2
    let maxLayers = 7
    let maxNodes = 8
    var buttonWidth:CGFloat = 30
    var subNodeButtonY:CGFloat = 114
    private var dimView: UIView?
    
    var regenerate: (() -> Void)?
    @IBAction func Regenerate(_ sender: UIButton) {
        // 仅静默同步界面为默认值，统一由 regenerate 回调执行一次模型重置
        resetAlpha(setCircleButton)
        
        // slider
        setRatioSlider.setValue(0.5, animated: true)
        setRatioLabel.text = String(format: NSLocalizedString("set train data", comment: "训练数据百分比"), 5)
        
        setNoiseSlider.setValue(0, animated: true)
        setNoiseLabel.text = String(format: NSLocalizedString("set noise", comment: "噪声"), 0)
        
        setBatchSizeSlider.setValue(9.0 / 29.0, animated: true)
        setBatchSizeLabel.text = String(format: NSLocalizedString("set batch size", comment: "batch size"), 10)
        
        // layers & node buttons
        layers = 3
        addLayerButton.isEnabled = true
        subLayerButton.isEnabled = true
        addLayerLabel.text = String(format: NSLocalizedString("set hidden layer", comment: "Hidden Layer"), 1)
        for i in 0...5 {
            let isHidden = (i != 0)
            addNodeButton[i].isHidden = isHidden
            subNodeButton[i].isHidden = isHidden
            addNodeButton[i].isEnabled = true
            subNodeButton[i].isEnabled = true
        }
        
        // dropDown
        learningRateButton.setTitle("0.03", for: .normal)
        learningRateDropView.labelIsSelected = 5
        activationButton.setTitle("Tanh", for: .normal)
        activationDropView.labelIsSelected = 1
        regularizationButton.setTitle("None", for: .normal)
        regularizationDropView.labelIsSelected = 0
        regularizationRateButton.setTitle("0", for: .normal)
        regularizationRateDropView.labelIsSelected = 0
        
        regenerate?()
    }
    
    // MARK: - 使用说明
    var didHide: (() -> Void)?
    var introduce: (() -> Void)?
    @IBAction func IntroduceAction(_ sender: UIButton) {
        self.hide()
        introduce?()
    }
    // MARK: - SetData
    var setCircleData: (() -> Void)?
    var setExclusiveOrData: (() -> Void)?
    var setGaussianData: (() -> Void)?
    var setSpiralData: (() -> Void)?
    @objc var setCustomData: (() -> Void)?
    
    @IBOutlet weak var setCircleButton: SelectDataButton!
    @IBOutlet weak var setExclusiveOrButton: SelectDataButton!
    @IBOutlet weak var setGaussianButton: SelectDataButton!
    @IBOutlet weak var setSpiralButton: SelectDataButton!
    @objc let setCustomButton = SelectDataButton(type: .custom)
    
    private var setDataButtonWidthConstraint: NSLayoutConstraint?
    private var datasetSpacingConstraints: [NSLayoutConstraint] = []
    private var dataTitleLabelRef: UILabel?
    private var cachedCustomThumbnail: UIImage?
    private var hasExplicitDatasetSelection = false
    
    func resetAlpha(_ sender: SelectDataButton) {
        hasExplicitDatasetSelection = true
        let setDataButtons: [SelectDataButton?] = [setCircleButton, setExclusiveOrButton, setGaussianButton, setSpiralButton, setCustomButton]
        for i in setDataButtons {
            i?.isChosen = (i == sender)
        }
    }
    
    @objc func updateCustomDatasetThumbnail(_ image: UIImage) {
        cachedCustomThumbnail = image
        setCustomButton.setBackgroundImage(image, for: .normal)
    }
    
    @objc func selectCustomDatasetButton() {
        resetAlpha(setCustomButton)
    }
    
    @IBAction func setCircle(_ sender: SelectDataButton) {
        setCircleData?()
        resetAlpha(sender)
    }
    @IBAction func setExclusiveOr(_ sender: SelectDataButton) {
        setExclusiveOrData?()
        resetAlpha(sender)
    }
    @IBAction func setGaussian(_ sender: SelectDataButton) {
        setGaussianData?()
        resetAlpha(sender)
    }
    @IBAction func setSpiral(_ sender: SelectDataButton) {
        setSpiralData?()
        resetAlpha(sender)
    }
    @objc func setCustom(_ sender: SelectDataButton) {
        setCustomData?()
    }
    
    // MARK: - UISlider
    var setRatio: ((_ current: Int) -> Void)?
    var setNoise: ((_ current: Int) -> Void)?
    var setBatchSize: ((_ current: Int) -> Void)?
    
    @IBOutlet weak var setRatioSlider: EasySlider!
    @IBOutlet weak var setNoiseSlider: EasySlider!
    @IBOutlet weak var setBatchSizeSlider: EasySlider!
    @IBOutlet weak var setRatioLabel: UILabel!
    @IBOutlet weak var setNoiseLabel: UILabel!
    @IBOutlet weak var setBatchSizeLabel: UILabel!
    
    func setSpacing(_ sender: EasySlider, total: Float) -> Int {
        let spacing = (sender.maximumValue - sender.minimumValue) / total
        let rawNum = Int(((sender.value - sender.minimumValue) / spacing).rounded())
        let num = min(Int(total), max(0, rawNum))
        sender.setValue(sender.minimumValue + Float(num) * spacing, animated: true)
        return num
    }
    
    @IBAction func setRatioAction(_ sender: EasySlider) {
        let num = setSpacing(sender, total: 8)
        setRatio?(num)
        setRatioLabel.text = String(format: NSLocalizedString("set train data", comment: "训练数据百分比"), num + 1)
    }
    @IBAction func setNoiseAction(_ sender: EasySlider) {
        let num = setSpacing(sender, total: 10)
        setNoise?(num)
        setNoiseLabel.text = String(format: NSLocalizedString("set noise", comment: "噪声"), num * 5)
    }
    @IBAction func setBatchSizeAction(_ sender: EasySlider) {
        let num = setSpacing(sender, total: 29)
        setBatchSize?(num)
        setBatchSizeLabel.text = String(format: NSLocalizedString("set batch size", comment: "batch size"), num + 1)
    }
    
    // MARK: - AddLayer
    var addLayer: (() -> Void)?
    @IBOutlet weak var addLayerLabel: UILabel!
    
    func addLayerButtons(_ sender:AddButton) {
        if sender.isAddButton && layers < maxLayers {
            layers += 1
            addLayer?()
            
//            hideAddButton(addNodeButton[layers - 3], hide: false)
//            hideAddButton(subNodeButton[layers - 3], hide: false)
            
//            transitionSender(addNodeButton[layers - 3], hide: false)
//            transitionSender(subNodeButton[layers - 3], hide: false)
            // duang
            for i in 0..<layers-3 {
                stretchTransition(addNodeButton[i], toLeft: true, changeHidden: false)
                stretchTransition(subNodeButton[i], toLeft: true, changeHidden: false)
            }
            
            if layers - 3 > 0 {
                stretchTransition(addNodeButton[layers - 3], toLeft: false, changeHidden: true)
                stretchTransition(subNodeButton[layers - 3], toLeft: false, changeHidden: true)
            }
            else {
                transitionSender(addNodeButton[layers - 3], hide: false)
                transitionSender(subNodeButton[layers - 3], hide: false)
            }
            
            // 锁死
            if layers != 3 {
                if !addNodeButton[layers - 4].isEnabled {
                    addNodeButton[layers - 3].isEnabled = false
                }
                else {
                    addNodeButton[layers - 3].isEnabled = true
                }
                if !subNodeButton[layers - 4].isEnabled {
                    subNodeButton[layers - 3].isEnabled = false
                }
                else {
                    subNodeButton[layers - 3].isEnabled = true
                }
            }
            else {
                addNodeButton[0].isEnabled = true
                subNodeButton[0].isEnabled = true
            }
        }
        if !sender.isAddButton && layers > 2 {
            layers -= 1
            addLayer?()
            
//            hideAddButton(addNodeButton[layers - 2], hide: true)
//            hideAddButton(subNodeButton[layers - 2], hide: true)
            
            // duang
            for i in 0..<layers-2 {
                stretchTransition(addNodeButton[i], toLeft: false, changeHidden: false)
                stretchTransition(subNodeButton[i], toLeft: false, changeHidden: false)
            }
            
            if layers - 2 > 0 {
                stretchTransition(addNodeButton[layers - 2], toLeft: true, changeHidden: true)
                stretchTransition(subNodeButton[layers - 2], toLeft: true, changeHidden: true)
            }
            else {
                hideAddButton(addNodeButton[layers - 2], hide: true)
                hideAddButton(subNodeButton[layers - 2], hide: true)
            }
        }
        
        if layers >= maxLayers {
            addLayerButton.isEnabled = false
        }
        else {
            addLayerButton.isEnabled = true
        }
        if layers <= minLayers {
            subLayerButton.isEnabled = false
        }
        else {
            subLayerButton.isEnabled = true
        }
        
        if layers == 3{
            addLayerLabel.text = String(format: NSLocalizedString("set hidden layer", comment: "Hidden Layer"), layers - 2)
        }
        else {
            addLayerLabel.text = String(format: NSLocalizedString("set hidden layers", comment: "Hidden Layer"), layers - 2)
        }
    }
    
    @IBOutlet weak var addLayerButton: AddButton!
    @IBOutlet weak var subLayerButton: AddButton!
    @IBAction func addLayerAction(_ sender: AddButton) {
        addLayerButtons(sender)
    }
    @IBAction func subLayerAction(_ sender: AddButton) {
        addLayerButtons(sender)
    }
    
    // MARK: - AddNode
    var addNode: ((_ layer: Int, _ num: Int) -> Int)?
    @objc func addNodeAction(_ sender:AddButton) {
        var num = 1
        var nodes = 4
        if sender.isAddButton {
            for i in addNodeButton {
                if i == sender {
                    nodes = addNode!(num, 1)
                    break
                }
                num += 1
            }
        }
        else {
            for i in subNodeButton {
                if i == sender {
                    nodes = addNode!(num, -1)
                    break
                }
                num += 1
            }
        }
        if nodes >= maxNodes || nodes == 1 {
            sender.isEnabled = false
        }
        else{
            if sender.isAddButton {
                subNodeButton[num - 1].isEnabled = true
            }
            else {
                addNodeButton[num - 1].isEnabled = true
            }
        }
        
    }
    
    lazy var addNodeButton: [AddButton] = {
        let view = AddButton()
        view.frame = CGRect(x: 50, y: 100, width: 30, height: 30)
        view.addTarget(self, action: #selector(addNodeAction), for: .touchUpInside)
        var views = [view]
        for i in 2...6 {
            let view = AddButton()
            view.frame = CGRect(x: i*50, y: 100, width: 30, height: 30)
            view.addTarget(self, action: #selector(addNodeAction), for: .touchUpInside)
            views.append(view)
        }
        
        return views
    }()
    
    lazy var subNodeButton: [AddButton] = {
        let view = AddButton()
        view.frame = CGRect(x: 50, y: 150, width: 30, height: 30)
        view.isAddButton = false
        view.addTarget(self, action: #selector(addNodeAction), for: .touchUpInside)
        var views = [view]
        for i in 2...6 {
            let view = AddButton()
            view.isAddButton = false
            view.frame = CGRect(x: i*50, y: 150, width: 30, height: 30)
            view.addTarget(self, action: #selector(addNodeAction), for: .touchUpInside)
            views.append(view)
        }
        return views
    }()

    // MARK: - DropDown
    @IBOutlet weak var learningRateButton: DropDownButton!
    var setLearningRate: ((_ num: Int) -> Void)?
    lazy var learningRateDropView: DropDownView = {
        let view = DropDownView()
        view.labelName = ["0.00001","0.0001","0.001","0.003","0.01","0.03","0.1","0.3","1","3","10"]
        view.showSelectedLabel = {(name: String, num: Int) in
            self.learningRateButton.setTitle(name, for: UIControl.State())
            view.hide()
            self.setLearningRate?(num)
        }
        view.labelIsSelected = 5
        return view
    }()
    @IBAction func learningRateDrop(_ sender: DropDownButton) {
        if let window = self.window {
            learningRateDropView.showInView(window,button: sender)
        }
    }
    
    
    @IBOutlet weak var activationButton: DropDownButton!
    var setActivation: ((_ num: Int) -> Void)?
    lazy var activationDropView: DropDownView = {
        let view = DropDownView()
        view.labelName = ["ReLU","Tanh","Sigmoid","Linear"]
        view.showSelectedLabel = {(name: String, num: Int) in
            self.activationButton.setTitle(name, for: UIControl.State())
            view.hide()
            self.setActivation?(num)
        }
        view.labelIsSelected = 1
        return view
    }()
    @IBAction func activationDrop(_ sender: DropDownButton) {
        if let window = self.window {
            activationDropView.showInView(window,button: sender)
        }
    }
    
    
    @IBOutlet weak var regularizationButton: DropDownButton!
    var setRegularization: ((_ num: Int) -> Void)?
    lazy var regularizationDropView: DropDownView = {
        let view = DropDownView()
        view.labelName = ["None","L1","L2"]
        view.showSelectedLabel = {(name: String, num: Int) in
            self.regularizationButton.setTitle(name, for: UIControl.State())
            view.hide()
            self.setRegularization?(num)
        }
        view.labelIsSelected = 0
        return view
    }()
    @IBAction func regularizationDrop(_ sender: DropDownButton) {
        if let window = self.window {
            regularizationDropView.showInView(window,button: sender)
        }
    }
    
    
    @IBOutlet weak var regularizationRateButton: DropDownButton!
    var setRegularizationRate: ((_ num: Int) -> Void)?
    lazy var regularizationRateDropView: DropDownView = {
        let view = DropDownView()
        view.labelName = ["0","0.001","0.003","0.01","0.03","0.1","0.3","1","3","10"]
        view.showSelectedLabel = {(name: String, num: Int) in
            self.regularizationRateButton.setTitle(name, for: UIControl.State())
            view.hide()
            self.setRegularizationRate?(num)
        }
        view.labelIsSelected = 0
        return view
    }()
    
    @IBAction func regularizationRateDrop(_ sender: DropDownButton) {
        if let window = self.window {
            regularizationRateDropView.showInView(window,button: sender)
        }
    }
        
    //MARK: - View
    func showInView(_ view:UIView) {
        frame = view.bounds
        backgroundColor = UIColor.clear
        
        let dim = UIView(frame: view.bounds)
        dim.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.3)
        dim.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(SpreadView.hide)))
        view.addSubview(dim)
        dimView = dim
        
        view.addSubview(self)
        layoutIfNeeded()
        alpha = 0
        UIView.animate(withDuration: 0.2, delay: 0.0, options: .curveEaseIn, animations: {
            self.alpha = 1
        }, completion: { _ in
        })
    }
    
    @objc func hide() {
        UIView.animate(withDuration: 0.2, delay: 0.1, options: .curveEaseOut, animations: {
            self.alpha = 0
            self.dimView?.alpha = 0
        }, completion: {[weak self]  _ in
            self?.removeFromSuperview()
            self?.dimView?.removeFromSuperview()
            self?.dimView = nil
            self?.didHide?()
        })
    }
    
    var isFirstTimeBeenAddAsSubview = true
    
    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        
        if isFirstTimeBeenAddAsSubview {
            isFirstTimeBeenAddAsSubview = false
            
            makeUI()
            
            let tap = UITapGestureRecognizer(target: self, action: #selector(SpreadView.hide))
            self.addGestureRecognizer(tap)
            
            tap.cancelsTouchesInView = true
            tap.delegate = self
        }
    }
    
    func makeUI() {
        
        if !hasExplicitDatasetSelection {
            setCircleButton.isChosen = true
        }
        
        // 配置第 5 个手绘数据集按钮，保持单列纵向排列在螺旋按钮正下方
        setCustomButton.translatesAutoresizingMaskIntoConstraints = false
        setCustomButton.accessibilityIdentifier = "reviewCustomData"
        setCustomButton.accessibilityLabel = NSLocalizedString("draw.entry_label", comment: "")
        let initialThumb = cachedCustomThumbnail ?? CustomDatasetHelper.renderThumbnail(x1: [], x2: [], y: [], size: 200)
        cachedCustomThumbnail = initialThumb
        setCustomButton.setBackgroundImage(initialThumb, for: .normal)
        setCustomButton.addTarget(self, action: #selector(setCustom(_:)), for: .touchUpInside)
        addSubview(setCustomButton)
        
        let setDataButtonWidth = NSLayoutConstraint(item: setCircleButton!, attribute: .width, relatedBy: .equal, toItem: nil, attribute: .notAnAttribute, multiplier: 1, constant: buttonWidth + 10)
        setDataButtonWidthConstraint = setDataButtonWidth
        let addLayerButtonWidth = NSLayoutConstraint(item: addLayerButton!, attribute: .width, relatedBy: .equal, toItem: nil, attribute: .notAnAttribute, multiplier: 1, constant: buttonWidth)
        let customConstraints: [NSLayoutConstraint] = [
            setCustomButton.leadingAnchor.constraint(equalTo: setSpiralButton.leadingAnchor),
            setCustomButton.widthAnchor.constraint(equalTo: setCircleButton.widthAnchor),
            setCustomButton.heightAnchor.constraint(equalTo: setCustomButton.widthAnchor),
        ]
        let customTop = setCustomButton.topAnchor.constraint(equalTo: setSpiralButton.bottomAnchor, constant: 8)
        NSLayoutConstraint.activate([setDataButtonWidth, addLayerButtonWidth, customTop] + customConstraints)
        
        // 收集数据集按钮纵向间距约束，供 layoutSubviews 根据可用高度自适应缩放
        datasetSpacingConstraints = [customTop]
        for constraint in constraints {
            if constraint.firstAttribute == .top && constraint.secondAttribute == .bottom {
                let isDatasetPair =
                    (constraint.firstItem === setGaussianButton && constraint.secondItem === setCircleButton) ||
                    (constraint.firstItem === setExclusiveOrButton && constraint.secondItem === setGaussianButton) ||
                    (constraint.firstItem === setSpiralButton && constraint.secondItem === setExclusiveOrButton) ||
                    (constraint.firstItem === setCircleButton && constraint.secondItem is UILabel)
                if isDatasetPair {
                    datasetSpacingConstraints.append(constraint)
                    if constraint.firstItem === setCircleButton, let titleLabel = constraint.secondItem as? UILabel {
                        dataTitleLabelRef = titleLabel
                    }
                }
            }
        }
        
        self.layoutIfNeeded()
        updateDatasetButtonsLayoutIfNeeded()
        
        subNodeButtonY = setRatioSlider.frame.minY
        for i in 0...5 {
            self.addSubview(addNodeButton[i])
            (addNodeButton[i] as AddButton).frame.origin = CGPoint(x: (addNodeButton[i] as AddButton).frame.minX, y: subNodeButtonY + 2 * buttonWidth)
            self.addSubview(subNodeButton[i])
            (subNodeButton[i] as AddButton).frame.origin = CGPoint(x: (subNodeButton[i] as AddButton).frame.minX, y: subNodeButtonY)
            if i != 0 {
                addNodeButton[i].isHidden = true
                subNodeButton[i].isHidden = true
            }
        }
        
        for subview in subviews {
            if let button = subview as? UIButton,
               let actions = button.actions(forTarget: self, forControlEvent: .touchUpInside),
               actions.contains("IntroduceAction:") {
                button.accessibilityIdentifier = "introduceButton"
                button.accessibilityLabel = NSLocalizedString("guide.title", comment: "")
            }
            guard let label = subview as? UILabel else { continue }
            label.layer.shadowColor = UIColor.black.cgColor
            label.layer.shadowOpacity = 0.8
            label.layer.shadowRadius = 2
            label.layer.shadowOffset = .zero
            label.layer.masksToBounds = false
        }
        
    }
    
    private func updateDatasetButtonsLayoutIfNeeded() {
        guard let widthConstraint = setDataButtonWidthConstraint,
              let titleLabel = dataTitleLabelRef,
              bounds.height > 0 else { return }
        let topY = titleLabel.frame.maxY
        guard topY > 0 else { return }
        let bottomMargin = max(safeAreaInsets.bottom, 12) + 8
        let availableHeight = bounds.height - topY - bottomMargin
        let spacing: CGFloat = availableHeight < 250 ? 6 : 8
        let titleGap: CGFloat = availableHeight < 250 ? 8 : 10
        let maxSide = buttonWidth + 10
        let rawSide = (availableHeight - titleGap - spacing * 4) / 5.0
        let side = max(30, min(maxSide, floor(rawSide)))
        
        var changed = false
        if abs(widthConstraint.constant - side) > 0.5 {
            widthConstraint.constant = side
            changed = true
        }
        for constraint in datasetSpacingConstraints {
            let target: CGFloat = (constraint.firstItem === setCircleButton) ? titleGap : spacing
            if abs(constraint.constant - target) > 0.5 {
                constraint.constant = target
                changed = true
            }
        }
        if changed {
            setNeedsLayout()
        }
    }
    
    private func updateNodeButtonsLayout() {
        let sliderY = setRatioSlider.frame.minY
        guard sliderY > 0 else { return }
        subNodeButtonY = sliderY
        let datasetResolved = setCircleButton.frame.width > 0 && setCircleButton.frame.width <= buttonWidth + 10.5
        let minAllowedX = setCircleButton.frame.maxX + 16
        let needsHorizontalShift = datasetResolved && subNodeButton[0].frame.origin.x < minAllowedX
        let spacing = subNodeButton[0].frame.width + 20
        for i in 0...5 {
            var subFrame = subNodeButton[i].frame
            var addFrame = addNodeButton[i].frame
            if needsHorizontalShift {
                let targetX = minAllowedX + CGFloat(i) * spacing
                subFrame.origin.x = targetX
                addFrame.origin.x = targetX
            }
            subFrame.origin.y = subNodeButtonY
            addFrame.origin.y = subNodeButtonY + 2 * buttonWidth
            subNodeButton[i].frame = subFrame
            addNodeButton[i].frame = addFrame
        }
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        updateDatasetButtonsLayoutIfNeeded()
        updateNodeButtonsLayout()
    }
    
}

extension SpreadView: UIGestureRecognizerDelegate {
    
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if touch.view != self {
            return false
        }
        return true
    }
    
}
