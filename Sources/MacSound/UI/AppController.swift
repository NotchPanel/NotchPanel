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

/// Draws the black notch continuation. The corner stays clear so the menu bar shows through.
@available(macOS 14.2, *)
final class NotchEarChrome: NSView {
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        context.addPath(NotchMetrics.earCGPath(in: bounds, yDown: false))
        context.setFillColor(NSColor.black.cgColor)
        context.fillPath()
    }

    override func layout() {
        super.layout()
        subviews.first?.frame = bounds
        guard let layer else { return }
        let mask = (layer.mask as? CAShapeLayer) ?? CAShapeLayer()
        mask.frame = bounds
        mask.path = NotchMetrics.earCGPath(in: bounds, yDown: layer.isGeometryFlipped)
        layer.mask = mask
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard NotchMetrics.earCGPath(in: bounds, yDown: false).contains(local) else { return nil }
        return super.hitTest(point)
    }
}

@available(macOS 14.2, *)
@MainActor
final class AppController: NSObject {
    private let engine = MixerEngine()
    private let earPanel = IslandPanel()
    private let mixerPanel = IslandPanel()
    private var statusItem: NSStatusItem?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var cancellable: Any?
    private var lastExpanded = false
    private var appliedEar: NSRect = .zero
    private var appliedMixer: NSRect = .zero
    private var mixerClosing = false

    func start() {
        let earHost = ClearHostingView(rootView: NotchEarView(engine: engine))
        earHost.sizingOptions = []
        earHost.safeAreaRegions = []
        clearBackground(earHost)
        let chrome = NotchEarChrome(frame: .zero)
        chrome.wantsLayer = true
        chrome.layer?.isOpaque = false
        chrome.layer?.backgroundColor = NSColor.clear.cgColor
        chrome.autoresizingMask = [.width, .height]
        chrome.addSubview(earHost)
        earPanel.contentView = chrome
        earPanel.hasShadow = false

        let mixerHost = NSHostingView(rootView: IslandView(engine: engine))
        mixerHost.sizingOptions = []
        mixerHost.safeAreaRegions = []
        clearBackground(mixerHost)
        mixerPanel.contentView = mixerHost

        let engine = self.engine
        cancellable = engine.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.layout(animated: engine.isExpanded != self?.lastExpanded) }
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
        earPanel.orderFrontRegardless()
    }

    private func clearBackground(_ host: NSView) {
        host.wantsLayer = true
        host.layer?.isOpaque = false
        host.layer?.backgroundColor = NSColor.clear.cgColor
    }

    func stop() {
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
        placeEar(notch)
        placeMixer(notch: notch, expanded: expanded, animated: animated && expansionChanged)

        if expanded {
            installMonitors()
        } else {
            removeMonitors()
        }
        lastExpanded = expanded
    }

    /// Black continuation of the notch, tucked under the housing and reaching to the right.
    private func placeEar(_ notch: NotchLocator.Notch?) {
        guard let notch else {
            earPanel.orderOut(nil)
            return
        }
        let width = NotchMetrics.collapsedWidth
        let height = notch.rect.height
        var x = notch.rect.maxX - NotchMetrics.earTuck
        let minX = notch.screen.frame.minX
        let maxX = notch.screen.frame.maxX - width
        x = min(max(x, minX), maxX)
        let frame = NSRect(x: x, y: notch.rect.minY, width: width, height: height)
        let reveal = !earPanel.isVisible || frame != appliedEar
        if frame != appliedEar {
            earPanel.setFrame(frame, display: true)
            appliedEar = frame
        }
        earPanel.contentView?.needsDisplay = true
        if reveal {
            earPanel.orderFrontRegardless()
        }
    }

    private func placeMixer(notch: NotchLocator.Notch?, expanded: Bool, animated: Bool) {
        guard expanded else {
            guard mixerPanel.isVisible, !mixerClosing else { return }
            mixerClosing = true
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                mixerPanel.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    self.mixerClosing = false
                    guard !self.engine.isExpanded else {
                        self.mixerPanel.alphaValue = 1
                        return
                    }
                    self.mixerPanel.orderOut(nil)
                    self.mixerPanel.alphaValue = 1
                }
            }
            return
        }
        mixerClosing = false

        let frame = mixerFrame(notch: notch)
        mixerPanel.hasShadow = true
        let opening = !mixerPanel.isVisible
        if opening {
            var start = frame
            start.size.height = 14
            start.origin.y = frame.maxY - 14
            mixerPanel.alphaValue = 1
            mixerPanel.setFrame(start, display: false)
            mixerPanel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = animated ? 0.22 : 0
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                mixerPanel.animator().setFrame(frame, display: true)
            }
            appliedMixer = frame
            mixerPanel.makeKey()
            earPanel.orderFrontRegardless()
            return
        }

        if frame != appliedMixer {
            if animated {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.18
                    context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    mixerPanel.animator().setFrame(frame, display: true)
                }
            } else {
                mixerPanel.setFrame(frame, display: true)
            }
            appliedMixer = frame
        }
    }

    private func mixerFrame(notch: NotchLocator.Notch?) -> NSRect {
        let width = NotchMetrics.expandedWidth
        let height = NotchMetrics.expandedHeight(
            appCount: engine.apps.count,
            showsWarning: engine.captureWarning != nil,
            showsNotice: engine.notice != nil
        )
        if let notch {
            let earRight = notch.rect.maxX - NotchMetrics.earTuck + NotchMetrics.bodyWidth
            var x = earRight - width
            x = min(max(x, notch.screen.frame.minX + 8), notch.screen.frame.maxX - width - 8)
            return NSRect(x: x, y: notch.rect.minY - height, width: width, height: height)
        }

        return statusFrame(width: width, height: height)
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
        if earPanel.isVisible, earPanel.frame.contains(mouse) { return }
        if mixerPanel.frame.contains(mouse) { return }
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
