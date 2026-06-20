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
private let cropWindowLevel = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
private let cursorSkinWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)) + 1)
private let cursorAssistWindowLevel = NSWindow.Level(rawValue: cursorSkinWindowLevel.rawValue + 2)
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
    static let rootInsets = NSEdgeInsets(top: 30, left: 30, bottom: 30, right: 30)
    static let sectionInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
    static let rowInsets = NSEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
    static let labelColumnWidth: CGFloat = 112
    static let valueColumnWidth: CGFloat = 68
    static let rowMinimumHeight: CGFloat = 52
    static let statusPillHeight: CGFloat = 30
    static let mainWindowSize = NSSize(width: 740, height: 720)
    static let optionsWindowSize = NSSize(width: 1040, height: 760)
    static let skinRoleCardWidth: CGFloat = 176
    static let skinRoleCardHeight: CGFloat = 178
    static let skinRoleButtonWidth: CGFloat = 132

    static let buttonFont = NSFont.systemFont(ofSize: 14, weight: .medium)
    static let heroTitleFont = NSFont.systemFont(ofSize: 26, weight: .semibold)
    static let heroSubtitleFont = NSFont.systemFont(ofSize: 14, weight: .regular)
    static let sectionTitleFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
    static let sectionSubtitleFont = NSFont.systemFont(ofSize: 13, weight: .regular)
    static let rowTitleFont = NSFont.systemFont(ofSize: 14, weight: .medium)
    static let rowDetailFont = NSFont.systemFont(ofSize: 12.5, weight: .regular)
    static let messageFont = NSFont.systemFont(ofSize: 12.5, weight: .regular)
    static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)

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
        window.backgroundColor = .windowBackgroundColor
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.isOpaque = true
        window.titlebarAppearsTransparent = false
        window.titleVisibility = .visible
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

    static func scrollContentView(containing root: NSView) -> NSView {
        let visualEffectView = NSVisualEffectView()
        visualEffectView.blendingMode = .withinWindow
        visualEffectView.material = .windowBackground
        visualEffectView.state = .active

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .overlay

        let documentView = NSView()
        documentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = documentView

        visualEffectView.addSubview(scrollView)
        documentView.addSubview(root)
        root.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: visualEffectView.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: visualEffectView.bottomAnchor),

            documentView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            documentView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            documentView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            documentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),

            root.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            root.topAnchor.constraint(equalTo: documentView.topAnchor),
            root.bottomAnchor.constraint(equalTo: documentView.bottomAnchor)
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
        if !(label.cell is VerticallyCenteredTextFieldCell) {
            let stringValue = label.stringValue
            let cell = VerticallyCenteredTextFieldCell(textCell: stringValue)
            cell.isEditable = false
            cell.isSelectable = false
            cell.isBordered = false
            cell.drawsBackground = false
            label.cell = cell
            label.stringValue = stringValue
        }

        label.alignment = .center
        label.font = .systemFont(ofSize: 12.5, weight: .semibold)
        label.textColor = foregroundColor
        label.maximumNumberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.cell?.alignment = .center
        label.cell?.lineBreakMode = .byTruncatingTail
        label.cell?.usesSingleLineMode = true
        if let cell = label.cell as? NSTextFieldCell {
            cell.baseWritingDirection = .leftToRight
        }
        label.wantsLayer = true
        label.layer?.backgroundColor = backgroundColor.cgColor
        label.layer?.borderColor = foregroundColor.withAlphaComponent(0.22).cgColor
        label.layer?.borderWidth = 1
        label.layer?.cornerCurve = .continuous
        label.layer?.cornerRadius = statusPillHeight / 2
        label.layer?.masksToBounds = true
    }
}

private final class VerticallyCenteredTextFieldCell: NSTextFieldCell {
    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        var drawingRect = super.drawingRect(forBounds: rect)
        let textHeight = ceil(attributedStringValue.size().height)
        guard textHeight > 0 else {
            return drawingRect
        }

        drawingRect.origin.y = rect.origin.y + floor((rect.height - textHeight) / 2)
        drawingRect.size.height = textHeight
        return drawingRect
    }

    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
        super.drawInterior(withFrame: drawingRect(forBounds: cellFrame), in: controlView)
    }
}

private func forceLeftAlignedText(_ label: NSTextField) {
    label.alignment = .left
    label.cell?.alignment = .left
    if let cell = label.cell as? NSTextFieldCell {
        cell.baseWritingDirection = .leftToRight
    }
}

