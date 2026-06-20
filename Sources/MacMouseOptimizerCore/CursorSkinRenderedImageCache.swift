import CoreGraphics
import Foundation

public final class CursorSkinRenderedImageCache<Image: AnyObject> {
    private struct Entry {
        weak var sourceImage: Image?
        let side: Int
        let image: Image
    }

    private var entries: [CursorSkinRole: Entry] = [:]
    private var currentSide: Int?

    public init() {}

    public func image(
        for role: CursorSkinRole,
        sourceImage: Image,
        displaySide: CGFloat,
        render: (Image, CGFloat) -> Image
    ) -> Image {
        let alignedSide = Self.pixelAlignedSide(displaySide)
        resetIfSideChanged(to: alignedSide)

        if let entry = entries[role],
           entry.side == alignedSide,
           let cachedSourceImage = entry.sourceImage,
           cachedSourceImage === sourceImage {
            return entry.image
        }

        let renderedImage = render(sourceImage, CGFloat(alignedSide))
        entries[role] = Entry(
            sourceImage: sourceImage,
            side: alignedSide,
            image: renderedImage
        )
        return renderedImage
    }

    public func removeImage(for role: CursorSkinRole) {
        entries[role] = nil
    }

    public func removeAll() {
        entries.removeAll(keepingCapacity: true)
        currentSide = nil
    }

    @discardableResult
    public func removeAllIfSideChanges(from oldDisplaySide: CGFloat, to newDisplaySide: CGFloat) -> Bool {
        guard Self.pixelAlignedSide(oldDisplaySide) != Self.pixelAlignedSide(newDisplaySide) else {
            return false
        }

        removeAll()
        return true
    }

    public static func pixelAlignedSide(_ side: CGFloat) -> Int {
        max(1, Int(side.rounded(.toNearestOrAwayFromZero)))
    }

    private func resetIfSideChanged(to alignedSide: Int) {
        guard currentSide != alignedSide else {
            return
        }

        entries.removeAll(keepingCapacity: true)
        currentSide = alignedSide
    }
}
