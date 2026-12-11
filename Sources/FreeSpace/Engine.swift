import Foundation

/// Kết quả quét một công thức: các mục sẽ chuyển vào Thùng rác.
struct RuleScan {
    var items: [URL] = []
    var sizes: [Int64] = []        // dung lượng từng mục, cùng thứ tự với items
    var dates: [Date?] = []        // ngày sửa đổi từng mục
    var bytes: Int64 = 0
    var fileCount: Int = 0
}

/// Một mục trong tab Khám phá.
struct Entry: Identifiable, Hashable {
    var id: URL { url }
    let url: URL
    let name: String
    let isDirectory: Bool
    let bytes: Int64
}

enum Engine {
    private static let sizeKeys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
    private static let walkKeys: [URLResourceKey] = [
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey, .contentModificationDateKey,
    ]

    private static func allocated(_ url: URL) -> Int64 {
        guard let v = try? url.resourceValues(forKeys: sizeKeys) else { return 0 }
        return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
    }

    /// Dung lượng thực chiếm trên ổ của một file hoặc cả cây thư mục. Không đi theo symlink.
    static func size(of url: URL) -> Int64 {
        let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        if v?.isSymbolicLink == true { return 0 }
        guard v?.isDirectory == true else { return allocated(url) }
        guard let e = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: walkKeys, options: [],
            errorHandler: { _, _ in true }
        ) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e { total += allocated(f) }
        return total
    }

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Quét một công thức để biết sẽ dọn những gì và được bao nhiêu.
    static func scan(_ rule: CleanRule) -> RuleScan {
        var result = RuleScan()
        let root = rule.url
        guard exists(root) else { return result }

        switch rule.mode {
        case .contents(let excluding):
            let children = (try? FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil, options: [])) ?? []
            let targets = children.filter { !excluding.contains($0.lastPathComponent) && $0.lastPathComponent != ".DS_Store" }
            let sizes = parallelSizes(targets)
            result.items = targets
            result.sizes = sizes
            result.dates = targets.map { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
            result.bytes = sizes.reduce(0, +)
            result.fileCount = targets.count

        case .olderThan(let days, let pathContains):
            let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
            guard let e = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: walkKeys, options: [.skipsHiddenFiles],
                errorHandler: { _, _ in true }
            ) else { return result }
            for case let f as URL in e {
                guard let v = try? f.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
                      v.isRegularFile == true,
                      let m = v.contentModificationDate, m < cutoff
                else { continue }
                if let p = pathContains, !f.path.contains(p) { continue }
                let s = allocated(f)
                result.items.append(f)
                result.sizes.append(s)
                result.dates.append(m)
                result.bytes += s
            }
            result.fileCount = result.items.count

        case .findFiles(let extensions):
            let skip: Set<String> = [
                root.appendingPathComponent("Library").path,
                root.appendingPathComponent(".Trash").path,
            ]
            guard let e = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else { return result }
            for case let f as URL in e {
                if skip.contains(f.path) { e.skipDescendants(); continue }
                // Thư viện ảnh/video lớn: không chứa bộ cài, bỏ qua cho nhanh
                if ["photoslibrary", "imovielibrary", "fcpbundle"].contains(f.pathExtension.lowercased()) {
                    e.skipDescendants(); continue
                }
                guard extensions.contains(f.pathExtension.lowercased()) else { continue }
                let s = size(of: f)   // .pkg có thể là thư mục
                result.items.append(f)
                result.sizes.append(s)
                result.dates.append(try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                result.bytes += s
            }
            result.fileCount = result.items.count
        }
        return result
    }

    /// Tính dung lượng nhiều đường dẫn song song.
    static func parallelSizes(_ urls: [URL]) -> [Int64] {
        var out = [Int64](repeating: 0, count: urls.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: urls.count) { i in
            let s = size(of: urls[i])
            lock.lock(); out[i] = s; lock.unlock()
        }
        return out
    }

    /// Liệt kê các mục con của một thư mục kèm dung lượng, lớn nhất trước.
    static func children(of url: URL) -> [Entry] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [])) ?? []
        let sizes = parallelSizes(urls)
        return zip(urls, sizes).map { u, s in
            let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey])
            let isDir = v?.isDirectory == true && v?.isSymbolicLink != true
            return Entry(url: u, name: u.lastPathComponent, isDirectory: isDir, bytes: s)
        }
        .sorted { $0.bytes > $1.bytes }
    }

    /// Chuyển vào Thùng rác (khôi phục được). Trả về số mục thành công và lỗi.
    /// Mục (hoặc thứ gì bên trong) thuộc tài khoản khác, thường là root do bộ cài tạo ra.
    static func needsAdmin(_ url: URL) -> Bool {
        let me = getuid()
        func owner(_ u: URL) -> uid_t? {
            (try? FileManager.default.attributesOfItem(atPath: u.path)[.ownerAccountID] as? NSNumber)?.uint32Value
        }
        if let o = owner(url), o != me { return true }
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [],
                                                     errorHandler: { _, _ in true }) else { return false }
        for case let f as URL in e {
            if let o = owner(f), o != me { return true }
        }
        return false
    }

    /// Chuyển quyền sở hữu về tài khoản hiện tại. macOS tự hiện hộp nhập mật khẩu quản trị;
    /// app không thấy mật khẩu. Trả về thông báo lỗi nếu thất bại hoặc người dùng bấm Hủy.
    @MainActor
    static func takeOwnership(_ urls: [URL]) -> String? {
        func literal(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let paths = urls.map { "quoted form of " + literal($0.path) }.joined(separator: " & \" \" & ")
        let source = "do shell script \"/usr/sbin/chown -R \(getuid()):\(getgid()) \" & \(paths) with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let e = error { return (e[NSAppleScript.errorMessage] as? String) ?? tr("Không cấp được quyền", "Permission not granted") }
        return nil
    }

    static func trash(_ urls: [URL]) -> (done: Int, freed: Int64, errors: [String], needAdmin: [URL]) {
        var done = 0
        var freed: Int64 = 0
        var errors: [String] = []
        var needAdmin: [URL] = []
        for u in Array(Set(urls)) {
            // Mục đã bị chuyển đi (ví dụ nằm trong hai công thức cùng lúc): bỏ qua
            guard (try? u.checkResourceIsReachable()) == true else { continue }
            let s = size(of: u)
            do {
                try FileManager.default.trashItem(at: u, resultingItemURL: nil)
                done += 1
                freed += s
            } catch {
                if needsAdmin(u) { needAdmin.append(u) }
                else { errors.append("\(u.lastPathComponent): \(error.localizedDescription)") }
            }
        }
        return (done, freed, errors, needAdmin)
    }

    /// Dung lượng ổ khởi động.
    static func volumeInfo() -> (total: Int64, free: Int64) {
        let url = URL(fileURLWithPath: "/")
        let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        return (Int64(v?.volumeTotalCapacity ?? 0), v?.volumeAvailableCapacityForImportantUsage ?? 0)
    }

    /// Có quyền Full Disk Access chưa (thử đọc Thùng rác, nơi macOS bảo vệ).
    static func hasFullDiskAccess() -> Bool {
        let trash = (("~/.Trash") as NSString).expandingTildeInPath
        return (try? FileManager.default.contentsOfDirectory(atPath: trash)) != nil
    }

    /// Xóa vĩnh viễn mọi thứ trong ~/.Trash. Trả về các mục không xóa được.
    static func emptyTrash(only: [URL]? = nil) -> (removed: Int, freed: Int64, failed: [URL]) {
        let trash = URL(fileURLWithPath: ("~/.Trash" as NSString).expandingTildeInPath)
        let items = only ?? ((try? FileManager.default.contentsOfDirectory(
            at: trash, includingPropertiesForKeys: nil, options: [])) ?? [])
        var removed = 0
        var freed: Int64 = 0
        var failed: [URL] = []
        for u in items {
            let s = size(of: u)
            do {
                try FileManager.default.removeItem(at: u)
                removed += 1
                freed += s
            } catch {
                failed.append(u)
            }
        }
        return (removed, freed, failed)
    }

    static func trashSize() -> Int64? {
        let trash = URL(fileURLWithPath: ("~/.Trash" as NSString).expandingTildeInPath)
        guard hasFullDiskAccess() else { return nil }
        return size(of: trash)
    }
}

extension Int64 {
    var human: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}
