import AppKit
import Foundation
import NetFS
import Network
import ServiceManagement
import SwiftUI

/// A Windows / SMB share the user wants to keep around.
struct SavedShare: Codable, Hashable, Identifiable {
    var url: String            // smb://server/share
    var autoReconnect = true
    var id: String { NetworkShares.key(for: URL(string: url)) ?? url }

    var shareURL: URL? { URL(string: url) }
    var name: String { shareURL.map { NetworkShares.shareName($0) } ?? url }
    var server: String { shareURL?.host ?? "" }
    var windowsPath: String { "\\\\\(server)\\\(name)" }
}

enum ShareStatus: Equatable {
    case connected(URL)
    case connecting
    case disconnected
    case needsSignIn
    case failed(String)

    var mountPoint: URL? { if case .connected(let u) = self { return u }; return nil }
}

/// Mounts SMB shares and keeps them mounted: reconnects after sleep, network changes,
/// and dropped connections, using the password the user saved in the Keychain.
@MainActor
final class NetworkShares: ObservableObject {
    static let shared = NetworkShares()

    @Published private(set) var saved: [SavedShare] = []
    @Published private(set) var status: [String: ShareStatus] = [:]
    /// Network volumes that are mounted but not saved (e.g. mounted from Finder).
    @Published private(set) var otherMounted: [(key: String, url: URL, mount: URL)] = []
    @Published var showConnectDialog = false
    @Published var openAtLogin = SMAppService.mainApp.status == .enabled

