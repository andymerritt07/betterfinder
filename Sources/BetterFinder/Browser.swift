import AppKit
import SwiftUI

struct BrowserView: View {
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            TabStrip()
            NavigationBar(tab: tab)
            CommandBar(tab: tab)
            Divider()
            HSplitView {
                ContentArea(tab: tab).frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                if state.showPreview {
                    PreviewPane(tab: tab).frame(minWidth: 220, idealWidth: 280, maxWidth: 460, maxHeight: .infinity)
                }
            }
            Divider()
            StatusBar(tab: tab)
        }
    }
}

struct ContentArea: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState
    @AppStorage("dismissedTidyBanners") private var dismissedBanners = ""

    var body: some View {
        VStack(spacing: 0) {
            if let interp = tab.searchInterpretation, !tab.searchText.isEmpty {
                banner(symbol: "wand.and.stars", text: "Showing \(interp)", tint: .accentColor)
            } else if !tab.searchText.isEmpty {
                banner(symbol: "magnifyingglass", text: "Searching “\(tab.searchText)” in \(tab.title) and its subfolders", tint: .secondary)
            } else if let u = tab.folderURL, shouldSuggestTidy(u) {
                tidyBanner(u)
            }
            if let err = tab.loadError {
                errorView(err)
            } else if tab.visibleItems.isEmpty && !tab.isLoading && !tab.isSearching {
                emptyView
            } else {
                switch tab.prefs.mode {
                case .details: DetailsView(tab: tab)
                case .icons: IconGridView(tab: tab)
                }
            }
        }
        .background(theme.content)
    }

    private func banner(symbol: String, text: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(text).font(.callout)
            Spacer()
            Button("Clear search") { tab.searchText = "" }.buttonStyle(.link).font(.callout)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(tint.opacity(0.08))
    }

    private func shouldSuggestTidy(_ url: URL) -> Bool {
        guard !dismissedBanners.split(separator: "\n").contains(Substring(url.path)) else { return false }
        let looseFiles = tab.items.filter { !$0.isDirectory }.count
        return looseFiles >= 40
    }

    private func tidyBanner(_ url: URL) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").foregroundStyle(.purple)
            Text("\(tab.items.filter { !$0.isDirectory }.count) loose files in here. Want help tidying up?").font(.callout)
            Spacer()
            Button("Organize…") { state.organizeFolder = url }.controlSize(.small)
            Button { dismissedBanners += "\n" + url.path } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Don't suggest this for this folder again")
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Color.purple.opacity(0.08))
    }

    private var emptyView: some View {
        Group {
            if !tab.searchText.isEmpty {
                ContentUnavailableView.search(text: tab.searchText)
            } else {
                ContentUnavailableView("This folder is empty", systemImage: "folder",
                                       description: Text("Drag files here, or use New to create a folder."))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .contextMenu { BackgroundMenu(tab: tab) }
        .dropDestination(for: URL.self) { urls, _ in
            guard let dir = tab.folderURL else { return false }
            state.handleDrop(urls, into: dir); return true
        }
    }

    private func errorView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Can't open this folder", systemImage: "lock")
        } description: {
            Text(message + "\n\nmacOS protects some folders. You can give BetterFinder access in System Settings.")
        } actions: {
            Button("Open Privacy Settings") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
            }
            Button("Try Again") { tab.reload() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Details (list) view

private enum Col {
    static let date: CGFloat = 170
    static let kind: CGFloat = 150
    static let size: CGFloat = 80
}

struct DetailsView: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @ObservedObject private var folderColors = FolderColors.shared
    @EnvironmentObject var state: AppState

    var body: some View {
        let groups = tab.groups
        let searching = tab.searchResults != nil
        VStack(spacing: 0) {
            header
            Divider()
            List(selection: $tab.selection) {
                if tab.prefs.grouping == .none {
                    ForEach(groups.first?.items ?? []) { item in row(item, searching: searching) }
                } else {
                    ForEach(groups) { g in
                        Section {
                            ForEach(g.items) { item in row(item, searching: searching) }
                        } header: {
                            HStack {
                                Text(g.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.accentColor)
                                Text("\(g.items.count)").font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .listStyle(.inset)
            .alternatingRowBackgrounds(tab.prefs.grouping == .none && theme.id == "system" ? .enabled : .disabled)
            .scrollContentBackground(theme.id == "system" ? .automatic : .hidden)
            .contextMenu(forSelectionType: URL.self) { urls in
                if urls.isEmpty { BackgroundMenu(tab: tab) } else { ItemMenu(tab: tab, urls: Array(urls)) }
            } primaryAction: { urls in
                state.open(Array(urls))
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let dir = tab.folderURL else { return false }
                state.handleDrop(urls, into: dir); return true
            }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            headerCell("Name", .name).frame(maxWidth: .infinity, alignment: .leading)
            headerCell("Date Modified", .modified).frame(width: Col.date, alignment: .leading)
            headerCell("Type", .kind).frame(width: Col.kind, alignment: .leading)
            headerCell("Size", .size).frame(width: Col.size, alignment: .trailing)
        }
        .padding(.leading, 38)
        .padding(.trailing, 24)
        .frame(height: 24)
    }

    private func headerCell(_ title: String, _ key: SortKey) -> some View {
        Button { tab.setSort(key) } label: {
            HStack(spacing: 4) {
                Text(title).font(.system(size: 11, weight: tab.prefs.sort == key ? .semibold : .regular))
                if tab.prefs.sort == key {
                    Image(systemName: tab.prefs.ascending ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .bold))
                }
            }
            .foregroundStyle(tab.prefs.sort == key ? Color.primary : Color.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Sort by \(title.lowercased())")
    }

    private func row(_ item: FileItem, searching: Bool) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: IconCache.icon(for: item.url)).resizable().frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.name).lineLimit(1).truncationMode(.middle)
                    if searching, let root = tab.folderURL {
                        Text(relativeFolder(item.url, root)).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Fmt.date(item.modified)).frame(width: Col.date, alignment: .leading).foregroundStyle(.secondary)
            Text(item.kind).frame(width: Col.kind, alignment: .leading).foregroundStyle(.secondary).lineLimit(1)
            Text(item.isDirectory ? "" : Fmt.size(item.size)).frame(width: Col.size, alignment: .trailing).foregroundStyle(.secondary).monospacedDigit()
        }
        .font(.system(size: 12))
        .opacity(item.isHidden ? 0.55 : 1)
        .tag(item.url)
        // itemProvider plugs into the list's native drag support; onDrag/dropDestination on
        // rows swallow the clicks that select rows and open them on double-click.
        .itemProvider { NSItemProvider(object: item.url as NSURL) }
    }

    private func relativeFolder(_ url: URL, _ root: URL) -> String {
        let parent = url.deletingLastPathComponent().path
        let r = root.path
        if parent == r { return "in \(Fmt.displayName(root))" }
        if parent.hasPrefix(r + "/") { return "in \(Fmt.displayName(root))/" + parent.dropFirst(r.count + 1) }
        return "in " + Fmt.abbreviatedPath(url.deletingLastPathComponent())
    }
}

/// Lets you drop files onto a folder row/icon to move them into it.
struct FolderDropTarget: ViewModifier {
    let item: FileItem
    @EnvironmentObject var state: AppState
    @State private var targeted = false

    func body(content: Content) -> some View {
        if item.isDirectory {
            content
                .background(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor, lineWidth: targeted ? 2 : 0))
                .dropDestination(for: URL.self) { urls, _ in
                    state.handleDrop(urls, into: item.url); return true
                } isTargeted: { targeted = $0 }
        } else {
            content
        }
    }
}

// MARK: - Icon view

struct IconGridView: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @ObservedObject private var folderColors = FolderColors.shared
    @EnvironmentObject var state: AppState
    private let columns = [GridItem(.adaptive(minimum: 104, maximum: 130), spacing: 8)]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14, pinnedViews: []) {
                ForEach(tab.groups) { g in
                    if tab.prefs.grouping != .none {
                        HStack {
                            Text(g.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.accentColor)
                            Text("\(g.items.count)").font(.system(size: 11)).foregroundStyle(.secondary)
                            VStack { Divider() }
                        }
                        .padding(.horizontal, 6)
                    }
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(g.items) { item in cell(item) }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(
            theme.content
                .contentShape(Rectangle())
                .onTapGesture { tab.selection = [] }
        )
        .contextMenu { BackgroundMenu(tab: tab) }
        .dropDestination(for: URL.self) { urls, _ in
            guard let dir = tab.folderURL else { return false }
            state.handleDrop(urls, into: dir); return true
        }
    }

    private func cell(_ item: FileItem) -> some View {
        let selected = tab.selection.contains(item.url)
        let quickLook = [.image, .video, .pdf, .presentation, .document].contains(item.category)
        return VStack(spacing: 4) {
            FileThumbnail(url: item.url, size: 64, quickLook: quickLook)
            Text(item.name)
                .font(.system(size: 11))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .truncationMode(.middle)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).fill(selected ? Color.accentColor : .clear))
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .frame(width: 104, height: 112, alignment: .top)
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Color.accentColor.opacity(0.14) : .clear))
        .opacity(item.isHidden ? 0.55 : 1)
        .contentShape(Rectangle())
        .gesture(TapGesture(count: 2).onEnded { state.open([item.url]) })
        .simultaneousGesture(TapGesture().onEnded { tab.click(item.url) })
        .contextMenu {
            ItemMenu(tab: tab, urls: selected ? Array(tab.selection) : [item.url])
        }
        .onDrag { NSItemProvider(object: item.url as NSURL) }
        .modifier(FolderDropTarget(item: item))
        .help(item.name)
    }
}

