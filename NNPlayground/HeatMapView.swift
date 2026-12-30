//
//  HeatMap.swift
//  NNPlayground
//
//  Created by 杨培文 on 16/4/21.
//  Copyright © 2016年 杨培文. All rights reserved.
//

import UIKit
@objcMembers class HeatMapView: UIView {
    let NUM_SHADES = 256

    override init(frame: CGRect) {
        super.init(frame: frame)
        initLayer()
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        initLayer()
    }

    var backgroundLayer = CALayer()
    var dataLayer = CALayer()

    private let trainBorderLayer = CAShapeLayer()
    private let testBorderLayer = CAShapeLayer()
    private let blueFillLayer = CAShapeLayer()
    private let orangeFillLayer = CAShapeLayer()
    private var lastDataLayoutSize: CGSize = .zero

    private var shapeLayers: [CAShapeLayer] {
        [trainBorderLayer, testBorderLayer, blueFillLayer, orangeFillLayer]
    }

    func initLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundLayer.frame = bounds
        if backgroundLayer.superlayer == nil {
            self.layer.insertSublayer(backgroundLayer, at: 0)
        }
        dataLayer.frame = bounds
        if dataLayer.superlayer == nil {
            self.layer.insertSublayer(dataLayer, at: 1)
        }

        trainBorderLayer.fillColor = white.cgColor
        testBorderLayer.fillColor = black.cgColor
        blueFillLayer.fillColor = blue.cgColor
        orangeFillLayer.fillColor = orange.cgColor

        for shapeLayer in shapeLayers {
            shapeLayer.frame = dataLayer.bounds
            if shapeLayer.superlayer == nil {
                dataLayer.addSublayer(shapeLayer)
            }
        }
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundLayer.frame = bounds
        dataLayer.frame = bounds
        for shapeLayer in shapeLayers {
            shapeLayer.frame = dataLayer.bounds
        }
        CATransaction.commit()

        if lastDataLayoutSize != bounds.size {
            lastDataLayoutSize = bounds.size
            if !trainx.isEmpty || !testx.isEmpty {
                rebuildDataLayers()
            }
        }
    }

    func setBackground(_ image: UIImage) {
        backgroundLayer.contents = image.cgImage
        self.setNeedsDisplay()
    }

    var trainx: [[Double]] = []
    var trainy: [Double] = []
    var testx: [[Double]] = []
    var testy: [Double] = []

    func setData(_ x1: UnsafeMutablePointer<Double>, x2: UnsafeMutablePointer<Double>, y: UnsafeMutablePointer<Double>, size: Int) {
        let count = max(0, size)
        trainx.removeAll(keepingCapacity: true)
        trainy.removeAll(keepingCapacity: true)
        trainx.reserveCapacity(count)
        trainy.reserveCapacity(count)
        for i in 0..<count {
            trainx.append([x1[i], x2[i]])
            trainy.append(y[i])
        }
        testx.removeAll(keepingCapacity: true)
        testy.removeAll(keepingCapacity: true)
        rebuildDataLayers()
    }

    func setTestData(_ x1: UnsafeMutablePointer<Double>, x2: UnsafeMutablePointer<Double>, y: UnsafeMutablePointer<Double>, size: Int) {
        let count = max(0, size)
        testx.removeAll(keepingCapacity: true)
        testy.removeAll(keepingCapacity: true)
        testx.reserveCapacity(count)
        testy.reserveCapacity(count)
        for i in 0..<count {
            testx.append([x1[i], x2[i]])
            testy.append(y[i])
        }
        rebuildDataLayers()
    }

    private func rebuildDataLayers() {
        let size = bounds.size
        lastDataLayoutSize = size

        guard size.width > 0, size.height > 0 else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            trainBorderLayer.path = nil
            testBorderLayer.path = nil
            blueFillLayer.path = nil
            orangeFillLayer.path = nil
            CATransaction.commit()
            return
        }

        let halfWidth = Double(size.width / 2)
        let halfHeight = Double(size.height / 2)

        let trainBorderPath = CGMutablePath()
        let testBorderPath = CGMutablePath()
        let blueFillPath = CGMutablePath()
        let orangeFillPath = CGMutablePath()

        let trainCount = min(trainx.count, trainy.count)
        for i in 0..<trainCount {
            let x1 = trainx[i][0]
            let x2 = trainx[i][1]
            if abs(x1) > 1 || abs(x2) > 1 {
                continue
            }
            let px = halfWidth * x1 + halfWidth
            let py = halfHeight - halfHeight * x2
            trainBorderPath.addEllipse(in: CGRect(x: px - 1, y: py - 1, width: 6.0, height: 6.0))
            let fillRect = CGRect(x: px, y: py, width: 4.0, height: 4.0)
            if trainy[i] > 0 {
                blueFillPath.addEllipse(in: fillRect)
            } else {
                orangeFillPath.addEllipse(in: fillRect)
            }
        }

        let testCount = min(testx.count, testy.count)
        for i in 0..<testCount {
            let x1 = testx[i][0]
            let x2 = testx[i][1]
            if abs(x1) > 1 || abs(x2) > 1 {
                continue
            }
            let px = halfWidth * x1 + halfWidth
            let py = halfHeight - halfHeight * x2
            testBorderPath.addEllipse(in: CGRect(x: px - 1, y: py - 1, width: 6.0, height: 6.0))
            let fillRect = CGRect(x: px, y: py, width: 4.0, height: 4.0)
            if testy[i] > 0 {
                blueFillPath.addEllipse(in: fillRect)
            } else {
                orangeFillPath.addEllipse(in: fillRect)
            }
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trainBorderLayer.path = trainBorderPath.isEmpty ? nil : trainBorderPath
        testBorderLayer.path = testBorderPath.isEmpty ? nil : testBorderPath
        blueFillLayer.path = blueFillPath.isEmpty ? nil : blueFillPath
        orangeFillLayer.path = orangeFillPath.isEmpty ? nil : orangeFillPath
        CATransaction.commit()
    }

    let orange = UIColor(red: 245/256.0, green: 147/256.0, blue: 34/256.0, alpha: 1)
    let blue = UIColor(red: 8/256.0, green: 119/256.0, blue: 189/256.0, alpha: 1)
    let white = UIColor(red: 232/256.0, green: 234/256.0, blue: 235/256.0, alpha: 1)
    let black = UIColor(white: 0, alpha: 0.87)

}
