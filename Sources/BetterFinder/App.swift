import AppKit
import Carbon.HIToolbox
import Quartz
import SwiftUI

@main
struct BetterFinderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state = AppState.shared

    var body: some Scene {
        // One window, many tabs: nothing gets lost behind other windows.
        Window("BetterFinder", id: "main") {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 920, minHeight: 520)
        }
        .defaultSize(width: 1240, height: 780)
        .commands { AppCommands(state: state) }

        MenuBarExtra("BetterFinder", systemImage: "folder.fill") {
            MenuBarContent().environmentObject(state)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var themes = ThemeStore.shared
    @ObservedObject private var shares = NetworkShares.shared
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView {
            SidebarView(tab: state.current)
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 320)
        } detail: {
            BrowserView(tab: state.current)
                .id(state.current.id)
        }
        .navigationTitle(state.current.title)
        .themed(themes.theme)
        .overlay(alignment: .bottom) { toastView }
        .onAppear {
            state.undoManager = undoManager
            state.openMainWindow = { openWindow(id: "main") }
        }
        .onChange(of: undoManager) { _, um in state.undoManager = um }
        .alert("Rename", isPresented: Binding(get: { state.renameTarget != nil }, set: { if !$0 { state.renameTarget = nil } })) {
            TextField("Name", text: $state.renameText)
            Button("Rename") { state.commitRename() }
            Button("Cancel", role: .cancel) { state.renameTarget = nil }
        } message: {
            Text("Enter a new name for “\(state.renameTarget?.lastPathComponent ?? "")”.")
        }
        .alert("Something went wrong", isPresented: Binding(get: { state.errorMessage != nil }, set: { if !$0 { state.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(state.errorMessage ?? "")
        }
        .alert("Open \(state.finderImport?.count ?? 0) Finder window(s) as tabs?",
               isPresented: Binding(get: { state.finderImport != nil }, set: { if !$0 { state.finderImport = nil } })) {
            Button("Open as Tabs & Close in Finder") { state.finishFinderImport(closeInFinder: true) }
            Button("Open as Tabs") { state.finishFinderImport(closeInFinder: false) }
            Button("Cancel", role: .cancel) { state.finderImport = nil }
        } message: {
            Text((state.finderImport ?? []).map(Fmt.abbreviatedPath).joined(separator: "\n"))
        }
        .sheet(isPresented: $shares.showConnectDialog) { ConnectServerSheet() }
        .sheet(item: Binding(get: { state.organizeFolder.map(IdentifiedURL.init) }, set: { state.organizeFolder = $0?.url })) { f in
            OrganizeSheet(folder: f.url).environmentObject(state)
        }
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast = state.toast {
            Text(toast)
                .font(.callout)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                .padding(.bottom, 40)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.easeOut(duration: 0.2), value: state.toast)
                .allowsHitTesting(false)
        }
    }
}

struct IdentifiedURL: Identifiable {
    let url: URL
    var id: URL { url }
}

// MARK: - Menus

