import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var tabs: [BrowserTab] = []
    @Published var selectedTabID: UUID?
    @Published var pinned: [URL] = []
    @Published private(set) var visits: [String: [Double]] = [:] // path -> [count, lastVisit]
    @Published var showHidden: Bool {
        didSet { UserDefaults.standard.set(showHidden, forKey: "showHidden"); tabs.forEach { $0.reload() } }
    }
    @Published var showPreview: Bool {
        didSet { UserDefaults.standard.set(showPreview, forKey: "showPreview") }
    }

    // UI state
    @Published var isEditingAddress = false
    @Published var focusSearchToken = 0
    @Published var renameTarget: URL?
    @Published var renameText = ""
    @Published var organizeFolder: URL?
    @Published var finderImport: [URL]?
    @Published var errorMessage: String?
    @Published var toast: String?

    var undoManager: UndoManager?
    var openMainWindow: (() -> Void)?
    private var cutChangeCount: Int?
    private var toastWork: DispatchWorkItem?

    private let fm = FileManager.default
    let home = FileManager.default.homeDirectoryForCurrentUser

    private init() {
        let d = UserDefaults.standard
        showHidden = d.bool(forKey: "showHidden")
        showPreview = d.object(forKey: "showPreview") as? Bool ?? true
        if let saved = d.stringArray(forKey: "pinned") {
            pinned = saved.map { URL(fileURLWithPath: $0) }
        } else {
            pinned = ["", "Desktop", "Documents", "Downloads"].map { $0.isEmpty ? home : home.appendingPathComponent($0) }
        }
        visits = d.dictionary(forKey: "visits") as? [String: [Double]] ?? [:]

        let savedTabs = d.stringArray(forKey: "openTabs") ?? []
        tabs = savedTabs.compactMap { s -> BrowserTab? in
            if s == "recents" { return BrowserTab(location: .recents) }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: s, isDirectory: &isDir), isDir.boolValue else { return nil }
            return BrowserTab(location: .folder(URL(fileURLWithPath: s)))
        }
        if tabs.isEmpty { tabs = [BrowserTab(location: .folder(home))] }
        let idx = min(max(d.integer(forKey: "selectedTab"), 0), tabs.count - 1)
        selectedTabID = tabs[idx].id
    }

    var current: BrowserTab { tabs.first { $0.id == selectedTabID } ?? tabs[0] }

    // MARK: Tabs

    func newTab(_ location: Location? = nil, select: Bool = true) {
        let tab = BrowserTab(location: location ?? current.location)
        if let i = tabs.firstIndex(where: { $0.id == selectedTabID }) { tabs.insert(tab, at: i + 1) } else { tabs.append(tab) }
        if select { selectedTabID = tab.id }
        if let u = location?.url { recordVisit(u) }
        saveTabs()
    }

    func closeTab(_ id: UUID? = nil) {
        let target = id ?? selectedTabID
        guard tabs.count > 1, let i = tabs.firstIndex(where: { $0.id == target }) else {
            if tabs.count == 1 { NSApp.keyWindow?.performClose(nil) }
            return
        }
        tabs.remove(at: i)
        if target == selectedTabID { selectedTabID = tabs[min(i, tabs.count - 1)].id }
        saveTabs()
    }

    func closeOtherTabs(_ id: UUID) {
        tabs.removeAll { $0.id != id }
        selectedTabID = id
        saveTabs()
    }

    func selectTab(offset: Int) {
        guard let i = tabs.firstIndex(where: { $0.id == selectedTabID }) else { return }
        selectedTabID = tabs[(i + offset + tabs.count) % tabs.count].id
        saveTabs()
    }

    func selectTab(index: Int) {
        guard !tabs.isEmpty else { return }
        selectedTabID = tabs[index >= tabs.count ? tabs.count - 1 : index].id
        saveTabs()
    }

    func saveTabs() {
        let d = UserDefaults.standard
        d.set(tabs.map { $0.location.url?.path ?? "recents" }, forKey: "openTabs")
        d.set(tabs.firstIndex { $0.id == selectedTabID } ?? 0, forKey: "selectedTab")
    }

    func go(_ location: Location) { current.navigate(to: location) }

    func go(home sub: String) { go(.folder(sub.isEmpty ? home : home.appendingPathComponent(sub))) }

    func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        openMainWindow?()
    }

    // MARK: Quick access and frequent folders

    func isPinned(_ url: URL) -> Bool { pinned.contains { $0.standardizedFileURL == url.standardizedFileURL } }

    func togglePin(_ url: URL) {
        if isPinned(url) { pinned.removeAll { $0.standardizedFileURL == url.standardizedFileURL } }
        else { pinned.append(url) }
        UserDefaults.standard.set(pinned.map(\.path), forKey: "pinned")
        showToast(isPinned(url) ? "Pinned “\(Fmt.displayName(url))” to Quick Access" : "Unpinned “\(Fmt.displayName(url))”")
    }

    func movePinned(from: IndexSet, to: Int) {
        pinned.move(fromOffsets: from, toOffset: to)
        UserDefaults.standard.set(pinned.map(\.path), forKey: "pinned")
    }

    func recordVisit(_ url: URL) {
        let key = url.standardizedFileURL.path
        var v = visits[key] ?? [0, 0]
        v[0] += 1
        v[1] = Date().timeIntervalSince1970
        visits[key] = v
        UserDefaults.standard.set(visits, forKey: "visits")
    }

    /// Folders you use a lot (that you haven't pinned), ranked by "frecency".
    var frequentFolders: [URL] {
        let now = Date().timeIntervalSince1970
        return visits
            .filter { $0.value[0] >= 3 && $0.key != home.path && $0.key != "/" }
            .map { (path: $0.key, score: $0.value[0] / (1 + (now - $0.value[1]) / (7 * 86_400))) }
            .sorted { $0.score > $1.score }
            .map { URL(fileURLWithPath: $0.path) }
            .filter { !isPinned($0) && fm.fileExists(atPath: $0.path) }
            .prefix(6)
            .map { $0 }
    }

    var locations: [URL] {
        var list: [URL] = [URL(fileURLWithPath: "/Applications")]
        let icloud = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        if fm.fileExists(atPath: icloud.path) { list.insert(icloud, at: 0) }
        let vols = fm.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsLocalKey], options: [.skipHiddenVolumes]) ?? []
        // Network shares get their own sidebar section.
        list += vols.filter { (try? $0.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) != false }
        return list
    }

    // MARK: Selection helpers

    var selectedURLs: [URL] { current.selectedItems.map(\.url) }

    func targets(_ urls: [URL]?) -> [URL] { urls ?? selectedURLs }

    // MARK: Opening

    func open(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        if urls.count == 1, let item = current.item(for: urls[0]) ?? FileItem(url: urls[0]), item.isDirectory {
            current.navigate(to: .folder(item.url))
            return
        }
        for u in urls {
            if let item = current.item(for: u) ?? FileItem(url: u), item.isDirectory { newTab(.folder(u), select: false) }
            else { NSWorkspace.shared.open(u) }
        }
    }

    func openInNewTab(_ url: URL) { newTab(.folder(url)) }

    func open(_ url: URL, with app: URL) {
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    func revealInFinder(_ urls: [URL]) {
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    func openTerminal(at url: URL? = nil) {
        guard let dir = url ?? current.folderURL else { return }
        let config = NSWorkspace.OpenConfiguration()
        if let term = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
            NSWorkspace.shared.open([dir], withApplicationAt: term, configuration: config)
        }
    }

    // MARK: Clipboard

    func copy(_ urls: [URL]? = nil) {
        let list = targets(urls)
        guard !list.isEmpty else { return }
        writeToPasteboard(list)
        cutChangeCount = nil
        showToast("Copied \(describe(list)) — paste with ⌘V")
    }

    func cut(_ urls: [URL]? = nil) {
        let list = targets(urls)
        guard !list.isEmpty else { return }
        writeToPasteboard(list)
        cutChangeCount = NSPasteboard.general.changeCount
        showToast("Cut \(describe(list)) — paste with ⌘V to move")
    }

    func copyPath(_ urls: [URL]? = nil) {
        let list = targets(urls)
        let paths = (list.isEmpty ? [current.folderURL].compactMap { $0 } : list).map(\.path)
        guard !paths.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(paths.joined(separator: "\n"), forType: .string)
        cutChangeCount = nil
        showToast(paths.count == 1 ? "Copied path" : "Copied \(paths.count) paths")
    }

    private func writeToPasteboard(_ urls: [URL]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
    }

    var canPaste: Bool {
        current.folderURL != nil && NSPasteboard.general.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    }

    func paste(into dir: URL? = nil) {
        let pb = NSPasteboard.general
        guard let dest = dir ?? current.folderURL,
              let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !urls.isEmpty else { return }
        if cutChangeCount == pb.changeCount {
            cutChangeCount = nil
            perform("Move") { try FileOps.move(urls, to: dest) }
            pb.clearContents()
        } else {
            performAsync("Copy", progress: "Copying \(describe(urls))…") { try FileOps.copy(urls, to: dest) }
        }
    }

    /// Drag and drop: move within the same disk, copy across disks (hold ⌥ to always copy).
    func handleDrop(_ urls: [URL], into dir: URL) {
        let urls = urls.filter { $0.isFileURL && $0.standardizedFileURL != dir.standardizedFileURL }
        guard !urls.isEmpty else { return }
        let destVolume = try? dir.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier as? NSObject
        let sameVolume = urls.allSatisfy {
            (try? $0.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier as? NSObject) == destVolume
        }
        if sameVolume && !NSEvent.modifierFlags.contains(.option) {
            perform("Move") { try FileOps.move(urls, to: dir) }
        } else {
            performAsync("Copy", progress: "Copying \(describe(urls))…") { try FileOps.copy(urls, to: dir) }
        }
    }

    // MARK: File operations

    func trash(_ urls: [URL]? = nil) {
        let list = targets(urls)
        guard !list.isEmpty else { return }
        perform("Move to Trash", success: "Moved \(describe(list)) to the Trash — ⌘Z to undo") { try FileOps.trash(list) }
    }

    func beginRename(_ url: URL? = nil) {
        guard let u = url ?? selectedURLs.first else { return }
        renameText = u.lastPathComponent
        renameTarget = u
    }

    func commitRename() {
        guard let u = renameTarget else { return }
        renameTarget = nil
        let newName = renameText
        guard newName != u.lastPathComponent else { return }
        if let op = perform("Rename", { [try FileOps.rename(u, to: newName)] }).first, case .move(_, let to) = op {
            select(to)
        }
    }

    func newFolder() {
        guard let dir = current.folderURL else { return }
        do {
            let url = try FileOps.newFolder(in: dir)
            register([.created(url)], name: "New Folder")
            select(url)
            beginRename(url)
        } catch { errorMessage = error.localizedDescription }
    }

    func newTextFile() {
        guard let dir = current.folderURL else { return }
        do {
            let url = try FileOps.newTextFile(in: dir)
            register([.created(url)], name: "New Text Document")
            select(url)
            beginRename(url)
        } catch { errorMessage = error.localizedDescription }
    }

    func duplicate(_ urls: [URL]? = nil) {
        let list = targets(urls)
        guard !list.isEmpty else { return }
        performAsync("Duplicate", progress: "Duplicating…") { try FileOps.duplicate(list) }
    }

    func compress(_ urls: [URL]? = nil) {
        let list = targets(urls)
        guard !list.isEmpty else { return }
        performAsync("Compress", progress: "Compressing \(describe(list))…") { [try FileOps.compress(list)].map { .created($0) } }
    }

    func extract(_ url: URL) {
        performAsync("Extract", progress: "Extracting “\(url.lastPathComponent)”…") { [.created(try FileOps.extract(url))] }
    }

    private func select(_ url: URL) {
        // The directory watcher reloads shortly; select once the item shows up.
        current.selection = [url]
        current.selectionAnchor = url
        current.reload()
    }

    @discardableResult
    func perform(_ name: String, success: String? = nil, _ work: () throws -> [FileOp]) -> [FileOp] {
        do {
            let ops = try work()
            register(ops, name: name)
            if let success, !ops.isEmpty { showToast(success) }
            current.reload()
            return ops
        } catch {
            errorMessage = error.localizedDescription
            current.reload()
            return []
        }
    }

    func performAsync(_ name: String, progress: String, _ work: @escaping @Sendable () throws -> [FileOp]) {
        showToast(progress, sticky: true)
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try work() } }.value
            switch result {
            case .success(let ops):
                register(ops, name: name)
                showToast("\(name) finished — ⌘Z to undo")
            case .failure(let error):
                toast = nil
                errorMessage = error.localizedDescription
            }
            current.reload()
        }
    }

    // MARK: Undo

    func register(_ ops: [FileOp], name: String) {
        // Folder colors follow folders that are renamed or moved here.
        for op in ops { if case .move(let from, let to) = op { FolderColors.shared.move(from: from, to: to) } }
        guard !ops.isEmpty, let um = undoManager else { return }
        um.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated { target.reverse(ops, name: name) }
        }
        um.setActionName(name)
    }

    private func reverse(_ ops: [FileOp], name: String) {
        do {
            let done = try FileOps.reverse(ops)
            register(done, name: name)
        } catch {
            errorMessage = "Couldn't undo: \(error.localizedDescription)"
        }
        tabs.forEach { $0.reload() }
    }

    // MARK: Feedback

    func showToast(_ message: String, sticky: Bool = false) {
        toastWork?.cancel()
        toast = message
        guard !sticky else { return }
        let work = DispatchWorkItem { [weak self] in self?.toast = nil }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    func describe(_ urls: [URL]) -> String {
        urls.count == 1 ? "“\(urls[0].lastPathComponent)”" : "\(urls.count) items"
    }

    // MARK: Bring existing Finder windows in as tabs

    func importFinderWindows() {
        let source = """
        set out to ""
        tell application "Finder"
            repeat with w in (every Finder window)
                try
                    set out to out & POSIX path of (target of w as alias) & linefeed
                end try
            end repeat
        end tell
        return out
        """
        var err: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&err)
        if err != nil {
            errorMessage = "BetterFinder couldn't read your Finder windows. Allow it under System Settings › Privacy & Security › Automation › BetterFinder › Finder, then try again."
            return
        }
        let urls = (result?.stringValue ?? "").split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
        if urls.isEmpty { showToast("No Finder windows are open") } else { finderImport = urls }
    }

    func finishFinderImport(closeInFinder: Bool) {
        guard let urls = finderImport else { return }
        finderImport = nil
        for u in urls { newTab(.folder(u), select: false) }
        if let last = tabs.last { selectedTabID = last.id }
        if closeInFinder {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"Finder\" to close every Finder window")?.executeAndReturnError(&err)
        }
        showToast("Opened \(urls.count) Finder window\(urls.count == 1 ? "" : "s") as tabs")
        showMainWindow()
    }

    // MARK: Open With

    func applications(toOpen url: URL) -> [URL] {
        let apps = NSWorkspace.shared.urlsForApplications(toOpen: url)
        var seen = Set<String>()
        return apps.filter { seen.insert($0.lastPathComponent).inserted }.prefix(15).map { $0 }
    }
}
