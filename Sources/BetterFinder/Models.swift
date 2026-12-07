import AppKit
import Foundation
import UniformTypeIdentifiers

// MARK: - File categories (the basis for smart grouping, search and organizing)

enum FileCategory: String, CaseIterable, Codable, Sendable {
    case folder, application, image, video, audio, pdf, document, spreadsheet, presentation, archive, installer, code, other

    var title: String {
        switch self {
        case .folder: "Folders"
        case .application: "Applications"
        case .image: "Images"
        case .video: "Videos"
        case .audio: "Music & Audio"
        case .pdf: "PDFs"
        case .document: "Documents"
        case .spreadsheet: "Spreadsheets"
        case .presentation: "Presentations"
        case .archive: "Archives"
        case .installer: "Installers & Disk Images"
        case .code: "Code"
        case .other: "Other"
        }
    }

    /// Folder name used when the organizer sorts loose files by type.
    var organizeFolderName: String {
        switch self {
        case .image: "Images"
        case .video: "Videos"
        case .audio: "Audio"
        case .pdf: "PDFs"
        case .document: "Documents"
        case .spreadsheet: "Spreadsheets"
        case .presentation: "Presentations"
        case .archive: "Archives"
        case .installer: "Installers"
        case .code: "Code"
        case .application: "Apps"
        case .folder, .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .folder: "folder"
        case .application: "app.badge"
        case .image: "photo"
        case .video: "film"
        case .audio: "music.note"
        case .pdf: "doc.richtext"
        case .document: "doc.text"
        case .spreadsheet: "tablecells"
        case .presentation: "rectangle.on.rectangle.angled"
        case .archive: "archivebox"
        case .installer: "shippingbox"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .other: "doc"
        }
    }

    static func classify(url: URL, type: UTType?, isDirectory: Bool, isPackage: Bool) -> FileCategory {
        let ext = url.pathExtension.lowercased()
        if isDirectory && !isPackage { return .folder }
        if ext == "app" { return .application }
        if ["dmg", "pkg", "mpkg", "iso"].contains(ext) { return .installer }
        if ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz"].contains(ext) { return .archive }
        if ext == "pdf" { return .pdf }
        if ["xls", "xlsx", "numbers", "csv", "tsv", "ods"].contains(ext) { return .spreadsheet }
        if ["ppt", "pptx", "key", "odp"].contains(ext) { return .presentation }
        if ["swift", "py", "js", "ts", "tsx", "jsx", "java", "c", "cpp", "h", "m", "rb", "go", "rs", "sh", "zsh",
            "json", "yaml", "yml", "xml", "html", "css", "sql", "kt", "php", "toml", "ipynb"].contains(ext) { return .code }
        if ["doc", "docx", "pages", "txt", "rtf", "md", "odt", "epub"].contains(ext) { return .document }
        if let t = type {
            if t.conforms(to: .image) { return .image }
            if t.conforms(to: .movie) || t.conforms(to: .video) { return .video }
            if t.conforms(to: .audio) { return .audio }
            if t.conforms(to: .application) || t.conforms(to: .applicationBundle) { return .application }
            if t.conforms(to: .archive) { return .archive }
            if t.conforms(to: .sourceCode) || t.conforms(to: .script) { return .code }
            if t.conforms(to: .text) || t.conforms(to: .rtf) { return .document }
        }
        return .other
    }
}

// MARK: - File item

struct FileItem: Identifiable, Hashable, Sendable {
    let url: URL
    var id: URL { url }
    let name: String
    /// A real folder you can browse into (packages such as .app count as files).
    let isDirectory: Bool
    let isPackage: Bool
    let size: Int64
    let modified: Date
    let created: Date
    let accessed: Date
    let kind: String
    let category: FileCategory
    let isHidden: Bool

    static let resourceKeys: [URLResourceKey] = [
        .isDirectoryKey, .isPackageKey, .fileSizeKey, .contentModificationDateKey, .creationDateKey,
        .contentAccessDateKey, .localizedTypeDescriptionKey, .contentTypeKey, .isHiddenKey,
    ]

    init?(url: URL) {
        guard let v = try? url.resourceValues(forKeys: Set(Self.resourceKeys)) else { return nil }
        self.url = url
        name = url.lastPathComponent
        let dir = v.isDirectory ?? false
        isPackage = v.isPackage ?? false
        isDirectory = dir && !isPackage
        size = Int64(v.fileSize ?? 0)
        modified = v.contentModificationDate ?? .distantPast
        created = v.creationDate ?? modified
        accessed = v.contentAccessDate ?? modified
        kind = v.localizedTypeDescription ?? (dir ? "Folder" : "File")
        category = FileCategory.classify(url: url, type: v.contentType, isDirectory: dir, isPackage: isPackage)
        isHidden = v.isHidden ?? false
    }

    var lastTouched: Date { max(modified, accessed) }
}

// MARK: - Locations, view settings

enum Location: Hashable, Codable {
    case folder(URL)
    case recents

    var url: URL? {
        if case .folder(let u) = self { return u }
        return nil
    }

    var title: String {
        switch self {
        case .recents: return "Recent Files"
        case .folder(let u): return Fmt.displayName(u)
        }
    }

