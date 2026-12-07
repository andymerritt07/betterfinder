import AppKit
import ImageIO
import SwiftUI

// MARK: - Sidebar

struct SidebarView: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState
    @ObservedObject private var shares = NetworkShares.shared

    var body: some View {
        List(selection: Binding<Location?>(
            get: { tab.location },
            set: { if let l = $0, l != tab.location { tab.navigate(to: l) } }
        )) {
            Section("Quick Access") {
                ForEach(state.pinned, id: \.self) { url in
                    row(url, pinned: true)
                }
                .onMove { state.movePinned(from: $0, to: $1) }
            }
            Section("Smart Views") {
                Label("Recent Files", systemImage: "clock").tag(Location.recents)
                    .help("Files you've opened recently, anywhere on your Mac")
            }
            let frequent = state.frequentFolders
            if !frequent.isEmpty {
                Section("Frequently Used") {
                    ForEach(frequent, id: \.self) { url in row(url, pinned: false) }
                }
            }
            Section("Locations") {
                ForEach(state.locations, id: \.self) { url in row(url, pinned: false) }
            }
            Section("Network") {
                ForEach(shares.saved) { share in ShareRow(share: share, tab: tab) }
                ForEach(shares.otherMounted, id: \.key) { m in
                    SidebarRow(url: m.mount)
                        .tag(Location.folder(m.mount))
                        .contextMenu {
                            Button("Keep Connected (Reconnect Automatically)") { NetworkShares.shared.save(m.url, autoReconnect: true) }
                            Button("Open in New Tab") { state.openInNewTab(m.mount) }
                        }
                }
                Button { shares.showConnectDialog = true } label: {
                    Label("Connect to Share…", systemImage: "plus.circle")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Connect to a Windows or SMB file share (⌘K)")
            }
        }
        .listStyle(.sidebar)
        .modifier(SidebarBackground(color: theme.sidebar))
    }

    private func row(_ url: URL, pinned: Bool) -> some View {
        SidebarRow(url: url)
            .tag(Location.folder(url))
            .contextMenu {
                Button("Open in New Tab") { state.openInNewTab(url) }
                Button(state.isPinned(url) ? "Unpin from Quick Access" : "Pin to Quick Access") { state.togglePin(url) }
                Button("Organize…") { state.organizeFolder = url }
                FolderColorMenu(urls: [url])
                Button("Copy Path") { state.copyPath([url]) }
                Button("Show in Finder") { state.revealInFinder([url]) }
            }
    }
}

struct ShareRow: View {
    let share: SavedShare
    @ObservedObject var tab: BrowserTab
    @ObservedObject private var shares = NetworkShares.shared
    @EnvironmentObject var state: AppState

    var body: some View {
        let st = shares.status[share.id] ?? .disconnected
        let content = HStack(spacing: 6) {
            Label(share.name, systemImage: "externaldrive.connected.to.line.below")
            Spacer(minLength: 0)
            indicator(st)
        }
        .help(share.windowsPath + " — " + description(st))
        .contextMenu {
            Button("Open in New Tab") { shares.open(share, inNewTab: true) }
            if st.mountPoint != nil {
                Button("Disconnect") { shares.disconnect(share) }
            } else {
                Button(st == .needsSignIn ? "Sign In & Connect…" : "Connect") { shares.open(share) }
            }
            Toggle("Reconnect Automatically", isOn: Binding(get: { share.autoReconnect }, set: { shares.setAutoReconnect(share, $0) }))
            Divider()
            Button("Copy Windows Path (\(share.windowsPath))") {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(share.windowsPath, forType: .string)
            }
            Button("Copy smb:// Address") {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(share.url, forType: .string)
            }
            Divider()
            Button("Remove from Sidebar") { shares.remove(share) }
        }
        if let m = st.mountPoint {
            content.tag(Location.folder(m))
        } else {
            content
                .contentShape(Rectangle())
                .onTapGesture { shares.open(share) }
        }
    }

    @ViewBuilder
    private func indicator(_ st: ShareStatus) -> some View {
        switch st {
        case .connected: Circle().fill(Color.green).frame(width: 7, height: 7)
        case .connecting: ProgressView().controlSize(.mini)
        case .needsSignIn: Image(systemName: "key.fill").font(.system(size: 9)).foregroundStyle(.orange)
        case .failed: Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9)).foregroundStyle(.orange)
        case .disconnected: Circle().strokeBorder(Color.secondary, lineWidth: 1).frame(width: 7, height: 7)
        }
    }

    private func description(_ st: ShareStatus) -> String {
        switch st {
        case .connected: return "Connected"
        case .connecting: return "Connecting…"
        case .needsSignIn: return "Click to sign in"
        case .failed(let m): return m
        case .disconnected: return share.autoReconnect ? "Not connected — will reconnect automatically" : "Not connected — click to connect"
        }
    }
}

struct SidebarRow: View {
    let url: URL
    @EnvironmentObject var state: AppState
    @State private var targeted = false
    @ObservedObject private var folderColors = FolderColors.shared

    var body: some View {
        Label {
            Text(Fmt.displayName(url))
        } icon: {
            let symbol = Fmt.symbol(for: url)
            if let c = folderColors.color(for: url) {
                Image(systemName: symbol == "folder" ? "folder.fill" : symbol).foregroundStyle(c.color)
            } else {
                Image(systemName: symbol)
            }
        }
            .help(Fmt.abbreviatedPath(url))
            .padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.accentColor, lineWidth: targeted ? 2 : 0))
            .dropDestination(for: URL.self) { urls, _ in
                state.handleDrop(urls, into: url); return true
            } isTargeted: { targeted = $0 }
    }
}

// MARK: - Preview / details pane

struct PreviewPane: View {
    @Environment(\.appTheme) private var theme
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject var state: AppState

