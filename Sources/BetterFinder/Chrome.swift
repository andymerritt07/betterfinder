import AppKit
import SwiftUI

// MARK: - Native pop-up menus for command bar buttons

enum MenuEntry {
    case item(String, symbol: String? = nil, checked: Bool = false, enabled: Bool = true, action: () -> Void)
    case header(String)
    case separator
}

final class ClosureMenuItem: NSMenuItem {
    var handler: (() -> Void)?
    @objc func fire() { handler?() }
}

enum PopupMenu {
    @MainActor
    static func show(_ entries: [MenuEntry]) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for e in entries {
            switch e {
            case .separator: menu.addItem(.separator())
            case .header(let t):
                menu.addItem(NSMenuItem.sectionHeader(title: t))
            case .item(let title, let symbol, let checked, let enabled, let action):
                let mi = ClosureMenuItem(title: title, action: #selector(ClosureMenuItem.fire), keyEquivalent: "")
                mi.target = mi
                mi.handler = action
                mi.isEnabled = enabled
                mi.state = checked ? .on : .off
                if let symbol { mi.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
                menu.addItem(mi)
            }
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

// MARK: - Tab strip

struct TabStrip: View {
    @Environment(\.appTheme) private var theme
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(state.tabs) { tab in
                        TabButton(tab: tab, isSelected: tab.id == state.selectedTabID)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Button { state.newTab() } label: {
                Image(systemName: "plus").frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("New Tab (⌘T)")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .frame(height: 34)
        .background(theme.window)
    }
}

struct TabButton: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    let isSelected: Bool
    @EnvironmentObject var state: AppState
    @State private var hovering = false
    @State private var dropTargeted = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: tab.location.symbol).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(tab.title).font(.system(size: 12)).lineLimit(1)
            Spacer(minLength: 0)
            if state.tabs.count > 1 && (hovering || isSelected) {
                Button { state.closeTab(tab.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 16, height: 16)
                }
                .buttonStyle(.plain)
                .help("Close Tab (⌘W)")
            }
        }
        .padding(.horizontal, 10)
        .frame(minWidth: 110, maxWidth: 200, minHeight: 28)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(isSelected ? theme.chrome : (hovering || dropTargeted ? Color.primary.opacity(0.06) : .clear))
                .shadow(color: .black.opacity(isSelected ? 0.12 : 0), radius: 1, y: 0.5)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { state.selectedTabID = tab.id; state.saveTabs() }
        .help(tab.folderURL.map(Fmt.abbreviatedPath) ?? tab.title)
        .contextMenu {
            Button("New Tab") { state.newTab() }
            Button("Duplicate Tab") { state.newTab(tab.location) }
            Divider()
            Button("Close Tab") { state.closeTab(tab.id) }.disabled(state.tabs.count < 2)
            Button("Close Other Tabs") { state.closeOtherTabs(tab.id) }.disabled(state.tabs.count < 2)
            if let u = tab.folderURL {
                Divider()
                Button(state.isPinned(u) ? "Unpin from Quick Access" : "Pin to Quick Access") { state.togglePin(u) }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let dir = tab.folderURL else { return false }
            state.handleDrop(urls, into: dir)
            return true
        } isTargeted: { dropTargeted = $0 }
    }
}

// MARK: - Navigation bar: back / forward / up, address bar, search

struct NavigationBar: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 4) {
            navButton("chevron.left", "Back (⌘[  or  ⌫)", enabled: tab.canGoBack) { tab.goBack() }
            navButton("chevron.right", "Forward (⌘])", enabled: tab.canGoForward) { tab.goForward() }
            navButton("arrow.up", "Up to the enclosing folder (⌘↑)", enabled: tab.canGoUp) { tab.goUp() }
            navButton("arrow.clockwise", "Refresh (⌘R)", enabled: true) { tab.reload() }
            AddressBar(tab: tab).padding(.leading, 4)
            SearchBox(tab: tab).frame(width: 260)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(theme.chrome)
    }

    private func navButton(_ symbol: String, _ help: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).frame(width: 28, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle())
        .disabled(!enabled)
        .help(help)
    }
}

struct HoverButtonStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        HoverBody(configuration: configuration)
    }
    private struct HoverBody: View {
        let configuration: ButtonStyle.Configuration
        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false
        var body: some View {
            configuration.label
                .foregroundStyle(enabled ? Color.primary : Color.secondary.opacity(0.5))
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.14 : (hovering && enabled ? 0.07 : 0)))
                )
                .onHover { hovering = $0 }
        }
    }
}

