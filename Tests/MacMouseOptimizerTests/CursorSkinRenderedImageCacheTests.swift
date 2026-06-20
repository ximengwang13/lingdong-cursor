import XCTest
@testable import MacMouseOptimizerCore

final class CursorSkinRenderedImageCacheTests: XCTestCase {
    func testReusesRenderedImageForSameRoleSourceAndRoundedSide() {
        let cache = CursorSkinRenderedImageCache<ReferenceImage>()
        let source = ReferenceImage()
        var renderCount = 0

        let first = cache.image(for: .normal, sourceImage: source, displaySide: 41.6) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }
        let second = cache.image(for: .normal, sourceImage: source, displaySide: 42.4) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }

        XCTAssertTrue(first === second)
        XCTAssertEqual(renderCount, 1)
    }

    func testRendersAgainWhenRoundedSideChanges() {
        let cache = CursorSkinRenderedImageCache<ReferenceImage>()
        let source = ReferenceImage()
        var renderCount = 0

        _ = cache.image(for: .normal, sourceImage: source, displaySide: 42.4) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }
        _ = cache.image(for: .normal, sourceImage: source, displaySide: 42.6) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }

        XCTAssertEqual(renderCount, 2)
    }

    func testRendersAgainWhenSourceImageChanges() {
        let cache = CursorSkinRenderedImageCache<ReferenceImage>()
        let firstSource = ReferenceImage()
        let secondSource = ReferenceImage()
        var renderCount = 0

        let first = cache.image(for: .normal, sourceImage: firstSource, displaySide: 42) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }
        let second = cache.image(for: .normal, sourceImage: secondSource, displaySide: 42) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }

        XCTAssertFalse(first === second)
        XCTAssertEqual(renderCount, 2)
    }

    func testRemovingRoleInvalidatesOnlyThatRole() {
        let cache = CursorSkinRenderedImageCache<ReferenceImage>()
        let normalSource = ReferenceImage()
        let linkSource = ReferenceImage()
        var renderCount = 0

        let normal = cache.image(for: .normal, sourceImage: normalSource, displaySide: 42) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }
        let link = cache.image(for: .link, sourceImage: linkSource, displaySide: 42) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }

        cache.removeImage(for: .normal)

        let rerenderedNormal = cache.image(for: .normal, sourceImage: normalSource, displaySide: 42) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }
        let reusedLink = cache.image(for: .link, sourceImage: linkSource, displaySide: 42) { _, _ in
            renderCount += 1
            return ReferenceImage()
        }

        XCTAssertFalse(normal === rerenderedNormal)
        XCTAssertTrue(link === reusedLink)
        XCTAssertEqual(renderCount, 3)
    }

    private final class ReferenceImage {}
}