struct FileThumbnail: View {
    let url: URL
    let size: CGFloat
    var quickLook = true
    @State private var image: NSImage?
    @ObservedObject private var folderColors = FolderColors.shared

    var body: some View {
        let tint = folderColors.color(for: url)
        // A colored folder shows its tinted icon instead of the Quick Look thumbnail.
        Image(nsImage: (tint == nil ? image : nil) ?? IconCache.icon(for: url))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .task(id: url) {
                image = nil
                if quickLook { image = await ThumbnailCache.shared.thumbnail(for: url, size: size) }
            }
    }
}

// MARK: - Context menus (everything you can do, in one place)

struct ItemMenu: View {
    @ObservedObject var tab: BrowserTab
    let urls: [URL]
    @EnvironmentObject var state: AppState

    var body: some View {
        let items = urls.compactMap { tab.item(for: $0) ?? FileItem(url: $0) }
        let single = items.count == 1 ? items[0] : nil
        Button("Open") { state.open(urls) }
        if let s = single, s.isDirectory {
            Button("Open in New Tab") { state.openInNewTab(s.url) }
        }
        if let s = single, !s.isDirectory {
            Menu("Open With") {
                ForEach(state.applications(toOpen: s.url), id: \.self) { app in
                    Button(FileManager.default.displayName(atPath: app.path)) { state.open(s.url, with: app) }
                }
            }
        }
        if tab.searchResults != nil || tab.location == .recents, let s = single {
            Button("Open Containing Folder") {
                tab.navigate(to: .folder(s.url.deletingLastPathComponent()))
                tab.selection = [s.url]
            }
        }
        Divider()
        Button("Cut") { state.cut(urls) }
        Button("Copy") { state.copy(urls) }
        Button("Copy as Path") { state.copyPath(urls) }
        if let s = single, s.isDirectory {
            Button("Paste Into Folder") { state.paste(into: s.url) }.disabled(!state.canPaste)
        }
        Divider()
        Button("Rename…") { state.beginRename(urls.first) }.disabled(single == nil)
        Button("Duplicate") { state.duplicate(urls) }
        Button("Compress to ZIP") { state.compress(urls) }
        if let s = single, s.url.pathExtension.lowercased() == "zip" {
            Button("Extract Here") { state.extract(s.url) }
        }
        Divider()
        if items.allSatisfy(\.isDirectory) {
            FolderColorMenu(urls: urls)
        }
        if let s = single, s.isDirectory {
            Button(state.isPinned(s.url) ? "Unpin from Quick Access" : "Pin to Quick Access") { state.togglePin(s.url) }
            Button("Open in Terminal") { state.openTerminal(at: s.url) }
            Button("Organize This Folder…") { state.organizeFolder = s.url }
        }
        Button("Show in Finder") { state.revealInFinder(urls) }
        Divider()
        Button("Move to Trash") { state.trash(urls) }
    }
}

