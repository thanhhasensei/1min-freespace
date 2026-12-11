import AppKit
import SwiftUI

@main
struct FreeSpaceApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup("1-Min FreeSpace") {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 820, minHeight: 560)
                .background(WindowSizer())
        }
        // Đủ rộng và cao để thấy trọn tab Tổng quan ngay khi mở (vừa màn hình MacBook Air 13").
        .defaultSize(width: 1120, height: 780)
        .windowResizability(.contentMinSize)
    }
}

enum Tab: Hashable { case overview, clean, uninstall, leftovers, bigFiles, duplicates, explore }

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var tab: Tab = .overview
    @AppStorage("lang") private var lang = AppLang.vi.rawValue

    var body: some View {
        NavigationSplitView {
            List(selection: $tab) {
                Label(tr("Tổng quan", "Overview"), systemImage: "square.grid.2x2").tag(Tab.overview)
                    .badge(store.diskLow ? Text("⚠︎").foregroundColor(.orange) : nil)
                Label(tr("Dọn dẹp", "Clean up"), systemImage: "sparkles").tag(Tab.clean)
                    .badge(sizeBadge(store.totalFound, ready: store.totalFound > 0))
                Label(tr("Gỡ app", "Uninstall apps"), systemImage: "xmark.app").tag(Tab.uninstall)
                    .badge(store.appsLoaded ? Text("\(store.apps.count)") : nil)
                Label(tr("App đã gỡ", "Uninstalled apps"), systemImage: "shippingbox").tag(Tab.leftovers)
                    .badge(sizeBadge(store.leftoverTotal, ready: store.leftoversScanned))
                Label(tr("File lớn", "Large files"), systemImage: "doc.text.magnifyingglass").tag(Tab.bigFiles)
                    .badge(sizeBadge(store.bigTotal, ready: store.bigScanned))
                Label(tr("File trùng lặp", "Duplicates"), systemImage: "doc.on.doc").tag(Tab.duplicates)
                    .badge(sizeBadge(store.dupWasted, ready: store.dupScanned))
                Label(tr("Khám phá dung lượng", "Explore storage"), systemImage: "chart.pie").tag(Tab.explore)
            }
            .navigationSplitViewColumnWidth(min: 230, ideal: 250)
            .safeAreaInset(edge: .bottom) { DiskSummary().padding(12) }
            .safeAreaInset(edge: .top) {
                Picker("", selection: $lang) {
                    Text("VI").tag(AppLang.vi.rawValue)
                    Text("EN").tag(AppLang.en.rawValue)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help(tr("Ngôn ngữ giao diện", "Interface language"))
                .padding(.horizontal, 12).padding(.vertical, 6)
            }
        } detail: {
            VStack(spacing: 0) {
                if !store.fullDiskAccess { FDABanner() }
                switch tab {
                case .overview: OverviewView(tab: $tab)
                case .clean: CleanerView()
                case .leftovers: LeftoversView()
                case .bigFiles: BigFilesView()
                case .uninstall: UninstallView()
                case .duplicates: DuplicatesView()
                case .explore: ExplorerView()
                }
            }
        }
        .id(lang)   // vẽ lại toàn bộ giao diện khi đổi ngôn ngữ
        .onAppear { store.startup() }
        .alert(tr("Hoàn tất", "Done"), isPresented: Binding(get: { store.lastResult != nil },
                                                 set: { if !$0 { store.lastResult = nil } })) {
            Button(tr("Mở Thùng rác", "Open Trash")) { store.openTrash() }
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.lastResult ?? "")
        }
        .alert(tr("Cần quyền quản trị", "Administrator permission needed"), isPresented: Binding(get: { !store.adminItems.isEmpty },
                                                          set: { if !$0 { store.adminItems = [] } })) {
            Button(tr("Cấp quyền và chuyển vào Thùng rác", "Grant permission and move to Trash")) { store.retryWithAdmin() }
            Button(tr("Để sau", "Later"), role: .cancel) {}
        } message: {
            Text(store.adminMessage)
        }
    }
}

extension ContentView {
    /// Dung lượng trên thanh bên; chưa quét xong thì không hiện.
    func sizeBadge(_ bytes: Int64, ready: Bool) -> Text? {
        guard ready, bytes > 0 else { return nil }
        return Text(bytes.human)
    }
}

// MARK: - Thanh dung lượng ổ đĩa

struct DiskSummary: View {
    @EnvironmentObject var store: Store
    @State private var confirmEmpty = false

    var body: some View {
        let total = store.volume.total
        let free = store.volume.free
        let used = max(total - free, 0)
        VStack(alignment: .leading, spacing: 6) {
            Text("Macintosh HD").font(.subheadline).foregroundStyle(.secondary)
            ProgressView(value: Double(used), total: Double(max(total, 1)))
                .tint(store.diskLow ? .orange : .accentColor)
            Text(tr("Còn trống \(free.human) / \(total.human)", "\(free.human) free of \(total.human)"))
                .font(.subheadline).monospacedDigit()
            if let t = store.trashBytes, t > 0 {
                Button { store.openTrash() } label: {
                    Label(tr("Thùng rác: \(t.human)", "Trash: \(t.human)"), systemImage: "trash")
                }
                .buttonStyle(.link).font(.subheadline)
                Button(role: .destructive) { confirmEmpty = true } label: {
                    if store.emptyingTrash {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(tr("Dọn sạch Thùng rác", "Empty Trash"))
                    }
                }
                .controlSize(.regular)
                .disabled(store.emptyingTrash)
            }
        }
        .alert(tr("Dọn sạch Thùng rác?", "Empty the Trash?"), isPresented: $confirmEmpty) {
            Button(tr("Xóa vĩnh viễn", "Delete permanently"), role: .destructive) { store.emptyTrash() }
            Button(tr("Hủy", "Cancel"), role: .cancel) {}
        } message: {
            Text(tr("\(store.trashBytes?.human ?? "") trong Thùng rác sẽ bị xóa vĩnh viễn và KHÔNG thể khôi phục. Bấm \"Thùng rác\" để xem lại trước nếu cần.",
                    "\(store.trashBytes?.human ?? "") in the Trash will be deleted permanently and CANNOT be restored. Click \"Trash\" to review it first if needed."))
        }
    }
}

