import AppKit
import SwiftUI

// MARK: - Bản đồ dung lượng (treemap)

struct TreemapTile: Identifiable {
    let id: String
    let label: String
    let bytes: Int64
    let url: URL?          // nil: ô không mở được (ví dụ "Hệ thống & app")
    let color: Color
}

enum Treemap {
    /// Thuật toán "squarified": chia hình chữ nhật thành các ô gần vuông, diện tích tỉ lệ với giá trị.
    /// `values` phải sắp giảm dần.
    static func layout(_ values: [Double], in rect: CGRect) -> [CGRect] {
        let total = values.reduce(0, +)
        guard total > 0, rect.width > 0, rect.height > 0 else { return values.map { _ in .zero } }
        let scale = Double(rect.width * rect.height) / total
        let areas = values.map { $0 * scale }
        var result: [CGRect] = []
        var r = rect
        var i = 0
        while i < areas.count {
            let side = Double(min(r.width, r.height))
            var row = [areas[i]]
            var j = i + 1
            while j < areas.count, worst(row + [areas[j]], side) <= worst(row, side) {
                row.append(areas[j]); j += 1
            }
            let sum = row.reduce(0, +)
            if r.width >= r.height {
                let w = CGFloat(sum / Double(r.height))
                var y = r.minY
                for a in row {
                    let h = CGFloat(a) / w
                    result.append(CGRect(x: r.minX, y: y, width: w, height: h)); y += h
                }
                r = CGRect(x: r.minX + w, y: r.minY, width: max(0, r.width - w), height: r.height)
            } else {
                let h = CGFloat(sum / Double(r.width))
                var x = r.minX
                for a in row {
                    let w = CGFloat(a) / h
                    result.append(CGRect(x: x, y: r.minY, width: w, height: h)); x += w
                }
                r = CGRect(x: r.minX, y: r.minY + h, width: r.width, height: max(0, r.height - h))
            }
            i = j
        }
        return result
    }

    private static func worst(_ row: [Double], _ side: Double) -> Double {
        let s = row.reduce(0, +)
        guard let mx = row.max(), let mn = row.min(), s > 0, mn > 0 else { return .infinity }
        return max(side * side * mx / (s * s), s * s / (side * side * mn))
    }
}

struct TreemapView: View {
    let tiles: [TreemapTile]
    var onTap: (TreemapTile) -> Void

    var body: some View {
        GeometryReader { g in
            let rects = Treemap.layout(tiles.map { Double($0.bytes) }, in: CGRect(origin: .zero, size: g.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(tiles.enumerated()), id: \.element.id) { i, t in
                    let r = rects[i].insetBy(dx: 2, dy: 2)
                    if r.width > 1, r.height > 1 {
                        Button { onTap(t) } label: {
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 7).fill(t.color.gradient)
                            if r.width > 54, r.height > 30 {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(t.label).font(.callout.weight(.semibold)).lineLimit(1)
                                    Text(t.bytes.human).font(.caption).monospacedDigit().opacity(0.85)
                                }
                                .foregroundStyle(.white)
                                .padding(6)
                            }
                        }
                        .frame(width: r.width, height: r.height)
                        .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(t.label), \(t.bytes.human)")
                        .offset(x: r.minX, y: r.minY)
                        .help("\(t.label): \(t.bytes.human)")
                    }
                }
            }
        }
    }
}

// MARK: - Tab Tổng quan

struct OverviewView: View {
    @EnvironmentObject var store: Store
    @Binding var tab: Tab

    private static let palette: [Color] = [
        Color(red: 0.35, green: 0.78, blue: 0.98), Color(red: 0.69, green: 0.32, blue: 0.87),
        Color(red: 1.00, green: 0.62, blue: 0.04), Color(red: 0.19, green: 0.69, blue: 0.62),
        Color(red: 0.31, green: 0.48, blue: 1.00), Color(red: 0.95, green: 0.38, blue: 0.50),
        Color(red: 0.45, green: 0.72, blue: 0.30), Color(red: 0.55, green: 0.45, blue: 0.95),
    ]

