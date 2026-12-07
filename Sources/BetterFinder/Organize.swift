import CryptoKit
import Foundation
import SwiftUI

struct OrganizeItem: Identifiable, Hashable, Sendable {
    var id: URL { url }
    let url: URL
    /// Subfolder to move into; nil means move to the Trash.
    let destination: String?
    let note: String
    var included = true
}

struct OrganizeSuggestion: Identifiable, Sendable {
    enum Kind: Sendable { case screenshots, installers, duplicates, stale, sortByType, emptyFolders }
    let id = UUID()
    let kind: Kind
    let title: String
    let detail: String
    let symbol: String
    var items: [OrganizeItem]
    var enabled = true

    var activeItems: [OrganizeItem] { enabled ? items.filter(\.included) : [] }
}

/// Looks at a folder and proposes ways to tidy it. Nothing is changed until the user applies it,
/// moves only go into subfolders of the same folder, deletions go to the Trash, and all of it can be undone.
enum OrganizeAnalyzer {
    static func analyze(folder: URL) -> [OrganizeSuggestion] {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: FileItem.resourceKeys, options: [.skipsHiddenFiles]) else { return [] }
        let all = urls.compactMap(FileItem.init(url:))
        let files = all.filter { !$0.isDirectory }
        let now = Date()
        let folderName = folder.lastPathComponent
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        let isHomeRoot = folder.standardizedFileURL == home
        let isClutterFolder = ["Downloads", "Desktop"].contains(folderName) && folder.deletingLastPathComponent().standardizedFileURL == home
        var claimed = Set<URL>()
        var out: [OrganizeSuggestion] = []

        // 1. Duplicates (identical contents)
        var bySize: [Int64: [FileItem]] = [:]
        for f in files where f.size > 0 && !f.isPackage { bySize[f.size, default: []].append(f) }
        var dupItems: [OrganizeItem] = []
        var dupBytes: Int64 = 0
        for (_, group) in bySize where group.count > 1 {
            var byHash: [String: [FileItem]] = [:]
            for f in group { if let h = hash(f.url) { byHash[h, default: []].append(f) } }
            for (_, same) in byHash where same.count > 1 {
                // Keep the one that looks most "original": shortest name, then oldest.
                let keep = same.min { a, b in
                    a.name.count != b.name.count ? a.name.count < b.name.count : a.created < b.created
                }!
                for f in same where f.url != keep.url {
                    dupItems.append(OrganizeItem(url: f.url, destination: nil, note: "Same as “\(keep.name)” · \(Fmt.size(f.size))"))
                    dupBytes += f.size
                    claimed.insert(f.url)
                }
            }
        }
        if !dupItems.isEmpty {
            out.append(OrganizeSuggestion(kind: .duplicates, title: "Remove \(dupItems.count) duplicate file\(dupItems.count == 1 ? "" : "s")",
                                          detail: "These are byte-for-byte copies of another file in this folder. The original is kept. Frees \(Fmt.size(dupBytes)).",
                                          symbol: "doc.on.doc", items: dupItems))
        }

        // 2. Old installers
        let oldInstallers = files.filter { $0.category == .installer && !claimed.contains($0.url) && now.timeIntervalSince($0.modified) > 14 * 86_400 }
        if !oldInstallers.isEmpty {
            let bytes = oldInstallers.reduce(0) { $0 + $1.size }
            out.append(OrganizeSuggestion(kind: .installers, title: "Clear out \(oldInstallers.count) old installer\(oldInstallers.count == 1 ? "" : "s")",
                                          detail: "Disk images and installer packages you downloaded more than two weeks ago are rarely needed again. Frees \(Fmt.size(bytes)).",
                                          symbol: "shippingbox",
                                          items: oldInstallers.map { OrganizeItem(url: $0.url, destination: nil, note: "\(Fmt.relative($0.modified)) · \(Fmt.size($0.size))") }))
            oldInstallers.forEach { claimed.insert($0.url) }
        }