struct FDABanner: View {
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield").foregroundStyle(.orange)
            Text(LocalizedStringKey(tr("Chưa có quyền **Full Disk Access**: một số thư mục (Thùng rác, Mail, Safari…) sẽ không quét được. Bật cho 1-Min FreeSpace rồi mở lại app.", "**Full Disk Access** is off: some folders (Trash, Mail, Safari…) cannot be scanned. Turn it on for 1-Min FreeSpace, then reopen the app.")))
                .font(.callout)
            Spacer()
            Button(tr("Mở Cài đặt", "Open Settings")) { store.openFullDiskAccessSettings() }
            Button(tr("Kiểm tra lại", "Check again")) { store.scanAll() }
        }
        .padding(10)
        .background(.orange.opacity(0.12))
    }
}

// MARK: - Dọn dẹp

struct SafetyBadge: View {
    let safety: Safety
    var body: some View {
        Text(safety.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background((safety == .safe ? Color.green : Color.orange).opacity(0.18), in: Capsule())
            .foregroundStyle(safety == .safe ? Color.green : Color.orange)
    }
}

struct CleanerView: View {
    @EnvironmentObject var store: Store
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            List {
                ForEach(store.groups, id: \.self) { group in
                    Section(group) {
                        ForEach(store.rules.filter { $0.group == group }) { rule in
                            RuleRow(rule: rule)
                        }
                    }
                }
            }
            .listStyle(.inset)

            Divider()
            HStack(spacing: 8) {
                Button(tr("Chọn tất cả", "Select all")) { store.selectAll() }
                Button(tr("Bỏ chọn", "Select none")) { store.selectNone() }
                Button(tr("Chỉ mục an toàn", "Safe items only")) { store.selectSafeOnly() }
                    .help(tr("Chọn các mục \"An toàn\", bỏ các mục \"Cân nhắc\"", "Select \"Safe\" items, leave out \"Review\" items"))
                Spacer()
            }
            .controlSize(.small)
            .padding(.horizontal, 12).padding(.top, 10)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Đã chọn: \(store.selectedBytes.human)", "Selected: \(store.selectedBytes.human)"))
                        .font(.headline).monospacedDigit()
                    Text(tr("Tìm thấy tổng cộng \(store.totalFound.human) có thể dọn", "Found \(store.totalFound.human) that can be cleaned"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if store.isScanning || store.cleaning { ProgressView().controlSize(.small) }
                Button(tr("Quét lại", "Rescan")) { store.scanAll() }
                    .disabled(store.isScanning || store.cleaning)
                Button(tr("Chuyển vào Thùng rác", "Move to Trash")) { confirm = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.selectedBytes == 0 || store.isScanning || store.cleaning)
            }
            .padding(12)
        }
        .navigationTitle(tr("Dọn dẹp", "Clean up"))
        .confirmationDialog(tr("Chuyển \(store.selectedBytes.human) vào Thùng rác?", "Move \(store.selectedBytes.human) to the Trash?"), isPresented: $confirm) {
            Button(tr("Chuyển vào Thùng rác", "Move to Trash"), role: .destructive) { store.cleanSelected() }
            Button(tr("Hủy", "Cancel"), role: .cancel) {}
        } message: {
            Text(store.cleanable.map { "• \($0.group): \($0.title)" }.joined(separator: "\n")
                 + tr("\n\nBạn vẫn khôi phục được từ Thùng rác cho tới khi dọn sạch nó.", "\n\nYou can restore items from the Trash until you empty it."))
        }
    }
}

struct RuleRow: View {
    @EnvironmentObject var store: Store
    let rule: CleanRule
    @State private var expanded = false

    /// Chỉ cho xem từng mục khi số mục vừa phải.
    private var canExpand: Bool {
        guard let n = store.states[rule.id]?.scan?.items.count else { return false }
        return n > 0 && n <= 500
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if expanded, let scan = store.states[rule.id]?.scan {
                ItemList(rule: rule, scan: scan)
                    .padding(.leading, 34)
            }
        }
        .padding(.vertical, 4)
    }

    private var header: some View {
        let state = store.states[rule.id]
        let running = store.runningApps(for: rule)
        return HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: Binding(
                get: { store.states[rule.id]?.selected ?? false },
                set: { store.setSelected($0, rule) }
            ))
            .labelsHidden()
            .disabled(!running.isEmpty)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(rule.title).font(.body.weight(.medium))
                    SafetyBadge(safety: rule.safety)
                }
                Text(rule.detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let app = running.first {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(tr("\(app.localizedName ?? rule.group) đang mở, cần thoát trước khi dọn.", "\(app.localizedName ?? rule.group) is open. Quit it before cleaning."))
                            .font(.caption)
                        Button(tr("Thoát \(app.localizedName ?? "app")", "Quit \(app.localizedName ?? "app")")) { store.quit(rule) }
                            .controlSize(.small)
                    }
                }
                if canExpand {
                    Button {
                        expanded.toggle()
                    } label: {
                        Label(expanded ? tr("Ẩn danh sách", "Hide list") : tr("Xem từng mục", "Show items"),
                              systemImage: expanded ? "chevron.down" : "chevron.right")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
            }
            Spacer()
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .trailing, spacing: 3) {
                    if state?.scanning == true {
                        ProgressView().controlSize(.small)
                    } else if let s = state?.scan {
                        let chosen = store.bytes(for: rule)
                        Text(chosen.human).font(.body.monospacedDigit().weight(.semibold))
                        if chosen != s.bytes {
                            Text(tr("trên \(s.bytes.human)", "of \(s.bytes.human)")).font(.caption2).foregroundStyle(.secondary)
                        } else {
                            Text(tr("\(s.fileCount) mục", "\(s.fileCount) items")).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([rule.url])
                } label: { Image(systemName: "folder") }
                .buttonStyle(.borderless)
                .help(tr("Hiện trong Finder", "Show in Finder"))
            }
        }
    }
}

