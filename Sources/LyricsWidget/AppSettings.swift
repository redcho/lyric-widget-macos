import AppKit
import SwiftUI

final class AppSettings: ObservableObject {
    @Published var alwaysOnTop = load("alwaysOnTop", true) { didSet { save("alwaysOnTop", alwaysOnTop) } }
    @Published var locked = load("locked", false) { didSet { save("locked", locked) } }
    @Published var hideWithoutLyrics = load("hideWithoutLyrics", false) { didSet { save("hideWithoutLyrics", hideWithoutLyrics) } }

    /// Empty means the system font.
    @Published var fontFamily = load("fontFamily", "") { didSet { save("fontFamily", fontFamily) } }
    @Published var fontSize = load("fontSize", 28.0) { didSet { save("fontSize", fontSize) } }
    @Published var fontWeight = load("fontWeight", 1) { didSet { save("fontWeight", fontWeight) } }
    @Published var alignment = load("alignment", 1) { didSet { save("alignment", alignment) } }
    @Published var textColor = load("textColor", "FFFFFF") { didSet { save("textColor", textColor) } }
    @Published var textShadow = load("textShadow", true) { didSet { save("textShadow", textShadow) } }

    @Published var backgroundColor = load("backgroundColor", "000000") { didSet { save("backgroundColor", backgroundColor) } }
    @Published var backgroundOpacity = load("backgroundOpacity", 0.35) { didSet { save("backgroundOpacity", backgroundOpacity) } }
    @Published var cornerRadius = load("cornerRadius", 16.0) { didSet { save("cornerRadius", cornerRadius) } }

    @Published var currentLineOnly = load("currentLineOnly", false) { didSet { save("currentLineOnly", currentLineOnly) } }
    @Published var otherLinesOpacity = load("otherLinesOpacity", 0.4) { didSet { save("otherLinesOpacity", otherLinesOpacity) } }
    /// Seconds added to the playback position; positive shows lyrics earlier.
    @Published var offset = load("offset", 0.0) { didSet { save("offset", offset) } }

    var font: Font {
        let weight: Font.Weight = [.regular, .semibold, .bold][min(max(fontWeight, 0), 2)]
        if fontFamily.isEmpty { return .system(size: fontSize, weight: weight) }
        return .custom(fontFamily, size: fontSize).weight(weight)
    }

    func font(scale: Double) -> Font {
        if fontFamily.isEmpty { return .system(size: fontSize * scale, weight: .medium) }
        return .custom(fontFamily, size: fontSize * scale)
    }

    var textAlignment: TextAlignment { [.leading, .center, .trailing][min(max(alignment, 0), 2)] }
    var frameAlignment: Alignment { [.leading, .center, .trailing][min(max(alignment, 0), 2)] }

}

private func load<T>(_ key: String, _ fallback: T) -> T {
    UserDefaults.standard.object(forKey: key) as? T ?? fallback
}

private func save(_ key: String, _ value: Any) {
    UserDefaults.standard.set(value, forKey: key)
}

extension Color {
    init(hex: String) {
        var value: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&value)
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    var hex: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .white
        let parts = [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
        return String(format: "%02X%02X%02X", parts[0], parts[1], parts[2])
    }
}
