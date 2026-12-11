import CryptoKit
import Foundation

/// Một nhóm file có nội dung giống hệt nhau.
struct DupGroup: Identifiable {
    let id: String              // mã băm nội dung
    let size: Int64             // dung lượng mỗi file
    let files: [URL]            // sắp theo ngày tạo, cũ nhất trước
    let created: [Date?]
    /// Dung lượng lấy lại được nếu chỉ giữ một bản.
    var wasted: Int64 { size * Int64(files.count - 1) }
}

enum Duplicates {
    /// Tìm file trùng nội dung trong thư mục nhà (bỏ qua ~/Library, Thùng rác, file ẩn, bên trong gói).
    /// So theo dung lượng → 64 KB đầu → toàn bộ nội dung (SHA-256), nên không báo nhầm file chỉ giống tên.
    static func scan(minBytes: Int64, progress: @escaping @Sendable (String) -> Void) -> [DupGroup] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let skip: Set<String> = [home.appendingPathComponent("Library").path,
                                 home.appendingPathComponent(".Trash").path]
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .fileResourceIdentifierKey]
        guard let e = fm.enumerator(at: home, includingPropertiesForKeys: keys,
                                    options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                    errorHandler: { _, _ in true }) else { return [] }

        // 1. Gom theo dung lượng
        var bySize: [Int64: [URL]] = [:]
        var seenInodes = Set<String>()     // bỏ hard link (cùng một file)
        var count = 0
        for case let u as URL in e {
            if skip.contains(u.path) { e.skipDescendants(); continue }
            guard let v = try? u.resourceValues(forKeys: Set(keys)) else { continue }
            // Dự án CapCut: mỗi dự án giữ bản riêng của âm thanh, video. Xóa "bản trùng" sẽ làm hỏng dự án.
            if v.isDirectory == true {
                if projectMarkers.contains(where: { fm.fileExists(atPath: u.appendingPathComponent($0).path) }) {
                    e.skipDescendants()
                }
                continue
            }
            guard v.isRegularFile == true, v.isSymbolicLink != true,
                  let size = v.fileSize, Int64(size) >= minBytes else { continue }
            if let rid = v.fileResourceIdentifier {
                let key = String(describing: rid)
                if !seenInodes.insert(key).inserted { continue }
            }
            bySize[Int64(size), default: []].append(u)
            count += 1
            if count % 500 == 0 { progress(tr("Đã xem \(count) file…", "Checked \(count) files…")) }
        }

        let candidates = bySize.filter { $0.value.count > 1 }
        let total = candidates.values.reduce(0) { $0 + $1.count }
        var done = 0
        var groups: [DupGroup] = []

        for (size, urls) in candidates {
            // 2. So 64 KB đầu
            var byHead: [Data: [URL]] = [:]
            for u in urls {
                if let h = hash(u, limit: 65_536) { byHead[h, default: []].append(u) }
                done += 1
                if done % 50 == 0 { progress(tr("Đang so nội dung \(done)/\(total)…", "Comparing contents \(done)/\(total)…")) }
            }
            // 3. So toàn bộ nội dung
            for (_, same) in byHead where same.count > 1 {
                var byFull: [Data: [URL]] = [:]
                for u in same {
                    let h = size <= 65_536 ? hash(u, limit: 65_536) : hash(u, limit: nil)
                    if let h { byFull[h, default: []].append(u) }
                }
                for (h, files) in byFull where files.count > 1 {
                    let dated = files.map { u -> (URL, Date?) in
                        (u, (try? u.resourceValues(forKeys: [.creationDateKey]))?.creationDate)
                    }.sorted { ($0.1 ?? .distantFuture) < ($1.1 ?? .distantFuture) }
                    groups.append(DupGroup(id: h.map { String(format: "%02x", $0) }.joined(),
                                           size: size, files: dated.map(\.0), created: dated.map(\.1)))
                }
            }
        }
        return groups.sorted { $0.wasted > $1.wasted }
    }

    /// File đánh dấu thư mục dự án dựng video (CapCut). Bên trong không xét trùng.
    static let projectMarkers = ["draft_meta_info.json", "draft_info.json"]

    /// SHA-256 của `limit` byte đầu (nil = cả file).
    private static func hash(_ url: URL, limit: Int?) -> Data? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        var remaining = limit ?? Int.max
        while remaining > 0 {
            let chunk = (try? h.read(upToCount: min(1 << 20, remaining))) ?? nil
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
            remaining -= chunk.count
        }
        return Data(hasher.finalize())
    }
}