/// Danh sách mục con của một công thức, tick/bỏ tick từng mục.
struct ItemList: View {
    @EnvironmentObject var store: Store
    let rule: CleanRule
    let scan: RuleScan

    private static let dateFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.dateFormat = "dd/MM/yyyy"
        return f
    }()

    var body: some View {
        let rows = scan.items.indices.sorted { scan.sizes[$0] > scan.sizes[$1] }
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Button(tr("Chọn hết", "Select all")) { store.setSelected(true, rule) }
                Button(tr("Bỏ hết", "Select none")) { store.setSelected(false, rule) }
            }
            .controlSize(.mini)
            ForEach(rows, id: \.self) { i in
                let url = scan.items[i]
                HStack(spacing: 8) {
                    Toggle("", isOn: Binding(
                        get: { store.isIncluded(url, in: rule) },
                        set: { store.setIncluded($0, url, in: rule) }
                    ))
                    .labelsHidden().controlSize(.small)
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                        .resizable().frame(width: 16, height: 16)
                    Text(url.lastPathComponent).font(.caption).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    if let d = scan.dates[i] {
                        Text(Self.dateFormat.string(from: d)).font(.caption).foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Text(scan.sizes[i].human).font(.caption.monospacedDigit())
                        .frame(width: 70, alignment: .trailing)
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.borderless).controlSize(.small)
                    .help(tr("Hiện trong Finder", "Show in Finder"))
                }
            }
        }
        .padding(8)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Khám phá

struct ExplorerView: View {
    @EnvironmentObject var store: Store
    @State private var path: [URL] = [FileManager.default.homeDirectoryForCurrentUser]
    @State private var entries: [Entry] = []
    @State private var loading = false
    @State private var toTrash: Entry? = nil
    @State private var cache: [URL: [Entry]] = [:]
    @State private var forward: [URL] = []          // các thư mục đã lùi ra, để tiến lại
    @State private var swipeMonitor: Any? = nil

    private var current: URL { path.last! }

    private let roots: [(String, URL)] = [
        (tr("Thư mục nhà", "Home folder"), FileManager.default.homeDirectoryForCurrentUser),
        ("Library", FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")),
        (tr("Ứng dụng", "Applications"), URL(fileURLWithPath: "/Applications")),
        (tr("Ổ đĩa", "Disk"), URL(fileURLWithPath: "/")),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { goBack() } label: { Image(systemName: "chevron.left") }
                    .disabled(path.count <= 1)
                    .keyboardShortcut("[", modifiers: .command)
                    .help(tr("Quay lại (⌘[ hoặc vuốt)", "Back (⌘[ or swipe)"))
                Button { goForward() } label: { Image(systemName: "chevron.right") }
                    .disabled(forward.isEmpty)
                    .keyboardShortcut("]", modifiers: .command)
                    .help(tr("Tiến tới (⌘])", "Forward (⌘])"))
                Text(current.path).font(.callout.monospaced()).lineLimit(1).truncationMode(.head)
                Spacer()
                Menu(tr("Đi tới", "Go to")) {
                    ForEach(roots, id: \.1) { name, url in
                        Button(name) { path = [url]; forward = []; load() }
                    }
                }
                .fixedSize()
                Button { cache[current] = nil; load() } label: { Image(systemName: "arrow.clockwise") }
                    .help(tr("Quét lại", "Rescan"))
            }
            .padding(10)
            Divider()

            if loading {
                Spacer()
                ProgressView(tr("Đang tính dung lượng…", "Calculating sizes…"))
                Spacer()
            } else {
                let maxBytes = max(entries.first?.bytes ?? 1, 1)
                let total = entries.reduce(Int64(0)) { $0 + $1.bytes }
                List(entries) { e in
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: e.url.path))
                            .resizable().frame(width: 20, height: 20)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(e.name).lineLimit(1)
                            GeometryReader { g in
                                Capsule().fill(Color.accentColor.opacity(0.6))
                                    .frame(width: max(2, g.size.width * CGFloat(e.bytes) / CGFloat(maxBytes)))
                            }
                            .frame(height: 5)
                        }
                        Spacer()
                        if total > 0 {
                            Text(String(format: "%.0f%%", Double(e.bytes) / Double(total) * 100))
                                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                        Text(e.bytes.human).monospacedDigit().frame(width: 80, alignment: .trailing)
                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([e.url])
                        } label: { Image(systemName: "magnifyingglass") }
                        .buttonStyle(.borderless)
                        .help(tr("Hiện trong Finder", "Show in Finder"))
                        Button { open(e) } label: {
                            Image(systemName: "chevron.right.circle.fill").font(.title3)
                        }
                        .buttonStyle(.borderless)
                        .opacity(e.isDirectory ? 1 : 0)
                        .disabled(!e.isDirectory)
                        .help(tr("Mở thư mục này", "Open this folder"))
                        Button { toTrash = e } label: {
                            Image(systemName: "trash").foregroundStyle(.red)
                        }
                        .buttonStyle(.borderless)
                        .help(tr("Chuyển vào Thùng rác…", "Move to Trash…"))
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { open(e) }
                    .contextMenu {
                        if e.isDirectory { Button(tr("Mở", "Open")) { open(e) } }
                        Button(tr("Hiện trong Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([e.url]) }
                        Divider()
                        Button(tr("Chuyển vào Thùng rác…", "Move to Trash…"), role: .destructive) { toTrash = e }
                    }
                }
                .overlay {
                    if entries.isEmpty {
                        Text(tr("Thư mục trống hoặc không có quyền đọc", "Folder is empty or cannot be read")).foregroundStyle(.secondary)
                    }
                }
                Divider()
                Text(tr("Bấm › hoặc nhấp đúp để mở thư mục · 🔍 hiện trong Finder · Chuột phải để thêm tùy chọn · Tổng: \(total.human)", "Click › or double-click to open a folder · 🔍 shows it in Finder · Right-click for more options · Total: \(total.human)"))
                    .font(.caption).foregroundStyle(.secondary).padding(8)
            }
        }
        .navigationTitle(tr("Khám phá dung lượng", "Explore storage"))
        .onAppear {
            if let u = store.exploreRequest {
                store.exploreRequest = nil
                let home = FileManager.default.homeDirectoryForCurrentUser
                path = u == home ? [home] : [home, u]
                forward = []
                load()
            } else if entries.isEmpty { load() }
            // Vuốt trên touchpad (cử chỉ "vuốt giữa các trang"): giống Safari, vuốt để lùi / tiến.
            swipeMonitor = NSEvent.addLocalMonitorForEvents(matching: .swipe) { event in
                if event.deltaX > 0 { goBack(); return nil }
                if event.deltaX < 0 { goForward(); return nil }
                return event
            }
        }
        .onDisappear {
            if let m = swipeMonitor { NSEvent.removeMonitor(m) }
            swipeMonitor = nil
        }
        .confirmationDialog(tr("Chuyển “\(toTrash?.name ?? "")” vào Thùng rác?", "Move “\(toTrash?.name ?? "")” to the Trash?"),
                            isPresented: Binding(get: { toTrash != nil }, set: { if !$0 { toTrash = nil } })) {
            Button(tr("Chuyển vào Thùng rác", "Move to Trash"), role: .destructive) {
                if let e = toTrash {
                    entries.removeAll { $0.url == e.url }
                    cache = [:]
                    Task.detached(priority: .userInitiated) { _ = Engine.trash([e.url]) }
                }
                toTrash = nil
            }
            Button(tr("Hủy", "Cancel"), role: .cancel) { toTrash = nil }
        } message: {
            Text(tr("\(toTrash?.bytes.human ?? "") · \(toTrash?.url.path ?? "")\n\nHãy chắc chắn đây không phải dữ liệu cần thiết.", "\(toTrash?.bytes.human ?? "") · \(toTrash?.url.path ?? "")\n\nMake sure this is not data you need."))
        }
    }

    private func goBack() {
        guard path.count > 1 else { return }
        forward.append(path.removeLast())
        load()
    }

    private func goForward() {
        guard let u = forward.popLast() else { return }
        path.append(u)
        load()
    }

    private func open(_ e: Entry) {
        guard e.isDirectory else { return }
        forward = []
        path.append(e.url)
        load()
    }

    private func load() {
        let url = current
        if let c = cache[url] { entries = c; loading = false; return }
        loading = true
        Task.detached(priority: .userInitiated) {
            let result = Engine.children(of: url)
            await MainActor.run {
                cache[url] = result
                if current == url { entries = result; loading = false }
            }
        }
    }
}