    var symbol: String {
        switch self {
        case .recents: return "clock"
        case .folder(let u): return Fmt.symbol(for: u)
        }
    }
}

enum SortKey: String, Codable, CaseIterable { case name, modified, kind, size
    var title: String { switch self { case .name: "Name"; case .modified: "Date Modified"; case .kind: "Type"; case .size: "Size" } }
}

enum ViewMode: String, Codable, CaseIterable { case details, icons
    var title: String { self == .details ? "Details" : "Large Icons" }
    var symbol: String { self == .details ? "list.bullet" : "square.grid.2x2" }
}

enum Grouping: String, Codable, CaseIterable { case none, kind, date, size, name
    var title: String {
        switch self { case .none: "(None)"; case .kind: "Type"; case .date: "Date Modified"; case .size: "Size"; case .name: "Name" }
    }
}

struct ViewPrefs: Codable, Equatable {
    var sort: SortKey = .name
    var ascending = true
    var mode: ViewMode = .details
    var grouping: Grouping = .none
}

/// Remembers how you like each folder to look, with sensible smart defaults.
enum FolderPrefsStore {
    private static let key = "folderViewPrefs"

    static func load(for location: Location) -> ViewPrefs {
        guard let url = location.url else {
            return ViewPrefs(sort: .modified, ascending: false, mode: .details, grouping: .date)
        }
        if let data = UserDefaults.standard.dictionary(forKey: key)?[url.path] as? Data,
           let p = try? JSONDecoder().decode(ViewPrefs.self, from: data) {
            return p
        }
        return smartDefault(for: url)
    }

    static func save(_ prefs: ViewPrefs, for url: URL) {
        var dict = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        dict[url.path] = try? JSONEncoder().encode(prefs)
        UserDefaults.standard.set(dict, forKey: key)
    }

    static func smartDefault(for url: URL) -> ViewPrefs {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch url.standardizedFileURL.path {
        case home.appendingPathComponent("Downloads").path,
             home.appendingPathComponent("Desktop").path:
            return ViewPrefs(sort: .modified, ascending: false, mode: .details, grouping: .date)
        case home.appendingPathComponent("Pictures").path,
             home.appendingPathComponent("Movies").path,
             "/Applications":
            return ViewPrefs(sort: .name, ascending: true, mode: .icons, grouping: .none)
        default:
            return ViewPrefs()
        }
    }
}

struct ItemGroup: Identifiable {
    let id: String
    let title: String
    let rank: Int
    var items: [FileItem]
}

// MARK: - Formatting helpers

enum Fmt {
    static let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL

    static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func date(_ d: Date) -> String {
        let cal = Calendar.current
        let time = d.formatted(date: .omitted, time: .shortened)
        if cal.isDateInToday(d) { return "Today, \(time)" }
        if cal.isDateInYesterday(d) { return "Yesterday, \(time)" }
        return d.formatted(date: .abbreviated, time: .shortened)
    }

    static func relative(_ d: Date) -> String {
        RelativeDateTimeFormatter().localizedString(for: d, relativeTo: Date())
    }

    static func displayName(_ url: URL) -> String {
        let u = url.standardizedFileURL
        if u.path == home.path { return "Home" }
        if u.path == "/" { return FileManager.default.displayName(atPath: "/") }
        return FileManager.default.displayName(atPath: u.path)
    }

    static func abbreviatedPath(_ url: URL) -> String {
        let p = url.standardizedFileURL.path
        if p.hasPrefix(home.path) { return "~" + p.dropFirst(home.path.count) }
        return p
    }

    static func symbol(for url: URL) -> String {
        let p = url.standardizedFileURL.path
        let h = home.path
        switch p {
        case h: return "house"
        case h + "/Desktop": return "menubar.dock.rectangle"
        case h + "/Documents": return "doc.text"
        case h + "/Downloads": return "arrow.down.circle"
        case h + "/Pictures": return "photo"
        case h + "/Music": return "music.note"
        case h + "/Movies": return "film"
        case "/Applications": return "square.grid.3x3"
        case "/": return "internaldrive"
        default:
            if p.contains("com~apple~CloudDocs") && url.lastPathComponent == "com~apple~CloudDocs" { return "icloud" }
            if p.hasPrefix("/Volumes/") && url.deletingLastPathComponent().path == "/Volumes" { return "externaldrive" }
            return "folder"
        }
    }
}

// MARK: - Icon and thumbnail caches

@MainActor
enum IconCache {
    private static let cache = NSCache<NSString, NSImage>()
    static func icon(for url: URL) -> NSImage {
        let key = url.path as NSString
        let base: NSImage
        if let img = cache.object(forKey: key) { base = img } else {
            base = NSWorkspace.shared.icon(forFile: url.path)
            cache.setObject(base, forKey: key)
        }
        guard let color = FolderColors.shared.color(for: url) else { return base }
        let tkey = (url.path + "#" + color.rawValue) as NSString
        if let img = cache.object(forKey: tkey) { return img }
        let img = FolderColors.tinted(base, color)
        cache.setObject(img, forKey: tkey)
        return img
    }
}
