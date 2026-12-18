import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum NotchMetrics {
    /// Reaches past the middle of the housing so the left edge stays behind the camera.
    static let earTuck: CGFloat = 108
    /// Black continuation to the right of the housing. Just wide enough for the icon.
    static let earVisible: CGFloat = 26
    /// Outward bulge where the bar meets the bezel. The corner sticks out, then curves back.
    static let notchTopRadius: CGFloat = 6
    /// Open island. Both top corners bulge past the side walls, then curve back.
    static let islandTopRadius: CGFloat = 14
    /// Outer bottom corner. A slight round, matching the hardware notch.
    static let notchBottomRadius: CGFloat = 8
    static let lip: CGFloat = 32
    /// Body width. The open frame adds the top bulges on both sides.
    static let expandedWidth: CGFloat = 600
    /// Share Worldwide split (controls | files) needs a wider shelf.
    static let shareExpandedWidth: CGFloat = 780

    static func expandedWidth(for module: IslandModule) -> CGFloat {
        switch module {
        case .share: return shareExpandedWidth
        default: return expandedWidth
        }
    }
    /// How far the bottom corners round once the notch has grown open.
    static let expandedCorner: CGFloat = 48
    /// Text and sliders stay inside the curves, with the same inset on both sides.
    static let contentInset: CGFloat = 28
    static let moduleSwitcher: CGFloat = 44
    static let moduleHeader: CGFloat = 32
    static let systemBlock: CGFloat = 96
    static let mixerRow: CGFloat = 64
    static let appsHeader: CGFloat = 22
    static let row: CGFloat = 72
    static let empty: CGFloat = 96
    static let footer: CGFloat = 20
    static let warning: CGFloat = 112
    static let notice: CGFloat = 32
    static let maxList: CGFloat = 360

    /// Straight part of the bar. The top corner bulges past this by `notchTopRadius`.
    static var bodyWidth: CGFloat { earTuck + earVisible }
    static var collapsedWidth: CGFloat { bodyWidth + notchTopRadius }
    static var collapsedHeight: CGFloat { lip }

    /// Black island. The top edge sits on the bezel and both top corners bulge outward
    /// past the side walls, then curve back. Collapsed, that bulge is the small ear.
    /// `flushTop` is false when the panel hangs under a menu-bar icon instead of the bezel.
    static func earCGPath(in rect: CGRect, yDown: Bool, flushTop: Bool = true) -> CGPath {
        let path = CGMutablePath()
        if !flushTop {
            let radius = min(expandedCorner, rect.width / 2, rect.height / 2)
            path.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
        } else if rect.height <= lip + 1 {
            islandShelfPath(in: rect, path: path, top: notchTopRadius, bottom: notchBottomRadius)
        } else {
            let grow = min(1, max(0, (rect.height - lip) / 80))
            let top = min(
                notchTopRadius + (islandTopRadius - notchTopRadius) * grow,
                rect.width / 2,
                rect.height / 2
            )
            let bottom = min(
                notchBottomRadius + (expandedCorner - notchBottomRadius) * grow,
                rect.width / 2,
                rect.height / 2
            )
            islandShelfPath(in: rect, path: path, top: top, bottom: bottom)
        }
        guard yDown else { return path }
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: rect.minY + rect.maxY)
        return path.copy(using: &flip) ?? path
    }

    /// Widest at the bezel. Each top corner sticks out past its side wall, then curves back.
    /// Bottom corners round inward on those walls.
    private static func islandShelfPath(in rect: CGRect, path: CGMutablePath, top: CGFloat, bottom: CGFloat) {
        let top = min(max(0, top), rect.width / 2, rect.height / 2)
        let bottom = min(max(0, bottom), max(0, rect.width / 2 - top), max(0, rect.height - top))
        let leftWall = rect.minX + top
        let rightWall = rect.maxX - top
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addArc(
            center: CGPoint(x: rect.maxX, y: rect.maxY - top),
            radius: top,
            startAngle: .pi / 2,
            endAngle: .pi,
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rightWall, y: rect.minY + bottom))
        path.addArc(
            tangent1End: CGPoint(x: rightWall, y: rect.minY),
            tangent2End: CGPoint(x: rightWall - bottom, y: rect.minY),
            radius: bottom
        )
        path.addLine(to: CGPoint(x: leftWall + bottom, y: rect.minY))
        path.addArc(
            tangent1End: CGPoint(x: leftWall, y: rect.minY),
            tangent2End: CGPoint(x: leftWall, y: rect.minY + bottom),
            radius: bottom
        )
        path.addLine(to: CGPoint(x: leftWall, y: rect.maxY - top))
        path.addArc(
            center: CGPoint(x: rect.minX, y: rect.maxY - top),
            radius: top,
            startAngle: 0,
            endAngle: .pi / 2,
            clockwise: false
        )
        path.closeSubpath()
    }

    static func expandedHeight(appCount: Int, showsWarning: Bool, showsNotice: Bool) -> CGFloat {
        let header = appCount == 0 ? 0 : appsHeader
        let list = appCount == 0 ? empty : min(CGFloat(appCount) * mixerRow, maxList)
        return lip + moduleSwitcher + systemBlock + (showsWarning ? warning : 0) + header + list + footer + (showsNotice ? notice : 0)
    }

    /// Clipboard / Files shelf height. Same list metrics as the mixer rows.
    static func moduleShelfHeight(itemCount: Int, showsNotice: Bool) -> CGFloat {
        let list = itemCount == 0 ? empty : min(CGFloat(itemCount) * row, maxList)
        let header = itemCount == 0 ? 0 : moduleHeader
        return lip + moduleSwitcher + header + list + footer + (showsNotice ? notice : 0)
    }

    static func fixedModuleHeight(_ body: CGFloat, showsNotice: Bool) -> CGFloat {
        lip + moduleSwitcher + body + footer + (showsNotice ? notice : 0)
    }

    /// Extra scroll inset so the last row can clear the shelf’s rounded bottom.
    static let scrollBottomInset: CGFloat = 36
    /// Fade height where half-scrolled rows ease out instead of a hard clip line.
    static let scrollBottomFade: CGFloat = 28
}

