import AppKit
import SwiftUI
import SonosKit

enum Palette {
    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .black : .white
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.045)
    }

    static func cardActive(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.075)
    }

    static func hairline(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)
    }

    static func fill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white : .black
    }

    static func inverse(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .black : .white
    }
}

struct ThinSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...100
    var step: Double? = nil
    var onEditingChanged: (Bool) -> Void = { _ in }
    var accessibilityTitle: String = "Value"

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let span = range.upperBound - range.lowerBound
            let fraction = CGFloat(SliderScale.fraction(value: value, range: range))
            let knobX = min(max(0, width * fraction - 7), width - 14)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                    .frame(height: 3)
                Capsule()
                    .fill(Color.primary)
                    .frame(width: max(3, width * fraction), height: 3)
                Circle()
                    .fill(Color.primary)
                    .frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                    .offset(x: knobX)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let x = min(max(0, gesture.location.x), width)
                        var next = SliderScale.value(fraction: Double(x / width), range: range)
                        if let step, step > 0 {
                            next = (next / step).rounded() * step
                        }
                        value = min(range.upperBound, max(range.lowerBound, next))
                        onEditingChanged(true)
                    }
                    .onEnded { _ in
                        onEditingChanged(false)
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityTitle)
            .accessibilityValue("\(Int(value.rounded()))")
            .accessibilityAdjustableAction { direction in
                let step = max(span / 40, 1)
                switch direction {
                case .increment: value = min(range.upperBound, value + step)
                case .decrement: value = max(range.lowerBound, value - step)
                @unknown default: break
                }
                onEditingChanged(false)
            }
        }
        .frame(height: 22)
    }
}

struct ArtworkView: View {
    var url: URL?
    var fallbackURL: URL?
    var placeholderSymbol: String = "music.note"
    var cornerRadius: CGFloat = 12
    @State private var image: NSImage?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05))
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: placeholderSymbol)
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(.tertiary)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .aspectRatio(1, contentMode: .fit)
            .task(id: "\(url?.absoluteString ?? "")|\(fallbackURL?.absoluteString ?? "")") { await load() }
    }

    private func load() async {
        image = nil
        if let url, let loaded = await fetch(url) {
            image = loaded
            return
        }
        if let fallbackURL, fallbackURL != url, let loaded = await fetch(fallbackURL) {
            image = loaded
        }
    }

    /// http only to the speaker. https album art from a streaming service is allowed.
    private func fetch(_ url: URL) async -> NSImage? {
        guard isFetchable(url) else { return nil }
        if let cached = ArtworkMemory.shared.image(for: url) {
            return cached
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              !data.isEmpty,
              let loaded = NSImage(data: data) else { return nil }
        ArtworkMemory.shared.store(loaded, for: url)
        return loaded
    }

    private func isFetchable(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), let host = url.host, !host.isEmpty else { return false }
        if scheme == "https" { return true }
        if scheme == "http" { return NetworkPolicy.isAllowedHost(host) }
        return false
    }
}

final class ArtworkMemory: @unchecked Sendable {
    static let shared = ArtworkMemory()
    private let cache = NSCache<NSURL, NSImage>()
    func image(for url: URL) -> NSImage? { cache.object(forKey: url as NSURL) }
    func store(_ image: NSImage, for url: URL) { cache.setObject(image, forKey: url as NSURL) }
}

struct OutputButton: View {
    var name: String
    var grouped: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: grouped ? "hifispeaker.2" : "hifispeaker")
                Text(name)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.primary.opacity(0.06), in: Capsule())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Where is it playing, \(name)")
        .accessibilityHint("Choose the rooms that play this audio")
    }
}

struct QuietButton: View {
    var systemName: String
    var label: String
    var active: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(active ? Color.primary : Color.primary.opacity(0.42))
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct TransportControls: View {
    var isPlaying: Bool
    var showsSkip: Bool = true
    var diameter: CGFloat = 72
    var onPrevious: () -> Void
    var onToggle: () -> Void
    var onNext: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: diameter > 60 ? 28 : 18) {
            if showsSkip {
                skip("backward.fill", "Previous", onPrevious)
            }
            Button(action: onToggle) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: diameter * 0.32, weight: .bold))
                    .foregroundStyle(Palette.inverse(scheme))
                    .offset(x: isPlaying ? 0 : diameter * 0.03)
                    .frame(width: diameter, height: diameter)
                    .background(Circle().fill(Palette.fill(scheme)))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isPlaying ? "Pause" : "Play")
            if showsSkip {
                skip("forward.fill", "Next", onNext)
            }
        }
    }

    private func skip(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        let side = max(32, diameter * 0.66)
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: side * 0.38, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: side, height: side)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

/// Clears the popover's automatic first responder so a button is not focused until the keyboard is used.
struct ReleaseInitialFocus: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { FocusReleaseView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class FocusReleaseView: NSView {
    private var released = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, !released else { return }
        released = true
        for delay in [0.0, 0.05, 0.2] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let window = self?.window, window.firstResponder !== self else { return }
                window.makeFirstResponder(nil)
            }
        }
    }
}

/// Draws under a transparent title bar and reports how tall that row is.
struct BatteryReadout: View {
    var battery: BatteryStatus

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: battery.symbolName)
            Text("\(battery.level)%")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(battery.accessibilityLabel)
    }
}

struct WindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView(frame: .zero) }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.styleMask.insert(.fullSizeContentView)
            window.isMovableByWindowBackground = true
        }
    }
}

struct WindowOpener: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onReceive(NotificationCenter.default.publisher(for: .sonosOpenMainWindow)) { _ in
                openWindow(id: "main")
                NSApp.activate()
            }
    }
}
