import AppKit
import Foundation

@MainActor
final class BrowserTab: ObservableObject, Identifiable {
    let id = UUID()
    @Published private(set) var location: Location
    @Published private(set) var items: [FileItem] = []
    @Published var selection: Set<URL> = []
    @Published var prefs: ViewPrefs {
        didSet { if let u = location.url, prefs != oldValue { FolderPrefsStore.save(prefs, for: u) } }
    }
    @Published private(set) var isLoading = false
    @Published private(set) var loadError: String?
    @Published var searchText = "" { didSet { if searchText != oldValue { scheduleSearch() } } }
    @Published private(set) var searchResults: [FileItem]?
    @Published private(set) var searchInterpretation: String?
    @Published private(set) var isSearching = false
    /// Remembers the last clicked item, for shift-click ranges in icon view.
    var selectionAnchor: URL?

    private var backStack: [Location] = []
    private var forwardStack: [Location] = []
    private var watcher: DirectoryWatcher?
    private var loadTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var reloadWork: DispatchWorkItem?
    private var recents: SpotlightRecents?

    init(location: Location) {
        self.location = location
        prefs = FolderPrefsStore.load(for: location)
        load()
    }

    var folderURL: URL? { location.url }
    var title: String { location.title }
    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }
    var canGoUp: Bool {
        guard let u = folderURL else { return false }
        return u.standardizedFileURL.path != "/"
    }
    var isSearchActive: Bool { searchResults != nil || isSearching }

    // MARK: Navigation

    func navigate(to newLocation: Location, recordHistory: Bool = true) {
        guard newLocation != location else { reload(); return }
        if recordHistory {
            backStack.append(location)
            forwardStack.removeAll()
        }
        setLocation(newLocation)
    }

    private func setLocation(_ newLocation: Location) {
        let previous = location
        location = newLocation
        selection = []
        searchTask?.cancel()
        searchText = ""
        searchResults = nil
        searchInterpretation = nil
        isSearching = false
        prefs = FolderPrefsStore.load(for: newLocation)
        items = []
        load()
        // Select the folder we came up out of, like Windows Explorer does.
        if let prev = previous.url, let now = newLocation.url,
           prev.deletingLastPathComponent().standardizedFileURL == now.standardizedFileURL {
            selection = [prev]
            selectionAnchor = prev
        }
        if let u = newLocation.url { AppState.shared.recordVisit(u) }
        AppState.shared.saveTabs()
    }

    func goBack() {
        guard let prev = backStack.popLast() else { return }
        forwardStack.append(location)
        setLocation(prev)
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(location)
        setLocation(next)
    }

    func goUp() {
        guard canGoUp, let u = folderURL else { return }
        navigate(to: .folder(u.deletingLastPathComponent()))
    }

    // MARK: Loading

    func reload() { load() }

    private func reloadSoon() {
        reloadWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.load(quiet: true) }
        reloadWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func load(quiet: Bool = false) {
        loadTask?.cancel()
        if !quiet { isLoading = true }
        loadError = nil
        let showHidden = UserDefaults.standard.bool(forKey: "showHidden")
        switch location {
        case .folder(let url):
            watcher = DirectoryWatcher(url: url) { [weak self] in self?.reloadSoon() }
            loadTask = Task { [weak self] in
                let result = await Task.detached(priority: .userInitiated) { () -> Result<[FileItem], Error> in
                    do {
                        let urls = try FileManager.default.contentsOfDirectory(
                            at: url, includingPropertiesForKeys: FileItem.resourceKeys,
                            options: showHidden ? [] : [.skipsHiddenFiles])
                        return .success(urls.compactMap(FileItem.init(url:)))
                    } catch {
                        return .failure(error)
                    }
                }.value
                guard let self, !Task.isCancelled else { return }
                self.apply(result)
            }
        case .recents:
            watcher = nil
            let r = SpotlightRecents()
            recents = r
            r.fetch { [weak self] urls in
                Task { @MainActor [weak self] in
                    let list = await Task.detached { urls.compactMap(FileItem.init(url:)).filter { !$0.isDirectory } }.value
                    self?.apply(.success(list))
                }
            }
        }
    }

    private func apply(_ result: Result<[FileItem], Error>) {
        isLoading = false
        switch result {
        case .success(let list):
            items = list
            let present = Set(list.map(\.url))
            let kept = selection.filter { present.contains($0) || searchResults != nil }
            if kept != selection { selection = kept }
            if !searchText.isEmpty { scheduleSearch(immediate: true) }
        case .failure(let error):
            items = []
            let ns = error as NSError
            if ns.domain == NSCocoaErrorDomain && (ns.code == NSFileReadNoPermissionError) {
                loadError = "BetterFinder doesn't have permission to open this folder."
            } else {
                loadError = error.localizedDescription
            }
        }
    }

    // MARK: Smart search

    private func scheduleSearch(immediate: Bool = false) {
        searchTask?.cancel()
        let text = searchText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            searchResults = nil; searchInterpretation = nil; isSearching = false
            return
        }
        let q = SmartQuery.parse(text)
        searchInterpretation = q.interpretation
        isSearching = true
        let root = folderURL
        let base = items
        let hidden = UserDefaults.standard.bool(forKey: "showHidden")
        searchTask = Task.detached(priority: .userInitiated) { [weak self] in
            if !immediate { try? await Task.sleep(nanoseconds: 250_000_000) }
            guard !Task.isCancelled else { return }
            let results = root.map { SmartSearch.run(q, in: $0, includeHidden: hidden) } ?? base.filter(q.matches)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                self?.searchResults = results
                self?.isSearching = false
            }
        }
    }

    // MARK: Presentation

    var visibleItems: [FileItem] { sorted(searchResults ?? items) }

    func sorted(_ list: [FileItem]) -> [FileItem] {
        let key = prefs.sort, asc = prefs.ascending
        return list.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            let r: ComparisonResult
            switch key {
            case .name: r = a.name.localizedStandardCompare(b.name)
            case .modified: r = a.modified == b.modified ? .orderedSame : (a.modified < b.modified ? .orderedAscending : .orderedDescending)
            case .kind: r = a.kind.localizedStandardCompare(b.kind)
            case .size: r = a.size == b.size ? .orderedSame : (a.size < b.size ? .orderedAscending : .orderedDescending)
            }
            if r == .orderedSame { return a.name.localizedStandardCompare(b.name) == .orderedAscending }
            return asc ? r == .orderedAscending : r == .orderedDescending
        }
    }

    var groups: [ItemGroup] {
        let list = visibleItems
        guard prefs.grouping != .none else { return [ItemGroup(id: "all", title: "", rank: 0, items: list)] }
        var order: [String] = []
        var dict: [String: ItemGroup] = [:]
        for item in list {
            let (title, rank) = groupKey(for: item)
            if dict[title] == nil {
                dict[title] = ItemGroup(id: title, title: title, rank: rank, items: [])
                order.append(title)
            }
            dict[title]!.items.append(item)
        }
        return order.compactMap { dict[$0] }.sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.title < $1.title }
    }

    private func groupKey(for item: FileItem) -> (String, Int) {
        switch prefs.grouping {
        case .none:
            return ("", 0)
        case .kind:
            return (item.category.title, FileCategory.allCases.firstIndex(of: item.category) ?? 99)
        case .name:
            let first = item.name.first.map { String($0).uppercased() } ?? "#"
            return first.rangeOfCharacter(from: .letters) != nil ? (first, 0) : ("# 0–9 & symbols", 1)
        case .size:
            if item.isDirectory { return ("Folders", 0) }
            switch item.size {
            case 0: return ("Empty", 1)
            case ..<16_000: return ("Tiny (under 16 KB)", 2)
            case ..<1_000_000: return ("Small (16 KB – 1 MB)", 3)
            case ..<128_000_000: return ("Medium (1 – 128 MB)", 4)
            case ..<1_000_000_000: return ("Large (128 MB – 1 GB)", 5)
            default: return ("Huge (over 1 GB)", 6)
            }
        case .date:
            let cal = Calendar.current
            let d = item.modified, now = Date()
            if cal.isDateInToday(d) { return ("Today", 0) }
            if cal.isDateInYesterday(d) { return ("Yesterday", 1) }
            if cal.isDate(d, equalTo: now, toGranularity: .weekOfYear) { return ("Earlier this week", 2) }
            if let lastWeek = cal.date(byAdding: .weekOfYear, value: -1, to: now),
               cal.isDate(d, equalTo: lastWeek, toGranularity: .weekOfYear) { return ("Last week", 3) }
            if cal.isDate(d, equalTo: now, toGranularity: .month) { return ("Earlier this month", 4) }
            if let lastMonth = cal.date(byAdding: .month, value: -1, to: now),
               cal.isDate(d, equalTo: lastMonth, toGranularity: .month) { return ("Last month", 5) }
            if cal.isDate(d, equalTo: now, toGranularity: .year) { return ("Earlier this year", 6) }
            let y = cal.component(.year, from: d)
            return (d == .distantPast ? "Unknown" : "\(y)", 100 + (3000 - y))
        }
    }

    func setSort(_ key: SortKey) {
        if prefs.sort == key { prefs.ascending.toggle() }
        else { prefs.sort = key; prefs.ascending = (key == .name || key == .kind) }
    }

    func item(for url: URL) -> FileItem? {
        (searchResults ?? items).first { $0.url == url }
    }

    var selectedItems: [FileItem] { visibleItems.filter { selection.contains($0.url) } }

    func selectAll() { selection = Set(visibleItems.map(\.url)) }

    func invertSelection() { selection = Set(visibleItems.map(\.url)).subtracting(selection) }

    /// Click handling for the icon view (Windows-like: click, ⌘-click, ⇧-click).
    func click(_ url: URL) {
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if selection.contains(url) { selection.remove(url) } else { selection.insert(url) }
            selectionAnchor = url
        } else if flags.contains(.shift), let anchor = selectionAnchor {
            let list = visibleItems.map(\.url)
            if let a = list.firstIndex(of: anchor), let b = list.firstIndex(of: url) {
                selection = Set(list[min(a, b)...max(a, b)])
            }
        } else {
            selection = [url]
            selectionAnchor = url
        }
    }
}
