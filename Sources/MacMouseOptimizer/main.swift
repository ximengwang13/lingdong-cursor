import AppKit
import ApplicationServices
import CoreGraphics
import CoreImage
import Darwin
import Foundation
import MacMouseOptimizerCore
import ObjectiveC
import QuartzCore
import UniformTypeIdentifiers

private let appName = "灵动光标"
private let defaultMouseSpeed = 2.50
private let defaultScrollSpeed = 0.80
private let defaultCursorSkinSize = 42.0
private let cropWindowLevel = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
private let cursorSkinWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)) + 1)
private let cursorSkinRefreshInterval: TimeInterval = 1.0 / 60.0
private let cursorSkinRoleRefreshInterval: TimeInterval = 1.0 / 20.0
private let cursorSkinMaskSyncInterval: TimeInterval = 1.0 / 10.0
private let cursorSkinDeferredRefreshDelays: [TimeInterval] = [0.0, 1.0 / 60.0, 1.0 / 30.0, 1.0 / 15.0, 0.12]
private let cursorSkinSuppressionDepth = 64
private let cursorSkinSuppressionRecoveryDepth = 72
private let cursorSkinSuppressionMaximumDepth = 512
private let buttonMinimumWidthConstraintIdentifier = "MacMouseOptimizer.buttonMinimumWidth"
private let transparentBitmapInfo = CGBitmapInfo(
    rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
)

private enum ButtonEmphasis {
    case primary
    case secondary
    case danger
}

private enum AppTheme {
    static let cardCornerRadius: CGFloat = 8
    static let compactCornerRadius: CGFloat = 6
    static let rootInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
    static let sectionInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
    static let rowInsets = NSEdgeInsets(top: 9, left: 10, bottom: 9, right: 10)
    static let labelColumnWidth: CGFloat = 112
    static let valueColumnWidth: CGFloat = 70
    static let rowMinimumHeight: CGFloat = 44
    static let mainWindowSize = NSSize(width: 700, height: 660)
    static let optionsWindowSize = NSSize(width: 760, height: 780)

    static var cardBackgroundColor: NSColor {
        NSColor.controlBackgroundColor.withAlphaComponent(0.72)
    }

    static var raisedBackgroundColor: NSColor {
        NSColor.windowBackgroundColor.withAlphaComponent(0.86)
    }

    static var subtleBackgroundColor: NSColor {
        NSColor.controlBackgroundColor.withAlphaComponent(0.54)
    }

    static var messageBackgroundColor: NSColor {
        NSColor.controlAccentColor.withAlphaComponent(0.08)
    }

    static var borderColor: NSColor {
        NSColor.separatorColor.withAlphaComponent(0.34)
    }

    static var accentBackgroundColor: NSColor {
        NSColor.controlAccentColor.withAlphaComponent(0.14)
    }

    static var rowBackgroundColor: NSColor {
        NSColor.windowBackgroundColor.withAlphaComponent(0.46)
    }

    static var buttonTitleColor: NSColor {
        .labelColor
    }

    static func tintColor(for emphasis: ButtonEmphasis) -> NSColor {
        switch emphasis {
        case .primary:
            return .controlAccentColor
        case .secondary:
            return .labelColor
        case .danger:
            return .systemRed
        }
    }

    static func configureWindow(_ window: NSWindow) {
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.isOpaque = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
    }

    static func contentView(containing root: NSView) -> NSView {
        let visualEffectView = NSVisualEffectView()
        visualEffectView.blendingMode = .withinWindow
        visualEffectView.material = .windowBackground
        visualEffectView.state = .active
        visualEffectView.addSubview(root)
        root.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor),
            root.topAnchor.constraint(equalTo: visualEffectView.topAnchor),
            root.bottomAnchor.constraint(equalTo: visualEffectView.bottomAnchor)
        ])
        return visualEffectView
    }

    static func styleCard(
        _ view: NSView,
        backgroundColor: NSColor = cardBackgroundColor,
        borderColor: NSColor = borderColor,
        cornerRadius: CGFloat = cardCornerRadius,
        borderWidth: CGFloat = 1
    ) {
        view.wantsLayer = true
        view.layer?.backgroundColor = backgroundColor.cgColor
        view.layer?.borderColor = borderColor.cgColor
        view.layer?.borderWidth = borderWidth
        view.layer?.cornerCurve = .continuous
        view.layer?.cornerRadius = cornerRadius
        view.layer?.masksToBounds = true
    }

    static func styleControlRow(_ row: NSStackView) {
        row.alignment = .centerY
        row.distribution = .fill
        row.spacing = 10
        row.edgeInsets = rowInsets
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: rowMinimumHeight).isActive = true
        styleCard(
            row,
            backgroundColor: rowBackgroundColor,
            borderColor: NSColor.separatorColor.withAlphaComponent(0.18),
            cornerRadius: compactCornerRadius,
            borderWidth: 0.5
        )
    }

    static func stylePill(_ label: NSTextField, foregroundColor: NSColor, backgroundColor: NSColor) {
        label.alignment = .center
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = foregroundColor
        label.wantsLayer = true
        label.layer?.backgroundColor = backgroundColor.cgColor
        label.layer?.borderColor = foregroundColor.withAlphaComponent(0.22).cgColor
        label.layer?.borderWidth = 1
        label.layer?.cornerCurve = .continuous
        label.layer?.cornerRadius = 8
        label.layer?.masksToBounds = true
    }
}

private func readableButtonTitle(
    _ title: String,
    font: NSFont,
    foregroundColor: NSColor = AppTheme.buttonTitleColor
) -> NSAttributedString {
    NSAttributedString(
        string: title,
        attributes: [
            .font: font,
            .foregroundColor: foregroundColor
        ]
    )
}

private func configureButton(
    _ button: NSButton,
    title: String,
    symbolName: String? = nil,
    emphasis: ButtonEmphasis = .secondary
) {
    let font = NSFont.systemFont(ofSize: 13, weight: .medium)
    let tintColor = AppTheme.tintColor(for: emphasis)
    button.title = title
    button.bezelStyle = .rounded
    button.controlSize = .regular
    button.font = font
    button.attributedTitle = readableButtonTitle(title, font: font, foregroundColor: tintColor)
    button.contentTintColor = tintColor
    button.bezelColor = emphasis == .secondary ? nil : tintColor.withAlphaComponent(0.14)
    button.image = symbolName.flatMap {
        NSImage(systemSymbolName: $0, accessibilityDescription: title)
    }
    button.imagePosition = symbolName == nil ? .noImage : .imageLeading
    button.imageScaling = .scaleProportionallyDown
    button.setContentCompressionResistancePriority(.required, for: .horizontal)
    button.setContentHuggingPriority(.defaultHigh, for: .horizontal)

    let textWidth = ceil((title as NSString).size(withAttributes: [.font: font]).width)
    let minimumWidth = max(72, textWidth + (symbolName == nil ? 30 : 54))
    for constraint in button.constraints where constraint.identifier == buttonMinimumWidthConstraintIdentifier {
        button.removeConstraint(constraint)
    }
    let widthConstraint = button.widthAnchor.constraint(greaterThanOrEqualToConstant: minimumWidth)
    widthConstraint.identifier = buttonMinimumWidthConstraintIdentifier
    widthConstraint.isActive = true
}

private func horizontalInsets(_ insets: NSEdgeInsets) -> CGFloat {
    insets.left + insets.right
}

private func addFullWidthArrangedSubview(
    _ view: NSView,
    to stack: NSStackView,
    horizontalInsets: CGFloat
) {
    view.translatesAutoresizingMaskIntoConstraints = false
    stack.addArrangedSubview(view)
    let widthConstraint = view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -horizontalInsets)
    widthConstraint.priority = .init(999)
    widthConstraint.isActive = true
}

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

private enum SystemCursorVisibility {
    private typealias CursorVisibilityGetter = @convention(c) () -> boolean_t
    private static let getter: CursorVisibilityGetter? = {
        guard let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY),
              let symbol = dlsym(handle, "CGCursorIsVisible") else {
            return nil
        }

        return unsafeBitCast(symbol, to: CursorVisibilityGetter.self)
    }()

    static func isVisible() -> Bool? {
        guard let getter else {
            return nil
        }

        return getter() != 0
    }
}

private enum TransparentSystemCursor {
    fileprivate static let image = transparentImage(side: 32)
    private static let cursor = NSCursor(
        image: image,
        hotSpot: .zero
    )

    static func apply() {
        cursor.set()
    }

    private static func transparentImage(side: Int) -> NSImage {
        let bytesPerRow = side * 4
        let buffer = TransparentImageBuffer(
            pixels: [UInt8](repeating: 0, count: side * bytesPerRow),
            width: side,
            height: side,
            bytesPerRow: bytesPerRow
        )
        let size = NSSize(width: side, height: side)

        guard let cgImage = TransparentImageRenderer.makeImage(from: buffer) else {
            return NSImage(size: size)
        }

        return NSImage(cgImage: cgImage, size: size)
    }
}

private enum PrivateSystemCursorSuppression {
    private typealias MainConnectionGetter = @convention(c) () -> Int32
    private typealias CursorVisibilitySetter = @convention(c) (Int32) -> Int32

    private static let frameworkHandle: UnsafeMutableRawPointer? = {
        dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY)
            ?? dlopen("/System/Library/Frameworks/ApplicationServices.framework/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY)
    }()

    private static let mainConnectionGetter: MainConnectionGetter? = symbol(
        "CGSMainConnectionID",
        as: MainConnectionGetter.self
    )
    private static let hideCursor: CursorVisibilitySetter? = symbol(
        "CGSHideCursor",
        as: CursorVisibilitySetter.self
    )
    private static let showCursor: CursorVisibilitySetter? = symbol(
        "CGSShowCursor",
        as: CursorVisibilitySetter.self
    )

    static func hide() -> Bool {
        guard let mainConnectionGetter, let hideCursor else {
            return false
        }

        return hideCursor(mainConnectionGetter()) == 0
    }

    static func show() -> Bool {
        guard let mainConnectionGetter, let showCursor else {
            return false
        }

        return showCursor(mainConnectionGetter()) == 0
    }

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let frameworkHandle, let symbol = dlsym(frameworkHandle, name) else {
            return nil
        }

        return unsafeBitCast(symbol, to: type)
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
    enum Detection {
        case role(CursorSkinRole)
        case normal
        case ownTransparentMask
    }

    private static let transparentMaskSignature = CursorImageSignature(image: TransparentSystemCursor.image)
    private static let loadingSignatures = signatures(from: [
        "busyButClickableCursor",
        "javaBusyButClickableCursor"
    ])
    private static let busySignatures = signatures(from: [
        "operationNotAllowedCursor"
    ])