// MARK: - App đã gỡ

struct LeftoversView: View {
    @EnvironmentObject var store: Store
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            Text(LocalizedStringKey(tr("Dữ liệu trong ~/Library của các app **không còn cài trên máy**. Mục \"Theo mã app\" khớp chính xác mã định danh của app; mục \"Theo tên thư mục\" chỉ đoán theo tên, nên xem kỹ trước khi xóa.", "Data in ~/Library from apps that are **no longer installed**. \"By app ID\" items match the app's identifier exactly; \"By folder name\" items are guessed from the name, so check them before removing.")))
                .font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            Divider()

            if store.leftoversScanning && store.leftovers.isEmpty {
                Spacer()
                ProgressView(tr("Đang đối chiếu với danh sách app đã cài…", "Comparing with installed apps…"))
                Spacer()
            } else {
                List {
                    ForEach(store.visibleLeftovers) { g in
                        LeftoverRow(group: g)
                    }
                }
                .listStyle(.inset)
                .overlay {
                    if store.leftoversScanned && store.visibleLeftovers.isEmpty {
                        Text(tr("Không tìm thấy dữ liệu sót lại", "No leftover data found")).foregroundStyle(.secondary)
                    }
                }
            }

            Divider()
            HStack(spacing: 8) {
                Button(tr("Chọn tất cả", "Select all")) {
                    store.selectedLeftovers = Set(store.visibleLeftovers.filter { !$0.recentlyUsed }.map(\.key))
                }
                .help(tr("Chọn mọi app đã gỡ, trừ các app mới dùng trong 90 ngày qua", "Select every uninstalled app except those used in the last 90 days"))
                Button(tr("Bỏ chọn", "Select none")) { store.selectedLeftovers = [] }
                Toggle(tr("Hiện cả mục nhỏ hơn 1 MB", "Also show items under 1 MB"), isOn: $store.showSmallLeftovers)
                    .toggleStyle(.checkbox)
                Spacer()
            }
            .controlSize(.small)
            .padding(.horizontal, 12).padding(.top, 10)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Đã chọn: \(store.selectedLeftoverBytes.human)", "Selected: \(store.selectedLeftoverBytes.human)"))
                        .font(.headline).monospacedDigit()
                    Text(tr("\(store.visibleLeftovers.count) app đã gỡ, tổng \(store.visibleLeftovers.reduce(Int64(0)) { $0 + $1.bytes }.human)", "\(store.visibleLeftovers.count) uninstalled apps, \(store.visibleLeftovers.reduce(Int64(0)) { $0 + $1.bytes }.human) total"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if store.leftoversScanning || store.cleaning { ProgressView().controlSize(.small) }
                Button(tr("Quét lại", "Rescan")) { store.scanLeftovers() }
                    .disabled(store.leftoversScanning || store.cleaning)
                Button(tr("Chuyển vào Thùng rác", "Move to Trash")) { confirm = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.selectedLeftoverBytes == 0 || store.leftoversScanning || store.cleaning)
            }
            .padding(12)
        }
        .navigationTitle(tr("App đã gỡ", "Uninstalled apps"))
        .onAppear { if !store.leftoversScanned { store.scanLeftovers() } }
        .confirmationDialog(tr("Chuyển \(store.selectedLeftoverBytes.human) vào Thùng rác?", "Move \(store.selectedLeftoverBytes.human) to the Trash?"), isPresented: $confirm) {
            Button(tr("Chuyển vào Thùng rác", "Move to Trash"), role: .destructive) { store.cleanLeftovers() }
            Button(tr("Hủy", "Cancel"), role: .cancel) {}
        } message: {
            Text(store.visibleLeftovers.filter { store.selectedLeftovers.contains($0.key) }
                    .map { "• \($0.displayName)" + ($0.recentlyUsed ? tr(" ⚠️ mới dùng gần đây", " ⚠️ recently used") : "") }.joined(separator: "\n")
                 + tr("\n\nBạn vẫn khôi phục được từ Thùng rác cho tới khi dọn sạch nó.", "\n\nYou can restore items from the Trash until you empty it."))
        }
    }
}

