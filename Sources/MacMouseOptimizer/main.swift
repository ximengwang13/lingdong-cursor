import AppKit
import ApplicationServices
import CoreGraphics
import CoreImage
import Darwin
import Foundation
import ObjectiveC
import QuartzCore
import UniformTypeIdentifiers

private let appName = "Mac Mouse Optimizer"
private let defaultMouseSpeed = 2.50
private let defaultScrollSpeed = 0.80
private let cropWindowLevel = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
private let transparentBitmapInfo = CGBitmapInfo(
    rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
)

private struct TransparentImageBuffer {
    var pixels: [UInt8]
    let width: Int
    let height: Int
    let bytesPerRow: Int

    var pixelCount: Int {
        width * height
    }
}

private enum TransparentImageRenderer {
    private static let bytesPerPixel = 4
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()

    static func draw(
        _ image: CGImage,
        width: Int,
        height: Int,
        interpolationQuality: CGInterpolationQuality
    ) -> TransparentImageBuffer? {
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        let didDraw = pixels.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress,
                  let context = CGContext(
                    data: baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: colorSpace,
                    bitmapInfo: transparentBitmapInfo.rawValue
                  ) else {
                return false
            }

            context.clear(CGRect(x: 0, y: 0, width: width, height: height))
            context.interpolationQuality = interpolationQuality
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            context.flush()
            return true
        }

        guard didDraw else {
            return nil
        }

        return TransparentImageBuffer(
            pixels: pixels,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow
        )
    }

    static func makeImage(from buffer: TransparentImageBuffer) -> CGImage? {
        let data = Data(buffer.pixels)
        guard let provider = CGDataProvider(data: data as CFData) else {
            return nil
        }

        return CGImage(
            width: buffer.width,
            height: buffer.height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: buffer.bytesPerRow,
            space: colorSpace,
            bitmapInfo: transparentBitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}

private enum BackgroundCursorSetter {
    private static let selector = NSSelectorFromString("javaSetAllowsCursorSetInBackground:")
    private static var didAttemptRuntimeLoad = false

    static func cursor(selectorName: String) -> NSCursor? {
        loadRuntimeIfNeeded()
        let selector = NSSelectorFromString(selectorName)
        guard let method = class_getClassMethod(NSCursor.self, selector) else {
            return nil
        }

        typealias Getter = @convention(c) (AnyClass, Selector) -> AnyObject?
        let implementation = method_getImplementation(method)
        let getter = unsafeBitCast(implementation, to: Getter.self)
        return getter(NSCursor.self, selector) as? NSCursor
    }

    static func setAllowed(_ allowed: Bool) -> Bool {
        loadRuntimeIfNeeded()
        guard let method = class_getClassMethod(NSCursor.self, selector) else {
            return false
        }

        typealias Setter = @convention(c) (AnyClass, Selector, ObjCBool) -> Void
        let implementation = method_getImplementation(method)
        let setter = unsafeBitCast(implementation, to: Setter.self)
        setter(NSCursor.self, selector, ObjCBool(allowed))
        return true
    }

    private static func loadRuntimeIfNeeded() {
        guard !didAttemptRuntimeLoad else {
            return
        }

        didAttemptRuntimeLoad = true
        _ = Bundle(path: "/System/Library/Frameworks/JavaRuntimeSupport.framework")?.load()
        _ = dlopen("/System/Library/Frameworks/JavaRuntimeSupport.framework/JavaRuntimeSupport", RTLD_NOW | RTLD_GLOBAL)
    }
}

private enum CursorSkinRole: String, CaseIterable {
    case normal
    case loading
    case busy

    var title: String {
        switch self {
        case .normal:
            return "正常"
        case .loading:
            return "加载"
        case .busy:
            return "忙碌"
        }
    }
}

private struct CursorImageSignature: Hashable {
    let width: Int
    let height: Int
    let pixels: Data

    init?(image: NSImage) {
        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil),
              let buffer = TransparentImageRenderer.draw(
                cgImage,
                width: max(1, cgImage.width),
                height: max(1, cgImage.height),
                interpolationQuality: .none
              ) else {
            return nil
        }

        width = buffer.width
        height = buffer.height
        pixels = Data(buffer.pixels)
    }
}

private enum SystemCursorRoleDetector {
    private static let loadingSignatures = signatures(from: [
        "busyButClickableCursor",
        "javaBusyButClickableCursor"
    ])
    private static let busySignatures = signatures(from: [
        "operationNotAllowedCursor"
    ])

    static func detectedRole() -> CursorSkinRole? {
        let currentCursor = NSCursor.currentSystem ?? NSCursor.current
        guard let signature = CursorImageSignature(image: currentCursor.image) else {
            return nil
        }

        if loadingSignatures.contains(signature) {
            return .loading
        }

        if busySignatures.contains(signature) {
            return .busy
        }

        return nil
    }

    private static func signatures(from selectorNames: [String]) -> Set<CursorImageSignature> {
        Set(selectorNames.compactMap { selectorName in
            guard let cursor = BackgroundCursorSetter.cursor(selectorName: selectorName) else {
                return nil
            }

            return CursorImageSignature(image: cursor.image)
        })
    }
}

enum PermissionCenter {
    static var hasAccessibility: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func requestAccessibility() -> Bool {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [promptKey: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static var hasInputMonitoring: Bool {
        if #available(macOS 10.15, *) {
            return CGPreflightListenEventAccess()
        }
        return true
    }

    @discardableResult
    static func requestInputMonitoring() -> Bool {
        if #available(macOS 10.15, *) {
            return CGRequestListenEventAccess()
        }
        return true
    }

    static func openAccessibilityPane() {
        openPrivacyPane(anchor: "Privacy_Accessibility")
    }

    static func openInputMonitoringPane() {
        openPrivacyPane(anchor: "Privacy_ListenEvent")
    }

    private static func openPrivacyPane(anchor: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}

struct MouseSettingsManager {
    func apply(mouseSpeed: Double, scrollSpeed: Double, naturalScroll: Bool) throws {
        try defaults(["write", "NSGlobalDomain", "com.apple.mouse.scaling", "-float", format(mouseSpeed)])
        try defaults(["write", "NSGlobalDomain", "com.apple.scrollwheel.scaling", "-float", format(scrollSpeed)])
        try defaults(["write", "NSGlobalDomain", "com.apple.swipescrolldirection", "-bool", naturalScroll ? "true" : "false"])
        _ = try? run("/usr/bin/killall", ["cfprefsd"])
    }

    func restoreDefaults() throws {
        _ = try? defaults(["delete", "NSGlobalDomain", "com.apple.mouse.scaling"])
        _ = try? defaults(["delete", "NSGlobalDomain", "com.apple.scrollwheel.scaling"])
        try defaults(["write", "NSGlobalDomain", "com.apple.swipescrolldirection", "-bool", "true"])
        _ = try? run("/usr/bin/killall", ["cfprefsd"])
    }

    private func defaults(_ arguments: [String]) throws {
        try run("/usr/bin/defaults", arguments)
    }

