import AppKit
import ApplicationServices
import CoreGraphics
import CoreImage
import Darwin
import Foundation
import ObjectiveC
import QuartzCore
import UniformTypeIdentifiers

private let appName = "灵动光标"
private let defaultMouseSpeed = 2.50
private let defaultScrollSpeed = 0.80
private let cropWindowLevel = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
private let cursorSkinWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)) + 1)
private let cursorSkinRefreshInterval: TimeInterval = 1.0 / 1000.0
private let cursorSkinRoleRefreshInterval: TimeInterval = cursorSkinRefreshInterval
private let cursorSkinSuppressionDepth = 64
private let cursorSkinSuppressionRecoveryDepth = 72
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
    static let cardCornerRadius: CGFloat = 14
    static let compactCornerRadius: CGFloat = 10
    static let rootInsets = NSEdgeInsets(top: 28, left: 28, bottom: 28, right: 28)
    static let sectionInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
    static let rowInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
    static let labelColumnWidth: CGFloat = 104
    static let valueColumnWidth: CGFloat = 64
    static let rowMinimumHeight: CGFloat = 46
    static let mainWindowSize = NSSize(width: 720, height: 700)
    static let optionsWindowSize = NSSize(width: 720, height: 760)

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
        NSColor.separatorColor.withAlphaComponent(0.48)
    }

    static var accentBackgroundColor: NSColor {
        NSColor.controlAccentColor.withAlphaComponent(0.14)
    }

    static var rowBackgroundColor: NSColor {
        NSColor.windowBackgroundColor.withAlphaComponent(0.58)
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
        row.spacing = 12
        row.edgeInsets = rowInsets
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: rowMinimumHeight).isActive = true
        styleCard(
            row,
            backgroundColor: rowBackgroundColor,
            borderColor: NSColor.separatorColor.withAlphaComponent(0.30),
            cornerRadius: compactCornerRadius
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
        label.layer?.cornerRadius = 9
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
    private var isSkinVisible = true
    private var lastImageFrame: CGRect?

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
        let snappedSize = max(1, size.rounded(.toNearestOrAwayFromZero))
        displaySize = NSSize(width: snappedSize, height: snappedSize)
        lastImageFrame = nil
        imageLayer.bounds = CGRect(origin: .zero, size: displaySize)
    }

    func updatePosition(_ point: CGPoint) {
        prepareForDisplay()
        let scale = backingScale(for: point)
        let frame = snappedFrame(for: point, scale: scale)
        let opacity: Float = isSkinVisible ? 1 : 0

        if lastImageFrame == frame, imageLayer.opacity == opacity, imageLayer.contentsScale == scale {
            return
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contentsScale = scale
        imageLayer.opacity = opacity
        imageLayer.frame = frame
        CATransaction.commit()
        lastImageFrame = frame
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
        imageLayer.opacity = 0
        imageLayer.contents = nil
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
    private var skinImages: [CursorSkinRole: NSImage] = [:]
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
    private var activeSkinRole: CursorSkinRole = .normal
    private var lastOverlayPoint: CGPoint?
    private var lastRoleRefreshTime: TimeInterval = 0

    var activeSkinChanged: (() -> Void)?

    var displaySize: CGFloat = 42 {
        didSet {
            skinView.setDisplaySize(resolvedDisplaySize)
            lastOverlayPoint = nil
            updateReplacementCursors()
            refreshActiveSkin()
            if isEnabled {
                updateOverlayPosition(force: true)
                syncCursorMaskAndSkinVisibility()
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
        guard let skinImage = skinImages[role] else {
            return nil
        }

        return Self.cursorImage(from: skinImage, side: resolvedDisplaySize)
    }

    var isEnabled: Bool {
        timer != nil
    }

    func setImage(_ image: NSImage) {
        setImage(image, for: .normal)
    }

    fileprivate func setImage(_ image: NSImage, for role: CursorSkinRole) {
        skinImages[role] = image
        skinView.setDisplaySize(resolvedDisplaySize)
        updateReplacementCursor(for: role)
        updateActiveSkinRoleIfNeeded()
        refreshActiveSkin()
        if isEnabled {
            updateOverlayPosition(force: true)
            syncCursorMaskAndSkinVisibility()
        }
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
        lastRoleRefreshTime = 0
        skinView.setDisplaySize(resolvedDisplaySize)
        activeSkinRole = .normal
        updateReplacementCursors()
        updateActiveSkinRoleIfNeeded()
        refreshActiveSkin()
        allowBackgroundCursorSetIfAvailable()
        rebuildWindow()
        updateOverlayPosition(force: true)
        syncCursorMaskAndSkinVisibility()

        let timer = Timer(timeInterval: cursorSkinRefreshInterval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 0
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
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
        restoreSystemCursor()
        restoreBackgroundCursorSetPolicy()
        skinView.clear()
        window?.orderOut(nil)
        window = nil
        isOverlayPausedForModal = false
        pendingDeferredSkinRefresh = false
        lastOverlayPoint = nil
        lastRoleRefreshTime = 0
    }

    func pauseForModal() {
        guard isEnabled else {
            return
        }

        isOverlayPausedForModal = true
        restoreSystemCursor()
        restoreBackgroundCursorSetPolicy()
        skinView.clear()
        window?.orderOut(nil)
        pendingDeferredSkinRefresh = false
        lastOverlayPoint = nil
        lastRoleRefreshTime = 0
    }

    func resumeAfterModal() {
        guard isEnabled, hasImage else {
            return
        }

        isOverlayPausedForModal = false
        lastRoleRefreshTime = 0
        updateActiveSkinRoleIfNeeded()
        refreshActiveSkin()
        rebuildWindowIfNeeded()
        window?.orderFrontRegardless()
        updateOverlayPosition(force: true)
        allowBackgroundCursorSetIfAvailable()
        syncCursorMaskAndSkinVisibility()
        scheduleDeferredSkinRefresh()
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

        updateOverlayPosition(force: roleUpdate.didChange)
        if roleUpdate.shouldSyncMask {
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

    private func installObservers() {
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
        guard isEnabled, !isOverlayPausedForModal else {
            return
        }

        DispatchQueue.main.async { [weak self] in
            guard let self, isEnabled, !isOverlayPausedForModal else {
                return
            }

            let roleUpdate = updateActiveSkinRoleIfNeeded()
            updateOverlayPosition(force: roleUpdate.didChange)
            if roleUpdate.shouldSyncMask {
                syncCursorMaskAndSkinVisibility()
            }
        }

        guard !pendingDeferredSkinRefresh else {
            return
        }

        pendingDeferredSkinRefresh = true
        let delays: [TimeInterval] = [0.0, 0.001, 0.002, 0.004, 0.008, 0.012, 0.018, 0.028, 0.044, 0.064]
        for (index, delay) in delays.enumerated() {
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
                if index == delays.count - 1 {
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

        skinView.updatePosition(resolvedPoint)
        lastOverlayPoint = resolvedPoint
        return true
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
        guard activeSkinImage() != nil, window != nil, !isOverlayPausedForModal else {
            return
        }

        if applyReplacementCursor() {
            skinView.setSkinVisible(false)
            releaseRenderedSystemCursorSuppression()
            return
        }

        let wasSystemCursorVisible = SystemCursorVisibility.isVisible() ?? true
        skinView.setSkinVisible(true)
        if wasSystemCursorVisible || !hasAppliedTransparentCursor {
            TransparentSystemCursor.apply()
            hasAppliedTransparentCursor = true
        }
        suppressRenderedSystemCursor(recoveringFromVisibleCursor: wasSystemCursorVisible)
    }

    private func suppressRenderedSystemCursor(recoveringFromVisibleCursor: Bool) {
        if privateCursorHideCount == 0, PrivateSystemCursorSuppression.hide() {
            privateCursorHideCount = 1
        }

        let targetAppKitHideCount = recoveringFromVisibleCursor
            ? cursorSkinSuppressionRecoveryDepth
            : cursorSkinSuppressionDepth
        while appKitCursorHideCount < targetAppKitHideCount {
            NSCursor.hide()
            appKitCursorHideCount += 1
        }

        for displayID in Self.onlineDisplayIDs() {
            let currentDepth = cursorSuppressedDisplayCounts[displayID, default: 0]
            let targetDepth = recoveringFromVisibleCursor
                ? cursorSkinSuppressionRecoveryDepth
                : cursorSkinSuppressionDepth
            guard currentDepth < targetDepth else {
                continue
            }

            for _ in currentDepth..<targetDepth where CGDisplayHideCursor(displayID) == .success {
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
        guard isEnabled, let replacementCursor = activeReplacementCursor() else {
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
        guard let skinImage = skinImages[role] else {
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
        skinImages[activeSkinRole] ?? skinImages[.normal]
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
        previewImageView.layer?.cornerRadius = 12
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

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settingsManager = MouseSettingsManager()
    private let eventOptimizer = MouseEventOptimizer()
    private let cursorTrailOverlay = CursorTrailOverlay()
    private let cursorSkinOverlay = CursorSkinOverlay()

    private var window: NSWindow!
    private var mouseOptionsWindow: NSWindow?
    private var cursorSkinCropController: CursorSkinCropController?
    private var cursorSkinUploadID = 0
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
    private let mouseSpeedValueLabel = NSTextField(labelWithString: "")
    private let scrollSpeedValueLabel = NSTextField(labelWithString: "")
    private let scrollGainValueLabel = NSTextField(labelWithString: "")
    private let skinSizeValueLabel = NSTextField(labelWithString: "")
    private let mouseTrailCheckbox = NSButton(checkboxWithTitle: "鼠标残影", target: nil, action: nil)
    private let cursorSkinCheckbox = NSButton(checkboxWithTitle: "鼠标皮肤", target: nil, action: nil)
    private let naturalScrollCheckbox = NSButton(checkboxWithTitle: "自然滚动", target: nil, action: nil)
    private let realtimeButton = NSButton(title: "启动滚动增强", target: nil, action: nil)
    private let skinStatus = NSTextField(labelWithString: "未选择皮肤")
    private var skinPreviewImageViews: [CursorSkinRole: NSImageView] = [:]
    private var skinPreviewLabels: [CursorSkinRole: NSTextField] = [:]
    private var skinPreviewCards: [CursorSkinRole: NSView] = [:]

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
        [mouseTrailCheckbox, cursorSkinCheckbox, naturalScrollCheckbox].forEach { checkbox in
            checkbox.controlSize = .regular
            checkbox.font = .systemFont(ofSize: 13, weight: .medium)
        }
        [mouseSpeedValueLabel, scrollSpeedValueLabel, scrollGainValueLabel, skinSizeValueLabel].forEach(configureValueLabel)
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
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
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

        let title = NSTextField(labelWithString: "鼠标选项")
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        title.textColor = .labelColor
        let titleSpacer = NSView()
        titleSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleRow.addArrangedSubview(title)
        titleRow.addArrangedSubview(titleSpacer)
        addRootSubview(titleRow, to: root)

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
        skinStatus.lineBreakMode = .byWordWrapping
        skinStatus.maximumNumberOfLines = 2

        let skinSection = section(
            title: "皮肤和效果",
            subtitle: "上传图片生成运行时光标，并可叠加轻量残影。",
            symbolName: "wand.and.stars"
        )
        addSectionSubview(toggleRow(
            title: "鼠标残影",
            detail: "给移动轨迹增加轻量视觉反馈。",
            checkbox: mouseTrailCheckbox,
            symbolName: "sparkles"
        ), to: skinSection)
        addSectionSubview(toggleRow(
            title: "鼠标皮肤",
            detail: "使用上传图片替换当前运行时光标。",
            checkbox: cursorSkinCheckbox,
            symbolName: "cursorarrow"
        ), to: skinSection)
        addSectionSubview(skinUploadRow(), to: skinSection)
        addSectionSubview(skinPreviewRow(), to: skinSection)
        addSectionSubview(sliderRow(title: "皮肤大小", slider: skinSizeSlider, valueLabel: skinSizeValueLabel), to: skinSection)
        addSectionSubview(messageView(for: skinStatus, symbolName: "info.circle"), to: skinSection)
        addRootSubview(skinSection, to: root)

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

        let view = AppTheme.contentView(containing: root)

        let optionsWindow = makeAppWindow(
            contentRect: NSRect(origin: .zero, size: AppTheme.optionsWindowSize),
            title: "鼠标选项"
        )
        optionsWindow.center()
        optionsWindow.isReleasedWhenClosed = false
        optionsWindow.minSize = NSSize(width: 640, height: 680)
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

    private func rootStack() -> NSStackView {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 16
        root.edgeInsets = AppTheme.rootInsets
        return root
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
        copy.spacing = 2
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = .labelColor
        let detailLabel = NSTextField(labelWithString: detail)
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.maximumNumberOfLines = 2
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

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = .labelColor

        let detailLabel = NSTextField(labelWithString: detail)
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.maximumNumberOfLines = 2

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
            cornerRadius: 12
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
        updateSliderValueLabels()
        updateSkinStatus()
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
        updateSliderValueLabels()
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
            mouseSpeedSlider.doubleValue = defaultMouseSpeed
            scrollSpeedSlider.doubleValue = defaultScrollSpeed
            scrollGainSlider.doubleValue = 1.25
            skinSizeSlider.doubleValue = 42
            cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
            naturalScrollCheckbox.state = .on
            mouseTrailCheckbox.state = .off
            cursorSkinCheckbox.state = .off
            syncCursorTrailStyle()
            updateSliderValueLabels()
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
}

private enum PermissionPane {
    case accessibility
    case inputMonitoring
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
