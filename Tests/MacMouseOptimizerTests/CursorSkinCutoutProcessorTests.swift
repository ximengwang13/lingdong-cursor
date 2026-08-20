import CoreGraphics
import XCTest
@testable import MacMouseOptimizerCore

final class CursorSkinCutoutProcessorTests: XCTestCase {
    func testOpaqueCheckerboardIsNotTreatedAsTransparentCutout() {
        let width = 8
        let height = 8
        let bytesPerRow = width * 4
        let pixels = checkerboardPixels(width: width, height: height)
        let originalPixels = pixels

        let analysis = CursorSkinCutoutProcessor.analyzeCutout(
            pixels: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )
        XCTAssertFalse(analysis.hasTransparentCutout)
        XCTAssertNil(analysis.visibleBounds)
        XCTAssertEqual(analysis.transparentPixelRatio, 0)
        XCTAssertEqual(pixels, originalPixels, "识别过程不应再抠除棋盘格或改写上传图片")
    }

    func testTransparentCutoutBoundsAreRecognizedWithoutChangingPixels() {
        let width = 10
        let height = 10
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)

        for y in 3...6 {
            for x in 2...4 {
                let offset = y * bytesPerRow + x * 4
                pixels[offset] = 48
                pixels[offset + 1] = 220
                pixels[offset + 2] = 140
                pixels[offset + 3] = 255
            }
        }
        let originalPixels = pixels

        let analysis = CursorSkinCutoutProcessor.analyzeCutout(
            pixels: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )
        XCTAssertTrue(analysis.hasTransparentCutout)
        XCTAssertEqual(analysis.visibleBounds, CGRect(x: 2, y: 3, width: 3, height: 4))
        XCTAssertEqual(analysis.transparentPixelRatio, 0.88, accuracy: 0.0001)
        XCTAssertEqual(pixels, originalPixels, "识别透明边界时必须保留原始 alpha 和颜色")
    }

    func testSmallAccidentalAlphaVariationIsNotMistakenForCutout() {
        let width = 100
        let height = 100
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 255, count: height * bytesPerRow)
        pixels[3] = 0

        let analysis = CursorSkinCutoutProcessor.analyzeCutout(
            pixels: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )

        XCTAssertFalse(analysis.hasTransparentCutout)
        XCTAssertNil(analysis.visibleBounds)
    }

    func testLowAlphaBackdropFromImageExporterIsRecognized() {
        let width = 20
        let height = 20
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        for pixelIndex in 0..<(width * height) {
            pixels[pixelIndex * 4 + 3] = 32
        }
        for y in 6...13 {
            for x in 7...12 {
                let offset = y * bytesPerRow + x * 4
                pixels[offset] = 230
                pixels[offset + 1] = 90
                pixels[offset + 2] = 40
                pixels[offset + 3] = 255
            }
        }

        let analysis = CursorSkinCutoutProcessor.analyzeCutout(
            pixels: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )

        XCTAssertTrue(analysis.hasTransparentCutout)
        XCTAssertEqual(analysis.visibleBounds, CGRect(x: 7, y: 6, width: 6, height: 8))
    }

    func testTransparentArtworkTouchingEveryEdgeStillPreservesCutoutStatus() {
        let width = 10
        let height = 10
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        for index in 0..<(width * height) {
            pixels[index * 4 + 3] = 255
        }
        for y in 3...6 {
            for x in 3...6 {
                pixels[(y * width + x) * 4 + 3] = 0
            }
        }

        let analysis = CursorSkinCutoutProcessor.analyzeCutout(
            pixels: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )

        XCTAssertTrue(analysis.hasTransparentCutout)
        XCTAssertNil(analysis.visibleBounds, "主体触及四边时不应强制裁剪")
    }

    private func checkerboardPixels(width: Int, height: Int) -> [UInt8] {
        let bytesPerRow = width * 4
        let dark = (r: UInt8(100), g: UInt8(112), b: UInt8(122))
        let light = (r: UInt8(196), g: UInt8(202), b: UInt8(212))
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)

        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * 4
                let color = (x + y).isMultiple(of: 2) ? dark : light
                pixels[offset] = color.r
                pixels[offset + 1] = color.g
                pixels[offset + 2] = color.b
                pixels[offset + 3] = 255
            }
        }
        return pixels
    }
}