    private var timer: Timer?
    private var pathMonitor: NWPathMonitor?
    private var lastPathStatus: NWPath.Status?
    private var observers: [NSObjectProtocol] = []
    /// Shares the user disconnected on purpose; auto-reconnect leaves them alone until reconnected.
    private var userDisconnected: Set<String> = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: "savedShares"),
           let list = try? JSONDecoder().decode([SavedShare].self, from: data) {
            saved = list
        }
    }

    // MARK: Lifecycle

    func start() {
        refreshStatus()
        reconnectAll()

        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            observers.append(ws.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    NetworkShares.shared.refreshStatus()
                    // A share dropped out from under us: put it back shortly.
                    if name == NSWorkspace.didUnmountNotification { NetworkShares.shared.reconnectSoon(after: 5) }
                }
            })
        }
        observers.append(ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { NetworkShares.shared.reconnectSoon(after: 8) }
        })

        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { path in
            let st = path.status
            DispatchQueue.main.async {
                let shares = NetworkShares.shared
                if st == .satisfied && shares.lastPathStatus != .satisfied { shares.reconnectSoon(after: 4) }
                shares.lastPathStatus = st
            }
        }
        monitor.start(queue: DispatchQueue(label: "betterfinder.network"))
        pathMonitor = monitor

        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated {
                NetworkShares.shared.refreshStatus()
                NetworkShares.shared.reconnectAll()
            }
        }
    }

    private func reconnectSoon(after seconds: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            self?.refreshStatus()
            self?.reconnectAll()
        }
    }

    /// Quietly reconnects every saved share that should be connected. Never pops up dialogs.
    func reconnectAll() {
        for share in saved where share.autoReconnect && !userDisconnected.contains(share.id) {
            switch status[share.id] {
            case .connected, .connecting, .needsSignIn: continue
            default: connect(share, interactive: false)
            }
        }
    }

    // MARK: Status

    func refreshStatus() {
        let mounted = Self.mountedNetworkVolumes()
        var newStatus: [String: ShareStatus] = [:]
        for share in saved {
            if let m = mounted[share.id] {
                newStatus[share.id] = .connected(m.mount)
            } else {
                switch status[share.id] {
                case .connecting, .needsSignIn, .failed: newStatus[share.id] = status[share.id]
                default: newStatus[share.id] = .disconnected
                }
            }
        }
        status = newStatus
        let savedIDs = Set(saved.map(\.id))
        otherMounted = mounted.filter { !savedIDs.contains($0.key) }
            .map { (key: $0.key, url: $0.value.remote, mount: $0.value.mount) }
            .sorted { $0.mount.lastPathComponent < $1.mount.lastPathComponent }
    }

    nonisolated static func mountedNetworkVolumes() -> [String: (remote: URL, mount: URL)] {
        let keys: [URLResourceKey] = [.volumeURLForRemountingKey, .volumeIsLocalKey]
        let vols = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        var out: [String: (URL, URL)] = [:]
        for v in vols {
            guard let rv = try? v.resourceValues(forKeys: Set(keys)),
                  rv.volumeIsLocal == false,
                  let remote = rv.volumeURLForRemounting,
                  let k = key(for: remote) else { continue }
            out[k] = (remote, v)
        }
        return out
    }

    func isNetworkVolume(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == false
    }

    // MARK: Connecting

    /// Connects (mounting if needed) and calls back with the local folder for the share.
    func connect(_ share: SavedShare, interactive: Bool, then: ((URL?) -> Void)? = nil) {
        if let m = Self.mountedNetworkVolumes()[share.id]?.mount {
            if interactive { userDisconnected.remove(share.id) }
            status[share.id] = .connected(m)
            then?(m)
            return
        }
        guard let url = share.shareURL else { then?(nil); return }
        if interactive { userDisconnected.remove(share.id) }
        status[share.id] = .connecting

        let openOptions = NSMutableDictionary()
        openOptions["UIOption"] = interactive ? "AllowUI" : "NoUI"    // kNAUIOptionKey
        let mountOptions = NSMutableDictionary()
        mountOptions["SoftMount"] = true                                // don't hang if the server goes away
        var request: AsyncRequestID?
        let result = NetFSMountURLAsync(url as CFURL, nil, nil, nil, openOptions, mountOptions, &request, DispatchQueue.main) { code, _, mountpoints in
            MainActor.assumeIsolated {
                let shares = NetworkShares.shared
                let mount = (mountpoints as? [String])?.first.map { URL(fileURLWithPath: $0) }
                    ?? NetworkShares.mountedNetworkVolumes()[share.id]?.mount
                if code == 0 || code == EEXIST, let mount {
                    shares.status[share.id] = .connected(mount)
                    then?(mount)
                } else {
                    shares.status[share.id] = shares.statusFor(code: code, interactive: interactive)
                    if interactive, case .failed(let msg) = shares.status[share.id] {
                        AppState.shared.errorMessage = "Couldn't connect to \(share.windowsPath).\n\(msg)"
                    }
                    then?(nil)
                }
                shares.refreshStatus()
            }
        }
        if result != 0 {
            status[share.id] = statusFor(code: result, interactive: interactive)
            then?(nil)
        }
    }

    private func statusFor(code: Int32, interactive: Bool) -> ShareStatus {
        switch code {
        case EAUTH, EACCES, EPERM, -6600: return .needsSignIn          // no saved password / wrong password
        case -128, ECANCELED: return interactive ? .disconnected : .needsSignIn  // user cancelled the login dialog
        case ENOENT: return .failed("The share name wasn't found on that server.")
        case EHOSTUNREACH, ETIMEDOUT, ENETUNREACH, ECONNREFUSED, 2:
            return .failed("The server can't be reached right now. BetterFinder will keep trying.")
        default: return interactive ? .failed("Error \(code).") : .failed("Not reachable right now.")
        }
    }

    func disconnect(_ share: SavedShare) {
        guard let m = status[share.id]?.mountPoint else { return }
        userDisconnected.insert(share.id)
        status[share.id] = .disconnected
        Task.detached {
            try? await NSWorkspace.shared.unmountAndEjectDevice(at: m)
            await MainActor.run { NetworkShares.shared.refreshStatus() }
        }
    }

    func open(_ share: SavedShare, inNewTab: Bool = false, subpath: String = "") {
        connect(share, interactive: true) { mount in
            guard let mount else { return }
            let target = subpath.isEmpty ? mount : mount.appendingPathComponent(subpath)
            let state = AppState.shared
            if inNewTab { state.newTab(.folder(target)) } else { state.go(.folder(target)) }
            state.showMainWindow()
        }
    }

    // MARK: Saved list

    @discardableResult
    func save(_ url: URL, autoReconnect: Bool) -> SavedShare {
        let share = SavedShare(url: url.absoluteString, autoReconnect: autoReconnect)
        if let i = saved.firstIndex(where: { $0.id == share.id }) {
            saved[i].autoReconnect = autoReconnect
            persist()
            return saved[i]
        }
        saved.append(share)
        persist()
        refreshStatus()
        return share
    }

    func setAutoReconnect(_ share: SavedShare, _ on: Bool) {
        guard let i = saved.firstIndex(where: { $0.id == share.id }) else { return }
        saved[i].autoReconnect = on
        if status[share.id] == .needsSignIn { status[share.id] = .disconnected }
        persist()
    }

    func remove(_ share: SavedShare) {
        saved.removeAll { $0.id == share.id }
        status[share.id] = nil
        persist()
        refreshStatus()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: "savedShares") }
    }

    // MARK: Open at login (so shares come back after a restart)

    func setOpenAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            AppState.shared.errorMessage = "Couldn't change the login setting: \(error.localizedDescription)\n\nMove BetterFinder into your Applications folder and try again."
        }
        openAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Address parsing

    /// Accepts \\server\share\folder, //server/share, smb://server/share/folder, or server/share.
    /// Returns the share's URL and any folder path inside it.
    nonisolated static func parse(_ raw: String) -> (share: URL, subpath: String)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        var scheme = "smb"
        if let r = s.range(of: "://") {
            scheme = String(s[..<r.lowerBound]).lowercased()
            s = String(s[r.upperBound...])
        }
        guard ["smb", "cifs", "afp", "nfs"].contains(scheme) else { return nil }
        if scheme == "cifs" { scheme = "smb" }
        s = s.replacingOccurrences(of: "\\", with: "/")
        while s.hasPrefix("/") { s.removeFirst() }
        let parts = s.split(separator: "/").map { $0.removingPercentEncoding ?? String($0) }
        guard parts.count >= 2, var host = parts.first, !host.isEmpty else { return nil }
        var user: String?
        if let at = host.lastIndex(of: "@") {
            user = String(host[..<at]); host = String(host[host.index(after: at)...])
        }
        var c = URLComponents()
        c.scheme = scheme
        c.host = host
        c.user = user
        c.path = "/" + parts[1]
        guard let url = c.url else { return nil }
        return (url, parts.dropFirst(2).joined(separator: "/"))
    }

    nonisolated static func looksLikeShareAddress(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        return s.hasPrefix("\\\\") || s.hasPrefix("//") || s.hasPrefix("smb://") || s.hasPrefix("cifs://") || s.hasPrefix("afp://") || s.hasPrefix("nfs://")
    }

    nonisolated static func shareName(_ url: URL) -> String {
        url.pathComponents.dropFirst().first?.removingPercentEncoding ?? url.host ?? url.absoluteString
    }

    /// Stable identity for a share regardless of user name, case, or encoding.
    nonisolated static func key(for url: URL?) -> String? {
        guard let url, let host = url.host?.lowercased(), let scheme = url.scheme?.lowercased() else { return nil }
        let share = shareName(url).lowercased()
        return "\(scheme == "cifs" ? "smb" : scheme)://\(host)/\(share)"
    }
}