    private func format(_ value: Double) -> String {
        String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    @discardableResult
    private func run(_ executablePath: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        let output = String(data: outputPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let error = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

        guard process.terminationStatus == 0 else {
            throw RuntimeError(error.isEmpty ? output : error)
        }

        return output
    }
}

struct RuntimeError: LocalizedError {
    let message: String

    init(_ message: String) {
        self.message = message.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var errorDescription: String? {
        message.isEmpty ? "未知错误" : message
    }
}

private let eventTapCallback: CGEventTapCallBack = { proxy, type, event, refcon in
    guard let refcon else {
        return Unmanaged.passUnretained(event)
    }

    let optimizer = Unmanaged<MouseEventOptimizer>.fromOpaque(refcon).takeUnretainedValue()
    return optimizer.handle(proxy: proxy, type: type, event: event)
}

private let cursorSkinEventTapCallback: CGEventTapCallBack = { _, type, event, refcon in
    guard let refcon else {
        return Unmanaged.passUnretained(event)
    }

    let overlay = Unmanaged<CursorSkinOverlay>.fromOpaque(refcon).takeUnretainedValue()
    overlay.handleGlobalMouseEvent(type: type, event: event)
    return Unmanaged.passUnretained(event)
}

final class MouseEventOptimizer {
    var mouseGain: Double = 1.0
    var scrollGain: Double = 1.25

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var mouseRemainderX = 0.0
    private var mouseRemainderY = 0.0

    var isRunning: Bool {
        eventTap != nil
    }

    func start() throws {
        guard !isRunning else {
            return
        }

        guard PermissionCenter.hasAccessibility, PermissionCenter.hasInputMonitoring else {
            throw RuntimeError("请先授予辅助功能和输入监控权限。")
        }

        let eventMask = [
            CGEventType.mouseMoved,
            .leftMouseDragged,
            .rightMouseDragged,
            .otherMouseDragged,
            .scrollWheel
        ].reduce(CGEventMask(0)) { mask, type in
            mask | CGEventMask(1 << type.rawValue)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            throw RuntimeError("无法创建事件监听。请确认权限开关已打开；如果系统仍未放行，请关闭再打开权限开关。")
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
    }

    func stop() {
        guard let tap = eventTap, let source = runLoopSource else {
            eventTap = nil
            runLoopSource = nil
            return
        }

        CGEvent.tapEnable(tap: tap, enable: false)
        CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        eventTap = nil
        runLoopSource = nil
        mouseRemainderX = 0
        mouseRemainderY = 0
    }

    fileprivate func handle(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            scaleMouseMovement(event)
        case .scrollWheel:
            scaleScroll(event)
        default:
            return Unmanaged.passUnretained(event)
        }

        return Unmanaged.passUnretained(event)
    }

    private func scaleMouseMovement(_ event: CGEvent) {
        guard abs(mouseGain - 1.0) > 0.01 else {
            mouseRemainderX = 0
            mouseRemainderY = 0
            return
        }

        let dx = event.getIntegerValueField(.mouseEventDeltaX)
        let dy = event.getIntegerValueField(.mouseEventDeltaY)

        event.setIntegerValueField(.mouseEventDeltaX, value: scaleMouseDelta(dx, remainder: &mouseRemainderX))
        event.setIntegerValueField(.mouseEventDeltaY, value: scaleMouseDelta(dy, remainder: &mouseRemainderY))
    }

    private func scaleMouseDelta(_ value: Int64, remainder: inout Double) -> Int64 {
        guard value != 0 else {
            return 0
        }

        let exact = Double(value) * mouseGain + remainder
        let whole = exact.rounded(.towardZero)
        remainder = exact - whole
        return Int64(whole)
    }

    private func scaleScroll(_ event: CGEvent) {
        scale(event, field: .scrollWheelEventDeltaAxis1)
        scale(event, field: .scrollWheelEventDeltaAxis2)
        scale(event, field: .scrollWheelEventDeltaAxis3)
        scale(event, field: .scrollWheelEventPointDeltaAxis1)
        scale(event, field: .scrollWheelEventPointDeltaAxis2)
        scale(event, field: .scrollWheelEventPointDeltaAxis3)
        scale(event, field: .scrollWheelEventFixedPtDeltaAxis1)
        scale(event, field: .scrollWheelEventFixedPtDeltaAxis2)
        scale(event, field: .scrollWheelEventFixedPtDeltaAxis3)
    }

    private func scale(_ event: CGEvent, field: CGEventField) {
        let value = event.getIntegerValueField(field)
        guard value != 0 else {
            return
        }

        let scaled = Int64((Double(value) * scrollGain).rounded())
        event.setIntegerValueField(field, value: scaled)
    }
}

final class CursorTrailView: NSView {
    var screenFrame: NSRect = .zero

    private struct TrailCursorStyle {
        let image: CGImage
        let blurredImage: CGImage
        let size: CGSize
        let hotSpot: CGPoint
    }

    private let maxLayers = 12
    private let animationDuration: CFTimeInterval = 0.36
    private let blurPadding: CGFloat = 8
    private var cursorLayers: [CALayer] = []
    private var customCursorStyle: TrailCursorStyle?
    private var nextLayerIndex = 0

    override var isOpaque: Bool {
        false
    }

    func setCustomCursorImage(_ image: NSImage?, displaySize: CGFloat) {
        guard let image, let style = Self.trailStyle(
            from: image,
            displaySize: CGSize(width: displaySize, height: displaySize),
            hotSpot: .zero
        ) else {
            customCursorStyle = nil
            return
        }

        customCursorStyle = style
    }

    func prepareForDisplay() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = false

        guard cursorLayers.isEmpty else {
            return
        }

        cursorLayers = (0..<maxLayers).map { _ in
            let trailLayer = CALayer()
            trailLayer.opacity = 0
            trailLayer.masksToBounds = false
            trailLayer.shouldRasterize = true
            trailLayer.rasterizationScale = NSScreen.main?.backingScaleFactor ?? 2
            trailLayer.actions = [
                "anchorPoint": NSNull(),
                "bounds": NSNull(),
                "opacity": NSNull(),
                "position": NSNull(),
                "transform": NSNull()
            ]

            let blurredLayer = Self.makeImageLayer()
            let sharpLayer = Self.makeImageLayer()
            trailLayer.addSublayer(blurredLayer)
            trailLayer.addSublayer(sharpLayer)
            layer?.addSublayer(trailLayer)
            return trailLayer
        }
    }

    func emitTrail(at point: CGPoint, speed: CGFloat) {
        prepareForDisplay()
        guard !cursorLayers.isEmpty else {
            return
        }

        let style = currentCursorStyle()
        let localPoint = CGPoint(
            x: point.x - screenFrame.origin.x,
            y: point.y - screenFrame.origin.y
        )
        let normalizedSpeed = min(max(speed / 1200.0, 0.0), 1.0)
        let startOpacity = Float(0.28 + normalizedSpeed * 0.16)
        let startScale = CGFloat(1.00 + normalizedSpeed * 0.06)
        let endScale = CGFloat(0.92)
        let paddedSize = CGSize(
            width: style.size.width + blurPadding * 2,
            height: style.size.height + blurPadding * 2
        )
        let anchorPoint = CGPoint(
            x: (style.hotSpot.x + blurPadding) / paddedSize.width,
            y: (style.size.height - style.hotSpot.y + blurPadding) / paddedSize.height
        )

        let cursorLayer = cursorLayers[nextLayerIndex]
        nextLayerIndex = (nextLayerIndex + 1) % cursorLayers.count

        cursorLayer.removeAllAnimations()
        cursorLayer.sublayers?.forEach { $0.removeAllAnimations() }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cursorLayer.bounds = CGRect(origin: .zero, size: paddedSize)
        cursorLayer.anchorPoint = anchorPoint
        cursorLayer.position = localPoint
        cursorLayer.opacity = 0
        cursorLayer.transform = CATransform3DMakeScale(endScale, endScale, 1)
        if let blurredLayer = cursorLayer.sublayers?.first, let sharpLayer = cursorLayer.sublayers?.last {
            let imageFrame = CGRect(
                x: blurPadding,
                y: blurPadding,
                width: style.size.width,
                height: style.size.height
            )
            blurredLayer.contents = style.blurredImage
            blurredLayer.frame = imageFrame
            blurredLayer.opacity = 0
            sharpLayer.contents = style.image
            sharpLayer.frame = imageFrame
            sharpLayer.opacity = 0
        }
        CATransaction.commit()

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = startOpacity
        fade.toValue = 0

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = startScale
        scale.toValue = endScale

        let group = CAAnimationGroup()
        group.animations = [fade, scale]
        group.duration = animationDuration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = false
        group.fillMode = .forwards
        cursorLayer.add(group, forKey: "trailFade")

        if let blurredLayer = cursorLayer.sublayers?.first, let sharpLayer = cursorLayer.sublayers?.last {
            let sharpFade = CAKeyframeAnimation(keyPath: "opacity")
            sharpFade.values = [1.0, 0.48, 0.0]
            sharpFade.keyTimes = [0.0, 0.36, 1.0]
            sharpFade.duration = animationDuration
            sharpFade.timingFunctions = [
                CAMediaTimingFunction(name: .easeOut),
                CAMediaTimingFunction(name: .easeIn)
            ]
            sharpFade.isRemovedOnCompletion = false
            sharpFade.fillMode = .forwards
            sharpLayer.add(sharpFade, forKey: "sharpFade")

            let blurFade = CAKeyframeAnimation(keyPath: "opacity")
            blurFade.values = [0.16, 0.92, 0.0]
            blurFade.keyTimes = [0.0, 0.58, 1.0]
            blurFade.duration = animationDuration
            blurFade.timingFunctions = [
                CAMediaTimingFunction(name: .easeOut),
                CAMediaTimingFunction(name: .easeIn)
            ]
            blurFade.isRemovedOnCompletion = false
            blurFade.fillMode = .forwards
            blurredLayer.add(blurFade, forKey: "blurFade")
        }
    }

    func clear() {
        cursorLayers.forEach { cursorLayer in
            cursorLayer.removeAllAnimations()
            cursorLayer.opacity = 0
            cursorLayer.sublayers?.forEach { imageLayer in
                imageLayer.removeAllAnimations()
                imageLayer.opacity = 0
            }
        }
        nextLayerIndex = 0
    }

    private func currentCursorStyle() -> TrailCursorStyle {
        if let customCursorStyle {
            return customCursorStyle
        }

        let cursor = NSCursor.currentSystem ?? NSCursor.current
        if let style = Self.trailStyle(from: cursor.image, hotSpot: cursor.hotSpot) {
            return style
        }

        return Self.trailStyle(from: NSCursor.arrow.image, hotSpot: NSCursor.arrow.hotSpot)
            ?? TrailCursorStyle(
                image: Self.emptyCursorImage(),
                blurredImage: Self.emptyCursorImage(),
                size: CGSize(width: 1, height: 1),
                hotSpot: .zero
            )
    }

    private static func trailStyle(
        from image: NSImage,
        displaySize: CGSize? = nil,
        hotSpot: CGPoint
    ) -> TrailCursorStyle? {
        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return nil
        }

        let size = displaySize ?? image.size
        guard size.width > 0, size.height > 0 else {
            return nil
        }

        let imageWidth = max(image.size.width, 1)
        let imageHeight = max(image.size.height, 1)
        let scaledHotSpot = CGPoint(
            x: hotSpot.x * size.width / imageWidth,
            y: hotSpot.y * size.height / imageHeight
        )

        return TrailCursorStyle(
            image: cgImage,
            blurredImage: blurredCursorImage(from: cgImage),
            size: size,
            hotSpot: scaledHotSpot
        )
    }

    private static func makeImageLayer() -> CALayer {
        let imageLayer = CALayer()
        imageLayer.contentsGravity = .resizeAspect
        imageLayer.isOpaque = false
        imageLayer.masksToBounds = false
        imageLayer.actions = [
            "bounds": NSNull(),
            "contents": NSNull(),
            "frame": NSNull(),
            "opacity": NSNull(),
            "position": NSNull()
        ]
        return imageLayer
    }

    private static func blurredCursorImage(from image: CGImage) -> CGImage {
        let inputImage = CIImage(cgImage: image)
        guard let blurFilter = CIFilter(name: "CIGaussianBlur") else {
            return image
        }

        blurFilter.setValue(inputImage, forKey: kCIInputImageKey)
        blurFilter.setValue(4.6, forKey: kCIInputRadiusKey)
        guard let outputImage = blurFilter.outputImage?.cropped(to: inputImage.extent),
              let blurredImage = blurContext.createCGImage(outputImage, from: inputImage.extent) else {
            return image
        }

        return blurredImage
    }

    private static let blurContext = CIContext(options: nil)

    private static func emptyCursorImage() -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var pixel: UInt32 = 0
        guard let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: colorSpace,
            bitmapInfo: transparentBitmapInfo.rawValue
        ), let image = context.makeImage() else {
            preconditionFailure("Unable to create fallback cursor image")
        }

        return image
    }
}

final class CursorTrailOverlay {
    private let trailView = CursorTrailView()
    private var window: NSWindow?
    private var timer: Timer?
    private var lastPoint: CGPoint?
    private var lastSampleTime: TimeInterval?
    private var screenObserver: NSObjectProtocol?

    var isEnabled: Bool {
        timer != nil
    }

    func setCustomCursorImage(_ image: NSImage?, displaySize: CGFloat) {
        trailView.setCustomCursorImage(image, displaySize: displaySize)
    }