struct BackgroundMenu: View {
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState

    var body: some View {
        if tab.folderURL != nil {
            Menu("New") {
                Button("Folder") { state.newFolder() }
                Button("Text Document") { state.newTextFile() }
            }
            Button("Paste") { state.paste() }.disabled(!state.canPaste)
            Divider()
        }
        Menu("Sort By") {
            ForEach(SortKey.allCases, id: \.self) { k in
                Button { tab.prefs.sort = k } label: { checkLabel(k.title, tab.prefs.sort == k) }
            }
        }
        Menu("Group By") {
            ForEach(Grouping.allCases, id: \.self) { g in
                Button { tab.prefs.grouping = g } label: { checkLabel(g.title, tab.prefs.grouping == g) }
            }
        }
        Menu("View") {
            ForEach(ViewMode.allCases, id: \.self) { m in
                Button { tab.prefs.mode = m } label: { checkLabel(m.title, tab.prefs.mode == m) }
            }
        }
        Button("Refresh") { tab.reload() }
        if let u = tab.folderURL {
            Divider()
            Button("Organize This Folder…") { state.organizeFolder = u }
            Button("Open in Terminal") { state.openTerminal(at: u) }
            Button("Copy Folder Path") { state.copyPath([u]) }
            Button(state.isPinned(u) ? "Unpin from Quick Access" : "Pin to Quick Access") { state.togglePin(u) }
        }
        Divider()
        Toggle("Show Hidden Files", isOn: $state.showHidden)
    }

    @ViewBuilder
    private func checkLabel(_ title: String, _ on: Bool) -> some View {
        if on { Label(title, systemImage: "checkmark") } else { Text(title) }
    }
}