    private var tiles: [TreemapTile] {
        let used = max(store.volume.total - store.volume.free, 0)
        let entries = store.homeEntries.filter { $0.bytes > 0 }
        let homeTotal = entries.reduce(Int64(0)) { $0 + $1.bytes }
        let minShown = max(used / 100, 1)
        var tiles: [TreemapTile] = []
        var rest: Int64 = 0
        for (i, e) in entries.enumerated() {
            if i < 9, e.bytes >= minShown {
                let label = e.name == ".Trash" ? tr("Thùng rác", "Trash") : e.name
                tiles.append(TreemapTile(id: e.url.path, label: label, bytes: e.bytes,
                                         url: e.isDirectory ? e.url : nil,
                                         color: Self.palette[tiles.count % Self.palette.count]))
            } else {
                rest += e.bytes
            }
        }
        if rest > 0 {
            tiles.append(TreemapTile(id: "rest", label: tr("Khác trong thư mục nhà", "Other in home folder"),
                                     bytes: rest, url: FileManager.default.homeDirectoryForCurrentUser,
                                     color: .gray.opacity(0.7)))
        }
        let system = used - homeTotal
        if system > 0 {
            tiles.append(TreemapTile(id: "system", label: tr("macOS, app & dữ liệu hệ thống", "macOS, apps & system data"),
                                     bytes: system, url: nil, color: .gray.opacity(0.45)))
        }
        return tiles.sorted { $0.bytes > $1.bytes }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if store.diskLow {
                    Label(tr("Ổ đĩa sắp đầy: chỉ còn \(store.volume.free.human) trống", "Disk almost full: only \(store.volume.free.human) free"),
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.orange.opacity(0.18), in: Capsule())
                        .foregroundStyle(.orange)
                }

                HStack(alignment: .top, spacing: 10) {
                    card { quickClean }
                    card { diskCard }
                }
                .fixedSize(horizontal: false, vertical: true)

                card {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(tr("Bản đồ dung lượng", "Storage map")).font(.headline)
                            Spacer()
                            Text(tr("Bấm một ô để xem chi tiết", "Click a tile to look inside"))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        if store.homeEntries.isEmpty {
                            HStack { Spacer(); ProgressView(tr("Đang đo thư mục nhà…", "Measuring your home folder…")); Spacer() }
                                .frame(height: 180)
                        } else {
                            TreemapView(tiles: tiles) { t in
                                guard let u = t.url else { return }
                                store.exploreRequest = u
                                tab = .explore
                            }
                            .frame(height: 180)
                        }
                    }
                }