    func start() {
        guard !isEnabled else {
            return
        }

        rebuildWindow()
        let timer = Timer(timeInterval: 1.0 / 45.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 1.0 / 120.0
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
        lastPoint = nil
        lastSampleTime = nil
        trailView.clear()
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
        trailView.screenFrame = frame
        trailView.frame = NSRect(origin: .zero, size: frame.size)
        trailView.prepareForDisplay()

        let overlayWindow = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        overlayWindow.backgroundColor = .clear
        overlayWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        overlayWindow.contentView = trailView
        overlayWindow.hasShadow = false
        overlayWindow.ignoresMouseEvents = true
        overlayWindow.isOpaque = false
        overlayWindow.level = .floating
        overlayWindow.orderFrontRegardless()

        window = overlayWindow
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let point = NSEvent.mouseLocation

        if shouldAddPoint(point) {
            trailView.emitTrail(at: point, speed: speed(from: point, now: now))
            lastPoint = point
            lastSampleTime = now
        }
    }

    private func shouldAddPoint(_ point: CGPoint) -> Bool {
        guard let lastPoint else {
            return true
        }

        let dx = point.x - lastPoint.x
        let dy = point.y - lastPoint.y
        return sqrt(dx * dx + dy * dy) >= 8.0
    }

    private func speed(from point: CGPoint, now: TimeInterval) -> CGFloat {
        guard let lastPoint, let lastSampleTime else {
            return 0
        }

        let dx = point.x - lastPoint.x
        let dy = point.y - lastPoint.y
        let distance = sqrt(dx * dx + dy * dy)
        let elapsed = max(now - lastSampleTime, 0.001)
        return distance / CGFloat(elapsed)
    }
}

final class CursorSkinView: NSView {
    var screenFrame: NSRect = .zero

    private let imageLayer = CALayer()
    private var displaySize = NSSize(width: 42, height: 42)
    private var hasPreparedLayer = false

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

        imageLayer.opacity = 0
        imageLayer.backgroundColor = NSColor.clear.cgColor
        imageLayer.contentsGravity = .resizeAspect
        imageLayer.isOpaque = false
        imageLayer.actions = [
            "bounds": NSNull(),
            "contents": NSNull(),
            "opacity": NSNull(),
            "position": NSNull()
        ]
        layer?.addSublayer(imageLayer)
        hasPreparedLayer = true
    }

    func setImage(_ image: NSImage) {
        prepareForDisplay()
        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return
        }

        imageLayer.contents = cgImage
    }

    func setDisplaySize(_ size: CGFloat) {
        displaySize = NSSize(width: size, height: size)
        imageLayer.bounds = CGRect(origin: .zero, size: displaySize)
    }

    func updatePosition(_ point: CGPoint) {
        prepareForDisplay()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.opacity = 1
        imageLayer.frame = CGRect(
            x: point.x - screenFrame.origin.x,
            y: point.y - screenFrame.origin.y - displaySize.height,
            width: displaySize.width,
            height: displaySize.height
        )
        CATransaction.commit()
    }

    func clear() {
        imageLayer.opacity = 0
        imageLayer.contents = nil
    }
}

final class CursorSkinOverlay {
    private let skinView = CursorSkinView()
    private var window: NSWindow?
    private var timer: Timer?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var globalMouseMonitor: Any?
    private var skinImages: [CursorSkinRole: NSImage] = [:]
    private var replacementCursors: [CursorSkinRole: NSCursor] = [:]
    private var defaultObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var displayHideCount = 0
    private var cursorMaintenanceFrame = 0
    private var pendingDeferredReplacement = false
    private var isSystemCursorHidden = false
    private var isBackgroundCursorSetAllowed = false
    private var isOverlayPausedForModal = false
    private var activeSkinRole: CursorSkinRole = .normal

    var activeSkinChanged: (() -> Void)?

    var displaySize: CGFloat = 42 {
        didSet {
            skinView.setDisplaySize(displaySize)
            updateReplacementCursors()
            refreshActiveSkin()
            applyReplacementCursor()
        }
    }

    var hasImage: Bool {
        hasImage(for: .normal)
    }

    var currentCursorImage: NSImage? {
        guard let skinImage = activeSkinImage() else {
            return nil
        }

        return Self.cursorImage(from: skinImage, side: displaySize)
    }

    fileprivate var currentSkinRole: CursorSkinRole {
        activeSkinRole
    }

    fileprivate func cursorImage(for role: CursorSkinRole) -> NSImage? {
        guard let skinImage = skinImages[role] else {
            return nil
        }

        return Self.cursorImage(from: skinImage, side: displaySize)
    }

    var isEnabled: Bool {
        timer != nil
    }

    func setImage(_ image: NSImage) {
        setImage(image, for: .normal)
    }

    fileprivate func setImage(_ image: NSImage, for role: CursorSkinRole) {
        skinImages[role] = image
        skinView.setDisplaySize(displaySize)
        updateReplacementCursor(for: role)
        updateActiveSkinRoleIfNeeded()
        refreshActiveSkin()
        if role == activeSkinRole || role == .normal {
            activeSkinChanged?()
        }
    }

    fileprivate func hasImage(for role: CursorSkinRole) -> Bool {
        skinImages[role] != nil
    }

    func start() throws {
        guard hasImage else {
            throw RuntimeError("请先上传并剪裁一张正常鼠标皮肤图片。")
        }
        guard !isEnabled else {
            resumeAfterModal()
            return
        }

        isOverlayPausedForModal = false
        skinView.setDisplaySize(displaySize)
        activeSkinRole = .normal
        updateActiveSkinRoleIfNeeded()
        refreshActiveSkin()
        allowBackgroundCursorSetIfAvailable()
        rebuildWindow()
        updateOverlayPosition()
        hideSystemCursor()
        applyReplacementCursor()

        let timer = Timer(timeInterval: 1.0 / 90.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 1.0 / 180.0
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        applyReplacementCursor()
        installObservers()
        startGlobalMouseEventTap()
        startGlobalMouseMonitor()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        stopGlobalMouseMonitor()
        stopGlobalMouseEventTap()
        removeObservers()
        showSystemCursor()
        restoreSystemCursor()
        restoreBackgroundCursorSetPolicy()
        skinView.clear()
        window?.orderOut(nil)
        window = nil
        isOverlayPausedForModal = false
    }

    func pauseForModal() {
        guard isEnabled else {
            return
        }

        isOverlayPausedForModal = true
        showSystemCursor()
        restoreSystemCursor()
        restoreBackgroundCursorSetPolicy()
        skinView.clear()
        window?.orderOut(nil)
    }

    func resumeAfterModal() {
        guard isEnabled, hasImage else {
            return
        }

        isOverlayPausedForModal = false
        rebuildWindowIfNeeded()
        window?.orderFrontRegardless()
        updateActiveSkinRoleIfNeeded()
        updateOverlayPosition()
        allowBackgroundCursorSetIfAvailable()
        hideSystemCursor()
        applyReplacementCursor()
    }

    fileprivate func handleGlobalMouseEvent(type: CGEventType, event: CGEvent) {
        guard !isOverlayPausedForModal else {
            return
        }

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            updateOverlayPosition(at: Self.appKitPoint(fromQuartzPoint: event.location))
            scheduleDeferredCursorReplacement()
            return
        }

        updateActiveSkinRoleIfNeeded()
        updateOverlayPosition(at: Self.appKitPoint(fromQuartzPoint: event.location))
        applyReplacementCursor()
        scheduleDeferredCursorReplacement()
    }

    private func rebuildWindowIfNeeded() {
        guard window == nil else {
            return
        }

        rebuildWindow()
    }

    private func rebuildWindow() {
        guard let firstScreen = NSScreen.screens.first else {
            return
        }

        let frame = NSScreen.screens.dropFirst().reduce(firstScreen.frame) { partialFrame, screen in
            partialFrame.union(screen.frame)
        }

        window?.orderOut(nil)
        skinView.screenFrame = frame
        skinView.frame = NSRect(origin: .zero, size: frame.size)
        skinView.prepareForDisplay()

        let overlayWindow = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        overlayWindow.backgroundColor = .clear
        overlayWindow.canHide = false
        overlayWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        overlayWindow.contentView = skinView
        overlayWindow.hidesOnDeactivate = false
        overlayWindow.hasShadow = false
        overlayWindow.ignoresMouseEvents = true
        overlayWindow.isFloatingPanel = true
        overlayWindow.isOpaque = false
        overlayWindow.level = .screenSaver
        overlayWindow.orderFrontRegardless()
        window = overlayWindow
        updateOverlayPosition()
        applyReplacementCursor()
    }

    private func tick() {
        guard !isOverlayPausedForModal else {
            return
        }

        updateActiveSkinRoleIfNeeded()
        updateOverlayPosition()
        applyReplacementCursor()
        cursorMaintenanceFrame = (cursorMaintenanceFrame + 1) % 9
        if cursorMaintenanceFrame % 2 == 0 {
            scheduleDeferredCursorReplacement()
        }
    }

