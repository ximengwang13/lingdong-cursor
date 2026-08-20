import CoreGraphics
import Foundation

/// Read-only recognition for images that already contain a transparent cutout.
/// This processor never changes color or alpha values and never guesses a
/// background from edge colors or checkerboard patterns.
public enum CursorSkinCutoutProcessor {
    private static let bytesPerPixel = 4

    public struct Analysis: Equatable {
        public let hasTransparentCutout: Bool
        public let visibleBounds: CGRect?
        public let transparentPixelRatio: CGFloat

        public init(
            hasTransparentCutout: Bool,
            visibleBounds: CGRect?,
            transparentPixelRatio: CGFloat
        ) {
            self.hasTransparentCutout = hasTransparentCutout
            self.visibleBounds = visibleBounds
            self.transparentPixelRatio = transparentPixelRatio
        }
    }

    public static func analyzeCutout(
        pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> Analysis {
        guard isValidBuffer(pixels, width: width, height: height, bytesPerRow: bytesPerRow) else {
            return Analysis(hasTransparentCutout: false, visibleBounds: nil, transparentPixelRatio: 0)
        }

        let pixelCount = width * height
        var fullyTransparentPixelCount = 0
        var lowAlphaPixelCount = 0
        for y in 0..<height {
            let rowOffset = y * bytesPerRow
            for x in 0..<width {
                let alpha = pixels[rowOffset + x * bytesPerPixel + 3]
                if alpha <= 12 {
                    fullyTransparentPixelCount += 1
                }
                if alpha <= 64 {
                    lowAlphaPixelCount += 1
                }
            }
        }

        // Prefer true transparency. Also accept a sizeable low-alpha backdrop
        // produced by image tools that leave a faint, non-zero alpha value.
        let minimumFullyTransparentPixels = max(12, pixelCount / 1000)
        let minimumLowAlphaPixels = max(24, pixelCount / 100)
        let alphaThreshold: UInt8?
        if fullyTransparentPixelCount >= minimumFullyTransparentPixels {
            alphaThreshold = 12
        } else if lowAlphaPixelCount >= minimumLowAlphaPixels {
            alphaThreshold = 64
        } else {
            alphaThreshold = nil
        }

        guard let alphaThreshold else {
            return Analysis(hasTransparentCutout: false, visibleBounds: nil, transparentPixelRatio: 0)
        }

        let transparentPixelCount = alphaThreshold == 12 ? fullyTransparentPixelCount : lowAlphaPixelCount
        let bounds = visibleAlphaBounds(
            in: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow,
            alphaThreshold: alphaThreshold
        )
        var hasVisiblePixel = false
        for y in 0..<height where !hasVisiblePixel {
            let rowOffset = y * bytesPerRow
            for x in 0..<width where !hasVisiblePixel {
                hasVisiblePixel = pixels[rowOffset + x * bytesPerPixel + 3] > alphaThreshold
            }
        }

        return Analysis(
            // A valid transparent image may intentionally let its artwork touch
            // every edge. In that case there is no safe crop rectangle, but its
            // existing alpha channel must still be recognized and preserved.
            hasTransparentCutout: hasVisiblePixel,
            visibleBounds: bounds,
            transparentPixelRatio: CGFloat(transparentPixelCount) / CGFloat(pixelCount)
        )
    }

    public static func visibleAlphaBounds(
        in pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int,
        alphaThreshold: UInt8 = 12,
        fullFrameTolerance: CGFloat = 2
    ) -> CGRect? {
        guard isValidBuffer(pixels, width: width, height: height, bytesPerRow: bytesPerRow) else {
            return nil
        }

        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        var transparentPixelCount = 0
        var visiblePixelCount = 0

        for y in 0..<height {
            let rowOffset = y * bytesPerRow
            for x in 0..<width {
                let alpha = pixels[rowOffset + x * bytesPerPixel + 3]
                if alpha > alphaThreshold {
                    visiblePixelCount += 1
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                } else {
                    transparentPixelCount += 1
                }
            }
        }

        guard visiblePixelCount > 0, transparentPixelCount > 0 else {
            return nil
        }

        let bounds = CGRect(
            x: minX,
            y: minY,
            width: maxX - minX + 1,
            height: maxY - minY + 1
        )
        let fullRect = CGRect(x: 0, y: 0, width: width, height: height)
        guard !bounds.insetBy(dx: -fullFrameTolerance, dy: -fullFrameTolerance).contains(fullRect) else {
            return nil
        }
        return bounds
    }

    private static func isValidBuffer(
        _ pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> Bool {
        guard width > 0, height > 0, bytesPerRow >= width * bytesPerPixel else {
            return false
        }
        return pixels.count >= (height - 1) * bytesPerRow + width * bytesPerPixel
    }
}