struct AddressBar: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: tab.location.symbol).foregroundStyle(.secondary).font(.system(size: 12)).padding(.trailing, 6)
            if state.isEditingAddress {
                TextField("Type a path, e.g. ~/Documents or \\\\server\\share", text: $text)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit(go)
                    .onExitCommand { state.isEditingAddress = false }
                    .onAppear {
                        text = tab.folderURL.map(Fmt.abbreviatedPath) ?? ""
                        DispatchQueue.main.async { focused = true }
                    }
                    .onChange(of: focused) { _, isFocused in if !isFocused { state.isEditingAddress = false } }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        if let url = tab.folderURL {
                            let segs = segments(url)
                            ForEach(Array(segs.enumerated()), id: \.offset) { i, seg in
                                Button(seg.title) { tab.navigate(to: .folder(seg.url)) }
                                    .buttonStyle(CrumbStyle())
                                    .dropDestination(for: URL.self) { urls, _ in state.handleDrop(urls, into: seg.url); return true }
                                CrumbChevron(folder: seg.url, tab: tab)
                                    .opacity(i == segs.count - 1 ? 0.6 : 1)
                            }
                        } else {
                            Text(tab.title).padding(.horizontal, 4)
                        }
                    }
                }
                Color.clear
                    .frame(minWidth: 30, maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { if tab.folderURL != nil { state.isEditingAddress = true } }
                    .help("Click to type a path (⌘L)")
                Button { state.copyPath([]) } label: {
                    Image(systemName: "doc.on.doc").font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Copy this folder's path")
                .disabled(tab.folderURL == nil)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 7).fill(theme.field))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(focused ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: focused ? 2 : 1))
    }

    private func go() {
        let raw = text.trimmingCharacters(in: .whitespaces)
        if NetworkShares.looksLikeShareAddress(raw), let p = NetworkShares.parse(raw) {
            let shares = NetworkShares.shared
            let share = shares.saved.first { $0.id == NetworkShares.key(for: p.share) } ?? shares.save(p.share, autoReconnect: true)
            state.isEditingAddress = false
            shares.open(share, subpath: p.subpath)
            return
        }
        let expanded = (raw as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) {
            let url = URL(fileURLWithPath: expanded)
            if isDir.boolValue && !(FileItem(url: url)?.isPackage ?? false) {
                tab.navigate(to: .folder(url))
            } else {
                tab.navigate(to: .folder(url.deletingLastPathComponent()))
                tab.selection = [url]
                NSWorkspace.shared.open(url)
            }
            state.isEditingAddress = false
        } else {
            state.errorMessage = "Can't find “\(raw)”. Check the spelling and try again."
        }
    }

    private func segments(_ url: URL) -> [(title: String, url: URL)] {
        var list: [(String, URL)] = []
        var u = url.standardizedFileURL
        while true {
            list.append((Fmt.displayName(u), u))
            if u.path == "/" || u.path == Fmt.home.path { break }
            u = u.deletingLastPathComponent()
        }
        return list.reversed()
    }
}

struct CrumbStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CrumbBody(configuration: configuration)
    }
    private struct CrumbBody: View {
        let configuration: ButtonStyle.Configuration
        @State private var hovering = false
        var body: some View {
            configuration.label
                .font(.system(size: 13))
                .lineLimit(1)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(hovering ? 0.08 : 0)))
                .onHover { hovering = $0 }
        }
    }
}

/// The ">" between breadcrumbs: click it to jump to any sibling subfolder, like Windows Explorer.
struct CrumbChevron: View {
    let folder: URL
    @ObservedObject var tab: BrowserTab
    @State private var hovering = false

    var body: some View {
        Button {
            let subs = subfolders()
            var entries: [MenuEntry] = subs.map { u in
                .item(u.lastPathComponent, symbol: "folder") { tab.navigate(to: .folder(u)) }
            }
            if entries.isEmpty { entries = [.item("No subfolders", enabled: false) {}] }
            PopupMenu.show(entries)
        } label: {
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                .frame(width: 14, height: 20)
                .background(RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(hovering ? 0.08 : 0)))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Jump to a folder inside \(Fmt.displayName(folder))")
    }

    private func subfolders() -> [URL] {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])) ?? []
        return urls.filter {
            let v = try? $0.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            return (v?.isDirectory ?? false) && !(v?.isPackage ?? false)
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        .prefix(60).map { $0 }
    }
}

