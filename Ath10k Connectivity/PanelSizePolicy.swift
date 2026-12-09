import Foundation
import CoreGraphics

enum PanelSizePolicy {
    static let width = 320.0
    static func height(_ proposed: Double) -> Double {
        guard proposed.isFinite else { return 160 }
        return min(600, max(120, ceil(proposed)))
    }

    // Screen coordinates, using the status button's own display. Always
    // recompute the origin as height changes so shrinking keeps the top fixed.
    static func frame(anchor: CGRect, visibleFrame: CGRect, proposedHeight: Double) -> CGRect {
        let margin: CGFloat = 4
        let panelWidth = min(CGFloat(width), max(1, visibleFrame.width - 2 * margin))
        let panelHeight = min(CGFloat(height(proposedHeight)), max(1, visibleFrame.height - 2 * margin))
        let left = visibleFrame.minX + margin
        let right = max(left, visibleFrame.maxX - panelWidth - margin)
        let x = min(right, max(left, anchor.midX - panelWidth / 2))
        let bottom = visibleFrame.minY + margin
        let top = min(visibleFrame.maxY - margin, max(bottom + panelHeight, anchor.minY - margin))
        return CGRect(x: x, y: top - panelHeight, width: panelWidth, height: panelHeight)
    }
}

