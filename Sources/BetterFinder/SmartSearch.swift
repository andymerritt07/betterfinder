import Foundation

/// Turns plain-English searches like "pdfs from last week" or "photos bigger than 5mb"
/// into structured filters.
struct SmartQuery: Sendable {
    var terms: [String] = []
    var categories: Set<FileCategory> = []
    var extensions: Set<String> = []
    var after: Date?
    var before: Date?
    var minSize: Int64?
    var maxSize: Int64?
    var notes: [String] = []

    var isStructured: Bool {
        !categories.isEmpty || !extensions.isEmpty || after != nil || before != nil || minSize != nil || maxSize != nil
    }

    var interpretation: String? {
        guard isStructured else { return nil }
        var parts = notes
        let shown = terms.filter { $0 != "screen" }
        if !shown.isEmpty { parts.insert("named “\(shown.joined(separator: " "))”", at: 0) }
        return parts.joined(separator: " · ")
    }

    func matches(_ item: FileItem) -> Bool {
        let name = item.name
        for t in terms where name.range(of: t, options: [.caseInsensitive, .diacriticInsensitive]) == nil { return false }
        if !categories.isEmpty || !extensions.isEmpty {
            let okCat = categories.contains(item.category)
            let okExt = extensions.contains(item.url.pathExtension.lowercased())
            if !okCat && !okExt { return false }
        }
        if let after, item.modified < after { return false }
        if let before, item.modified >= before { return false }
        if let minSize, item.isDirectory || item.size < minSize { return false }
        if let maxSize, item.isDirectory || item.size > maxSize { return false }
        return true
    }

    // MARK: Parsing

    private static let kindWords: [String: FileCategory] = [
        "pdf": .pdf, "pdfs": .pdf,
        "image": .image, "images": .image, "photo": .image, "photos": .image, "picture": .image, "pictures": .image,
        "pics": .image, "pic": .image, "screenshot": .image, "screenshots": .image,
        "video": .video, "videos": .video, "movie": .video, "movies": .video, "clips": .video,
        "music": .audio, "song": .audio, "songs": .audio, "audio": .audio,
        "doc": .document, "docs": .document, "document": .document, "documents": .document,
        "spreadsheet": .spreadsheet, "spreadsheets": .spreadsheet, "excel": .spreadsheet,
        "presentation": .presentation, "presentations": .presentation, "slides": .presentation,
        "powerpoint": .presentation, "keynote": .presentation,
        "archive": .archive, "archives": .archive, "zips": .archive, "compressed": .archive,
        "installer": .installer, "installers": .installer, "dmg": .installer, "dmgs": .installer,
        "code": .code, "scripts": .code,
        "app": .application, "apps": .application, "application": .application, "applications": .application,
        "folder": .folder, "folders": .folder, "directories": .folder,
    ]