    static func detect() -> Detection {
        let currentCursor = NSCursor.currentSystem ?? NSCursor.current
        guard let signature = CursorImageSignature(image: currentCursor.image) else {
            return .normal
        }

        if let transparentMaskSignature, signature == transparentMaskSignature {
            return .ownTransparentMask
        }

        if loadingSignatures.contains(signature) {
            return .role(.loading)
        }

        if busySignatures.contains(signature) {
            return .role(.busy)
        }

        return .normal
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
    var initialOpacity: Double = AppSettingsArchive.defaultTrailInitialOpacity
    var fadeRate: Double = AppSettingsArchive.defaultTrailFadeRate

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
        let startOpacity = Float(clampedInitialOpacity() * (0.64 + normalizedSpeed * 0.36))
        let startScale = CGFloat(1.00 + normalizedSpeed * 0.06)
        let endScale = CGFloat(0.92)
        let resolvedAnimationDuration = max(0.10, animationDuration / max(fadeRate, 0.10))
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
        group.duration = resolvedAnimationDuration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = false
        group.fillMode = .forwards
        cursorLayer.add(group, forKey: "trailFade")

        if let blurredLayer = cursorLayer.sublayers?.first, let sharpLayer = cursorLayer.sublayers?.last {
            let sharpFade = CAKeyframeAnimation(keyPath: "opacity")
            sharpFade.values = [1.0, 0.48, 0.0]
            sharpFade.keyTimes = [0.0, 0.36, 1.0]
            sharpFade.duration = resolvedAnimationDuration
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
            blurFade.duration = resolvedAnimationDuration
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

    private func clampedInitialOpacity() -> Double {
        min(max(initialOpacity, 0.05), 1.0)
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

    func setOpacitySettings(initialOpacity: Double, fadeRate: Double) {
        trailView.initialOpacity = initialOpacity
        trailView.fadeRate = fadeRate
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

final class CursorSmokeView: NSView {
    var screenFrame: NSRect = .zero

    private let maxLayers = 32
    private let animationDuration: CFTimeInterval = 0.72
    private var smokeLayers: [CALayer] = []
    private var nextLayerIndex = 0
    private var smokeImage: CGImage?
    private var cursorDisplaySize: CGFloat = 42
    private var emitterPoint = CursorSmokeEmitterPoint(x: 0.5, y: 0.5)
    private var renderingStyle: CursorSmokeRenderingStyle = .standard
    var initialOpacity: Double = AppSettingsArchive.defaultSmokeInitialOpacity
    var fadeRate: Double = AppSettingsArchive.defaultSmokeFadeRate

    override var isOpaque: Bool {
        false
    }

    func setSmokeImage(_ image: NSImage?) {
        guard let image else {
            smokeImage = nil
            clear()
            return
        }

        var proposedRect = NSRect(origin: .zero, size: image.size)
        smokeImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
    }

    func setCursorDisplaySize(_ displaySize: CGFloat) {
        cursorDisplaySize = max(1, displaySize.rounded(.toNearestOrAwayFromZero))
    }

    func setEmitterPoint(_ point: CursorSmokeEmitterPoint) {
        emitterPoint = CursorSmokeEmitterPoint(
            x: min(max(point.x, 0), 1),
            y: min(max(point.y, 0), 1)
        )
    }

    func setRenderingStyle(_ style: CursorSmokeRenderingStyle) {
        renderingStyle = style
    }

    func prepareForDisplay() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = false

        guard smokeLayers.isEmpty else {
            return
        }

        smokeLayers = (0..<maxLayers).map { _ in
            let smokeLayer = CALayer()
            smokeLayer.opacity = 0
            smokeLayer.contentsGravity = .resizeAspect
            smokeLayer.isOpaque = false
            smokeLayer.masksToBounds = false
            smokeLayer.shouldRasterize = true
            smokeLayer.rasterizationScale = NSScreen.main?.backingScaleFactor ?? 2
            smokeLayer.anchorPoint = CursorSmokeImageAnchor.emitterStartAnchorPoint
            smokeLayer.actions = [
                "anchorPoint": NSNull(),
                "bounds": NSNull(),
                "contents": NSNull(),
                "opacity": NSNull(),
                "position": NSNull(),
                "transform": NSNull()
            ]
            layer?.addSublayer(smokeLayer)
            return smokeLayer
        }
    }

    func emitSmoke(at screenPoint: CGPoint, movement: CGVector, speed: CGFloat) {
        prepareForDisplay()
        guard let smokeImage, !smokeLayers.isEmpty else {
            return
        }

        let normalizedSpeed = min(max(speed / 1100.0, 0), 1)
        let particleSize = smokeParticleSize(for: smokeImage, speed: normalizedSpeed)
        let emitterOffset = CGPoint(
            x: CGFloat(emitterPoint.x) * cursorDisplaySize,
            y: -CGFloat(emitterPoint.y) * cursorDisplaySize
        )
        let startPoint = CGPoint(
            x: screenPoint.x - screenFrame.origin.x + emitterOffset.x,
            y: screenPoint.y - screenFrame.origin.y + emitterOffset.y
        )
        let movementLength = max(sqrt(movement.dx * movement.dx + movement.dy * movement.dy), 0.001)
        let driftDistance = CGFloat(18 + normalizedSpeed * 30)
        let direction = CGVector(
            dx: movement.dx / movementLength,
            dy: movement.dy / movementLength
        )
        let particleMotion = smokeParticleMotion(
            from: startPoint,
            direction: direction,
            driftDistance: driftDistance,
            speed: normalizedSpeed
        )
        let startOpacity = Float(min(max(initialOpacity * (0.78 + normalizedSpeed * 0.18), 0.05), 1.0))

        let smokeLayer = smokeLayers[nextLayerIndex]
        nextLayerIndex = (nextLayerIndex + 1) % smokeLayers.count
        smokeLayer.removeAllAnimations()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        smokeLayer.contents = smokeImage
        smokeLayer.anchorPoint = CursorSmokeImageAnchor.emitterStartAnchorPoint
        smokeLayer.bounds = CGRect(origin: .zero, size: particleSize)
        smokeLayer.position = startPoint
        smokeLayer.opacity = 0
        smokeLayer.transform = CATransform3DMakeScale(particleMotion.endScale, particleMotion.endScale, 1)
        CATransaction.commit()

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = startOpacity
        fade.toValue = 0

        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = startPoint
        move.toValue = particleMotion.endPoint

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = particleMotion.startScale
        scale.toValue = particleMotion.endScale

        let rotation = CABasicAnimation(keyPath: "transform.rotation.z")
        rotation.fromValue = particleMotion.rotationFrom
        rotation.toValue = particleMotion.rotationTo

        let group = CAAnimationGroup()
        group.animations = [fade, move, scale, rotation]
        group.duration = animationDuration / max(fadeRate, 0.10)
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = false
        group.fillMode = .forwards
        smokeLayer.add(group, forKey: "smokeFade")
    }

    func clear() {
        smokeLayers.forEach { smokeLayer in
            smokeLayer.removeAllAnimations()
            smokeLayer.opacity = 0
            smokeLayer.contents = nil
        }
        nextLayerIndex = 0
    }

    private func smokeParticleSize(for image: CGImage, speed: CGFloat) -> CGSize {
        let maxSide = max(CGFloat(image.width), CGFloat(image.height), 1)
        let widthRatio = CGFloat(image.width) / maxSide
        let heightRatio = CGFloat(image.height) / maxSide
        let side: CGFloat
        switch renderingStyle {
        case .standard:
            side = min(max(cursorDisplaySize * (0.78 + speed * 0.20), 18), 88)
        case .rocketExhaust:
            side = min(max(cursorDisplaySize * (0.62 + speed * 0.16), 16), 76)
        }
        return CGSize(width: side * widthRatio, height: side * heightRatio)
    }

    private func smokeParticleMotion(
        from startPoint: CGPoint,
        direction: CGVector,
        driftDistance: CGFloat,
        speed: CGFloat
    ) -> (
        endPoint: CGPoint,
        startScale: CGFloat,
        endScale: CGFloat,
        rotationFrom: CGFloat,
        rotationTo: CGFloat
    ) {
        switch renderingStyle {
        case .standard:
            return (
                endPoint: CGPoint(
                    x: startPoint.x - direction.dx * driftDistance + CGFloat.random(in: -7...7),
                    y: startPoint.y - direction.dy * driftDistance + CGFloat.random(in: -4...10)
                ),
                startScale: CGFloat(0.46 + speed * 0.14),
                endScale: CGFloat(1.34 + speed * 0.34),
                rotationFrom: CGFloat.random(in: -0.20...0.20),
                rotationTo: CGFloat.random(in: -0.42...0.42)
            )
        case .rocketExhaust:
            let downwardFall = CGFloat(18 + speed * 20)
            let upwardMotionStretch = max(direction.dy, 0) * driftDistance * 0.45
            return (
                endPoint: CGPoint(
                    x: startPoint.x - direction.dx * driftDistance * 0.72 + CGFloat.random(in: -4...4),
                    y: startPoint.y - downwardFall - upwardMotionStretch + CGFloat.random(in: -3...6)
                ),
                startScale: CGFloat(0.62 + speed * 0.08),
                endScale: CGFloat(1.12 + speed * 0.22),
                rotationFrom: CGFloat.random(in: -0.06...0.06),
                rotationTo: CGFloat.random(in: -0.14...0.14)
            )
        }
    }
}

final class CursorSmokeOverlay {
    private let smokeView = CursorSmokeView()
    private let idleEmissionInterval: TimeInterval = 0.14
    private var window: NSWindow?
    private var timer: Timer?
    private var lastPoint: CGPoint?
    private var lastSampleTime: TimeInterval?
    private var lastIdleEmissionTime: TimeInterval?
    private var screenObserver: NSObjectProtocol?
    private var presetSmokeImage: NSImage?
    private var presetEmitterPoint: CursorSmokeEmitterPoint?
    private var presetRenderingStyle: CursorSmokeRenderingStyle?

    var cursorDisplaySize: CGFloat = 42 {
        didSet {
            smokeView.setCursorDisplaySize(cursorDisplaySize)
        }
    }
    var cursorHotSpot: CGPoint = .zero

    var emitsWhenIdle = true

    var isEnabled: Bool {
        timer != nil
    }

    var hasConfiguration: Bool {
        presetSmokeImage != nil && presetEmitterPoint != nil
    }

    var currentSmokeImage: NSImage? {
        presetSmokeImage
    }

    var currentEmitterPoint: CursorSmokeEmitterPoint? {
        presetEmitterPoint
    }

    func replaceConfiguration(image: NSImage?, emitterPoint: CursorSmokeEmitterPoint?) {
        presetSmokeImage = image
        presetEmitterPoint = Self.clampedEmitterPoint(emitterPoint)
        presetRenderingStyle = .standard
        applyActiveConfigurationToView()
        if image == nil {
            stop()
        } else if isEnabled {
            rebuildWindow()
        }
    }

    func setOpacitySettings(initialOpacity: Double, fadeRate: Double) {
        smokeView.initialOpacity = initialOpacity
        smokeView.fadeRate = fadeRate
    }

    func replacePresetConfiguration(
        image: NSImage,
        emitterPoint: CursorSmokeEmitterPoint,
        renderingStyle: CursorSmokeRenderingStyle
    ) {
        presetSmokeImage = image
        presetEmitterPoint = Self.clampedEmitterPoint(emitterPoint)
        presetRenderingStyle = renderingStyle
        applyActiveConfigurationToView()
    }

    func clearPresetConfiguration() {
        guard presetSmokeImage != nil || presetEmitterPoint != nil || presetRenderingStyle != nil else {
            return
        }

        presetSmokeImage = nil
        presetEmitterPoint = nil
        presetRenderingStyle = nil
        applyActiveConfigurationToView()
    }

    func start() {
        guard hasConfiguration else {
            return
        }

        guard !isEnabled else {
            applyActiveConfigurationToView()
            return
        }

        rebuildWindow()
        let timer = Timer(timeInterval: 1.0 / 52.0, repeats: true) { [weak self] _ in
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
        lastIdleEmissionTime = nil
        smokeView.clear()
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
        smokeView.screenFrame = frame
        smokeView.frame = NSRect(origin: .zero, size: frame.size)
        smokeView.prepareForDisplay()
        smokeView.setCursorDisplaySize(cursorDisplaySize)
        applyActiveConfigurationToView()

        let overlayWindow = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        overlayWindow.backgroundColor = .clear
        overlayWindow.canHide = false
        overlayWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        overlayWindow.contentView = smokeView
        overlayWindow.hidesOnDeactivate = false
        overlayWindow.hasShadow = false
        overlayWindow.ignoresMouseEvents = true
        overlayWindow.isFloatingPanel = true
        overlayWindow.isOpaque = false
        overlayWindow.level = .floating
        overlayWindow.orderFrontRegardless()

        window = overlayWindow
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let point = NSEvent.mouseLocation
        let movement = movementVector(to: point)
        let movedEnough = shouldAddPoint(point)

        if movedEnough {
            smokeView.emitSmoke(at: point, movement: movement, speed: speed(from: point, now: now))
            lastPoint = point
            lastSampleTime = now
            lastIdleEmissionTime = now
        } else if shouldEmitIdleSmoke(now: now) {
            smokeView.emitSmoke(at: point, movement: CGVector(dx: 0, dy: 0), speed: 0)
            if lastPoint == nil {
                lastPoint = point
                lastSampleTime = now
            }
            lastIdleEmissionTime = now
        }
    }

    private func applyActiveConfigurationToView() {
        smokeView.setRenderingStyle(presetRenderingStyle ?? .standard)
        smokeView.setSmokeImage(presetSmokeImage)
        if let presetEmitterPoint {
            smokeView.setEmitterPoint(presetEmitterPoint)
        }
    }

    private static func clampedEmitterPoint(_ point: CursorSmokeEmitterPoint?) -> CursorSmokeEmitterPoint? {
        point.map {
            CursorSmokeEmitterPoint(
                x: min(max($0.x, 0), 1),
                y: min(max($0.y, 0), 1)
            )
        }
    }

    private func shouldEmitIdleSmoke(now: TimeInterval) -> Bool {
        guard emitsWhenIdle else {
            return false
        }

        guard let lastIdleEmissionTime else {
            return true
        }

        return now - lastIdleEmissionTime >= idleEmissionInterval
    }

    private func shouldAddPoint(_ point: CGPoint) -> Bool {
        guard let lastPoint else {
            return true
        }

        let dx = point.x - lastPoint.x
        let dy = point.y - lastPoint.y
        return sqrt(dx * dx + dy * dy) >= 5.0
    }

    private func movementVector(to point: CGPoint) -> CGVector {
        guard let lastPoint else {
            return CGVector(dx: 0, dy: 0)
        }

        return CGVector(dx: point.x - lastPoint.x, dy: point.y - lastPoint.y)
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
    private var isSkinVisible = true
    private var lastImageFrame: CGRect?
    private var currentRotationAngle: CGFloat = 0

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
        imageLayer.contentsGravity = .resize
        imageLayer.isOpaque = false
        imageLayer.actions = [
            "bounds": NSNull(),
            "contents": NSNull(),
            "contentsScale": NSNull(),
            "opacity": NSNull(),
            "position": NSNull(),
            "transform": NSNull()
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
        let snappedSize = max(1, size.rounded(.toNearestOrAwayFromZero))
        displaySize = NSSize(width: snappedSize, height: snappedSize)
        lastImageFrame = nil
        imageLayer.bounds = CGRect(origin: .zero, size: displaySize)
    }

    func updatePosition(_ point: CGPoint, rotationAngle: CGFloat = 0) {
        prepareForDisplay()
        let scale = backingScale(for: point)
        let frame = snappedFrame(for: point, scale: scale)
        let opacity: Float = isSkinVisible ? 1 : 0

        if lastImageFrame == frame,
           imageLayer.opacity == opacity,
           imageLayer.contentsScale == scale,
           currentRotationAngle == rotationAngle {
            return
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contentsScale = scale
        imageLayer.opacity = opacity
        imageLayer.bounds = CGRect(origin: .zero, size: frame.size)
        imageLayer.position = CGPoint(x: frame.midX, y: frame.midY)
        imageLayer.transform = CATransform3DMakeRotation(rotationAngle, 0, 0, 1)
        CATransaction.commit()
        lastImageFrame = frame
        currentRotationAngle = rotationAngle
    }

    func setSkinVisible(_ isVisible: Bool) {
        prepareForDisplay()
        guard isSkinVisible != isVisible else {
            return
        }

        isSkinVisible = isVisible
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.opacity = isVisible ? 1 : 0
        CATransaction.commit()
    }

    func clear() {
        isSkinVisible = true
        lastImageFrame = nil
        currentRotationAngle = 0
        imageLayer.opacity = 0
        imageLayer.contents = nil
        imageLayer.transform = CATransform3DIdentity
    }

    private func snappedFrame(for point: CGPoint, scale: CGFloat) -> CGRect {
        CGRect(
            x: snapToPixel(point.x - screenFrame.origin.x, scale: scale),
            y: snapToPixel(point.y - screenFrame.origin.y - displaySize.height, scale: scale),
            width: snapToPixel(displaySize.width, scale: scale),
            height: snapToPixel(displaySize.height, scale: scale)
        )
    }

    private func backingScale(for point: CGPoint) -> CGFloat {
        let screenScale = NSScreen.screens.first { $0.frame.contains(point) }?.backingScaleFactor
        return max(screenScale ?? window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1, 1)
    }

    private func snapToPixel(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        (value * scale).rounded(.toNearestOrAwayFromZero) / scale
    }
}

private final class PrivateCoreGraphicsCursorRegistrar {
    private typealias CGSConnectionID = Int32
    private typealias MainConnectionGetter = @convention(c) () -> CGSConnectionID
    private typealias RegisterCursorWithImages = @convention(c) (
        CGSConnectionID,
        UnsafePointer<CChar>,
        Bool,
        Bool,
        CGSize,
        CGPoint,
        UInt,
        CGFloat,
        CFArray,
        UnsafeMutablePointer<Int32>
    ) -> CGError
    private typealias CopyRegisteredCursorImages = @convention(c) (
        CGSConnectionID,
        UnsafePointer<CChar>,
        UnsafeMutablePointer<CGSize>,
        UnsafeMutablePointer<CGPoint>,
        UnsafeMutablePointer<UInt>,
        UnsafeMutablePointer<CGFloat>,
        UnsafeMutablePointer<CFArray?>
    ) -> CGError
    private typealias CoreCursorCopyImages = @convention(c) (
        CGSConnectionID,
        Int32,
        UnsafeMutablePointer<CFArray?>,
        UnsafeMutablePointer<CGSize>,
        UnsafeMutablePointer<CGPoint>,
        UnsafeMutablePointer<UInt>,
        UnsafeMutablePointer<CGFloat>
    ) -> CGError

    private struct CursorSnapshot {
        let cursorName: String
        let cursorSize: CGSize
        let hotSpot: CGPoint
        let frameCount: UInt
        let frameDuration: CGFloat
        let images: [CGImage]
    }

    private let mainConnectionGetter: MainConnectionGetter
    private let registerCursorWithImages: RegisterCursorWithImages
    private let copyRegisteredCursorImages: CopyRegisteredCursorImages?
    private let coreCursorCopyImages: CoreCursorCopyImages?
    private var backups: [String: CursorSnapshot] = [:]
    private var appliedCursorNames: Set<String> = []

    init() throws {
        guard let mainConnectionGetter = Self.symbol("CGSMainConnectionID", as: MainConnectionGetter.self),
              let registerCursorWithImages = Self.symbol("CGSRegisterCursorWithImages", as: RegisterCursorWithImages.self) else {
            throw RuntimeError("当前系统不支持全局鼠标皮肤：缺少必要的 CoreGraphics 私有 API。")
        }

        self.mainConnectionGetter = mainConnectionGetter
        self.registerCursorWithImages = registerCursorWithImages
        copyRegisteredCursorImages =
            Self.symbol("CGSCopyRegisteredCursorImages", as: CopyRegisteredCursorImages.self)
            ?? Self.symbol("CGSGetRegisteredCursorImages", as: CopyRegisteredCursorImages.self)
        coreCursorCopyImages = Self.symbol("CoreCursorCopyImages", as: CoreCursorCopyImages.self)
    }

    func apply(imagesByRole: [CursorSkinRole: NSImage], displaySize: CGFloat) throws {
        let requests = try imagesByRole.flatMap { role, image in
            try Self.cursorNames(for: role).map { cursorName in
                try makeSnapshot(
                    cursorName: cursorName,
                    image: image,
                    displaySize: displaySize
                )
            }
        }

        guard !requests.isEmpty else {
            throw RuntimeError("请先上传并剪裁一张正常鼠标皮肤图片。")
        }

        let connection = mainConnectionGetter()
        let requestedCursorNames = Set(requests.map(\.cursorName))
        let previouslyAppliedCursorNames = appliedCursorNames
        let removedCursorNames = previouslyAppliedCursorNames.subtracting(requestedCursorNames)
        var nextBackups = backups

        for request in requests where nextBackups[request.cursorName] == nil {
            guard let role = Self.role(forCursorName: request.cursorName) else { continue }
            nextBackups[request.cursorName] = try copyCursorSnapshot(
                for: role,
                cursorName: request.cursorName,
                connection: connection
            )
        }

        do {
            for request in requests {
                try register(request, connection: connection)
            }
            restore(backups: nextBackups, cursorNames: removedCursorNames, connection: connection)
            backups = nextBackups
            appliedCursorNames = requestedCursorNames
        } catch {
            restore(
                backups: nextBackups,
                cursorNames: requestedCursorNames.union(previouslyAppliedCursorNames),
                connection: connection
            )
            throw error
        }
    }

    func restore() {
        let connection = mainConnectionGetter()
        restore(backups: backups, cursorNames: Set(backups.keys), connection: connection)
        backups.removeAll()
        appliedCursorNames.removeAll()
    }

    func restoreAllKnownSystemCursors() {
        let connection = mainConnectionGetter()
        var snapshots = backups

        for role in CursorSkinRole.allCases {
            let cursorName = PrivateCursorRoleMapping.registrationDefinition(for: role).cursorName
            if snapshots[cursorName] == nil,
               let nativeSnapshot = try? nativeSystemCursorSnapshot(for: role, cursorName: cursorName) {
                snapshots[cursorName] = nativeSnapshot
            }

            if role == .normal,
               snapshots["com.apple.cursor.0"] == nil,
               let primaryBackup = snapshots[cursorName] {
                snapshots["com.apple.cursor.0"] = Self.renamedSnapshot(primaryBackup, cursorName: "com.apple.cursor.0")
            }
        }

        restore(backups: snapshots, cursorNames: Set(snapshots.keys), connection: connection)
        backups.removeAll()
        appliedCursorNames.removeAll()
    }

    private func makeSnapshot(cursorName: String, image: NSImage, displaySize: CGFloat) throws -> CursorSnapshot {
        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let sourceCGImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            throw RuntimeError("无法生成 \(cursorName) 的鼠标皮肤图片。")
        }

        let side = max(1, displaySize.rounded(.toNearestOrAwayFromZero))
        let pixelSide = max(1, Int(side))
        if sourceCGImage.width == pixelSide, sourceCGImage.height == pixelSide {
            return CursorSnapshot(
                cursorName: cursorName,
                cursorSize: CGSize(width: side, height: side),
                hotSpot: .zero,
                frameCount: 1,
                frameDuration: 0,
                images: [sourceCGImage]
            )
        }

        guard let buffer = TransparentImageRenderer.draw(
            sourceCGImage,
            width: pixelSide,
            height: pixelSide,
            interpolationQuality: .high
        ), let cgImage = TransparentImageRenderer.makeImage(from: buffer) else {
            throw RuntimeError("无法生成 \(cursorName) 的鼠标皮肤图片。")
        }

        return CursorSnapshot(
            cursorName: cursorName,
            cursorSize: CGSize(width: side, height: side),
            hotSpot: .zero,
            frameCount: 1,
            frameDuration: 0,
            images: [cgImage]
        )
    }

    private func copyCursorSnapshot(
        for role: CursorSkinRole,
        cursorName: String,
        connection: CGSConnectionID
    ) throws -> CursorSnapshot {
        if let coreCursorID = Self.coreCursorID(from: cursorName),
           let snapshot = try? copyCoreCursor(named: cursorName, cursorID: coreCursorID, connection: connection) {
            return snapshot
        }

        if let snapshot = try? copyRegisteredCursor(named: cursorName, connection: connection) {
            return snapshot
        }

        return try nativeSystemCursorSnapshot(for: role, cursorName: cursorName)
    }

    private func copyRegisteredCursor(named cursorName: String, connection: CGSConnectionID) throws -> CursorSnapshot {
        guard let copyRegisteredCursorImages else {
            throw RuntimeError("当前系统不支持全局鼠标皮肤：缺少注册光标备份 API。")
        }

        var cursorSize = CGSize.zero
        var hotSpot = CGPoint.zero
        var frameCount: UInt = 0
        var frameDuration: CGFloat = 0
        var imageArray: CFArray?

        let error = cursorName.withCString { namePointer in
            copyRegisteredCursorImages(
                connection,
                namePointer,
                &cursorSize,
                &hotSpot,
                &frameCount,
                &frameDuration,
                &imageArray
            )
        }

        guard error == .success, let imageArray, CFArrayGetCount(imageArray) > 0 else {
            throw RuntimeError("当前系统不支持全局鼠标皮肤：无法备份 \(cursorName)。")
        }

        let images = try Self.images(from: imageArray, cursorName: cursorName)
        return CursorSnapshot(
            cursorName: cursorName,
            cursorSize: cursorSize,
            hotSpot: hotSpot,
            frameCount: frameCount,
            frameDuration: frameDuration,
            images: images
        )
    }

    private func copyCoreCursor(
        named cursorName: String,
        cursorID: Int32,
        connection: CGSConnectionID
    ) throws -> CursorSnapshot {
        guard let coreCursorCopyImages else {
            throw RuntimeError("当前系统不支持全局鼠标皮肤：缺少 CoreCursorCopyImages。")
        }

        var imageArray: CFArray?
        var cursorSize = CGSize.zero
        var hotSpot = CGPoint.zero
        var frameCount: UInt = 0
        var frameDuration: CGFloat = 0
        let error = coreCursorCopyImages(
            connection,
            cursorID,
            &imageArray,
            &cursorSize,
            &hotSpot,
            &frameCount,
            &frameDuration
        )

        guard error == .success, let imageArray, CFArrayGetCount(imageArray) > 0 else {
            throw RuntimeError("当前系统不支持全局鼠标皮肤：无法备份 \(cursorName)。")
        }

        let images = try Self.images(from: imageArray, cursorName: cursorName)
        return CursorSnapshot(
            cursorName: cursorName,
            cursorSize: cursorSize,
            hotSpot: hotSpot,
            frameCount: frameCount,
            frameDuration: frameDuration,
            images: images
        )
    }

    private func nativeSystemCursorSnapshot(for role: CursorSkinRole, cursorName: String) throws -> CursorSnapshot {
        guard let cursor = Self.appKitSystemCursor(for: role) else {
            throw RuntimeError("无法安全读取 \(cursorName) 的系统默认图片。")
        }

        return try snapshot(from: cursor, cursorName: cursorName)
    }

    private func snapshot(from cursor: NSCursor, cursorName: String) throws -> CursorSnapshot {
        var proposedRect = NSRect(origin: .zero, size: cursor.image.size)
        let directImage = cursor.image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
        let bitmapImage = cursor.image.tiffRepresentation
            .flatMap(NSBitmapImageRep.init(data:))?
            .cgImage
        guard let image = directImage ?? bitmapImage else {
            throw RuntimeError("无法读取 \(cursorName) 的系统默认图片。")
        }

        return CursorSnapshot(
            cursorName: cursorName,
            cursorSize: cursor.image.size,
            hotSpot: cursor.hotSpot,
            frameCount: 1,
            frameDuration: 0,
            images: [image]
        )
    }

    private static func images(from imageArray: CFArray, cursorName: String) throws -> [CGImage] {
        var images: [CGImage] = []
        for index in 0..<CFArrayGetCount(imageArray) {
            guard let value = CFArrayGetValueAtIndex(imageArray, index) else {
                continue
            }
            images.append(unsafeBitCast(value, to: CGImage.self))
        }

        guard !images.isEmpty else {
            throw RuntimeError("当前系统不支持全局鼠标皮肤：无法读取 \(cursorName) 的原始图片。")
        }

        return images
    }

    private func register(_ snapshot: CursorSnapshot, connection: CGSConnectionID) throws {
        let imageArray = snapshot.images as CFArray
        var seed: Int32 = 0
        let error = snapshot.cursorName.withCString { namePointer in
            registerCursorWithImages(
                connection,
                namePointer,
                true,
                true,
                snapshot.cursorSize,
                snapshot.hotSpot,
                snapshot.frameCount,
                snapshot.frameDuration,
                imageArray,
                &seed
            )
        }

        guard error == .success else {
            throw RuntimeError("当前系统不支持全局鼠标皮肤：注册 \(snapshot.cursorName) 失败（\(error.rawValue)）。")
        }
    }

    private func restore(
        backups: [String: CursorSnapshot],
        cursorNames: Set<String>,
        connection: CGSConnectionID
    ) {
        for cursorName in cursorNames {
            guard let backup = backups[cursorName] else {
                continue
            }
            try? register(backup, connection: connection)
        }
    }

    private static func role(forCursorName cursorName: String) -> CursorSkinRole? {
        if cursorName == "com.apple.cursor.0" {
            return .normal
        }

        return CursorSkinRole.allCases.first {
            PrivateCursorRoleMapping.registrationDefinition(for: $0).cursorName == cursorName
        }
    }

    private static func cursorNames(for role: CursorSkinRole) -> [String] {
        let primaryName = PrivateCursorRoleMapping.registrationDefinition(for: role).cursorName
        if role == .normal {
            return [primaryName, "com.apple.cursor.0"]
        }
        return [primaryName]
    }

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        for handle in frameworkHandles() {
            guard let symbol = dlsym(handle, name) else {
                continue
            }
            return unsafeBitCast(symbol, to: type)
        }
        return nil
    }

    private static func coreCursorID(from cursorName: String) -> Int32? {
        let prefix = "com.apple.cursor."
        guard cursorName.hasPrefix(prefix) else {
            return nil
        }

        return Int32(cursorName.dropFirst(prefix.count))
    }

    private static func appKitSystemCursor(for role: CursorSkinRole) -> NSCursor? {
        switch role {
        case .normal:
            return BackgroundCursorSetter.cursor(selectorName: "arrowCursor") ?? .arrow
        case .loading:
            return BackgroundCursorSetter.cursor(selectorName: "busyButClickableCursor")
        case .busy:
            return BackgroundCursorSetter.cursor(selectorName: "operationNotAllowedCursor")
        }
    }

    private static func renamedSnapshot(_ snapshot: CursorSnapshot, cursorName: String) -> CursorSnapshot {
        CursorSnapshot(
            cursorName: cursorName,
            cursorSize: snapshot.cursorSize,
            hotSpot: snapshot.hotSpot,
            frameCount: snapshot.frameCount,
            frameDuration: snapshot.frameDuration,
            images: snapshot.images
        )
    }

    private static func frameworkHandles() -> [UnsafeMutableRawPointer] {
        let paths = [
            "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
            "/System/Library/Frameworks/ApplicationServices.framework/Frameworks/CoreGraphics.framework/CoreGraphics",
            "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
            "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        ]

        var handles = paths.compactMap { dlopen($0, RTLD_NOW | RTLD_GLOBAL) }
        if let defaultHandle = dlopen(nil, RTLD_NOW) {
            handles.append(defaultHandle)
        }
        return handles
    }
}

final class CursorSkinOverlay {
    private enum ActiveSkinRoleUpdate {
        case changed
        case unchanged
        case preservedOwnMask

        var didChange: Bool {
            self == .changed
        }

        var shouldSyncMask: Bool {
            true
        }
    }

    private let skinView = CursorSkinView()
    private var window: NSWindow?
    private var timer: Timer?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var globalMouseMonitor: Any?
    private var customSkinImages: [CursorSkinRole: NSImage] = [:]
    private var presetSkinImages: [CursorSkinRole: NSImage]?
    private var systemCursorRegistrar: PrivateCoreGraphicsCursorRegistrar?
    private var replacementCursors: [CursorSkinRole: NSCursor] = [:]
    private var replacementCursorSignatures: [CursorSkinRole: CursorImageSignature] = [:]
    private var defaultObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var cursorSuppressedDisplayCounts: [CGDirectDisplayID: Int] = [:]
    private var pendingDeferredSkinRefresh = false
    private var appKitCursorHideCount = 0
    private var privateCursorHideCount = 0
    private var hasAppliedTransparentCursor = false
    private var isBackgroundCursorSetAllowed = false
    private var isOverlayPausedForModal = false
    private var isSkinEnabled = false
    private var activeSkinRole: CursorSkinRole = .normal
    private var lastOverlayPoint: CGPoint?
    private var lastReverseFacingAngle: Double = 0
    private var lastRoleRefreshTime: TimeInterval = 0
    private var lastMaskSyncTime: TimeInterval = 0

    var activeSkinChanged: (() -> Void)?

    var isReverseFacingEnabled = false {
        didSet {
            guard oldValue != isReverseFacingEnabled else {
                return
            }

            lastReverseFacingAngle = 0
            if isEnabled {
                refreshActiveRenderingAfterConfigurationChange()
            }
        }
    }

    var displaySize: CGFloat = 42 {
        didSet {
            skinView.setDisplaySize(resolvedDisplaySize)
            lastOverlayPoint = nil
            lastReverseFacingAngle = 0
            updateReplacementCursors()
            refreshActiveSkin()
            if isEnabled {
                try? applySystemCursorRegistration()
                refreshActiveRenderingAfterConfigurationChange()
            }
        }
    }

    var hasImage: Bool {
        hasImage(for: .normal)
    }

    var currentCursorImage: NSImage? {
        guard let skinImage = activeSkinImage() else {
            return nil
        }

        return Self.cursorImage(from: skinImage, side: resolvedDisplaySize)
    }

    fileprivate var currentSkinRole: CursorSkinRole {
        activeSkinRole
    }

    fileprivate func cursorImage(for role: CursorSkinRole) -> NSImage? {
        guard let skinImage = activeImagesByRole[role] else {
            return nil
        }

        return Self.cursorImage(from: skinImage, side: resolvedDisplaySize)
    }

    fileprivate var originalImagesByRole: [CursorSkinRole: NSImage] {
        customSkinImages
    }

    var hasCustomImages: Bool {
        !customSkinImages.isEmpty
    }

    var isEnabled: Bool {
        isSkinEnabled
    }

    func setImage(_ image: NSImage) {
        setImage(image, for: .normal)
    }

    fileprivate func setImage(_ image: NSImage, for role: CursorSkinRole) {
        customSkinImages[role] = image
        presetSkinImages = nil
        skinView.setDisplaySize(resolvedDisplaySize)
        updateReplacementCursors()
        updateActiveSkinRoleIfNeeded()
        refreshActiveSkin()
        if isEnabled {
            try? applySystemCursorRegistration()
            refreshActiveRenderingAfterConfigurationChange()
        }
        if role == activeSkinRole || role == .normal {
            activeSkinChanged?()
        }
    }

    fileprivate func replaceImages(_ images: [CursorSkinRole: NSImage]) {
        customSkinImages = images
        presetSkinImages = nil
        applyImageSetChange()
    }

    fileprivate func setPresetImages(_ images: [CursorSkinRole: NSImage]) {
        presetSkinImages = images
        applyImageSetChange()
    }

    fileprivate func clearPresetImages() {
        guard presetSkinImages != nil else {
            return
        }

        presetSkinImages = nil
        applyImageSetChange()
    }

    private func applyImageSetChange() {
        skinView.setDisplaySize(resolvedDisplaySize)
        updateReplacementCursors()
        updateActiveSkinRoleIfNeeded()
        refreshActiveSkin()
        if isEnabled {
            try? applySystemCursorRegistration()
            refreshActiveRenderingAfterConfigurationChange()
        }
        activeSkinChanged?()
    }

    private func refreshActiveRenderingAfterConfigurationChange() {
        startOverlayRendering()
        updateOverlayPosition(force: true)
        syncCursorMaskAndSkinVisibility()
    }

    fileprivate func hasImage(for role: CursorSkinRole) -> Bool {
        activeImagesByRole[role] != nil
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
        lastRoleRefreshTime = 0
        lastMaskSyncTime = 0
        lastReverseFacingAngle = 0
        skinView.setDisplaySize(resolvedDisplaySize)
        activeSkinRole = .normal
        updateReplacementCursors()
        updateActiveSkinRoleIfNeeded()
        refreshActiveSkin()
        try applySystemCursorRegistration()
        isSkinEnabled = true
        startOverlayRendering()
    }

    func stop() {
        restoreSystemCursorRegistration()
        stopOverlayRendering()
        restoreBackgroundCursorSetPolicy()
        skinView.clear()
        isSkinEnabled = false
        isOverlayPausedForModal = false
        pendingDeferredSkinRefresh = false
        lastOverlayPoint = nil
        lastReverseFacingAngle = 0
        lastRoleRefreshTime = 0
        lastMaskSyncTime = 0
    }

    func pauseForModal() {
        guard isEnabled else {
            return
        }

        isOverlayPausedForModal = true
        restoreSystemCursorRegistration()
        stopOverlayRendering()
        restoreBackgroundCursorSetPolicy()
        skinView.clear()
        pendingDeferredSkinRefresh = false
        lastOverlayPoint = nil
        lastReverseFacingAngle = 0
        lastRoleRefreshTime = 0
        lastMaskSyncTime = 0
    }

    func resumeAfterModal() {
        guard isEnabled, hasImage else {
            return
        }

        isOverlayPausedForModal = false
        lastRoleRefreshTime = 0
        lastMaskSyncTime = 0
        lastReverseFacingAngle = 0
        updateActiveSkinRoleIfNeeded()
        refreshActiveSkin()
        try? applySystemCursorRegistration()
        refreshActiveRenderingAfterConfigurationChange()
        scheduleDeferredSkinRefresh()
    }

    func repairPersistedCursorRegistration() {
        if let recoveryRegistrar = try? PrivateCoreGraphicsCursorRegistrar() {
            recoveryRegistrar.restoreAllKnownSystemCursors()
        }
        restoreSystemCursor()
    }

    private func applySystemCursorRegistration() throws {
        let registrar: PrivateCoreGraphicsCursorRegistrar
        if let systemCursorRegistrar {
            registrar = systemCursorRegistrar
        } else {
            registrar = try PrivateCoreGraphicsCursorRegistrar()
            systemCursorRegistrar = registrar
        }

        try registrar.apply(imagesByRole: activeImagesByRole, displaySize: resolvedDisplaySize)
    }

    private func restoreSystemCursorRegistration() {
        systemCursorRegistrar?.restore()
        systemCursorRegistrar = nil
    }

    fileprivate func handleGlobalMouseEvent(type: CGEventType, event: CGEvent) {
        guard !isOverlayPausedForModal else {
            return
        }

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            updateOverlayPosition(at: Self.appKitPoint(fromQuartzPoint: event.location), force: true)
            syncCursorMaskAndSkinVisibility()
            scheduleDeferredSkinRefresh()
            return
        }

        let roleUpdate = updateActiveSkinRoleIfNeeded()
        updateOverlayPosition(at: Self.appKitPoint(fromQuartzPoint: event.location), force: true)
        if roleUpdate.shouldSyncMask {
            syncCursorMaskAndSkinVisibility()
        }
        scheduleDeferredSkinRefresh()
    }

    private func rebuildWindowIfNeeded() {
        guard window == nil else {
            return
        }

        rebuildWindow()
    }

    private func startOverlayRendering() {
        guard isEnabled else {
            return
        }

        allowBackgroundCursorSetIfAvailable()
        rebuildWindowIfNeeded()
        window?.orderFrontRegardless()
        updateOverlayPosition(force: true)
        syncCursorMaskAndSkinVisibility()

        if timer == nil {
            let timer = Timer(timeInterval: cursorSkinRefreshInterval, repeats: true) { [weak self] _ in
                self?.tick()
            }
            timer.tolerance = cursorSkinRefreshInterval / 3.0
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }

        installObservers()
        startGlobalMouseEventTap()
        startGlobalMouseMonitor()
    }

    private func stopOverlayRendering() {
        timer?.invalidate()
        timer = nil
        stopGlobalMouseMonitor()
        stopGlobalMouseEventTap()
        removeObservers()
        restoreSystemCursor()
        skinView.clear()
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
        overlayWindow.level = cursorSkinWindowLevel
        overlayWindow.orderFrontRegardless()
        window = overlayWindow
        updateOverlayPosition(force: true)
        syncCursorMaskAndSkinVisibility()
    }

    private func tick() {
        guard !isOverlayPausedForModal else {
            return
        }

        let shouldRefreshRole = shouldRefreshActiveSkinRoleFromTimer()
        let roleUpdate: ActiveSkinRoleUpdate = shouldRefreshRole ? updateActiveSkinRoleIfNeeded() : .unchanged

        let didUpdatePosition = updateOverlayPosition(force: roleUpdate.didChange)
        if roleUpdate.shouldSyncMask,
           roleUpdate.didChange || didUpdatePosition || shouldSyncCursorMaskFromTimer() {
            syncCursorMaskAndSkinVisibility()
        }
    }

    private func shouldRefreshActiveSkinRoleFromTimer() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastRoleRefreshTime >= cursorSkinRoleRefreshInterval else {
            return false
        }

        lastRoleRefreshTime = now
        return true
    }

    private func shouldSyncCursorMaskFromTimer() -> Bool {
        ProcessInfo.processInfo.systemUptime - lastMaskSyncTime >= cursorSkinMaskSyncInterval
    }

    private func installObservers() {
        guard defaultObservers.isEmpty, workspaceObservers.isEmpty else {
            return
        }

        defaultObservers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.rebuildWindow()
            self?.scheduleDeferredSkinRefresh()
        })
        defaultObservers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleDeferredSkinRefresh()
        })
        defaultObservers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleDeferredSkinRefresh()
        })
        workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleDeferredSkinRefresh()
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
            matching: [
                .mouseMoved,
                .leftMouseDragged,
                .rightMouseDragged,
                .otherMouseDragged,
                .leftMouseDown,
                .rightMouseDown,
                .otherMouseDown
            ]
        ) { [weak self] _ in
            let roleUpdate = self?.updateActiveSkinRoleIfNeeded() ?? .unchanged
            self?.updateOverlayPosition(force: true)
            if roleUpdate.shouldSyncMask {
                self?.syncCursorMaskAndSkinVisibility()
            }
            self?.scheduleDeferredSkinRefresh()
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
        pendingDeferredSkinRefresh = false
    }

    private func scheduleDeferredSkinRefresh() {
        guard isEnabled, !isOverlayPausedForModal, !pendingDeferredSkinRefresh else {
            return
        }

        pendingDeferredSkinRefresh = true
        for (index, delay) in cursorSkinDeferredRefreshDelays.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else {
                    return
                }

                if isEnabled, !isOverlayPausedForModal {
                    rebuildWindowIfNeeded()
                    let roleUpdate = updateActiveSkinRoleIfNeeded()
                    updateOverlayPosition(force: index == 0 || roleUpdate.didChange)
                    if roleUpdate.shouldSyncMask {
                        syncCursorMaskAndSkinVisibility()
                    }
                }
                if index == cursorSkinDeferredRefreshDelays.count - 1 {
                    pendingDeferredSkinRefresh = false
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

    @discardableResult
    private func updateOverlayPosition(at point: CGPoint? = nil, force: Bool = false) -> Bool {
        guard activeSkinImage() != nil, window != nil, !isOverlayPausedForModal else {
            return false
        }

        let resolvedPoint = point ?? NSEvent.mouseLocation
        guard force || shouldUpdateOverlayPosition(to: resolvedPoint) else {
            return false
        }

        skinView.updatePosition(resolvedPoint, rotationAngle: CGFloat(reverseFacingAngle(for: resolvedPoint)))
        lastOverlayPoint = resolvedPoint
        return true
    }

    private func reverseFacingAngle(for point: CGPoint) -> Double {
        guard isReverseFacingEnabled else {
            return 0
        }

        guard let lastOverlayPoint else {
            return lastReverseFacingAngle
        }

        let dx = Double(point.x - lastOverlayPoint.x)
        let dy = Double(point.y - lastOverlayPoint.y)
        if let angle = CursorSkinReverseFacing.rotationRadians(dx: dx, dy: dy) {
            lastReverseFacingAngle = angle
        }
        return lastReverseFacingAngle
    }

    private func shouldUpdateOverlayPosition(to point: CGPoint) -> Bool {
        guard let lastOverlayPoint else {
            return true
        }

        let dx = point.x - lastOverlayPoint.x
        let dy = point.y - lastOverlayPoint.y
        return dx != 0 || dy != 0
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

    private func syncCursorMaskAndSkinVisibility() {
        lastMaskSyncTime = ProcessInfo.processInfo.systemUptime
        let actions = CursorNativeSuppressionPolicy.actions(
            hasActiveSkin: activeSkinImage() != nil,
            hasOverlayWindow: window != nil,
            isPausedForModal: isOverlayPausedForModal
        )
        guard actions.showsSkinOverlay ||
            actions.suppressesSystemCursorWithAPI ||
            actions.appliesTransparentCursor ||
            actions.appliesReplacementCursor else {
            return
        }

        if actions.appliesReplacementCursor, applyReplacementCursor() {
            skinView.setSkinVisible(false)
            releaseRenderedSystemCursorSuppression()
            return
        }

        let wasSystemCursorVisible = SystemCursorVisibility.isVisible() ?? true
        skinView.setSkinVisible(actions.showsSkinOverlay)
        if actions.appliesTransparentCursor,
           wasSystemCursorVisible || !hasAppliedTransparentCursor {
            TransparentSystemCursor.apply()
            hasAppliedTransparentCursor = true
        }
        if actions.suppressesSystemCursorWithAPI {
            suppressRenderedSystemCursor(
                recoveringFromVisibleCursor: wasSystemCursorVisible
            )
        } else {
            releaseRenderedSystemCursorSuppression()
        }
    }

    private func suppressRenderedSystemCursor(recoveringFromVisibleCursor: Bool) {
        if (privateCursorHideCount == 0 || recoveringFromVisibleCursor),
           privateCursorHideCount < cursorSkinSuppressionMaximumDepth,
           PrivateSystemCursorSuppression.hide() {
            privateCursorHideCount += 1
        }

        let targetAppKitHideCount = recoveringFromVisibleCursor
            ? cursorSkinSuppressionRecoveryDepth
            : cursorSkinSuppressionDepth
        while appKitCursorHideCount < targetAppKitHideCount {
            NSCursor.hide()
            appKitCursorHideCount += 1
        }
        if recoveringFromVisibleCursor, appKitCursorHideCount < cursorSkinSuppressionMaximumDepth {
            NSCursor.hide()
            appKitCursorHideCount += 1
        }

        for displayID in Self.onlineDisplayIDs() {
            let currentDepth = cursorSuppressedDisplayCounts[displayID, default: 0]
            let targetDepth = recoveringFromVisibleCursor
                ? cursorSkinSuppressionRecoveryDepth
                : cursorSkinSuppressionDepth
            if currentDepth < targetDepth {
                for _ in currentDepth..<targetDepth where CGDisplayHideCursor(displayID) == .success {
                    cursorSuppressedDisplayCounts[displayID, default: 0] += 1
                }
            }

            if recoveringFromVisibleCursor,
               cursorSuppressedDisplayCounts[displayID, default: 0] < cursorSkinSuppressionMaximumDepth,
               CGDisplayHideCursor(displayID) == .success {
                cursorSuppressedDisplayCounts[displayID, default: 0] += 1
            }
        }
    }

    private func releaseRenderedSystemCursorSuppression() {
        for (displayID, hideCount) in cursorSuppressedDisplayCounts {
            for _ in 0..<hideCount {
                CGDisplayShowCursor(displayID)
            }
        }
        cursorSuppressedDisplayCounts.removeAll()

        while appKitCursorHideCount > 0 {
            NSCursor.unhide()
            appKitCursorHideCount -= 1
        }
        while privateCursorHideCount > 0 {
            if PrivateSystemCursorSuppression.show() {
                privateCursorHideCount -= 1
            } else {
                privateCursorHideCount = 0
            }
        }
        hasAppliedTransparentCursor = false
    }

    private static func onlineDisplayIDs() -> [CGDirectDisplayID] {
        var displayCount: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return [CGMainDisplayID()]
        }

        var displayIDs = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetOnlineDisplayList(displayCount, &displayIDs, &displayCount) == .success else {
            return [CGMainDisplayID()]
        }

        return Array(displayIDs.prefix(Int(displayCount))).filter { $0 != 0 }
    }

    private func restoreSystemCursor() {
        releaseRenderedSystemCursorSuppression()
        NSCursor.arrow.set()
    }

    @discardableResult
    private func applyReplacementCursor() -> Bool {
        guard isEnabled, !isReverseFacingEnabled, let replacementCursor = activeReplacementCursor() else {
            return false
        }

        replacementCursor.set()
        return true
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
        guard let skinImage = activeImagesByRole[role] else {
            replacementCursors.removeValue(forKey: role)
            replacementCursorSignatures.removeValue(forKey: role)
            return
        }

        let image = Self.cursorImage(from: skinImage, side: resolvedDisplaySize)
        replacementCursors[role] = NSCursor(image: image, hotSpot: .zero)
        replacementCursorSignatures[role] = CursorImageSignature(image: image)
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

    @discardableResult
    private func updateActiveSkinRoleIfNeeded() -> ActiveSkinRoleUpdate {
        let detection = SystemCursorRoleDetector.detect()
        let desiredRole: CursorSkinRole

        switch detection {
        case .ownTransparentMask:
            return .preservedOwnMask
        case .role(let detectedRole) where hasImage(for: detectedRole):
            desiredRole = detectedRole
        case .role(.loading) where hasImage(for: .busy):
            desiredRole = .busy
        case .role, .normal:
            if currentSystemCursorMatchesReplacementCursor() {
                return .preservedOwnMask
            }
            desiredRole = .normal
        }

        guard desiredRole != activeSkinRole else {
            return .unchanged
        }

        activeSkinRole = desiredRole
        refreshActiveSkin()
        activeSkinChanged?()
        return .changed
    }

    private func currentSystemCursorMatchesReplacementCursor() -> Bool {
        let currentCursor = NSCursor.currentSystem ?? NSCursor.current
        guard let signature = CursorImageSignature(image: currentCursor.image) else {
            return false
        }

        return replacementCursorSignatures.values.contains(signature)
    }

    private func refreshActiveSkin() {
        guard let image = activeSkinImage() else {
            skinView.clear()
            lastOverlayPoint = nil
            return
        }

        skinView.setImage(Self.cursorImage(from: image, side: resolvedDisplaySize))
        skinView.setDisplaySize(resolvedDisplaySize)
        lastOverlayPoint = nil
    }

    private func activeSkinImage() -> NSImage? {
        activeImagesByRole[activeSkinRole] ?? activeImagesByRole[.normal]
    }

    private var activeImagesByRole: [CursorSkinRole: NSImage] {
        presetSkinImages ?? customSkinImages
    }

    private var resolvedDisplaySize: CGFloat {
        Self.pixelAlignedSide(displaySize)
    }

    private static func pixelAlignedSide(_ side: CGFloat) -> CGFloat {
        max(1, side.rounded(.toNearestOrAwayFromZero))
    }

    private static func cursorImage(from sourceImage: NSImage, side: CGFloat) -> NSImage {
        let alignedSide = pixelAlignedSide(side)
        let size = NSSize(width: alignedSide, height: alignedSide)
        var proposedRect = NSRect(origin: .zero, size: sourceImage.size)
        guard let sourceCGImage = sourceImage.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return sourceImage
        }

        let pixelSide = max(1, Int(alignedSide))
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
        root.alignment = .width
        root.spacing = 16
        root.edgeInsets = AppTheme.rootInsets

        let title = NSTextField(labelWithString: "剪裁鼠标皮肤")
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        title.textColor = .labelColor
        root.addArrangedSubview(title)

        previewImageView.imageScaling = .scaleProportionallyUpOrDown
        previewImageView.wantsLayer = true
        previewImageView.layer?.backgroundColor = AppTheme.raisedBackgroundColor.cgColor
        previewImageView.layer?.borderColor = AppTheme.borderColor.cgColor
        previewImageView.layer?.borderWidth = 1
        previewImageView.layer?.cornerCurve = .continuous
        previewImageView.layer?.cornerRadius = AppTheme.cardCornerRadius
        previewImageView.widthAnchor.constraint(equalToConstant: 200).isActive = true
        previewImageView.heightAnchor.constraint(equalToConstant: 200).isActive = true
        root.addArrangedSubview(centeredView(previewImageView))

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
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.maximumNumberOfLines = 2
        root.addArrangedSubview(messageView(for: statusLabel))

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 10
        buttonRow.alignment = .centerY
        let buttonSpacer = NSView()
        buttonSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        buttonRow.addArrangedSubview(buttonSpacer)
        buttonRow.addArrangedSubview(makeButton(title: "应用皮肤", symbolName: "checkmark.circle", action: #selector(applyCrop), emphasis: .primary))
        buttonRow.addArrangedSubview(makeButton(title: "取消", symbolName: "xmark.circle", action: #selector(cancel)))
        root.addArrangedSubview(buttonRow)

        let view = AppTheme.contentView(containing: root)

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.level = cropWindowLevel
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 480, height: 520)
        window.title = "剪裁鼠标皮肤"
        window.delegate = self
        AppTheme.configureWindow(window)
        window.contentView = view
    }

    private func centeredView(_ view: NSView) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        let leadingSpacer = NSView()
        let trailingSpacer = NSView()
        leadingSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        trailingSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(leadingSpacer)
        row.addArrangedSubview(view)
        row.addArrangedSubview(trailingSpacer)
        return row
    }

    private func messageView(for label: NSTextField) -> NSView {
        let container = NSStackView()
        container.orientation = .horizontal
        container.alignment = .top
        container.spacing = 8
        container.edgeInsets = AppTheme.rowInsets
        AppTheme.styleCard(
            container,
            backgroundColor: AppTheme.messageBackgroundColor,
            borderColor: NSColor.controlAccentColor.withAlphaComponent(0.18),
            cornerRadius: AppTheme.compactCornerRadius
        )
        if let image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: label.stringValue) {
            let imageView = NSImageView(image: image)
            imageView.translatesAutoresizingMaskIntoConstraints = false
            imageView.imageScaling = .scaleProportionallyDown
            imageView.contentTintColor = .controlAccentColor
            NSLayoutConstraint.activate([
                imageView.widthAnchor.constraint(equalToConstant: 20),
                imageView.heightAnchor.constraint(equalToConstant: 20)
            ])
            container.addArrangedSubview(imageView)
        }
        container.addArrangedSubview(label)
        return container
    }

    private func sliderRow(title: String, slider: NSSlider) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        AppTheme.styleControlRow(row)

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: AppTheme.labelColumnWidth).isActive = true
        slider.controlSize = .small
        slider.widthAnchor.constraint(greaterThanOrEqualToConstant: 260).isActive = true
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(label)
        row.addArrangedSubview(slider)
        return row
    }

    private func makeButton(
        title: String,
        symbolName: String? = nil,
        action: Selector,
        emphasis: ButtonEmphasis = .secondary
    ) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        configureButton(
            button,
            title: title,
            symbolName: symbolName,
            emphasis: emphasis
        )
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

        let actions = CursorSkinCutoutProcessor.prepareCutoutTransparency(
            pixels: &buffer.pixels,
            width: buffer.width,
            height: buffer.height,
            bytesPerRow: buffer.bytesPerRow
        )
        let statusPrefix = statusPrefix(for: actions)

        guard let prepared = TransparentImageRenderer.makeImage(from: buffer) else {
            return PreparedSourceImage(image: image, statusPrefix: statusPrefix)
        }

        return PreparedSourceImage(image: prepared, statusPrefix: statusPrefix)
    }

    private static func statusPrefix(for actions: CursorSkinCutoutProcessingActions) -> String {
        var statusPrefix = ""

        if actions.contains(.removedConnectedLowAlphaBackground) {
            statusPrefix += "已清理半透明残留。"
        }
        if actions.contains(.removedCheckerboardBackground) {
            statusPrefix += "已识别棋盘格抠图背景。"
        } else if actions.contains(.removedConnectedEdgeBackground) {
            statusPrefix += "已自动清理边缘背景。"
        } else if !actions.contains(.detectedUsefulTransparency) {
            statusPrefix += "未检测到透明通道。"
        }
        if actions.contains(.removedTransparentEdgeResidue) {
            statusPrefix += "已压实透明边缘。"
        }
        if actions.contains(.clearedLowAlphaResidue) {
            statusPrefix += "已清除低透明度残留。"
        }

        return statusPrefix
    }

    private static func prepareCropSource(from image: CGImage) -> PreparedCropSource {
        let preparedImage = prepareSourceImage(image)
        return PreparedCropSource(
            image: preparedImage.image,
            statusPrefix: preparedImage.statusPrefix,
            detectedCutoutRect: detectVisibleAlphaBounds(in: preparedImage.image)
        )
    }

    static func preparedCutoutImage(from image: CGImage) -> (image: NSImage, statusPrefix: String) {
        let preparedImage = prepareSourceImage(image)
        let fullSize = NSSize(width: preparedImage.image.width, height: preparedImage.image.height)
        guard let visibleBounds = detectVisibleAlphaBounds(in: preparedImage.image) else {
            return (
                NSImage(cgImage: preparedImage.image, size: fullSize),
                preparedImage.statusPrefix.isEmpty ? "未检测到可裁剪透明边界。" : preparedImage.statusPrefix
            )
        }

        let maxSide = CGFloat(max(preparedImage.image.width, preparedImage.image.height))
        let padding = max(1, maxSide * 0.012)
        let cropRect = clippedPixelRect(
            visibleBounds.insetBy(dx: -padding, dy: -padding),
            width: preparedImage.image.width,
            height: preparedImage.image.height
        )
        guard let croppedImage = preparedImage.image.cropping(to: cropRect) else {
            return (NSImage(cgImage: preparedImage.image, size: fullSize), preparedImage.statusPrefix)
        }

        let statusPrefix = preparedImage.statusPrefix + "已识别尾焰透明边界。"
        return (
            NSImage(
                cgImage: croppedImage,
                size: NSSize(width: croppedImage.width, height: croppedImage.height)
            ),
            statusPrefix
        )
    }

    static func preparedCursorSkinImage(from image: NSImage) -> NSImage {
        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return image
        }

        let preparedImage = prepareSourceImage(cgImage)
        return NSImage(
            cgImage: preparedImage.image,
            size: NSSize(width: preparedImage.image.width, height: preparedImage.image.height)
        )
    }

    private static func clippedPixelRect(_ rect: CGRect, width: Int, height: Int) -> CGRect {
        let fullRect = CGRect(x: 0, y: 0, width: width, height: height)
        let clipped = rect.integral.intersection(fullRect)
        guard clipped.width >= 1, clipped.height >= 1 else {
            return fullRect
        }

        return clipped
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
        guard let buffer = TransparentImageRenderer.draw(
            image,
            width: scanWidth,
            height: scanHeight,
            interpolationQuality: .low
        ) else {
            return nil
        }

        guard let scanBounds = CursorSkinCutoutProcessor.visibleAlphaBounds(
            in: buffer.pixels,
            width: scanWidth,
            height: scanHeight,
            bytesPerRow: buffer.bytesPerRow
        ) else {
            return nil
        }

        let inverseScale = 1 / scanScale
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

private final class CursorSmokePlacementView: NSView {
    var cursorImage: NSImage? {
        didSet {
            needsDisplay = true
        }
    }
    var selectedPoint = CursorSmokeEmitterPoint(x: 0.50, y: 0.50) {
        didSet {
            needsDisplay = true
        }
    }
    var onPointSelected: ((CursorSmokeEmitterPoint) -> Void)?

    override var isFlipped: Bool {
        false
    }

    override func mouseDown(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        let rect = imageRect()
        guard rect.contains(location), rect.width > 0, rect.height > 0 else {
            return
        }

        let point = CursorSmokeEmitterPoint(
            x: Double((location.x - rect.minX) / rect.width),
            y: Double((rect.maxY - location.y) / rect.height)
        )
        selectedPoint = point
        onPointSelected?(point)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        NSColor.controlBackgroundColor.withAlphaComponent(0.76).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12).fill()

        let rect = imageRect()
        NSColor.separatorColor.withAlphaComponent(0.48).setStroke()
        let framePath = NSBezierPath(roundedRect: rect.insetBy(dx: -8, dy: -8), xRadius: 10, yRadius: 10)
        framePath.lineWidth = 1
        framePath.stroke()

        if let cursorImage {
            cursorImage.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        } else {
            CursorEffectPreviewRenderer.makePreview(
                cursorImage: nil,
                smokeImage: nil,
                emitterPoint: selectedPoint,
                trailInitialOpacity: 0.45,
                smokeInitialOpacity: 0.58,
                size: rect.size
            ).draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        }

        drawMarker(in: rect)
    }

    private func imageRect() -> NSRect {
        let side = min(bounds.width, bounds.height) - 48
        let size = max(side, 80)
        return NSRect(
            x: bounds.midX - size / 2,
            y: bounds.midY - size / 2,
            width: size,
            height: size
        )
    }

    private func drawMarker(in rect: NSRect) {
        let marker = NSPoint(
            x: rect.minX + CGFloat(selectedPoint.x) * rect.width,
            y: rect.maxY - CGFloat(selectedPoint.y) * rect.height
        )
        NSColor.systemOrange.setStroke()
        let cross = NSBezierPath()
        cross.lineWidth = 2
        cross.move(to: NSPoint(x: marker.x - 9, y: marker.y))
        cross.line(to: NSPoint(x: marker.x + 9, y: marker.y))
        cross.move(to: NSPoint(x: marker.x, y: marker.y - 9))
        cross.line(to: NSPoint(x: marker.x, y: marker.y + 9))
        cross.stroke()

        NSColor.systemOrange.setFill()
        NSBezierPath(ovalIn: NSRect(x: marker.x - 4, y: marker.y - 4, width: 8, height: 8)).fill()
    }
}