// MARK: - Connect to Server sheet

struct ConnectServerSheet: View {
    @ObservedObject var shares = NetworkShares.shared
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var autoReconnect = true
    @State private var connecting = false

    private var parsed: (share: URL, subpath: String)? { NetworkShares.parse(address) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "server.rack").font(.title2).foregroundStyle(.tint)
                Text("Connect to a Network Share").font(.title2.bold())
            }
            TextField("\\\\server\\share   or   smb://server/share", text: $address)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .onSubmit(connect)
            if let p = parsed {
                Label("Will connect to \(NetworkShares.shareName(p.share)) on \(p.share.host ?? "")" + (p.subpath.isEmpty ? "" : ", then open \(p.subpath)"),
                      systemImage: "checkmark.circle").font(.callout).foregroundStyle(.secondary)
            } else if !address.isEmpty {
                Label("Type the server and share, like \\\\fileserver\\Shared", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Toggle("Keep this share connected (reconnect automatically)", isOn: $autoReconnect)
            Text("The first time, macOS asks for your username and password. Tick “Remember this password in my keychain” so BetterFinder can reconnect on its own after sleep, Wi-Fi changes, or a restart.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !shares.saved.isEmpty {
                Divider()
                Text("Saved shares").font(.subheadline.weight(.semibold))
                ForEach(shares.saved) { s in
                    Button { address = s.windowsPath } label: {
                        HStack { Image(systemName: "externaldrive.connected.to.line.below"); Text(s.windowsPath).font(.system(.callout, design: .monospaced)); Spacer() }
                    }.buttonStyle(.plain)
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(connecting ? "Connecting…" : "Connect", action: connect)
                    .keyboardShortcut(.defaultAction)
                    .disabled(parsed == nil || connecting)
            }
        }
        .padding(22)
        .frame(width: 520)
    }

    private func connect() {
        guard let p = parsed else { return }
        connecting = true
        let share = shares.save(p.share, autoReconnect: autoReconnect)
        dismiss()
        shares.open(share, subpath: p.subpath)
    }
}
