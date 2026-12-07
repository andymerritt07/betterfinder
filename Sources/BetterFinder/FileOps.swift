import AppKit
import Foundation
import QuickLookThumbnailing

/// A record of something that happened on disk, so it can be undone (and redone).
enum FileOp: Sendable {
    case move(from: URL, to: URL)
    case created(URL)
}

struct FileOpError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum FileOps {
    static let fm = FileManager.default

    static func exists(_ url: URL) -> Bool { fm.fileExists(atPath: url.path) }

    /// Windows-style unique name: "Report.pdf" -> "Report (2).pdf".
    static func uniqueURL(for name: String, in dir: URL) -> URL {
        var candidate = dir.appendingPathComponent(name)
        guard exists(candidate) else { return candidate }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var i = 2
        while true {
            let n = ext.isEmpty ? "\(base) (\(i))" : "\(base) (\(i)).\(ext)"
            candidate = dir.appendingPathComponent(n)
            if !exists(candidate) { return candidate }
            i += 1
        }
    }

    static func isSameOrInside(_ url: URL, _ folder: URL) -> Bool {
        let a = url.standardizedFileURL.path, b = folder.standardizedFileURL.path
        return a == b || b.hasPrefix(a + "/")
    }

    static func move(_ urls: [URL], to dir: URL) throws -> [FileOp] {
        var ops: [FileOp] = []
        for u in urls {
            if u.deletingLastPathComponent().standardizedFileURL == dir.standardizedFileURL { continue }
            if isSameOrInside(u, dir) { throw FileOpError(message: "Can't move “\(u.lastPathComponent)” into itself.") }
            let dest = uniqueURL(for: u.lastPathComponent, in: dir)
            try fm.moveItem(at: u, to: dest)
            ops.append(.move(from: u, to: dest))
        }
        return ops
    }

    static func copy(_ urls: [URL], to dir: URL) throws -> [FileOp] {
        var ops: [FileOp] = []
        for u in urls {
            if isSameOrInside(u, dir) && u.standardizedFileURL != dir.standardizedFileURL {
                throw FileOpError(message: "Can't copy “\(u.lastPathComponent)” into itself.")
            }
            let dest = uniqueURL(for: u.lastPathComponent, in: dir)
            try fm.copyItem(at: u, to: dest)
            ops.append(.created(dest))
        }
        return ops
    }

    static func trash(_ urls: [URL]) throws -> [FileOp] {
        var ops: [FileOp] = []
        for u in urls {
            var result: NSURL?
            try fm.trashItem(at: u, resultingItemURL: &result)
            if let r = result as URL? { ops.append(.move(from: u, to: r)) }
        }
        return ops
    }

    static func rename(_ url: URL, to newName: String) throws -> FileOp {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else { throw FileOpError(message: "That name isn't allowed.") }
        let dest = url.deletingLastPathComponent().appendingPathComponent(trimmed)
        if exists(dest) && dest.path.lowercased() != url.path.lowercased() {
            throw FileOpError(message: "An item named “\(trimmed)” already exists here.")
        }
        try fm.moveItem(at: url, to: dest)
        return .move(from: url, to: dest)
    }

    static func newFolder(in dir: URL, name: String = "New Folder") throws -> URL {
        let dest = uniqueURL(for: name, in: dir)
        try fm.createDirectory(at: dest, withIntermediateDirectories: false)
        return dest
    }

    static func newTextFile(in dir: URL) throws -> URL {
        let dest = uniqueURL(for: "New Text Document.txt", in: dir)
        guard fm.createFile(atPath: dest.path, contents: Data()) else {
            throw FileOpError(message: "Couldn't create a file here.")
        }
        return dest
    }

    static func duplicate(_ urls: [URL]) throws -> [FileOp] {
        var ops: [FileOp] = []
        for u in urls {
            let base = (u.lastPathComponent as NSString).deletingPathExtension
            let ext = u.pathExtension
            let name = ext.isEmpty ? "\(base) copy" : "\(base) copy.\(ext)"
            let dest = uniqueURL(for: name, in: u.deletingLastPathComponent())
            try fm.copyItem(at: u, to: dest)
            ops.append(.created(dest))
        }
        return ops
    }