struct AppCommands: Commands {
    @ObservedObject var state: AppState

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Tab") { state.newTab() }.keyboardShortcut("t")
            Button("New Folder") { state.newFolder() }.keyboardShortcut("n", modifiers: [.command, .shift])
            Button("New Text Document") { state.newTextFile() }
            Divider()
            Button("Close Tab  (⌘W)") { state.closeTab() }
            Divider()
            Button("Connect to Network Share…") { NetworkShares.shared.showConnectDialog = true }.keyboardShortcut("k")
            Button("Bring In Open Finder Windows as Tabs") { state.importFinderWindows() }
        }
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { Updater.shared.check(userInitiated: true) }
        }
        CommandGroup(after: .appSettings) {
            OpenAtLoginToggle()
        }
        CommandMenu("Go") {
            Button("Back") { state.current.goBack() }.keyboardShortcut("[")
            Button("Forward") { state.current.goForward() }.keyboardShortcut("]")
            Button("Enclosing Folder") { state.current.goUp() }.keyboardShortcut(.upArrow)
            Divider()
            Button("Recent Files") { state.go(.recents) }.keyboardShortcut("f", modifiers: [.command, .shift])
            Button("Home") { state.go(home: "") }.keyboardShortcut("h", modifiers: [.command, .shift])
            Button("Desktop") { state.go(home: "Desktop") }.keyboardShortcut("d", modifiers: [.command, .shift])
            Button("Documents") { state.go(home: "Documents") }.keyboardShortcut("o", modifiers: [.command, .shift])
            Button("Downloads") { state.go(home: "Downloads") }.keyboardShortcut("l", modifiers: [.command, .option])
            Button("Applications") { state.go(.folder(URL(fileURLWithPath: "/Applications"))) }.keyboardShortcut("a", modifiers: [.command, .shift])
            Divider()
            Button("Go to Folder…  (⌘L)") { state.isEditingAddress = true }.keyboardShortcut("g", modifiers: [.command, .shift])
        }
        CommandGroup(after: .toolbar) {
            Button("Details") { state.current.prefs.mode = .details }.keyboardShortcut("1", modifiers: [.command, .control])
            Button("Large Icons") { state.current.prefs.mode = .icons }.keyboardShortcut("2", modifiers: [.command, .control])
            Divider()
            Button(state.showPreview ? "Hide Preview Pane" : "Show Preview Pane") { state.showPreview.toggle() }
                .keyboardShortcut("p", modifiers: [.command, .option])
            Button(state.showHidden ? "Hide Hidden Files" : "Show Hidden Files") { state.showHidden.toggle() }
                .keyboardShortcut(".", modifiers: [.command, .shift])
            Divider()
            Menu("Color Theme") { ThemeMenuItems() }
            Divider()
        }
        CommandMenu("Organize") {
            Button("Organize This Folder…") { if let u = state.current.folderURL { state.organizeFolder = u } }
                .keyboardShortcut("o", modifiers: [.command, .option])
            Divider()
            Menu("Group By") {
                ForEach(Grouping.allCases, id: \.self) { g in Button(g.title) { state.current.prefs.grouping = g } }
            }
            Menu("Sort By") {
                ForEach(SortKey.allCases, id: \.self) { k in Button(k.title) { state.current.prefs.sort = k } }
            }
        }
        CommandGroup(replacing: .help) {
            Button("BetterFinder Help") {
                NSWorkspace.shared.open(URL(string: "https://github.com/andymerritt07/betterfinder/blob/main/GUIDE.md")!)
            }
            .keyboardShortcut("?", modifiers: .command)
            Button("Keyboard Shortcuts") { showShortcutHelp() }
        }
    }

    private func showShortcutHelp() {
        let alert = NSAlert()
        alert.messageText = "BetterFinder shortcuts"
        alert.informativeText = """
        ⌥⌘E  Show BetterFinder from anywhere
        ⌘T / ⌘W  New tab / close tab      ⌃Tab  Next tab      ⌘1–9  Jump to tab
        ⌘L  Type a path      ⌘F  Search (try “pdfs last week”)
        ⌘[ / ⌘] or ⌫  Back / forward      ⌘↑  Up a folder
        Return  Open      F2  Rename      Space  Quick Look
        ⌘C / ⌘X / ⌘V  Copy / cut / paste files      ⌘D  Duplicate
        ⌘⌫ or Delete  Move to Trash      ⌘Z  Undo any file change
        ⇧⌘N  New folder      ⌥⌘O  Organize this folder
        ⌘K  Connect to a network share (or type \\\\server\\share in the address bar)
        """
        alert.runModal()
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Button("Show BetterFinder  (⌥⌘E)") { state.showMainWindow() }
        Divider()
        Text("Quick Access")
        ForEach(state.pinned, id: \.self) { url in
            Button(Fmt.displayName(url)) { state.newTab(.folder(url)); state.showMainWindow() }
        }
        let frequent = state.frequentFolders
        if !frequent.isEmpty {
            Divider()
            Text("Frequently Used")
            ForEach(frequent, id: \.self) { url in
                Button(Fmt.displayName(url)) { state.newTab(.folder(url)); state.showMainWindow() }
            }
        }
        Divider()
        Button("Recent Files") { state.newTab(.recents); state.showMainWindow() }
        Button("Bring In Open Finder Windows as Tabs") { state.importFinderWindows(); state.showMainWindow() }
        Divider()
        NetworkMenuItems()
        Divider()
        OpenAtLoginToggle()
        Button("Quit BetterFinder") { NSApp.terminate(nil) }
    }
}

// MARK: - App delegate: keyboard routing, global hotkey, Quick Look

