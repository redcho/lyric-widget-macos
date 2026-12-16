import AppKit
import SwiftUI

struct SettingsView: View {
    let settings: AppSettings
    let model: AppModel

    var body: some View {
        TabView {
            LyricsTab(model: model, library: model.library)
                .tabItem { Text("Lyrics") }
            AppTab(settings: settings)
                .tabItem { Text("App") }
        }
        .padding(.top, 8)
        .frame(width: 500, height: 660)
    }
}

/// Look and behaviour of the widget itself.
private struct AppTab: View {
    @ObservedObject var settings: AppSettings
    private let families = NSFontManager.shared.availableFontFamilies

    var body: some View {
        Form {
            Section("Window") {
                Toggle("Always on top", isOn: $settings.alwaysOnTop)
                Toggle("Lock in place (clicks pass through)", isOn: $settings.locked)
                Toggle("Hide while locked if there are no lyrics", isOn: $settings.hideWithoutLyrics)
                ColorPicker("Background color", selection: color(\.backgroundColor), supportsOpacity: false)
                slider("Background opacity", value: $settings.backgroundOpacity, range: 0...1, format: percent)
                slider("Corner radius", value: $settings.cornerRadius, range: 0...40, format: points)
            }

            Section("Text") {
                Picker("Font", selection: $settings.fontFamily) {
                    Text("System").tag("")
                    Divider()
                    ForEach(families, id: \.self) { Text($0).tag($0) }
                }
                slider("Size", value: $settings.fontSize, range: 12...96, format: points)
                Picker("Weight", selection: $settings.fontWeight) {
                    Text("Regular").tag(0)
                    Text("Semibold").tag(1)
                    Text("Bold").tag(2)
                }
                .pickerStyle(.segmented)
                Picker("Alignment", selection: $settings.alignment) {
                    Image(systemName: "text.alignleft").tag(0)
                    Image(systemName: "text.aligncenter").tag(1)
                    Image(systemName: "text.alignright").tag(2)
                }
                .pickerStyle(.segmented)
                ColorPicker("Color", selection: color(\.textColor), supportsOpacity: false)
                Toggle("Shadow for readability", isOn: $settings.textShadow)
            }

            Section("Lyrics") {
                Toggle("Show only the current line", isOn: $settings.currentLineOnly)
                slider("Other lines opacity", value: $settings.otherLinesOpacity, range: 0...1, format: percent)
                    .disabled(settings.currentLineOnly)
                slider("Timing for all songs", value: $settings.offset, range: -5...5, format: seconds)
            }
        }
        .formStyle(.grouped)
    }

    private func color(_ keyPath: ReferenceWritableKeyPath<AppSettings, String>) -> Binding<Color> {
        Binding(
            get: { Color(hex: settings[keyPath: keyPath]) },
            set: { settings[keyPath: keyPath] = $0.hex }
        )
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, format: @escaping (Double) -> String) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range)
                    .frame(width: 150)
                Text(format(value.wrappedValue))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }

    private let percent: (Double) -> String = { "\(Int(($0 * 100).rounded()))%" }
    private let points: (Double) -> String = { "\(Int($0.rounded())) pt" }
    private let seconds: (Double) -> String = { String(format: "%+.2f s", $0) }
}
