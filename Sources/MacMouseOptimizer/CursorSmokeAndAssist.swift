import AppKit
import CoreGraphics
import QuartzCore

private let cursorAssistWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)) + 3)

final class CursorAssistView: NSView {
    var screenFrame: NSRect = .zero

    private let dotLayer = CAShapeLayer()
    private let dotSide: CGFloat = 11
    private var hasPreparedLayer = false
    private var isAssistVisible = true

    override var isOpaque: Bool {
        false
    }

    func prepareForDisplay() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = false

        guard !hasPreparedLayer else {
            return
        }

        dotLayer.fillColor = NSColor.systemOrange.cgColor
        dotLayer.strokeColor = NSColor.white.withAlphaComponent(0.80).cgColor
        dotLayer.lineWidth = 1.4
        dotLayer.shadowColor = NSColor.black.cgColor
        dotLayer.shadowOpacity = 0.22
        dotLayer.shadowRadius = 4
        dotLayer.shadowOffset = CGSize(width: 0, height: -1)
        dotLayer.actions = [
            "bounds": NSNull(),
            "opacity": NSNull(),
            "path": NSNull(),
            "position": NSNull()
        ]
        layer?.addSublayer(dotLayer)
        hasPreparedLayer = true
    }

    func updatePosition(_ point: CGPoint) {
        prepareForDisplay()
        let localPoint = CGPoint(x: point.x - screenFrame.origin.x, y: point.y - screenFrame.origin.y)
        let rect = CGRect(x: 0, y: 0, width: dotSide, height: dotSide)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dotLayer.bounds = CGRect(origin: .zero, size: CGSize(width: dotSide, height: dotSide))
        dotLayer.path = CGPath(ellipseIn: rect, transform: nil)
        dotLayer.position = localPoint
        CATransaction.commit()
    }

    func setAssistVisible(_ isVisible: Bool) {
        prepareForDisplay()
        guard isAssistVisible != isVisible else {
            return
        }

        isAssistVisible = isVisible
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dotLayer.opacity = isVisible ? 1 : 0
        CATransaction.commit()
    }

    func clear() {
        isAssistVisible = false
        dotLayer.removeAllAnimations()
        dotLayer.opacity = 0
        dotLayer.path = nil
    }
}

final class CursorAssistOverlay {
    private let assistView = CursorAssistView()
    private var window: NSWindow?
    private var timer: Timer?
    private var screenObserver: NSObjectProtocol?

    var isEnabled: Bool {
        timer != nil
    }

    func start() {
        guard !isEnabled else {
            return
        }

        rebuildWindow()
        let timer = Timer(timeInterval: 1.0 / 90.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 1.0 / 180.0
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.rebuildWindow()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        screenObserver = nil
        assistView.clear()
        window?.orderOut(nil)
        window = nil
    }

    private func rebuildWindow() {
        guard let firstScreen = NSScreen.screens.first else {
            return
        }

        let frame = NSScreen.screens.dropFirst().reduce(firstScreen.frame) { partialFrame, screen in
            partialFrame.union(screen.frame)
        }

        window?.orderOut(nil)
        assistView.screenFrame = frame
        assistView.frame = NSRect(origin: .zero, size: frame.size)
        assistView.prepareForDisplay()

        let overlayWindow = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        overlayWindow.backgroundColor = .clear
        overlayWindow.canHide = false
        overlayWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        overlayWindow.contentView = assistView
        overlayWindow.hidesOnDeactivate = false
        overlayWindow.hasShadow = false
        overlayWindow.ignoresMouseEvents = true
        overlayWindow.isFloatingPanel = true
        overlayWindow.isOpaque = false
        overlayWindow.level = cursorAssistWindowLevel
        overlayWindow.orderFrontRegardless()
        window = overlayWindow
        tick()
    }

    private func tick() {
        let isSystemCursorVisible = SystemCursorVisibility.isVisible() ?? true
        assistView.setAssistVisible(isSystemCursorVisible)
        guard isSystemCursorVisible else {
            return
        }

        assistView.updatePosition(NSEvent.mouseLocation)
    }
}

enum CursorEffectPreviewRenderer {
    static func makePreview(
        cursorImage: NSImage?,
        smokeImage: NSImage?,
        emitterPoint: CursorSmokeEmitterPoint?,
        trailInitialOpacity: Double,
        smokeInitialOpacity: Double,
        size: NSSize = NSSize(width: 276, height: 96)
    ) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocusFlipped(false)