final class AppDelegate: NSObject, NSApplicationDelegate, QLPreviewPanelDataSource {
    private var monitor: Any?
    private var previewURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { (self?.handle(event) ?? false) ? nil : event }
        }
        MainActor.assumeIsolated { NetworkShares.shared.start() }
        HotKey.register { MainActor.assumeIsolated { AppState.shared.showMainWindow() } }
        NSApp.activate(ignoringOtherApps: true)
        MainActor.assumeIsolated { Updater.shared.start() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MainActor.assumeIsolated { AppState.shared.showMainWindow() } }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppState.shared.saveTabs() }
    }

    @MainActor
    private func handle(_ event: NSEvent) -> Bool {
        guard let win = event.window, !win.isSheet, win.attachedSheet == nil, !(win is NSPanel) else { return false }
        let state = AppState.shared
        let tab = state.current
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let editingText = win.firstResponder is NSText
        let code = Int(event.keyCode)

        // Shortcuts that work everywhere in the window
        if flags == .command {
            switch chars {
            case "w": state.closeTab(); return true
            case "l": state.isEditingAddress = true; return true
            case "f": state.focusSearchToken += 1; return true
            case "r": tab.reload(); return true
            case "1", "2", "3", "4", "5", "6", "7", "8", "9":
                state.selectTab(index: Int(chars)! - 1); return true
            default: break
            }
        }
        if code == kVK_Tab && flags.contains(.control) {
            state.selectTab(offset: flags.contains(.shift) ? -1 : 1); return true
        }
        if editingText { return false }

        // File shortcuts (only when you're not typing in a text field)
        if flags == .command {
            switch chars {
            case "c": state.copy(); return true
            case "x": state.cut(); return true
            case "v": state.paste(); return true
            case "a": tab.selectAll(); return true
            case "d": state.duplicate(); return true
            case "o": state.open(state.selectedURLs); return true
            default: break
            }
            if code == kVK_Delete { state.trash(); return true }
            if code == kVK_DownArrow { state.open(state.selectedURLs); return true }
        }
        if flags.isEmpty {
            switch code {
            case kVK_Return, kVK_ANSI_KeypadEnter:
                if !state.selectedURLs.isEmpty { state.open(state.selectedURLs); return true }
            case kVK_F2:
                state.beginRename(); return true
            case kVK_ForwardDelete:
                state.trash(); return true
            case kVK_Delete:
                tab.goBack(); return true
            case kVK_Space:
                toggleQuickLook(state.selectedURLs); return true
            case kVK_Escape:
                if !tab.searchText.isEmpty { tab.searchText = "" } else { tab.selection = [] }
                return true
            default: break
            }
        }
        return false
    }

    // Quick Look (space bar), like Finder
    @MainActor
    private func toggleQuickLook(_ urls: [URL]) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible { panel.orderOut(nil); return }
        guard !urls.isEmpty else { return }
        previewURLs = urls
        panel.makeKeyAndOrderFront(nil)
        panel.reloadData()
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = self }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { previewURLs.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { previewURLs[index] as NSURL }
}

// MARK: - Global hotkey (⌥⌘E brings BetterFinder forward from any app)

enum HotKey {
    nonisolated(unsafe) private static var handler: (() -> Void)?
    nonisolated(unsafe) private static var ref: EventHotKeyRef?

    static func register(_ action: @escaping () -> Void) {
        handler = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            HotKey.handler?()
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x4246_4E44), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_E), UInt32(cmdKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
    }
}

struct OpenAtLoginToggle: View {
    @ObservedObject private var shares = NetworkShares.shared
    var body: some View {
        Toggle("Open at Login (keeps shares connected)", isOn: Binding(get: { shares.openAtLogin }, set: { shares.setOpenAtLogin($0) }))
    }
}

struct NetworkMenuItems: View {
    @ObservedObject private var shares = NetworkShares.shared
    var body: some View {
        Text("Network Shares")
        ForEach(shares.saved) { share in
            let st = shares.status[share.id] ?? .disconnected
            Button((st.mountPoint != nil ? "● " : "○ ") + share.windowsPath) { shares.open(share, inNewTab: true) }
        }
        Button("Connect to Share…") { AppState.shared.showMainWindow(); shares.showConnectDialog = true }
    }
}
