import CoreServices
import Foundation
import UniformTypeIdentifiers

/// Loại file, để lọc danh sách.
enum FileKind: String, CaseIterable, Identifiable {
    case all, video, image, audio, document, archive, other
    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return tr("Mọi loại", "All types")
        case .video: return tr("Video", "Video")
        case .image: return tr("Ảnh", "Images")
        case .audio: return tr("Âm thanh", "Audio")
        case .document: return tr("Tài liệu", "Documents")
        case .archive: return tr("File nén, bộ cài", "Archives, installers")
        case .other: return tr("Khác", "Other")
        }
    }

    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .video: return "film"
        case .image: return "photo"
        case .audio: return "music.note"
        case .document: return "doc.text"
        case .archive: return "archivebox"
        case .other: return "questionmark.folder"
        }
    }

    static func of(_ type: UTType?, ext: String) -> FileKind {
        if ["dmg", "pkg", "mpkg", "xip", "iso"].contains(ext) { return .archive }
        guard let t = type else { return .other }
        if t.conforms(to: .movie) || t.conforms(to: .video) { return .video }
        if t.conforms(to: .image) { return .image }
        if t.conforms(to: .audio) { return .audio }
        if t.conforms(to: .archive) || t.conforms(to: .diskImage) { return .archive }
        if t.conforms(to: .pdf) || t.conforms(to: .presentation) || t.conforms(to: .spreadsheet)
            || t.conforms(to: .text) || t.conforms(to: .compositeContent) { return .document }
        return .other
    }
}

struct BigFile: Identifiable, Hashable {
    let url: URL
    let bytes: Int64
    let modified: Date?
    let lastOpened: Date?      // theo Spotlight (kMDItemLastUsedDate), nếu có
    let kind: FileKind
    let isPackage: Bool        // thư viện Ảnh, dự án iMovie…: tính cả gói
    var id: URL { url }

    /// Lần cuối dùng: ngày mở theo Spotlight, nếu không có thì ngày sửa.
    var lastUsed: Date? { lastOpened ?? modified }
}

enum BigFiles {
    /// Ngưỡng thấp nhất khi quét; giao diện lọc tiếp theo ngưỡng người dùng chọn.
    static let scanFloor: Int64 = 50_000_000

    /// Quét thư mục nhà, bỏ qua ~/Library (đã có tab Dọn dẹp) và Thùng rác.
    static func scan() -> [BigFile] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let skip: Set<String> = [home.appendingPathComponent("Library").path,
                                 home.appendingPathComponent(".Trash").path]
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isPackageKey, .isSymbolicLinkKey,
                                      .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
                                      .contentModificationDateKey, .contentTypeKey]
        guard let e = fm.enumerator(at: home, includingPropertiesForKeys: keys,
                                    options: [.skipsPackageDescendants], errorHandler: { _, _ in true })
        else { return [] }

        var found: [BigFile] = []
        var packages: [URL] = []
        for case let u as URL in e {
            if skip.contains(u.path) { e.skipDescendants(); continue }
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isSymbolicLink != true else { continue }
            let ext = u.pathExtension.lowercased()
            if v.isPackage == true {
                if ext != "app" { packages.append(u) }   // app: dùng trình gỡ app, không liệt kê ở đây
                continue
            }
            guard v.isRegularFile == true else { continue }
            let size = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            guard size >= scanFloor else { continue }
            found.append(BigFile(url: u, bytes: size, modified: v.contentModificationDate,
                                 lastOpened: lastUsedDate(u), kind: FileKind.of(v.contentType, ext: ext),
                                 isPackage: false))
        }
        // Gói (Photos Library, dự án iMovie/Final Cut…): tính dung lượng cả gói.
        let sizes = Engine.parallelSizes(packages)
        for (i, u) in packages.enumerated() where sizes[i] >= scanFloor {
            let v = try? u.resourceValues(forKeys: [.contentModificationDateKey, .contentTypeKey])
            found.append(BigFile(url: u, bytes: sizes[i], modified: v?.contentModificationDate,
                                 lastOpened: lastUsedDate(u),
                                 kind: FileKind.of(v?.contentType, ext: u.pathExtension.lowercased()),
                                 isPackage: true))
        }
        return found.sorted { $0.bytes > $1.bytes }
    }

    /// Ngày mở gần nhất theo Spotlight.
    static func lastUsedDate(_ url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(nil, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }
}
