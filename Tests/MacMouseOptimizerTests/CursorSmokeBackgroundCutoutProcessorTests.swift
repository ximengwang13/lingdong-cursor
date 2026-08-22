import XCTest
@testable import MacMouseOptimizerCore

final class CursorSmokeBackgroundCutoutProcessorTests: XCTestCase {
    func testRemovesOpaqueWhiteBackgroundAroundSmoke() {
        let width = 20
        let height = 16
        let bytesPerRow = width * 4
        var pixels = opaquePixels(width: width, height: height, color: (248, 248, 248))
        for y in 5...10 {
            for x in 6...14 {
                setPixel(&pixels, x: x, y: y, width: width, color: (240, 90, 20, 255))
            }
        }

        let result = CursorSmokeBackgroundCutoutProcessor.removeUniformBorderBackground(
            from: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )

        XCTAssertTrue(result.didRemoveBackground)
        XCTAssertEqual(alpha(result.pixels, x: 0, y: 0, width: width), 0)
        XCTAssertEqual(alpha(result.pixels, x: 10, y: 8, width: width), 255)
    }

    func testDoesNotRemoveInconsistentCheckerboardBackground() {
        let width = 12
        let height = 12
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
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
            bytesPerRow: bytesPerRow
        )

        XCTAssertFalse(result.didRemoveBackground)
        XCTAssertEqual(result.pixels, pixels)
    }

    func testKeepsEnclosedBackgroundColoredDetail() {
        let width = 20
        let height = 20
        let bytesPerRow = width * 4
        var pixels = opaquePixels(width: width, height: height, color: (255, 255, 255))
        for y in 4...15 {
            for x in 4...15 {
                setPixel(&pixels, x: x, y: y, width: width, color: (220, 60, 15, 255))
            }
        }
        setPixel(&pixels, x: 10, y: 10, width: width, color: (255, 255, 255, 255))

        let result = CursorSmokeBackgroundCutoutProcessor.removeUniformBorderBackground(
            from: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )

        XCTAssertTrue(result.didRemoveBackground)
        XCTAssertEqual(alpha(result.pixels, x: 10, y: 10, width: width), 255)
    }

    private func opaquePixels(width: Int, height: Int, color: (UInt8, UInt8, UInt8)) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                setPixel(&pixels, x: x, y: y, width: width, color: (color.0, color.1, color.2, 255))
            }
        }
        return pixels
    }

    private func setPixel(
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

    private func alpha(_ pixels: [UInt8], x: Int, y: Int, width: Int) -> UInt8 {
        pixels[(y * width + x) * 4 + 3]
    }
}
