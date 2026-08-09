import CoreGraphics
import Foundation

public struct CursorSkinCutoutProcessingActions: OptionSet {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let detectedUsefulTransparency = CursorSkinCutoutProcessingActions(rawValue: 1 << 0)
    public static let removedConnectedLowAlphaBackground = CursorSkinCutoutProcessingActions(rawValue: 1 << 1)
    public static let removedCheckerboardBackground = CursorSkinCutoutProcessingActions(rawValue: 1 << 2)
    public static let removedConnectedEdgeBackground = CursorSkinCutoutProcessingActions(rawValue: 1 << 3)
    public static let removedTransparentEdgeResidue = CursorSkinCutoutProcessingActions(rawValue: 1 << 4)
    public static let clearedLowAlphaResidue = CursorSkinCutoutProcessingActions(rawValue: 1 << 5)
}

public enum CursorSkinCutoutProcessor {
    private static let bytesPerPixel = 4

    public static func prepareCutoutTransparency(
        pixels: inout [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> CursorSkinCutoutProcessingActions {
        guard isValidBuffer(pixels, width: width, height: height, bytesPerRow: bytesPerRow) else {
            return []
        }

        var actions: CursorSkinCutoutProcessingActions = []
        let backgroundColors = dominantEdgeColors(
            in: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )
        let hasTransparency = hasUsefulTransparency(
            in: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )

        if hasTransparency {
            actions.insert(.detectedUsefulTransparency)
            if removeConnectedLowAlphaBackground(
                from: &pixels,
                width: width,
                height: height,
                bytesPerRow: bytesPerRow
            ) {
                actions.insert(.removedConnectedLowAlphaBackground)
            }

            // Some exported "cutout" previews contain a real alpha channel only
            // around the canvas while the checkerboard itself is baked into the
            // visible pixels. Do not let that small amount of transparency skip
            // checkerboard recognition.
            if removeConnectedCheckerboardBackground(
                from: &pixels,
                width: width,
                height: height,
                bytesPerRow: bytesPerRow
            ) {
                actions.insert(.removedCheckerboardBackground)
            }
        } else if removeConnectedCheckerboardBackground(
            from: &pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        ) {
            actions.insert(.removedCheckerboardBackground)
        } else if removeConnectedEdgeBackground(
            from: &pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow,
            colors: backgroundColors
        ) {
            actions.insert(.removedConnectedEdgeBackground)
        }

        if removeTransparentEdgeResidue(
            from: &pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow,
            backgroundColors: backgroundColors
        ) {
            actions.insert(.removedTransparentEdgeResidue)
        }

        if forceFullyTransparentPixels(in: &pixels, width: width, height: height, bytesPerRow: bytesPerRow) {
            actions.insert(.clearedLowAlphaResidue)
        }

        return actions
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

    private struct RGBColor {
        let r: Int
        let g: Int
        let b: Int
    }

    private struct EdgeColorCandidate {
        let color: RGBColor
        let count: Int
    }

    private static func isValidBuffer(_ pixels: [UInt8], width: Int, height: Int, bytesPerRow: Int) -> Bool {
        guard width > 0, height > 0, bytesPerRow >= width * bytesPerPixel else {
            return false
        }

        return pixels.count >= (height - 1) * bytesPerRow + width * bytesPerPixel
    }

    private static func hasUsefulTransparency(
        in pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> Bool {
        let transparentThreshold: UInt8 = 245
        var transparentPixelCount = 0
        let minimumTransparentPixels = max(12, width * height / 1000)

        for y in 0..<height {
            let rowOffset = y * bytesPerRow
            for x in 0..<width where pixels[rowOffset + x * bytesPerPixel + 3] < transparentThreshold {
                transparentPixelCount += 1
                if transparentPixelCount > minimumTransparentPixels {
                    return true
                }
            }
        }

        return false
    }

    private static func removeConnectedCheckerboardBackground(
        from pixels: inout [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> Bool {
        let colors = checkerboardBackgroundColors(in: pixels, width: width, height: height, bytesPerRow: bytesPerRow)
        guard !colors.isEmpty else {
            return false
        }

        return removeConnectedEdgeBackground(
            from: &pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow,
            colors: colors,
            tolerance: 48
        )
    }

    private static func checkerboardBackgroundColors(
        in pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> [RGBColor] {
        let candidates = Array(dominantEdgeColorCandidates(
            in: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        ).prefix(4))
        guard candidates.count >= 2 else {
            return []
        }

        for leftIndex in 0..<(candidates.count - 1) {
            for rightIndex in (leftIndex + 1)..<candidates.count {
                let left = candidates[leftIndex].color
                let right = candidates[rightIndex].color
                guard isNeutralCheckerColor(left), isNeutralCheckerColor(right) else {
                    continue
                }

                let luminanceGap = abs(luminance(left) - luminance(right))
                if luminanceGap >= 36 {
                    return [left, right]
                }
            }
        }

        return []
    }

    private static func isNeutralCheckerColor(_ color: RGBColor) -> Bool {
        let maximum = max(color.r, color.g, color.b)
        let minimum = min(color.r, color.g, color.b)
        return maximum - minimum <= 42 && maximum >= 48
    }

    private static func luminance(_ color: RGBColor) -> Double {
        Double(color.r) * 0.2126 + Double(color.g) * 0.7152 + Double(color.b) * 0.0722
    }

    private static func removeConnectedEdgeBackground(
        from pixels: inout [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int,
        colors: [RGBColor],
        tolerance: Int = 46
    ) -> Bool {
        guard !colors.isEmpty else {
            return false
        }

        let pixelCount = width * height
        var visited = [UInt8](repeating: 0, count: pixelCount)
        var queue: [Int] = []
        queue.reserveCapacity(width * 2 + height * 2)

        func enqueueIfBackground(_ index: Int) {
            guard visited[index] == 0, pixelMatchesBackground(
                pixels,
                pixelIndex: index,
                bytesPerRow: bytesPerRow,
                width: width,
                colors: colors,
                tolerance: tolerance
            ) else {
                return
            }

            visited[index] = 1
            queue.append(index)
        }

        for x in 0..<width {
            enqueueIfBackground(x)
            enqueueIfBackground((height - 1) * width + x)
        }

        for y in 0..<height {
            enqueueIfBackground(y * width)
            enqueueIfBackground(y * width + width - 1)
        }

        var head = 0
        while head < queue.count {
            let index = queue[head]
            head += 1

            let x = index % width
            let y = index / width
            if x > 0 {
                enqueueIfBackground(index - 1)
            }
            if x < width - 1 {
                enqueueIfBackground(index + 1)
            }
            if y > 0 {
                enqueueIfBackground(index - width)
            }
            if y < height - 1 {
                enqueueIfBackground(index + width)
            }
        }

        let removedPixelCount = queue.count
        guard removedPixelCount > max(16, pixelCount / 200), removedPixelCount <= pixelCount - 4 else {
            return false
        }

        for index in queue {
            clearPixel(&pixels, pixelIndex: index, bytesPerRow: bytesPerRow, width: width)
        }

        return true
    }

    private static func removeConnectedLowAlphaBackground(
        from pixels: inout [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> Bool {
        let alphaThreshold: UInt8 = 72
        let pixelCount = width * height
        var visited = [UInt8](repeating: 0, count: pixelCount)
        var queue: [Int] = []
        queue.reserveCapacity(width * 2 + height * 2)

        func enqueueIfLowAlpha(_ index: Int) {
            let offset = pixelOffset(index, bytesPerRow: bytesPerRow, width: width)
            guard visited[index] == 0, pixels[offset + 3] <= alphaThreshold else {
                return
            }

            visited[index] = 1
            queue.append(index)
        }

        for x in 0..<width {
            enqueueIfLowAlpha(x)
            enqueueIfLowAlpha((height - 1) * width + x)
        }

        for y in 0..<height {
            enqueueIfLowAlpha(y * width)
            enqueueIfLowAlpha(y * width + width - 1)
        }

        var head = 0
        while head < queue.count {
            let index = queue[head]
            head += 1

            let x = index % width
            let y = index / width
            if x > 0 {
                enqueueIfLowAlpha(index - 1)
            }
            if x < width - 1 {
                enqueueIfLowAlpha(index + 1)
            }
            if y > 0 {
                enqueueIfLowAlpha(index - width)
            }
            if y < height - 1 {
                enqueueIfLowAlpha(index + width)
            }
        }

        guard queue.count > max(12, pixelCount / 1000) else {
            return false
        }

        for index in queue {
            clearPixel(&pixels, pixelIndex: index, bytesPerRow: bytesPerRow, width: width)
        }

        return true
    }

    private static func removeTransparentEdgeResidue(
        from pixels: inout [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int,
        backgroundColors: [RGBColor]
    ) -> Bool {
        var removedPixelCount = 0

        for _ in 0..<2 {
            var pixelsToClear: [Int] = []

            for y in 0..<height {
                for x in 0..<width {
                    let index = y * width + x
                    let offset = y * bytesPerRow + x * bytesPerPixel
                    let alpha = pixels[offset + 3]
                    guard alpha > 0, touchesTransparentPixel(
                        pixels,
                        x: x,
                        y: y,
                        width: width,
                        height: height,
                        bytesPerRow: bytesPerRow
                    ) else {
                        continue
                    }

                    if alpha <= 96 || (!backgroundColors.isEmpty && pixelMatchesBackground(
                        pixels,
                        pixelIndex: index,
                        bytesPerRow: bytesPerRow,
                        width: width,
                        colors: backgroundColors,
                        tolerance: 72
                    )) {
                        pixelsToClear.append(index)
                    }
                }
            }

            guard !pixelsToClear.isEmpty else {
                break
            }

            removedPixelCount += pixelsToClear.count
            for index in pixelsToClear {
                clearPixel(&pixels, pixelIndex: index, bytesPerRow: bytesPerRow, width: width)
            }
        }

        return removedPixelCount > 0
    }

    private static func forceFullyTransparentPixels(
        in pixels: inout [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> Bool {
        let alphaThreshold: UInt8 = 36
        var changedPixelCount = 0

        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let alpha = pixels[offset + 3]
                guard alpha > 0, alpha <= alphaThreshold else {
                    continue
                }

                pixels[offset] = 0
                pixels[offset + 1] = 0
                pixels[offset + 2] = 0
                pixels[offset + 3] = 0
                changedPixelCount += 1
            }
        }

        return changedPixelCount > 0
    }

    private static func dominantEdgeColors(
        in pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> [RGBColor] {
        dominantEdgeColorCandidates(
            in: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        ).map(\.color)
    }

    private static func dominantEdgeColorCandidates(
        in pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> [EdgeColorCandidate] {
        let step = max(1, min(width, height) / 96)
        var buckets: [Int: (count: Int, r: Int, g: Int, b: Int)] = [:]
        var sampleCount = 0

        func sample(_ x: Int, _ y: Int) {
            let offset = y * bytesPerRow + x * bytesPerPixel
            guard pixels[offset + 3] > 240 else {
                return
            }

            let r = Int(pixels[offset])
            let g = Int(pixels[offset + 1])
            let b = Int(pixels[offset + 2])
            let key = (r / 16) << 8 | (g / 16) << 4 | (b / 16)
            var bucket = buckets[key] ?? (count: 0, r: 0, g: 0, b: 0)
            bucket.count += 1
            bucket.r += r
            bucket.g += g
            bucket.b += b
            buckets[key] = bucket
            sampleCount += 1
        }

        stride(from: 0, to: width, by: step).forEach { x in
            sample(x, 0)
            sample(x, height - 1)
        }
        stride(from: 0, to: height, by: step).forEach { y in
            sample(0, y)
            sample(width - 1, y)
        }

        let minimumCount = max(8, sampleCount / 8)
        return buckets.values
            .filter { $0.count >= minimumCount }
            .sorted { $0.count > $1.count }
            .prefix(4)
            .map { bucket in
                EdgeColorCandidate(
                    color: RGBColor(
                        r: bucket.r / bucket.count,
                        g: bucket.g / bucket.count,
                        b: bucket.b / bucket.count
                    ),
                    count: bucket.count
                )
            }
    }

    private static func pixelMatchesBackground(
        _ pixels: [UInt8],
        pixelIndex: Int,
        bytesPerRow: Int,
        width: Int,
        colors: [RGBColor],
        tolerance: Int = 46
    ) -> Bool {
        let offset = pixelOffset(pixelIndex, bytesPerRow: bytesPerRow, width: width)
        guard pixels[offset + 3] > 20 else {
            return true
        }

        let r = Int(pixels[offset])
        let g = Int(pixels[offset + 1])
        let b = Int(pixels[offset + 2])
        let toleranceSquared = tolerance * tolerance

        return colors.contains { color in
            let dr = r - color.r
            let dg = g - color.g
            let db = b - color.b
            return dr * dr + dg * dg + db * db <= toleranceSquared
        }
    }

    private static func pixelOffset(_ pixelIndex: Int, bytesPerRow: Int, width: Int) -> Int {
        let y = pixelIndex / width
        let x = pixelIndex % width
        return y * bytesPerRow + x * bytesPerPixel
    }

    private static func touchesTransparentPixel(
        _ pixels: [UInt8],
        x: Int,
        y: Int,
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> Bool {
        let neighbors = [
            (x - 1, y),
            (x + 1, y),
            (x, y - 1),
            (x, y + 1)
        ]

        return neighbors.contains { neighborX, neighborY in
            guard neighborX >= 0, neighborX < width, neighborY >= 0, neighborY < height else {
                return true
            }

            return pixels[neighborY * bytesPerRow + neighborX * bytesPerPixel + 3] == 0
        }
    }

    private static func clearPixel(_ pixels: inout [UInt8], pixelIndex: Int, bytesPerRow: Int, width: Int) {
        let offset = pixelOffset(pixelIndex, bytesPerRow: bytesPerRow, width: width)
        pixels[offset] = 0
        pixels[offset + 1] = 0
        pixels[offset + 2] = 0
        pixels[offset + 3] = 0
    }
}