struct SearchBox: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            if tab.isSearching {
                ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 14, height: 14)
            } else {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.system(size: 12))
            }
            TextField("Search \(tab.title)", text: $tab.searchText)
                .textFieldStyle(.plain)
                .focused($focused)
                .onExitCommand { tab.searchText = ""; focused = false }
            if !tab.searchText.isEmpty {
                Button { tab.searchText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 7).fill(theme.field))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(focused ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: focused ? 2 : 1))
        .help("Search this folder and everything inside it. Try: “pdfs last week”, “photos bigger than 5mb”, “invoice 2024” (⌘F)")
        .onChange(of: state.focusSearchToken) { _, _ in focused = true }
    }
}

// MARK: - Command bar (Windows-style, every action visible and labeled)

struct CommandBar: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState

    var body: some View {
        let sel = tab.selectedItems
        let hasSel = !sel.isEmpty
        let inFolder = tab.folderURL != nil
        HStack(spacing: 2) {
            CommandButton("New", symbol: "plus.circle", menu: true, enabled: inFolder) {
                PopupMenu.show([
                    .item("Folder   ⇧⌘N", symbol: "folder.badge.plus") { state.newFolder() },
                    .item("Text Document", symbol: "doc.badge.plus") { state.newTextFile() },
                ])
            }
            divider
            CommandButton("Cut", symbol: "scissors", enabled: hasSel) { state.cut() }
            CommandButton("Copy", symbol: "doc.on.doc", enabled: hasSel) { state.copy() }
            CommandButton("Paste", symbol: "doc.on.clipboard", enabled: inFolder) { state.paste() }
            CommandButton("Rename", symbol: "pencil", enabled: sel.count == 1) { state.beginRename() }
            CommandButton("Share", symbol: "square.and.arrow.up", enabled: hasSel) { share(sel.map(\.url)) }
            CommandButton("Delete", symbol: "trash", enabled: hasSel) { state.trash() }
            divider
            CommandButton("Sort", symbol: "arrow.up.arrow.down", menu: true) {
                var entries: [MenuEntry] = [.header("Sort by")]
                for k in SortKey.allCases {
                    entries.append(.item(k.title, checked: tab.prefs.sort == k) { tab.prefs.sort = k })
                }
                entries += [.separator,
                            .item("Ascending", checked: tab.prefs.ascending) { tab.prefs.ascending = true },
                            .item("Descending", checked: !tab.prefs.ascending) { tab.prefs.ascending = false }]
                PopupMenu.show(entries)
            }
            CommandButton("Group", symbol: "rectangle.3.group", menu: true) {
                var entries: [MenuEntry] = [.header("Group by")]
                for g in Grouping.allCases {
                    entries.append(.item(g.title, checked: tab.prefs.grouping == g) { tab.prefs.grouping = g })
                }
                PopupMenu.show(entries)
            }
            CommandButton("View", symbol: tab.prefs.mode.symbol, menu: true) {
                var entries: [MenuEntry] = [.header("Layout")]
                for m in ViewMode.allCases {
                    entries.append(.item(m.title, symbol: m.symbol, checked: tab.prefs.mode == m) { tab.prefs.mode = m })
                }
                entries += [.separator, .header("Show"),
                            .item("Preview Pane", checked: state.showPreview) { state.showPreview.toggle() },
                            .item("Hidden Files", checked: state.showHidden) { state.showHidden.toggle() }]
                PopupMenu.show(entries)
            }
            divider
            Button { if let u = tab.folderURL { state.organizeFolder = u } } label: {
                VStack(spacing: 3) {
                    Image(systemName: "sparkles").font(.system(size: 16))
                    Text("Organize").font(.system(size: 11, weight: .medium))
                }
                .frame(minWidth: 64, minHeight: 42)
                .foregroundStyle(inFolder ? Color.purple : Color.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(HoverButtonStyle())
            .disabled(!inFolder)
            .help("Get suggestions to tidy this folder: duplicates, old installers, screenshots, loose files")
            Spacer(minLength: 8)
            ThemeButton()
            CommandButton("More", symbol: "ellipsis.circle", menu: true) { showMore(sel) }
            CommandButton("Details", symbol: "sidebar.right", enabled: true, highlighted: state.showPreview) { state.showPreview.toggle() }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(theme.chrome)
    }

    private var divider: some View {
        Divider().frame(height: 34).padding(.horizontal, 4)
    }

    private func share(_ urls: [URL]) {
        let picker = NSSharingServicePicker(items: urls)
        if let win = NSApp.keyWindow, let view = win.contentView {
            let p = win.mouseLocationOutsideOfEventStream
            picker.show(relativeTo: NSRect(x: p.x, y: p.y, width: 1, height: 1), of: view, preferredEdge: .minY)
        }
    }

    private func showMore(_ sel: [FileItem]) {
        let urls = sel.map(\.url)
        let single = sel.count == 1 ? sel[0] : nil
        var entries: [MenuEntry] = [
            .item("Select All   ⌘A", symbol: "checkmark.circle") { tab.selectAll() },
            .item("Invert Selection", symbol: "circle.lefthalf.filled") { tab.invertSelection() },
            .item("Select None", symbol: "circle") { tab.selection = [] },
            .separator,
            .item("Copy Path", symbol: "link") { state.copyPath(urls.isEmpty ? [] : urls) },
            .item("Duplicate   ⌘D", symbol: "plus.square.on.square", enabled: !urls.isEmpty) { state.duplicate() },
            .item("Compress to ZIP", symbol: "archivebox", enabled: !urls.isEmpty) { state.compress() },
        ]
        if let s = single, s.category == .archive, s.url.pathExtension.lowercased() == "zip" {
            entries.append(.item("Extract Here", symbol: "archivebox.fill") { state.extract(s.url) })
        }
        entries += [
            .separator,
            .item("Open in Terminal", symbol: "terminal", enabled: tab.folderURL != nil) {
                state.openTerminal(at: single?.isDirectory == true ? single!.url : nil)
            },
            .item("Show in Finder", symbol: "macwindow") { state.revealInFinder(urls.isEmpty ? [tab.folderURL].compactMap { $0 } : urls) },
        ]
        if let folder = single?.isDirectory == true ? single!.url : tab.folderURL {
            entries.append(.item(state.isPinned(folder) ? "Unpin “\(Fmt.displayName(folder))” from Quick Access" : "Pin “\(Fmt.displayName(folder))” to Quick Access",
                                 symbol: "pin") { state.togglePin(folder) })
        }
        entries += [
            .separator,
            .item("Connect to Network Share…   ⌘K", symbol: "server.rack") { NetworkShares.shared.showConnectDialog = true },
            .item("Bring In Open Finder Windows as Tabs", symbol: "macwindow.on.rectangle") { state.importFinderWindows() },
        ]
        PopupMenu.show(entries)
    }
}

struct CommandButton: View {
    let title: String
    let symbol: String
    var menu = false
    var enabled = true
    var highlighted = false
    let action: () -> Void

    init(_ title: String, symbol: String, menu: Bool = false, enabled: Bool = true, highlighted: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.menu = menu; self.enabled = enabled; self.highlighted = highlighted; self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 15)).frame(height: 18)
                HStack(spacing: 2) {
                    Text(title).font(.system(size: 11))
                    if menu { Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)) }
                }
            }
            .frame(minWidth: 48, minHeight: 42)
            .padding(.horizontal, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(highlighted ? Color.accentColor.opacity(0.15) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle())
        .disabled(!enabled)
    }
}

