import CoreGraphics
import XCTest
@testable import MacMouseOptimizerCore

final class CursorSmokeImageAnchorTests: XCTestCase {
    func testEmitterStartPointUsesSmokeImageTopLeftCorner() {
        XCTAssertEqual(CursorSmokeImageAnchor.emitterStartAnchorPoint.x, 0, accuracy: 0.001)
        XCTAssertEqual(CursorSmokeImageAnchor.emitterStartAnchorPoint.y, 1, accuracy: 0.001)
    }
}
