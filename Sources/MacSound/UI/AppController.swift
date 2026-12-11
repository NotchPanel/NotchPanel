import AppKit
import Combine
import SwiftUI

final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: NotchMetrics.collapsedWidth, height: NotchMetrics.collapsedHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        appearance = NSAppearance(named: .darkAqua)
    }
}

/// Hosts SwiftUI without painting an opaque rectangle over the notch corner.
@available(macOS 14.2, *)
final class ClearHostingView<Content: View>: NSHostingView<Content> {
    override var isOpaque: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
    }
}

/// Draws the black notch. The shape follows the view bounds, so it grows with the window.
@available(macOS 14.2, *)
final class NotchEarChrome: NSView {
    /// True when the top edge sits on the bezel. False for the menu-bar status item.
    var flushTop = true {
        didSet { needsDisplay = true; needsLayout = true }
    }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        context.addPath(NotchMetrics.earCGPath(in: bounds, yDown: false, flushTop: flushTop))
        context.setFillColor(NSColor.black.cgColor)
        context.fillPath()
    }

    override func layout() {
        super.layout()
        subviews.first?.frame = bounds
        guard let layer else { return }
        let mask = (layer.mask as? CAShapeLayer) ?? CAShapeLayer()
        mask.frame = bounds
        mask.path = NotchMetrics.earCGPath(in: bounds, yDown: layer.isGeometryFlipped, flushTop: flushTop)
        layer.mask = mask
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard NotchMetrics.earCGPath(in: bounds, yDown: false, flushTop: flushTop).contains(local) else { return nil }
        return super.hitTest(point)
    }
}

@available(macOS 14.2, *)
@MainActor
final class AppController: NSObject {
    private let engine = MixerEngine()
    private let islandPanel = IslandPanel()
    private let shapeView = NotchEarChrome(frame: .zero)
    private var statusItem: NSStatusItem?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var cancellable: Any?
    private var lastExpanded = false
    private var appliedFrame: NSRect = .zero
    private var frameTimer: Timer?
    private var animatingFrom: NSRect = .zero
    private var animatingTo: NSRect = .zero
    private var animatingStart: CFTimeInterval = 0
    private var animatingDuration: CFTimeInterval = 0.48

