import AppKit
import Combine
import QuartzCore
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
        let menu = NSWindow.Level.mainMenu.rawValue
        level = NSWindow.Level(rawValue: menu + 3)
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

/// Black notch shelf. The window stays on the larger frame while this shape eases
/// between the ear and the open island, so AppKit is not resizing on every tick.
/// The path runs in the window server. This app is a menu-bar agent, so a main-thread
/// display link stalls whenever SwiftUI lays out the mixer.
@available(macOS 14.2, *)
final class NotchEarChrome: NSView {
    /// True when the top edge sits on the bezel. False for the menu-bar status item.
    var flushTop = true {
        didSet {
            guard flushTop != oldValue else { return }
            needsLayout = true
        }
    }

    /// Finder file drag entered the ear / island. Opens the shelf before a drop.
    var onFileDragEntered: (() -> Void)?
    /// Drag left the island or finished. Safe to clear drag chrome.
    var onFileDragEnded: (() -> Void)?

    /// While a shelf animation is running, layout must not replace the shelf path.
    private var shelfHeld = false
    private var shelfToken = 0
    private var shownShelf: NSRect = .zero
    private let fillLayer = CAShapeLayer()
    private let maskLayer = CAShapeLayer()
    /// Hairline along the open shelf edge. Gives the glass a defined rim.
    private let rimLayer = CAShapeLayer()
    private let rimMask: CALayer = {
        let layer = CALayer()
        layer.backgroundColor = NSColor.black.cgColor
        return layer
    }()
    /// Blurs the desktop behind the open shelf. Hidden while collapsed so the ear stays
    /// solid black like the hardware notch.
    private let glassView: NSVisualEffectView = {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        view.autoresizingMask = [.width, .height]
        view.alphaValue = 0
        view.isHidden = true
        return view
    }()
    /// True while the shelf is open and the Glass setting is on.
    var glassActive = false {
        didSet {
            guard glassActive != oldValue else { return }
            applyGlass()
        }
    }

