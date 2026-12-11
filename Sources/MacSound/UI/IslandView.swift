import AppKit
import SwiftUI

enum NotchMetrics {
    /// Reaches past the middle of the housing so the left edge stays behind the camera.
    static let earTuck: CGFloat = 108
    /// Black continuation to the right of the housing. Just wide enough for the icon.
    static let earVisible: CGFloat = 26
    /// Outward bulge where the bar meets the bezel. The corner sticks out, then curves back.
    static let notchTopRadius: CGFloat = 6
    /// Outer bottom corner. A slight round, matching the hardware notch.
    static let notchBottomRadius: CGFloat = 8
    static let lip: CGFloat = 32
    static let expandedWidth: CGFloat = 344
    static let systemBlock: CGFloat = 88
    static let row: CGFloat = 72
    static let empty: CGFloat = 96
    static let footer: CGFloat = 46
    static let warning: CGFloat = 112
    static let notice: CGFloat = 32
    static let maxList: CGFloat = 360

    /// Straight part of the bar. The top corner bulges past this by `notchTopRadius`.
    static var bodyWidth: CGFloat { earTuck + earVisible }
    static var collapsedWidth: CGFloat { bodyWidth + notchTopRadius }
    static var collapsedHeight: CGFloat { lip }

    /// Black bar. The left edge stays square under the camera.
    /// The top-right corner bulges outward into the bezel, then curves back to the side.
    /// The bottom-right corner is a slight inward round.
    static func earCGPath(in rect: CGRect, yDown: Bool) -> CGPath {
        let top = min(notchTopRadius, rect.width / 2, rect.height / 3)
        let bottom = min(notchBottomRadius, rect.width / 2, rect.height / 2)
        let wall = rect.maxX - top
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addArc(
            center: CGPoint(x: rect.maxX, y: rect.maxY - top),
            radius: top,
            startAngle: .pi / 2,
            endAngle: .pi,
            clockwise: false
        )
        path.addLine(to: CGPoint(x: wall, y: rect.minY + bottom))
        path.addArc(
            tangent1End: CGPoint(x: wall, y: rect.minY),
            tangent2End: CGPoint(x: wall - bottom, y: rect.minY),
            radius: bottom
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        guard yDown else { return path }
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: rect.minY + rect.maxY)
        return path.copy(using: &flip) ?? path
    }

    static func expandedHeight(appCount: Int, showsWarning: Bool, showsNotice: Bool) -> CGFloat {
        let list = appCount == 0 ? empty : min(CGFloat(appCount) * row, maxList)
        return systemBlock + (showsWarning ? warning : 0) + list + footer + (showsNotice ? notice : 0)
    }
}

/// Extends the hardware notch to the right. The top corner bulges outward at the bezel.
/// The bottom corner is a slight round.
private struct NotchEarShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(NotchMetrics.earCGPath(in: rect, yDown: true))
    }
}

@available(macOS 14.2, *)
struct IslandView: View {
    @ObservedObject var engine: MixerEngine
    @State private var loginArmed = false

    var body: some View {
        mixer
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .islandSurface()
    }

    private var mixer: some View {
        VStack(spacing: 0) {
            systemBlock
            if let warning = engine.captureWarning {
                warningBlock(warning)
            }
            if engine.apps.isEmpty {
                emptyBlock
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(engine.apps) { app in
                            AppRow(engine: engine, app: app, meter: engine.meters[app.id] ?? 0)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: .infinity)
            }
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var systemBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("MacSound")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Text(engine.outputName)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            HStack(spacing: 8) {
                Button(action: engine.toggleSystemMute) {
                    Image(systemName: engine.systemMuted || engine.systemVolume <= 0.001 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(engine.systemMuted ? "Unmute Mac" : "Mute Mac")
                Slider(
                    value: Binding(
                        get: { Double(engine.systemVolume) },
                        set: { engine.setSystemVolume(Float($0)) }
                    ),
                    in: 0...1,
                    onEditingChanged: { engine.setSystemSliderEditing($0) }
                )
                .controlSize(.small)
                Text(percent(engine.systemMuted ? 0 : engine.systemVolume))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 8)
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
        .padding(.horizontal, 12)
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
        .padding(.horizontal, 24)
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Divider()
            HStack {
                Toggle(
                    "Open at login",
                    isOn: Binding(
                        get: { engine.launchesAtLogin },
                        set: { enabled in
                            guard loginArmed else { return }
                            engine.setLaunchAtLogin(enabled)
                        }
                    )
                )
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .onAppear {
                    DispatchQueue.main.async { loginArmed = true }
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            if let notice = engine.notice {
                Text(notice)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 10)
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
    @State private var hovering = false

    var body: some View {
        Button(action: engine.toggleExpanded) {
            HStack(spacing: 0) {
                Color.clear.frame(width: NotchMetrics.earTuck)
                Image(systemName: engine.symbolName)
                    .font(.system(size: 11, weight: .medium))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(.white.opacity(iconOpacity))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.trailing, 4)
                    .frame(width: NotchMetrics.earVisible)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(NotchEarShape())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("MacSound")
        .accessibilityHint("Shows a volume slider for each app that is playing")
        .contextMenu {
            Button(engine.launchesAtLogin ? "Don’t Open at Login" : "Open at Login") {
                engine.setLaunchAtLogin(!engine.launchesAtLogin)
            }
            Divider()
            Button("Quit MacSound") { NSApp.terminate(nil) }
        }
    }

    /// Quiet enough to read as part of the notch. Hover and the open mixer make it clearer.
    private var iconOpacity: Double {
        if engine.isExpanded { return 0.92 }
        if hovering { return 0.8 }
        return 0.46
    }
}

private extension View {
    @ViewBuilder
    func islandSurface() -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        } else {
            background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }
}

@available(macOS 14.2, *)
private struct AppRow: View {
    @ObservedObject var engine: MixerEngine
    let app: AudioApp
    let meter: Float

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            appIcon
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(app.isPlaying ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(app.isMuted ? "Muted" : percent(app.volume))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                        .onTapGesture(count: 2) { engine.reset(id: app.id) }
                        .help("Double-click to restore full volume")
                    Button(action: { engine.toggleMute(for: app.id) }) {
                        Image(systemName: app.isMuted || app.volume <= 0.001 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.primary)
                            .frame(width: 22, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(app.isMuted ? "Unmute \(app.name)" : "Mute \(app.name)")
                }
                Slider(
                    value: Binding(
                        get: { Double(app.volume) },
                        set: { engine.setVolume(Float($0), for: app.id) }
                    ),
                    in: 0...1,
                    onEditingChanged: { engine.setSliderEditing($0, for: app.id) }
                )
                .controlSize(.small)
                .opacity(app.isMuted ? 0.45 : 1)
                meterBar
            }
        }
        .padding(.horizontal, 16)
        .frame(height: NotchMetrics.row)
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

    private var meterBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                if shownMeter > 0.02 {
                    Capsule()
                        .fill(.primary.opacity(0.85))
                        .frame(width: max(0, geo.size.width * CGFloat(shownMeter)))
                }
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }

    private var shownMeter: Float {
        guard app.isPlaying, !app.isMuted else { return 0 }
        return min(1, sqrt(max(0, meter)))
    }

    private func percent(_ value: Float) -> String {
        "\(Int((value * 100).rounded()))%"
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
