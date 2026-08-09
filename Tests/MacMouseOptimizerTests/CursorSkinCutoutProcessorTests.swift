import CoreGraphics
import XCTest
@testable import MacMouseOptimizerCore

final class CursorSkinCutoutProcessorTests: XCTestCase {
    func testOpaqueCheckerboardBackgroundIsRecognizedAsCutoutTransparency() {
        let width = 8
        let height = 8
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

        for y in 3...4 {
            for x in 3...4 {
                let offset = y * bytesPerRow + x * 4
                pixels[offset] = 48
                pixels[offset + 1] = 220
                pixels[offset + 2] = 140
                pixels[offset + 3] = 255
            }
        }

        let actions = CursorSkinCutoutProcessor.prepareCutoutTransparency(
            pixels: &pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )

        XCTAssertTrue(actions.contains(.removedCheckerboardBackground))
        XCTAssertEqual(pixels[3], 0)

        let objectOffset = 3 * bytesPerRow + 3 * 4
        XCTAssertEqual(pixels[objectOffset + 3], 255)
        XCTAssertEqual(
            CursorSkinCutoutProcessor.visibleAlphaBounds(
                in: pixels,
                width: width,
                height: height,
                bytesPerRow: bytesPerRow
            ),
            CGRect(x: 3, y: 3, width: 2, height: 2)
        )
    }

    func testCheckerboardIsRecognizedWhenImageAlsoContainsUsefulTransparency() {
        let width = 10
        let height = 10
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

        // Simulate an exporter that preserves a few transparent edge pixels but
        // still bakes most of the checkerboard into the image.
        for y in 0...1 {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * 4
                pixels[offset] = 0
                pixels[offset + 1] = 0
                pixels[offset + 2] = 0
                pixels[offset + 3] = 0
            }
        }

        for y in 4...5 {
            for x in 4...5 {
                let offset = y * bytesPerRow + x * 4
                pixels[offset] = 48
                pixels[offset + 1] = 220
                pixels[offset + 2] = 140
                pixels[offset + 3] = 255
            }
        }

        let actions = CursorSkinCutoutProcessor.prepareCutoutTransparency(
            pixels: &pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )

        XCTAssertTrue(actions.contains(.detectedUsefulTransparency))
        XCTAssertTrue(actions.contains(.removedCheckerboardBackground))
        let checkerboardOffset = bytesPerRow
        XCTAssertEqual(pixels[checkerboardOffset + 3], 0)

        let objectOffset = 4 * bytesPerRow + 4 * 4
        XCTAssertEqual(pixels[objectOffset + 3], 255)
        XCTAssertEqual(
            CursorSkinCutoutProcessor.visibleAlphaBounds(
                in: pixels,
                width: width,
                height: height,
                bytesPerRow: bytesPerRow
            ),
            CGRect(x: 4, y: 4, width: 2, height: 2)
        )
    }
}