        NSColor.controlBackgroundColor.withAlphaComponent(0.64).setFill()
        NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 10, yRadius: 10).fill()

        let cursorRect = NSRect(x: 40, y: 28, width: 42, height: 42)
        drawTrailCopies(
            cursorImage: cursorImage,
            cursorRect: cursorRect,
            opacity: trailInitialOpacity
        )
        drawSmoke(
            smokeImage: smokeImage,
            cursorRect: cursorRect,
            emitterPoint: emitterPoint,
            opacity: smokeInitialOpacity
        )
        drawCursor(cursorImage: cursorImage, cursorRect: cursorRect)

        NSColor.separatorColor.withAlphaComponent(0.55).setStroke()
        let border = NSBezierPath(roundedRect: NSRect(x: 0.5, y: 0.5, width: size.width - 1, height: size.height - 1), xRadius: 10, yRadius: 10)
        border.lineWidth = 1
        border.stroke()

        image.unlockFocus()
        return image
    }

    private static func drawTrailCopies(cursorImage: NSImage?, cursorRect: NSRect, opacity: Double) {
        let offsets = [
            (dx: 104.0, dy: 4.0, scale: 0.84, alpha: opacity * 0.30),
            (dx: 72.0, dy: 2.0, scale: 0.90, alpha: opacity * 0.52),
            (dx: 38.0, dy: 0.0, scale: 0.96, alpha: opacity * 0.78)
        ]

        for item in offsets {
            let side = cursorRect.width * item.scale
            let rect = NSRect(
                x: cursorRect.minX + CGFloat(item.dx),
                y: cursorRect.minY + CGFloat(item.dy),
                width: side,
                height: side
            )
            drawCursor(cursorImage: cursorImage, cursorRect: rect, alpha: item.alpha)
        }
    }

    private static func drawSmoke(
        smokeImage: NSImage?,
        cursorRect: NSRect,
        emitterPoint: CursorSmokeEmitterPoint?,
        opacity: Double
    ) {
        guard let smokeImage else {
            NSColor.systemOrange.withAlphaComponent(0.18).setFill()
            NSBezierPath(ovalIn: NSRect(x: cursorRect.minX + 26, y: cursorRect.midY - 9, width: 28, height: 18)).fill()
            return
        }

        let emitterPoint = emitterPoint ?? CursorSmokeEmitterPoint(x: 0.44, y: 0.58)
        let side = cursorRect.width * 0.82
        let aspect = max(smokeImage.size.height / max(smokeImage.size.width, 1), 0.25)
        let smokeSize = NSSize(width: side, height: side * aspect)
        let topLeft = NSPoint(
            x: cursorRect.minX + CGFloat(emitterPoint.x) * cursorRect.width,
            y: cursorRect.maxY - CGFloat(emitterPoint.y) * cursorRect.height
        )
        let rect = NSRect(x: topLeft.x, y: topLeft.y - smokeSize.height, width: smokeSize.width, height: smokeSize.height)
        smokeImage.draw(in: rect, from: .zero, operation: .sourceOver, fraction: min(max(opacity, 0), 1))

        NSColor.systemOrange.withAlphaComponent(0.86).setFill()
        NSBezierPath(ovalIn: NSRect(x: topLeft.x - 2, y: topLeft.y - 2, width: 4, height: 4)).fill()
    }

    private static func drawCursor(cursorImage: NSImage?, cursorRect: NSRect, alpha: Double = 1.0) {
        if let cursorImage {
            cursorImage.draw(in: cursorRect, from: .zero, operation: .sourceOver, fraction: min(max(alpha, 0), 1))
            return
        }

        NSColor.labelColor.withAlphaComponent(alpha).setFill()
        let path = NSBezierPath()
        path.move(to: NSPoint(x: cursorRect.minX + 4, y: cursorRect.maxY - 2))
        path.line(to: NSPoint(x: cursorRect.minX + 4, y: cursorRect.minY + 6))
        path.line(to: NSPoint(x: cursorRect.minX + 17, y: cursorRect.minY + 18))
        path.line(to: NSPoint(x: cursorRect.minX + 25, y: cursorRect.minY + 7))
        path.line(to: NSPoint(x: cursorRect.minX + 31, y: cursorRect.minY + 11))
        path.line(to: NSPoint(x: cursorRect.minX + 22, y: cursorRect.minY + 24))
        path.line(to: NSPoint(x: cursorRect.minX + 36, y: cursorRect.minY + 24))
        path.close()
        path.fill()
    }
}