    func start() {
        let host = ClearHostingView(rootView: NotchRootView(engine: engine))
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.autoresizingMask = [.width, .height]
        clearBackground(host)
        shapeView.wantsLayer = true
        shapeView.layer?.isOpaque = false
        shapeView.layer?.backgroundColor = NSColor.clear.cgColor
        shapeView.autoresizingMask = [.width, .height]
        shapeView.addSubview(host)
        islandPanel.contentView = shapeView
        islandPanel.hasShadow = false

        let engine = self.engine
        cancellable = engine.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.layout(animated: true) }
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "didShowMixer") {
            engine.isExpanded = true
            defaults.set(true, forKey: "didShowMixer")
        }

        engine.start()
        layout(animated: false)
        if NotchLocator.notch() != nil {
            islandPanel.orderFrontRegardless()
        }
    }

    private func clearBackground(_ host: NSView) {
        host.wantsLayer = true
        host.layer?.isOpaque = false
        host.layer?.backgroundColor = NSColor.clear.cgColor
    }

    func stop() {
        frameTimer?.invalidate()
        engine.stop()
        removeMonitors()
    }

    @objc private func screenChanged() {
        layout(animated: false)
    }

    @objc private func toggleFromStatusItem() {
        engine.isExpanded.toggle()
        layout(animated: true)
    }

    private func layout(animated: Bool) {
        let notch = NotchLocator.notch()
        engine.anchoredToNotch = notch != nil
        if notch == nil {
            ensureStatusItem()
        } else if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }

        let expanded = engine.isExpanded
        let expansionChanged = expanded != lastExpanded
        if !expanded { IslandChrome.shared.infoOpen = false }
        placeIsland(notch, animated: animated && (expansionChanged || engine.isExpanded))

        if expanded {
            installMonitors()
            if expansionChanged { islandPanel.makeKey() }
        } else {
            removeMonitors()
        }
        lastExpanded = expanded
    }

    /// One black window. Collapsed it is the ear. Open, it grows down from the same top edge.
    private func placeIsland(_ notch: NotchLocator.Notch?, animated: Bool) {
        guard let notch else {
            shapeView.flushTop = false
            guard engine.isExpanded else {
                frameTimer?.invalidate()
                islandPanel.orderOut(nil)
                appliedFrame = .zero
                return
            }
            let reveal = !islandPanel.isVisible
            move(to: statusFrame(width: NotchMetrics.expandedWidth, height: contentHeight()), animated: animated)
            if reveal { islandPanel.orderFrontRegardless() }
            return
        }

        shapeView.flushTop = true
        let reveal = !islandPanel.isVisible
        move(to: islandFrame(notch), animated: animated)
        if reveal { islandPanel.orderFrontRegardless() }
    }

    /// Collapsed, the window already spans the hardware notch plus the ear, so opening
    /// grows both ends outward from the island instead of stretching the speaker side.
    private func islandFrame(_ notch: NotchLocator.Notch) -> NSRect {
        let screen = notch.screen.frame
        let collapsed = collapsedFrame(notch)
        guard engine.isExpanded else { return collapsed }

        let width = NotchMetrics.expandedWidth + NotchMetrics.islandTopRadius * 2
        let height = min(contentHeight(), screen.height - 16)
        var expandedX = notch.rect.midX - width / 2
        expandedX = min(max(expandedX, screen.minX + 6), screen.maxX - width - 6)
        return NSRect(x: expandedX, y: notch.rect.maxY - height, width: width, height: height)
    }

    private func collapsedFrame(_ notch: NotchLocator.Notch) -> NSRect {
        let height = notch.rect.height
        let right = notch.rect.maxX - NotchMetrics.earTuck + NotchMetrics.collapsedWidth
        let x = max(notch.rect.minX - NotchMetrics.notchTopRadius, notch.screen.frame.minX)
        let width = min(right, notch.screen.frame.maxX) - x
        return NSRect(x: x, y: notch.rect.maxY - height, width: width, height: height)
    }

    private func contentHeight() -> CGFloat {
        NotchMetrics.expandedHeight(
            appCount: engine.apps.count,
            showsWarning: engine.captureWarning != nil,
            showsNotice: engine.notice != nil
        )
    }

    private func move(to frame: NSRect, animated: Bool) {
        guard frame != appliedFrame || !islandPanel.isVisible else { return }
        let from = islandPanel.isVisible && appliedFrame != .zero ? islandPanel.frame : frame
        appliedFrame = frame
        guard animated, from != frame, from.width > 1, from.height > 1 else {
            frameTimer?.invalidate()
            islandPanel.setFrame(frame, display: true)
            shapeView.needsDisplay = true
            return
        }
        animatingFrom = from
        animatingTo = frame
        animatingStart = CACurrentMediaTime()
        animatingDuration = abs(frame.height - from.height) > NotchMetrics.lip ? 0.48 : 0.28
        frameTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                self?.stepFrame(timer)
            }
        }
        frameTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stepFrame(_ timer: Timer) {
        let raw = min(1, (CACurrentMediaTime() - animatingStart) / animatingDuration)
        let t = raw * raw * (3 - 2 * raw)
        islandPanel.setFrame(Self.lerp(animatingFrom, animatingTo, t), display: true)
        shapeView.needsLayout = true
        shapeView.needsDisplay = true
        if raw >= 1 {
            timer.invalidate()
            if frameTimer === timer { frameTimer = nil }
            islandPanel.setFrame(animatingTo, display: true)
        }
    }

    private static func lerp(_ a: NSRect, _ b: NSRect, _ t: Double) -> NSRect {
        let mix = { (u: CGFloat, v: CGFloat) in u + (v - u) * t }
        return NSRect(x: mix(a.origin.x, b.origin.x), y: mix(a.origin.y, b.origin.y), width: mix(a.width, b.width), height: mix(a.height, b.height))
    }

    private func statusFrame(width: CGFloat, height: CGFloat) -> NSRect {
        guard let button = statusItem?.button, let window = button.window else {
            let screen = NSScreen.main ?? NSScreen.screens[0]
            return NSRect(x: screen.frame.midX - width / 2, y: screen.visibleFrame.maxY - height - 8, width: width, height: height)
        }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        var x = rect.midX - width / 2
        if let screen = window.screen {
            x = min(max(x, screen.frame.minX + 8), screen.frame.maxX - width - 8)
        }
        return NSRect(x: x, y: rect.minY - 6 - height, width: width, height: height)
    }

    private func ensureStatusItem() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "speaker.wave.2.fill", accessibilityDescription: "MacSound")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.target = self
        item.button?.action = #selector(toggleFromStatusItem)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
    }

    private func installMonitors() {
        if globalMonitor == nil {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
                self?.collapseIfOutside()
            }
        }
        if localMonitor == nil {
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { [weak self] event in
                guard let self else { return event }
                if event.type == .keyDown, event.keyCode == 53 {
                    if IslandChrome.shared.infoOpen {
                        IslandChrome.shared.infoOpen = false
                        return nil
                    }
                    self.engine.isExpanded = false
                    self.layout(animated: true)
                    return nil
                }
                if event.type == .leftMouseDown {
                    self.collapseIfOutside()
                }
                return event
            }
        }
    }

    private func removeMonitors() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    private func collapseIfOutside() {
        guard engine.isExpanded else { return }
        let mouse = NSEvent.mouseLocation
        if islandPanel.isVisible, islandPanel.frame.contains(mouse) { return }
        // The help menu is its own window. A click inside it is not outside the mixer.
        if NSApp.windows.contains(where: { $0.isVisible && $0.frame.contains(mouse) }) { return }
        IslandChrome.shared.infoOpen = false
        engine.isExpanded = false
        layout(animated: true)
    }
}

enum NotchLocator {
    struct Notch {
        var screen: NSScreen
        var rect: CGRect
    }

    static func notch() -> Notch? {
        for screen in NSScreen.screens {
            guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { continue }
            guard left.width > 40, right.width > 40 else { continue }
            let width = screen.frame.width - left.width - right.width
            guard width > 40 else { continue }
            let height = max(screen.safeAreaInsets.top, 24)
            let rect = CGRect(
                x: screen.frame.minX + left.width,
                y: screen.frame.maxY - height,
                width: width,
                height: height
            )
            return Notch(screen: screen, rect: rect)
        }
        return nil
    }
}