    /// The SwiftUI host. The blur view also lives in this view, so `subviews.first` is not it.
    private var host: NSView? { subviews.first { $0 !== glassView } }
    private var shelfDone: (() -> Void)?
    private var shelfLink: CADisplayLink?
    private var shelfFromRect: NSRect = .zero
    private var shelfToRect: NSRect = .zero
    private var shelfStartTime: CFTimeInterval = 0
    private var shelfDuration: CFTimeInterval = 0.48
    private var shelfEase: (CGFloat, CGFloat, CGFloat, CGFloat) = (0.22, 0.8, 0.2, 1)
    private var trackHost = false
    private var registeredForFileDrag = false
    var shelfAnimationRunning: Bool { shelfHeld }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard !registeredForFileDrag else { return }
        registerForDraggedTypes([.fileURL])
        registeredForFileDrag = true
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard Self.pasteboardHasFiles(sender.draggingPasteboard) else { return [] }
        onFileDragEntered?()
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard Self.pasteboardHasFiles(sender.draggingPasteboard) else { return [] }
        onFileDragEntered?()
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        // Expanding the shelf can fire exited while the cursor is still over us.
        // Clear on mouse-up / conclude instead.
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        Self.pasteboardHasFiles(sender.draggingPasteboard)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        // Fallback when the drop lands on chrome that SwiftUI did not claim (ear / volume).
        let ok = FileTrayStore.shared.ingestPasteboard(sender.draggingPasteboard)
        if ok {
            IslandChrome.shared.activeModule = .files
            onFileDragEntered?()
        }
        onFileDragEnded?()
        return ok
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        onFileDragEnded?()
    }

    private static func pasteboardHasFiles(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.availableType(from: [.fileURL]) != nil
    }

    func holdShelfMask() {
        shelfHeld = true
    }

    /// Keep the SwiftUI host at `rect` while the window grows, so the mixer is not
    /// laid out in the same turn that starts the shelf animation.
    func pinContent(to rect: NSRect) {
        guard let host else { return }
        host.autoresizingMask = []
        host.frame = rect
    }

    func releaseContent() {
        guard let host else { return }
        host.autoresizingMask = [.width, .height]
        host.frame = bounds
    }

    func syncShelfToBounds() {
        endShelfAnimation()
        shelfHeld = false
        releaseContent()
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    override var isOpaque: Bool { false }

    override func layout() {
        super.layout()
        if !shelfHeld {
            host?.frame = bounds
        }
        attachLayers()
        guard !shelfHeld else { return }
        applyShelf(bounds)
    }

    /// Eases the shelf between two local rects. The window frame stays put until the motion ends.
    /// Each frame rebuilds the shelf path, so the corners stay round instead of collapsing
    /// into a rectangle the way a path-to-path morph does.
    func animateShelf(from localStart: NSRect?, to localEnd: NSRect, opening: Bool, reveal: (() -> Void)? = nil, completion: @escaping () -> Void) {
        shelfLink?.invalidate()
        shelfLink = nil
        shelfToken += 1
        shelfHeld = true
        attachLayers()
        shelfDone = completion
        let startRect = localStart ?? (shownShelf.width > 1 ? shownShelf : localEnd)
        guard layer != nil, startRect.width > 1, startRect.height > 1, localEnd.width > 1, localEnd.height > 1 else {
            shelfHeld = false
            shelfDone = nil
            completion()
            return
        }

        shelfFromRect = startRect
        shelfToRect = localEnd
        shelfStartTime = 0
        // Short and decisive. On open, mount the mixer under the mask immediately
        // so the controls appear with the shelf instead of after an empty black pane.
        shelfDuration = opening ? 0.24 : 0.18
        shelfEase = (0.2, 0.9, 0.2, 1)
        trackHost = !opening
        applyShelfRect(startRect)
        pinContent(to: startRect)
        if opening, let reveal {
            trackHost = false
            releaseContent()
            DispatchQueue.main.async { reveal() }
        }

        let link = displayLink(target: self, selector: #selector(stepShelf(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        shelfLink = link
    }

    deinit {
        shelfLink?.invalidate()
    }

    func cancelShelfAnimation() {
        endShelfAnimation()
        shelfHeld = false
        trackHost = false
        releaseContent()
        if window != nil {
            applyShelf(bounds)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        let path = fillLayer.presentation()?.path ?? fillLayer.path ?? NotchMetrics.earCGPath(in: bounds, yDown: false, flushTop: flushTop)
        guard path.contains(local) else { return nil }
        return super.hitTest(point)
    }

    @objc private func stepShelf(_ link: CADisplayLink) {
        guard link === shelfLink else {
            link.invalidate()
            return
        }
        if shelfStartTime == 0 { shelfStartTime = link.timestamp }
        let raw = min(1, max(0, (link.timestamp - shelfStartTime) / shelfDuration))
        let t = Self.unitBezier(raw, shelfEase.0, shelfEase.1, shelfEase.2, shelfEase.3)
        let rect = raw >= 1 ? shelfToRect : Self.lerp(shelfFromRect, shelfToRect, t)
        applyShelfRect(rect)
        if trackHost { pinContent(to: rect) }
        guard raw >= 1 else { return }
        let done = shelfDone
        shelfDone = nil
        endShelfAnimation()
        done?()
    }

    private func endShelfAnimation() {
        shelfToken += 1
        shelfLink?.invalidate()
        shelfLink = nil
        fillLayer.removeAnimation(forKey: "path")
        maskLayer.removeAnimation(forKey: "path")
    }

    private static func lerp(_ a: NSRect, _ b: NSRect, _ t: CGFloat) -> NSRect {
        NSRect(
            x: a.minX + (b.minX - a.minX) * t,
            y: a.minY + (b.minY - a.minY) * t,
            width: a.width + (b.width - a.width) * t,
            height: a.height + (b.height - a.height) * t
        )
    }

    /// Cubic bezier with endpoints (0,0) and (1,1). `x` is clock progress; the result is eased progress.
    private static func unitBezier(_ x: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> CGFloat {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        var t = x
        for _ in 0..<8 {
            let estimate = sample(t, x1, x2)
            let slope = sampleSlope(t, x1, x2)
            if abs(estimate - x) < 0.0008 { break }
            if abs(slope) < 0.0001 { break }
            t = min(1, max(0, t - (estimate - x) / slope))
        }
        return sample(t, y1, y2)
    }

    private static func sample(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat {
        ((1 - 3 * b + 3 * a) * t + (3 * b - 6 * a)) * t * t + 3 * a * t
    }

    private static func sampleSlope(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat {
        (3 * (1 - 3 * b + 3 * a) * t + 2 * (3 * b - 6 * a)) * t + 3 * a
    }

    private func attachLayers() {
        wantsLayer = true
        guard let layer else { return }
        fillLayer.fillColor = NSColor.black.withAlphaComponent(glassActive ? 0 : 1).cgColor
        fillLayer.zPosition = -1
        if fillLayer.superlayer !== layer {
            layer.insertSublayer(fillLayer, at: 0)
        }
        if glassView.superview !== self {
            glassView.frame = bounds
            addSubview(glassView, positioned: .below, relativeTo: nil)
        }
        // No rim stroke: the bottom edge of the path is a long flat segment between
        // the corner arcs, and reads as a hard white hairline under the shelf.
        rimLayer.opacity = 0
        if rimLayer.superlayer !== nil {
            rimLayer.removeFromSuperlayer()
        }
        maskLayer.fillColor = NSColor.black.cgColor
        if layer.mask !== maskLayer {
            layer.mask = maskLayer
        }
        let scale = window?.backingScaleFactor ?? 2
        fillLayer.contentsScale = scale
        maskLayer.contentsScale = scale
    }

    private func applyGlass() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        fillLayer.fillColor = NSColor.black.withAlphaComponent(glassActive ? 0 : 1).cgColor
        CATransaction.commit()
        if glassActive { glassView.isHidden = false }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            glassView.animator().alphaValue = glassActive ? 1 : 0
        } completionHandler: { [weak self] in
            guard let self, !self.glassActive else { return }
            self.glassView.isHidden = true
        }
    }

    private func applyShelf(_ rect: NSRect) {
        applyShelfRect(rect)
    }

    private func applyShelfRect(_ rect: NSRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fillLayer.frame = bounds
        fillLayer.path = NotchMetrics.earCGPath(in: rect, yDown: false, flushTop: flushTop)
        maskLayer.frame = bounds
        // The view layer's mask shares the view's coordinate space.
        maskLayer.path = NotchMetrics.earCGPath(
            in: rect,
            yDown: layer?.isGeometryFlipped ?? false,
            flushTop: flushTop
        )
        CATransaction.commit()
        shownShelf = rect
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
    private var cancellables = Set<AnyCancellable>()
    private var lastExpanded = false
    private var appliedFrame: NSRect = .zero

    private struct LayoutKey: Equatable {
        var expanded: Bool
        var appCount: Int
        var warning: Bool
        var notice: Bool
    }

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
        shapeView.onFileDragEntered = { [weak self] in
            self?.handleFileDragEntered()
        }
        shapeView.onFileDragEnded = { [weak self] in
            self?.handleFileDragEnded()
        }

        let engine = self.engine
        // The engine publishes meter levels many times a second and layout() itself writes
        // to the engine. Only re-run layout when something that changes the shelf size does.
        engine.objectWillChange
            .receive(on: DispatchQueue.main)
            .map { [weak self] _ -> LayoutKey? in
                guard let self else { return nil }
                return LayoutKey(
                    expanded: self.engine.isExpanded,
                    appCount: self.engine.apps.count,
                    warning: self.engine.captureWarning != nil,
                    notice: self.engine.notice != nil
                )
            }
            .removeDuplicates()
            .sink { [weak self] _ in self?.layout(animated: true) }
            .store(in: &cancellables)
        IslandChrome.shared.$glass
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncGlass() }
            .store(in: &cancellables)
        IslandChrome.shared.$activeModule
            .dropFirst()
            .receive(on: DispatchQueue.main)
            // Module swaps only change height; never run the open/close shelf path.
            .sink { [weak self] _ in self?.layout(animated: false) }
            .store(in: &cancellables)
        ClipboardStore.shared.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard IslandChrome.shared.activeModule == .clipboard else { return }
                self?.layout(animated: true)
            }
            .store(in: &cancellables)
        FileTrayStore.shared.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard IslandChrome.shared.activeModule == .files else { return }
                self?.layout(animated: true)
            }
            .store(in: &cancellables)
        LocalHub.shared.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                let module = IslandChrome.shared.activeModule
                guard module == .share || module == .companion else { return }
                self?.layout(animated: true)
            }
            .store(in: &cancellables)
        CompanionRelay.shared.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard IslandChrome.shared.activeModule == .companion else { return }
                self?.layout(animated: true)
            }
            .store(in: &cancellables)
        NowPlayingStore.shared.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard IslandChrome.shared.activeModule == .media else { return }
                self?.layout(animated: true)
            }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(openAlerts),
            name: .macSoundOpenAlerts,
            object: nil
        )

        OnboardingStore.shared.attach(engine: engine)
        OnboardingStore.shared.prepareAtLaunch()
        let showingWelcome = OnboardingStore.shared.shouldShowAtLaunch
        if showingWelcome {
            engine.isExpanded = true
            OnboardingStore.shared.beginWelcome()
        }

        OnboardingStore.shared.$phase
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] phase in
                self?.layout(animated: false)
                // Leave welcome before System Audio / LAN prompts so they don’t cover hello.
                if case .welcome = phase { return }
                self?.startPermissionSensitiveServices(afterWelcome: true)
            }
            .store(in: &cancellables)
        OnboardingStore.shared.$stage
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.layout(animated: false) }
            .store(in: &cancellables)

        NotchInboxStore.shared.shouldBanner = { [weak engine] in
            !(engine?.isExpanded ?? false)
        }
        LocalHub.shared.attach(engine: engine)
        CompanionRelay.shared.attach(engine: engine)
        ClipboardStore.shared.start()
        FileTrayStore.shared.start()
        CloudShare.shared.start()
        NotchInboxStore.shared.start()
        NowPlayingStore.shared.start()
        if !showingWelcome {
            startPermissionSensitiveServices(afterWelcome: false)
        }
        layout(animated: false)
        if NotchLocator.notch() != nil {
            islandPanel.orderFrontRegardless()
        }
    }

    /// Mixer taps and the LAN hub trigger TCC sheets; keep them off the hello animation.
    private var permissionServicesStarted = false

    private func startPermissionSensitiveServices(afterWelcome: Bool) {
        guard !permissionServicesStarted else { return }
        permissionServicesStarted = true
        let boot: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            LocalHub.shared.start()
            self.engine.start()
        }
        if afterWelcome {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                boot()
            }
        } else {
            boot()
        }
    }

    private func clearBackground(_ host: NSView) {
        host.wantsLayer = true
        host.layer?.isOpaque = false
        host.layer?.backgroundColor = NSColor.clear.cgColor
    }

    func stop() {
        shapeView.cancelShelfAnimation()
        engine.stop()
        ClipboardStore.shared.stop()
        FileTrayStore.shared.stop()
        NotchInboxStore.shared.stop()
        NowPlayingStore.shared.stop()
        LocalHub.shared.stop()
        CompanionRelay.shared.stop()
        removeMonitors()
    }

    @objc private func screenChanged() {
        NotchLocator.invalidate()
        layout(animated: false)
    }

    @objc private func openAlerts() {
        // A tapped macOS banner just opens the shelf where it was.
        engine.isExpanded = true
        layout(animated: true)
    }

    @objc private func toggleFromStatusItem() {
        engine.isExpanded.toggle()
        layout(animated: true)
    }

    private func layout(animated: Bool) {
        let notch = NotchLocator.notch()
        // @Published fires objectWillChange on every write, even an equal one.
        if engine.anchoredToNotch != (notch != nil) { engine.anchoredToNotch = notch != nil }
        if notch == nil {
            ensureStatusItem()
        } else if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }

        let expanded = engine.isExpanded
        let expansionChanged = expanded != lastExpanded
        if !expanded { IslandChrome.shared.infoOpen = false }
        // Only animate open/close. Resizing between modules while expanded must not
        // run the shrink shelf path — it pins the SwiftUI host and tucks the tab bar under the notch.
        placeIsland(notch, animated: animated && expansionChanged)

        if expanded {
            installMonitors()
            if expansionChanged { islandPanel.makeKey() }
        } else {
            removeMonitors()
        }
        lastExpanded = expanded
        syncGlass()
    }


    private func syncGlass() {
        shapeView.glassActive = engine.isExpanded && IslandChrome.shared.glass
    }

    /// One black window. Collapsed it is the ear. Open, it grows down from the same top edge.
    private func placeIsland(_ notch: NotchLocator.Notch?, animated: Bool) {
        guard let notch else {
            shapeView.flushTop = false
            guard engine.isExpanded else {
                shapeView.cancelShelfAnimation()
                islandPanel.orderOut(nil)
                appliedFrame = .zero
                return
            }
            let reveal = !islandPanel.isVisible
            let width = NotchMetrics.expandedWidth(for: IslandChrome.shared.activeModule)
            move(to: statusFrame(width: width, height: contentHeight()), animated: animated)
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
        guard engine.isExpanded else { return collapsedFrame(notch) }

        let body = NotchMetrics.expandedWidth(for: IslandChrome.shared.activeModule)
        let width = body + NotchMetrics.islandTopRadius * 2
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
        let notice = engine.notice != nil
        if OnboardingStore.shared.isWelcome {
            // Welcome: 3D hello artwork + title + Continue.
            return NotchMetrics.lip + 320 + (notice ? NotchMetrics.notice : 0)
        }
        let tourExtra: CGFloat = {
            guard OnboardingStore.shared.isTouring else { return 0 }
            if OnboardingStore.shared.isPickingTab {
                return OnboardingStore.tourCalloutHeight
            }
            return OnboardingStore.tourTipHeight
        }()
        let base: CGFloat = {
            switch IslandChrome.shared.activeModule {
            case .volume:
                return NotchMetrics.expandedHeight(
                    appCount: engine.apps.count,
                    showsWarning: engine.captureWarning != nil,
                    showsNotice: notice
                )
            case .clipboard:
                let count = ClipboardStore.shared.items.count
                if count == 0 {
                    return NotchMetrics.fixedModuleHeight(220, showsNotice: notice)
                }
                return NotchMetrics.moduleShelfHeight(itemCount: count, showsNotice: notice)
            case .files:
                let count = FileTrayStore.shared.items.count
                if count == 0 {
                    return NotchMetrics.fixedModuleHeight(220, showsNotice: notice)
                }
                return NotchMetrics.moduleShelfHeight(itemCount: count, showsNotice: notice)
            case .more:
                return NotchMetrics.fixedModuleHeight(340, showsNotice: notice)
            case .media:
                return NotchMetrics.fixedModuleHeight(248, showsNotice: notice)
            case .share:
                // Two-column Worldwide layout (left controls, right file lists).
                return NotchMetrics.fixedModuleHeight(360, showsNotice: notice)
            case .companion:
                return NotchMetrics.fixedModuleHeight(368, showsNotice: notice)
            }
        }()
        return base + tourExtra
    }

    private func move(to frame: NSRect, animated: Bool) {
        guard frame != appliedFrame || !islandPanel.isVisible else { return }
        let current = islandPanel.isVisible && appliedFrame != .zero ? islandPanel.frame : frame
        let interrupting = shapeView.shelfAnimationRunning
        appliedFrame = frame
        guard animated, (current != frame || interrupting), current.width > 1, current.height > 1 else {
            shapeView.cancelShelfAnimation()
            IslandChrome.shared.shelfIdle = true
            IslandChrome.shared.shelfReady = true
            setPanelFrame(frame)
            shapeView.syncShelfToBounds()
            return
        }

        // Keep the window on the larger of the two rects for the whole motion so the
        // shelf is never clipped, and so the window server is not resized every frame.
        // Screen updates stay held until the mask animation is attached, so the resize
        // itself is not a visible pop.
        islandPanel.disableScreenUpdatesUntilFlush()
        let stage = stageFrame(current, frame)
        let frameChanged = islandPanel.frame != stage
        if frameChanged {
            shapeView.holdShelfMask()
            shapeView.pinContent(to: shapeView.bounds)
            setPanelFrame(stage)
        }
        let end = localRect(of: frame, in: islandPanel.frame)
        let start: NSRect? = interrupting && !frameChanged ? nil : localRect(of: current, in: islandPanel.frame)
        if frameChanged, let start {
            // The host was pinned in the old window. Put it back on the ear inside the stage.
            shapeView.pinContent(to: start)
        }
        let opening = frame.height >= stage.height - 0.5 && frame.width >= stage.width - 8
        // The mixer leaves the tree before the shelf steps, so those steps only move the ear.
        shapeView.layoutSubtreeIfNeeded()
        IslandChrome.shared.shelfIdle = false
        IslandChrome.shared.shelfReady = false
        shapeView.animateShelf(from: start, to: end, opening: opening, reveal: opening ? {
            IslandChrome.shared.shelfReady = true
        } : nil) { [weak self] in
            guard let self, self.appliedFrame == frame else { return }
            self.islandPanel.disableScreenUpdatesUntilFlush()
            if self.islandPanel.frame != frame {
                self.setPanelFrame(frame)
            }
            self.shapeView.syncShelfToBounds()
            IslandChrome.shared.shelfIdle = true
        }
    }

    /// One resize, drawn once. Implicit Core Animation on the window frame is disabled
    /// so it cannot fight the shelf animation.
    private func setPanelFrame(_ frame: NSRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        islandPanel.setFrame(frame, display: false)
        CATransaction.commit()
        shapeView.needsDisplay = true
        shapeView.layoutSubtreeIfNeeded()
    }

    private func stageFrame(_ a: NSRect, _ b: NSRect) -> NSRect {
        if abs(a.height - b.height) > 0.5 { return a.height > b.height ? a : b }
        return a.width >= b.width ? a : b
    }

    private func localRect(of screenRect: NSRect, in windowFrame: NSRect) -> NSRect {
        NSRect(
            x: screenRect.minX - windowFrame.minX,
            y: screenRect.minY - windowFrame.minY,
            width: screenRect.width,
            height: screenRect.height
        )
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
        let image = NSImage(systemSymbolName: "speaker.wave.2.fill", accessibilityDescription: "NotchPanel")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.target = self
        item.button?.action = #selector(toggleFromStatusItem)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
    }

    private func handleFileDragEntered() {
        IslandChrome.shared.fileDragActive = true
        guard !engine.isExpanded else { return }
        engine.isExpanded = true
        layout(animated: true)
    }

    private func handleFileDragEnded() {
        IslandChrome.shared.fileDragActive = false
    }

    private func installMonitors() {
        if globalMonitor == nil {
            // Dismiss on mouse-up, not mouse-down. A Finder click that starts a
            // file drag must not close the shelf before the drop can land.
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] _ in
                self?.handleFileDragEnded()
                self?.collapseIfOutside()
            }
        }
        if localMonitor == nil {
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .keyDown]) { [weak self] event in
                guard let self else { return event }
                if event.type == .keyDown, event.keyCode == 53 {
                    if IslandChrome.shared.infoOpen {
                        IslandChrome.shared.infoOpen = false
                        return nil
                    }
                    // Keep the shelf open through first-launch onboarding.
                    if OnboardingStore.shared.isActive { return nil }
                    self.engine.isExpanded = false
                    self.layout(animated: true)
                    return nil
                }
                if event.type == .leftMouseUp {
                    self.handleFileDragEnded()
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
        // Keep the shelf open while a file drag is still over the island.
        if IslandChrome.shared.fileDragActive { return }
        // First-launch welcome / tour must not dismiss on outside click.
        if OnboardingStore.shared.isActive { return }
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

    /// Screen geometry lookups go through the window server. Cache until the display setup changes.
    private static var cache: Notch??

    static func invalidate() { cache = nil }

    static func notch() -> Notch? {
        if let cache { return cache }
        let found = locate()
        cache = .some(found)
        return found
    }

    private static func locate() -> Notch? {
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