extension View {
    /// Soften the rectangular ScrollView clip against the shelf’s rounded bottom.
    func notchScrollBottomFade(_ height: CGFloat = NotchMetrics.scrollBottomFade) -> some View {
        mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(
                    colors: [.black, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: height)
            }
        }
    }
}

enum IslandModule: String, CaseIterable, Identifiable {
    case volume
    case clipboard
    case files
    case media
    case share
    case companion
    case more

    var id: String { rawValue }

    var title: String {
        switch self {
        case .volume: return "Volume"
        case .clipboard: return "Clipboard"
        case .files: return "Files"
        case .media: return "Media"
        case .share: return "Share"
        case .companion: return "Companion"
        case .more: return "More"
        }
    }

    var symbol: String {
        switch self {
        case .volume: return "speaker.wave.2"
        case .clipboard: return "doc.on.clipboard"
        case .files: return "tray"
        case .media: return "music.note"
        case .share: return "link"
        case .companion: return "iphone"
        case .more: return "ellipsis.circle"
        }
    }

    /// Filled SF Symbol for the selected segment.
    var symbolSelected: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .files: return "tray.fill"
        case .media: return "music.note"
        case .share: return "link"
        case .companion: return "iphone"
        case .more: return "ellipsis.circle.fill"
        }
    }

    /// Modules that keep a dropped Finder file.
    var acceptsFileDrop: Bool {
        switch self {
        case .files, .share: return true
        default: return false
        }
    }

    private static let defaultsKey = "islandModule"

    static var stored: IslandModule {
        IslandModule(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .volume
    }

    static func persist(_ module: IslandModule) {
        UserDefaults.standard.set(module.rawValue, forKey: defaultsKey)
    }
}

/// The help menu sits outside the notch window, so the click-outside monitor can see it.
@MainActor
final class IslandChrome: ObservableObject {
    static let shared = IslandChrome()
    @Published var infoOpen = false
    /// False while the shelf is moving, so the ear padding can settle with the frame.
    @Published var shelfIdle = true
    /// Becomes true early in the open so the mixer fades in with the shelf, not after it.
    @Published var shelfReady = false
    /// True while a Finder file drag is over the island, so tabs can open under the cursor.
    @Published var fileDragActive = false
    /// Frosted, see-through shelf when open. On by default; the context menu toggles it.
    @Published var glass: Bool = UserDefaults.standard.object(forKey: "notchpanelGlass") as? Bool ?? true {
        didSet { UserDefaults.standard.set(glass, forKey: "notchpanelGlass") }
    }
    @Published var activeModule: IslandModule = IslandModule.stored {
        didSet {
            guard activeModule != oldValue else { return }
            IslandModule.persist(activeModule)
        }
    }
}

