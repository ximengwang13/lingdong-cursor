import Foundation
import CoreGraphics

@main
enum CutoutValidation {
    static func main() {
        validateOpaqueBackgroundRemoval()
        validateCheckerboardPreservation()
        validateEdgeTouchingTransparencyRecognition()
        print("Cutout validation passed (3/3).")
    }

    private static func validateOpaqueBackgroundRemoval() {
        let width = 20
        let height = 16
        var pixels = solidPixels(width: width, height: height, color: (248, 248, 248, 255))
        for y in 5...10 {
            for x in 6...14 {
                setPixel(&pixels, x: x, y: y, width: width, color: (240, 90, 20, 255))
            }
        }

        let result = CursorSmokeBackgroundCutoutProcessor.removeUniformBorderBackground(
            from: pixels,
            width: width,
            height: height,
            bytesPerRow: width * 4
        )
        require(result.didRemoveBackground, "未抠除白色背景")
        require(alpha(result.pixels, x: 0, y: 0, width: width) == 0, "画布边缘仍不透明")
        require(alpha(result.pixels, x: 10, y: 8, width: width) == 255, "尾焰主体被误删")
    }

    private static func validateCheckerboardPreservation() {
        let width = 12
        let height = 12
        var pixels = solidPixels(width: width, height: height, color: (0, 0, 0, 255))
        for y in 0..<height {
            for x in 0..<width {
                let value: UInt8 = (x + y).isMultiple(of: 2) ? 70 : 200
                setPixel(&pixels, x: x, y: y, width: width, color: (value, value, value, 255))
            }
        }

        let result = CursorSmokeBackgroundCutoutProcessor.removeUniformBorderBackground(
            from: pixels,
            width: width,
            height: height,
            bytesPerRow: width * 4
        )
        require(!result.didRemoveBackground, "复杂边缘被误判为单色背景")
        require(result.pixels == pixels, "拒绝抠图时仍修改了图片")
    }

    private static func validateEdgeTouchingTransparencyRecognition() {
        let width = 10
        let height = 10
        var pixels = solidPixels(width: width, height: height, color: (80, 120, 220, 255))
        for y in 3...6 {
            for x in 3...6 {
                setPixel(&pixels, x: x, y: y, width: width, color: (0, 0, 0, 0))
            }
        }

        let analysis = CursorSkinCutoutProcessor.analyzeCutout(
            pixels: pixels,
            width: width,
            height: height,
            bytesPerRow: width * 4
        )
        require(analysis.hasTransparentCutout, "主体触边的透明图片未被识别")
    }

    private static func solidPixels(
        width: Int,
        height: Int,
        color: (UInt8, UInt8, UInt8, UInt8)
    ) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                setPixel(&pixels, x: x, y: y, width: width, color: color)
            }
        }
        return pixels
    }

    private static func setPixel(
        _ pixels: inout [UInt8],
        x: Int,
        y: Int,
        width: Int,
        color: (UInt8, UInt8, UInt8, UInt8)
    ) {
        let offset = (y * width + x) * 4
        pixels[offset] = color.0
        pixels[offset + 1] = color.1
        pixels[offset + 2] = color.2
        pixels[offset + 3] = color.3
    }

    private static func alpha(_ pixels: [UInt8], x: Int, y: Int, width: Int) -> UInt8 {
        pixels[(y * width + x) * 4 + 3]
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else {
            fatalError(message)
        }
    }
}
