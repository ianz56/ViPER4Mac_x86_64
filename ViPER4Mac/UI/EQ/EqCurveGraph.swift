// ViPER4Mac/UI/EQ/EqCurveGraph.swift
import AppKit
import SwiftUI

let dbMin: Float = -12
let dbMax: Float = 12
let dbGridLines: [Float] = [-12, -6, 0, 6, 12]

struct EqCurveGraph: View {
    let bands: [Float]
    let bandCount: Int
    var height: CGFloat = 120
    var interactive: Bool = true
    var onTap: (() -> Void)?
    
    var body: some View {
        Canvas { context, size in
            drawGraph(context: context, size: size)
        }
        .frame(height: height)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.5))
        )
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture {
            if interactive { onTap?() }
        }
    }
    
    private func drawGraph(context: GraphicsContext, size: CGSize) {
        let paddingLeft: CGFloat = 28
        let paddingRight: CGFloat = 12
        let paddingTop: CGFloat = 16
        let paddingBottom: CGFloat = 20
        
        let graphWidth = size.width - paddingLeft - paddingRight
        let graphHeight = size.height - paddingTop - paddingBottom
        
        let gridColor = Color.white.opacity(0.1)
        let dbLabelColor = Color.white.opacity(0.4)
        let freqLabelColor = Color.secondary
        
        for db in dbGridLines {
            let y = paddingTop + graphHeight * CGFloat(1.0 - (db - dbMin) / (dbMax - dbMin))
            var gridPath = Path()
            gridPath.move(to: CGPoint(x: paddingLeft, y: y))
            gridPath.addLine(to: CGPoint(x: size.width - paddingRight, y: y))
            context.stroke(gridPath, with: .color(gridColor), lineWidth: 0.5)
            
            let label: String
            if db > 0 {
                label = "+\(Int(db))"
            } else if db == 0 {
                label = "0"
            } else {
                label = "\(Int(db))"
            }
            let text = Text(label).font(.system(size: 7, design: .monospaced)).foregroundColor(dbLabelColor)
            context.draw(text, at: CGPoint(x: paddingLeft - 4, y: y), anchor: .trailing)
        }
        
        guard bands.count >= bandCount, bandCount > 1 else { return }
        
        let points: [CGPoint] = (0 ..< bandCount).map { i in
            let x = paddingLeft + graphWidth * CGFloat(i) / CGFloat(bandCount - 1)
            let db = min(max(bands[i], dbMin), dbMax)
            let y = paddingTop + graphHeight * CGFloat(1.0 - (db - dbMin) / (dbMax - dbMin))
            return CGPoint(x: x, y: y)
        }
        
        let curvePath = buildSplinePath(points: points)
        
        var fillPath = curvePath
        fillPath.addLine(to: CGPoint(x: points.last!.x, y: paddingTop + graphHeight))
        fillPath.addLine(to: CGPoint(x: points.first!.x, y: paddingTop + graphHeight))
        fillPath.closeSubpath()
        
        let gradient = Gradient(colors: [
            Color.accentColor.opacity(0.35), Color.accentColor.opacity(0.0),
        ])
        context.fill(
            fillPath,
            with: .linearGradient(
                gradient,
                startPoint: CGPoint(x: 0, y: paddingTop),
                endPoint: CGPoint(x: 0, y: paddingTop + graphHeight)
            )
        )
        
        context.stroke(curvePath, with: .color(.accentColor), lineWidth: 2)
        
        let dotRadius: CGFloat = bandCount > 15 ? 2 : 3
        for pt in points {
            let dotRect = CGRect(
                x: pt.x - dotRadius, y: pt.y - dotRadius,
                width: dotRadius * 2, height: dotRadius * 2
            )
            context.fill(Path(ellipseIn: dotRect), with: .color(.accentColor))
        }
        
        let graphLabels = EqLabels.graphLabels(for: bandCount)
        let step = EqLabels.labelStep(for: bandCount)
        let fontSize: CGFloat = bandCount > 15 ? 6 : 8
        
        for (i, pt) in points.enumerated() {
            if i % step == 0 {
                let label = graphLabels[safe: i] ?? ""
                let text = Text(label).font(.system(size: fontSize, design: .monospaced)).foregroundColor(freqLabelColor)
                context.draw(text, at: CGPoint(x: pt.x, y: paddingTop + graphHeight + 10), anchor: .center)
            }
        }
        
        if bandCount <= 15 {
            for (i, pt) in points.enumerated() {
                let valText = String(format: "%.1f", bands[i])
                let text = Text(valText).font(.system(size: 7, weight: .medium, design: .monospaced))
                    .foregroundColor(.accentColor)
                context.draw(text, at: CGPoint(x: pt.x, y: pt.y - 8), anchor: .center)
            }
        }
    }
}

private func buildSplinePath(points: [CGPoint]) -> Path {
    var path = Path()
    let n = points.count
    guard n > 0 else { return path }
    path.move(to: points[0])
    if n == 1 { return path }
    if n == 2 {
        path.addLine(to: points[1])
        return path
    }
    
    let tension: CGFloat = 0.3
    let damping: CGFloat = 0.15
    
    for i in 0 ..< (n - 1) {
        let prev = points[max(0, i - 1)]
        let curr = points[i]
        let next = points[i + 1]
        let afterNext = points[min(n - 1, i + 2)]
        
        var t1 = tension
        let isLocalMax = curr.y <= prev.y && curr.y <= next.y
        let isLocalMin = curr.y >= prev.y && curr.y >= next.y
        if isLocalMax || isLocalMin { t1 = damping }
        
        var t2 = tension
        let isNextLocalMax = next.y <= curr.y && next.y <= afterNext.y
        let isNextLocalMin = next.y >= curr.y && next.y >= afterNext.y
        if isNextLocalMax || isNextLocalMin { t2 = damping }
        
        let cp1x = curr.x + (next.x - prev.x) * t1
        let cp1y = curr.y + (next.y - prev.y) * t1
        let cp2x = next.x - (afterNext.x - curr.x) * t2
        let cp2y = next.y - (afterNext.y - curr.y) * t2
        
        path.addCurve(to: next, control1: CGPoint(x: cp1x, y: cp1y), control2: CGPoint(x: cp2x, y: cp2y))
    }
    return path
}