struct LeftoverRow: View {
    @EnvironmentObject var store: Store
    let group: LeftoverGroup
    @State private var expanded = false

    private var home: String { FileManager.default.homeDirectoryForCurrentUser.path }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 10) {
                Toggle("", isOn: Binding(
                    get: { store.selectedLeftovers.contains(group.key) },
                    set: { on in
                        if on { store.selectedLeftovers.insert(group.key) } else { store.selectedLeftovers.remove(group.key) }
                    }
                ))
                .labelsHidden()

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(group.displayName).font(.body.weight(.medium))
                        Text(group.matchedByBundleID ? tr("Theo mã app", "By app ID") : tr("Theo tên thư mục", "By folder name"))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background((group.matchedByBundleID ? Color.blue : Color.orange).opacity(0.15), in: Capsule())
                            .foregroundStyle(group.matchedByBundleID ? Color.blue : Color.orange)
                        if group.needsAdmin {
                            Label(tr("Cần quyền quản trị", "Administrator permission needed"), systemImage: "lock.fill")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.gray.opacity(0.15), in: Capsule())
                                .foregroundStyle(.secondary)
                                .help(tr("Một số file do bộ cài tạo bằng tài khoản root. Khi xóa, macOS sẽ hỏi mật khẩu máy.", "Some files were created by the installer as root. macOS will ask for your Mac password when removing them."))
                        }
                    }
                    if group.recentlyUsed {
                        Label(tr("Mới dùng gần đây. App có thể vẫn đang được dùng (chạy từ file .dmg, ổ ngoài…). Xóa sẽ mất cài đặt của app.", "Recently used. The app may still be in use (run from a .dmg file, an external drive…). Removing this loses the app's settings."),
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 12) {
                        Button {
                            expanded.toggle()
                        } label: {
                            Label(tr("\(group.items.count) vị trí", "\(group.items.count) locations"), systemImage: expanded ? "chevron.down" : "chevron.right")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        if let d = group.lastModified {
                            Text(tr("Dùng lần cuối: \(d.formatted(.dateTime.day().month().year()))", "Last used: \(d.formatted(.dateTime.day().month().year()))"))
                                .font(.caption).foregroundStyle(group.recentlyUsed ? .red : .secondary)
                        }
                    }
                }
                Spacer()
                Text(group.bytes.human).font(.body.monospacedDigit().weight(.semibold))
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting(group.items)
                } label: { Image(systemName: "folder") }
                .buttonStyle(.borderless)
                .help(tr("Hiện trong Finder", "Show in Finder"))
            }
            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(group.items, id: \.self) { u in
                        Text(u.path.replacingOccurrences(of: home, with: "~"))
                            .font(.caption.monospaced()).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                .padding(.leading, 34)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - File lớn

struct BigFilesView: View {
    @EnvironmentObject var store: Store
    @State private var confirm = false

    private static let sizeChoices: [Int64] = [100_000_000, 500_000_000, 1_000_000_000, 5_000_000_000]
    private static let ageChoices: [Int] = [0, 180, 365, 730]

    private var home: String { FileManager.default.homeDirectoryForCurrentUser.path }

    private static let dateFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd/MM/yyyy"
        return f
    }()

    private func ageLabel(_ d: Int) -> String {
        switch d {
        case 0: return tr("Mọi lúc", "Any time")
        case 180: return tr("Chưa mở 6 tháng", "Not opened in 6 months")
        case 365: return tr("Chưa mở 1 năm", "Not opened in 1 year")
        default: return tr("Chưa mở 2 năm", "Not opened in 2 years")
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker(tr("Lớn hơn", "Larger than"), selection: $store.bigMinBytes) {
                    ForEach(Self.sizeChoices, id: \.self) { Text($0.human).tag($0) }
                }
                .fixedSize()
                Picker(tr("Loại", "Type"), selection: $store.bigKind) {
                    ForEach(FileKind.allCases) { k in Label(k.label, systemImage: k.symbol).tag(k) }
                }
                .fixedSize()
                Picker(tr("Lần mở cuối", "Last opened"), selection: $store.bigUnusedDays) {
                    ForEach(Self.ageChoices, id: \.self) { Text(ageLabel($0)).tag($0) }
                }
                .fixedSize()
                Spacer()
            }
            .padding(12)
            Divider()

            if store.bigScanning && store.bigFiles.isEmpty {
                Spacer()
                ProgressView(tr("Đang tìm file lớn trong thư mục nhà…", "Searching your home folder for large files…"))
                Spacer()
            } else {
                List(store.visibleBigFiles) { f in
                    BigFileRow(file: f, home: home, dateText: f.lastUsed.map { Self.dateFormat.string(from: $0) })
                }
                .listStyle(.inset)
                .overlay {
                    if store.bigScanned && store.visibleBigFiles.isEmpty {
                        Text(tr("Không có file nào khớp bộ lọc", "No files match the filters")).foregroundStyle(.secondary)
                    }
                }
            }

            Divider()
            HStack(spacing: 8) {
                Button(tr("Chọn tất cả", "Select all")) {
                    store.bigSelected.formUnion(store.visibleBigFiles.map(\.url))
                }
                Button(tr("Bỏ chọn", "Select none")) { store.bigSelected = [] }
                Spacer()
                Label(tr("Quét những gì?", "What is scanned?"), systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
                    .help(tr("Quét toàn bộ thư mục nhà, trừ ~/Library (đã có tab Dọn dẹp) và Thùng rác. Ngày là lần mở cuối theo Spotlight, nếu không có thì là ngày sửa.",
                             "Your whole home folder except ~/Library (see Clean up) and the Trash. Dates are the last opened date from Spotlight, or the modified date."))
            }
            .controlSize(.small)
            .padding(.horizontal, 12).padding(.top, 10)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Đã chọn: \(store.selectedBigBytes.human)", "Selected: \(store.selectedBigBytes.human)"))
                        .font(.headline).monospacedDigit()
                    Text(tr("\(store.visibleBigFiles.count) file, tổng \(store.visibleBigFiles.reduce(Int64(0)) { $0 + $1.bytes }.human)",
                            "\(store.visibleBigFiles.count) files, \(store.visibleBigFiles.reduce(Int64(0)) { $0 + $1.bytes }.human) total"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if store.bigScanning || store.cleaning { ProgressView().controlSize(.small) }
                Button(tr("Quét lại", "Rescan")) { store.scanBigFiles() }
                    .disabled(store.bigScanning || store.cleaning)
                Button(tr("Chuyển vào Thùng rác", "Move to Trash")) { confirm = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.selectedBigBytes == 0 || store.bigScanning || store.cleaning)
            }
            .padding(12)
        }
        .navigationTitle(tr("File lớn", "Large files"))
        .onAppear { if !store.bigScanned { store.scanBigFiles() } }
        .confirmationDialog(tr("Chuyển \(store.selectedBigBytes.human) vào Thùng rác?", "Move \(store.selectedBigBytes.human) to the Trash?"),
                            isPresented: $confirm) {
            Button(tr("Chuyển vào Thùng rác", "Move to Trash"), role: .destructive) { store.trashBigFiles() }
            Button(tr("Hủy", "Cancel"), role: .cancel) {}
        } message: {
            let chosen = store.visibleBigFiles.filter { store.bigSelected.contains($0.url) }
            Text(chosen.prefix(12).map { "• \($0.url.lastPathComponent) (\($0.bytes.human))" }.joined(separator: "\n")
                 + (chosen.count > 12 ? tr("\n… và \(chosen.count - 12) file khác", "\n… and \(chosen.count - 12) more") : "")
                 + tr("\n\nĐây có thể là dữ liệu cá nhân. Bạn vẫn khôi phục được từ Thùng rác cho tới khi dọn sạch nó.",
                      "\n\nThese may be personal files. You can restore them from the Trash until you empty it."))
        }
    }
}

struct BigFileRow: View {
    @EnvironmentObject var store: Store
    let file: BigFile
    let home: String
    let dateText: String?

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { store.bigSelected.contains(file.url) },
                set: { on in
                    if on { store.bigSelected.insert(file.url) } else { store.bigSelected.remove(file.url) }
                }
            ))
            .labelsHidden()
            Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                .resizable().frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(file.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    if file.isPackage {
                        Text(tr("Thư viện / dự án", "Library / project"))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Color.orange.opacity(0.15), in: Capsule())
                            .foregroundStyle(.orange)
                            .help(tr("Gói chứa nhiều file, ví dụ thư viện Ảnh hoặc dự án video. Xóa là mất toàn bộ bên trong.",
                                     "A package holding many files, such as a Photos library or a video project. Removing it removes everything inside."))
                    }
                }
                Text(file.url.deletingLastPathComponent().path.replacingOccurrences(of: home, with: "~"))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            Spacer()
            Label(file.kind.label, systemImage: file.kind.symbol)
                .font(.caption).foregroundStyle(.secondary)
                .frame(width: 130, alignment: .leading)
            Text(dateText ?? "—").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                .frame(width: 72, alignment: .trailing)
                .help(tr("Lần mở cuối", "Last opened"))
            Text(file.bytes.human).font(.body.monospacedDigit().weight(.semibold))
                .frame(width: 80, alignment: .trailing)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([file.url])
            } label: { Image(systemName: "magnifyingglass") }
            .buttonStyle(.borderless)
            .help(tr("Hiện trong Finder", "Show in Finder"))
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Gỡ app