    private func installObservers() {
        defaultObservers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.rebuildWindow()
        })
        defaultObservers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.hideSystemCursor()
            self?.updateOverlayPosition()
            self?.applyReplacementCursor()
        })
        defaultObservers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.hideSystemCursor()
            self?.updateOverlayPosition()
            self?.scheduleDeferredCursorReplacement()
        })
        workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.hideSystemCursor()
            self?.updateOverlayPosition()
            self?.scheduleDeferredCursorReplacement()
        })
    }

    private func startGlobalMouseEventTap() {
        guard eventTap == nil, PermissionCenter.hasInputMonitoring else {
            return
        }

        let eventMask = [
            CGEventType.mouseMoved,
            .leftMouseDragged,
            .rightMouseDragged,
            .otherMouseDragged,
            .leftMouseDown,
            .leftMouseUp,
            .rightMouseDown,
            .rightMouseUp,
            .otherMouseDown,
            .otherMouseUp,
            .scrollWheel
        ].reduce(CGEventMask(0)) { mask, type in
            mask | CGEventMask(1 << type.rawValue)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .tailAppendEventTap,
            options: .listenOnly,
            eventsOfInterest: eventMask,
            callback: cursorSkinEventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        runLoopSource = source
    }

    private func startGlobalMouseMonitor() {
        guard globalMouseMonitor == nil else {
            return
        }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            self?.updateOverlayPosition()
            self?.applyReplacementCursor()
            self?.scheduleDeferredCursorReplacement()
        }
    }

    private func stopGlobalMouseMonitor() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
        }
        globalMouseMonitor = nil
    }

    private func stopGlobalMouseEventTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        pendingDeferredReplacement = false
    }

    private func scheduleDeferredCursorReplacement() {
        guard !pendingDeferredReplacement else {
            return
        }

        pendingDeferredReplacement = true
        let delays: [TimeInterval] = [0.0, 0.006, 0.018, 0.045, 0.090]
        for (index, delay) in delays.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else {
                    return
                }

                updateOverlayPosition()
                applyReplacementCursor()
                if index == delays.count - 1 {
                    pendingDeferredReplacement = false
                }
            }
        }
    }

    private func removeObservers() {
        defaultObservers.forEach { NotificationCenter.default.removeObserver($0) }
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        defaultObservers.removeAll()
        workspaceObservers.removeAll()
    }

    private func updateOverlayPosition(at point: CGPoint? = nil) {
        guard activeSkinImage() != nil, window != nil, !isOverlayPausedForModal else {
            return
        }

        skinView.updatePosition(point ?? NSEvent.mouseLocation)
    }

    private static func appKitPoint(fromQuartzPoint point: CGPoint) -> CGPoint {
        let screenNumberKey = NSDeviceDescriptionKey("NSScreenNumber")

        for screen in NSScreen.screens {
            guard let screenNumber = screen.deviceDescription[screenNumberKey] as? NSNumber else {
                continue
            }

            let quartzFrame = CGDisplayBounds(CGDirectDisplayID(screenNumber.uint32Value))
            guard quartzFrame.contains(point) else {
                continue
            }

            return CGPoint(
                x: screen.frame.minX + point.x - quartzFrame.minX,
                y: screen.frame.minY + quartzFrame.maxY - point.y
            )
        }

        guard let mainScreen = NSScreen.screens.first else {
            return point
        }

        return CGPoint(x: point.x, y: mainScreen.frame.maxY - point.y)
    }

    private func hideSystemCursor() {
        guard activeSkinImage() != nil, window != nil, !isOverlayPausedForModal else {
            return
        }

        if !isSystemCursorHidden {
            NSCursor.hide()
            isSystemCursorHidden = true
        }

        compactDisplayHideCountIfNeeded()
        if CGDisplayHideCursor(CGMainDisplayID()) == .success {
            displayHideCount += 1
        }
    }

    private func showSystemCursor() {
        for _ in 0..<displayHideCount {
            CGDisplayShowCursor(CGMainDisplayID())
        }
        displayHideCount = 0

        guard isSystemCursorHidden else {
            return
        }

        NSCursor.unhide()
        isSystemCursorHidden = false
    }

    private func compactDisplayHideCountIfNeeded() {
        let maximumBalancedHides = 8

        guard displayHideCount > maximumBalancedHides else {
            return
        }

        let extraHideCount = displayHideCount - 1
        for _ in 0..<extraHideCount {
            CGDisplayShowCursor(CGMainDisplayID())
        }
        displayHideCount = 1
    }

    private func applyReplacementCursor() {
        guard isEnabled, let replacementCursor = activeReplacementCursor() else {
            return
        }

        replacementCursor.set()
    }

    private func restoreSystemCursor() {
        NSCursor.arrow.set()
    }

    private func allowBackgroundCursorSetIfAvailable() {
        guard !isBackgroundCursorSetAllowed else {
            return
        }

        isBackgroundCursorSetAllowed = BackgroundCursorSetter.setAllowed(true)
    }

    private func restoreBackgroundCursorSetPolicy() {
        guard isBackgroundCursorSetAllowed else {
            return
        }

        _ = BackgroundCursorSetter.setAllowed(false)
        isBackgroundCursorSetAllowed = false
    }

    private func updateActiveSkinRoleIfNeeded() {
        let detectedRole = SystemCursorRoleDetector.detectedRole()
        let desiredRole: CursorSkinRole

        if let detectedRole, hasImage(for: detectedRole) {
            desiredRole = detectedRole
        } else if detectedRole == .loading, hasImage(for: .busy) {
            desiredRole = .busy
        } else {
            desiredRole = .normal
        }

        guard desiredRole != activeSkinRole else {
            return
        }

        activeSkinRole = desiredRole
        refreshActiveSkin()
        activeSkinChanged?()
    }

    private func refreshActiveSkin() {
        guard let image = activeSkinImage() else {
            skinView.clear()
            return
        }

        skinView.setImage(image)
        skinView.setDisplaySize(displaySize)
    }

    private func activeSkinImage() -> NSImage? {
        skinImages[activeSkinRole] ?? skinImages[.normal]
    }

    private func activeReplacementCursor() -> NSCursor? {
        replacementCursors[activeSkinRole] ?? replacementCursors[.normal]
    }

    private func updateReplacementCursors() {
        for role in CursorSkinRole.allCases {
            updateReplacementCursor(for: role)
        }
    }

    private func updateReplacementCursor(for role: CursorSkinRole) {
        guard let skinImage = skinImages[role] else {
            replacementCursors[role] = nil
            return
        }

        replacementCursors[role] = NSCursor(
            image: Self.cursorImage(from: skinImage, side: displaySize),
            hotSpot: NSPoint(x: 0, y: 0)
        )
    }

    private static func cursorImage(from sourceImage: NSImage, side: CGFloat) -> NSImage {
        let size = NSSize(width: side, height: side)
        var proposedRect = NSRect(origin: .zero, size: sourceImage.size)
        guard let sourceCGImage = sourceImage.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return sourceImage
        }

        let pixelSide = max(1, Int(ceil(side)))
        guard let buffer = TransparentImageRenderer.draw(
            sourceCGImage,
            width: pixelSide,
            height: pixelSide,
            interpolationQuality: .high
        ), let cgImage = TransparentImageRenderer.makeImage(from: buffer) else {
            let cursorImage = NSImage(size: size)
            cursorImage.lockFocusFlipped(true)
            NSColor.clear.setFill()
            NSRect(origin: .zero, size: size).fill()
            sourceImage.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .sourceOver, fraction: 1)
            cursorImage.unlockFocus()
            return cursorImage
        }

        return NSImage(cgImage: cgImage, size: size)
    }
}

final class CursorSkinCropController: NSObject {
    private let sourceImage: NSImage
    private let sourceCGImage: CGImage
    private let detectedCutoutRect: CGRect?
    private let sourceStatusPrefix: String
    private let applyHandler: (NSImage) -> Void
    private let cancelHandler: () -> Void

    private var window: NSWindow!
    private let previewImageView = NSImageView()
    private let xSlider = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let ySlider = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let sizeSlider = NSSlider(value: 1, minValue: 0.15, maxValue: 1, target: nil, action: nil)
    private let statusLabel = NSTextField(labelWithString: "")
    private var didFinish = false
    private var statusPrefix = ""

    convenience init?(image: NSImage, applyHandler: @escaping (NSImage) -> Void, cancelHandler: @escaping () -> Void = {}) {
        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return nil
        }

