//
//  LossView.swift
//  NNPlayground
//
//  Created by 杨培文 on 16/5/12.
//  Copyright © 2016年 杨培文. All rights reserved.
//

import UIKit

@objcMembers class LossView: UIView {
    static let maxHistoryCount = 1000
    var train:[CGFloat] = []
    var test:[CGFloat] = []
    
    // 只处理右侧额外的安全区；普通手机左右对称的安全区保持原有绘制范围。
    // 安全区已经转换到本视图坐标，不需要机型名称、屏幕尺寸或摄像头坐标。
    @objc(plotBoundsForBounds:safeAreaInsets:windowSafeAreaInsets:)
    class func plotBounds(for bounds: CGRect, safeAreaInsets: UIEdgeInsets,
                          windowSafeAreaInsets: UIEdgeInsets) -> CGRect {
        guard windowSafeAreaInsets.right > windowSafeAreaInsets.left else { return bounds }
        let inset = min(bounds.width, max(0, safeAreaInsets.right))
        return CGRect(x: bounds.minX, y: bounds.minY,
                      width: bounds.width - inset, height: bounds.height)
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 折叠或旋转后重新缩放整条曲线，而不是裁掉被遮挡的数据。
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard train.count >= 2, test.count >= train.count else {
            return
        }
        let context = UIGraphicsGetCurrentContext();
        var max:CGFloat = 0, min:CGFloat = train[0];
        for d in train{
            if d > max{
                max = d
            }
            if d < min{
                min = d
            }
        }
        for d in test{
            if d > max{
                max = d
            }
            if d < min{
                min = d
            }
        }
        
        min *= 0.9
        var delta = (max - min)*1.1
        if delta <= 0 || !delta.isFinite {
            delta = 1.0
        }
        
        let plot = Self.plotBounds(for: bounds, safeAreaInsets: safeAreaInsets,
                                   windowSafeAreaInsets: window?.safeAreaInsets ?? .zero)
        guard plot.width > 0, plot.height > 0 else { return }
        let width = plot.width
        let height = plot.height
        let n = train.count
        
        var trainpoints = [CGPoint]()
        let w2:Int = 5000
        if n < w2{
            for i in 0..<n{
                trainpoints.append(CGPoint(x: width*CGFloat(i)/CGFloat(n-1), y: (1 - (train[i] - min) / delta) * height))
            }
        }else{
            for i in 0..<w2{
                trainpoints.append(CGPoint(x: width*CGFloat(i)/CGFloat(w2), y: (1 - (train[i * n / w2] - min) / delta) * height))
            }
        }
        
        var testpoints = [CGPoint]()
        if n < w2{
            for i in 0..<n{
                testpoints.append(CGPoint(x: width*CGFloat(i)/CGFloat(n-1), y: (1 - (test[i] - min) / delta) * height))
            }
        }else{
            for i in 0..<w2{
                testpoints.append(CGPoint(x: width*CGFloat(i)/CGFloat(w2), y: (1 - (test[i * n / w2] - min) / delta) * height))
            }
        }
        
        context?.setLineWidth(1.0)
        UIColor(white: 0, alpha: 0.2).setStroke()
        context?.addLines(between: trainpoints)
        context?.drawPath(using: .stroke)
        
        UIColor.black.setStroke()
        context?.addLines(between: testpoints)
        context?.drawPath(using: .stroke)
    }
    
    private func compactHistoryIfNeeded() {
        while min(train.count, test.count) > Self.maxHistoryCount {
            let count = min(train.count, test.count)
            var compactedTrain: [CGFloat] = []
            var compactedTest: [CGFloat] = []
            compactedTrain.reserveCapacity(count / 2 + 2)
            compactedTest.reserveCapacity(count / 2 + 2)

            var i = 0
            while i < count {
                compactedTrain.append(train[i])
                compactedTest.append(test[i])
                i += 2
            }
            let lastIndex = count - 1
            if lastIndex % 2 != 0 {
                compactedTrain.append(train[lastIndex])
                compactedTest.append(test[lastIndex])
            }
            train = compactedTrain
            test = compactedTest
        }
    }

    func addLoss(_ a:Double, b:Double){
        train.append(CGFloat(a))
        test.append(CGFloat(b))
        compactHistoryIfNeeded()
        setNeedsDisplay()
    }
    
    func clearData(){
        train = []
        test = []
        setNeedsDisplay()
    }
    
}
