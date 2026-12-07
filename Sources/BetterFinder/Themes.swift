import AppKit
import SwiftUI

/// A color theme for the whole window. "System" follows macOS (light/dark and your accent color).
struct AppTheme: Identifiable, Equatable {
    let id: String
    let name: String
    let dark: Bool?            // nil = follow macOS
    let accent: SwiftUI.Color?  // nil = macOS accent color
    let window: SwiftUI.Color   // tab strip
    let chrome: SwiftUI.Color   // toolbars, status bar, preview pane, selected tab
    let content: SwiftUI.Color  // file list
    let sidebar: SwiftUI.Color? // nil = standard translucent sidebar
    let field: SwiftUI.Color    // address bar, search box

    static func == (a: AppTheme, b: AppTheme) -> Bool { a.id == b.id }

    var colorScheme: ColorScheme? { dark.map { $0 ? .dark : .light } }

    /// A few colors to show in the picker.
    var swatches: [SwiftUI.Color] { [window, content, accent ?? .accentColor] }

    private static func hex(_ v: UInt32) -> SwiftUI.Color {
        SwiftUI.Color(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }

    private static func make(_ id: String, _ name: String, dark: Bool, accent: UInt32,
                             window: UInt32, chrome: UInt32, content: UInt32, sidebar: UInt32, field: UInt32) -> AppTheme {
        AppTheme(id: id, name: name, dark: dark, accent: hex(accent), window: hex(window), chrome: hex(chrome),
                 content: hex(content), sidebar: hex(sidebar), field: hex(field))
    }

    static let system = AppTheme(
        id: "system", name: "System", dark: nil, accent: nil,
        window: SwiftUI.Color(nsColor: .windowBackgroundColor),
        chrome: SwiftUI.Color(nsColor: .controlBackgroundColor),
        content: SwiftUI.Color(nsColor: .textBackgroundColor),
        sidebar: nil,
        field: SwiftUI.Color(nsColor: .textBackgroundColor))

    static let all: [AppTheme] = [
        system,
        // Dark
        make("midnight", "Midnight", dark: true, accent: 0x4FA3FF,
             window: 0x0D1320, chrome: 0x151D2E, content: 0x101827, sidebar: 0x0B111C, field: 0x1C263A),
        make("graphite", "Graphite", dark: true, accent: 0xA3A9B5,
             window: 0x1A1A1C, chrome: 0x242427, content: 0x1E1E21, sidebar: 0x161618, field: 0x2E2E32),
        make("nord", "Nord", dark: true, accent: 0x88C0D0,
             window: 0x2B303B, chrome: 0x343A46, content: 0x2E3440, sidebar: 0x272B34, field: 0x3B4252),
        make("dracula", "Dracula", dark: true, accent: 0xBD93F9,
             window: 0x21222C, chrome: 0x2C2E3B, content: 0x282A36, sidebar: 0x1E1F28, field: 0x343746),
        make("forest", "Forest", dark: true, accent: 0x6FCF97,
             window: 0x111A15, chrome: 0x18241D, content: 0x141F19, sidebar: 0x0E1611, field: 0x203028),
        make("ember", "Ember", dark: true, accent: 0xFF9F5A,
             window: 0x1C1512, chrome: 0x271D18, content: 0x211915, sidebar: 0x18120F, field: 0x33261F),
        // Light
        make("paper", "Paper", dark: false, accent: 0xC2410C,
             window: 0xEFE9DD, chrome: 0xF6F1E7, content: 0xFCFAF5, sidebar: 0xE9E2D3, field: 0xFFFFFF),
        make("ocean", "Ocean", dark: false, accent: 0x0A7CC2,
             window: 0xDCEAF5, chrome: 0xEAF3FA, content: 0xF7FBFE, sidebar: 0xD3E4F1, field: 0xFFFFFF),
        make("mint", "Mint", dark: false, accent: 0x14956B,
             window: 0xDDEFE6, chrome: 0xEBF6F0, content: 0xF7FCF9, sidebar: 0xD4EADF, field: 0xFFFFFF),
        make("rose", "Rosé", dark: false, accent: 0xD6336C,
             window: 0xF5E1E7, chrome: 0xFAEEF2, content: 0xFFF9FB, sidebar: 0xF0D8E0, field: 0xFFFFFF),
        make("lavender", "Lavender", dark: false, accent: 0x7048E8,
             window: 0xE7E2F6, chrome: 0xF1EEFA, content: 0xFBFAFF, sidebar: 0xE0DAF3, field: 0xFFFFFF),
    ]

    static func named(_ id: String) -> AppTheme { all.first { $0.id == id } ?? system }
}

/// Holds the chosen theme and keeps the window's light/dark look in step with it.
@MainActor
final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    @Published var theme: AppTheme {
        didSet {
            UserDefaults.standard.set(theme.id, forKey: "themeID")
            applyAppearance()
        }
    }