        self.init(
            preparedSource: Self.prepareCropSource(from: cgImage),
            applyHandler: applyHandler,
            cancelHandler: cancelHandler
        )
    }

    static func makeAsync(
        from cgImage: CGImage,
        applyHandler: @escaping (NSImage) -> Void,
        cancelHandler: @escaping () -> Void = {},
        completion: @escaping (CursorSkinCropController) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            let preparedSource = Self.prepareCropSource(from: cgImage)

            DispatchQueue.main.async {
                completion(CursorSkinCropController(
                    preparedSource: preparedSource,
                    applyHandler: applyHandler,
                    cancelHandler: cancelHandler
                ))
            }
        }
    }

    private init(
        preparedSource: PreparedCropSource,
        applyHandler: @escaping (NSImage) -> Void,
        cancelHandler: @escaping () -> Void
    ) {
        sourceCGImage = preparedSource.image
        sourceImage = NSImage(
            cgImage: preparedSource.image,
            size: NSSize(width: preparedSource.image.width, height: preparedSource.image.height)
        )
        sourceStatusPrefix = preparedSource.statusPrefix
        detectedCutoutRect = preparedSource.detectedCutoutRect
        self.applyHandler = applyHandler
        self.cancelHandler = cancelHandler
        super.init()
        buildWindow()
        applyDetectedCutoutIfNeeded()
        updatePreview()
    }

    func show() {
        window.level = cropWindowLevel
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func buildWindow() {
        let root = NSStackView()
        root.orientation = .vertical
        root.spacing = 14
        root.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)

        let title = NSTextField(labelWithString: "剪裁鼠标皮肤")
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        root.addArrangedSubview(title)

        previewImageView.imageScaling = .scaleProportionallyUpOrDown
        previewImageView.wantsLayer = true
        previewImageView.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        previewImageView.layer?.cornerRadius = 8
        previewImageView.widthAnchor.constraint(equalToConstant: 180).isActive = true
        previewImageView.heightAnchor.constraint(equalToConstant: 180).isActive = true
        root.addArrangedSubview(previewImageView)

        [xSlider, ySlider, sizeSlider].forEach { slider in
            slider.isContinuous = true
            slider.target = self
            slider.action = #selector(sliderChanged)
        }

        root.addArrangedSubview(sliderRow(title: "横向位置", slider: xSlider))
        root.addArrangedSubview(sliderRow(title: "纵向位置", slider: ySlider))
        root.addArrangedSubview(sliderRow(title: "剪裁大小", slider: sizeSlider))

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        root.addArrangedSubview(statusLabel)

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 10
        buttonRow.addArrangedSubview(makeButton(title: "应用皮肤", action: #selector(applyCrop)))
        buttonRow.addArrangedSubview(makeButton(title: "取消", action: #selector(cancel)))
        root.addArrangedSubview(buttonRow)

        let view = NSView()
        view.addSubview(root)
        root.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            root.topAnchor.constraint(equalTo: view.topAnchor),
            root.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor)
        ])

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 430),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.level = cropWindowLevel
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 420, height: 430)
        window.title = "剪裁鼠标皮肤"
        window.delegate = self
        window.contentView = view
    }

    private func sliderRow(title: String, slider: NSSlider) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 10
        row.alignment = .centerY

        let label = NSTextField(labelWithString: title)
        label.widthAnchor.constraint(equalToConstant: 76).isActive = true
        slider.widthAnchor.constraint(greaterThanOrEqualToConstant: 260).isActive = true
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(label)
        row.addArrangedSubview(slider)
        return row
    }

    private func makeButton(title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    @objc private func sliderChanged() {
        updatePreview()
    }

    @objc private func applyCrop() {
        guard let croppedImage = croppedImage() else {
            statusLabel.stringValue = "剪裁失败，请换一张图片。"
            return
        }

        didFinish = true
        window.close()
        applyHandler(croppedImage)
    }

    @objc private func cancel() {
        didFinish = true
        window.close()
        cancelHandler()
    }

    private func updatePreview() {
        guard let croppedImage = croppedImage() else {
            previewImageView.image = sourceImage
            statusLabel.stringValue = "无法预览剪裁结果。"
            return
        }

        previewImageView.image = croppedImage
        let rect = cropRect()
        statusLabel.stringValue = "\(statusPrefix)剪裁区域：\(Int(rect.width)) x \(Int(rect.height))"
    }

    private func croppedImage() -> NSImage? {
        guard let cropped = sourceCGImage.cropping(to: cropRect()) else {
            return nil
        }

        return NSImage(
            cgImage: cropped,
            size: NSSize(width: cropped.width, height: cropped.height)
        )
    }

    private func cropRect() -> CGRect {
        let imageWidth = CGFloat(sourceCGImage.width)
        let imageHeight = CGFloat(sourceCGImage.height)
        let minSide = min(imageWidth, imageHeight)
        let cropSide = max(1, floor(minSide * CGFloat(sizeSlider.doubleValue)))
        let maxX = max(0, imageWidth - cropSide)
        let maxY = max(0, imageHeight - cropSide)
        let x = floor(maxX * CGFloat(xSlider.doubleValue))
        let y = floor(maxY * CGFloat(ySlider.doubleValue))
        return CGRect(x: x, y: y, width: cropSide, height: cropSide)
    }

    private func applyDetectedCutoutIfNeeded() {
        guard let detectedCutoutRect else {
            statusPrefix = sourceStatusPrefix
            return
        }

        let imageWidth = CGFloat(sourceCGImage.width)
        let imageHeight = CGFloat(sourceCGImage.height)
        let minSide = min(imageWidth, imageHeight)
        let padding = max(2, minSide * 0.04)
        let paddedRect = detectedCutoutRect
            .insetBy(dx: -padding, dy: -padding)
            .intersection(CGRect(x: 0, y: 0, width: imageWidth, height: imageHeight))
        let cropSide = min(minSide, max(paddedRect.width, paddedRect.height))
        let maxX = max(0, imageWidth - cropSide)
        let maxY = max(0, imageHeight - cropSide)
        let cropX = min(max(paddedRect.midX - cropSide / 2, 0), maxX)
        let cropY = min(max(paddedRect.midY - cropSide / 2, 0), maxY)

        sizeSlider.doubleValue = Double(cropSide / minSide)
        xSlider.doubleValue = maxX > 0 ? Double(cropX / maxX) : 0
        ySlider.doubleValue = maxY > 0 ? Double(cropY / maxY) : 0
        statusPrefix = "\(sourceStatusPrefix)已识别抠图透明边界。"
    }

    private struct PreparedSourceImage {
        let image: CGImage
        let statusPrefix: String
    }

    private struct PreparedCropSource {
        let image: CGImage
        let statusPrefix: String
        let detectedCutoutRect: CGRect?
    }

    private struct RGBColor {
        let r: Int
        let g: Int
        let b: Int
    }

    private static func prepareSourceImage(_ image: CGImage) -> PreparedSourceImage {
        let maxSourceSide: CGFloat = 2048
        let sourceScale = min(1, maxSourceSide / CGFloat(max(image.width, image.height)))
        let width = max(1, Int((CGFloat(image.width) * sourceScale).rounded()))
        let height = max(1, Int((CGFloat(image.height) * sourceScale).rounded()))
        guard var buffer = TransparentImageRenderer.draw(
            image,
            width: width,
            height: height,
            interpolationQuality: .high
        ) else {
            return PreparedSourceImage(image: image, statusPrefix: "")
        }

        var statusPrefix = ""
        let hasTransparency = hasUsefulTransparency(in: buffer.pixels, pixelCount: buffer.pixelCount)
        let backgroundColors = dominantEdgeColors(
            in: buffer.pixels,
            width: buffer.width,
            height: buffer.height,
            bytesPerRow: buffer.bytesPerRow
        )

        if hasTransparency {
            if removeConnectedLowAlphaBackground(
                from: &buffer.pixels,
                width: buffer.width,
                height: buffer.height,
                bytesPerRow: buffer.bytesPerRow
            ) {
                statusPrefix += "已清理半透明残留。"
            }
        } else {
            if removeConnectedEdgeBackground(
                from: &buffer.pixels,
                width: buffer.width,
                height: buffer.height,
                bytesPerRow: buffer.bytesPerRow
            ) {
                statusPrefix = "已自动清理边缘背景。"
            } else {
                statusPrefix = "未检测到透明通道。"
            }
        }

        if removeTransparentEdgeResidue(
            from: &buffer.pixels,
            width: buffer.width,
            height: buffer.height,
            bytesPerRow: buffer.bytesPerRow,
            backgroundColors: backgroundColors
        ) {
            statusPrefix += "已压实透明边缘。"
        }

        if forceFullyTransparentPixels(in: &buffer.pixels, pixelCount: buffer.pixelCount) {
            statusPrefix += "已清除低透明度残留。"
        }

        guard let prepared = TransparentImageRenderer.makeImage(from: buffer) else {
            return PreparedSourceImage(image: image, statusPrefix: statusPrefix)
        }

        return PreparedSourceImage(image: prepared, statusPrefix: statusPrefix)
    }

    private static func prepareCropSource(from image: CGImage) -> PreparedCropSource {
        let preparedImage = prepareSourceImage(image)
        return PreparedCropSource(
            image: preparedImage.image,
            statusPrefix: preparedImage.statusPrefix,
            detectedCutoutRect: detectVisibleAlphaBounds(in: preparedImage.image)
        )
    }

    private static func hasUsefulTransparency(in pixels: [UInt8], pixelCount: Int) -> Bool {
        let transparentThreshold: UInt8 = 245
        var transparentPixelCount = 0

        for pixelIndex in 0..<pixelCount where pixels[pixelIndex * 4 + 3] < transparentThreshold {
            transparentPixelCount += 1
            if transparentPixelCount > max(12, pixelCount / 1000) {
                return true
            }
        }

        return false
    }

    private static func removeConnectedEdgeBackground(
        from pixels: inout [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> Bool {
        let backgroundColors = dominantEdgeColors(in: pixels, width: width, height: height, bytesPerRow: bytesPerRow)
        guard !backgroundColors.isEmpty else {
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
                colors: backgroundColors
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
        guard removedPixelCount > max(16, pixelCount / 200), removedPixelCount < pixelCount - 4 else {
            return false
        }

        for index in queue {
            let offset = pixelOffset(index, bytesPerRow: bytesPerRow, width: width)
            pixels[offset] = 0
            pixels[offset + 1] = 0
            pixels[offset + 2] = 0
            pixels[offset + 3] = 0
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
                    let offset = y * bytesPerRow + x * 4
                    let alpha = pixels[offset + 3]
                    guard alpha > 0, touchesTransparentPixel(pixels, x: x, y: y, width: width, height: height, bytesPerRow: bytesPerRow) else {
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

    private static func forceFullyTransparentPixels(in pixels: inout [UInt8], pixelCount: Int) -> Bool {
        let alphaThreshold: UInt8 = 36
        var changedPixelCount = 0

        for index in 0..<pixelCount {
            let offset = index * 4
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

        return changedPixelCount > 0
    }

    private static func dominantEdgeColors(
        in pixels: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int
    ) -> [RGBColor] {
        let step = max(1, min(width, height) / 96)
        var buckets: [Int: (count: Int, r: Int, g: Int, b: Int)] = [:]
        var sampleCount = 0

        func sample(_ x: Int, _ y: Int) {
            let offset = y * bytesPerRow + x * 4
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
            .prefix(3)
            .map { bucket in
                RGBColor(
                    r: bucket.r / bucket.count,
                    g: bucket.g / bucket.count,
                    b: bucket.b / bucket.count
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
        return y * bytesPerRow + x * 4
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

            return pixels[neighborY * bytesPerRow + neighborX * 4 + 3] == 0
        }
    }

    private static func clearPixel(_ pixels: inout [UInt8], pixelIndex: Int, bytesPerRow: Int, width: Int) {
        let offset = pixelOffset(pixelIndex, bytesPerRow: bytesPerRow, width: width)
        pixels[offset] = 0
        pixels[offset + 1] = 0
        pixels[offset + 2] = 0
        pixels[offset + 3] = 0
    }

    private static func detectVisibleAlphaBounds(in image: CGImage) -> CGRect? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else {
            return nil
        }

        let maxScanSide: CGFloat = 1200
        let scanScale = min(1, maxScanSide / CGFloat(max(width, height)))
        let scanWidth = max(1, Int((CGFloat(width) * scanScale).rounded()))
        let scanHeight = max(1, Int((CGFloat(height) * scanScale).rounded()))
        let bytesPerPixel = 4
        guard let buffer = TransparentImageRenderer.draw(
            image,
            width: scanWidth,
            height: scanHeight,
            interpolationQuality: .low
        ) else {
            return nil
        }

        let alphaThreshold: UInt8 = 12
        var minX = scanWidth
        var minY = scanHeight
        var maxX = -1
        var maxY = -1
        var transparentPixelCount = 0
        var visiblePixelCount = 0

        for y in 0..<scanHeight {
            let rowOffset = y * buffer.bytesPerRow
            for x in 0..<scanWidth {
                let alpha = buffer.pixels[rowOffset + x * bytesPerPixel + 3]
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

        let inverseScale = 1 / scanScale
        let scanBounds = CGRect(
            x: minX,
            y: minY,
            width: maxX - minX + 1,
            height: maxY - minY + 1
        )
        let bounds = CGRect(
            x: floor(scanBounds.origin.x * inverseScale),
            y: floor(scanBounds.origin.y * inverseScale),
            width: ceil(scanBounds.width * inverseScale),
            height: ceil(scanBounds.height * inverseScale)
        )
        let fullRect = CGRect(x: 0, y: 0, width: width, height: height)
        guard !bounds.insetBy(dx: -2, dy: -2).contains(fullRect) else {
            return nil
        }

        return bounds
    }
}

extension CursorSkinCropController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        guard !didFinish else {
            return
        }

        didFinish = true
        cancelHandler()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let settingsManager = MouseSettingsManager()
    private let eventOptimizer = MouseEventOptimizer()
    private let cursorTrailOverlay = CursorTrailOverlay()
    private let cursorSkinOverlay = CursorSkinOverlay()

    private var window: NSWindow!
    private var mouseOptionsWindow: NSWindow?
    private var collapsedWindow: NSWindow?
    private var cursorSkinCropController: CursorSkinCropController?
    private var cursorSkinUploadID = 0
    private var isCursorSkinCropWindowActive = false
    private var permissionPollTimer: Timer?
    private var permissionPollDeadline: Date?
    private var pendingRealtimeStart = false
    private var scrollBoostEnabled = false
    private var automaticPermissionGuideEnabled = false
    private var lastOpenedPermissionPane: PermissionPane?
    private let accessibilityStatus = NSTextField(labelWithString: "")
    private let inputMonitoringStatus = NSTextField(labelWithString: "")
    private let eventTapStatus = NSTextField(labelWithString: "")
    private let detailStatus = NSTextField(labelWithString: "")
    private let optionsStatus = NSTextField(labelWithString: "")
    private let mouseSpeedSlider = NSSlider(value: defaultMouseSpeed, minValue: 0.50, maxValue: 5.00, target: nil, action: nil)
    private let scrollSpeedSlider = NSSlider(value: defaultScrollSpeed, minValue: 0.25, maxValue: 2.00, target: nil, action: nil)
    private let scrollGainSlider = NSSlider(value: 1.25, minValue: 0.75, maxValue: 2.50, target: nil, action: nil)
    private let skinSizeSlider = NSSlider(value: 42, minValue: 24, maxValue: 96, target: nil, action: nil)
    private let mouseTrailCheckbox = NSButton(checkboxWithTitle: "鼠标残影", target: nil, action: nil)
    private let cursorSkinCheckbox = NSButton(checkboxWithTitle: "鼠标皮肤", target: nil, action: nil)
    private let naturalScrollCheckbox = NSButton(checkboxWithTitle: "自然滚动", target: nil, action: nil)
    private let realtimeButton = NSButton(title: "启动滚动增强", target: nil, action: nil)
    private let skinStatus = NSTextField(labelWithString: "未选择皮肤")
    private var skinPreviewImageViews: [CursorSkinRole: NSImageView] = [:]
    private var skinPreviewLabels: [CursorSkinRole: NSTextField] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        cursorSkinOverlay.activeSkinChanged = { [weak self] in
            self?.syncCursorTrailStyle()
            self?.updateSkinPreview()
        }
        configureControls()
        buildWindow()
        refreshStatuses()
        startAutomaticPermissionGuideIfNeeded()
        NSApp.activate(ignoringOtherApps: true)
    }

    private func configureControls() {
        [mouseSpeedSlider, scrollSpeedSlider, scrollGainSlider].forEach { slider in
            slider.isContinuous = true
            slider.target = self
            slider.action = #selector(liveSensitivityChanged)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === window || sender === mouseOptionsWindow {
            collapseWindows()
            return false
        }

        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        cursorSkinOverlay.stop()
        cursorTrailOverlay.stop()
        eventOptimizer.stop()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if permissionPollTimer != nil || pendingRealtimeStart {
            pollPermissionsAndApplyPendingActions()
        } else {
            refreshStatuses()
        }
    }

    private func buildWindow() {
        let root = NSStackView()
        root.orientation = .vertical
        root.spacing = 18
        root.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)

        root.addArrangedSubview(titleBlock())
        root.addArrangedSubview(permissionSection())
        root.addArrangedSubview(settingsSection())
        root.addArrangedSubview(realtimeSection())
        root.addArrangedSubview(detailStatus)

        detailStatus.font = .systemFont(ofSize: 12)
        detailStatus.textColor = .secondaryLabelColor
        detailStatus.lineBreakMode = .byWordWrapping
        detailStatus.maximumNumberOfLines = 2

        let view = NSView()
        view.addSubview(root)
        root.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            root.topAnchor.constraint(equalTo: view.topAnchor),
            root.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor)
        ])

        window = makeFloatingWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 520),
            title: appName
        )
        window.center()
        window.delegate = self
        window.minSize = NSSize(width: 520, height: 430)
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
    }

    private func titleBlock() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 6

        let title = NSTextField(labelWithString: "Mac Mouse Optimizer")
        title.font = .systemFont(ofSize: 26, weight: .semibold)

        let subtitle = NSTextField(labelWithString: "用 macOS 辅助功能和输入监控权限增强鼠标体验。")
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor

        stack.addArrangedSubview(title)
        stack.addArrangedSubview(subtitle)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(stack)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(makeButton(title: "收起窗口", action: #selector(collapseWindows)))
        return row
    }

    private func permissionSection() -> NSView {
        let stack = section(title: "权限")
        stack.addArrangedSubview(statusRow(
            title: "辅助功能",
            statusLabel: accessibilityStatus,
            buttonTitle: "授权",
            action: #selector(requestAccessibility)
        ))
        stack.addArrangedSubview(statusRow(
            title: "输入监控",
            statusLabel: inputMonitoringStatus,
            buttonTitle: "授权",
            action: #selector(requestInputMonitoring)
        ))
        return stack
    }

    private func settingsSection() -> NSView {
        let stack = section(title: "系统设置")
        naturalScrollCheckbox.state = .on

        stack.addArrangedSubview(makeButton(title: "打开鼠标选项", action: #selector(openMouseOptions)))
        stack.addArrangedSubview(naturalScrollCheckbox)

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 10
        buttonRow.addArrangedSubview(makeButton(title: "应用推荐设置", action: #selector(applyRecommendedSettings)))
        buttonRow.addArrangedSubview(makeButton(title: "恢复默认", action: #selector(restoreDefaults)))
        stack.addArrangedSubview(buttonRow)

        return stack
    }

    private func buildMouseOptionsWindow() -> NSWindow {
        let root = NSStackView()
        root.orientation = .vertical
        root.spacing = 18
        root.edgeInsets = NSEdgeInsets(top: 22, left: 22, bottom: 22, right: 22)

        let titleRow = NSStackView()
        titleRow.orientation = .horizontal
        titleRow.alignment = .centerY
        titleRow.spacing = 12

        let title = NSTextField(labelWithString: "鼠标选项")
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        let titleSpacer = NSView()
        titleSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleRow.addArrangedSubview(title)
        titleRow.addArrangedSubview(titleSpacer)
        titleRow.addArrangedSubview(makeButton(title: "收起窗口", action: #selector(collapseWindows)))
        root.addArrangedSubview(titleRow)

        mouseTrailCheckbox.target = self
        mouseTrailCheckbox.action = #selector(toggleMouseTrail)
        mouseTrailCheckbox.state = cursorTrailOverlay.isEnabled ? .on : .off
        cursorSkinCheckbox.target = self
        cursorSkinCheckbox.action = #selector(toggleCursorSkin)
        cursorSkinCheckbox.state = cursorSkinOverlay.isEnabled ? .on : .off
        skinSizeSlider.isContinuous = true
        skinSizeSlider.target = self
        skinSizeSlider.action = #selector(skinSizeChanged)
        skinStatus.font = .systemFont(ofSize: 12)
        skinStatus.textColor = .secondaryLabelColor

        root.addArrangedSubview(mouseTrailCheckbox)
        root.addArrangedSubview(cursorSkinCheckbox)
        root.addArrangedSubview(skinUploadRow())
        root.addArrangedSubview(skinPreviewRow())
        root.addArrangedSubview(sliderRow(title: "皮肤大小", slider: skinSizeSlider))
        root.addArrangedSubview(skinStatus)
        root.addArrangedSubview(sliderRow(title: "鼠标灵敏度", slider: mouseSpeedSlider))
        root.addArrangedSubview(sliderRow(title: "滚轮灵敏度", slider: scrollSpeedSlider))

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 10
        buttonRow.addArrangedSubview(makeButton(title: "应用设置", action: #selector(applyRecommendedSettings)))
        buttonRow.addArrangedSubview(makeButton(title: "恢复默认", action: #selector(restoreDefaults)))
        root.addArrangedSubview(buttonRow)

        optionsStatus.font = .systemFont(ofSize: 12)
        optionsStatus.textColor = .secondaryLabelColor
        optionsStatus.lineBreakMode = .byWordWrapping
        optionsStatus.maximumNumberOfLines = 2
        root.addArrangedSubview(optionsStatus)

        let view = NSView()
        view.addSubview(root)
        root.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            root.topAnchor.constraint(equalTo: view.topAnchor),
            root.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor)
        ])

        let optionsWindow = makeFloatingWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 500),
            title: "鼠标选项"
        )
        optionsWindow.center()
        optionsWindow.delegate = self
        optionsWindow.isReleasedWhenClosed = false
        optionsWindow.minSize = NSSize(width: 540, height: 500)
        optionsWindow.contentView = view
        return optionsWindow
    }

    private func makeFloatingWindow(contentRect: NSRect, title: String) -> NSWindow {
        let floatingWindow = NSPanel(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        floatingWindow.canHide = false
        floatingWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        floatingWindow.hidesOnDeactivate = false
        floatingWindow.isFloatingPanel = true
        floatingWindow.isReleasedWhenClosed = false
        floatingWindow.level = .floating
        floatingWindow.title = title
        return floatingWindow
    }

    private func buildCollapsedWindow() -> NSWindow {
        let button = NSButton(title: "展开", target: self, action: #selector(expandWindows))
        button.bezelStyle = .rounded
        button.controlSize = .regular
        button.font = .systemFont(ofSize: 13, weight: .medium)

        let view = NSView(frame: NSRect(x: 0, y: 0, width: 88, height: 38))
        view.addSubview(button)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            button.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            button.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            button.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6)
        ])

        let collapsedPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 88, height: 38),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        collapsedPanel.backgroundColor = .clear
        collapsedPanel.canHide = false
        collapsedPanel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        collapsedPanel.contentView = view
        collapsedPanel.hasShadow = true
        collapsedPanel.hidesOnDeactivate = false
        collapsedPanel.isFloatingPanel = true
        collapsedPanel.isOpaque = false
        collapsedPanel.isReleasedWhenClosed = false
        collapsedPanel.level = .floating
        positionCollapsedWindow(collapsedPanel)
        return collapsedPanel
    }

    private func beginCursorSkinCropWindow() {
        isCursorSkinCropWindowActive = true
        window?.level = .floating
        mouseOptionsWindow?.level = .floating
        collapsedWindow?.level = .floating
    }

    private func endCursorSkinCropWindow() {
        guard isCursorSkinCropWindowActive else {
            return
        }

        isCursorSkinCropWindowActive = false
        window?.level = .floating
        mouseOptionsWindow?.level = .floating
        collapsedWindow?.level = .floating
    }

    private func positionCollapsedWindow(_ collapsedPanel: NSWindow) {
        let visibleFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 320, height: 240)
        let margin: CGFloat = 18
        collapsedPanel.setFrameOrigin(NSPoint(
            x: visibleFrame.maxX - collapsedPanel.frame.width - margin,
            y: visibleFrame.maxY - collapsedPanel.frame.height - margin
        ))
    }

    private func realtimeSection() -> NSView {
        let stack = section(title: "实时增强")
        stack.addArrangedSubview(statusRow(
            title: "事件监听",
            statusLabel: eventTapStatus,
            buttonTitle: "刷新",
            action: #selector(refreshStatusesAction)
        ))
        stack.addArrangedSubview(sliderRow(title: "滚动增益", slider: scrollGainSlider))

        realtimeButton.target = self
        realtimeButton.action = #selector(toggleRealtimeScroll)
        realtimeButton.bezelStyle = .rounded
        stack.addArrangedSubview(realtimeButton)

        return stack
    }

    private func section(title: String) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 10

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        stack.addArrangedSubview(label)
        return stack
    }

    private func skinUploadRow() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 10
        row.alignment = .centerY
        row.addArrangedSubview(makeButton(title: "上传正常", action: #selector(selectNormalCursorSkinImage)))
        row.addArrangedSubview(makeButton(title: "上传加载", action: #selector(selectLoadingCursorSkinImage)))
        row.addArrangedSubview(makeButton(title: "上传忙碌", action: #selector(selectBusyCursorSkinImage)))
        return row
    }

    private func skinPreviewRow() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 14
        row.alignment = .centerY
        row.distribution = .fillEqually

        for role in CursorSkinRole.allCases {
            row.addArrangedSubview(skinPreviewCell(for: role))
        }

        updateSkinPreview()
        return row
    }

    private func skinPreviewCell(for role: CursorSkinRole) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 6
        stack.alignment = .centerX

        let imageView = NSImageView()
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        imageView.layer?.borderColor = NSColor.separatorColor.cgColor
        imageView.layer?.borderWidth = 1
        imageView.layer?.cornerRadius = 6
        imageView.widthAnchor.constraint(equalToConstant: 56).isActive = true
        imageView.heightAnchor.constraint(equalToConstant: 56).isActive = true

        let label = NSTextField(labelWithString: role.title)
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail

        skinPreviewImageViews[role] = imageView
        skinPreviewLabels[role] = label

        stack.addArrangedSubview(imageView)
        stack.addArrangedSubview(label)
        return stack
    }

    private func statusRow(title: String, statusLabel: NSTextField, buttonTitle: String, action: Selector) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 12
        row.alignment = .centerY

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.widthAnchor.constraint(equalToConstant: 88).isActive = true

        statusLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = .secondaryLabelColor

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(label)
        row.addArrangedSubview(statusLabel)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(makeButton(title: buttonTitle, action: action))
        return row
    }

    private func sliderRow(title: String, slider: NSSlider) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 12
        row.alignment = .centerY

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.widthAnchor.constraint(equalToConstant: 88).isActive = true

        slider.controlSize = .small
        slider.widthAnchor.constraint(greaterThanOrEqualToConstant: 300).isActive = true
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(label)
        row.addArrangedSubview(slider)
        return row
    }

    private func makeButton(title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    @objc private func requestAccessibility() {
        requestPermissionPane(.accessibility, forceOpen: true)
        refreshStatuses()
        beginPermissionPolling()
        showDetail("请打开辅助功能开关。检测到授权后，当前进程会立即刷新。")
    }

    @objc private func requestInputMonitoring() {
        requestPermissionPane(.inputMonitoring, forceOpen: true)
        refreshStatuses()
        beginPermissionPolling()
        showDetail("请打开输入监控开关。检测到授权后，当前进程会立即刷新。")
    }

    @objc private func openMouseOptions() {
        if mouseOptionsWindow == nil {
            mouseOptionsWindow = buildMouseOptionsWindow()
        }

        mouseTrailCheckbox.state = cursorTrailOverlay.isEnabled ? .on : .off
        cursorSkinCheckbox.state = cursorSkinOverlay.isEnabled ? .on : .off
        updateSkinStatus()
        mouseOptionsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func collapseWindows() {
        if collapsedWindow == nil {
            collapsedWindow = buildCollapsedWindow()
        }

        window.orderOut(nil)
        mouseOptionsWindow?.orderOut(nil)
        if let collapsedWindow {
            positionCollapsedWindow(collapsedWindow)
            collapsedWindow.orderFrontRegardless()
        }
    }

    @objc private func expandWindows() {
        collapsedWindow?.orderOut(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func skinSummary() -> String {
        CursorSkinRole.allCases.map { role in
            "\(role.title)\(cursorSkinOverlay.hasImage(for: role) ? "已设置" : "未设置")"
        }.joined(separator: "  ")
    }

    private func updateSkinStatus(prefix: String? = nil) {
        let size = Int(skinSizeSlider.doubleValue)
        if let prefix {
            skinStatus.stringValue = "\(prefix)，\(skinSummary())，大小 \(size)"
        } else {
            skinStatus.stringValue = "\(skinSummary())，大小 \(size)"
        }
        updateSkinPreview()
    }

    private func updateSkinPreview() {
        for role in CursorSkinRole.allCases {
            let roleImage = cursorSkinOverlay.cursorImage(for: role)
            let isCurrent = cursorSkinOverlay.isEnabled && cursorSkinOverlay.currentSkinRole == role
            let hasImage = roleImage != nil

            skinPreviewImageViews[role]?.image = roleImage
            skinPreviewImageViews[role]?.alphaValue = hasImage ? 1.0 : 0.38
            skinPreviewImageViews[role]?.layer?.borderColor = isCurrent ? NSColor.controlAccentColor.cgColor : NSColor.separatorColor.cgColor
            skinPreviewImageViews[role]?.layer?.borderWidth = isCurrent ? 2 : 1

            guard let label = skinPreviewLabels[role] else {
                continue
            }

            if isCurrent {
                label.stringValue = "\(role.title)（当前）"
                label.textColor = .controlAccentColor
            } else if hasImage {
                label.stringValue = role.title
                label.textColor = .labelColor
            } else {
                label.stringValue = "\(role.title)（未设置）"
                label.textColor = .secondaryLabelColor
            }
        }
    }

    private func syncCursorTrailStyle() {
        if cursorSkinOverlay.isEnabled, let image = cursorSkinOverlay.currentCursorImage {
            cursorTrailOverlay.setCustomCursorImage(image, displaySize: cursorSkinOverlay.displaySize)
        } else {
            cursorTrailOverlay.setCustomCursorImage(nil, displaySize: CGFloat(skinSizeSlider.doubleValue))
        }
    }

    @objc private func toggleMouseTrail() {
        if mouseTrailCheckbox.state == .on {
            syncCursorTrailStyle()
            cursorTrailOverlay.start()
            showDetail("鼠标残影已开启。")
            showOptionsDetail("鼠标残影已开启。")
        } else {
            cursorTrailOverlay.stop()
            showDetail("鼠标残影已关闭。")
            showOptionsDetail("鼠标残影已关闭。")
        }
    }

    @objc private func selectCursorSkinImage() {
        selectCursorSkinImage(for: .normal)
    }

    @objc private func selectNormalCursorSkinImage() {
        selectCursorSkinImage(for: .normal)
    }

    @objc private func selectLoadingCursorSkinImage() {
        selectCursorSkinImage(for: .loading)
    }

    @objc private func selectBusyCursorSkinImage() {
        selectCursorSkinImage(for: .busy)
    }

    private func selectCursorSkinImage(for role: CursorSkinRole) {
        cursorSkinUploadID += 1
        let uploadID = cursorSkinUploadID
        let shouldResumeSkinAfterUpload = cursorSkinOverlay.isEnabled
        if shouldResumeSkinAfterUpload {
            cursorSkinOverlay.pauseForModal()
            cursorSkinCheckbox.state = .on
            updateSkinStatus(prefix: "正在选择\(role.title)皮肤")
        }

        let panel = NSOpenPanel()
        panel.title = "选择\(role.title)鼠标皮肤图片"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]

        guard panel.runModal() == .OK else {
            resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
            return
        }

        guard let url = panel.url, let image = NSImage(contentsOf: url) else {
            resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
            showDetail("无法读取这张图片，请换一张 PNG 或 JPG。")
            showOptionsDetail("无法读取图片。")
            return
        }

        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
            showDetail("无法读取这张图片，请换一张 PNG 或 JPG。")
            showOptionsDetail("无法读取图片。")
            return
        }

        updateSkinStatus(prefix: "正在准备\(role.title)皮肤剪裁窗口")
        showOptionsDetail("正在准备\(role.title)皮肤剪裁窗口...")

        CursorSkinCropController.makeAsync(from: cgImage, applyHandler: { [weak self] croppedImage in
            guard let self else {
                return
            }

            cursorSkinUploadID += 1
            cursorSkinCropController = nil
            endCursorSkinCropWindow()
            applyCursorSkin(croppedImage, for: role)
        }, cancelHandler: { [weak self] in
            guard let self else {
                return
            }

            cursorSkinUploadID += 1
            cursorSkinCropController = nil
            endCursorSkinCropWindow()
            resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
        }) { [weak self] cropController in
            guard let self, uploadID == cursorSkinUploadID else {
                return
            }

            cursorSkinCropController = cropController
            beginCursorSkinCropWindow()
            cropController.show()
            skinStatus.stringValue = "请在剪裁窗口点击应用\(role.title)皮肤"
            showOptionsDetail("请在剪裁窗口点击应用\(role.title)皮肤。")
        }
    }

    private func resumeCursorSkinAfterUploadIfNeeded(_ shouldResume: Bool) {
        guard shouldResume, cursorSkinOverlay.hasImage else {
            updateSkinStatus()
            return
        }

        cursorSkinOverlay.resumeAfterModal()
        cursorSkinCheckbox.state = .on
        updateSkinStatus(prefix: "已恢复原皮肤")
        showOptionsDetail("已恢复原皮肤。")
    }

    @objc private func toggleCursorSkin() {
        if cursorSkinCheckbox.state == .on {
            guard cursorSkinOverlay.hasImage else {
                cursorSkinCheckbox.state = .off
                showDetail("请先上传并剪裁一张正常鼠标皮肤图片。")
                showOptionsDetail("请先上传正常皮肤。")
                selectCursorSkinImage()
                return
            }

            do {
                try cursorSkinOverlay.start()
                syncCursorTrailStyle()
                showDetail("鼠标皮肤已开启。")
                showOptionsDetail("鼠标皮肤已开启。")
            } catch {
                cursorSkinCheckbox.state = .off
                syncCursorTrailStyle()
                showDetail("开启鼠标皮肤失败：\(error.localizedDescription)")
                showOptionsDetail("开启失败：\(error.localizedDescription)")
            }
        } else {
            cursorSkinOverlay.stop()
            syncCursorTrailStyle()
            showDetail("鼠标皮肤已关闭。")
            showOptionsDetail("鼠标皮肤已关闭。")
        }
    }

    @objc private func skinSizeChanged() {
        cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
        syncCursorTrailStyle()
        updateSkinStatus()
    }

    private func applyCursorSkin(_ image: NSImage, for role: CursorSkinRole) {
        cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
        cursorSkinOverlay.setImage(image, for: role)

        guard role == .normal || cursorSkinOverlay.hasImage else {
            cursorSkinCheckbox.state = .off
            syncCursorTrailStyle()
            updateSkinStatus(prefix: "已保存\(role.title)皮肤，请再上传正常皮肤")
            showDetail("已保存\(role.title)皮肤；开启前还需要上传正常皮肤。")
            showOptionsDetail("请再上传正常皮肤。")
            return
        }

        cursorSkinCheckbox.state = .on
        updateSkinStatus(prefix: "已应用\(role.title)皮肤")

        do {
            try cursorSkinOverlay.start()
            syncCursorTrailStyle()
            showDetail("\(role.title)鼠标皮肤已应用。")
            showOptionsDetail("\(role.title)鼠标皮肤已应用。")
        } catch {
            cursorSkinCheckbox.state = .off
            syncCursorTrailStyle()
            showDetail("应用\(role.title)鼠标皮肤失败：\(error.localizedDescription)")
            showOptionsDetail("应用失败：\(error.localizedDescription)")
        }
    }

    @objc private func applyRecommendedSettings() {
        do {
            try settingsManager.apply(
                mouseSpeed: mouseSpeedSlider.doubleValue,
                scrollSpeed: scrollSpeedSlider.doubleValue,
                naturalScroll: naturalScrollCheckbox.state == .on
            )
            applyLiveSensitivityAfterUserChange()
            showDetail("已应用设置，鼠标灵敏度和滚轮灵敏度已在当前会话实时生效。")
            showOptionsDetail("已实时应用鼠标灵敏度和滚轮灵敏度。")
        } catch {
            showDetail("应用失败：\(error.localizedDescription)")
            showOptionsDetail("应用失败：\(error.localizedDescription)")
        }
    }

    @objc private func restoreDefaults() {
        do {
            cursorTrailOverlay.stop()
            cursorSkinOverlay.stop()
            syncCursorTrailStyle()
            eventOptimizer.stop()
            pendingRealtimeStart = false
            scrollBoostEnabled = false
            mouseTrailCheckbox.state = .off
            cursorSkinCheckbox.state = .off
            updateSkinStatus()
            try settingsManager.restoreDefaults()
            showDetail("已关闭鼠标残影，并把当前会话的灵敏度恢复到默认档位。")
            showOptionsDetail("已关闭鼠标残影并恢复默认灵敏度。")
        } catch {
            showDetail("恢复失败：\(error.localizedDescription)")
            showOptionsDetail("恢复失败：\(error.localizedDescription)")
        }
    }

    @objc private func toggleRealtimeScroll() {
        if scrollBoostEnabled {
            scrollBoostEnabled = false
            updateRealtimeGainsFromSliders()
            stopRealtimeOptimizerIfNoLiveChanges()
            showDetail("已停止实时滚动增强。")
        } else {
            scrollBoostEnabled = true
            applyLiveSensitivityAfterUserChange()
        }

        refreshStatuses()
    }

    @objc private func refreshStatusesAction() {
        refreshStatuses()
    }

    private func refreshStatuses() {
        setStatus(accessibilityStatus, ok: PermissionCenter.hasAccessibility)
        setStatus(inputMonitoringStatus, ok: PermissionCenter.hasInputMonitoring)
        eventTapStatus.stringValue = eventOptimizer.isRunning ? "运行中" : "未启动"
        eventTapStatus.textColor = eventOptimizer.isRunning ? .systemGreen : .secondaryLabelColor
        realtimeButton.title = scrollBoostEnabled ? "停止滚动增强" : "启动滚动增强"
    }

    @objc private func liveSensitivityChanged() {
        updateRealtimeGainsFromSliders()

        if shouldRunRealtimeOptimizer {
            applyLiveSensitivityAfterUserChange()
        } else {
            stopRealtimeOptimizerIfNoLiveChanges()
            showOptionsDetail("灵敏度已回到默认实时倍率。")
        }
    }

    private func requestMissingPermissionsForRealtimeScroll() {
        if !PermissionCenter.hasAccessibility {
            requestPermissionPane(.accessibility, forceOpen: true)
            return
        }

        if !PermissionCenter.hasInputMonitoring {
            requestPermissionPane(.inputMonitoring, forceOpen: true)
        }
    }

    private func startAutomaticPermissionGuideIfNeeded() {
        guard !PermissionCenter.hasAccessibility || !PermissionCenter.hasInputMonitoring else {
            return
        }

        automaticPermissionGuideEnabled = true
        beginPermissionPolling()
        requestNextMissingPermissionPane()
        showDetail("已打开缺失权限页面。应用只会检测授权状态，不会一直重复请求权限。")
    }

    private func requestNextMissingPermissionPane() {
        if !PermissionCenter.hasAccessibility {
            requestPermissionPane(.accessibility)
            return
        }

        if !PermissionCenter.hasInputMonitoring {
            requestPermissionPane(.inputMonitoring)
        }
    }

    private func requestPermissionPane(_ pane: PermissionPane, forceOpen: Bool = false) {
        guard forceOpen || lastOpenedPermissionPane != pane else {
            return
        }

        if pane == .accessibility {
            _ = PermissionCenter.requestAccessibility()
        } else {
            _ = PermissionCenter.requestInputMonitoring()
        }

        lastOpenedPermissionPane = pane
        if pane == .accessibility {
            PermissionCenter.openAccessibilityPane()
        } else {
            PermissionCenter.openInputMonitoringPane()
        }
    }

    private func beginPermissionPolling() {
        permissionPollDeadline = Date().addingTimeInterval(90)
        if permissionPollTimer != nil {
            return
        }

        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.pollPermissionsAndApplyPendingActions()
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionPollTimer = timer
    }

    private func stopPermissionPolling() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
        permissionPollDeadline = nil
    }

    private func pollPermissionsAndApplyPendingActions() {
        let wasPolling = permissionPollTimer != nil
        refreshStatuses()

        if PermissionCenter.hasAccessibility, PermissionCenter.hasInputMonitoring {
            stopPermissionPolling()
            automaticPermissionGuideEnabled = false
            lastOpenedPermissionPane = nil
            if pendingRealtimeStart {
                startRealtimeScroll()
            } else if wasPolling {
                showDetail("权限已在当前进程生效。")
            }
            return
        }

        if automaticPermissionGuideEnabled {
            requestNextMissingPermissionPane()
        }

        if let deadline = permissionPollDeadline, Date() > deadline {
            stopPermissionPolling()
            automaticPermissionGuideEnabled = false
            showDetail("还没有检测到完整权限。请确认两个开关都已打开，必要时关闭再打开一次。")
        }
    }

    private func startRealtimeScroll() {
        pendingRealtimeStart = false
        updateRealtimeGainsFromSliders()
        guard shouldRunRealtimeOptimizer else {
            stopRealtimeOptimizerIfNoLiveChanges()
            return
        }

        do {
            try eventOptimizer.start()
            showDetail("实时增强已启动，鼠标灵敏度当前进程已生效。")
        } catch {
            showDetail("启动失败：\(error.localizedDescription)")
        }
        refreshStatuses()
    }

    private var mouseSensitivityGain: Double {
        max(0.20, mouseSpeedSlider.doubleValue / defaultMouseSpeed)
    }

    private var scrollSensitivityGain: Double {
        max(0.20, scrollSpeedSlider.doubleValue / defaultScrollSpeed)
    }

    private var shouldRunRealtimeOptimizer: Bool {
        abs(mouseSensitivityGain - 1.0) > 0.01 || abs(scrollSensitivityGain - 1.0) > 0.01 || scrollBoostEnabled
    }

    private func updateRealtimeGainsFromSliders() {
        eventOptimizer.mouseGain = mouseSensitivityGain
        let boost = scrollBoostEnabled ? scrollGainSlider.doubleValue : 1.0
        eventOptimizer.scrollGain = scrollSensitivityGain * boost
    }

    private func applyLiveSensitivityAfterUserChange() {
        updateRealtimeGainsFromSliders()

        guard shouldRunRealtimeOptimizer else {
            stopRealtimeOptimizerIfNoLiveChanges()
            return
        }

        guard PermissionCenter.hasAccessibility, PermissionCenter.hasInputMonitoring else {
            pendingRealtimeStart = true
            if permissionPollTimer == nil {
                requestMissingPermissionsForRealtimeScroll()
            }
            beginPermissionPolling()
            showDetail("请打开所需权限开关。授权后鼠标灵敏度会在当前进程里自动生效。")
            showOptionsDetail("等待权限中，授权后灵敏度会自动生效。")
            refreshStatuses()
            return
        }

        do {
            try eventOptimizer.start()
            showOptionsDetail("实时灵敏度已更新。")
        } catch {
            showDetail("启动实时灵敏度失败：\(error.localizedDescription)")
            showOptionsDetail("启动失败：\(error.localizedDescription)")
        }
        refreshStatuses()
    }

    private func stopRealtimeOptimizerIfNoLiveChanges() {
        guard !shouldRunRealtimeOptimizer else {
            return
        }

        eventOptimizer.stop()
        pendingRealtimeStart = false
        refreshStatuses()
    }

    private func setStatus(_ label: NSTextField, ok: Bool) {
        label.stringValue = ok ? "已授权" : "未授权"
        label.textColor = ok ? .systemGreen : .systemOrange
    }

    private func showDetail(_ message: String) {
        detailStatus.stringValue = message
    }

    private func showOptionsDetail(_ message: String) {
        optionsStatus.stringValue = message
    }
}

private enum PermissionPane {
    case accessibility
    case inputMonitoring
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
