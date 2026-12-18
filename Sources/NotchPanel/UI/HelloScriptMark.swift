import AppKit
import SwiftUI

/// Apple-style rainbow “hello” for first launch.
/// Prefers a real installed script font (Macintosh Skeletal / SF Hello); otherwise
/// draws the system Setup Assistant centerline as a stroked path — still text/vector, not a PNG.
@available(macOS 14.2, *)
struct HelloScriptMark: View {
    @State private var drawProgress: CGFloat = 0

    private static let rainbow = LinearGradient(
        colors: [
            Color(red: 0.20, green: 0.78, blue: 0.82), // teal
            Color(red: 0.45, green: 0.88, blue: 0.35), // lime
            Color(red: 0.98, green: 0.86, blue: 0.28), // yellow
            Color(red: 0.98, green: 0.55, blue: 0.28), // orange
            Color(red: 0.95, green: 0.35, blue: 0.45), // coral
            Color(red: 0.85, green: 0.35, blue: 0.75), // magenta
            Color(red: 0.55, green: 0.40, blue: 0.95), // purple
            Color(red: 0.30, green: 0.55, blue: 0.98), // blue
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        Group {
            if let fontName = Self.installedHelloFontName {
                Text("hello")
                    .font(.custom(fontName, size: 72))
                    .foregroundStyle(Self.rainbow)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityLabel("Hello")
            } else if let script = Self.systemHelloScript {
                script.shape
                    .trim(from: 0, to: drawProgress)
                    .stroke(
                        Self.rainbow,
                        style: StrokeStyle(
                            lineWidth: script.lineWidth,
                            lineCap: .round,
                            lineJoin: .round
                        )
                    )
                    .aspectRatio(script.aspectRatio, contentMode: .fit)
                    .frame(maxWidth: 440)
                    .frame(height: 92)
                    .accessibilityLabel("Hello")
                    .onAppear {
                        drawProgress = 0
                        withAnimation(.easeInOut(duration: 1.35)) {
                            drawProgress = 1
                        }
                    }
            } else {
                Text("hello")
                    .font(.custom("Snell Roundhand", size: 64))
                    .foregroundStyle(Self.rainbow)
                    .accessibilityLabel("Hello")
            }
        }
    }

    /// Public / reconstructed names that may exist if the user installed them.
    private static let fontCandidates = [
        "Macintosh Skeletal Filled",
        "Macintosh Skeletal",
        "Macintosh Skeletal Variable",
        "SF Hello",
        "SFHello",
    ]

    private static var installedHelloFontName: String? {
        for name in fontCandidates {
            if NSFont(name: name, size: 72) != nil { return name }
        }
        return nil
    }

    private static let systemHelloScript: HelloStrokeScript? = HelloStrokeScript.loadSystemEnglish()
}

// MARK: - System hello centerline (Setup Assistant stroke JSON)

@available(macOS 14.2, *)
private struct HelloStrokeScript {
    let shape: HelloStrokeShape
    let lineWidth: CGFloat
    let aspectRatio: CGFloat

    private static let systemURL = URL(
        fileURLWithPath: "/System/Library/PrivateFrameworks/SetupAssistantSupportUI.framework/Versions/A/Resources/Hello/en.json"
    )

    static func loadSystemEnglish() -> HelloStrokeScript? {
        guard let data = try? Data(contentsOf: systemURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strokes = root["strokes"] as? [[[String: Any]]]
        else { return nil }

        var radii: [CGFloat] = []
        var path = Path()
        var started = false

        for stroke in strokes {
            var strokeStarted = false
            for seg in stroke {
                guard let p0 = point(seg["p0"]),
                      let p1 = point(seg["p1"]),
                      let p2 = point(seg["p2"]),
                      let p3 = point(seg["p3"])
                else { continue }
                if let r = radius(seg["p0"]) { radii.append(r) }
                if !strokeStarted {
                    path.move(to: p0.point)
                    strokeStarted = true
                    started = true
                }
                path.addCurve(to: p3.point, control1: p1.point, control2: p2.point)
            }
        }

        let bounds = path.boundingRect
        guard started, bounds.width > 1, bounds.height > 1 else {
            return nil
        }
        let avgRadius = radii.isEmpty ? 32 : radii.reduce(0, +) / CGFloat(radii.count)
        // Design units → view: Apple’s tube is ~1.55× stored radius; we stroke in shape-local space.
        let designHeight = max(bounds.height + avgRadius * 2, 1)
        let lineInDesign = avgRadius * 1.55 * 2
        // Shape is normalized to unit rect; stroke width scales with fitted height (~92pt).
        let fittedHeight: CGFloat = 92
        let lineWidth = lineInDesign / designHeight * fittedHeight

        return HelloStrokeScript(
            shape: HelloStrokeShape(path: path, bounds: bounds, padding: avgRadius * 1.6),
            lineWidth: max(8, min(lineWidth, 18)),
            aspectRatio: (bounds.width + avgRadius * 3.2) / (bounds.height + avgRadius * 3.2)
        )
    }

    private struct Pt {
        let point: CGPoint
    }

    private static func point(_ any: Any?) -> Pt? {
        guard let arr = any as? [Double], arr.count >= 2 else { return nil }
        // Font space: +y up → SwiftUI +y down (flipped in shape).
        return Pt(point: CGPoint(x: arr[0], y: arr[1]))
    }

    private static func radius(_ any: Any?) -> CGFloat? {
        guard let arr = any as? [Double], arr.count >= 4 else { return nil }
        return CGFloat(arr[3])
    }
}

@available(macOS 14.2, *)
private struct HelloStrokeShape: Shape {
    let path: Path
    let bounds: CGRect
    let padding: CGFloat

    func path(in rect: CGRect) -> Path {
        let padded = bounds.insetBy(dx: -padding, dy: -padding)
        guard padded.width > 0, padded.height > 0 else { return Path() }

        // Fit + flip Y into `rect`.
        let scale = min(rect.width / padded.width, rect.height / padded.height)
        let drawSize = CGSize(width: padded.width * scale, height: padded.height * scale)
        let origin = CGPoint(
            x: rect.midX - drawSize.width / 2,
            y: rect.midY - drawSize.height / 2
        )

        let transform = CGAffineTransform.identity
            .translatedBy(x: origin.x, y: origin.y + drawSize.height)
            .scaledBy(x: scale, y: -scale)
            .translatedBy(x: -padded.minX, y: -padded.minY)

        return path.applying(transform)
    }
}
