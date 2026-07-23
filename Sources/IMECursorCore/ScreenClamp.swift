import Foundation
import CoreGraphics

public enum ScreenClamp {
    public static func clamp(origin: CGPoint, into rect: CGRect, badgeSize: CGSize) -> CGPoint {
        let maxX = rect.maxX - badgeSize.width
        let maxY = rect.maxY - badgeSize.height
        let x = min(max(origin.x, rect.minX), maxX)
        let y = min(max(origin.y, rect.minY), maxY)
        return CGPoint(x: x, y: y)
    }
}