private func configureButton(
    _ button: NSButton,
    title: String,
    symbolName: String? = nil,
    emphasis: ButtonEmphasis = .secondary
) {
    let font = AppTheme.buttonFont
    button.title = title
    button.bezelStyle = .rounded
    button.controlSize = .regular
    button.font = font
    button.keyEquivalent = ""
    button.contentTintColor = emphasis == .danger ? AppTheme.tintColor(for: emphasis) : nil
    button.bezelColor = nil
    button.image = symbolName.flatMap {
        NSImage(systemSymbolName: $0, accessibilityDescription: title)
    }
    button.imagePosition = symbolName == nil ? .noImage : .imageLeading
    button.imageScaling = .scaleProportionallyDown
    button.alignment = .center
    button.imageHugsTitle = true
    button.cell?.alignment = .center
    button.cell?.controlSize = .regular
    button.cell?.usesSingleLineMode = true
    button.cell?.lineBreakMode = .byTruncatingTail
    button.setContentCompressionResistancePriority(.required, for: .horizontal)
    button.setContentHuggingPriority(.defaultHigh, for: .horizontal)

    let textWidth = ceil((title as NSString).size(withAttributes: [.font: font]).width)
    let minimumWidth = max(84, textWidth + (symbolName == nil ? 36 : 62))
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

private func fixedIconSlot(_ icon: NSView) -> NSView {
    let slot = NSStackView()
    slot.orientation = .horizontal
    slot.alignment = .top
    slot.distribution = .fill
    slot.translatesAutoresizingMaskIntoConstraints = false
    slot.widthAnchor.constraint(equalToConstant: 28).isActive = true
    slot.addArrangedSubview(icon)
    return slot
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
    private static var didMakeSystemCursors = false

    static func cursor(selectorName: String) -> NSCursor? {
        loadRuntimeIfNeeded()
        makeSystemCursorsIfNeeded()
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

    private static func makeSystemCursorsIfNeeded() {
        guard !didMakeSystemCursors else {
            return
        }

        didMakeSystemCursors = true
        let selector = NSSelectorFromString("_makeCursors")
        guard let method = class_getClassMethod(NSCursor.self, selector) else {
            return
        }

        typealias Maker = @convention(c) (AnyClass, Selector) -> Void
        let implementation = method_getImplementation(method)
        let maker = unsafeBitCast(implementation, to: Maker.self)
        maker(NSCursor.self, selector)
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
    var initialOpacity: CGFloat = CGFloat(AppSettingsArchive.defaultTrailInitialOpacity)
    var fadeRate: CGFloat = CGFloat(AppSettingsArchive.defaultTrailFadeRate)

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
        let startOpacity = Float(clampedInitialOpacity() * (0.636 + normalizedSpeed * 0.364))
        let startScale = CGFloat(1.00 + normalizedSpeed * 0.06)
        let endScale = CGFloat(0.92)
        let resolvedAnimationDuration = animationDuration / max(fadeRate, 0.10)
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

    private func clampedInitialOpacity() -> CGFloat {
        min(max(initialOpacity, 0.02), 1.0)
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

    func setOpacitySettings(initialOpacity: Double, fadeRate: Double) {
        trailView.initialOpacity = CGFloat(initialOpacity)
        trailView.fadeRate = CGFloat(fadeRate)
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

final class CursorAssistView: NSView {
    var screenFrame: NSRect = .zero

    private let pointLayer = CAShapeLayer()
    private let pointSize: CGFloat = 7
    private var hasPreparedLayer = false
    private var lastPoint: CGPoint?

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

        pointLayer.fillColor = NSColor.systemOrange.withAlphaComponent(0.95).cgColor
        pointLayer.strokeColor = NSColor.white.withAlphaComponent(0.9).cgColor
        pointLayer.lineWidth = 1.2
        pointLayer.actions = [
            "bounds": NSNull(),
            "frame": NSNull(),
            "opacity": NSNull(),
            "path": NSNull(),
            "position": NSNull()
        ]
        pointLayer.path = CGPath(
            ellipseIn: CGRect(origin: .zero, size: CGSize(width: pointSize, height: pointSize)),
            transform: nil
        )

        layer?.addSublayer(pointLayer)
        hasPreparedLayer = true
    }

    func updatePosition(_ screenPoint: CGPoint) {
        prepareForDisplay()
        guard lastPoint != screenPoint else {
            return
        }

        let scale = backingScale(for: screenPoint)
        let localPoint = CGPoint(
            x: screenPoint.x - screenFrame.origin.x,
            y: screenPoint.y - screenFrame.origin.y
        )
        let pointFrame = CGRect(
            x: snapToPixel(localPoint.x - pointSize / 2, scale: scale),
            y: snapToPixel(localPoint.y - pointSize / 2, scale: scale),
            width: pointSize,
            height: pointSize
        )

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pointLayer.contentsScale = scale
        pointLayer.opacity = 1
        pointLayer.frame = pointFrame
        CATransaction.commit()

        lastPoint = screenPoint
    }

    func clear() {
        lastPoint = nil
        pointLayer.opacity = 0
    }

    private func backingScale(for point: CGPoint) -> CGFloat {
        let screenScale = NSScreen.screens.first { $0.frame.contains(point) }?.backingScaleFactor
        return max(screenScale ?? window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1, 1)
    }

    private func snapToPixel(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        (value * scale).rounded(.toNearestOrAwayFromZero) / scale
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
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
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

        let overlayWindow = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        overlayWindow.backgroundColor = .clear
        overlayWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        overlayWindow.contentView = assistView
        overlayWindow.hasShadow = false
        overlayWindow.ignoresMouseEvents = true
        overlayWindow.isOpaque = false
        overlayWindow.level = cursorAssistWindowLevel
        overlayWindow.orderFrontRegardless()

        window = overlayWindow
        tick()
    }

    private func tick() {
        assistView.updatePosition(NSEvent.mouseLocation)
    }
}

final class CursorSmokeView: NSView {
    var screenFrame: NSRect = .zero
    var initialOpacity: CGFloat = CGFloat(AppSettingsArchive.defaultSmokeInitialOpacity)
    var fadeRate: CGFloat = CGFloat(AppSettingsArchive.defaultSmokeFadeRate)

    private let maxLayers = 30
    private let animationDuration: CFTimeInterval = 0.72
    private var smokeLayers: [CALayer] = []
    private var nextLayerIndex = 0
    private var smokeImage: CGImage?
    private var cursorDisplaySize: CGFloat = 42
    private var emitterPoint = CursorSmokeEmitterPoint(x: 0.5, y: 0.5)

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
            smokeLayer.actions = [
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
        let endPoint = CGPoint(
            x: startPoint.x - direction.dx * driftDistance + CGFloat.random(in: -7...7),
            y: startPoint.y - direction.dy * driftDistance + CGFloat.random(in: -4...10)
        )
        let startScale = CGFloat(0.46 + normalizedSpeed * 0.14)
        let endScale = CGFloat(1.34 + normalizedSpeed * 0.34)
        let startOpacity = Float(clampedInitialOpacity() * (0.607 + normalizedSpeed * 0.393))
        let resolvedAnimationDuration = animationDuration / max(fadeRate, 0.10)

        let smokeLayer = smokeLayers[nextLayerIndex]
        nextLayerIndex = (nextLayerIndex + 1) % smokeLayers.count
        smokeLayer.removeAllAnimations()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        smokeLayer.contents = smokeImage
        smokeLayer.bounds = CGRect(origin: .zero, size: particleSize)
        smokeLayer.position = startPoint
        smokeLayer.opacity = 0
        smokeLayer.transform = CATransform3DMakeScale(endScale, endScale, 1)
        CATransaction.commit()

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = startOpacity
        fade.toValue = 0

        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = startPoint
        move.toValue = endPoint

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = startScale
        scale.toValue = endScale

        let rotation = CABasicAnimation(keyPath: "transform.rotation.z")
        rotation.fromValue = CGFloat.random(in: -0.20...0.20)
        rotation.toValue = CGFloat.random(in: -0.42...0.42)

        let group = CAAnimationGroup()
        group.animations = [fade, move, scale, rotation]
        group.duration = resolvedAnimationDuration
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
        let side = min(max(cursorDisplaySize * (0.78 + speed * 0.20), 18), 88)
        return CGSize(width: side * widthRatio, height: side * heightRatio)
    }

    private func clampedInitialOpacity() -> CGFloat {
        min(max(initialOpacity, 0.02), 1.0)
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
    private var customSmokeImage: NSImage?
    private var customEmitterPoint: CursorSmokeEmitterPoint?
    private var presetSmokeImage: NSImage?
    private var presetEmitterPoint: CursorSmokeEmitterPoint?
    var emitsWhenIdle = false

    var cursorDisplaySize: CGFloat = 42 {
        didSet {
            smokeView.setCursorDisplaySize(cursorDisplaySize)
        }
    }

    var isEnabled: Bool {
        timer != nil
    }

    var hasConfiguration: Bool {
        activeSmokeImage != nil && activeEmitterPoint != nil
    }

    var hasCustomConfiguration: Bool {
        customSmokeImage != nil && customEmitterPoint != nil
    }

    var originalSmokeImage: NSImage? {
        customSmokeImage
    }

    var originalEmitterPoint: CursorSmokeEmitterPoint? {
        customEmitterPoint
    }

    var currentSmokeImage: NSImage? {
        activeSmokeImage
    }

    var currentEmitterPoint: CursorSmokeEmitterPoint? {
        activeEmitterPoint
    }

    func setOpacitySettings(initialOpacity: Double, fadeRate: Double) {
        smokeView.initialOpacity = CGFloat(initialOpacity)
        smokeView.fadeRate = CGFloat(fadeRate)
    }

    func setSmokeImage(_ image: NSImage?) {
        customSmokeImage = image
        presetSmokeImage = nil
        applyActiveConfigurationToView()
    }

    func setEmitterPoint(_ point: CursorSmokeEmitterPoint?) {
        customEmitterPoint = Self.clampedEmitterPoint(point)
        presetEmitterPoint = nil
        applyActiveConfigurationToView()
    }

    func replaceConfiguration(image: NSImage?, emitterPoint: CursorSmokeEmitterPoint?) {
        customSmokeImage = image
        customEmitterPoint = Self.clampedEmitterPoint(emitterPoint)
        presetSmokeImage = nil
        presetEmitterPoint = nil
        applyActiveConfigurationToView()
    }

    func replacePresetConfiguration(image: NSImage, emitterPoint: CursorSmokeEmitterPoint) {
        presetSmokeImage = image
        presetEmitterPoint = Self.clampedEmitterPoint(emitterPoint)
        applyActiveConfigurationToView()
    }

    func clearPresetConfiguration() {
        guard presetSmokeImage != nil || presetEmitterPoint != nil else {
            return
        }

        presetSmokeImage = nil
        presetEmitterPoint = nil
        applyActiveConfigurationToView()
    }

    func start() throws {
        guard hasConfiguration else {
            throw RuntimeError("请先上传尾焰图片并选择发出位置。")
        }

        guard !isEnabled else {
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
        smokeView.setSmokeImage(activeSmokeImage)
        if let emitterPoint = activeEmitterPoint {
            smokeView.setEmitterPoint(emitterPoint)
        }

        let overlayWindow = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        overlayWindow.backgroundColor = .clear
        overlayWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        overlayWindow.contentView = smokeView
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

    private var activeSmokeImage: NSImage? {
        presetSmokeImage ?? customSmokeImage
    }

    private var activeEmitterPoint: CursorSmokeEmitterPoint? {
        presetEmitterPoint ?? customEmitterPoint
    }

    private func applyActiveConfigurationToView() {
        smokeView.setSmokeImage(activeSmokeImage)
        if let emitterPoint = activeEmitterPoint {
            smokeView.setEmitterPoint(emitterPoint)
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
    private let copyRegisteredCursorImages: CopyRegisteredCursorImages
    private let coreCursorCopyImages: CoreCursorCopyImages?
    private var backups: [String: CursorSnapshot] = [:]
    private var appliedCursorNames: Set<String> = []

    init() throws {
        guard let mainConnectionGetter = Self.symbol("CGSMainConnectionID", as: MainConnectionGetter.self),
              let registerCursorWithImages = Self.symbol("CGSRegisterCursorWithImages", as: RegisterCursorWithImages.self),
              let copyRegisteredCursorImages = Self.symbol("CGSCopyRegisteredCursorImages", as: CopyRegisteredCursorImages.self) else {
            throw RuntimeError("当前系统不支持私有光标替换：缺少必要的 CoreGraphics 私有 API。")
        }

        self.mainConnectionGetter = mainConnectionGetter
        self.registerCursorWithImages = registerCursorWithImages
        self.copyRegisteredCursorImages = copyRegisteredCursorImages
        coreCursorCopyImages = Self.symbol("CoreCursorCopyImages", as: CoreCursorCopyImages.self)
    }

    func apply(imagesByRole: [CursorSkinRole: NSImage], displaySize: CGFloat) throws {
        let requests = try imagesByRole.map { role, image in
            try makeSnapshot(
                cursorName: PrivateCursorRoleMapping.registrationDefinition(for: role).cursorName,
                image: image,
                displaySize: displaySize
            )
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
            nextBackups[request.cursorName] = try copyRegisteredCursor(named: request.cursorName, connection: connection)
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
            let aliases = Self.restoreAliases(for: role)
            let plan = CursorRestoreSnapshotPlan.plan(
                primaryName: cursorName,
                aliases: aliases,
                existingBackupNames: Set(snapshots.keys)
            )

            if let primaryBackup = snapshots[cursorName] {
                for alias in plan.aliasesToRestoreFromPrimaryBackup {
                    snapshots[alias] = Self.renamedSnapshot(primaryBackup, cursorName: alias)
                }
            }

            guard plan.needsNativeSnapshot,
                  let nativeSnapshot = try? nativeSystemCursorSnapshot(for: role, cursorName: cursorName) else {
                continue
            }

            insertNativeRestoreSnapshot(nativeSnapshot, for: role, aliases: aliases, into: &snapshots)
        }

        restore(backups: snapshots, cursorNames: Set(snapshots.keys), connection: connection)
        backups.removeAll()
        appliedCursorNames.removeAll()
    }

    private func insertNativeRestoreSnapshot(
        _ snapshot: CursorSnapshot,
        for role: CursorSkinRole,
        aliases: [String],
        into snapshots: inout [String: CursorSnapshot]
    ) {
        let cursorName = PrivateCursorRoleMapping.registrationDefinition(for: role).cursorName
        if snapshots[cursorName] == nil {
            snapshots[cursorName] = snapshot
        }

        for alias in aliases where snapshots[alias] == nil {
            snapshots[alias] = Self.renamedSnapshot(snapshot, cursorName: alias)
        }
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

    private func copyRegisteredCursor(named cursorName: String, connection: CGSConnectionID) throws -> CursorSnapshot {
        if let coreCursorID = Self.coreCursorID(from: cursorName) {
            return try copyCoreCursor(
                named: cursorName,
                cursorID: coreCursorID,
                connection: connection
            )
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
            throw RuntimeError("当前系统不支持私有光标替换：无法备份 \(cursorName)。")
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
            throw RuntimeError("当前系统不支持私有光标替换：缺少 CoreCursorCopyImages。")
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
            throw RuntimeError("当前系统不支持私有光标替换：无法备份 \(cursorName)。")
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
            let value = CFArrayGetValueAtIndex(imageArray, index)
            guard let value else {
                continue
            }
            let image = unsafeBitCast(value, to: CGImage.self)
            images.append(image)
        }

        guard !images.isEmpty else {
            throw RuntimeError("当前系统不支持私有光标替换：无法读取 \(cursorName) 的原始图片。")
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
            throw RuntimeError("当前系统不支持私有光标替换：注册 \(snapshot.cursorName) 失败（\(error.rawValue)）。")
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
        case .link:
            return BackgroundCursorSetter.cursor(selectorName: "pointingHandCursor")
        case .grab:
            return BackgroundCursorSetter.cursor(selectorName: "openHandCursor")
        case .grabbing:
            return BackgroundCursorSetter.cursor(selectorName: "closedHandCursor")
        case .copyDrag:
            return BackgroundCursorSetter.cursor(selectorName: "dragCopyCursor")
        case .move:
            return nil
        }
    }

    private static func restoreAliases(for role: CursorSkinRole) -> [String] {
        switch role {
        case .normal:
            return ["com.apple.cursor.0"]
        case .loading, .busy, .link, .grab, .grabbing, .move, .copyDrag:
            return []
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
    private var customSkinImages: [CursorSkinRole: NSImage] = [:]
    private var presetSkinImages: [CursorSkinRole: NSImage]?
    private let renderedImageCache = CursorSkinRenderedImageCache<NSImage>()
    private var isOverlayPausedForModal = false
    private var activeSkinRole: CursorSkinRole = .normal
    private var registrar: PrivateCoreGraphicsCursorRegistrar?
    private var isSkinEnabled = false

    var activeSkinChanged: (() -> Void)?
    var applyFailed: ((Error) -> Void)?

    var displaySize: CGFloat = 42 {
        didSet {
            guard renderedImageCache.removeAllIfSideChanges(from: oldValue, to: displaySize) else {
                return
            }

            if isEnabled {
                do {
                    try applyRegisteredCursors()
                } catch {
                    stop()
                    applyFailed?(error)
                }
            }
        }
    }

    var hasImage: Bool {
        hasCustomImage(for: .normal)
    }

    var hasActiveImage: Bool {
        activeImagesByRole[.normal] != nil
    }

    var currentCursorImage: NSImage? {
        renderedCursorImage(for: activeSkinRole, in: activeImagesByRole, fallbackToNormal: true)
    }

    fileprivate var currentSkinRole: CursorSkinRole {
        activeSkinRole
    }

    fileprivate func cursorImage(for role: CursorSkinRole) -> NSImage? {
        customCursorImage(for: role)
    }

    fileprivate func customCursorImage(for role: CursorSkinRole) -> NSImage? {
        renderedCursorImage(for: role, in: customSkinImages)
    }

    fileprivate var originalImagesByRole: [CursorSkinRole: NSImage] {
        customSkinImages
    }

    var isEnabled: Bool {
        isSkinEnabled
    }

    func setImage(_ image: NSImage) {
        setImage(image, for: .normal)
    }

    fileprivate func setImage(_ image: NSImage, for role: CursorSkinRole) {
        let hadPresetImages = presetSkinImages != nil
        customSkinImages[role] = image
        presetSkinImages = nil
        if hadPresetImages {
            renderedImageCache.removeAll()
        } else {
            renderedImageCache.removeImage(for: role)
        }
        activeSkinRole = .normal
        activeSkinChanged?()
    }

    fileprivate func replaceImages(_ imagesByRole: [CursorSkinRole: NSImage]) {
        customSkinImages = imagesByRole
        presetSkinImages = nil
        renderedImageCache.removeAll()
        activeSkinRole = .normal
        activeSkinChanged?()
    }

    fileprivate func hasImage(for role: CursorSkinRole) -> Bool {
        hasCustomImage(for: role)
    }

    fileprivate func hasCustomImage(for role: CursorSkinRole) -> Bool {
        customSkinImages[role] != nil
    }

    fileprivate func setPresetImages(_ imagesByRole: [CursorSkinRole: NSImage]) {
        presetSkinImages = imagesByRole
        renderedImageCache.removeAll()
        activeSkinRole = .normal
        activeSkinChanged?()
    }

    fileprivate func clearPresetImages() {
        guard presetSkinImages != nil else {
            return
        }

        presetSkinImages = nil
        renderedImageCache.removeAll()
        activeSkinRole = .normal
        activeSkinChanged?()
    }

    func start() throws {
        guard hasActiveImage else {
            throw RuntimeError("请先上传并剪裁一张正常鼠标皮肤图片。")
        }

        isOverlayPausedForModal = false
        activeSkinRole = .normal
        try applyRegisteredCursors()
        isSkinEnabled = true
        activeSkinChanged?()
    }

    func stop() {
        if let registrar {
            registrar.restoreAllKnownSystemCursors()
        } else {
            try? PrivateCoreGraphicsCursorRegistrar().restoreAllKnownSystemCursors()
        }
        registrar = nil
        isSkinEnabled = false
        isOverlayPausedForModal = false
        activeSkinRole = .normal
        activeSkinChanged?()
    }

    func pauseForModal() {
        guard isEnabled else {
            return
        }

        isOverlayPausedForModal = true
        registrar?.restore()
    }

    func resumeAfterModal() {
        guard isEnabled, hasActiveImage else {
            return
        }

        isOverlayPausedForModal = false
        do {
            try applyRegisteredCursors()
        } catch {
            stop()
            applyFailed?(error)
        }
    }

    private func applyRegisteredCursors() throws {
        guard hasActiveImage else {
            throw RuntimeError("请先上传并剪裁一张正常鼠标皮肤图片。")
        }

        let registrar = try registrar ?? PrivateCoreGraphicsCursorRegistrar()
        try registrar.apply(imagesByRole: renderedCursorImagesByRole(), displaySize: resolvedDisplaySize)
        self.registrar = registrar
    }

    private func renderedCursorImagesByRole() -> [CursorSkinRole: NSImage] {
        activeImagesByRole.reduce(into: [:]) { result, entry in
            result[entry.key] = cachedRenderedCursorImage(for: entry.key, sourceImage: entry.value)
        }
    }

    private func renderedCursorImage(
        for role: CursorSkinRole,
        in imagesByRole: [CursorSkinRole: NSImage],
        fallbackToNormal: Bool = false
    ) -> NSImage? {
        if let image = imagesByRole[role] {
            return cachedRenderedCursorImage(for: role, sourceImage: image)
        }

        guard fallbackToNormal, let normalImage = imagesByRole[.normal] else {
            return nil
        }

        return cachedRenderedCursorImage(for: .normal, sourceImage: normalImage)
    }

    private var activeImagesByRole: [CursorSkinRole: NSImage] {
        presetSkinImages ?? customSkinImages
    }

    private func cachedRenderedCursorImage(for role: CursorSkinRole, sourceImage: NSImage) -> NSImage {
        renderedImageCache.image(
            for: role,
            sourceImage: sourceImage,
            displaySide: resolvedDisplaySize
        ) { image, side in
            Self.cursorImage(from: image, side: side)
        }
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
        title.font = .systemFont(ofSize: 22, weight: .semibold)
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

        statusLabel.font = AppTheme.messageFont
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.maximumNumberOfLines = 2
        root.addArrangedSubview(messageView(for: statusLabel))

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 12
        buttonRow.alignment = .centerY
        buttonRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
        let buttonSpacer = NSView()
        buttonSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        buttonRow.addArrangedSubview(buttonSpacer)
        buttonRow.addArrangedSubview(makeButton(title: "取消", symbolName: "xmark.circle", action: #selector(cancel)))
        buttonRow.addArrangedSubview(makeButton(title: "应用皮肤", symbolName: "checkmark.circle", action: #selector(applyCrop), emphasis: .primary))
        root.addArrangedSubview(buttonRow)

        let view = AppTheme.scrollContentView(containing: root)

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
        label.font = AppTheme.rowTitleFont
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: AppTheme.labelColumnWidth).isActive = true
        slider.controlSize = .regular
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

private final class CursorSmokePlacementPreviewView: NSView {
    var image: NSImage? {
        didSet {
            needsDisplay = true
        }
    }

    var selectedPoint: CursorSmokeEmitterPoint? {
        didSet {
            needsDisplay = true
        }
    }

    var pointSelected: ((CursorSmokeEmitterPoint) -> Void)?

    override var isOpaque: Bool {
        false
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 14
        layer?.masksToBounds = true
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let roundedPath = NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14)
        AppTheme.raisedBackgroundColor.setFill()
        roundedPath.fill()
        AppTheme.borderColor.setStroke()
        roundedPath.lineWidth = 1
        roundedPath.stroke()

        guard let image else {
            return
        }

        let rect = imageRect(for: image)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)

        guard let selectedPoint else {
            return
        }

        let markerPoint = CGPoint(
            x: rect.minX + rect.width * CGFloat(selectedPoint.x),
            y: rect.maxY - rect.height * CGFloat(selectedPoint.y)
        )
        drawMarker(at: markerPoint)
    }

    override func mouseDown(with event: NSEvent) {
        guard let image else {
            return
        }

        let location = convert(event.locationInWindow, from: nil)
        let rect = imageRect(for: image)
        guard rect.contains(location) else {
            return
        }

        let point = CursorSmokeEmitterPoint(
            x: Double((location.x - rect.minX) / rect.width),
            y: Double(1 - (location.y - rect.minY) / rect.height)
        )
        selectedPoint = point
        pointSelected?(point)
    }

    private func imageRect(for image: NSImage) -> CGRect {
        let contentRect = bounds.insetBy(dx: 24, dy: 24)
        let imageSize = image.size
        guard imageSize.width > 0, imageSize.height > 0 else {
            return contentRect
        }

        let scale = min(contentRect.width / imageSize.width, contentRect.height / imageSize.height)
        let width = imageSize.width * scale
        let height = imageSize.height * scale
        return CGRect(
            x: contentRect.midX - width / 2,
            y: contentRect.midY - height / 2,
            width: width,
            height: height
        )
    }

    private func drawMarker(at point: CGPoint) {
        NSColor.controlAccentColor.setStroke()
        NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()

        let radius: CGFloat = 9
        let markerRect = CGRect(
            x: point.x - radius,
            y: point.y - radius,
            width: radius * 2,
            height: radius * 2
        )
        let oval = NSBezierPath(ovalIn: markerRect)
        oval.lineWidth = 2
        oval.fill()
        oval.stroke()

        let crosshair = NSBezierPath()
        crosshair.move(to: CGPoint(x: point.x - 14, y: point.y))
        crosshair.line(to: CGPoint(x: point.x + 14, y: point.y))
        crosshair.move(to: CGPoint(x: point.x, y: point.y - 14))
        crosshair.line(to: CGPoint(x: point.x, y: point.y + 14))
        crosshair.lineWidth = 1.5
        crosshair.stroke()
    }
}

final class CursorSmokePlacementController: NSObject {
    private let cursorImage: NSImage
    private let initialPoint: CursorSmokeEmitterPoint?
    private let applyHandler: (CursorSmokeEmitterPoint) -> Void
    private let cancelHandler: () -> Void

    private var window: NSWindow!
    private let previewView = CursorSmokePlacementPreviewView(frame: NSRect(x: 0, y: 0, width: 260, height: 260))
    private let statusLabel = NSTextField(labelWithString: "")
    private var didFinish = false

    init(
        cursorImage: NSImage,
        initialPoint: CursorSmokeEmitterPoint? = nil,
        applyHandler: @escaping (CursorSmokeEmitterPoint) -> Void,
        cancelHandler: @escaping () -> Void = {}
    ) {
        self.cursorImage = cursorImage
        self.initialPoint = initialPoint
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

    private func buildWindow() {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .width
        root.spacing = 16
        root.edgeInsets = AppTheme.rootInsets

        let title = NSTextField(labelWithString: "选择尾焰位置")
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        title.textColor = .labelColor
        root.addArrangedSubview(title)

        previewView.image = cursorImage
        previewView.selectedPoint = initialPoint
        previewView.widthAnchor.constraint(equalToConstant: 260).isActive = true
        previewView.heightAnchor.constraint(equalToConstant: 260).isActive = true
        previewView.pointSelected = { [weak self] point in
            self?.finish(with: point)
        }
        root.addArrangedSubview(centeredView(previewView))

        statusLabel.stringValue = "点击鼠标图片上的位置，尾焰会从那里发出。"
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.maximumNumberOfLines = 2
        root.addArrangedSubview(messageView(for: statusLabel))

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 12
        buttonRow.alignment = .centerY
        buttonRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        buttonRow.addArrangedSubview(spacer)
        buttonRow.addArrangedSubview(makeButton(title: "取消", symbolName: "xmark.circle", action: #selector(cancel)))
        root.addArrangedSubview(buttonRow)

        let view = AppTheme.scrollContentView(containing: root)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 500),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.level = cropWindowLevel
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 420, height: 460)
        window.title = "选择尾焰位置"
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

    private func finish(with point: CursorSmokeEmitterPoint) {
        guard !didFinish else {
            return
        }

        didFinish = true
        window.close()
        applyHandler(point)
    }

    @objc private func cancel() {
        didFinish = true
        window.close()
        cancelHandler()
    }
}

extension CursorSmokePlacementController: NSWindowDelegate {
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
    private let settingsStore = AppSettingsFileStore.defaultStore()
    private let eventOptimizer = MouseEventOptimizer()
    private let cursorTrailOverlay = CursorTrailOverlay()
    private let cursorAssistOverlay = CursorAssistOverlay()
    private let cursorSkinOverlay = CursorSkinOverlay()
    private let cursorSmokeOverlay = CursorSmokeOverlay()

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
    private var automaticPermissionGuideEnabled = false
    private var lastOpenedPermissionPane: PermissionPane?
    private var isRestoringSavedSettings = false
    private var isTerminating = false
    private var hasHandledTerminationEffects = false
    private var lastSettingsSaveErrorDescription: String?
    private let accessibilityStatus = NSTextField(labelWithString: "")
    private let inputMonitoringStatus = NSTextField(labelWithString: "")
    private let eventTapStatus = NSTextField(labelWithString: "")
    private let detailStatus = NSTextField(labelWithString: "")
    private let optionsStatus = NSTextField(labelWithString: "")
    private let mouseSpeedSlider = NSSlider(value: defaultMouseSpeed, minValue: 0.50, maxValue: 5.00, target: nil, action: nil)
    private let scrollSpeedSlider = NSSlider(value: defaultScrollSpeed, minValue: 0.25, maxValue: 2.00, target: nil, action: nil)
    private let scrollGainSlider = NSSlider(value: 1.25, minValue: 0.75, maxValue: 2.50, target: nil, action: nil)
    private let skinSizeSlider = NSSlider(value: 42, minValue: 24, maxValue: 96, target: nil, action: nil)
    private let trailInitialOpacitySlider = NSSlider(
        value: AppSettingsArchive.defaultTrailInitialOpacity,
        minValue: 0.05,
        maxValue: 1.00,
        target: nil,
        action: nil
    )
    private let trailFadeRateSlider = NSSlider(
        value: AppSettingsArchive.defaultTrailFadeRate,
        minValue: 0.40,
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
        minValue: 0.40,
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
    private let mouseTrailSwitch = NSSwitch()
    private let cursorAssistSwitch = NSSwitch()
    private let cursorSkinSwitch = NSSwitch()
    private let cursorSmokeSwitch = NSSwitch()
    private let cursorSmokeIdleSwitch = NSSwitch()
    private let naturalScrollSwitch = NSSwitch()
    private let realtimeButton = NSButton(title: "启动滚动增强", target: nil, action: nil)
    private let skinStatus = NSTextField(labelWithString: "未选择皮肤")
    private let smokeStatus = NSTextField(labelWithString: "未设置尾焰")
    private let effectPreviewImageView = NSImageView()
    private var skinPreviewImageViews: [CursorSkinRole: NSImageView] = [:]
    private var skinPreviewLabels: [CursorSkinRole: NSTextField] = [:]
    private var skinPreviewCards: [CursorSkinRole: NSView] = [:]
    private var customSkinPresetCard: NSView?
    private var customSkinPresetImageView: NSImageView?
    private var builtInSkinPresetCards: [String: NSView] = [:]
    private var activeBuiltInSkinPresetID: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        cursorSkinOverlay.activeSkinChanged = { [weak self] in
            self?.syncCursorTrailStyle()
            self?.updateSkinPreview()
        }
        cursorSkinOverlay.applyFailed = { [weak self] error in
            self?.cursorSkinSwitch.state = .off
            self?.activeBuiltInSkinPresetID = nil
            self?.syncCursorTrailStyle()
            self?.showDetail("鼠标皮肤已关闭：\(error.localizedDescription)")
            self?.showOptionsDetail("鼠标皮肤已关闭：\(error.localizedDescription)")
            self?.updateSkinStatus()
            self?.saveCurrentSettings()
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
            mouseTrailSwitch,
            cursorAssistSwitch,
            cursorSkinSwitch,
            cursorSmokeSwitch,
            cursorSmokeIdleSwitch,
            naturalScrollSwitch
        ].forEach { toggle in
            toggle.controlSize = .regular
        }
        naturalScrollSwitch.target = self
        naturalScrollSwitch.action = #selector(naturalScrollChanged)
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
        updateSliderValueLabels()
    }

    private func configureValueLabel(_ label: NSTextField) {
        label.alignment = .right
        label.font = AppTheme.valueFont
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
        "\(Int((value * 100).rounded()))%"
    }

    private func rateText(_ value: Double) -> String {
        String(format: "%.1fx", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        isTerminating = true
        handleTerminationEffects()
        return .terminateNow
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            window.makeKeyAndOrderFront(nil)
        }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        guard !isTerminating else {
            return
        }

        guard let closingWindow = notification.object as? NSWindow,
              closingWindow === window || closingWindow === mouseOptionsWindow else {
            return
        }

        isTerminating = true
        handleTerminationEffects()
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        handleTerminationEffects()
    }

    private func handleTerminationEffects() {
        guard !hasHandledTerminationEffects else {
            return
        }

        hasHandledTerminationEffects = true
        saveCurrentSettings()

        let actions = AppTerminationPolicy.actions(cursorSkinEnabled: cursorSkinOverlay.isEnabled)
        if actions.shouldWriteSystemMouseSettings {
            try? settingsManager.apply(
                mouseSpeed: mouseSpeedSlider.doubleValue,
                scrollSpeed: scrollSpeedSlider.doubleValue,
                naturalScroll: naturalScrollSwitch.state == .on
            )
        }

        if actions.shouldRestoreRegisteredCursorSkin {
            cursorSkinOverlay.stop()
        }

        if actions.shouldStopRuntimeOnlyEffects {
            cursorSmokeOverlay.stop()
            cursorAssistOverlay.stop()
            cursorTrailOverlay.stop()
            eventOptimizer.stop()
        }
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

        detailStatus.font = AppTheme.messageFont
        detailStatus.textColor = .secondaryLabelColor
        detailStatus.lineBreakMode = .byWordWrapping
        detailStatus.maximumNumberOfLines = 2
        if detailStatus.stringValue.isEmpty {
            detailStatus.stringValue = "建议先确认两个权限，再启动实时增强或写入系统设置。"
        }
        addRootSubview(messageView(for: detailStatus, symbolName: "info.circle"), to: root)

        let view = AppTheme.scrollContentView(containing: root)

        window = makeAppWindow(
            contentRect: NSRect(origin: .zero, size: AppTheme.mainWindowSize),
            title: appName
        )
        window.delegate = self
        window.center()
        window.minSize = NSSize(width: 640, height: 640)
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
    }

    private func titleBlock() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .fill
        row.spacing = 16

        let badge = symbolBadge(systemName: "cursorarrow.motionlines", fallback: "M")

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.distribution = .fill
        stack.spacing = 5
        stack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let title = NSTextField(labelWithString: "灵动光标")
        forceLeftAlignedText(title)
        title.font = AppTheme.heroTitleFont
        title.textColor = .labelColor

        let subtitle = NSTextField(labelWithString: "用 macOS 辅助功能和输入监控权限增强鼠标体验。")
        forceLeftAlignedText(subtitle)
        subtitle.font = AppTheme.heroSubtitleFont
        subtitle.textColor = .secondaryLabelColor
        subtitle.lineBreakMode = .byWordWrapping
        subtitle.maximumNumberOfLines = 2
        subtitle.setContentHuggingPriority(.defaultLow, for: .horizontal)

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
        naturalScrollSwitch.state = .on

        addSectionSubview(actionRow(
            title: "鼠标选项",
            detail: "打开皮肤、残影、尾焰、鼠标灵敏度和滚轮灵敏度设置。",
            symbolName: "slider.horizontal.3",
            buttonTitle: "打开",
            buttonSymbolName: "arrow.up.right.square",
            action: #selector(openMouseOptions),
            emphasis: .primary
        ), to: stack)
        addSectionSubview(toggleRow(
            title: "自然滚动",
            detail: "保持与触控板一致的滚动方向。",
            toggle: naturalScrollSwitch,
            symbolName: "arrow.up.and.down"
        ), to: stack)

        addSectionSubview(buttonBar([
            makeButton(title: "恢复默认", symbolName: "arrow.counterclockwise", action: #selector(restoreDefaults)),
            makeButton(title: "应用推荐设置", symbolName: "checkmark.circle", action: #selector(applyRecommendedSettings), emphasis: .primary)
        ]), to: stack)

        return stack
    }

    private func buildMouseOptionsWindow() -> NSWindow {
        let root = rootStack()

        let titleRow = NSStackView()
        titleRow.orientation = .horizontal
        titleRow.alignment = .centerY
        titleRow.distribution = .fill
        titleRow.spacing = 14
        titleRow.addArrangedSubview(symbolBadge(systemName: "slider.horizontal.3", fallback: "选"))

        let title = NSTextField(labelWithString: "鼠标选项")
        forceLeftAlignedText(title)
        title.font = .systemFont(ofSize: 23, weight: .semibold)
        title.textColor = .labelColor
        let titleSpacer = NSView()
        titleSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleRow.addArrangedSubview(title)
        titleRow.addArrangedSubview(titleSpacer)
        titleRow.addArrangedSubview(makeButton(
            title: "返回",
            symbolName: "chevron.backward",
            action: #selector(closeMouseOptions)
        ))
        addRootSubview(titleRow, to: root)

        mouseTrailSwitch.target = self
        mouseTrailSwitch.action = #selector(toggleMouseTrail)
        mouseTrailSwitch.state = cursorTrailOverlay.isEnabled ? .on : .off
        cursorAssistSwitch.target = self
        cursorAssistSwitch.action = #selector(toggleCursorAssist)
        cursorAssistSwitch.state = cursorAssistOverlay.isEnabled ? .on : .off
        cursorSkinSwitch.target = self
        cursorSkinSwitch.action = #selector(toggleCursorSkin)
        cursorSkinSwitch.state = cursorSkinOverlay.isEnabled ? .on : .off
        cursorSmokeSwitch.target = self
        cursorSmokeSwitch.action = #selector(toggleCursorSmoke)
        cursorSmokeSwitch.state = cursorSmokeOverlay.isEnabled ? .on : .off
        cursorSmokeIdleSwitch.target = self
        cursorSmokeIdleSwitch.action = #selector(toggleCursorSmokeIdle)
        cursorSmokeIdleSwitch.state = cursorSmokeOverlay.emitsWhenIdle ? .on : .off
        skinSizeSlider.isContinuous = true
        skinSizeSlider.target = self
        skinSizeSlider.action = #selector(skinSizeChanged)
        skinStatus.font = AppTheme.messageFont
        skinStatus.textColor = .secondaryLabelColor
        skinStatus.lineBreakMode = .byWordWrapping
        skinStatus.maximumNumberOfLines = 2
        smokeStatus.font = AppTheme.messageFont
        smokeStatus.textColor = .secondaryLabelColor
        smokeStatus.lineBreakMode = .byWordWrapping
        smokeStatus.maximumNumberOfLines = 2

        let skinSection = section(
            title: "皮肤和效果",
            subtitle: "选择自带皮肤，或为常用鼠标状态分别上传自定义皮肤。",
            symbolName: "wand.and.stars"
        )
        addSectionSubview(toggleRow(
            title: "鼠标残影",
            detail: "给移动轨迹增加轻量视觉反馈。",
            toggle: mouseTrailSwitch,
            symbolName: "sparkles"
        ), to: skinSection)
        addSectionSubview(sliderRow(
            title: "残影透明度",
            slider: trailInitialOpacitySlider,
            valueLabel: trailInitialOpacityValueLabel
        ), to: skinSection)
        addSectionSubview(sliderRow(
            title: "残影衰减",
            slider: trailFadeRateSlider,
            valueLabel: trailFadeRateValueLabel
        ), to: skinSection)
        addSectionSubview(toggleRow(
            title: "鼠标皮肤",
            detail: "使用上传图片替换当前运行时光标。",
            toggle: cursorSkinSwitch,
            symbolName: "cursorarrow"
        ), to: skinSection)
        addSectionSubview(toggleRow(
            title: "鼠标辅助",
            detail: "在真实点击点显示一枚小鼠标，方便看清皮肤左上角的点击位置。",
            toggle: cursorAssistSwitch,
            symbolName: "cursorarrow.click"
        ), to: skinSection)
        addSectionSubview(toggleRow(
            title: "尾焰",
            detail: "从鼠标上的指定位置发出上传的尾焰图片。",
            toggle: cursorSmokeSwitch,
            symbolName: "wind"
        ), to: skinSection)
        addSectionSubview(toggleRow(
            title: "静止显示",
            detail: "鼠标不动时也持续发出尾焰。",
            toggle: cursorSmokeIdleSwitch,
            symbolName: "flame"
        ), to: skinSection)
        addSectionSubview(actionRow(
            title: "鼠标尾焰",
            detail: "设置尾焰图片，并点击鼠标预览选择发出位置。",
            symbolName: "photo",
            buttonTitle: "设置尾焰",
            buttonSymbolName: "square.and.arrow.up",
            action: #selector(selectCursorSmokeImage),
            emphasis: .primary
        ), to: skinSection)
        addSectionSubview(sliderRow(
            title: "尾焰透明度",
            slider: smokeInitialOpacitySlider,
            valueLabel: smokeInitialOpacityValueLabel
        ), to: skinSection)
        addSectionSubview(sliderRow(
            title: "尾焰衰减",
            slider: smokeFadeRateSlider,
            valueLabel: smokeFadeRateValueLabel
        ), to: skinSection)
        addSectionSubview(effectPreviewRow(), to: skinSection)
        addSectionSubview(builtInSkinLibraryRow(), to: skinSection)
        addSectionSubview(skinPreviewRow(), to: skinSection)
        addSectionSubview(sliderRow(title: "皮肤大小", slider: skinSizeSlider, valueLabel: skinSizeValueLabel), to: skinSection)
        addSectionSubview(messageView(for: skinStatus, symbolName: "info.circle"), to: skinSection)
        addSectionSubview(messageView(for: smokeStatus, symbolName: "wind"), to: skinSection)
        addRootSubview(skinSection, to: root)

        let sensitivitySection = section(
            title: "灵敏度",
            subtitle: "调整后会同步到实时增强；应用设置会写入系统偏好。",
            symbolName: "slider.horizontal.3"
        )
        addSectionSubview(sliderRow(title: "鼠标灵敏度", slider: mouseSpeedSlider, valueLabel: mouseSpeedValueLabel), to: sensitivitySection)
        addSectionSubview(sliderRow(title: "滚轮灵敏度", slider: scrollSpeedSlider, valueLabel: scrollSpeedValueLabel), to: sensitivitySection)

        addSectionSubview(buttonBar([
            makeButton(title: "恢复默认", symbolName: "arrow.counterclockwise", action: #selector(restoreDefaults)),
            makeButton(title: "应用设置", symbolName: "checkmark.circle", action: #selector(applyRecommendedSettings), emphasis: .primary)
        ]), to: sensitivitySection)
        addRootSubview(sensitivitySection, to: root)

        optionsStatus.font = AppTheme.messageFont
        optionsStatus.textColor = .secondaryLabelColor
        optionsStatus.lineBreakMode = .byWordWrapping
        optionsStatus.maximumNumberOfLines = 2
        if optionsStatus.stringValue.isEmpty {
            optionsStatus.stringValue = "滑杆会实时影响当前会话；点击应用设置会写入系统偏好。"
        }
        addRootSubview(messageView(for: optionsStatus, symbolName: "info.circle"), to: root)

        let view = AppTheme.scrollContentView(containing: root)

        let optionsWindow = makeAppWindow(
            contentRect: NSRect(origin: .zero, size: AppTheme.optionsWindowSize),
            title: "鼠标选项"
        )
        optionsWindow.delegate = self
        optionsWindow.center()
        optionsWindow.isReleasedWhenClosed = false
        optionsWindow.minSize = NSSize(width: 980, height: 620)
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
        root.spacing = 18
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
        stack.spacing = 14
        stack.edgeInsets = AppTheme.sectionInsets
        AppTheme.styleCard(stack)

        let header = NSStackView()
        header.orientation = .horizontal
        header.alignment = .top
        header.distribution = .fill
        header.spacing = 10

        if let symbolName, let icon = smallSymbolView(systemName: symbolName, accessibilityDescription: title) {
            header.addArrangedSubview(fixedIconSlot(icon))
        }

        let copy = NSStackView()
        copy.orientation = .vertical
        copy.alignment = .leading
        copy.distribution = .fill
        copy.spacing = 4
        copy.setContentHuggingPriority(.defaultLow, for: .horizontal)
        copy.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let label = NSTextField(labelWithString: title)
        forceLeftAlignedText(label)
        label.font = AppTheme.sectionTitleFont
        label.textColor = .labelColor
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        copy.addArrangedSubview(label)

        if let subtitle {
            let subtitleLabel = NSTextField(labelWithString: subtitle)
            forceLeftAlignedText(subtitleLabel)
            subtitleLabel.font = AppTheme.sectionSubtitleFont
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
        container.spacing = 10
        container.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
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

    private func toggleRow(title: String, detail: String, toggle: NSSwitch, symbolName: String) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.distribution = .fill
        AppTheme.styleControlRow(row)

        if let icon = smallSymbolView(systemName: symbolName, accessibilityDescription: title) {
            row.addArrangedSubview(fixedIconSlot(icon))
        }

        let copy = NSStackView()
        copy.orientation = .vertical
        copy.alignment = .leading
        copy.distribution = .fill
        copy.spacing = 3
        copy.setContentHuggingPriority(.defaultLow, for: .horizontal)
        copy.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let titleLabel = NSTextField(labelWithString: title)
        forceLeftAlignedText(titleLabel)
        titleLabel.font = AppTheme.rowTitleFont
        titleLabel.textColor = .labelColor
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let detailLabel = NSTextField(labelWithString: detail)
        forceLeftAlignedText(detailLabel)
        detailLabel.font = AppTheme.rowDetailFont
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.maximumNumberOfLines = 2
        detailLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        copy.addArrangedSubview(titleLabel)
        copy.addArrangedSubview(detailLabel)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        toggle.setAccessibilityLabel(title)
        toggle.setContentCompressionResistancePriority(.required, for: .horizontal)

        row.addArrangedSubview(copy)
        row.addArrangedSubview(spacer)
        row.addArrangedSubview(toggle)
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
        row.distribution = .fill
        AppTheme.styleControlRow(row)

        if let icon = smallSymbolView(systemName: symbolName, accessibilityDescription: title) {
            row.addArrangedSubview(fixedIconSlot(icon))
        }

        let copy = NSStackView()
        copy.orientation = .vertical
        copy.alignment = .leading
        copy.distribution = .fill
        copy.spacing = 3
        copy.setContentHuggingPriority(.defaultLow, for: .horizontal)
        copy.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let titleLabel = NSTextField(labelWithString: title)
        forceLeftAlignedText(titleLabel)
        titleLabel.font = AppTheme.rowTitleFont
        titleLabel.textColor = .labelColor
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let detailLabel = NSTextField(labelWithString: detail)
        forceLeftAlignedText(detailLabel)
        detailLabel.font = AppTheme.rowDetailFont
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.maximumNumberOfLines = 2
        detailLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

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
        row.distribution = .fill
        row.spacing = 12
        row.edgeInsets = NSEdgeInsets(top: 2, left: 0, bottom: 0, right: 0)
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(spacer)

        for button in buttons {
            row.addArrangedSubview(button)
        }

        return row
    }

    private func builtInSkinLibraryRow() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .fill
        AppTheme.styleControlRow(row)

        if let icon = smallSymbolView(systemName: "rectangle.stack", accessibilityDescription: "鼠标皮肤") {
            row.addArrangedSubview(fixedIconSlot(icon))
        }

        let copy = NSStackView()
        copy.orientation = .vertical
        copy.alignment = .leading
        copy.spacing = 3
        copy.setContentHuggingPriority(.defaultLow, for: .horizontal)
        copy.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let titleLabel = NSTextField(labelWithString: "鼠标皮肤")
        forceLeftAlignedText(titleLabel)
        titleLabel.font = AppTheme.rowTitleFont
        titleLabel.textColor = .labelColor

        let detailLabel = NSTextField(labelWithString: "选择应用自带皮肤；下方仍可上传各状态的自定义图片。")
        forceLeftAlignedText(detailLabel)
        detailLabel.font = AppTheme.rowDetailFont
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.maximumNumberOfLines = 2

        copy.addArrangedSubview(titleLabel)
        copy.addArrangedSubview(detailLabel)
        row.addArrangedSubview(copy)

        let presetStrip = NSStackView()
        presetStrip.orientation = .horizontal
        presetStrip.alignment = .centerY
        presetStrip.spacing = 10
        presetStrip.setContentCompressionResistancePriority(.required, for: .horizontal)

        customSkinPresetCard = nil
        customSkinPresetImageView = nil
        builtInSkinPresetCards.removeAll()
        presetStrip.addArrangedSubview(customSkinPresetCardView())
        for (index, preset) in BuiltInCursorSkinLibrary.presets.enumerated() {
            presetStrip.addArrangedSubview(builtInSkinPresetCard(for: preset, index: index))
        }

        row.addArrangedSubview(presetStrip)
        updateBuiltInSkinPresetSelection()
        return row
    }

    private func customSkinPresetCardView() -> NSView {
        let card = NSStackView()
        card.orientation = .horizontal
        card.alignment = .centerY
        card.spacing = 10
        card.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        card.widthAnchor.constraint(greaterThanOrEqualToConstant: 190).isActive = true
        AppTheme.styleCard(
            card,
            backgroundColor: AppTheme.raisedBackgroundColor,
            borderColor: AppTheme.borderColor,
            cornerRadius: AppTheme.compactCornerRadius
        )

        let imageView = NSImageView()
        imageView.image = cursorSkinOverlay.customCursorImage(for: .normal)
            ?? NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: "自定义皮肤")
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.contentTintColor = .secondaryLabelColor
        imageView.wantsLayer = true
        imageView.layer?.backgroundColor = AppTheme.subtleBackgroundColor.cgColor
        imageView.layer?.borderColor = NSColor.separatorColor.cgColor
        imageView.layer?.borderWidth = 1
        imageView.layer?.cornerCurve = .continuous
        imageView.layer?.cornerRadius = 8
        imageView.widthAnchor.constraint(equalToConstant: 52).isActive = true
        imageView.heightAnchor.constraint(equalToConstant: 52).isActive = true
        card.addArrangedSubview(imageView)

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let titleLabel = NSTextField(labelWithString: "自定义皮肤")
        forceLeftAlignedText(titleLabel)
        titleLabel.font = AppTheme.rowTitleFont
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail

        let subtitleLabel = NSTextField(labelWithString: "使用已上传图片")
        forceLeftAlignedText(subtitleLabel)
        subtitleLabel.font = AppTheme.rowDetailFont
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail

        let button = makeButton(
            title: "应用",
            symbolName: "cursorarrow",
            action: #selector(applyCustomCursorSkinFromButton),
            emphasis: .secondary
        )
        button.toolTip = "切换到自定义皮肤"

        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subtitleLabel)
        textStack.addArrangedSubview(button)
        card.addArrangedSubview(textStack)

        customSkinPresetCard = card
        customSkinPresetImageView = imageView
        return card
    }

    private func builtInSkinPresetCard(for preset: BuiltInCursorSkinPreset, index: Int) -> NSView {
        let card = NSStackView()
        card.orientation = .horizontal
        card.alignment = .centerY
        card.spacing = 10
        card.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        card.widthAnchor.constraint(greaterThanOrEqualToConstant: 190).isActive = true
        AppTheme.styleCard(
            card,
            backgroundColor: AppTheme.raisedBackgroundColor,
            borderColor: AppTheme.borderColor,
            cornerRadius: AppTheme.compactCornerRadius
        )

        let imageView = NSImageView()
        imageView.image = builtInSkinImage(for: preset, resourcePath: \.cursorImageResourcePath)
            ?? NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: preset.title)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.backgroundColor = AppTheme.subtleBackgroundColor.cgColor
        imageView.layer?.borderColor = NSColor.separatorColor.cgColor
        imageView.layer?.borderWidth = 1
        imageView.layer?.cornerCurve = .continuous
        imageView.layer?.cornerRadius = 8
        imageView.widthAnchor.constraint(equalToConstant: 52).isActive = true
        imageView.heightAnchor.constraint(equalToConstant: 52).isActive = true
        card.addArrangedSubview(imageView)

        let textStack = NSStackView()
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let titleLabel = NSTextField(labelWithString: preset.title)
        forceLeftAlignedText(titleLabel)
        titleLabel.font = AppTheme.rowTitleFont
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail

        let subtitleLabel = NSTextField(labelWithString: preset.subtitle)
        forceLeftAlignedText(subtitleLabel)
        subtitleLabel.font = AppTheme.rowDetailFont
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail

        let button = makeButton(
            title: "应用",
            symbolName: "checkmark.circle",
            action: #selector(applyBuiltInCursorSkinFromButton),
            emphasis: .primary
        )
        button.tag = index
        button.toolTip = "应用\(preset.title)"

        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subtitleLabel)
        textStack.addArrangedSubview(button)
        card.addArrangedSubview(textStack)

        builtInSkinPresetCards[preset.id] = card
        return card
    }

    private func effectPreviewRow() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.distribution = .fill
        AppTheme.styleControlRow(row)

        if let icon = smallSymbolView(systemName: "sparkles.rectangle.stack", accessibilityDescription: "效果预览") {
            row.addArrangedSubview(fixedIconSlot(icon))
        }

        let copy = NSStackView()
        copy.orientation = .vertical
        copy.alignment = .leading
        copy.spacing = 3
        copy.setContentHuggingPriority(.defaultLow, for: .horizontal)
        copy.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let titleLabel = NSTextField(labelWithString: "效果预览")
        forceLeftAlignedText(titleLabel)
        titleLabel.font = AppTheme.rowTitleFont
        titleLabel.textColor = .labelColor

        let detailLabel = NSTextField(labelWithString: "预览当前鼠标皮肤、残影和尾焰图片效果。")
        forceLeftAlignedText(detailLabel)
        detailLabel.font = AppTheme.rowDetailFont
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byWordWrapping
        detailLabel.maximumNumberOfLines = 2

        copy.addArrangedSubview(titleLabel)
        copy.addArrangedSubview(detailLabel)

        effectPreviewImageView.imageScaling = .scaleProportionallyUpOrDown
        effectPreviewImageView.wantsLayer = true
        effectPreviewImageView.layer?.backgroundColor = AppTheme.subtleBackgroundColor.cgColor
        effectPreviewImageView.layer?.borderColor = AppTheme.borderColor.cgColor
        effectPreviewImageView.layer?.borderWidth = 1
        effectPreviewImageView.layer?.cornerCurve = .continuous
        effectPreviewImageView.layer?.cornerRadius = 10
        effectPreviewImageView.widthAnchor.constraint(equalToConstant: 360).isActive = true
        effectPreviewImageView.heightAnchor.constraint(equalToConstant: 144).isActive = true

        row.addArrangedSubview(copy)
        row.addArrangedSubview(effectPreviewImageView)
        updateEffectPreview()
        return row
    }

    private func skinPreviewRow() -> NSView {
        let grid = NSStackView()
        grid.orientation = .vertical
        grid.spacing = 12
        grid.alignment = .width

        for roles in roleRows(maxColumns: 4) {
            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = 12
            row.alignment = .top
            row.distribution = .fillEqually

            for role in roles {
                row.addArrangedSubview(skinPreviewCell(for: role))
            }

            grid.addArrangedSubview(row)
        }

        updateSkinPreview()
        return grid
    }

    private func roleRows(maxColumns: Int) -> [[CursorSkinRole]] {
        let roles = CursorSkinRole.allCases
        return stride(from: 0, to: roles.count, by: maxColumns).map { startIndex in
            Array(roles[startIndex..<min(startIndex + maxColumns, roles.count)])
        }
    }

    private func skinPreviewCell(for role: CursorSkinRole) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 10
        stack.alignment = .centerX
        stack.distribution = .fill
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 14, bottom: 14, right: 14)
        stack.widthAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.skinRoleCardWidth).isActive = true
        stack.heightAnchor.constraint(equalToConstant: AppTheme.skinRoleCardHeight).isActive = true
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
        imageView.widthAnchor.constraint(equalToConstant: 68).isActive = true
        imageView.heightAnchor.constraint(equalToConstant: 68).isActive = true
        imageView.setContentCompressionResistancePriority(.required, for: .vertical)

        let label = NSTextField(labelWithString: role.title)
        label.font = AppTheme.rowDetailFont
        label.textColor = .secondaryLabelColor
        label.alignment = .center
        label.cell?.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1

        let button = skinRoleButton(for: role)
        button.tag = CursorSkinRole.allCases.firstIndex(of: role) ?? 0

        skinPreviewImageViews[role] = imageView
        skinPreviewLabels[role] = label
        skinPreviewCards[role] = stack

        stack.addArrangedSubview(imageView)
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(button)
        label.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        return stack
    }

    private func skinRoleButton(for role: CursorSkinRole) -> NSButton {
        let button = makeButton(
            title: "上传",
            symbolName: nil,
            action: #selector(selectCursorSkinImageFromButton)
        )
        configureButton(
            button,
            title: "上传",
            symbolName: nil,
            emphasis: .secondary
        )
        button.controlSize = .regular
        button.toolTip = role.uploadTitle
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        button.widthAnchor.constraint(equalToConstant: AppTheme.skinRoleButtonWidth).isActive = true
        return button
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
        row.distribution = .fill
        AppTheme.styleControlRow(row)

        let label = NSTextField(labelWithString: title)
        forceLeftAlignedText(label)
        label.font = AppTheme.rowTitleFont
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: AppTheme.labelColumnWidth).isActive = true

        statusLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 82).isActive = true
        statusLabel.heightAnchor.constraint(equalToConstant: AppTheme.statusPillHeight).isActive = true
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
        row.distribution = .fill
        AppTheme.styleControlRow(row)

        let label = NSTextField(labelWithString: title)
        forceLeftAlignedText(label)
        label.font = AppTheme.rowTitleFont
        label.textColor = .secondaryLabelColor
        label.widthAnchor.constraint(equalToConstant: AppTheme.labelColumnWidth).isActive = true

        slider.controlSize = .regular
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
            container.widthAnchor.constraint(equalToConstant: 48),
            container.heightAnchor.constraint(equalToConstant: 48)
        ])

        if let image = NSImage(systemSymbolName: systemName, accessibilityDescription: fallback) {
            let imageView = NSImageView(image: image)
            imageView.imageScaling = .scaleProportionallyDown
            imageView.contentTintColor = .controlAccentColor
            container.addSubview(imageView)
            imageView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                imageView.widthAnchor.constraint(equalToConstant: 26),
                imageView.heightAnchor.constraint(equalToConstant: 26),
                imageView.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                imageView.centerYAnchor.constraint(equalTo: container.centerYAnchor)
            ])
        } else {
            let label = NSTextField(labelWithString: fallback)
            label.alignment = .center
            label.font = .systemFont(ofSize: 15, weight: .bold)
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
        showDetail("正在打开鼠标选项...")
        if mouseOptionsWindow == nil {
            mouseOptionsWindow = buildMouseOptionsWindow()
        }

        mouseTrailSwitch.state = cursorTrailOverlay.isEnabled ? .on : .off
        cursorAssistSwitch.state = cursorAssistOverlay.isEnabled ? .on : .off
        cursorSkinSwitch.state = cursorSkinOverlay.isEnabled ? .on : .off
        cursorSmokeSwitch.state = cursorSmokeOverlay.isEnabled ? .on : .off
        cursorSmokeIdleSwitch.state = cursorSmokeOverlay.emitsWhenIdle ? .on : .off
        updateSliderValueLabels()
        updateSkinStatus()
        updateSmokeStatus()
        mouseOptionsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        showDetail("鼠标选项已打开。")
    }

    @objc private func closeMouseOptions() {
        mouseOptionsWindow?.orderOut(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        showDetail("已返回主页面。")
    }

    private func restoreSavedSettings() {
        isRestoringSavedSettings = true
        defer {
            isRestoringSavedSettings = false
        }

        do {
            guard let archive = try settingsStore.load() else {
                return
            }

            activeBuiltInSkinPresetID = nil
            let savedBuiltInPreset = BuiltInCursorSkinLibrary.presets.first {
                $0.id == archive.activeBuiltInCursorSkinPresetID
            }
            let shouldRestoreBuiltInPreset = savedBuiltInPreset != nil
            mouseSpeedSlider.doubleValue = clamped(archive.mouseSpeed, for: mouseSpeedSlider)
            scrollSpeedSlider.doubleValue = clamped(archive.scrollSpeed, for: scrollSpeedSlider)
            scrollGainSlider.doubleValue = clamped(archive.scrollGain, for: scrollGainSlider)
            skinSizeSlider.doubleValue = clamped(archive.skinSize, for: skinSizeSlider)
            trailInitialOpacitySlider.doubleValue = clamped(archive.trailInitialOpacity, for: trailInitialOpacitySlider)
            trailFadeRateSlider.doubleValue = clamped(archive.trailFadeRate, for: trailFadeRateSlider)
            smokeInitialOpacitySlider.doubleValue = clamped(archive.smokeInitialOpacity, for: smokeInitialOpacitySlider)
            smokeFadeRateSlider.doubleValue = clamped(archive.smokeFadeRate, for: smokeFadeRateSlider)
            naturalScrollSwitch.state = controlState(archive.naturalScrollEnabled)
            mouseTrailSwitch.state = controlState(archive.mouseTrailEnabled)
            cursorAssistSwitch.state = controlState(archive.cursorAssistEnabled)
            cursorSkinSwitch.state = controlState(archive.cursorSkinEnabled)
            cursorSmokeSwitch.state = controlState(archive.cursorSmokeEnabled)
            cursorSmokeIdleSwitch.state = controlState(archive.cursorSmokeIdleEnabled)
            scrollBoostEnabled = archive.scrollBoostEnabled

            cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
            cursorSkinOverlay.replaceImages(cursorSkinImages(from: archive))
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            syncEffectOpacitySettings()

            if archive.mouseTrailEnabled {
                cursorTrailOverlay.start()
            } else {
                cursorTrailOverlay.stop()
            }

            if archive.cursorAssistEnabled {
                cursorAssistOverlay.start()
            } else {
                cursorAssistOverlay.stop()
            }

            if archive.cursorSkinEnabled, cursorSkinOverlay.hasImage {
                do {
                    try cursorSkinOverlay.start()
                } catch {
                    cursorSkinSwitch.state = .off
                    showDetail("读取上次鼠标皮肤失败：\(error.localizedDescription)")
                    showOptionsDetail("读取上次鼠标皮肤失败。")
                }
            } else {
                cursorSkinOverlay.stop()
                cursorSkinSwitch.state = .off
                if archive.cursorSkinEnabled, shouldRestoreBuiltInPreset {
                    cursorSkinSwitch.state = .on
                }
            }

            syncCursorTrailStyle()
            syncEffectOpacitySettings()

            let smokeImage = archive.cursorSmokeImageData.flatMap { NSImage(data: $0) }
            cursorSmokeOverlay.emitsWhenIdle = archive.cursorSmokeIdleEnabled
            cursorSmokeOverlay.replaceConfiguration(
                image: smokeImage,
                emitterPoint: archive.cursorSmokeEmitterPoint
            )
            if archive.cursorSmokeEnabled, smokeImage != nil, archive.cursorSmokeEmitterPoint != nil {
                do {
                    try cursorSmokeOverlay.start()
                    cursorSmokeSwitch.state = .on
                } catch {
                    cursorSmokeSwitch.state = .off
                    showDetail("读取上次尾焰失败：\(error.localizedDescription)")
                    showOptionsDetail("读取上次尾焰失败。")
                }
            } else {
                cursorSmokeOverlay.stop()
                cursorSmokeSwitch.state = .off
                if archive.cursorSmokeEnabled, shouldRestoreBuiltInPreset {
                    cursorSmokeSwitch.state = .on
                } else if archive.cursorSmokeEnabled {
                    showOptionsDetail("读取上次尾焰失败，请重新上传尾焰图片。")
                }
            }

            if archive.cursorSkinEnabled,
               archive.cursorSmokeEnabled,
               let savedBuiltInPreset {
                applyBuiltInCursorSkin(savedBuiltInPreset, shouldSave: false)
            }

            syncCursorSmokeStyle()
            updateSliderValueLabels()
            updateRealtimeGainsFromSliders()
            restoreRealtimeOptimizerIfNeeded()
            updateSkinStatus(prefix: "已读取上次保存的设置")
            updateSmokeStatus(prefix: "已读取上次保存的设置")
        } catch {
            showDetail("读取上次保存设置失败：\(error.localizedDescription)")
            showOptionsDetail("读取上次保存设置失败。")
        }
    }

    private func restoreRealtimeOptimizerIfNeeded() {
        guard shouldRunRealtimeOptimizer else {
            stopRealtimeOptimizerIfNoLiveChanges()
            return
        }

        guard PermissionCenter.hasAccessibility, PermissionCenter.hasInputMonitoring else {
            pendingRealtimeStart = true
            return
        }

        do {
            try eventOptimizer.start()
        } catch {
            showDetail("读取上次实时增强设置失败：\(error.localizedDescription)")
            showOptionsDetail("读取上次实时增强设置失败。")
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
            let description = error.localizedDescription
            guard description != lastSettingsSaveErrorDescription else {
                return
            }

            lastSettingsSaveErrorDescription = description
            showDetail("保存设置失败：\(description)")
            showOptionsDetail("保存设置失败。")
        }
    }

    private func currentSettingsArchive() -> AppSettingsArchive {
        AppSettingsArchive(
            mouseSpeed: mouseSpeedSlider.doubleValue,
            scrollSpeed: scrollSpeedSlider.doubleValue,
            scrollGain: scrollGainSlider.doubleValue,
            skinSize: skinSizeSlider.doubleValue,
            naturalScrollEnabled: naturalScrollSwitch.state == .on,
            mouseTrailEnabled: cursorTrailOverlay.isEnabled,
            cursorSkinEnabled: cursorSkinOverlay.isEnabled,
            activeBuiltInCursorSkinPresetID: activeBuiltInSkinPresetID,
            scrollBoostEnabled: scrollBoostEnabled,
            cursorSkinImageDataByRole: cursorSkinImageDataByRole(),
            cursorSmokeEnabled: cursorSmokeOverlay.isEnabled,
            cursorSmokeImageData: cursorSmokeImageData(),
            cursorSmokeEmitterPoint: cursorSmokeOverlay.originalEmitterPoint,
            cursorSmokeIdleEnabled: cursorSmokeOverlay.emitsWhenIdle,
            cursorAssistEnabled: cursorAssistOverlay.isEnabled,
            trailInitialOpacity: trailInitialOpacitySlider.doubleValue,
            trailFadeRate: trailFadeRateSlider.doubleValue,
            smokeInitialOpacity: smokeInitialOpacitySlider.doubleValue,
            smokeFadeRate: smokeFadeRateSlider.doubleValue
        )
    }

    private func cursorSkinImageDataByRole() -> [String: Data] {
        cursorSkinOverlay.originalImagesByRole.reduce(into: [:]) { result, entry in
            guard let data = Self.pngData(from: entry.value) else {
                return
            }

            result[entry.key.rawValue] = data
        }
    }

    private func cursorSkinImages(from archive: AppSettingsArchive) -> [CursorSkinRole: NSImage] {
        CursorSkinRole.allCases.reduce(into: [:]) { result, role in
            guard let data = archive.cursorSkinImageDataByRole[role.rawValue],
                  let image = NSImage(data: data) else {
                return
            }

            result[role] = image
        }
    }

    private func cursorSmokeImageData() -> Data? {
        guard let image = cursorSmokeOverlay.originalSmokeImage else {
            return nil
        }

        return Self.pngData(from: image)
    }

    private static func pngData(from image: NSImage) -> Data? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            return nil
        }

        return bitmap.representation(using: .png, properties: [:])
    }

    private func clamped(_ value: Double, for slider: NSSlider) -> Double {
        min(max(value, slider.minValue), slider.maxValue)
    }

    private func controlState(_ isOn: Bool) -> NSControl.StateValue {
        isOn ? .on : .off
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
        updateBuiltInSkinPresetSelection()

        for role in CursorSkinRole.allCases {
            let roleImage = cursorSkinOverlay.customCursorImage(for: role)
            let isCurrent = activeBuiltInSkinPresetID == nil
                && cursorSkinOverlay.isEnabled
                && cursorSkinOverlay.currentSkinRole == role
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

    private func updateBuiltInSkinPresetSelection() {
        let isCustomActive = activeBuiltInSkinPresetID == nil
        customSkinPresetCard?.layer?.backgroundColor = (
            isCustomActive ? AppTheme.accentBackgroundColor : AppTheme.raisedBackgroundColor
        ).cgColor
        customSkinPresetCard?.layer?.borderColor = (
            isCustomActive ? NSColor.controlAccentColor : AppTheme.borderColor
        ).cgColor
        customSkinPresetCard?.layer?.borderWidth = isCustomActive ? 1.5 : 1
        customSkinPresetImageView?.image = cursorSkinOverlay.customCursorImage(for: .normal)
            ?? NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: "自定义皮肤")

        for preset in BuiltInCursorSkinLibrary.presets {
            let isActive = activeBuiltInSkinPresetID == preset.id
                && cursorSkinOverlay.isEnabled
                && cursorSmokeOverlay.isEnabled
            builtInSkinPresetCards[preset.id]?.layer?.backgroundColor = (
                isActive ? AppTheme.accentBackgroundColor : AppTheme.raisedBackgroundColor
            ).cgColor
            builtInSkinPresetCards[preset.id]?.layer?.borderColor = (
                isActive ? NSColor.controlAccentColor : AppTheme.borderColor
            ).cgColor
            builtInSkinPresetCards[preset.id]?.layer?.borderWidth = isActive ? 1.5 : 1
        }
    }

    private func updateEffectPreview() {
        effectPreviewImageView.image = makeEffectPreviewImage()
    }

    private func makeEffectPreviewImage() -> NSImage {
        let size = NSSize(width: 360, height: 144)
        let image = NSImage(size: size)
        image.lockFocus()

        NSColor.clear.setFill()
        NSRect(origin: .zero, size: size).fill()

        let cursorImage = currentCursorPreviewImage()
        let cursorSide = CGFloat(52)
        let cursorRect = NSRect(x: 212, y: 46, width: cursorSide, height: cursorSide)
        let trailOpacity = CGFloat(trailInitialOpacitySlider.doubleValue)
        let trailDecay = CGFloat(trailFadeRateSlider.doubleValue)
        let smokeOpacity = CGFloat(smokeInitialOpacitySlider.doubleValue)
        let smokeDecay = CGFloat(smokeFadeRateSlider.doubleValue)

        for index in 0..<5 {
            let progress = CGFloat(index + 1) / 5
            let opacity = max(0.04, trailOpacity * pow(0.62, progress * trailDecay * 2.2))
            let offset = CGFloat(index + 1) * 28
            let rect = cursorRect.offsetBy(dx: -offset, dy: -progress * 18)
            cursorImage.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
        }

        if let smokeImage = cursorSmokeOverlay.currentSmokeImage {
            let emitter = cursorSmokeOverlay.currentEmitterPoint ?? CursorSmokeEmitterPoint(x: 0.50, y: 0.50)
            let emitterPoint = CGPoint(
                x: cursorRect.minX + cursorRect.width * CGFloat(emitter.x),
                y: cursorRect.maxY - cursorRect.height * CGFloat(emitter.y)
            )

            for index in 0..<4 {
                let progress = CGFloat(index) / 3
                let opacity = max(0.03, smokeOpacity * pow(0.58, progress * smokeDecay * 1.8))
                let side = CGFloat(34 + index * 8)
                let rect = NSRect(
                    x: emitterPoint.x - CGFloat(index + 1) * 22,
                    y: emitterPoint.y - CGFloat(index + 1) * 12,
                    width: side,
                    height: side
                )
                smokeImage.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
            }
        }

        cursorImage.draw(in: cursorRect, from: .zero, operation: .sourceOver, fraction: 1)

        let caption = "皮肤 + 残影 + 尾焰"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: AppTheme.rowDetailFont,
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        caption.draw(at: NSPoint(x: 14, y: 12), withAttributes: attributes)

        image.unlockFocus()
        return image
    }

    private func updateSmokeStatus(prefix: String? = nil) {
        let enabledText = cursorSmokeOverlay.isEnabled ? "已开启" : "未开启"
        let idleText = cursorSmokeOverlay.emitsWhenIdle ? "静止显示已开启" : "静止显示未开启"
        let configuredText = cursorSmokeOverlay.hasConfiguration ? "已设置尾焰图片和发出位置" : "未设置尾焰"
        if let emitterPoint = cursorSmokeOverlay.currentEmitterPoint {
            let x = Int((emitterPoint.x * 100).rounded())
            let y = Int((emitterPoint.y * 100).rounded())
            smokeStatus.stringValue = [prefix, "\(configuredText)，\(enabledText)，\(idleText)，发烟点 \(x)% / \(y)%"]
                .compactMap { $0 }
                .joined(separator: "，")
        } else {
            smokeStatus.stringValue = [prefix, "\(configuredText)，\(enabledText)，\(idleText)"]
                .compactMap { $0 }
                .joined(separator: "，")
        }
        updateEffectPreview()
    }

    private func syncCursorTrailStyle() {
        if cursorSkinOverlay.isEnabled, let image = cursorSkinOverlay.currentCursorImage {
            cursorTrailOverlay.setCustomCursorImage(image, displaySize: cursorSkinOverlay.displaySize)
        } else {
            cursorTrailOverlay.setCustomCursorImage(nil, displaySize: CGFloat(skinSizeSlider.doubleValue))
        }
    }

    private func syncCursorSmokeStyle() {
        cursorSmokeOverlay.cursorDisplaySize = CGFloat(skinSizeSlider.doubleValue)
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

    private func currentCursorPreviewImage() -> NSImage {
        if cursorSkinOverlay.isEnabled, let image = cursorSkinOverlay.currentCursorImage {
            return image
        }

        if let image = cursorSkinOverlay.cursorImage(for: .normal) {
            return image
        }

        return (NSCursor.currentSystem ?? NSCursor.current).image
    }

    private func builtInSkinImage(
        for preset: BuiltInCursorSkinPreset,
        resourcePath: KeyPath<BuiltInCursorSkinPreset, String>
    ) -> NSImage? {
        let relativePath = preset[keyPath: resourcePath]
        for baseURL in builtInResourceBaseURLs() {
            let imageURL = baseURL.appendingPathComponent(relativePath)
            if let image = NSImage(contentsOf: imageURL) {
                return image
            }
        }
        return nil
    }

    private func builtInResourceBaseURLs() -> [URL] {
        var urls: [URL] = []
        if let resourceURL = Bundle.main.resourceURL {
            urls.append(resourceURL)
        }
        urls.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources"))
        return urls
    }

    @objc private func naturalScrollChanged() {
        saveCurrentSettings()
    }

    @objc private func toggleMouseTrail() {
        if mouseTrailSwitch.state == .on {
            syncCursorTrailStyle()
            syncEffectOpacitySettings()
            cursorTrailOverlay.start()
            showDetail("鼠标残影已开启。")
            showOptionsDetail("鼠标残影已开启。")
        } else {
            cursorTrailOverlay.stop()
            showDetail("鼠标残影已关闭。")
            showOptionsDetail("鼠标残影已关闭。")
        }
        saveCurrentSettings()
    }

    @objc private func toggleCursorAssist() {
        if cursorAssistSwitch.state == .on {
            cursorAssistOverlay.start()
            showDetail("鼠标辅助已开启。")
            showOptionsDetail("鼠标辅助已开启，真实点击点会显示小鼠标。")
        } else {
            cursorAssistOverlay.stop()
            showDetail("鼠标辅助已关闭。")
            showOptionsDetail("鼠标辅助已关闭。")
        }
        saveCurrentSettings()
    }

    @objc private func toggleCursorSmoke() {
        if cursorSmokeSwitch.state == .on {
            guard cursorSmokeOverlay.hasConfiguration else {
                cursorSmokeSwitch.state = .off
                updateSmokeStatus()
                showDetail("请先上传尾焰图片并选择发出位置。")
                showOptionsDetail("请先上传尾焰图片。")
                saveCurrentSettings()
                selectCursorSmokeImage()
                return
            }

            do {
                syncCursorSmokeStyle()
                syncEffectOpacitySettings()
                try cursorSmokeOverlay.start()
                cursorSmokeSwitch.state = .on
                updateSmokeStatus()
                showDetail("尾焰已开启。")
                showOptionsDetail("尾焰已开启。")
                saveCurrentSettings()
            } catch {
                cursorSmokeSwitch.state = .off
                updateSmokeStatus()
                showDetail("开启尾焰失败：\(error.localizedDescription)")
                showOptionsDetail("开启尾焰失败：\(error.localizedDescription)")
                saveCurrentSettings()
            }
        } else {
            let wasBuiltInActive = activeBuiltInSkinPresetID != nil
            cursorSmokeOverlay.stop()
            cursorSmokeSwitch.state = .off
            activeBuiltInSkinPresetID = nil
            cursorSmokeOverlay.clearPresetConfiguration()
            cursorSkinOverlay.clearPresetImages()
            if wasBuiltInActive, cursorSkinOverlay.isEnabled, !cursorSkinOverlay.hasImage {
                cursorSkinOverlay.stop()
                cursorSkinSwitch.state = .off
            } else if wasBuiltInActive, cursorSkinOverlay.isEnabled {
                try? cursorSkinOverlay.start()
            }
            updateSmokeStatus()
            showDetail("尾焰已关闭。")
            showOptionsDetail("尾焰已关闭。")
            saveCurrentSettings()
        }
    }

    @objc private func toggleCursorSmokeIdle() {
        cursorSmokeOverlay.emitsWhenIdle = cursorSmokeIdleSwitch.state == .on

        if cursorSmokeIdleSwitch.state == .on {
            guard cursorSmokeOverlay.hasConfiguration else {
                updateSmokeStatus()
                showDetail("请先设置尾焰，之后静止时也会持续显示。")
                showOptionsDetail("请先设置尾焰。")
                saveCurrentSettings()
                selectCursorSmokeImage()
                return
            }

            if !cursorSmokeOverlay.isEnabled {
                do {
                    syncCursorSmokeStyle()
                    syncEffectOpacitySettings()
                    try cursorSmokeOverlay.start()
                    cursorSmokeSwitch.state = .on
                } catch {
                    cursorSmokeIdleSwitch.state = .off
                    cursorSmokeOverlay.emitsWhenIdle = false
                    updateSmokeStatus()
                    showDetail("开启静止尾焰失败：\(error.localizedDescription)")
                    showOptionsDetail("开启静止尾焰失败：\(error.localizedDescription)")
                    saveCurrentSettings()
                    return
                }
            }

            updateSmokeStatus()
            showDetail("静止显示尾焰已开启。")
            showOptionsDetail("静止显示尾焰已开启。")
        } else {
            updateSmokeStatus()
            showDetail("静止显示尾焰已关闭。")
            showOptionsDetail("静止显示尾焰已关闭。")
        }

        saveCurrentSettings()
    }

    @objc private func selectCursorSmokeImage() {
        cursorSmokeUploadID += 1
        let uploadID = cursorSmokeUploadID
        smokeStatus.stringValue = "正在选择尾焰图片"
        showOptionsDetail("正在选择尾焰图片。")

        let panel = NSOpenPanel()
        panel.title = "选择尾焰图片"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]

        guard panel.runModal() == .OK else {
            updateSmokeStatus()
            return
        }

        guard let url = panel.url, let image = NSImage(contentsOf: url) else {
            updateSmokeStatus()
            showDetail("无法读取这张尾焰图片，请换一张 PNG 或 JPG。")
            showOptionsDetail("无法读取尾焰图片。")
            return
        }

        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) != nil else {
            updateSmokeStatus()
            showDetail("无法读取这张尾焰图片，请换一张 PNG 或 JPG。")
            showOptionsDetail("无法读取尾焰图片。")
            return
        }

        smokeStatus.stringValue = "点击鼠标图片上的发烟位置"
        showOptionsDetail("请点击鼠标图片上的发烟位置。")

        let placementController = CursorSmokePlacementController(
            cursorImage: currentCursorPreviewImage(),
            initialPoint: cursorSmokeOverlay.currentEmitterPoint,
            applyHandler: { [weak self] emitterPoint in
                guard let self, uploadID == cursorSmokeUploadID else {
                    return
                }

                cursorSmokeUploadID += 1
                cursorSmokePlacementController = nil
                applyCursorSmoke(image, emitterPoint: emitterPoint)
            },
            cancelHandler: { [weak self] in
                guard let self, uploadID == cursorSmokeUploadID else {
                    return
                }

                cursorSmokeUploadID += 1
                cursorSmokePlacementController = nil
                updateSmokeStatus()
                showOptionsDetail("已取消尾焰设置。")
            }
        )
        cursorSmokePlacementController = placementController
        placementController.show()
    }

    @objc private func selectCursorSkinImage() {
        selectCursorSkinImage(for: .normal)
    }

    @objc private func selectCursorSkinImageFromButton(_ sender: NSButton) {
        let roles = CursorSkinRole.allCases
        guard roles.indices.contains(sender.tag) else {
            selectCursorSkinImage(for: .normal)
            return
        }

        selectCursorSkinImage(for: roles[sender.tag])
    }

    private func selectCursorSkinImage(for role: CursorSkinRole) {
        cursorSkinUploadID += 1
        let uploadID = cursorSkinUploadID
        let shouldResumeSkinAfterUpload = cursorSkinOverlay.isEnabled
        if shouldResumeSkinAfterUpload {
            cursorSkinOverlay.pauseForModal()
            cursorSkinSwitch.state = .on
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
        guard shouldResume, cursorSkinOverlay.hasActiveImage else {
            updateSkinStatus()
            return
        }

        cursorSkinOverlay.resumeAfterModal()
        cursorSkinSwitch.state = .on
        updateSkinStatus(prefix: "已恢复原皮肤")
        showOptionsDetail("已恢复原皮肤。")
    }

    @objc private func toggleCursorSkin() {
        if cursorSkinSwitch.state == .on {
            guard cursorSkinOverlay.hasActiveImage else {
                cursorSkinSwitch.state = .off
                showDetail("请先上传并剪裁一张正常鼠标皮肤图片。")
                showOptionsDetail("请先上传正常皮肤。")
                saveCurrentSettings()
                selectCursorSkinImage()
                return
            }

            do {
                try cursorSkinOverlay.start()
                syncCursorTrailStyle()
                showDetail("鼠标皮肤已开启。")
                showOptionsDetail("鼠标皮肤已开启。")
                saveCurrentSettings()
            } catch {
                cursorSkinSwitch.state = .off
                syncCursorTrailStyle()
                showDetail("开启鼠标皮肤失败：\(error.localizedDescription)")
                showOptionsDetail("开启失败：\(error.localizedDescription)")
                saveCurrentSettings()
            }
        } else {
            let wasBuiltInActive = activeBuiltInSkinPresetID != nil
            cursorSkinOverlay.stop()
            activeBuiltInSkinPresetID = nil
            cursorSkinOverlay.clearPresetImages()
            cursorSmokeOverlay.clearPresetConfiguration()
            if wasBuiltInActive, cursorSmokeOverlay.isEnabled, !cursorSmokeOverlay.hasCustomConfiguration {
                cursorSmokeOverlay.stop()
                cursorSmokeSwitch.state = .off
            }
            syncCursorTrailStyle()
            showDetail("鼠标皮肤已关闭。")
            showOptionsDetail("鼠标皮肤已关闭。")
            saveCurrentSettings()
        }
    }

    @objc private func skinSizeChanged() {
        cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
        syncCursorTrailStyle()
        syncCursorSmokeStyle()
        updateSliderValueLabels()
        updateSkinStatus()
        updateSmokeStatus()
        saveCurrentSettings()
    }

    @objc private func effectOpacityChanged() {
        syncEffectOpacitySettings()
        updateSliderValueLabels()
        updateEffectPreview()
        saveCurrentSettings()
    }

    private func applyCursorSkin(_ image: NSImage, for role: CursorSkinRole) {
        let wasBuiltInActive = activeBuiltInSkinPresetID != nil
        activeBuiltInSkinPresetID = nil
        cursorSmokeOverlay.clearPresetConfiguration()
        if wasBuiltInActive, cursorSmokeOverlay.isEnabled, !cursorSmokeOverlay.hasCustomConfiguration {
            cursorSmokeOverlay.stop()
            cursorSmokeSwitch.state = .off
        }
        cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
        cursorSkinOverlay.setImage(image, for: role)

        guard role == .normal || cursorSkinOverlay.hasImage else {
            cursorSkinSwitch.state = .off
            syncCursorTrailStyle()
            updateSkinStatus(prefix: "已保存\(role.title)皮肤，请再上传正常皮肤")
            showDetail("已保存\(role.title)皮肤；开启前还需要上传正常皮肤。")
            showOptionsDetail("请再上传正常皮肤。")
            saveCurrentSettings()
            return
        }

        cursorSkinSwitch.state = .on
        updateSkinStatus(prefix: "已应用\(role.title)皮肤")

        do {
            try cursorSkinOverlay.start()
            syncCursorTrailStyle()
            showDetail("\(role.title)鼠标皮肤已应用。")
            showOptionsDetail("\(role.title)鼠标皮肤已应用。")
            saveCurrentSettings()
        } catch {
            cursorSkinSwitch.state = .off
            syncCursorTrailStyle()
            showDetail("应用\(role.title)鼠标皮肤失败：\(error.localizedDescription)")
            showOptionsDetail("应用失败：\(error.localizedDescription)")
            saveCurrentSettings()
        }
    }

    private func applyCursorSmoke(_ image: NSImage, emitterPoint: CursorSmokeEmitterPoint) {
        let wasBuiltInActive = activeBuiltInSkinPresetID != nil
        activeBuiltInSkinPresetID = nil
        cursorSkinOverlay.clearPresetImages()
        if wasBuiltInActive, cursorSkinOverlay.isEnabled, !cursorSkinOverlay.hasImage {
            cursorSkinOverlay.stop()
            cursorSkinSwitch.state = .off
        } else if wasBuiltInActive, cursorSkinOverlay.isEnabled {
            try? cursorSkinOverlay.start()
        }
        syncCursorSmokeStyle()
        syncEffectOpacitySettings()
        cursorSmokeOverlay.replaceConfiguration(image: image, emitterPoint: emitterPoint)
        cursorSmokeSwitch.state = .on

        do {
            try cursorSmokeOverlay.start()
            updateSmokeStatus(prefix: "已应用尾焰")
            showDetail("尾焰已应用。")
            showOptionsDetail("尾焰已应用。")
            saveCurrentSettings()
        } catch {
            cursorSmokeSwitch.state = .off
            updateSmokeStatus()
            showDetail("应用尾焰失败：\(error.localizedDescription)")
            showOptionsDetail("应用尾焰失败：\(error.localizedDescription)")
            saveCurrentSettings()
        }
    }

    @objc private func applyCustomCursorSkinFromButton(_ sender: NSButton) {
        applyCustomCursorSkin()
    }

    private func applyCustomCursorSkin(shouldSave: Bool = true) {
        activeBuiltInSkinPresetID = nil
        cursorSkinUploadID += 1
        cursorSmokeUploadID += 1
        cursorSkinOverlay.clearPresetImages()
        cursorSmokeOverlay.clearPresetConfiguration()

        if cursorSkinOverlay.hasImage {
            cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
            do {
                try cursorSkinOverlay.start()
                cursorSkinSwitch.state = .on
            } catch {
                cursorSkinOverlay.stop()
                cursorSkinSwitch.state = .off
                showDetail("切换自定义皮肤失败：\(error.localizedDescription)")
                showOptionsDetail("切换自定义皮肤失败：\(error.localizedDescription)")
            }
        } else {
            cursorSkinOverlay.stop()
            cursorSkinSwitch.state = .off
        }

        if cursorSmokeOverlay.hasCustomConfiguration {
            syncCursorSmokeStyle()
            syncEffectOpacitySettings()
            do {
                try cursorSmokeOverlay.start()
                cursorSmokeSwitch.state = .on
            } catch {
                cursorSmokeOverlay.stop()
                cursorSmokeSwitch.state = .off
                showDetail("切换自定义尾焰失败：\(error.localizedDescription)")
                showOptionsDetail("切换自定义尾焰失败：\(error.localizedDescription)")
            }
        } else {
            cursorSmokeOverlay.stop()
            cursorSmokeSwitch.state = .off
        }

        syncCursorTrailStyle()
        syncCursorSmokeStyle()
        updateSkinStatus(prefix: cursorSkinOverlay.hasImage ? "已切换到自定义皮肤" : "请先上传自定义皮肤")
        updateSmokeStatus(prefix: cursorSmokeOverlay.hasCustomConfiguration ? "已切换到自定义尾焰" : nil)
        if cursorSkinOverlay.hasImage || cursorSmokeOverlay.hasCustomConfiguration {
            showDetail("已切换到自定义皮肤。")
            showOptionsDetail("已切换到自定义皮肤。")
        } else {
            showDetail("请先上传自定义鼠标皮肤图片。")
            showOptionsDetail("请先上传自定义鼠标皮肤图片。")
        }
        if shouldSave {
            saveCurrentSettings()
        }
    }

    @objc private func applyBuiltInCursorSkinFromButton(_ sender: NSButton) {
        let presets = BuiltInCursorSkinLibrary.presets
        guard presets.indices.contains(sender.tag) else {
            return
        }

        applyBuiltInCursorSkin(presets[sender.tag])
    }

    private func applyBuiltInCursorSkin(_ preset: BuiltInCursorSkinPreset, shouldSave: Bool = true) {
        guard let cursorImage = builtInSkinImage(for: preset, resourcePath: \.cursorImageResourcePath),
              let smokeImage = builtInSkinImage(for: preset, resourcePath: \.smokeImageResourcePath) else {
            activeBuiltInSkinPresetID = nil
            updateBuiltInSkinPresetSelection()
            showDetail("无法读取\(preset.title)内置皮肤资源。")
            showOptionsDetail("无法读取\(preset.title)内置皮肤资源。")
            return
        }

        let wasSkinEnabled = cursorSkinOverlay.isEnabled
        let wasSmokeEnabled = cursorSmokeOverlay.isEnabled

        cursorSkinUploadID += 1
        cursorSmokeUploadID += 1
        cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
        cursorSkinOverlay.setPresetImages([.normal: cursorImage])
        syncCursorSmokeStyle()
        syncEffectOpacitySettings()
        cursorSmokeOverlay.replacePresetConfiguration(image: smokeImage, emitterPoint: preset.smokeEmitterPoint)

        do {
            try cursorSkinOverlay.start()
            try cursorSmokeOverlay.start()
            cursorSkinSwitch.state = .on
            cursorSmokeSwitch.state = .on
            activeBuiltInSkinPresetID = preset.id
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            updateSkinStatus(prefix: "已应用\(preset.title)")
            updateSmokeStatus(prefix: "已应用\(preset.title)尾焰")
            showDetail("已应用\(preset.title)鼠标皮肤和尾焰。")
            showOptionsDetail("已应用\(preset.title)鼠标皮肤和尾焰。")
            if shouldSave {
                saveCurrentSettings()
            }
        } catch {
            cursorSkinOverlay.stop()
            cursorSkinOverlay.clearPresetImages()
            if wasSkinEnabled {
                try? cursorSkinOverlay.start()
            }
            cursorSkinSwitch.state = cursorSkinOverlay.isEnabled ? .on : .off

            cursorSmokeOverlay.stop()
            cursorSmokeOverlay.clearPresetConfiguration()
            if wasSmokeEnabled {
                syncEffectOpacitySettings()
                try? cursorSmokeOverlay.start()
            }
            cursorSmokeSwitch.state = cursorSmokeOverlay.isEnabled ? .on : .off

            activeBuiltInSkinPresetID = nil
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            updateSkinStatus()
            updateSmokeStatus()
            showDetail("应用\(preset.title)失败：\(error.localizedDescription)")
            showOptionsDetail("应用\(preset.title)失败：\(error.localizedDescription)")
        }
    }

    @objc private func applyRecommendedSettings() {
        do {
            try settingsManager.apply(
                mouseSpeed: mouseSpeedSlider.doubleValue,
                scrollSpeed: scrollSpeedSlider.doubleValue,
                naturalScroll: naturalScrollSwitch.state == .on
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
            cursorSmokeOverlay.emitsWhenIdle = false
            cursorAssistOverlay.stop()
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            eventOptimizer.stop()
            pendingRealtimeStart = false
            scrollBoostEnabled = false
            mouseSpeedSlider.doubleValue = defaultMouseSpeed
            scrollSpeedSlider.doubleValue = defaultScrollSpeed
            scrollGainSlider.doubleValue = 1.25
            skinSizeSlider.doubleValue = 42
            trailInitialOpacitySlider.doubleValue = AppSettingsArchive.defaultTrailInitialOpacity
            trailFadeRateSlider.doubleValue = AppSettingsArchive.defaultTrailFadeRate
            smokeInitialOpacitySlider.doubleValue = AppSettingsArchive.defaultSmokeInitialOpacity
            smokeFadeRateSlider.doubleValue = AppSettingsArchive.defaultSmokeFadeRate
            cursorSkinOverlay.displaySize = CGFloat(skinSizeSlider.doubleValue)
            naturalScrollSwitch.state = .on
            mouseTrailSwitch.state = .off
            cursorAssistSwitch.state = .off
            cursorSkinSwitch.state = .off
            cursorSmokeSwitch.state = .off
            cursorSmokeIdleSwitch.state = .off
            activeBuiltInSkinPresetID = nil
            syncCursorTrailStyle()
            syncCursorSmokeStyle()
            syncEffectOpacitySettings()
            updateSliderValueLabels()
            updateSkinStatus()
            updateSmokeStatus()
            try settingsManager.restoreDefaults()
            showDetail("已关闭鼠标残影、鼠标辅助和尾焰，并把当前会话的灵敏度恢复到默认档位。")
            showOptionsDetail("已关闭鼠标残影、鼠标辅助和尾焰并恢复默认灵敏度。")
            saveCurrentSettings()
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

        saveCurrentSettings()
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
}

private enum PermissionPane {
    case accessibility
    case inputMonitoring
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
