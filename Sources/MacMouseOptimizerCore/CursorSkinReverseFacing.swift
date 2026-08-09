import Foundation

public enum CursorSkinReverseFacing {
    public static func rotationRadians(
        dx: Double,
        dy: Double,
        minimumDistance: Double = 1.0
    ) -> Double? {
        let distance = sqrt(dx * dx + dy * dy)
        guard distance >= minimumDistance else {
            return nil
        }

        let reverseX = -dx / distance
        let reverseY = -dy / distance
        return atan2(-reverseX, reverseY)
    }
}