@available(macOS 14.2, *)
struct NotchRootView: View {
    @ObservedObject var engine: MixerEngine
    @ObservedObject private var chrome = IslandChrome.shared
    @State private var reveal = false
    @State private var holdContent = false

    var body: some View {
        VStack(spacing: 0) {
            NotchEarView(engine: engine)
                .frame(height: NotchMetrics.lip)
            if holdContent && engine.isExpanded {
                IslandView(engine: engine)
                    .opacity(reveal ? 1 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            // Glass shelf: black at the top, easing to frosted glass near the bottom.
            // This sits above the blur view, so it always tints the blur.
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black.opacity(0.94), location: 0.6),
                    .init(color: .black.opacity(0.5), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .opacity(engine.isExpanded && chrome.glass ? 1 : 0)
            .animation(.easeOut(duration: 0.2), value: engine.isExpanded && chrome.glass)
        }
        .preferredColorScheme(.dark)
        .onAppear { syncReveal(engine.isExpanded, animate: false) }
        .onChange(of: engine.isExpanded) { _, open in
            syncReveal(open, animate: true)
        }
        .onChange(of: chrome.shelfIdle) { _, idle in
            guard idle, engine.isExpanded, !holdContent else { return }
            holdContent = true
            reveal = true
        }
        .onChange(of: chrome.shelfReady) { _, ready in
            guard ready, engine.isExpanded else { return }
            holdContent = true
            reveal = true
        }
    }

    /// The mixer mounts as the shelf starts opening and fades in under the mask.
    /// Closing drops it immediately so the shrink does not lay the sliders out each frame.
    private func syncReveal(_ open: Bool, animate: Bool) {
        if open {
            if animate {
                reveal = false
                holdContent = false
            } else {
                holdContent = true
                reveal = true
            }
        } else {
            reveal = false
            holdContent = false
        }
    }
}

@available(macOS 14.2, *)
struct IslandView: View {
    @ObservedObject var engine: MixerEngine
    @ObservedObject private var chrome = IslandChrome.shared
    @ObservedObject private var onboarding = OnboardingStore.shared

    var body: some View {
        Group {
            if onboarding.isWelcome {
                OnboardingWelcomeView()
            } else {
                VStack(spacing: 0) {
                    moduleSwitcher
                    if onboarding.isPickingTab {
                        OnboardingTabCallout()
                    } else if onboarding.isTouring {
                        OnboardingTourTip()
                    }
                    ZStack {
                        Group {
                            switch chrome.activeModule {
                            case .volume:
                                mixerBody
                            case .clipboard:
                                ClipboardView()
                            case .files:
                                FileTrayView()
                            case .media:
                                MediaView()
                            case .share:
                                ShareView()
                            case .companion:
                                CompanionView()
                            case .more:
                                MoreView()
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .opacity(onboarding.isPickingTab ? 0.42 : 1)

                        OnboardingPickOverlay()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    footer
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var moduleSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(IslandModule.allCases) { module in
                let selected = chrome.activeModule == module
                let tourTarget = onboarding.highlightedModule == module
                let tourLocked = onboarding.isTouring && !tourTarget
                Button {
                    if onboarding.handleTabClick(module) { return }
                    // Do not spring the whole shelf — AppKit resizes the panel on
                    // module change, and a SwiftUI layout animation pulls the top
                    // down for a frame (white menu bar flash).
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        chrome.activeModule = module
                    }
                } label: {
                    Image(systemName: selected || tourTarget ? module.symbolSelected : module.symbol)
                        .font(.system(size: 13, weight: selected || tourTarget ? .semibold : .regular))
                        .symbolRenderingMode(.monochrome)
                        .foregroundStyle(Color.white.opacity(
                            tourTarget ? 0.98 : (tourLocked ? 0.22 : (selected ? 0.95 : 0.55))
                        ))
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .contentShape(Rectangle())
                        .background {
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(
                                    tourTarget && onboarding.isPickingTab
                                        ? 0.16
                                        : (tourTarget
                                            ? 0.14
                                            : (selected
                                                ? (chrome.fileDragActive && module.acceptsFileDrop ? 0.2 : 0.12)
                                                : 0))
                                ))
                                .animation(.easeOut(duration: 0.2), value: selected || tourTarget)
                        }
                        .modifier(OnboardingTabPulse(active: tourTarget && onboarding.isPickingTab))
                }
                .buttonStyle(.plain)
                .disabled(tourLocked)
                .help(tourLocked ? "Finish this step first" : module.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityLabel(module.title)
                // Dragging across tabs opens each module so the drop lands in the right section.
                .onDrop(of: [.fileURL], isTargeted: moduleDropTarget(module)) { providers in
                    guard module.acceptsFileDrop else { return false }
                    if onboarding.isTouring, onboarding.highlightedModule != module { return false }
                    chrome.activeModule = module
                    return FileTrayStore.shared.ingestProviders(providers)
                }
            }
        }
        // Flush with the shelf — no outer capsule. Icons stay below the hardware notch.
        .padding(.top, 6)
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.moduleSwitcher, alignment: .bottom)
    }

    private func moduleDropTarget(_ module: IslandModule) -> Binding<Bool> {
        Binding(
            get: { false },
            set: { targeted in
                guard targeted else { return }
                chrome.fileDragActive = true
                if chrome.activeModule != module {
                    chrome.activeModule = module
                }
            }
        )
    }

    private var mixerBody: some View {
        VStack(spacing: 0) {
            systemBlock
            if let warning = engine.captureWarning {
                warningBlock(warning)
            }
            if engine.apps.isEmpty {
                emptyBlock
            } else {
                Text("APPS")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, NotchMetrics.contentInset)
                    .frame(height: NotchMetrics.appsHeader, alignment: .bottom)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(engine.apps) { app in
                            AppRow(engine: engine, app: app, meter: engine.meters[app.id] ?? 0)
                        }
                    }
                    .padding(.bottom, NotchMetrics.scrollBottomInset)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollContentBackground(.hidden)
                .notchScrollBottomFade()
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var systemBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("OUTPUT")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 8)
                Text(engine.outputName)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(height: 30, alignment: .bottom)
            .padding(.horizontal, NotchMetrics.contentInset)
            MixerRow(
                icon: AnyView(
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                ),
                name: "System",
                nameStyle: .primary,
                volume: engine.systemMuted ? 0 : engine.systemVolume,
                muted: engine.systemMuted,
                meter: 0,
                muteHelp: engine.systemMuted ? "Unmute Mac" : "Mute Mac",
                onVolume: { engine.setSystemVolume($0) },
                onEditing: { engine.setSystemSliderEditing($0) },
                onMute: engine.toggleSystemMute,
                onReset: nil
            )
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: NotchMetrics.systemBlock, alignment: .top)
    }

    private func warningBlock(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Privacy Settings", action: engine.openPrivacySettings)
                .font(.system(size: 11, weight: .semibold))
                .buttonStyle(.plain)
                .foregroundStyle(.primary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, NotchMetrics.contentInset)
        .padding(.bottom, 8)
        .frame(height: NotchMetrics.warning, alignment: .top)
    }

    private var emptyBlock: some View {
        VStack(spacing: 6) {
            Image(systemName: "waveform")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.tertiary)
                .symbolRenderingMode(.hierarchical)
            Text("Nothing is playing")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
            Text("Audio from any app shows up here.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    /// Only the notice line. License, help and links live in the More tab.
    private var footer: some View {
        VStack(spacing: 6) {
            if let notice = engine.notice {
                Text(notice)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, NotchMetrics.contentInset)
            }
        }
        .padding(.bottom, 12)
        .frame(
            height: NotchMetrics.footer + (engine.notice == nil ? 0 : NotchMetrics.notice),
            alignment: .top
        )
    }

    private func percent(_ value: Float) -> String {
        "\(Int((value * 100).rounded()))%"
    }
}

@available(macOS 14.2, *)
struct NotchEarView: View {
    @ObservedObject var engine: MixerEngine
    @ObservedObject private var chrome = IslandChrome.shared
    @State private var hovering = false
    @State private var fileDropTargeted = false

    var body: some View {
        Button(action: engine.toggleExpanded) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Image(systemName: engine.symbolName)
                    .font(.system(size: 11, weight: .medium))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(.white.opacity(iconOpacity))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.trailing, 4)
                    .frame(width: NotchMetrics.earVisible)
            }
            .padding(.trailing, engine.isExpanded && chrome.shelfIdle ? NotchMetrics.contentInset : NotchMetrics.notchTopRadius)
            .animation(.easeOut(duration: 0.12), value: chrome.shelfIdle)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        // Collapsed ear is a Finder drop target: open the shelf, then keep the file in Files.
        .onDrop(of: [.fileURL], isTargeted: $fileDropTargeted) { providers in
            chrome.activeModule = .files
            if !engine.isExpanded { engine.isExpanded = true }
            return FileTrayStore.shared.ingestProviders(providers)
        }
        .onChange(of: fileDropTargeted) { _, targeted in
            guard targeted else { return }
            chrome.fileDragActive = true
            if !engine.isExpanded { engine.isExpanded = true }
        }
        .accessibilityLabel("NotchPanel")
        .accessibilityHint("Shows a volume slider for each app that is playing")
        .contextMenu {
            Button(chrome.glass ? "Solid Background" : "Glass Background") {
                chrome.glass.toggle()
            }
            Button(engine.launchesAtLogin ? "Don’t Open at Login" : "Open at Login") {
                engine.setLaunchAtLogin(!engine.launchesAtLogin)
            }
            Divider()
            Button("Quit NotchPanel") { NSApp.terminate(nil) }
        }
    }

    /// Quiet enough to read as part of the notch. Hover and the open mixer make it clearer.
    private var iconOpacity: Double {
        if engine.isExpanded { return 0.92 }
        if hovering { return 0.8 }
        return 0.46
    }
}

@available(macOS 14.2, *)
private struct AppRow: View {
    @ObservedObject var engine: MixerEngine
    let app: AudioApp
    let meter: Float

    var body: some View {
        MixerRow(
            icon: AnyView(appIcon),
            name: app.name,
            nameStyle: app.isPlaying ? .primary : .secondary,
            volume: app.volume,
            muted: app.isMuted,
            meter: app.isPlaying && !app.isMuted ? min(1, sqrt(max(0, meter))) : 0,
            muteHelp: app.isMuted ? "Unmute \(app.name)" : "Mute \(app.name)",
            onVolume: { engine.setVolume($0, for: app.id) },
            onEditing: { engine.setSliderEditing($0, for: app.id) },
            onMute: { engine.toggleMute(for: app.id) },
            onReset: { engine.reset(id: app.id) }
        )
    }

    @ViewBuilder
    private var appIcon: some View {
        if let path = app.iconPath {
            Image(nsImage: IconCache.image(for: path))
                .resizable()
                .frame(width: 28, height: 28)
        } else {
            Image(systemName: "waveform")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
        }
    }
}

/// One volume row: icon, name and percent on top, native Apple slider + live level below.
private struct MixerRow: View {
    let icon: AnyView
    let name: String
    let nameStyle: HierarchicalShapeStyle
    let volume: Float
    let muted: Bool
    let meter: Float
    let muteHelp: String
    let onVolume: (Float) -> Void
    let onEditing: (Bool) -> Void
    let onMute: () -> Void
    let onReset: (() -> Void)?

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(nameStyle)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(muted ? "Muted" : "\(Int((volume * 100).rounded()))%")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                        .onTapGesture(count: 2) { onReset?() }
                        .help(onReset == nil ? "" : "Double-click to restore full volume")
                    Button(action: onMute) {
                        Image(systemName: muted || volume <= 0.001 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(muted ? .secondary : .primary)
                            .frame(width: 22, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(muteHelp)
                }
                Slider(
                    value: Binding(
                        get: { Double(volume) },
                        set: { onVolume(Float($0)) }
                    ),
                    in: 0...1,
                    onEditingChanged: onEditing
                )
                .controlSize(.small)
                .opacity(muted ? 0.45 : 1)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        if meter > 0.02 {
                            Capsule()
                                .fill(.primary.opacity(0.85))
                                .frame(width: max(0, geo.size.width * CGFloat(meter)))
                        }
                    }
                }
                .frame(height: 3)
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.mixerRow)
    }
}

private enum IconCache {
    private static var images: [String: NSImage] = [:]

    static func image(for path: String?) -> NSImage {
        guard let path else { return symbol }
        if let cached = images[path] { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: 32, height: 32)
        images[path] = image
        return image
    }

    private static let symbol: NSImage = {
        let config = NSImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        return NSImage(systemSymbolName: "app.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) ?? NSImage()
    }()
}