private final class CursorSmokePlacementController: NSObject, NSWindowDelegate {
    private let cursorImage: NSImage?
    private let smokeImage: NSImage
    private let statusPrefix: String
    private let applyHandler: (NSImage, CursorSmokeEmitterPoint) -> Void
    private let cancelHandler: () -> Void
    private let previewView = CursorSmokePlacementView()
    private let statusLabel = NSTextField(labelWithString: "")
    private var window: NSWindow!
    private var selectedPoint = CursorSmokeEmitterPoint(x: 0.50, y: 0.50)
    private var didFinish = false

    init(
        cursorImage: NSImage?,
        smokeImage: NSImage,
        statusPrefix: String,
        applyHandler: @escaping (NSImage, CursorSmokeEmitterPoint) -> Void,
        cancelHandler: @escaping () -> Void
    ) {
        self.cursorImage = cursorImage
        self.smokeImage = smokeImage
        self.statusPrefix = statusPrefix
        self.applyHandler = applyHandler
        self.cancelHandler = cancelHandler
        super.init()
        buildWindow()
    }

    func show() {
        window.level = cropWindowLevel
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        guard !didFinish else {
            return
        }

        didFinish = true
        cancelHandler()
    }

    private func buildWindow() {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .width
        root.spacing = 16
        root.edgeInsets = AppTheme.rootInsets

        let title = NSTextField(labelWithString: "选择尾焰发出点")
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        title.textColor = .labelColor
        root.addArrangedSubview(title)

        previewView.cursorImage = cursorImage
        previewView.selectedPoint = selectedPoint
        previewView.onPointSelected = { [weak self] point in
            guard let self else {
                return
            }

            selectedPoint = point
            updateStatus()
        }
        previewView.widthAnchor.constraint(equalToConstant: 240).isActive = true
        previewView.heightAnchor.constraint(equalToConstant: 240).isActive = true
        root.addArrangedSubview(centeredView(previewView))

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.maximumNumberOfLines = 3
        updateStatus()
        root.addArrangedSubview(messageView(for: statusLabel))

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = 10
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        buttonRow.addArrangedSubview(spacer)
        buttonRow.addArrangedSubview(makeButton(title: "应用尾焰", symbolName: "checkmark.circle", action: #selector(applySmoke), emphasis: .primary))
        buttonRow.addArrangedSubview(makeButton(title: "取消", symbolName: "xmark.circle", action: #selector(cancel)))
        root.addArrangedSubview(buttonRow)

        let view = AppTheme.contentView(containing: root)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 480, height: 560)
        window.title = "选择尾焰发出点"
        window.delegate = self
        AppTheme.configureWindow(window)
        window.contentView = view
    }

    @objc private func applySmoke() {
        didFinish = true
        window.close()
        applyHandler(smokeImage, selectedPoint)
    }

    @objc private func cancel() {
        didFinish = true
        window.close()
        cancelHandler()
    }

    private func updateStatus() {
        let x = Int((selectedPoint.x * 100).rounded())
        let y = Int((selectedPoint.y * 100).rounded())
        let prefix = statusPrefix.isEmpty ? "" : "\(statusPrefix)"
        statusLabel.stringValue = "\(prefix)点击预览中的位置后，尾焰图片左上角会对齐到该点。当前：横向 \(x)%，纵向 \(y)%"
    }

    private func centeredView(_ view: NSView) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        let leadingSpacer = NSView()
        let trailingSpacer = NSView()
        leadingSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        trailingSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(leadingSpacer)
        row.addArrangedSubview(view)
        row.addArrangedSubview(trailingSpacer)
        return row
    }

    private func messageView(for label: NSTextField) -> NSView {
        let container = NSStackView()
        container.orientation = .horizontal
        container.alignment = .top
        container.spacing = 8
        container.edgeInsets = AppTheme.rowInsets
        AppTheme.styleCard(
            container,
            backgroundColor: AppTheme.messageBackgroundColor,
            borderColor: NSColor.controlAccentColor.withAlphaComponent(0.18),
            cornerRadius: AppTheme.compactCornerRadius
        )
        if let image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: label.stringValue) {
            let imageView = NSImageView(image: image)
            imageView.translatesAutoresizingMaskIntoConstraints = false
            imageView.imageScaling = .scaleProportionallyDown
            imageView.contentTintColor = .controlAccentColor
            NSLayoutConstraint.activate([
                imageView.widthAnchor.constraint(equalToConstant: 20),
                imageView.heightAnchor.constraint(equalToConstant: 20)
            ])
            container.addArrangedSubview(imageView)
        }
        container.addArrangedSubview(label)
        return container
    }

    private func makeButton(
        title: String,
        symbolName: String? = nil,
        action: Selector,
        emphasis: ButtonEmphasis = .secondary
    ) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        configureButton(button, title: title, symbolName: symbolName, emphasis: emphasis)
        return button
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settingsManager = MouseSettingsManager()
    private let eventOptimizer = MouseEventOptimizer()
    private let cursorTrailOverlay = CursorTrailOverlay()
    private let cursorSkinOverlay = CursorSkinOverlay()
    private let cursorSmokeOverlay = CursorSmokeOverlay()
    private let cursorAssistOverlay = CursorAssistOverlay()
    private let settingsStore = AppSettingsFileStore.defaultStore()

    private var window: NSWindow!
    private var mouseOptionsWindow: NSWindow?
    private var cursorSkinCropController: CursorSkinCropController?
    private var cursorSmokePlacementController: CursorSmokePlacementController?
    private var cursorSkinUploadID = 0
    private var cursorSmokeUploadID = 0
    private var permissionPollTimer: Timer?
    private var permissionPollDeadline: Date?
    private var pendingRealtimeStart = false
    private var scrollBoostEnabled = false
    private var isRestoringSavedSettings = false
    private var lastSettingsSaveErrorDescription: String?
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
    private let skinSizeSlider = NSSlider(value: defaultCursorSkinSize, minValue: 24, maxValue: 96, target: nil, action: nil)
    private let trailInitialOpacitySlider = NSSlider(
        value: AppSettingsArchive.defaultTrailInitialOpacity,
        minValue: 0.05,
        maxValue: 1.00,
        target: nil,
        action: nil
    )
    private let trailFadeRateSlider = NSSlider(
        value: AppSettingsArchive.defaultTrailFadeRate,
        minValue: 0.25,
        maxValue: 3.00,
        target: nil,
        action: nil
    )
    private let smokeInitialOpacitySlider = NSSlider(
        value: AppSettingsArchive.defaultSmokeInitialOpacity,
        minValue: 0.05,
        maxValue: 1.00,
        target: nil,
        action: nil
    )
    private let smokeFadeRateSlider = NSSlider(
        value: AppSettingsArchive.defaultSmokeFadeRate,
        minValue: 0.25,
        maxValue: 3.00,
        target: nil,
        action: nil
    )
    private let mouseSpeedValueLabel = NSTextField(labelWithString: "")
    private let scrollSpeedValueLabel = NSTextField(labelWithString: "")
    private let scrollGainValueLabel = NSTextField(labelWithString: "")
    private let skinSizeValueLabel = NSTextField(labelWithString: "")
    private let trailInitialOpacityValueLabel = NSTextField(labelWithString: "")
    private let trailFadeRateValueLabel = NSTextField(labelWithString: "")
    private let smokeInitialOpacityValueLabel = NSTextField(labelWithString: "")
    private let smokeFadeRateValueLabel = NSTextField(labelWithString: "")
    private let mouseTrailCheckbox = NSButton(checkboxWithTitle: "鼠标残影", target: nil, action: nil)
    private let cursorSkinCheckbox = NSButton(checkboxWithTitle: "鼠标皮肤", target: nil, action: nil)
    private let cursorSkinReverseFacingCheckbox = NSButton(checkboxWithTitle: "反向朝向", target: nil, action: nil)
    private let cursorAssistCheckbox = NSButton(checkboxWithTitle: "鼠标辅助", target: nil, action: nil)
    private let cursorSmokeCheckbox = NSButton(checkboxWithTitle: "尾焰", target: nil, action: nil)
    private let cursorSmokeIdleCheckbox = NSButton(checkboxWithTitle: "静止显示", target: nil, action: nil)
    private let naturalScrollCheckbox = NSButton(checkboxWithTitle: "自然滚动", target: nil, action: nil)
    private let realtimeButton = NSButton(title: "启动滚动增强", target: nil, action: nil)
    private let skinStatus = NSTextField(labelWithString: "未选择皮肤")
    private let smokeStatus = NSTextField(labelWithString: "未设置尾焰")
    private let effectPreviewImageView = NSImageView()
    private var skinPreviewImageViews: [CursorSkinRole: NSImageView] = [:]
    private var skinPreviewLabels: [CursorSkinRole: NSTextField] = [:]
    private var skinPreviewCards: [CursorSkinRole: NSView] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        cursorSkinOverlay.activeSkinChanged = { [weak self] in
            self?.syncCursorTrailStyle()
            self?.syncCursorSmokeStyle()
            self?.updateSkinPreview()
            self?.updateEffectPreview()
        }
        configureControls()
        buildWindow()
        restoreSavedSettings()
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
        [trailInitialOpacitySlider, trailFadeRateSlider, smokeInitialOpacitySlider, smokeFadeRateSlider].forEach { slider in
            slider.isContinuous = true
            slider.target = self
            slider.action = #selector(effectOpacityChanged)
        }
        [
            mouseTrailCheckbox,
            cursorSkinCheckbox,
            cursorSkinReverseFacingCheckbox,
            cursorAssistCheckbox,
            cursorSmokeCheckbox,
            cursorSmokeIdleCheckbox,
            naturalScrollCheckbox
        ].forEach { checkbox in
            checkbox.controlSize = .regular
            checkbox.font = .systemFont(ofSize: 13, weight: .medium)
        }
        [
            mouseSpeedValueLabel,
            scrollSpeedValueLabel,
            scrollGainValueLabel,
            skinSizeValueLabel,
            trailInitialOpacityValueLabel,
            trailFadeRateValueLabel,
            smokeInitialOpacityValueLabel,
            smokeFadeRateValueLabel
        ].forEach(configureValueLabel)
        syncEffectOpacitySettings()
        updateSliderValueLabels()
    }