    private static let knownExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "heic", "webp", "svg", "tiff", "mp4", "mov", "avi", "mkv", "mp3", "wav", "m4a",
        "flac", "docx", "xlsx", "pptx", "ppt", "xls", "txt", "md", "csv", "json", "zip", "pkg", "pages", "numbers",
        "key", "psd", "sketch", "fig", "rtf", "html", "swift", "py", "js", "epub",
    ]

    private static let stopWords: Set<String> = [
        "from", "in", "the", "my", "all", "files", "file", "modified", "created", "than", "with", "of", "and",
        "that", "are", "show", "me", "find", "any", "some", "a", "an", "since", "during", "on", "were", "was",
        "edited", "changed", "type", "kind",
    ]

    static func parse(_ raw: String) -> SmartQuery {
        var q = SmartQuery()
        var text = " " + raw.lowercased() + " "
        let cal = Calendar.current
        let now = Date()
        let startOfToday = cal.startOfDay(for: now)

        func take(_ pattern: String, _ handler: ([String]) -> Void) {
            guard let re = try? NSRegularExpression(pattern: pattern) else { return }
            let ns = text as NSString
            guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return }
            var groups: [String] = []
            for i in 0..<m.numberOfRanges {
                let r = m.range(at: i)
                groups.append(r.location == NSNotFound ? "" : ns.substring(with: r))
            }
            handler(groups)
            text = ns.replacingCharacters(in: m.range, with: " ")
        }

        func bytes(_ num: String, _ unit: String) -> Int64 {
            let n = Double(num) ?? 0
            switch unit.first {
            case "k": return Int64(n * 1_000)
            case "g": return Int64(n * 1_000_000_000)
            case "b": return Int64(n)
            default: return Int64(n * 1_000_000)
            }
        }

        // Size
        take(#"(?:larger|bigger|greater|more|over|above|>)\s*(?:than\s*)?([\d.]+)\s*(kb|mb|gb|k|m|g|b)?\b"#) { g in
            q.minSize = bytes(g[1], g[2]); q.notes.append("larger than \(Fmt.size(q.minSize!))")
        }
        take(#"(?:smaller|less|under|below|<)\s*(?:than\s*)?([\d.]+)\s*(kb|mb|gb|k|m|g|b)?\b"#) { g in
            q.maxSize = bytes(g[1], g[2]); q.notes.append("smaller than \(Fmt.size(q.maxSize!))")
        }
        take(#"\b(big|large|huge)\b"#) { _ in q.minSize = 100_000_000; q.notes.append("larger than 100 MB") }

        // Dates
        take(#"\b(?:last|past)\s+(\d+)\s+(day|days|week|weeks|month|months)\b"#) { g in
            let n = Int(g[1]) ?? 1
            let comp: Calendar.Component = g[2].hasPrefix("day") ? .day : g[2].hasPrefix("week") ? .weekOfYear : .month
            q.after = cal.date(byAdding: comp, value: -n, to: startOfToday)
            q.notes.append("changed in the last \(n) \(g[2])")
        }
        take(#"\bolder\s+than\s+(\d+|a|an|one)\s+(day|days|week|weeks|month|months|year|years)\b"#) { g in
            let n = Int(g[1]) ?? 1
            let comp: Calendar.Component = g[2].hasPrefix("day") ? .day : g[2].hasPrefix("week") ? .weekOfYear : g[2].hasPrefix("month") ? .month : .year
            q.before = cal.date(byAdding: comp, value: -n, to: now)
            q.notes.append("not changed for \(n) \(g[2])")
        }
        take(#"\btoday\b"#) { _ in q.after = startOfToday; q.notes.append("changed today") }
        take(#"\byesterday\b"#) { _ in
            q.after = cal.date(byAdding: .day, value: -1, to: startOfToday); q.before = startOfToday
            q.notes.append("changed yesterday")
        }
        take(#"\bthis\s+week\b"#) { _ in
            q.after = cal.dateInterval(of: .weekOfYear, for: now)?.start; q.notes.append("changed this week")
        }
        take(#"\blast\s+week\b"#) { _ in
            let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? startOfToday
            q.after = cal.date(byAdding: .weekOfYear, value: -1, to: thisWeek); q.before = thisWeek
            q.notes.append("changed last week")
        }
        take(#"\bthis\s+month\b"#) { _ in
            q.after = cal.dateInterval(of: .month, for: now)?.start; q.notes.append("changed this month")
        }
        take(#"\blast\s+month\b"#) { _ in
            let thisMonth = cal.dateInterval(of: .month, for: now)?.start ?? startOfToday
            q.after = cal.date(byAdding: .month, value: -1, to: thisMonth); q.before = thisMonth
            q.notes.append("changed last month")
        }
        take(#"\bthis\s+year\b"#) { _ in
            q.after = cal.dateInterval(of: .year, for: now)?.start; q.notes.append("changed this year")
        }
        take(#"\blast\s+year\b"#) { _ in
            let thisYear = cal.dateInterval(of: .year, for: now)?.start ?? startOfToday
            q.after = cal.date(byAdding: .year, value: -1, to: thisYear); q.before = thisYear
            q.notes.append("changed last year")
        }
        take(#"\b(recent|recently|latest)\b"#) { _ in
            q.after = cal.date(byAdding: .day, value: -7, to: startOfToday); q.notes.append("changed in the last 7 days")
        }
        take(#"\b(19\d\d|20\d\d)\b"#) { g in
            if let y = Int(g[1]), let start = cal.date(from: DateComponents(year: y, month: 1, day: 1)) {
                q.after = start; q.before = cal.date(byAdding: .year, value: 1, to: start)
                q.notes.append("changed in \(y)")
            }
        }

        // Kinds, extensions, remaining terms
        var kindNotes: [String] = []
        for word in text.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init) {
            if stopWords.contains(word) { continue }
            if let cat = kindWords[word] {
                if q.categories.insert(cat).inserted { kindNotes.append(cat.title) }
                if word.hasPrefix("screenshot") { q.terms.append("screen") }
                continue
            }
            let stripped = word.hasPrefix("*.") ? String(word.dropFirst(2)) : word.hasPrefix(".") ? String(word.dropFirst()) : word
            if word.hasPrefix(".") || word.hasPrefix("*.") || knownExtensions.contains(stripped) {
                q.extensions.insert(stripped); kindNotes.append(".\(stripped) files")
                continue
            }
            q.terms.append(word)
        }
        if !kindNotes.isEmpty { q.notes.insert(kindNotes.joined(separator: " or "), at: 0) }
        return q
    }
}

enum SmartSearch {
    /// Searches the folder and its subfolders. Call off the main thread.
    static func run(_ q: SmartQuery, in root: URL, includeHidden: Bool, limit: Int = 1500) -> [FileItem] {
        var options: FileManager.DirectoryEnumerationOptions = [.skipsPackageDescendants]
        if !includeHidden { options.insert(.skipsHiddenFiles) }
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: FileItem.resourceKeys, options: options) else { return [] }
        var results: [FileItem] = []
        var visited = 0
        while let url = e.nextObject() as? URL {
            visited += 1
            if visited % 500 == 0 && Task.isCancelled { return results }
            if visited > 300_000 || results.count >= limit { break }
            if url.lastPathComponent == "node_modules" || url.lastPathComponent == ".git" { e.skipDescendants(); continue }
            // Cheap name check before loading metadata
            let name = url.lastPathComponent
            if !q.terms.allSatisfy({ name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }) { continue }
            if let item = FileItem(url: url), q.matches(item) { results.append(item) }
        }
        return results
    }
}