    private init() {
        theme = AppTheme.named(UserDefaults.standard.string(forKey: "themeID") ?? "system")
        applyAppearance()
    }

    func applyAppearance() {
        switch theme.dark {
        case .some(true): NSApp?.appearance = NSAppearance(named: .darkAqua)
        case .some(false): NSApp?.appearance = NSAppearance(named: .aqua)
        case .none: NSApp?.appearance = nil
        }
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = AppTheme.system
}

extension EnvironmentValues {
    var appTheme: AppTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

extension View {
    /// Applies a theme's colors to everything inside, including `Color.accentColor`.
    @ViewBuilder
    func themed(_ theme: AppTheme) -> some View {
        if let accent = theme.accent {
            self.environment(\.appTheme, theme).tint(accent).accentColor(accent)
        } else {
            self.environment(\.appTheme, theme)
        }
    }
}

/// Theme choices for the Theme button and the View menu.
struct ThemeMenuItems: View {
    @ObservedObject var store = ThemeStore.shared

    var body: some View {
        ForEach(AppTheme.all) { t in
            Button {
                store.theme = t
            } label: {
                if store.theme == t { Label(t.name, systemImage: "checkmark") } else { Text(t.name) }
            }
            if t.id == "system" { Divider() }
            if t.id == "ember" { Divider() }
        }
    }
}

/// A popover grid of theme cards.
struct ThemePicker: View {
    @ObservedObject var store = ThemeStore.shared
    private let columns = [GridItem(.adaptive(minimum: 118), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Color Theme").font(.headline)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(AppTheme.all) { t in card(t) }
            }
        }
        .padding(14)
        .frame(width: 420)
    }

    private func card(_ t: AppTheme) -> some View {
        let selected = store.theme == t
        let accent = t.accent ?? .accentColor
        return Button { store.theme = t } label: {
            VStack(alignment: .leading, spacing: 6) {
                // A tiny window: sidebar, toolbar, file rows.
                HStack(spacing: 0) {
                    (t.sidebar ?? t.chrome).frame(width: 26)
                    VStack(spacing: 0) {
                        t.chrome.frame(height: 12)
                        VStack(alignment: .leading, spacing: 4) {
                            RoundedRectangle(cornerRadius: 2).fill(accent).frame(width: 46, height: 6)
                            RoundedRectangle(cornerRadius: 2).fill(t.dark == true ? SwiftUI.Color.white.opacity(0.35) : SwiftUI.Color.black.opacity(0.25)).frame(width: 60, height: 5)
                            RoundedRectangle(cornerRadius: 2).fill(t.dark == true ? SwiftUI.Color.white.opacity(0.35) : SwiftUI.Color.black.opacity(0.25)).frame(width: 38, height: 5)
                        }
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background(t.content)
                    }
                }
                .frame(height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(SwiftUI.Color.primary.opacity(0.12)))
                HStack(spacing: 4) {
                    Text(t.name).font(.system(size: 11, weight: selected ? .semibold : .regular))
                    Spacer(minLength: 0)
                    if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(accent).font(.system(size: 11)) }
                }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? accent : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(t.id == "system" ? "Follow macOS light/dark mode and accent color" : t.name)
    }
}