struct UninstallView: View {
    @EnvironmentObject var store: Store
    @State private var search = ""
    @State private var confirm = false

    private var home: String { FileManager.default.homeDirectoryForCurrentUser.path }

    private var filtered: [InstalledApp] {
        search.isEmpty ? store.apps : store.apps.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                TextField(tr("Tìm app", "Search apps"), text: $search)
                    .textFieldStyle(.roundedBorder)
                    .padding(8)
                List(filtered, selection: $store.selectedAppID) { app in
                    HStack(spacing: 8) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                            .resizable().frame(width: 24, height: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.name).lineLimit(1)
                            Text(app.bytes.human).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .tag(app.url)
                }
                .overlay { if store.appsLoading && store.apps.isEmpty { ProgressView() } }
            }
            .frame(width: 250)
            Divider()
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(tr("Gỡ app", "Uninstall apps"))
        .onAppear { if !store.appsLoaded { store.loadApps() } }
        .confirmationDialog(tr("Gỡ \(store.selectedApp?.name ?? "")?", "Uninstall \(store.selectedApp?.name ?? "")?"),
                            isPresented: $confirm) {
            Button(tr("Gỡ và chuyển vào Thùng rác", "Uninstall and move to Trash"), role: .destructive) { store.uninstallSelected() }
            Button(tr("Hủy", "Cancel"), role: .cancel) {}
        } message: {
            Text(tr("App và \(store.appData.filter { !store.appDataExcluded.contains($0.url) }.count) vị trí dữ liệu (\(store.uninstallBytes.human)) sẽ được chuyển vào Thùng rác. Cài đặt và dữ liệu của app sẽ mất nếu bạn dọn sạch Thùng rác.",
                    "The app and \(store.appData.filter { !store.appDataExcluded.contains($0.url) }.count) data locations (\(store.uninstallBytes.human)) will be moved to the Trash. The app's settings and data are lost once you empty the Trash."))
        }
    }

    @ViewBuilder private var detail: some View {
        if let app = store.selectedApp {
            let running = store.runningInstances(of: app)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                        .resizable().frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name).font(.title2.weight(.semibold))
                        Text([app.version.map { tr("Phiên bản \($0)", "Version \($0)") },
                              app.lastUsed.map { tr("Mở lần cuối \($0.formatted(.dateTime.day().month().year()))",
                                                    "Last opened \($0.formatted(.dateTime.day().month().year()))") }]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                        Text(app.bundleID ?? "").font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(16)
                if !running.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(tr("\(app.name) đang mở, cần thoát trước khi gỡ.", "\(app.name) is open. Quit it before uninstalling."))
                            .font(.callout)
                        Button(tr("Thoát \(app.name)", "Quit \(app.name)")) {
                            running.forEach { $0.terminate() }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { store.objectWillChange.send() }
                        }
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 8)
                }
                Divider()
                List {
                    Section(tr("Ứng dụng", "Application")) {
                        dataRow(url: app.url, bytes: app.bytes, guessed: false, toggle: nil)
                    }
                    Section(tr("Dữ liệu trong ~/Library", "Data in ~/Library")) {
                        if store.appDataLoading {
                            ProgressView().controlSize(.small)
                        } else if store.appData.isEmpty {
                            Text(tr("Không tìm thấy dữ liệu riêng của app này", "No data found for this app"))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(store.appData) { item in
                            dataRow(url: item.url, bytes: item.bytes, guessed: item.guessed, toggle: Binding(
                                get: { !store.appDataExcluded.contains(item.url) },
                                set: { on in
                                    if on { store.appDataExcluded.remove(item.url) } else { store.appDataExcluded.insert(item.url) }
                                }))
                        }
                    }
                }
                .listStyle(.inset)
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Sẽ gỡ: \(store.uninstallBytes.human)", "To remove: \(store.uninstallBytes.human)"))
                            .font(.headline).monospacedDigit()
                        Text(tr("Mọi thứ được chuyển vào Thùng rác, vẫn khôi phục được.", "Everything goes to the Trash and can be restored."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if store.cleaning { ProgressView().controlSize(.small) }
                    Button(tr("Gỡ app", "Uninstall")) { confirm = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(!running.isEmpty || store.cleaning || store.appDataLoading)
                }
                .padding(12)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "xmark.app").font(.system(size: 40)).foregroundStyle(.secondary)
                Text(tr("Chọn một app bên trái để xem app đó cùng mọi dữ liệu nó tạo ra.",
                        "Pick an app on the left to see it and all the data it created."))
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Text(tr("App của Apple đi kèm macOS không được liệt kê.", "Apple apps that come with macOS are not listed."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(30)
        }
    }

    private func dataRow(url: URL, bytes: Int64, guessed: Bool, toggle: Binding<Bool>?) -> some View {
        HStack(spacing: 8) {
            if let toggle {
                Toggle("", isOn: toggle).labelsHidden()
            } else {
                Image(systemName: "checkmark.square.fill").foregroundStyle(.secondary)
                    .help(tr("Chính app, luôn được gỡ", "The app itself, always removed"))
            }
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 16, height: 16)
            Text(url.path.replacingOccurrences(of: home, with: "~"))
                .font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
            if guessed {
                Text(tr("Đoán theo tên", "Guessed by name")).font(.caption2.weight(.semibold))
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Color.orange.opacity(0.15), in: Capsule()).foregroundStyle(.orange)
                    .help(tr("Chỉ trùng chữ đầu của tên app, có thể là của app khác cùng hãng. Mặc định không chọn.",
                             "Only matches the first word of the app's name and may belong to another app from the same maker. Not selected by default."))
            }
            Spacer()
            Text(bytes.human).font(.caption.monospacedDigit())
            Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.borderless)
                .help(tr("Hiện trong Finder", "Show in Finder"))
        }
    }
}