        // 3. Screenshots
        if folderName != "Screenshots" {
            let shots = files.filter { f in
                !claimed.contains(f.url) && (f.category == .image || f.category == .video) &&
                    ["Screenshot", "Screen Shot", "Screen Recording", "CleanShot"].contains { f.name.hasPrefix($0) }
            }
            if shots.count >= 2 {
                out.append(OrganizeSuggestion(kind: .screenshots, title: "Gather \(shots.count) screenshots",
                                              detail: "Move screenshots and screen recordings into a “Screenshots” folder.",
                                              symbol: "camera.viewfinder",
                                              items: shots.map { OrganizeItem(url: $0.url, destination: "Screenshots", note: Fmt.relative($0.modified)) }))
                shots.forEach { claimed.insert($0.url) }
            }
        }

        // 4. Stale files in clutter folders
        if isClutterFolder {
            let stale = files.filter { !claimed.contains($0.url) && now.timeIntervalSince($0.lastTouched) > 180 * 86_400 }
            if stale.count >= 3 {
                out.append(OrganizeSuggestion(kind: .stale, title: "Archive \(stale.count) files you haven't touched in 6+ months",
                                              detail: "Move them into an “Archive” folder so \(folderName) only shows what you're working on.",
                                              symbol: "archivebox",
                                              items: stale.map { OrganizeItem(url: $0.url, destination: "Archive", note: "Last used \(Fmt.relative($0.lastTouched))") }))
                stale.forEach { claimed.insert($0.url) }
            }
        }

        // 5. Sort the remaining loose files by type
        if !isHomeRoot {
            let loose = files.filter { !claimed.contains($0.url) && $0.category != .other && $0.category.organizeFolderName != folderName }
            let distinctKinds = Set(loose.map(\.category))
            if loose.count >= 6 && distinctKinds.count >= 2 {
                let summary = Dictionary(grouping: loose, by: \.category)
                    .sorted { $0.value.count > $1.value.count }
                    .prefix(4)
                    .map { "\($0.value.count) \($0.key.title.lowercased())" }
                    .joined(separator: ", ")
                out.append(OrganizeSuggestion(kind: .sortByType, title: "Sort \(loose.count) loose files into folders by type",
                                              detail: "Creates folders like Images, PDFs and Documents here (\(summary)).",
                                              symbol: "square.grid.3x3.square",
                                              items: loose.sorted { $0.category.title < $1.category.title }
                                                  .map { OrganizeItem(url: $0.url, destination: $0.category.organizeFolderName, note: $0.kind) }))
            }
        }

        // 6. Empty folders
        let empty = all.filter { f in
            f.isDirectory && ((try? fm.contentsOfDirectory(at: f.url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]))?.isEmpty ?? false)
        }
        if !empty.isEmpty {
            out.append(OrganizeSuggestion(kind: .emptyFolders, title: "Remove \(empty.count) empty folder\(empty.count == 1 ? "" : "s")",
                                          detail: "These folders don't contain anything.",
                                          symbol: "folder.badge.minus",
                                          items: empty.map { OrganizeItem(url: $0.url, destination: nil, note: "Empty") }))
        }
        return out
    }

    static func hash(_ url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try? h.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Applies the chosen changes. Trash first, then moves. Returns undoable ops.
    static func apply(_ suggestions: [OrganizeSuggestion], in folder: URL) -> (ops: [FileOp], moved: Int, trashed: Int, errors: [String]) {
        let fm = FileManager.default
        var ops: [FileOp] = []
        var moved = 0, trashed = 0
        var errors: [String] = []
        let items = suggestions.flatMap(\.activeItems)
        for item in items where item.destination == nil && fm.fileExists(atPath: item.url.path) {
            do { ops += try FileOps.trash([item.url]); trashed += 1 } catch { errors.append(error.localizedDescription) }
        }
        for item in items {
            guard let dest = item.destination, fm.fileExists(atPath: item.url.path) else { continue }
            let dir = folder.appendingPathComponent(dest)
            do {
                if !fm.fileExists(atPath: dir.path) {
                    try fm.createDirectory(at: dir, withIntermediateDirectories: false)
                    ops.append(.created(dir))
                }
                ops += try FileOps.move([item.url], to: dir)
                moved += 1
            } catch { errors.append(error.localizedDescription) }
        }
        return (ops, moved, trashed, errors)
    }
}

