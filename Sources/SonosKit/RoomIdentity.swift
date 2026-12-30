import Foundation

/// Maps a slider thumb to a value. Zero on a symmetric EQ range sits in the middle.
public enum SliderScale {
    public static func fraction(value: Double, range: ClosedRange<Double>) -> Double {
        let span = range.upperBound - range.lowerBound
        guard span != 0 else { return 0 }
        let raw = (value - range.lowerBound) / span
        return min(1, max(0, raw))
    }

    public static func value(fraction: Double, range: ClosedRange<Double>) -> Double {
        let clamped = min(1, max(0, fraction))
        return range.lowerBound + clamped * (range.upperBound - range.lowerBound)
    }

    public static func snapped(_ value: Double, range: ClosedRange<Int>) -> Int {
        let rounded = Int(value.rounded())
        return min(range.upperBound, max(range.lowerBound, rounded))
    }
}

/// Left/right balance for a stereo pair or a speaker with LF and RF channels.
/// The official app shows a short signed step such as `+2R`. The speaker stores
/// that as LF and RF volumes from 0 to 100, with the louder side at 100.
public enum SpeakerBalance {
    public static let range = -10...10

    public static func position(left: Int, right: Int) -> Int {
        let lf = clampChannel(left)
        let rf = clampChannel(right)
        if lf == rf { return 0 }
        if rf > lf {
            return snapped(Double(100 - lf) / 10.0)
        }
        return -snapped(Double(100 - rf) / 10.0)
    }

    public static func channels(position: Int) -> (left: Int, right: Int) {
        let step = min(range.upperBound, max(range.lowerBound, position))
        if step > 0 {
            return (left: 100 - step * 10, right: 100)
        }
        if step < 0 {
            return (left: 100, right: 100 + step * 10)
        }
        return (left: 100, right: 100)
    }

    public static func label(_ position: Int) -> String {
        let step = min(range.upperBound, max(range.lowerBound, position))
        if step > 0 { return "+\(step)R" }
        if step < 0 { return "+\(-step)L" }
        return "0"
    }

    private static func clampChannel(_ value: Int) -> Int {
        min(100, max(0, value))
    }

    private static func snapped(_ value: Double) -> Int {
        min(range.upperBound, max(0, Int(value.rounded())))
    }
}

/// Short product names from `device_description.xml`.
public enum SpeakerModel {
    /// Prefers `displayName` (`Play`, `Ray`). Falls back to `modelName` with a
    /// leading "Sonos " removed.
    public static func shortName(displayName: String, modelName: String) -> String {
        let display = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !display.isEmpty { return display }
        var model = modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        if model.lowercased().hasPrefix("sonos ") {
            model = String(model.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return model
    }

    /// Sidebar and sheet subtitle. Stereo pairs read as "Stereo pair", optionally
    /// with the shared model so two rooms named the same stay distinct.
    public static func productLine(isStereoPair: Bool, model: String) -> String {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if isStereoPair {
            return trimmed.isEmpty ? "Stereo pair" : "Stereo pair · \(trimmed)"
        }
        return trimmed
    }
}

/// `ChannelMapSet` / `HTSatChanMapSet`: `UUID:LF,LF;UUID:RF,RF`.
public enum ChannelMap {
    public struct Entry: Equatable, Sendable {
        public var uuid: String
        public var channels: [String]
    }

    public static func parse(_ raw: String) -> [Entry] {
        raw.split(separator: ";").compactMap { piece in
            let part = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let colon = part.firstIndex(of: ":") else { return nil }
            let uuid = String(part[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines)
            let channels = part[part.index(after: colon)...]
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
                .filter { !$0.isEmpty }
            guard !uuid.isEmpty, !channels.isEmpty else { return nil }
            return Entry(uuid: uuid, channels: channels)
        }
    }

    public static func channels(for uuid: String, in raw: String) -> [String] {
        parse(raw).first { $0.uuid.caseInsensitiveCompare(uuid) == .orderedSame }?.channels ?? []
    }

    /// A bonded speaker that is not the left / primary player. Right-channel
    /// pair members, subs, and surrounds match this. A soundbar with `LF,RF`
    /// does not.
    public static func isSecondary(uuid: String, map: String) -> Bool {
        let channels = channels(for: uuid, in: map)
        guard !channels.isEmpty else { return false }
        return !channels.contains { $0.hasPrefix("LF") }
    }

    public static func isStereoPair(_ raw: String) -> Bool {
        let entries = parse(raw)
        let left = entries.contains { entry in
            entry.channels.contains { $0.hasPrefix("LF") } && !entry.channels.contains { $0.hasPrefix("RF") }
        }
        let right = entries.contains { entry in
            entry.channels.contains { $0.hasPrefix("RF") } && !entry.channels.contains { $0.hasPrefix("LF") }
        }
        return left && right
    }
}