    var body: some View {
        let sel = tab.selectedItems
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if sel.count == 1 {
                    ItemPreview(item: sel[0]).id(sel[0].url)
                } else if sel.count > 1 {
                    multi(sel)
                } else {
                    folderSummary
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(theme.chrome)
    }

    private func multi(_ sel: [FileItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                ForEach(Array(sel.prefix(3).enumerated()), id: \.offset) { i, item in
                    FileThumbnail(url: item.url, size: 96, quickLook: false)
                        .rotationEffect(.degrees(Double(i - 1) * 8))
                        .offset(x: CGFloat(i - 1) * 14)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 130)
            Text("\(sel.count) items selected").font(.headline)
            let bytes = sel.filter { !$0.isDirectory }.reduce(Int64(0)) { $0 + $1.size }
            InfoRow("Total size", bytes > 0 ? Fmt.size(bytes) : "—")
            let kinds = Dictionary(grouping: sel, by: \.category).sorted { $0.value.count > $1.value.count }
            InfoRow("Contains", kinds.map { "\($0.value.count) \($0.key.title.lowercased())" }.joined(separator: ", "))
        }
    }

    private var folderSummary: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let u = tab.folderURL {
                FileThumbnail(url: u, size: 96, quickLook: false).frame(maxWidth: .infinity)
            } else {
                Image(systemName: tab.location.symbol).font(.system(size: 56)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding()
            }
            Text(tab.title).font(.headline)
            let items = tab.visibleItems
            let folders = items.filter(\.isDirectory).count
            InfoRow("Contents", "\(folders) folder\(folders == 1 ? "" : "s"), \(items.count - folders) file\(items.count - folders == 1 ? "" : "s")")
            let bytes = items.filter { !$0.isDirectory }.reduce(Int64(0)) { $0 + $1.size }
            InfoRow("Files total", Fmt.size(bytes))
            if let u = tab.folderURL { InfoRow("Where", Fmt.abbreviatedPath(u)) }
            let kinds = Dictionary(grouping: items.filter { !$0.isDirectory }, by: \.category).sorted { $0.value.count > $1.value.count }
            if !kinds.isEmpty {
                Divider()
                Text("What's in here").font(.subheadline.weight(.semibold))
                ForEach(kinds.prefix(6), id: \.key) { cat, list in
                    HStack {
                        Image(systemName: cat.symbol).frame(width: 18).foregroundStyle(.secondary)
                        Text(cat.title)
                        Spacer()
                        Text("\(list.count)").foregroundStyle(.secondary).monospacedDigit()
                    }
                    .font(.callout)
                }
            }
            Divider()
            Text("Select a file to preview it here.").font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct ItemPreview: View {
    @Environment(\.appTheme) private var theme
    let item: FileItem
    @EnvironmentObject var state: AppState
    @State private var textPreview: String?
    @State private var dimensions: String?
    @State private var folderInfo: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FileThumbnail(url: item.url, size: 220, quickLook: !item.isDirectory)
                .frame(maxWidth: .infinity)
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            Text(item.name).font(.headline).textSelection(.enabled).lineLimit(3)
            Text(item.kind).font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("Open") { state.open([item.url]) }.keyboardShortcut(.defaultAction).controlSize(.small)
                if !item.isDirectory {
                    Button("Open With…") {
                        let apps = state.applications(toOpen: item.url)
                        PopupMenu.show(apps.map { app in
                            .item(FileManager.default.displayName(atPath: app.path)) { state.open(item.url, with: app) }
                        })
                    }.controlSize(.small)
                }
            }
            Divider()
            if !item.isDirectory { InfoRow("Size", Fmt.size(item.size)) }
            if let folderInfo { InfoRow("Contains", folderInfo) }
            if let dimensions { InfoRow("Dimensions", dimensions) }
            InfoRow("Modified", Fmt.date(item.modified))
            InfoRow("Created", Fmt.date(item.created))
            InfoRow("Where", Fmt.abbreviatedPath(item.url.deletingLastPathComponent()))
            if let textPreview {
                Divider()
                Text(textPreview)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6).fill(theme.field))
            }
        }
        .task(id: item.url) { await loadExtras() }
    }

    private func loadExtras() async {
        let url = item.url
        let cat = item.category
        let isDir = item.isDirectory
        let result = await Task.detached { () -> (String?, String?, String?) in
            var text: String?, dims: String?, info: String?
            if cat == .code || (cat == .document && ["txt", "md", "csv", "log"].contains(url.pathExtension.lowercased())) {
                if let h = try? FileHandle(forReadingFrom: url), let data = try? h.read(upToCount: 4000) {
                    text = String(decoding: data, as: UTF8.self)
                }
            }
            if cat == .image, let src = CGImageSourceCreateWithURL(url as CFURL, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
               let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int {
                dims = "\(w) × \(h)"
            }
            if isDir, let list = try? FileManager.default.contentsOfDirectory(atPath: url.path) {
                let n = list.filter { !$0.hasPrefix(".") }.count
                info = "\(n) item\(n == 1 ? "" : "s")"
            }
            return (text, dims, info)
        }.value
        textPreview = result.0
        dimensions = result.1
        folderInfo = result.2
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    init(_ label: String, _ value: String) { self.label = label; self.value = value }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(.secondary).frame(width: 78, alignment: .leading)
            Text(value).textSelection(.enabled).lineLimit(3)
            Spacer(minLength: 0)
        }
        .font(.callout)
    }
}

/// Paints a themed sidebar; with no color, keeps the standard translucent one.
struct SidebarBackground: ViewModifier {
    let color: Color?
    func body(content: Content) -> some View {
        if let color {
            content.scrollContentBackground(.hidden).background(color)
        } else {
            content
        }
    }
}