    @discardableResult
    static func run(_ tool: String, _ args: [String], cwd: URL? = nil) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        if let cwd { p.currentDirectoryURL = cwd }
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }

    static func compress(_ urls: [URL]) throws -> URL {
        guard let first = urls.first else { throw FileOpError(message: "Nothing selected.") }
        let dir = first.deletingLastPathComponent()
        if urls.count == 1 {
            let dest = uniqueURL(for: first.lastPathComponent + ".zip", in: dir)
            let status = try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", first.path, dest.path])
            guard status == 0 else { throw FileOpError(message: "Compressing failed.") }
            return dest
        }
        guard urls.allSatisfy({ $0.deletingLastPathComponent() == dir }) else {
            throw FileOpError(message: "Select items from a single folder to compress them together.")
        }
        let dest = uniqueURL(for: "Archive.zip", in: dir)
        let status = try run("/usr/bin/zip", ["-r", "-y", "-q", dest.path] + urls.map(\.lastPathComponent), cwd: dir)
        guard status == 0 else { throw FileOpError(message: "Compressing failed.") }
        return dest
    }

    static func extract(_ zip: URL) throws -> URL {
        let base = (zip.lastPathComponent as NSString).deletingPathExtension
        let dest = uniqueURL(for: base, in: zip.deletingLastPathComponent())
        try fm.createDirectory(at: dest, withIntermediateDirectories: false)
        let status = try run("/usr/bin/ditto", ["-x", "-k", zip.path, dest.path])
        guard status == 0 else { throw FileOpError(message: "Couldn't extract “\(zip.lastPathComponent)”.") }
        return dest
    }

    /// Reverses ops (newest first) and returns the ops that were performed, which undo them in turn (redo).
    static func reverse(_ ops: [FileOp]) throws -> [FileOp] {
        var done: [FileOp] = []
        for op in ops.reversed() {
            switch op {
            case .move(let from, let to):
                guard exists(to) else { continue }
                let parent = from.deletingLastPathComponent()
                if !exists(parent) { try fm.createDirectory(at: parent, withIntermediateDirectories: true) }
                let dest = exists(from) ? uniqueURL(for: from.lastPathComponent, in: parent) : from
                try fm.moveItem(at: to, to: dest)
                done.append(.move(from: to, to: dest))
            case .created(let url):
                guard exists(url) else { continue }
                done += try trash([url])
            }
        }
        return done
    }
}

// MARK: - Watch a folder for changes so the view stays live

final class DirectoryWatcher {
    private var source: DispatchSourceFileSystemObject?

    init?(url: URL, onChange: @escaping () -> Void) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .delete, .rename, .extend], queue: .main)
        src.setEventHandler(handler: onChange)
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }

    deinit { source?.cancel() }
}

// MARK: - Spotlight-backed "Recent Files"

@MainActor
final class SpotlightRecents {
    private var query: NSMetadataQuery?
    private var observer: NSObjectProtocol?

    func fetch(days: Int = 30, completion: @escaping ([URL]) -> Void) {
        let q = NSMetadataQuery()
        let since = Date().addingTimeInterval(-Double(days) * 86_400)
        q.predicate = NSPredicate(format: "kMDItemLastUsedDate >= %@", since as NSDate)
        q.searchScopes = [NSMetadataQueryUserHomeScope]
        q.sortDescriptors = [NSSortDescriptor(key: "kMDItemLastUsedDate", ascending: false)]
        observer = NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: q, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                q.disableUpdates()
                var urls: [URL] = []
                for i in 0..<min(q.resultCount, 400) {
                    if let item = q.result(at: i) as? NSMetadataItem,
                       let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                       !path.contains("/Library/"), !path.contains("/."), !path.hasSuffix(".app") {
                        urls.append(URL(fileURLWithPath: path))
                    }
                }
                q.stop()
                if let o = self?.observer { NotificationCenter.default.removeObserver(o) }
                self?.query = nil
                completion(urls)
            }
        }
        query = q
        q.start()
    }
}

// MARK: - Thumbnails

@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()

    func thumbnail(for url: URL, size: CGFloat) async -> NSImage? {
        let key = "\(url.path)#\(Int(size))" as NSString
        if let img = cache.object(forKey: key) { return img }
        let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: size, height: size),
                                               scale: NSScreen.main?.backingScaleFactor ?? 2,
                                               representationTypes: .thumbnail)
        guard let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) else { return nil }
        let img = rep.nsImage
        cache.setObject(img, forKey: key)
        return img
    }
}
