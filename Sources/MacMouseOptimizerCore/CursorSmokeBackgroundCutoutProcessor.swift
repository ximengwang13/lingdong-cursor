import CoreGraphics
import Foundation

/// Removes a mostly uniform, opaque background only when it is connected to
/// the image border. Existing transparent artwork should be handled before
/// calling this processor.
public enum CursorSmokeBackgroundCutoutProcessor {
    private static let bytesPerPixel = 4

    public struct Result: Equatable {
        public let pixels: [UInt8]
        public let didRemoveBackground: Bool

        public init(pixels: [UInt8], didRemoveBackground: Bool) {
            self.pixels = pixels
            self.didRemoveBackground = didRemoveBackground
        }
    }

    public static func removeUniformBorderBackground(
        from pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> Result {
        guard isValidBuffer(pixels, width: width, height: height, bytesPerRow: bytesPerRow),
              width >= 3,
              height >= 3 else {
            return Result(pixels: pixels, didRemoveBackground: false)
        }

        let borderIndices = borderPixelIndices(width: width, height: height)
        let background = medianBorderColor(
            pixels: pixels,
            borderIndices: borderIndices,
            bytesPerRow: bytesPerRow,
            width: width
        )

        // A photo or checkerboard edge is not a reliable background. Require
        // most of the perimeter to agree before changing any alpha values.
        let consistentBorderCount = borderIndices.reduce(into: 0) { count, index in
            if colorDistance(
                pixels: pixels,
                pixelIndex: index,
                bytesPerRow: bytesPerRow,
                width: width,
                color: background
            ) <= 36 {
                count += 1
            }
        }
        guard Double(consistentBorderCount) / Double(borderIndices.count) >= 0.72 else {
            return Result(pixels: pixels, didRemoveBackground: false)
        }

        let pixelCount = width * height
        var isBackground = [Bool](repeating: false, count: pixelCount)
        var queue: [Int] = []
        queue.reserveCapacity(pixelCount)

        for index in borderIndices where colorDistance(
            pixels: pixels,
            pixelIndex: index,
            bytesPerRow: bytesPerRow,
            width: width,
            color: background
        ) <= 58 {
            guard !isBackground[index] else { continue }
            isBackground[index] = true
            queue.append(index)
        }

        var cursor = 0
        while cursor < queue.count {
            let index = queue[cursor]
            cursor += 1
            let x = index % width
            let y = index / width

            func enqueue(_ neighbor: Int) {
                guard !isBackground[neighbor], colorDistance(
                    pixels: pixels,
                    pixelIndex: neighbor,
                    bytesPerRow: bytesPerRow,
                    width: width,
                    color: background
                ) <= 58 else {
                    return
                }
                isBackground[neighbor] = true
                queue.append(neighbor)
            }

            if x > 0 { enqueue(index - 1) }
            if x + 1 < width { enqueue(index + 1) }
            if y > 0 { enqueue(index - width) }
            if y + 1 < height { enqueue(index + width) }
        }

        let minimumRemovedPixels = max(12, pixelCount / 20)
        guard queue.count >= minimumRemovedPixels, queue.count < pixelCount else {
            return Result(pixels: pixels, didRemoveBackground: false)
        }

        var output = pixels
        for index in queue {
            let offset = byteOffset(for: index, bytesPerRow: bytesPerRow, width: width)
            let x = index % width
            let y = index / width
            let distance = colorDistance(
                pixels: pixels,
                pixelIndex: index,
                bytesPerRow: bytesPerRow,
                width: width,
                color: background
            )
            let alpha: UInt8
            if x == 0 || x == width - 1 || y == 0 || y == height - 1 || distance <= 36 {
                alpha = 0
            } else {
                alpha = UInt8(min(255, max(0, ((distance - 36) / 22 * 255).rounded())))
            }

            // The image buffer uses premultiplied RGBA.
            let scale = Double(alpha) / 255
            output[offset] = UInt8((Double(pixels[offset]) * scale).rounded())
            output[offset + 1] = UInt8((Double(pixels[offset + 1]) * scale).rounded())
            output[offset + 2] = UInt8((Double(pixels[offset + 2]) * scale).rounded())
            output[offset + 3] = alpha
        }

        return Result(pixels: output, didRemoveBackground: true)
    }

    private static func borderPixelIndices(width: Int, height: Int) -> [Int] {
        var indices: [Int] = []
        indices.reserveCapacity(width * 2 + max(0, height - 2) * 2)
        for x in 0..<width {
            indices.append(x)
            indices.append((height - 1) * width + x)
        }
        if height > 2 {
            for y in 1..<(height - 1) {
                indices.append(y * width)
                indices.append(y * width + width - 1)
            }
        }
        return indices
    }

    private static func medianBorderColor(
        pixels: [UInt8],
        borderIndices: [Int],
        bytesPerRow: Int,
        width: Int
    ) -> (r: UInt8, g: UInt8, b: UInt8) {
        var red: [UInt8] = []
        var green: [UInt8] = []
        var blue: [UInt8] = []
        red.reserveCapacity(borderIndices.count)
        green.reserveCapacity(borderIndices.count)
        blue.reserveCapacity(borderIndices.count)
        for index in borderIndices {
            let offset = byteOffset(for: index, bytesPerRow: bytesPerRow, width: width)
            red.append(pixels[offset])
            green.append(pixels[offset + 1])
            blue.append(pixels[offset + 2])
        }
        red.sort()
        green.sort()
        blue.sort()
        let middle = borderIndices.count / 2
        return (red[middle], green[middle], blue[middle])
    }

    private static func colorDistance(
        pixels: [UInt8],
        pixelIndex: Int,
        bytesPerRow: Int,
        width: Int,
        color: (r: UInt8, g: UInt8, b: UInt8)
    ) -> Double {
        let offset = byteOffset(for: pixelIndex, bytesPerRow: bytesPerRow, width: width)
        let red = Double(pixels[offset]) - Double(color.r)
        let green = Double(pixels[offset + 1]) - Double(color.g)
        let blue = Double(pixels[offset + 2]) - Double(color.b)
        return (red * red + green * green + blue * blue).squareRoot()
    }

    private static func byteOffset(for pixelIndex: Int, bytesPerRow: Int, width: Int) -> Int {
        let y = pixelIndex / width
        let x = pixelIndex % width
        return y * bytesPerRow + x * bytesPerPixel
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