                HStack(alignment: .top, spacing: 10) {
                    card { junkList }
                    card { reviewList }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
        }
        .navigationTitle(tr("Tổng quan", "Overview"))
    }

    // MARK: Các thẻ

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.15)))
    }

    private var quickClean: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(tr("Dọn nhanh", "Quick clean"), systemImage: "sparkles").font(.headline)
            if store.isScanning && store.totalFound == 0 {
                ProgressView().controlSize(.small)
            } else {
                Text(store.totalFound.human)
                    .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                Text(tr("có thể dọn: \(store.safeFound.human) an toàn, \(store.reviewFound.human) cần xem lại",
                        "can be cleaned: \(store.safeFound.human) safe, \(store.reviewFound.human) to review"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            Button { tab = .clean } label: {
                Label(tr("Xem và dọn", "Review and clean"), systemImage: "arrow.right")
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var diskCard: some View {
        let total = store.volume.total
        let free = store.volume.free
        let used = max(total - free, 0)
        return VStack(alignment: .leading, spacing: 6) {
            Label("Macintosh HD", systemImage: "internaldrive").font(.headline)
            Text(free.human)
                .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(store.diskLow ? .orange : .primary)
            Text(tr("còn trống trên \(total.human)", "free of \(total.human)"))
                .font(.callout).foregroundStyle(.secondary)
            Spacer(minLength: 2)
            ProgressView(value: Double(used), total: Double(max(total, 1)))
                .tint(store.diskLow ? .orange : .accentColor)
            Text(tr("Đã dùng \(used.human) (\(Int(Double(used) / Double(max(total, 1)) * 100))%)",
                    "\(used.human) used (\(Int(Double(used) / Double(max(total, 1)) * 100))%)"))
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var junkList: some View {
        let top = store.rules.filter { $0.safety == .safe }
            .map { ($0, store.states[$0.id]?.scan?.bytes ?? 0) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
            .prefix(5)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tr("Rác và cache", "Junk and caches")).font(.headline)
                Spacer()
                Text(store.safeFound.human).font(.headline).monospacedDigit()
            }
            Text(tr("App tự tạo lại, xóa an toàn", "Apps rebuild these; safe to remove"))
                .font(.subheadline).foregroundStyle(.secondary)
            ForEach(Array(top), id: \.0.id) { rule, bytes in
                row(icon: "shippingbox", title: rule.title, subtitle: rule.group, bytes: bytes,
                    fraction: Double(bytes) / Double(max(store.safeFound, 1))) { tab = .clean }
            }
        }
    }

    private var reviewList: some View {
        var items: [(String, String, String?, Int64, Tab)] = []
        if let t = store.trashBytes, t > 0 { items.append(("trash", tr("Thùng rác", "Trash"), nil, t, .clean)) }
        if store.bigScanned { items.append(("doc.text.magnifyingglass", tr("File lớn", "Large files"), tr("trên \(store.bigMinBytes.human)", "over \(store.bigMinBytes.human)"), store.bigTotal, .bigFiles)) }
        if store.leftoversScanned { items.append(("shippingbox", tr("Dữ liệu app đã gỡ", "Uninstalled app data"), nil, store.leftoverTotal, .leftovers)) }
        if store.dupScanned { items.append(("doc.on.doc", tr("Bản trùng lặp", "Duplicates"), nil, store.dupWasted, .duplicates)) }
        for r in store.rules where r.safety == .review {
            let b = store.states[r.id]?.scan?.bytes ?? 0
            if b > 0 { items.append(("exclamationmark.circle", r.title, r.group, b, .clean)) }
        }
        let sorted = items.filter { $0.3 > 0 }.sorted { $0.3 > $1.3 }.prefix(5)
        let maxBytes = max(sorted.first?.3 ?? 1, 1)
        return VStack(alignment: .leading, spacing: 6) {
            Text(tr("Cần bạn xem lại", "Needs your review")).font(.headline)
            Text(tr("File của bạn hoặc dữ liệu có thể cần giữ", "Your files, or data you may want to keep"))
                .font(.subheadline).foregroundStyle(.secondary)
            if sorted.isEmpty {
                Text(tr("Chưa có gì", "Nothing yet")).font(.callout).foregroundStyle(.secondary)
            }
            ForEach(Array(sorted.enumerated()), id: \.offset) { _, it in
                row(icon: it.0, title: it.1, subtitle: it.2, bytes: it.3, fraction: Double(it.3) / Double(maxBytes)) {
                    if it.0 == "trash" { store.openTrash() } else { tab = it.4 }
                }
            }
        }
    }

    private func row(icon: String, title: String, subtitle: String?, bytes: Int64, fraction: Double,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).frame(width: 18).foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.medium)).lineLimit(1).truncationMode(.tail)
                    if let subtitle {
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Capsule().fill(Color.secondary.opacity(0.15))
                    .frame(width: 44, height: 5)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color.accentColor).frame(width: max(3, 44 * min(fraction, 1)), height: 5)
                    }
                Text(bytes.human).font(.body.weight(.medium)).monospacedDigit().frame(width: 76, alignment: .trailing)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
