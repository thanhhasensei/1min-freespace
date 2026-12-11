import AppKit
import Foundation

@MainActor
final class Store: ObservableObject {
    struct RuleState {
        var scan: RuleScan?
        var scanning = false
        var selected: Bool
        var excluded: Set<URL> = []   // các mục con người dùng bỏ tick
    }

    @Published var states: [String: RuleState] = [:]
    @Published var volume = Engine.volumeInfo()
    @Published var fullDiskAccess = Engine.hasFullDiskAccess()
    @Published var trashBytes: Int64? = nil
    @Published var cleaning = false
    @Published var lastResult: String? = nil
    @Published var runningIDs: Set<String> = []

    /// Chỉ các công thức có thư mục thật trên máy.
    var rules: [CleanRule] { allRules.filter { Engine.exists($0.url) } }

    var groups: [String] {
        var seen: [String] = []
        for r in rules where !seen.contains(r.group) { seen.append(r.group) }
        return seen
    }

    init() {
        for r in allRules {
            states[r.id] = RuleState(selected: r.safety == .safe)
        }
        refreshRunning()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshRunning() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshRunning() }
        }
    }

    func refreshRunning() {
        runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    /// Các app liên quan tới công thức đang chạy.
    func runningApps(for rule: CleanRule) -> [NSRunningApplication] {
        rule.bundleIDs.filter { runningIDs.contains($0) }
            .flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
    }

    func isBlocked(_ rule: CleanRule) -> Bool { !runningApps(for: rule).isEmpty }

    func quit(_ rule: CleanRule) {
        runningApps(for: rule).forEach { $0.terminate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.refreshRunning() }
    }

    func scanAll() {
        volume = Engine.volumeInfo()
        fullDiskAccess = Engine.hasFullDiskAccess()
        refreshRunning()
        Task.detached(priority: .userInitiated) {
            let t = Engine.trashSize()
            await MainActor.run { self.trashBytes = t }
        }
        for rule in rules { scan(rule) }
    }

    func scan(_ rule: CleanRule) {
        states[rule.id]?.scanning = true
        Task.detached(priority: .userInitiated) {
            let result = Engine.scan(rule)
            await MainActor.run {
                self.states[rule.id]?.scan = result
                self.states[rule.id]?.excluded.formIntersection(result.items)
                self.states[rule.id]?.scanning = false
            }
        }
    }

    /// Chọn nhanh: tất cả / không gì / chỉ mục "An toàn".
    func selectAll() { for r in rules { setSelected(true, r) } }
    func selectNone() { for r in rules { setSelected(false, r) } }
    func selectSafeOnly() { for r in rules { setSelected(r.safety == .safe, r) } }

    /// Dung lượng sẽ dọn của một công thức (trừ các mục con đã bỏ tick).
    func bytes(for rule: CleanRule) -> Int64 {
        guard let s = states[rule.id], let scan = s.scan else { return 0 }
        if s.excluded.isEmpty { return scan.bytes }
        return zip(scan.items, scan.sizes).reduce(0) { s.excluded.contains($1.0) ? $0 : $0 + $1.1 }
    }

    func items(for rule: CleanRule) -> [URL] {
        guard let s = states[rule.id], let scan = s.scan else { return [] }
        return scan.items.filter { !s.excluded.contains($0) }
    }

    func isIncluded(_ url: URL, in rule: CleanRule) -> Bool {
        guard let s = states[rule.id], s.selected else { return false }
        return !s.excluded.contains(url)
    }

    func setIncluded(_ on: Bool, _ url: URL, in rule: CleanRule) {
        guard let s = states[rule.id] else { return }
        if on {
            if !s.selected {
                // Công thức đang tắt: chỉ chọn đúng mục này
                states[rule.id]?.excluded = Set(s.scan?.items ?? []).subtracting([url])
                states[rule.id]?.selected = true
            } else {
                states[rule.id]?.excluded.remove(url)
            }
        } else {
            states[rule.id]?.excluded.insert(url)
            if items(for: rule).isEmpty {
                states[rule.id]?.selected = false
                states[rule.id]?.excluded = []
            }
        }
    }

    /// Bật/tắt cả công thức: luôn chọn lại toàn bộ mục con.
    func setSelected(_ on: Bool, _ rule: CleanRule) {
        states[rule.id]?.selected = on
        states[rule.id]?.excluded = []
    }

    var isScanning: Bool { states.values.contains { $0.scanning } }

    /// Các công thức đã chọn, có dữ liệu và không bị chặn vì app đang mở.
    var cleanable: [CleanRule] {
        rules.filter { r in
            guard let s = states[r.id], s.selected, s.scan != nil, bytes(for: r) > 0 else { return false }
            return !isBlocked(r)
        }
    }

    var selectedBytes: Int64 {
        cleanable.reduce(0) { $0 + bytes(for: $1) }
    }

    var totalFound: Int64 {
        rules.reduce(0) { $0 + (states[$1.id]?.scan?.bytes ?? 0) }
    }

    /// Các mục không chuyển được vì thuộc quyền quản trị (root), chờ người dùng quyết định.
    @Published var adminItems: [URL] = []
    @Published var adminMessage = ""

    private func report(_ r: (done: Int, freed: Int64, errors: [String], needAdmin: [URL]), prefix: String) {
        var msg = prefix + tr(" Dung lượng chỉ được giải phóng sau khi bạn dọn sạch Thùng rác.", " Space is only freed after you empty the Trash.")
        if !r.errors.isEmpty {
            msg += tr("\n\(r.errors.count) mục không chuyển được, ví dụ: ", "\n\(r.errors.count) items could not be moved, for example: ") + r.errors.prefix(3).joined(separator: "; ")
        }
        if r.needAdmin.isEmpty {
            lastResult = msg
        } else {
            adminMessage = msg + tr("\n\n\(r.needAdmin.count) mục thuộc quyền quản trị (do bộ cài của app tạo ra), nên chưa chuyển được:\n", "\n\n\(r.needAdmin.count) items are owned by the administrator (created by the app's installer), so they were not moved:\n")
                + r.needAdmin.prefix(5).map { "• " + $0.path.replacingOccurrences(of: NSHomeDirectory(), with: "~") }.joined(separator: "\n")
                + tr("\n\nCấp quyền để chuyển chúng về tài khoản của bạn rồi đưa vào Thùng rác? macOS sẽ hỏi mật khẩu máy.", "\n\nGrant permission to give them to your account and move them to the Trash? macOS will ask for your Mac password.")
            adminItems = r.needAdmin
        }
    }

    func retryWithAdmin() {
        let items = adminItems
        adminItems = []
        guard !items.isEmpty else { return }
        if let err = Engine.takeOwnership(items) {
            lastResult = tr("Chưa xóa được: \(err)", "Could not remove: \(err)")
            return
        }
        cleaning = true
        Task.detached(priority: .userInitiated) {
            let r = Engine.trash(items)
            await MainActor.run {
                self.cleaning = false
                self.report(r, prefix: tr("Đã chuyển thêm \(r.done) mục (\(r.freed.human)) vào Thùng rác.", "Moved \(r.done) more items (\(r.freed.human)) to the Trash."))
                self.scanAll()
                if self.leftoversScanned { self.scanLeftovers() }
            }
        }
    }

    func cleanSelected() {
        let targets = cleanable
        guard !targets.isEmpty else { return }
        cleaning = true
        let items = targets.flatMap { self.items(for: $0) }
        Task.detached(priority: .userInitiated) {
            let r = Engine.trash(items)
            await MainActor.run {
                self.cleaning = false
                self.report(r, prefix: tr("Đã chuyển \(r.freed.human) (\(r.done) mục) vào Thùng rác.", "Moved \(r.freed.human) (\(r.done) items) to the Trash."))
                for t in targets { self.scan(t) }
                self.volume = Engine.volumeInfo()
            }
        }
    }

    // MARK: App đã gỡ

    @Published var leftovers: [LeftoverGroup] = []
    @Published var leftoversScanning = false
    @Published var leftoversScanned = false
    @Published var selectedLeftovers: Set<String> = []
    @Published var showSmallLeftovers = false

    static let smallLimit: Int64 = 1_000_000

    var visibleLeftovers: [LeftoverGroup] {
        showSmallLeftovers ? leftovers : leftovers.filter { $0.bytes >= Store.smallLimit }
    }

    var selectedLeftoverBytes: Int64 {
        visibleLeftovers.filter { selectedLeftovers.contains($0.key) }.reduce(0) { $0 + $1.bytes }
    }

    func scanLeftovers() {
        leftoversScanning = true
        Leftovers.extraRunningPaths = NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path }
        Task.detached(priority: .userInitiated) {
            let result = Leftovers.scan()
            await MainActor.run {
                self.leftovers = result
                self.selectedLeftovers.formIntersection(result.map(\.key))
                self.leftoversScanning = false
                self.leftoversScanned = true
            }
        }
    }

    func cleanLeftovers() {
        let groups = visibleLeftovers.filter { selectedLeftovers.contains($0.key) }
        guard !groups.isEmpty else { return }
        cleaning = true
        let items = groups.flatMap(\.items)
        Task.detached(priority: .userInitiated) {
            let r = Engine.trash(items)
            await MainActor.run {
                self.cleaning = false
                self.report(r, prefix: tr("Đã chuyển \(r.freed.human) của \(groups.count) app đã gỡ vào Thùng rác.", "Moved \(r.freed.human) from \(groups.count) uninstalled apps to the Trash."))
                self.selectedLeftovers = []
                self.volume = Engine.volumeInfo()
                self.scanLeftovers()
            }
        }
    }

    // MARK: File lớn

    @Published var bigFiles: [BigFile] = []
    @Published var bigScanning = false
    @Published var bigScanned = false
    @Published var bigSelected: Set<URL> = []
    @Published var bigMinBytes: Int64 = 500_000_000
    @Published var bigKind: FileKind = .all
    @Published var bigUnusedDays: Int = 0          // 0 = không lọc theo ngày

    var visibleBigFiles: [BigFile] {
        let cutoff = Date().addingTimeInterval(-Double(bigUnusedDays) * 86_400)
        return bigFiles.filter { f in
            f.bytes >= bigMinBytes
                && (bigKind == .all || f.kind == bigKind)
                && (bigUnusedDays == 0 || (f.lastUsed ?? .distantPast) < cutoff)
        }
    }

    var selectedBigBytes: Int64 {
        visibleBigFiles.filter { bigSelected.contains($0.url) }.reduce(0) { $0 + $1.bytes }
    }

    func scanBigFiles() {
        bigScanning = true
        Task.detached(priority: .userInitiated) {
            let result = BigFiles.scan()
            await MainActor.run {
                self.bigFiles = result
                self.bigSelected.formIntersection(result.map(\.url))
                self.bigScanning = false
                self.bigScanned = true
            }
        }
    }

    func trashBigFiles() {
        let items = visibleBigFiles.filter { bigSelected.contains($0.url) }.map(\.url)
        guard !items.isEmpty else { return }
        cleaning = true
        Task.detached(priority: .userInitiated) {
            let r = Engine.trash(items)
            await MainActor.run {
                self.cleaning = false
                self.report(r, prefix: tr("Đã chuyển \(r.freed.human) (\(r.done) file) vào Thùng rác.", "Moved \(r.freed.human) (\(r.done) files) to the Trash."))
                let gone = Set(items.filter { !FileManager.default.fileExists(atPath: $0.path) })
                self.bigFiles.removeAll { gone.contains($0.url) }
                self.bigSelected.subtract(gone)
                self.volume = Engine.volumeInfo()
                self.trashBytes = Engine.trashSize()
            }
        }
    }

    // MARK: Tổng quan

    @Published var homeEntries: [Entry] = []
    @Published var homeLoading = false
    /// Thư mục mà tab Khám phá cần mở (khi bấm một ô trong bản đồ dung lượng).
    @Published var exploreRequest: URL? = nil

    /// Ổ khởi động còn dưới 15% dung lượng.
    var diskLow: Bool { volume.total > 0 && Double(volume.free) < Double(volume.total) * 0.15 }

    var safeFound: Int64 {
        rules.filter { $0.safety == .safe }.reduce(0) { $0 + (states[$1.id]?.scan?.bytes ?? 0) }
    }
    var reviewFound: Int64 { totalFound - safeFound }
    var isScanningAnything: Bool { isScanning || leftoversScanning || bigScanning || homeLoading }

    var leftoverTotal: Int64 { visibleLeftovers.reduce(0) { $0 + $1.bytes } }
    var bigTotal: Int64 { visibleBigFiles.reduce(0) { $0 + $1.bytes } }

    /// Quét mọi thứ nhẹ khi mở app, để Tổng quan và thanh bên có số ngay.
    /// (File trùng lặp nặng hơn nên chỉ quét khi người dùng bấm.)
    func startup() {
        scanAll()
        scanLeftovers()
        scanBigFiles()
        loadApps()
        loadHome()
    }

    func loadHome() {
        homeLoading = true
        Task.detached(priority: .utility) {
            let entries = Engine.children(of: FileManager.default.homeDirectoryForCurrentUser)
            await MainActor.run {
                self.homeEntries = entries
                self.homeLoading = false
            }
        }
    }

    // MARK: Gỡ app

    @Published var apps: [InstalledApp] = []
    @Published var appsLoading = false
    @Published var appsLoaded = false
    @Published var selectedAppID: URL? = nil { didSet { if selectedAppID != oldValue { loadAppData() } } }
    @Published var appData: [AppDataItem] = []
    @Published var appDataLoading = false
    @Published var appDataExcluded: Set<URL> = []

    var selectedApp: InstalledApp? { apps.first { $0.url == selectedAppID } }

    var uninstallBytes: Int64 {
        guard let app = selectedApp else { return 0 }
        return app.bytes + appData.filter { !appDataExcluded.contains($0.url) }.reduce(0) { $0 + $1.bytes }
    }

    func runningInstances(of app: InstalledApp) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.bundleURL?.standardizedFileURL == app.url.standardizedFileURL
                || (app.bundleID != nil && $0.bundleIdentifier == app.bundleID)
        }
    }

    func loadApps() {
        appsLoading = true
        Task.detached(priority: .userInitiated) {
            let list = Uninstaller.listApps()
            await MainActor.run {
                self.apps = list
                self.appsLoading = false
                self.appsLoaded = true
                if let id = self.selectedAppID, !list.contains(where: { $0.url == id }) { self.selectedAppID = nil }
            }
        }
    }

    private func loadAppData() {
        appData = []
        appDataExcluded = []
        guard let app = selectedApp else { return }
        appDataLoading = true
        Task.detached(priority: .userInitiated) {
            let items = Uninstaller.relatedData(for: app)
            await MainActor.run {
                guard self.selectedAppID == app.url else { return }
                self.appData = items
                self.appDataExcluded = Set(items.filter(\.guessed).map(\.url))
                self.appDataLoading = false
            }
        }
    }

    func uninstallSelected() {
        guard let app = selectedApp else { return }
        let items = [app.url] + appData.filter { !appDataExcluded.contains($0.url) }.map(\.url)
        cleaning = true
        Task.detached(priority: .userInitiated) {
            let r = Engine.trash(items)
            await MainActor.run {
                self.cleaning = false
                self.report(r, prefix: tr("Đã gỡ \(app.name): chuyển \(r.freed.human) (\(r.done) mục) vào Thùng rác.",
                                          "Uninstalled \(app.name): moved \(r.freed.human) (\(r.done) items) to the Trash."))
                self.volume = Engine.volumeInfo()
                self.trashBytes = Engine.trashSize()
                if !FileManager.default.fileExists(atPath: app.url.path) { self.selectedAppID = nil }
                self.loadApps()
            }
        }
    }

    // MARK: File trùng lặp

    @Published var dups: [DupGroup] = []
    @Published var dupScanning = false
    @Published var dupScanned = false
    @Published var dupProgress = ""
    @Published var dupMinBytes: Int64 = 1_000_000
    @Published var dupSelected: Set<URL> = []

    var dupSelectedBytes: Int64 {
        dups.reduce(0) { sum, g in sum + Int64(g.files.filter { dupSelected.contains($0) }.count) * g.size }
    }

    var dupWasted: Int64 { dups.reduce(0) { $0 + $1.wasted } }

    func scanDups() {
        dupScanning = true
        dupProgress = ""
        let minBytes = dupMinBytes
        Task.detached(priority: .userInitiated) {
            let groups = Duplicates.scan(minBytes: minBytes) { text in
                Task { @MainActor in self.dupProgress = text }
            }
            await MainActor.run {
                self.dups = groups
                let all = Set(groups.flatMap(\.files))
                self.dupSelected.formIntersection(all)
                self.dupScanning = false
                self.dupScanned = true
            }
        }
    }

    /// Chọn mọi bản thừa: mỗi nhóm giữ lại bản cũ nhất.
    func autoSelectDups() {
        dupSelected = Set(dups.flatMap { $0.files.dropFirst() })
    }

    /// Không cho chọn hết mọi bản trong một nhóm: luôn còn ít nhất một bản.
    func canSelectDup(_ url: URL, in g: DupGroup) -> Bool {
        dupSelected.contains(url) || g.files.filter { !dupSelected.contains($0) }.count > 1
    }

    func trashDups() {
        // Kiểm tra lại: mỗi nhóm phải còn ít nhất một bản không bị chọn.
        let items = dups.flatMap { g -> [URL] in
            let chosen = g.files.filter { dupSelected.contains($0) }
            return chosen.count < g.files.count ? chosen : Array(chosen.dropFirst())
        }
        guard !items.isEmpty else { return }
        cleaning = true
        Task.detached(priority: .userInitiated) {
            let r = Engine.trash(items)
            await MainActor.run {
                self.cleaning = false
                self.report(r, prefix: tr("Đã chuyển \(r.freed.human) (\(r.done) bản trùng) vào Thùng rác.",
                                          "Moved \(r.freed.human) (\(r.done) duplicates) to the Trash."))
                let gone = Set(items.filter { !FileManager.default.fileExists(atPath: $0.path) })
                self.dups = self.dups.compactMap { g in
                    let left = g.files.enumerated().filter { !gone.contains($0.element) }
                    guard left.count > 1 else { return nil }
                    return DupGroup(id: g.id, size: g.size, files: left.map(\.element), created: left.map { g.created[$0.offset] })
                }
                self.dupSelected.subtract(gone)
                self.volume = Engine.volumeInfo()
                self.trashBytes = Engine.trashSize()
            }
        }
    }

    // MARK: Thùng rác

    @Published var emptyingTrash = false

    /// Xóa vĩnh viễn nội dung Thùng rác. Mục thuộc root thì xin quyền quản trị (macOS hỏi mật khẩu) rồi thử lại.
    func emptyTrash() {
        emptyingTrash = true
        Task.detached(priority: .userInitiated) {
            var r = Engine.emptyTrash()
            if !r.failed.isEmpty, r.failed.contains(where: { Engine.needsAdmin($0) }) {
                let failed = r.failed
                let err = await MainActor.run { Engine.takeOwnership(failed) }
                if err == nil {
                    let again = Engine.emptyTrash(only: failed)
                    r = (r.removed + again.removed, r.freed + again.freed, again.failed)
                }
            }
            let result = r
            await MainActor.run {
                self.emptyingTrash = false
                self.volume = Engine.volumeInfo()
                self.trashBytes = Engine.trashSize()
                var msg = tr("Đã xóa vĩnh viễn \(result.freed.human) (\(result.removed) mục). Ổ đĩa còn trống \(self.volume.free.human).",
                             "Permanently deleted \(result.freed.human) (\(result.removed) items). \(self.volume.free.human) now free.")
                if !result.failed.isEmpty {
                    msg += tr("\n\(result.failed.count) mục không xóa được, ví dụ: ", "\n\(result.failed.count) items could not be deleted, for example: ")
                        + result.failed.prefix(3).map(\.lastPathComponent).joined(separator: "; ")
                }
                self.lastResult = msg
            }
        }
    }

    func openTrash() {
        NSWorkspace.shared.open(URL(fileURLWithPath: ("~/.Trash" as NSString).expandingTildeInPath))
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