    private func configureValueLabel(_ label: NSTextField) {
        label.alignment = .right
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: AppTheme.valueColumnWidth).isActive = true
    }

    private func updateSliderValueLabels() {
        mouseSpeedValueLabel.stringValue = String(
            format: "%.2f",
            locale: Locale(identifier: "en_US_POSIX"),
            mouseSpeedSlider.doubleValue
        )
        scrollSpeedValueLabel.stringValue = String(
            format: "%.2f",
            locale: Locale(identifier: "en_US_POSIX"),
            scrollSpeedSlider.doubleValue
        )
        scrollGainValueLabel.stringValue = String(
            format: "%.2fx",
            locale: Locale(identifier: "en_US_POSIX"),
            scrollGainSlider.doubleValue
        )
        skinSizeValueLabel.stringValue = "\(Int(skinSizeSlider.doubleValue)) px"
        trailInitialOpacityValueLabel.stringValue = percentageText(trailInitialOpacitySlider.doubleValue)
        smokeInitialOpacityValueLabel.stringValue = percentageText(smokeInitialOpacitySlider.doubleValue)
        trailFadeRateValueLabel.stringValue = rateText(trailFadeRateSlider.doubleValue)
        smokeFadeRateValueLabel.stringValue = rateText(smokeFadeRateSlider.doubleValue)
    }

    private func percentageText(_ value: Double) -> String {
        "\(Int((min(max(value, 0), 1) * 100).rounded()))%"
    }

    private func rateText(_ value: Double) -> String {
        String(format: "%.1fx", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            window.makeKeyAndOrderFront(nil)
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        cursorSkinOverlay.stop()
        cursorTrailOverlay.stop()
        cursorSmokeOverlay.stop()
        cursorAssistOverlay.stop()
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
        let root = rootStack()

        addRootSubview(titleBlock(), to: root)
        addRootSubview(permissionSection(), to: root)
        addRootSubview(settingsSection(), to: root)
        addRootSubview(realtimeSection(), to: root)

        detailStatus.font = .systemFont(ofSize: 12)
        detailStatus.textColor = .secondaryLabelColor
        detailStatus.lineBreakMode = .byWordWrapping
        detailStatus.maximumNumberOfLines = 2
        if detailStatus.stringValue.isEmpty {
            detailStatus.stringValue = "建议先确认两个权限，再启动实时增强或写入系统设置。"
        }
        addRootSubview(messageView(for: detailStatus, symbolName: "info.circle"), to: root)

        let view = AppTheme.contentView(containing: root)

        window = makeAppWindow(
            contentRect: NSRect(origin: .zero, size: AppTheme.mainWindowSize),
            title: appName
        )
        window.center()
        window.minSize = NSSize(width: 640, height: 640)
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
    }

    private func titleBlock() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14

        let badge = symbolBadge(systemName: "cursorarrow.motionlines", fallback: "M")

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 5

        let title = NSTextField(labelWithString: "灵动光标")
        title.font = .systemFont(ofSize: 25, weight: .semibold)
        title.textColor = .labelColor

        let subtitle = NSTextField(labelWithString: "用 macOS 辅助功能和输入监控权限增强鼠标体验。")
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor
        subtitle.lineBreakMode = .byWordWrapping
        subtitle.maximumNumberOfLines = 2

        stack.addArrangedSubview(title)
        stack.addArrangedSubview(subtitle)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(badge)
        row.addArrangedSubview(stack)
        row.addArrangedSubview(spacer)
        return row
    }

    private func permissionSection() -> NSView {
        let stack = section(
            title: "权限",
            subtitle: "开启后应用才能监听鼠标事件并让实时增强生效。",
            symbolName: "checkmark.shield"
        )
        addSectionSubview(statusRow(
            title: "辅助功能",
            statusLabel: accessibilityStatus,
            buttonTitle: "授权",
            buttonSymbolName: "lock.open",
            buttonEmphasis: .primary,
            action: #selector(requestAccessibility)
        ), to: stack)
        addSectionSubview(statusRow(
            title: "输入监控",
            statusLabel: inputMonitoringStatus,
            buttonTitle: "授权",
            buttonSymbolName: "lock.open",
            buttonEmphasis: .primary,
            action: #selector(requestInputMonitoring)
        ), to: stack)
        return stack
    }

    private func settingsSection() -> NSView {
        let stack = section(
            title: "系统设置",
            subtitle: "写入 macOS 鼠标速度、滚轮速度和自然滚动偏好。",
            symbolName: "gearshape"
        )
        naturalScrollCheckbox.state = .on

        addSectionSubview(actionRow(
            title: "鼠标选项",
            detail: "打开皮肤、残影、鼠标灵敏度和滚轮灵敏度设置。",
            symbolName: "slider.horizontal.3",
            buttonTitle: "打开",
            buttonSymbolName: "arrow.up.right.square",
            action: #selector(openMouseOptions),
            emphasis: .primary
        ), to: stack)
        addSectionSubview(toggleRow(
            title: "自然滚动",
            detail: "保持与触控板一致的滚动方向。",
            checkbox: naturalScrollCheckbox,
            symbolName: "arrow.up.and.down"
        ), to: stack)

        addSectionSubview(buttonBar([
            makeButton(title: "应用推荐设置", symbolName: "checkmark.circle", action: #selector(applyRecommendedSettings), emphasis: .primary),
            makeButton(title: "恢复默认", symbolName: "arrow.counterclockwise", action: #selector(restoreDefaults))
        ]), to: stack)

        return stack
    }

    private func buildMouseOptionsWindow() -> NSWindow {
        let root = rootStack()

        let titleRow = NSStackView()
        titleRow.orientation = .horizontal
        titleRow.alignment = .centerY
        titleRow.spacing = 14
        titleRow.addArrangedSubview(symbolBadge(systemName: "slider.horizontal.3", fallback: "选"))

        let titleStack = NSStackView()
        titleStack.orientation = .vertical
        titleStack.spacing = 4
        titleStack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let title = NSTextField(labelWithString: "鼠标选项")
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        title.textColor = .labelColor

        let subtitle = NSTextField(labelWithString: "管理皮肤、尾焰、残影和灵敏度。")
        subtitle.font = .systemFont(ofSize: 12)
        subtitle.textColor = .secondaryLabelColor
        subtitle.lineBreakMode = .byWordWrapping
        subtitle.maximumNumberOfLines = 2

        titleStack.addArrangedSubview(title)
        titleStack.addArrangedSubview(subtitle)
        let titleSpacer = NSView()
        titleSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleRow.addArrangedSubview(titleStack)
        titleRow.addArrangedSubview(titleSpacer)
        addRootSubview(titleRow, to: root)

        mouseTrailCheckbox.target = self
        mouseTrailCheckbox.action = #selector(toggleMouseTrail)
        mouseTrailCheckbox.state = cursorTrailOverlay.isEnabled ? .on : .off
        cursorSkinCheckbox.target = self
        cursorSkinCheckbox.action = #selector(toggleCursorSkin)
        cursorSkinCheckbox.state = cursorSkinOverlay.isEnabled ? .on : .off
        cursorSkinReverseFacingCheckbox.target = self
        cursorSkinReverseFacingCheckbox.action = #selector(toggleCursorSkinReverseFacing)
        cursorSkinReverseFacingCheckbox.state = cursorSkinOverlay.isReverseFacingEnabled ? .on : .off
        cursorAssistCheckbox.target = self
        cursorAssistCheckbox.action = #selector(toggleCursorAssist)
        cursorAssistCheckbox.state = cursorAssistOverlay.isEnabled ? .on : .off
        cursorSmokeCheckbox.target = self
        cursorSmokeCheckbox.action = #selector(toggleCursorSmoke)
        cursorSmokeCheckbox.state = cursorSmokeOverlay.isEnabled ? .on : .off
        cursorSmokeIdleCheckbox.target = self
        cursorSmokeIdleCheckbox.action = #selector(toggleCursorSmokeIdle)
        cursorSmokeIdleCheckbox.state = cursorSmokeOverlay.emitsWhenIdle ? .on : .off
        skinSizeSlider.isContinuous = true
        skinSizeSlider.target = self
        skinSizeSlider.action = #selector(skinSizeChanged)
        skinStatus.font = .systemFont(ofSize: 12)
        skinStatus.textColor = .secondaryLabelColor
        skinStatus.lineBreakMode = .byWordWrapping
        skinStatus.maximumNumberOfLines = 2
        smokeStatus.font = .systemFont(ofSize: 12)
        smokeStatus.textColor = .secondaryLabelColor
        smokeStatus.lineBreakMode = .byWordWrapping
        smokeStatus.maximumNumberOfLines = 2
        effectPreviewImageView.imageScaling = .scaleProportionallyUpOrDown
        effectPreviewImageView.wantsLayer = true
        effectPreviewImageView.layer?.backgroundColor = AppTheme.raisedBackgroundColor.cgColor
        effectPreviewImageView.layer?.borderColor = AppTheme.borderColor.cgColor
        effectPreviewImageView.layer?.borderWidth = 1
        effectPreviewImageView.layer?.cornerCurve = .continuous
        effectPreviewImageView.layer?.cornerRadius = AppTheme.cardCornerRadius

        let effectsSection = section(
            title: "光标效果",
            subtitle: "轻量视觉反馈，可按需要叠加到当前光标。",
            symbolName: "sparkles"
        )
        addSectionSubview(toggleRow(
            title: "鼠标残影",
            detail: "给移动轨迹增加轻量视觉反馈。",
            checkbox: mouseTrailCheckbox,
            symbolName: "sparkles"
        ), to: effectsSection)
        addSectionSubview(sliderRow(title: "残影透明度", slider: trailInitialOpacitySlider, valueLabel: trailInitialOpacityValueLabel), to: effectsSection)
        addSectionSubview(sliderRow(title: "残影衰减", slider: trailFadeRateSlider, valueLabel: trailFadeRateValueLabel), to: effectsSection)
        addSectionSubview(toggleRow(
            title: "鼠标辅助",
            detail: "只在真实鼠标点显示橘色定位点。",
            checkbox: cursorAssistCheckbox,
            symbolName: "smallcircle.filled.circle"
        ), to: effectsSection)
        addRootSubview(effectsSection, to: root)

        let skinSection = section(
            title: "鼠标皮肤",
            subtitle: "为正常、加载和忙碌状态上传图片，运行时替换系统光标。",
            symbolName: "cursorarrow"
        )
        addSectionSubview(toggleRow(
            title: "鼠标皮肤",
            detail: "使用上传图片替换当前运行时光标。",
            checkbox: cursorSkinCheckbox,
            symbolName: "cursorarrow"
        ), to: skinSection)
        addSectionSubview(toggleRow(
            title: "反向朝向",
            detail: "移动时让皮肤头部朝向移动方向的反方向。",
            checkbox: cursorSkinReverseFacingCheckbox,
            symbolName: "arrow.triangle.2.circlepath"
        ), to: skinSection)
        addSectionSubview(skinUploadRow(), to: skinSection)
        addSectionSubview(skinPreviewRow(), to: skinSection)
        addSectionSubview(sliderRow(title: "皮肤大小", slider: skinSizeSlider, valueLabel: skinSizeValueLabel), to: skinSection)
        addSectionSubview(messageView(for: skinStatus, symbolName: "info.circle"), to: skinSection)
        addRootSubview(skinSection, to: root)

        let smokeSection = section(
            title: "尾焰",
            subtitle: "上传尾焰图片并选择发出点，适合更强的视觉反馈。",
            symbolName: "flame"
        )
        addSectionSubview(actionRow(
            title: "设置尾焰",
            detail: "上传尾焰图片，再在当前鼠标预览上选择尾焰左上角的发出点。",
            symbolName: "flame",
            buttonTitle: "上传",
            buttonSymbolName: "photo",
            action: #selector(selectCursorSmokeImage),
            emphasis: .primary
        ), to: smokeSection)
        addSectionSubview(toggleRow(
            title: "尾焰",
            detail: "让选择的尾焰图片从鼠标发出点飘出。",
            checkbox: cursorSmokeCheckbox,
            symbolName: "flame.fill"
        ), to: smokeSection)
        addSectionSubview(toggleRow(
            title: "静止显示",
            detail: "鼠标不动时仍持续显示尾焰。",
            checkbox: cursorSmokeIdleCheckbox,
            symbolName: "pause.circle"
        ), to: smokeSection)
        addSectionSubview(sliderRow(title: "尾焰透明度", slider: smokeInitialOpacitySlider, valueLabel: smokeInitialOpacityValueLabel), to: smokeSection)
        addSectionSubview(sliderRow(title: "尾焰衰减", slider: smokeFadeRateSlider, valueLabel: smokeFadeRateValueLabel), to: smokeSection)
        addSectionSubview(effectPreviewRow(), to: smokeSection)
        addSectionSubview(messageView(for: smokeStatus, symbolName: "info.circle"), to: smokeSection)
        addRootSubview(smokeSection, to: root)

        let sensitivitySection = section(
            title: "灵敏度",
            subtitle: "调整后会同步到实时增强；应用设置会写入系统偏好。",
            symbolName: "slider.horizontal.3"
        )
        addSectionSubview(sliderRow(title: "鼠标灵敏度", slider: mouseSpeedSlider, valueLabel: mouseSpeedValueLabel), to: sensitivitySection)
        addSectionSubview(sliderRow(title: "滚轮灵敏度", slider: scrollSpeedSlider, valueLabel: scrollSpeedValueLabel), to: sensitivitySection)

        addSectionSubview(buttonBar([
            makeButton(title: "应用设置", symbolName: "checkmark.circle", action: #selector(applyRecommendedSettings), emphasis: .primary),
            makeButton(title: "恢复默认", symbolName: "arrow.counterclockwise", action: #selector(restoreDefaults))
        ]), to: sensitivitySection)
        addRootSubview(sensitivitySection, to: root)

        optionsStatus.font = .systemFont(ofSize: 12)
        optionsStatus.textColor = .secondaryLabelColor
        optionsStatus.lineBreakMode = .byWordWrapping
        optionsStatus.maximumNumberOfLines = 2
        if optionsStatus.stringValue.isEmpty {
            optionsStatus.stringValue = "滑杆会实时影响当前会话；点击应用设置会写入系统偏好。"
        }
        addRootSubview(messageView(for: optionsStatus, symbolName: "info.circle"), to: root)

        let view = scrollableContentView(containing: root)

        let optionsWindow = makeAppWindow(
            contentRect: NSRect(origin: .zero, size: AppTheme.optionsWindowSize),
            title: "鼠标选项"
        )
        optionsWindow.center()
        optionsWindow.isReleasedWhenClosed = false
        optionsWindow.minSize = NSSize(width: 660, height: 620)
        optionsWindow.contentView = view
        return optionsWindow
    }

    private func makeAppWindow(contentRect: NSRect, title: String) -> NSWindow {
        let appWindow = NSWindow(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        appWindow.isReleasedWhenClosed = false
        appWindow.title = title
        AppTheme.configureWindow(appWindow)
        return appWindow
    }

    private func realtimeSection() -> NSView {
        let stack = section(
            title: "实时增强",
            subtitle: "在当前进程里放大鼠标移动和滚轮事件，不需要重启系统。",
            symbolName: "bolt.horizontal"
        )
        addSectionSubview(statusRow(
            title: "事件监听",
            statusLabel: eventTapStatus,
            buttonTitle: "刷新",
            buttonSymbolName: "arrow.clockwise",
            action: #selector(refreshStatusesAction)
        ), to: stack)
        addSectionSubview(sliderRow(title: "滚动增益", slider: scrollGainSlider, valueLabel: scrollGainValueLabel), to: stack)

        realtimeButton.target = self
        realtimeButton.action = #selector(toggleRealtimeScroll)
        configureButton(realtimeButton, title: "启动滚动增强", symbolName: "play.circle", emphasis: .primary)
        addSectionSubview(buttonBar([realtimeButton]), to: stack)

        return stack
    }

    private func effectPreviewRow() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        AppTheme.styleControlRow(row)

        let label = NSTextField(labelWithString: "效果预览")
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: AppTheme.labelColumnWidth).isActive = true

        effectPreviewImageView.widthAnchor.constraint(equalToConstant: 276).isActive = true
        effectPreviewImageView.heightAnchor.constraint(equalToConstant: 96).isActive = true
        updateEffectPreview()

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(label)
        row.addArrangedSubview(effectPreviewImageView)
        row.addArrangedSubview(spacer)
        return row
    }

    private func rootStack() -> NSStackView {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 16
        root.edgeInsets = AppTheme.rootInsets
        return root
    }

    private func scrollableContentView(containing root: NSView) -> NSView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        root.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = root
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            root.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            root.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor)
        ])

        return AppTheme.contentView(containing: scrollView)
    }

    private func addRootSubview(_ view: NSView, to stack: NSStackView) {
        addFullWidthArrangedSubview(
            view,
            to: stack,
            horizontalInsets: horizontalInsets(AppTheme.rootInsets)
        )
    }

    private func addSectionSubview(_ view: NSView, to stack: NSStackView) {
        addFullWidthArrangedSubview(
            view,
            to: stack,
            horizontalInsets: horizontalInsets(AppTheme.sectionInsets)
        )
    }

    private func section(title: String, subtitle: String? = nil, symbolName: String? = nil) -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = AppTheme.sectionInsets
        AppTheme.styleCard(stack)

        let header = NSStackView()
        header.orientation = .horizontal
        header.alignment = .top
        header.spacing = 10

        if let symbolName, let icon = smallSymbolView(systemName: symbolName, accessibilityDescription: title) {
            header.addArrangedSubview(icon)
        }

        let copy = NSStackView()
        copy.orientation = .vertical
        copy.alignment = .width
        copy.spacing = 3
        copy.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .labelColor
        copy.addArrangedSubview(label)

        if let subtitle {
            let subtitleLabel = NSTextField(labelWithString: subtitle)
            subtitleLabel.font = .systemFont(ofSize: 12)
            subtitleLabel.textColor = .secondaryLabelColor
            subtitleLabel.lineBreakMode = .byWordWrapping
            subtitleLabel.maximumNumberOfLines = 2
            subtitleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
            copy.addArrangedSubview(subtitleLabel)
        }

        header.addArrangedSubview(copy)
        addSectionSubview(header, to: stack)
        return stack
    }

    private func messageView(for label: NSTextField, symbolName: String) -> NSView {
        let container = NSStackView()
        container.orientation = .horizontal
        container.alignment = .top
        container.spacing = 8
        container.edgeInsets = NSEdgeInsets(top: 9, left: 12, bottom: 9, right: 12)
        AppTheme.styleCard(
            container,
            backgroundColor: AppTheme.messageBackgroundColor,
            borderColor: NSColor.controlAccentColor.withAlphaComponent(0.18),
            cornerRadius: AppTheme.compactCornerRadius
        )
        if let icon = smallSymbolView(systemName: symbolName, accessibilityDescription: label.stringValue) {
            container.addArrangedSubview(icon)
        }
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        container.addArrangedSubview(label)
        return container
    }

    private func toggleRow(title: String, detail: String, checkbox: NSButton, symbolName: String) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        AppTheme.styleControlRow(row)

        if let icon = smallSymbolView(systemName: symbolName, accessibilityDescription: title) {
            row.addArrangedSubview(icon)
        }

        let copy = NSStackView()
        copy.orientation = .vertical
        copy.alignment = .leading
        copy.spacing = 2
        copy.setContentHuggingPriority(.defaultLow, for: .horizontal)
        copy.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = .labelColor
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let detailLabel = NSTextField(labelWithString: detail)
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.maximumNumberOfLines = 2
        detailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        copy.addArrangedSubview(titleLabel)
        copy.addArrangedSubview(detailLabel)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        checkbox.title = ""
        checkbox.setAccessibilityLabel(title)
        checkbox.setContentCompressionResistancePriority(.required, for: .horizontal)

        row.addArrangedSubview(copy)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(checkbox)
        return row
    }

    private func actionRow(
        title: String,
        detail: String,
        symbolName: String,
        buttonTitle: String,
        buttonSymbolName: String,
        action: Selector,
        emphasis: ButtonEmphasis = .secondary
    ) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        AppTheme.styleControlRow(row)

        if let icon = smallSymbolView(systemName: symbolName, accessibilityDescription: title) {
            row.addArrangedSubview(icon)
        }

        let copy = NSStackView()
        copy.orientation = .vertical
        copy.alignment = .width
        copy.spacing = 2
        copy.setContentHuggingPriority(.defaultLow, for: .horizontal)
        copy.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = .labelColor
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let detailLabel = NSTextField(labelWithString: detail)
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.maximumNumberOfLines = 2
        detailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        copy.addArrangedSubview(titleLabel)
        copy.addArrangedSubview(detailLabel)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(copy)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(makeButton(
            title: buttonTitle,
            symbolName: buttonSymbolName,
            action: action,
            emphasis: emphasis
        ))
        return row
    }

    private func buttonBar(_ buttons: [NSButton]) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 34).isActive = true

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(spacer)

        for button in buttons {
            row.addArrangedSubview(button)
        }

        return row
    }

    private func skinUploadRow() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 10
        row.alignment = .centerY
        row.distribution = .fillEqually
        row.addArrangedSubview(makeButton(title: "上传正常", symbolName: "cursorarrow", action: #selector(selectNormalCursorSkinImage)))
        row.addArrangedSubview(makeButton(title: "上传加载", symbolName: "hourglass", action: #selector(selectLoadingCursorSkinImage)))
        row.addArrangedSubview(makeButton(title: "上传忙碌", symbolName: "timer", action: #selector(selectBusyCursorSkinImage)))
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
        stack.spacing = 8
        stack.alignment = .centerX
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        AppTheme.styleCard(
            stack,
            backgroundColor: AppTheme.raisedBackgroundColor,
            borderColor: AppTheme.borderColor,
            cornerRadius: AppTheme.compactCornerRadius
        )

        let imageView = NSImageView()
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.backgroundColor = AppTheme.subtleBackgroundColor.cgColor
        imageView.layer?.borderColor = NSColor.separatorColor.cgColor
        imageView.layer?.borderWidth = 1
        imageView.layer?.cornerCurve = .continuous
        imageView.layer?.cornerRadius = 8
        imageView.widthAnchor.constraint(equalToConstant: 58).isActive = true
        imageView.heightAnchor.constraint(equalToConstant: 58).isActive = true

        let label = NSTextField(labelWithString: role.title)
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail

        skinPreviewImageViews[role] = imageView
        skinPreviewLabels[role] = label
        skinPreviewCards[role] = stack

        stack.addArrangedSubview(imageView)
        stack.addArrangedSubview(label)
        return stack
    }

    private func statusRow(
        title: String,
        statusLabel: NSTextField,
        buttonTitle: String,
        buttonSymbolName: String,
        buttonEmphasis: ButtonEmphasis = .secondary,
        action: Selector
    ) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        AppTheme.styleControlRow(row)

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: AppTheme.labelColumnWidth).isActive = true

        statusLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 74).isActive = true
        statusLabel.heightAnchor.constraint(equalToConstant: 24).isActive = true
        statusLabel.lineBreakMode = .byTruncatingTail
        AppTheme.stylePill(
            statusLabel,
            foregroundColor: .secondaryLabelColor,
            backgroundColor: AppTheme.subtleBackgroundColor
        )

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(label)
        row.addArrangedSubview(statusLabel)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(makeButton(title: buttonTitle, symbolName: buttonSymbolName, action: action, emphasis: buttonEmphasis))
        return row
    }

    private func sliderRow(title: String, slider: NSSlider, valueLabel: NSTextField? = nil) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        AppTheme.styleControlRow(row)

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: AppTheme.labelColumnWidth).isActive = true

        slider.controlSize = .small
        slider.widthAnchor.constraint(greaterThanOrEqualToConstant: valueLabel == nil ? 300 : 230).isActive = true
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(label)
        row.addArrangedSubview(slider)
        if let valueLabel {
            row.addArrangedSubview(valueLabel)
        }
        return row
    }

    private func makeButton(
        title: String,
        symbolName: String? = nil,
        action: Selector,
        emphasis: ButtonEmphasis = .secondary
    ) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        configureButton(button, title: title, symbolName: symbolName, emphasis: emphasis)
        return button
    }

    private func smallSymbolView(systemName: String, accessibilityDescription: String) -> NSImageView? {
        guard let image = NSImage(systemSymbolName: systemName, accessibilityDescription: accessibilityDescription) else {
            return nil
        }

        let imageView = NSImageView(image: image)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.imageScaling = .scaleProportionallyDown
        imageView.contentTintColor = .controlAccentColor
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalToConstant: 20),
            imageView.heightAnchor.constraint(equalToConstant: 20)
        ])
        return imageView
    }

    private func symbolBadge(systemName: String, fallback: String) -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        AppTheme.styleCard(
            container,
            backgroundColor: AppTheme.accentBackgroundColor,
            borderColor: NSColor.controlAccentColor.withAlphaComponent(0.35),
            cornerRadius: AppTheme.cardCornerRadius
        )
        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: 44),
            container.heightAnchor.constraint(equalToConstant: 44)
        ])

        if let image = NSImage(systemSymbolName: systemName, accessibilityDescription: fallback) {
            let imageView = NSImageView(image: image)
            imageView.imageScaling = .scaleProportionallyDown
            imageView.contentTintColor = .controlAccentColor
            container.addSubview(imageView)
            imageView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                imageView.widthAnchor.constraint(equalToConstant: 24),
                imageView.heightAnchor.constraint(equalToConstant: 24),
                imageView.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                imageView.centerYAnchor.constraint(equalTo: container.centerYAnchor)
            ])
        } else {
            let label = NSTextField(labelWithString: fallback)
            label.alignment = .center
            label.font = .systemFont(ofSize: 14, weight: .bold)
            label.textColor = .controlAccentColor
            container.addSubview(label)
            label.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                label.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                label.centerYAnchor.constraint(equalTo: container.centerYAnchor)
            ])
        }

        return container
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
        cursorSkinReverseFacingCheckbox.state = cursorSkinOverlay.isReverseFacingEnabled ? .on : .off
        cursorAssistCheckbox.state = cursorAssistOverlay.isEnabled ? .on : .off
        cursorSmokeCheckbox.state = cursorSmokeOverlay.isEnabled ? .on : .off
        cursorSmokeIdleCheckbox.state = cursorSmokeOverlay.emitsWhenIdle ? .on : .off
        updateSliderValueLabels()
        updateSkinStatus()
        updateSmokeStatus()
        updateEffectPreview()
        showDetail("已打开鼠标选项。")
        showOptionsDetail("鼠标选项已刷新。")
        mouseOptionsWindow?.orderFrontRegardless()
        mouseOptionsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func skinSummary() -> String {
        CursorSkinRole.allCases.map { role in
            "\(role.title)\(cursorSkinOverlay.hasImage(for: role) ? "已设置" : "未设置")"
        }.joined(separator: "  ")
    }

    private func updateSkinStatus(prefix: String? = nil) {
        updateSliderValueLabels()
        let size = Int(skinSizeSlider.doubleValue)
        let facingText = cursorSkinOverlay.isReverseFacingEnabled ? "，反向朝向已开启" : ""
        if let prefix {
            skinStatus.stringValue = "\(prefix)，\(skinSummary())，大小 \(size)\(facingText)"
        } else {
            skinStatus.stringValue = "\(skinSummary())，大小 \(size)\(facingText)"
        }
        updateSkinPreview()
    }

    private func updateSmokeStatus(prefix: String? = nil) {
        updateSliderValueLabels()
        let base: String
        if let emitterPoint = cursorSmokeOverlay.currentEmitterPoint {
            let x = Int((emitterPoint.x * 100).rounded())
            let y = Int((emitterPoint.y * 100).rounded())
            base = "尾焰已设置，发出点按左上角对齐：横向 \(x)%，纵向 \(y)%"
        } else {
            base = "未设置尾焰"
        }

        if let prefix {
            smokeStatus.stringValue = "\(prefix)，\(base)"
        } else {
            smokeStatus.stringValue = base
        }
        updateEffectPreview()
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
            skinPreviewCards[role]?.layer?.backgroundColor = (isCurrent ? AppTheme.accentBackgroundColor : AppTheme.raisedBackgroundColor).cgColor
            skinPreviewCards[role]?.layer?.borderColor = (isCurrent ? NSColor.controlAccentColor : AppTheme.borderColor).cgColor
            skinPreviewCards[role]?.layer?.borderWidth = isCurrent ? 1.5 : 1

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
        updateEffectPreview()
    }

    private func updateEffectPreview() {
        effectPreviewImageView.image = CursorEffectPreviewRenderer.makePreview(
            cursorImage: currentCursorPreviewImage(),
            smokeImage: cursorSmokeOverlay.currentSmokeImage,
            emitterPoint: cursorSmokeOverlay.currentEmitterPoint,
            trailInitialOpacity: trailInitialOpacitySlider.doubleValue,
            smokeInitialOpacity: smokeInitialOpacitySlider.doubleValue
        )
    }

    private func currentCursorPreviewImage() -> NSImage? {
        if let image = cursorSkinOverlay.currentCursorImage {
            return image
        }

        if let image = cursorSkinOverlay.cursorImage(for: .normal) {
            return image
        }

        return (NSCursor.currentSystem ?? NSCursor.current).image
    }

    private func syncCursorTrailStyle() {
        if cursorSkinOverlay.isEnabled, let image = cursorSkinOverlay.currentCursorImage {
            cursorTrailOverlay.setCustomCursorImage(image, displaySize: cursorSkinOverlay.displaySize)
        } else {
            cursorTrailOverlay.setCustomCursorImage(nil, displaySize: CGFloat(skinSizeSlider.doubleValue))
        }
    }

    private func syncCursorSmokeStyle() {
        if cursorSkinOverlay.isEnabled, cursorSkinOverlay.currentCursorImage != nil {
            cursorSmokeOverlay.cursorDisplaySize = cursorSkinOverlay.displaySize
            cursorSmokeOverlay.cursorHotSpot = .zero
        } else {
            let cursor = NSCursor.currentSystem ?? NSCursor.current
            let imageSize = cursor.image.size
            let displaySide = max(max(imageSize.width, imageSize.height), 1)
            cursorSmokeOverlay.cursorDisplaySize = displaySide
            cursorSmokeOverlay.cursorHotSpot = CGPoint(
                x: cursor.hotSpot.x * displaySide / max(imageSize.width, 1),
                y: cursor.hotSpot.y * displaySide / max(imageSize.height, 1)
            )
        }
    }

    private func syncEffectOpacitySettings() {
        cursorTrailOverlay.setOpacitySettings(
            initialOpacity: trailInitialOpacitySlider.doubleValue,
            fadeRate: trailFadeRateSlider.doubleValue
        )
        cursorSmokeOverlay.setOpacitySettings(
            initialOpacity: smokeInitialOpacitySlider.doubleValue,
            fadeRate: smokeFadeRateSlider.doubleValue
        )
    }

    @objc private func effectOpacityChanged() {
        updateSliderValueLabels()
        syncEffectOpacitySettings()
        updateEffectPreview()
        saveCurrentSettings()
    }

    @objc private func toggleMouseTrail() {
        if mouseTrailCheckbox.state == .on {
            syncEffectOpacitySettings()
            syncCursorTrailStyle()
            cursorTrailOverlay.start()
            showDetail("鼠标残影已开启。")
            showOptionsDetail("鼠标残影已开启。")
        } else {
            cursorTrailOverlay.stop()
            showDetail("鼠标残影已关闭。")
            showOptionsDetail("鼠标残影已关闭。")
        }
        updateEffectPreview()
        saveCurrentSettings()
    }

    @objc private func toggleCursorAssist() {
        if cursorAssistCheckbox.state == .on {
            cursorAssistOverlay.start()
            showDetail("鼠标辅助已开启。")
            showOptionsDetail("鼠标辅助已开启，只显示橘色定位点。")
        } else {
            cursorAssistOverlay.stop()
            showDetail("鼠标辅助已关闭。")
            showOptionsDetail("鼠标辅助已关闭。")
        }
        saveCurrentSettings()
    }

    @objc private func toggleCursorSmoke() {
        if cursorSmokeCheckbox.state == .on {
            guard cursorSmokeOverlay.hasConfiguration else {
                cursorSmokeCheckbox.state = .off
                showDetail("请先上传尾焰图片并选择发出点。")
                showOptionsDetail("请先设置尾焰。")
                selectCursorSmokeImage()
                return
            }

            syncCursorSmokeStyle()
            syncEffectOpacitySettings()
            cursorSmokeOverlay.emitsWhenIdle = cursorSmokeIdleCheckbox.state == .on
            cursorSmokeOverlay.start()
            updateSmokeStatus(prefix: "尾焰已开启")
            showDetail("尾焰已开启。")
            showOptionsDetail("尾焰已开启。")
        } else {
            cursorSmokeOverlay.stop()
            updateSmokeStatus(prefix: "尾焰已关闭")
            showDetail("尾焰已关闭。")
            showOptionsDetail("尾焰已关闭。")
        }
        saveCurrentSettings()
    }

    @objc private func toggleCursorSmokeIdle() {
        cursorSmokeOverlay.emitsWhenIdle = cursorSmokeIdleCheckbox.state == .on
        updateSmokeStatus(prefix: cursorSmokeOverlay.emitsWhenIdle ? "静止尾焰已开启" : "静止尾焰已关闭")
        saveCurrentSettings()
    }

    @objc private func selectCursorSmokeImage() {
        cursorSmokeUploadID += 1
        let uploadID = cursorSmokeUploadID
        let shouldResumeSkinAfterUpload = cursorSkinOverlay.isEnabled
        if shouldResumeSkinAfterUpload {
            cursorSkinOverlay.pauseForModal()
            cursorSkinCheckbox.state = .on
        }
        updateSmokeStatus(prefix: "正在选择尾焰图片")

        let panel = NSOpenPanel()
        panel.title = "选择尾焰图片"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]

        guard panel.runModal() == .OK else {
            resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
            updateSmokeStatus()
            return
        }

        guard let url = panel.url, let image = NSImage(contentsOf: url) else {
            resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
            showDetail("无法读取这张尾焰图片，请换一张 PNG 或 JPG。")
            showOptionsDetail("无法读取尾焰图片。")
            updateSmokeStatus()
            return
        }

        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
            showDetail("无法读取这张尾焰图片，请换一张 PNG 或 JPG。")
            showOptionsDetail("无法读取尾焰图片。")
            updateSmokeStatus()
            return
        }

        let preparedSmoke = CursorSkinCropController.preparedCutoutImage(from: cgImage)
        updateSmokeStatus(prefix: "请点击尾焰发出点")
        showOptionsDetail("请在当前鼠标预览中点击尾焰图片左上角要对齐的位置。")

        let placementController = CursorSmokePlacementController(
            cursorImage: currentCursorPreviewImage(),
            smokeImage: preparedSmoke.image,
            statusPrefix: preparedSmoke.statusPrefix,
            applyHandler: { [weak self] smokeImage, emitterPoint in
                guard let self else {
                    return
                }

                cursorSmokeUploadID += 1
                cursorSmokePlacementController = nil
                resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
                applyCursorSmoke(smokeImage, emitterPoint: emitterPoint, statusPrefix: preparedSmoke.statusPrefix)
            },
            cancelHandler: { [weak self] in
                guard let self else {
                    return
                }

                cursorSmokeUploadID += 1
                cursorSmokePlacementController = nil
                resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
                updateSmokeStatus()
            }
        )

        guard uploadID == cursorSmokeUploadID else {
            resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
            return
        }

        cursorSmokePlacementController = placementController
        placementController.show()
    }

    private func applyCursorSmoke(
        _ image: NSImage,
        emitterPoint: CursorSmokeEmitterPoint,
        statusPrefix: String? = nil
    ) {
        syncCursorSmokeStyle()
        syncEffectOpacitySettings()
        cursorSmokeOverlay.replaceConfiguration(image: image, emitterPoint: emitterPoint)
        cursorSmokeOverlay.emitsWhenIdle = cursorSmokeIdleCheckbox.state == .on
        cursorSmokeCheckbox.state = .on
        cursorSmokeOverlay.start()
        updateSmokeStatus(prefix: statusPrefix?.isEmpty == false ? statusPrefix : "尾焰已应用")
        showDetail("尾焰已应用。")
        showOptionsDetail("尾焰已应用，发出点按尾焰图片左上角对齐。")
        saveCurrentSettings()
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
            applyCursorSkin(croppedImage, for: role)
        }, cancelHandler: { [weak self] in
            guard let self else {
                return
            }

            cursorSkinUploadID += 1
            cursorSkinCropController = nil
            resumeCursorSkinAfterUploadIfNeeded(shouldResumeSkinAfterUpload)
        }) { [weak self] cropController in
            guard let self, uploadID == cursorSkinUploadID else {
                return
            }

            cursorSkinCropController = cropController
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
                syncCursorSmokeStyle()
                showDetail("鼠标皮肤已开启。")
                showOptionsDetail("鼠标皮肤已开启。")
            } catch {
                cursorSkinCheckbox.state = .off
                syncCursorTrailStyle()
                syncCursorSmokeStyle()
                showDetail("开启鼠标皮肤失败：\(error.localizedDescription)")
                showOptionsDetail("开启失败：\(error.localizedDescription)")
            }
        } else {
            cursorSkinOverlay.stop()
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            showDetail("鼠标皮肤已关闭。")
            showOptionsDetail("鼠标皮肤已关闭。")
        }
        updateEffectPreview()
        saveCurrentSettings()
    }

    @objc private func toggleCursorSkinReverseFacing() {
        let isEnabled = cursorSkinReverseFacingCheckbox.state == .on
        cursorSkinOverlay.isReverseFacingEnabled = isEnabled
        updateSkinStatus(prefix: isEnabled ? "反向朝向已开启" : "反向朝向已关闭")
        showDetail(isEnabled ? "鼠标皮肤会面向移动反方向。" : "鼠标皮肤已恢复默认朝向。")
        showOptionsDetail(isEnabled ? "反向朝向已开启。" : "反向朝向已关闭。")
        saveCurrentSettings()
    }

    @objc private func skinSizeChanged() {
        cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
        syncCursorTrailStyle()
        syncCursorSmokeStyle()
        updateSliderValueLabels()
        updateSkinStatus()
        saveCurrentSettings()
    }

    private func applyCursorSkin(_ image: NSImage, for role: CursorSkinRole) {
        cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
        cursorSkinOverlay.setImage(image, for: role)

        guard role == .normal || cursorSkinOverlay.hasImage else {
            cursorSkinCheckbox.state = .off
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            updateSkinStatus(prefix: "已保存\(role.title)皮肤，请再上传正常皮肤")
            showDetail("已保存\(role.title)皮肤；开启前还需要上传正常皮肤。")
            showOptionsDetail("请再上传正常皮肤。")
            saveCurrentSettings()
            return
        }

        cursorSkinCheckbox.state = .on
        updateSkinStatus(prefix: "已应用\(role.title)皮肤")

        do {
            try cursorSkinOverlay.start()
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            showDetail("\(role.title)鼠标皮肤已应用。")
            showOptionsDetail("\(role.title)鼠标皮肤已应用。")
        } catch {
            cursorSkinCheckbox.state = .off
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            showDetail("应用\(role.title)鼠标皮肤失败：\(error.localizedDescription)")
            showOptionsDetail("应用失败：\(error.localizedDescription)")
        }
        saveCurrentSettings()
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
            saveCurrentSettings()
        } catch {
            showDetail("应用失败：\(error.localizedDescription)")
            showOptionsDetail("应用失败：\(error.localizedDescription)")
        }
    }

    @objc private func restoreDefaults() {
        do {
            cursorTrailOverlay.stop()
            cursorSkinOverlay.stop()
            cursorSmokeOverlay.stop()
            cursorAssistOverlay.stop()
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            eventOptimizer.stop()
            pendingRealtimeStart = false
            scrollBoostEnabled = false
            mouseSpeedSlider.doubleValue = defaultMouseSpeed
            scrollSpeedSlider.doubleValue = defaultScrollSpeed
            scrollGainSlider.doubleValue = 1.25
            skinSizeSlider.doubleValue = defaultCursorSkinSize
            trailInitialOpacitySlider.doubleValue = AppSettingsArchive.defaultTrailInitialOpacity
            trailFadeRateSlider.doubleValue = AppSettingsArchive.defaultTrailFadeRate
            smokeInitialOpacitySlider.doubleValue = AppSettingsArchive.defaultSmokeInitialOpacity
            smokeFadeRateSlider.doubleValue = AppSettingsArchive.defaultSmokeFadeRate
            cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
            naturalScrollCheckbox.state = .on
            mouseTrailCheckbox.state = .off
            cursorSkinCheckbox.state = .off
            cursorSkinReverseFacingCheckbox.state = .off
            cursorSkinOverlay.isReverseFacingEnabled = false
            cursorAssistCheckbox.state = .off
            cursorSmokeCheckbox.state = .off
            cursorSmokeIdleCheckbox.state = .off
            cursorSmokeOverlay.emitsWhenIdle = false
            syncEffectOpacitySettings()
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            updateSliderValueLabels()
            updateSkinStatus()
            updateSmokeStatus(prefix: "已恢复默认")
            updateEffectPreview()
            try settingsManager.restoreDefaults()
            saveCurrentSettings()
            showDetail("已关闭鼠标残影、尾焰和鼠标辅助，并把当前会话的灵敏度恢复到默认档位。")
            showOptionsDetail("已关闭鼠标效果并恢复默认灵敏度。")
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
        saveCurrentSettings()
    }

    @objc private func refreshStatusesAction() {
        refreshStatuses()
    }

    private func refreshStatuses() {
        updateSliderValueLabels()
        setStatus(accessibilityStatus, ok: PermissionCenter.hasAccessibility)
        setStatus(inputMonitoringStatus, ok: PermissionCenter.hasInputMonitoring)
        setStatus(
            eventTapStatus,
            ok: eventOptimizer.isRunning,
            okText: "运行中",
            waitingText: "未启动",
            waitingColor: .secondaryLabelColor
        )
        configureButton(
            realtimeButton,
            title: scrollBoostEnabled ? "停止滚动增强" : "启动滚动增强",
            symbolName: scrollBoostEnabled ? "pause.circle" : "play.circle",
            emphasis: scrollBoostEnabled ? .secondary : .primary
        )
    }

    @objc private func liveSensitivityChanged() {
        updateSliderValueLabels()
        updateRealtimeGainsFromSliders()

        if shouldRunRealtimeOptimizer {
            applyLiveSensitivityAfterUserChange()
        } else {
            stopRealtimeOptimizerIfNoLiveChanges()
            showOptionsDetail("灵敏度已回到默认实时倍率。")
        }
        saveCurrentSettings()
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

    private func setStatus(
        _ label: NSTextField,
        ok: Bool,
        okText: String = "已授权",
        waitingText: String = "未授权",
        waitingColor: NSColor = .systemOrange
    ) {
        let foregroundColor = ok ? NSColor.systemGreen : waitingColor
        label.stringValue = ok ? okText : waitingText
        AppTheme.stylePill(
            label,
            foregroundColor: foregroundColor,
            backgroundColor: foregroundColor.withAlphaComponent(ok ? 0.14 : 0.16)
        )
    }

    private func showDetail(_ message: String) {
        detailStatus.stringValue = message
    }

    private func showOptionsDetail(_ message: String) {
        optionsStatus.stringValue = message
    }

    private func restoreSavedSettings() {
        isRestoringSavedSettings = true
        defer {
            isRestoringSavedSettings = false
            updateSliderValueLabels()
            syncEffectOpacitySettings()
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            updateSkinStatus()
            updateSmokeStatus()
            updateEffectPreview()
            refreshStatuses()
        }

        guard let archive = try? settingsStore.load() else {
            return
        }

        if archive.cursorSkinEnabled {
            cursorSkinOverlay.repairPersistedCursorRegistration()
        }

        mouseSpeedSlider.doubleValue = clamped(archive.mouseSpeed, min: mouseSpeedSlider.minValue, max: mouseSpeedSlider.maxValue)
        scrollSpeedSlider.doubleValue = clamped(archive.scrollSpeed, min: scrollSpeedSlider.minValue, max: scrollSpeedSlider.maxValue)
        scrollGainSlider.doubleValue = clamped(archive.scrollGain, min: scrollGainSlider.minValue, max: scrollGainSlider.maxValue)
        skinSizeSlider.doubleValue = clamped(archive.skinSize, min: skinSizeSlider.minValue, max: skinSizeSlider.maxValue)
        trailInitialOpacitySlider.doubleValue = clamped(
            archive.trailInitialOpacity,
            min: trailInitialOpacitySlider.minValue,
            max: trailInitialOpacitySlider.maxValue
        )
        trailFadeRateSlider.doubleValue = clamped(
            archive.trailFadeRate,
            min: trailFadeRateSlider.minValue,
            max: trailFadeRateSlider.maxValue
        )
        smokeInitialOpacitySlider.doubleValue = clamped(
            archive.smokeInitialOpacity,
            min: smokeInitialOpacitySlider.minValue,
            max: smokeInitialOpacitySlider.maxValue
        )
        smokeFadeRateSlider.doubleValue = clamped(
            archive.smokeFadeRate,
            min: smokeFadeRateSlider.minValue,
            max: smokeFadeRateSlider.maxValue
        )
        naturalScrollCheckbox.state = archive.naturalScrollEnabled ? .on : .off
        mouseTrailCheckbox.state = archive.mouseTrailEnabled ? .on : .off
        cursorSkinCheckbox.state = archive.cursorSkinEnabled ? .on : .off
        cursorSkinReverseFacingCheckbox.state = archive.cursorSkinReverseFacingEnabled == true ? .on : .off
        cursorSkinOverlay.isReverseFacingEnabled = archive.cursorSkinReverseFacingEnabled == true
        cursorAssistCheckbox.state = archive.cursorAssistEnabled ? .on : .off
        cursorSmokeCheckbox.state = archive.cursorSmokeEnabled ? .on : .off
        cursorSmokeIdleCheckbox.state = archive.cursorSmokeIdleEnabled ? .on : .off
        scrollBoostEnabled = archive.scrollBoostEnabled

        let restoredSkinImages = archive.cursorSkinImageDataByRole.reduce(into: [CursorSkinRole: NSImage]()) { result, item in
            guard let role = CursorSkinRole(rawValue: item.key), let image = NSImage(data: item.value) else {
                return
            }

            result[role] = CursorSkinCropController.preparedCursorSkinImage(from: image)
        }
        cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
        cursorSkinOverlay.replaceImages(restoredSkinImages)

        let smokeImage = archive.cursorSmokeImageData.flatMap(NSImage.init(data:))
        cursorSmokeOverlay.replaceConfiguration(image: smokeImage, emitterPoint: archive.cursorSmokeEmitterPoint)
        cursorSmokeOverlay.emitsWhenIdle = archive.cursorSmokeIdleEnabled
        syncEffectOpacitySettings()
        syncCursorTrailStyle()
        syncCursorSmokeStyle()

        if archive.mouseTrailEnabled {
            cursorTrailOverlay.start()
        }

        if archive.cursorSkinEnabled, cursorSkinOverlay.hasImage {
            do {
                try cursorSkinOverlay.start()
            } catch {
                cursorSkinCheckbox.state = .off
            }
        }

        if archive.cursorAssistEnabled {
            cursorAssistOverlay.start()
        }

        if archive.cursorSmokeEnabled, cursorSmokeOverlay.hasConfiguration {
            cursorSmokeOverlay.start()
        }

        updateRealtimeGainsFromSliders()
        if shouldRunRealtimeOptimizer, PermissionCenter.hasAccessibility, PermissionCenter.hasInputMonitoring {
            try? eventOptimizer.start()
        }
    }

    private func saveCurrentSettings() {
        guard !isRestoringSavedSettings else {
            return
        }

        do {
            try settingsStore.save(currentSettingsArchive())
            lastSettingsSaveErrorDescription = nil
        } catch {
            let message = error.localizedDescription
            guard lastSettingsSaveErrorDescription != message else {
                return
            }

            lastSettingsSaveErrorDescription = message
            showOptionsDetail("保存设置失败：\(message)")
        }
    }

    private func currentSettingsArchive() -> AppSettingsArchive {
        AppSettingsArchive(
            mouseSpeed: mouseSpeedSlider.doubleValue,
            scrollSpeed: scrollSpeedSlider.doubleValue,
            scrollGain: scrollGainSlider.doubleValue,
            skinSize: skinSizeSlider.doubleValue,
            naturalScrollEnabled: naturalScrollCheckbox.state == .on,
            mouseTrailEnabled: cursorTrailOverlay.isEnabled,
            cursorSkinEnabled: cursorSkinOverlay.isEnabled,
            cursorSkinReverseFacingEnabled: cursorSkinOverlay.isReverseFacingEnabled,
            scrollBoostEnabled: scrollBoostEnabled,
            cursorSkinImageDataByRole: cursorSkinImageDataByRole(),
            cursorAssistEnabled: cursorAssistOverlay.isEnabled,
            cursorSmokeEnabled: cursorSmokeOverlay.isEnabled,
            cursorSmokeImageData: cursorSmokeOverlay.currentSmokeImage.flatMap(pngData(from:)),
            cursorSmokeEmitterPoint: cursorSmokeOverlay.currentEmitterPoint,
            cursorSmokeIdleEnabled: cursorSmokeOverlay.emitsWhenIdle,
            trailInitialOpacity: trailInitialOpacitySlider.doubleValue,
            trailFadeRate: trailFadeRateSlider.doubleValue,
            smokeInitialOpacity: smokeInitialOpacitySlider.doubleValue,
            smokeFadeRate: smokeFadeRateSlider.doubleValue
        )
    }

    private func cursorSkinImageDataByRole() -> [String: Data] {
        cursorSkinOverlay.originalImagesByRole.reduce(into: [String: Data]()) { result, item in
            guard let data = pngData(from: item.value) else {
                return
            }

            result[item.key.rawValue] = data
        }
    }

    private func pngData(from image: NSImage) -> Data? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            return nil
        }

        return bitmap.representation(using: .png, properties: [:])
    }

    private func clamped(_ value: Double, min lowerBound: Double, max upperBound: Double) -> Double {
        min(max(value, lowerBound), upperBound)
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