// MARK: - Organize sheet

struct OrganizeSheet: View {
    let folder: URL
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var suggestions: [OrganizeSuggestion] = []
    @State private var loading = true
    @State private var expanded: Set<UUID> = []

    private var changeCount: Int { suggestions.reduce(0) { $0 + $1.activeItems.count } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles").font(.title).foregroundStyle(.purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Organize “\(Fmt.displayName(folder))”").font(.title2.bold())
                    Text("Nothing changes until you click Apply. Deleted items go to the Trash, and everything can be undone with ⌘Z.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(20)
            Divider()

            Group {
                if loading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Looking through this folder…").foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if suggestions.isEmpty {
                    ContentUnavailableView("This folder already looks tidy", systemImage: "checkmark.seal",
                                           description: Text("No duplicates, old installers, or piles of loose files found."))
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach($suggestions) { $s in suggestionCard($s) }
                        }.padding(16)
                    }
                }
            }
            .frame(minHeight: 340)

            Divider()
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(changeCount == 0 ? "Apply" : "Apply \(changeCount) change\(changeCount == 1 ? "" : "s")") { apply() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(changeCount == 0)
            }
            .padding(16)
        }
        .frame(width: 640, height: 560)
        .task {
            let f = folder
            suggestions = await Task.detached { OrganizeAnalyzer.analyze(folder: f) }.value
            loading = false
        }
    }

    @ViewBuilder
    private func suggestionCard(_ s: Binding<OrganizeSuggestion>) -> some View {
        let isOpen = expanded.contains(s.wrappedValue.id)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Toggle("", isOn: s.enabled).labelsHidden().toggleStyle(.checkbox)
                Image(systemName: s.wrappedValue.symbol).font(.title3).frame(width: 24).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.wrappedValue.title).font(.headline)
                    Text(s.wrappedValue.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button(isOpen ? "Hide items" : "Review \(s.wrappedValue.items.count) item\(s.wrappedValue.items.count == 1 ? "" : "s")") {
                        if isOpen { expanded.remove(s.wrappedValue.id) } else { expanded.insert(s.wrappedValue.id) }
                    }
                    .buttonStyle(.link).font(.callout)
                }
                Spacer()
            }
            if isOpen {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(s.items) { $item in
                        HStack(spacing: 8) {
                            Toggle("", isOn: $item.included).labelsHidden().toggleStyle(.checkbox)
                            Image(nsImage: IconCache.icon(for: item.url)).resizable().frame(width: 16, height: 16)
                            Text(item.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(item.note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Text(item.destination.map { "→ \($0)/" } ?? "→ Trash")
                                .font(.caption.monospaced())
                                .foregroundStyle(item.destination == nil ? Color.red : Color.accentColor)
                                .frame(width: 120, alignment: .trailing)
                        }
                    }
                }
                .padding(.leading, 56)
                .disabled(!s.wrappedValue.enabled)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
        .opacity(s.wrappedValue.enabled ? 1 : 0.6)
    }

    private func apply() {
        let result = OrganizeAnalyzer.apply(suggestions, in: folder)
        state.register(result.ops, name: "Organize")
        var parts: [String] = []
        if result.moved > 0 { parts.append("moved \(result.moved)") }
        if result.trashed > 0 { parts.append("trashed \(result.trashed)") }
        state.showToast("Organized: \(parts.joined(separator: ", ")) — ⌘Z to undo")
        if !result.errors.isEmpty { state.errorMessage = result.errors.prefix(3).joined(separator: "\n") }
        state.tabs.forEach { $0.reload() }
        dismiss()
    }
}