// MARK: - File trùng lặp

struct DuplicatesView: View {
    @EnvironmentObject var store: Store
    @State private var confirm = false

    private var home: String { FileManager.default.homeDirectoryForCurrentUser.path }
    private static let sizeChoices: [Int64] = [100_000, 1_000_000, 10_000_000, 100_000_000]
    private static let dateFormat: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "dd/MM/yyyy"; return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker(tr("Chỉ xét file lớn hơn", "Only files larger than"), selection: $store.dupMinBytes) {
                    ForEach(Self.sizeChoices, id: \.self) { Text($0.human).tag($0) }
                }
                .fixedSize()
                .disabled(store.dupScanning)
                Button(store.dupScanned ? tr("Quét lại", "Rescan") : tr("Bắt đầu quét", "Start scan")) { store.scanDups() }
                    .disabled(store.dupScanning || store.cleaning)
                if store.dupScanning {
                    ProgressView().controlSize(.small)
                    Text(store.dupProgress).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
            }
            .padding(12)
            Divider()

            if !store.dupScanned && !store.dupScanning {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "doc.on.doc").font(.system(size: 40)).foregroundStyle(.secondary)
                    Text(tr("Tìm file có nội dung giống hệt nhau trong thư mục nhà (so từng byte, không chỉ so tên).",
                            "Find files with identical contents in your home folder (compared byte by byte, not by name)."))
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Text(tr("Bỏ qua ~/Library, Thùng rác, file ẩn, bên trong thư viện Ảnh và thư mục dự án CapCut (xóa sẽ hỏng dự án). Có thể mất vài phút.",
                            "Skips ~/Library, the Trash, hidden files, the inside of Photos libraries and CapCut project folders (removing would break the project). May take a few minutes."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(30)
                Spacer()
            } else if store.dupScanning && store.dups.isEmpty {
                Spacer()
                ProgressView(tr("Đang tìm file trùng…", "Looking for duplicates…"))
                Spacer()
            } else {
                List {
                    ForEach(store.dups) { g in
                        Section {
                            ForEach(Array(g.files.enumerated()), id: \.element) { i, url in
                                dupRow(url: url, date: g.created[i], group: g, isOldest: i == 0)
                            }
                        } header: {
                            HStack {
                                Text(tr("\(g.files.count) bản × \(g.size.human)", "\(g.files.count) copies × \(g.size.human)"))
                                Spacer()
                                Text(tr("thừa \(g.wasted.human)", "\(g.wasted.human) wasted")).monospacedDigit()
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .overlay {
                    if store.dupScanned && store.dups.isEmpty {
                        Text(tr("Không tìm thấy file trùng lặp", "No duplicates found")).foregroundStyle(.secondary)
                    }
                }
            }

            Divider()
            HStack(spacing: 8) {
                Button(tr("Chọn bản thừa (giữ bản cũ nhất)", "Select extras (keep the oldest)")) { store.autoSelectDups() }
                    .help(tr("Mỗi nhóm giữ lại bản được tạo sớm nhất, chọn các bản còn lại", "Keeps the earliest-created copy in each group and selects the rest"))
                Button(tr("Bỏ chọn", "Select none")) { store.dupSelected = [] }
                Spacer()
            }
            .controlSize(.small)
            .disabled(store.dups.isEmpty)
            .padding(.horizontal, 12).padding(.top, 10)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Đã chọn: \(store.dupSelectedBytes.human)", "Selected: \(store.dupSelectedBytes.human)"))
                        .font(.headline).monospacedDigit()
                    Text(tr("\(store.dups.count) nhóm trùng, có thể lấy lại \(store.dupWasted.human)",
                            "\(store.dups.count) duplicate groups, \(store.dupWasted.human) can be freed"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if store.cleaning { ProgressView().controlSize(.small) }
                Button(tr("Chuyển vào Thùng rác", "Move to Trash")) { confirm = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.dupSelectedBytes == 0 || store.dupScanning || store.cleaning)
            }
            .padding(12)
        }
        .navigationTitle(tr("File trùng lặp", "Duplicates"))
        .confirmationDialog(tr("Chuyển \(store.dupSelectedBytes.human) bản trùng vào Thùng rác?", "Move \(store.dupSelectedBytes.human) of duplicates to the Trash?"),
                            isPresented: $confirm) {
            Button(tr("Chuyển vào Thùng rác", "Move to Trash"), role: .destructive) { store.trashDups() }
            Button(tr("Hủy", "Cancel"), role: .cancel) {}
        } message: {
            Text(tr("Mỗi nhóm luôn còn lại ít nhất một bản. Bạn vẫn khôi phục được từ Thùng rác cho tới khi dọn sạch nó.",
                    "At least one copy in each group is always kept. You can restore files from the Trash until you empty it."))
        }
    }

    private func dupRow(url: URL, date: Date?, group: DupGroup, isOldest: Bool) -> some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { store.dupSelected.contains(url) },
                set: { on in
                    if on { if store.canSelectDup(url, in: group) { store.dupSelected.insert(url) } }
                    else { store.dupSelected.remove(url) }
                }
            ))
            .labelsHidden()
            .disabled(!store.canSelectDup(url, in: group))
            .help(store.canSelectDup(url, in: group) ? "" : tr("Đây là bản cuối cùng, không thể chọn", "This is the last copy and cannot be selected"))
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    if isOldest {
                        Text(tr("Cũ nhất", "Oldest")).font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.green.opacity(0.15), in: Capsule()).foregroundStyle(.green)
                    }
                }
                Text(url.deletingLastPathComponent().path.replacingOccurrences(of: home, with: "~"))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            Spacer()
            Text(date.map { Self.dateFormat.string(from: $0) } ?? "—")
                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.borderless)
                .help(tr("Hiện trong Finder", "Show in Finder"))
        }
    }
}

/// Phóng to cửa sổ một lần nếu nó còn nhỏ hơn kích thước mặc định mới
/// (macOS nhớ kích thước cũ, nên `defaultSize` không áp dụng cho người đã dùng bản trước).
struct WindowSizer: NSViewRepresentable {
    static let key = "didApplyLargeWindow.v2"

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard !UserDefaults.standard.bool(forKey: Self.key),
                  let w = v.window, let screen = w.screen ?? NSScreen.main else { return }
            UserDefaults.standard.set(true, forKey: Self.key)
            let vis = screen.visibleFrame
            let target = NSSize(width: min(1120, vis.width), height: min(780, vis.height))
            guard w.frame.width < target.width || w.frame.height < target.height else { return }
            var f = w.frame
            f.size = NSSize(width: max(f.width, target.width), height: max(f.height, target.height))
            f.origin.x = vis.midX - f.width / 2
            f.origin.y = vis.midY - f.height / 2
            w.setFrame(f, display: true, animate: true)
        }
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