// MARK: - Status bar

struct StatusBar: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState

    var body: some View {
        let all = tab.visibleItems
        let sel = tab.selectedItems
        HStack(spacing: 10) {
            Text("\(all.count) item\(all.count == 1 ? "" : "s")\(tab.searchResults != nil ? " found" : "")")
            if !sel.isEmpty {
                Divider().frame(height: 12)
                let bytes = sel.filter { !$0.isDirectory }.reduce(Int64(0)) { $0 + $1.size }
                Text("\(sel.count) selected" + (bytes > 0 ? "  ·  \(Fmt.size(bytes))" : ""))
            }
            Spacer()
            if let free = freeSpace {
                Text("\(free) available").foregroundStyle(.secondary)
            }
            Picker("", selection: $tab.prefs.mode) {
                ForEach(ViewMode.allCases, id: \.self) { m in Image(systemName: m.symbol).tag(m).help(m.title) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 70)
        }
        .font(.system(size: 11))
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(theme.chrome)
    }

    private var freeSpace: String? {
        guard let u = tab.folderURL,
              let v = try? u.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let cap = v.volumeAvailableCapacityForImportantUsage else { return nil }
        return Fmt.size(cap)
    }
}

/// Opens the theme picker.
struct ThemeButton: View {
    @State private var showing = false

    var body: some View {
        CommandButton("Theme", symbol: "paintpalette", menu: true) { showing.toggle() }
            .help("Change BetterFinder's color theme")
            .popover(isPresented: $showing, arrowEdge: .bottom) { ThemePicker() }
    }
}
