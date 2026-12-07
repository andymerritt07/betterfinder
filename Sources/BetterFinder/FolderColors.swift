import AppKit
import SwiftUI

/// Colors the user gave to folders. Kept by BetterFinder only (by path) — the folders
/// themselves and their Finder tags are not changed.
enum FolderColor: String, CaseIterable, Codable, Identifiable {
    case red, orange, yellow, green, teal, blue, purple, pink, gray
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var nsColor: NSColor {
        switch self {
        case .red: NSColor(srgbRed: 0.93, green: 0.28, blue: 0.28, alpha: 1)
        case .orange: NSColor(srgbRed: 0.98, green: 0.56, blue: 0.16, alpha: 1)
        case .yellow: NSColor(srgbRed: 0.97, green: 0.79, blue: 0.18, alpha: 1)
        case .green: NSColor(srgbRed: 0.27, green: 0.76, blue: 0.38, alpha: 1)
        case .teal: NSColor(srgbRed: 0.16, green: 0.74, blue: 0.74, alpha: 1)
        case .blue: NSColor(srgbRed: 0.22, green: 0.52, blue: 0.98, alpha: 1)
        case .purple: NSColor(srgbRed: 0.64, green: 0.42, blue: 0.95, alpha: 1)
        case .pink: NSColor(srgbRed: 0.96, green: 0.42, blue: 0.68, alpha: 1)
        case .gray: NSColor(srgbRed: 0.55, green: 0.57, blue: 0.60, alpha: 1)
        }
    }

    var color: Color { Color(nsColor: nsColor) }
}

@MainActor
final class FolderColors: ObservableObject {
    static let shared = FolderColors()
    private let key = "folderColors"

    @Published private(set) var colors: [String: FolderColor] = [:]

    init() {
        if let raw = UserDefaults.standard.dictionary(forKey: key) as? [String: String] {
            colors = raw.compactMapValues(FolderColor.init(rawValue:))
        }
    }

    func color(for url: URL) -> FolderColor? { colors[url.standardizedFileURL.path] }

    func set(_ color: FolderColor?, for urls: [URL]) {
        for u in urls { colors[u.standardizedFileURL.path] = color }
        UserDefaults.standard.set(colors.mapValues(\.rawValue), forKey: key)
    }

    /// Keeps a color attached when BetterFinder renames or moves a folder.
    func move(from old: URL, to new: URL) {
        guard let c = colors.removeValue(forKey: old.standardizedFileURL.path) else { return }
        colors[new.standardizedFileURL.path] = c
        UserDefaults.standard.set(colors.mapValues(\.rawValue), forKey: key)
    }

    /// The system folder icon, tinted with the color but keeping its shading.
    static func tinted(_ base: NSImage, _ color: FolderColor) -> NSImage {
        let size = NSSize(width: 256, height: 256)
        return NSImage(size: size, flipped: false) { rect in
            base.draw(in: rect)
            // "Color" blend: hue and saturation from the chosen color, brightness and shading from the icon.
            color.nsColor.set()
            rect.fill(using: .color)
            base.draw(in: rect, from: .zero, operation: .destinationIn, fraction: 1)   // keep the icon's shape
            return true
        }
    }
}

/// "Folder Color" submenu for context menus.
struct FolderColorMenu: View {
    let urls: [URL]
    @ObservedObject private var colors = FolderColors.shared

    var body: some View {
        let current = urls.count == 1 ? colors.color(for: urls[0]) : nil
        Menu("Folder Color") {
            ForEach(FolderColor.allCases) { c in
                Button {
                    colors.set(c, for: urls)
                } label: {
                    Label { Text(c.title) } icon: {
                        Image(nsImage: FolderColorMenu.swatch(c.nsColor))
                    }
                }
                .disabled(current == c)
            }
            Divider()
            Button("No Color") { colors.set(nil, for: urls) }
                .disabled(urls.allSatisfy { colors.color(for: $0) == nil })
        }
    }

    /// Menus show template images in one color, so draw a non-template swatch.
    static func swatch(_ color: NSColor) -> NSImage {
        let img = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { r in
            color.setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5)).fill()
            return true
        }
        img.isTemplate = false
        return img
    }
}
