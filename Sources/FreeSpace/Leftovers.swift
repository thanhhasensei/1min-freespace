import Foundation

/// Dữ liệu sót lại của một app không còn được cài trên máy.
struct LeftoverGroup: Identifiable {
    var id: String { key }
    let key: String            // khóa gộp nhóm, ví dụ "steam"
    var displayName: String    // tên hiển thị, ví dụ "Steam"
    var items: [URL]
    var bytes: Int64
    /// true nếu nhận diện bằng bundle id (com.vendor.app): chắc chắn hơn so với chỉ dựa vào tên thư mục.
    var matchedByBundleID: Bool
    /// Lần cuối app ghi dữ liệu (file mới nhất trong các vị trí).
    var lastModified: Date? = nil
    /// Có mục thuộc quyền quản trị (root): cần mật khẩu máy mới xóa được.
    var needsAdmin = false

    /// Dữ liệu được ghi trong 90 ngày qua: có thể app vẫn đang được dùng (chạy từ .dmg, ổ ngoài…).
    var recentlyUsed: Bool {
        guard let d = lastModified else { return false }
        return d > Date().addingTimeInterval(-90 * 86_400)
    }
}

enum Leftovers {
    /// Các thư mục trong ~/Library nơi app hay để lại dữ liệu.
    static let libraryFolders = [
        "Application Support", "Caches", "Containers", "Group Containers", "Preferences",
        "Saved Application State", "HTTPStorages", "WebKit", "Logs", "Cookies",
        "LaunchAgents", "Application Scripts",
    ]

    /// Tên thư mục của macOS / hệ thống không có app tương ứng: không bao giờ báo là "sót".
    static let systemNames: Set<String> = [
        "addressbook", "animoji", "appstore", "callhistorydb", "callhistorytransactions", "cloudDocs",
        "clouddocs", "crashreporter", "differentialprivacy", "dock", "facetime", "fileprovider",
        "icdd", "knowledge", "networkserviceproxy", "syncservices", "caches", "mobilesync",
        "accounts", "assistant", "assistants", "audio", "colorpickers", "compositions", "favorites",
        "fontcollections", "keyboardservices", "metadata", "mail", "messages", "photos", "safari",
        "spotlight", "translationkit", "voicetrigger", "geoservices", "homekit", "icloud",
        "identityservices", "intents", "keyboard", "passkit", "photosupgrade", "siri",
        "stickers", "suggestions", "familycircle", "coreparsec", "callservices", "cloudkit",
        "contextstoreagent", "dmd", "homeenergyd", "locationaccessstored", "sharedimagecache",
        "bluetooth", "cachedeleteinfo", "screen time", "screentime", "trial", "biome",
        "managedpreferences", "byhost", "loginitems", "backgrounditems", "ubiquity",
        "familysettings", "quicklook", "persona", "studentd", "systemextensions",
        "default", "nsurlsessiond", "cloudstorage", "nsirdnotifications", "osanalytics",
        "diagnosticreports", "deviceactivity", "coresimulator", "networkextension",
        "googlesoftwareupdate", "claude", "claude-3p", "pip", "homebrew", "node-gyp",
        "askpermissiond", "phtphenotype", "gamekit", "discrecording", "fsckhfs", "imageio",
        "stickersd", "privacypreservingmeasurement", "ilifemediabrowser", "audiounitcache",
        "baseband", "configurationprofiles", "gippseudonymousid", "installation", "zmeta",
        "segment", "iosentry", "sentrycrash", "cef", "comdatadoghq", "bstboostinterprocess",
        "jetpackcache", "cctclearcutlogger", "chromecrashpadhandler", "familycircled",
        "parsecd", "spotlightknowledge", "textunderstanding", "audioanalytics",
    ]

    /// Thư viện lập trình được nhiều app dùng chung, không phải app riêng.
    static let libraryVendors: Set<String> = [
        "onevcat", "plausiblelabs", "sentry", "segment", "datadoghq", "swift", "cups", "crashlytics",
        "firebase", "google-analytics", "microsoft.appcenter", "squirrel", "sparkle-project", "electron",
    ]

    private static let teamIDPrefix = try! NSRegularExpression(pattern: "^[A-Z0-9]{10}\\.")
    private static let uuidLike = try! NSRegularExpression(
        pattern: "^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$")

    // MARK: Danh sách app đang cài

    struct Installed {
        var bundleIDs: Set<String> = []     // chữ thường
        var names: Set<String> = []         // tên đã chuẩn hóa
        var firstWords: Set<String> = []    // chữ đầu của tên app, ví dụ "foxit" từ "Foxit PDF Reader"
        var executables: Set<String> = []   // tên chương trình bên trong app (Contents/MacOS), ví dụ "studiomain"

        mutating func addName(_ raw: String) {
            names.insert(Leftovers.normalize(raw))
            if let w = raw.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "_" }).first {
                let n = Leftovers.normalize(String(w))
                if n.count >= 4 { firstWords.insert(n) }
            }
        }
    }

    static func normalize(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }

    /// Mọi app trên máy: Spotlight + quét các thư mục Applications phòng khi Spotlight tắt.
    static func installedApps() -> Installed {
        var paths = Set<String>()

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        p.arguments = ["kMDItemContentType == 'com.apple.application-bundle'"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        if (try? p.run()) != nil {
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            String(decoding: data, as: UTF8.self).split(separator: "\n").forEach { paths.insert(String($0)) }
        }

        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for dir in ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                    "/Applications/Utilities", "/System/Library/CoreServices", "\(home)/Applications"] {
            let items = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
            for i in items where i.hasSuffix(".app") { paths.insert("\(dir)/\(i)") }
        }

        var result = Installed()
        let userLibrary = "\(home)/Library/"
        for path in paths where !path.hasPrefix(userLibrary) && !path.contains("/.Trash/") {
            let url = URL(fileURLWithPath: path)
            result.addName(url.deletingPathExtension().lastPathComponent)
            let macOS = url.appendingPathComponent("Contents/MacOS")
            for exe in (try? FileManager.default.contentsOfDirectory(atPath: macOS.path)) ?? [] {
                let n = normalize((exe as NSString).deletingPathExtension)
                if n.count >= 5 { result.executables.insert(n) }
            }
            if let b = Bundle(url: url) {
                if let id = b.bundleIdentifier { result.bundleIDs.insert(id.lowercased()) }
                for key in ["CFBundleName", "CFBundleDisplayName", "CFBundleExecutable"] {
                    if let n = b.object(forInfoDictionaryKey: key) as? String { result.addName(n) }
                }
            }
        }
        // App đang chạy (kể cả app không nằm trong thư mục Applications)
        for path in runningAppPaths() {
            if let b = Bundle(url: URL(fileURLWithPath: path)), let id = b.bundleIdentifier {
                result.bundleIDs.insert(id.lowercased())
            }
        }
        result.names.remove("")
        return result
    }

    private static func runningAppPaths() -> [String] {
        // Được Store bổ sung bằng NSWorkspace; ở đây để trống cho engine thuần Foundation.
        extraRunningPaths
    }
    nonisolated(unsafe) static var extraRunningPaths: [String] = []

    // MARK: Phân tích tên thư mục

    /// Rút gọn tên mục về dạng bundle id nếu có thể.
    static func bundleIDCandidate(_ rawName: String) -> String? {
        var n = rawName
        for suffix in [".plist", ".savedState", ".binarycookies", ".log"] where n.hasSuffix(suffix) {
            n = String(n.dropLast(suffix.count))
        }
        if n.hasPrefix("group.") { n = String(n.dropFirst(6)) }
        let range = NSRange(n.startIndex..., in: n)
        if let m = teamIDPrefix.firstMatch(in: n, range: range) {
            n = String(n[Range(m.range, in: n)!.upperBound...])
        }
        let parts = n.split(separator: ".")
        guard parts.count >= 3, parts.allSatisfy({ !$0.isEmpty }),
              ["com", "org", "net", "io", "us", "jp", "de", "ru", "cn", "vn", "co", "me", "app", "dev"]
                .contains(parts[0].lowercased())
        else { return nil }
        return n.lowercased()
    }

    static func isAppleID(_ id: String) -> Bool {
        id.hasPrefix("com.apple.") || id.hasPrefix("apple.")
    }

    /// Bundle id này có thuộc một app đang cài không (kể cả helper, extension cùng họ).
    static func isInstalled(bundleID id: String, in installed: Installed) -> Bool {
        if installed.bundleIDs.contains(id) { return true }
        let head = id.split(separator: ".").prefix(3).joined(separator: ".")
        for i in installed.bundleIDs {
            if i.hasPrefix(id + ".") || id.hasPrefix(i + ".") { return true }
            if i.split(separator: ".").prefix(3).joined(separator: ".") == head { return true }
        }
        // Cùng nhà phát hành với một app đang cài (com.viber.ViberPC ↔ com.viber.osx): coi như còn dùng
        let vendor = id.split(separator: ".").prefix(2).joined(separator: ".")
        if installed.bundleIDs.contains(where: { $0.hasPrefix(vendor + ".") }) { return true }
        // Tên app nằm trong bundle id (ví dụ com.vng.zalo ↔ Zalo)
        let last = normalize(String(id.split(separator: ".").last ?? ""))
        if last.count >= 4, installed.names.contains(last) { return true }
        return false
    }

    /// Tên thường (không phải bundle id) có khớp một app đang cài không.
    static func isInstalled(plainName raw: String, in installed: Installed) -> Bool {
        let n = normalize(raw)
        guard n.count >= 3 else { return true }
        // "Foxit Software" ↔ "Foxit PDF Reader": cùng chữ đầu
        if let w = raw.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "_" }).first,
           installed.firstWords.contains(normalize(String(w))) { return true }   // tên quá ngắn: không đoán, coi như đang dùng
        for name in installed.names where name.count >= 3 {
            if n == name || n.hasPrefix(name) || name.hasPrefix(n) { return true }
        }
        return false
    }

    // MARK: Quét

    /// Ngày sửa đổi mới nhất của một file hoặc mọi thứ trong thư mục.
    static func newestDate(_ url: URL) -> Date? {
        let key: Set<URLResourceKey> = [.contentModificationDateKey]
        var newest = (try? url.resourceValues(forKeys: key))?.contentModificationDate
        guard let e = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: Array(key), options: [], errorHandler: { _, _ in true })
        else { return newest }
        for case let f as URL in e {
            if let d = (try? f.resourceValues(forKeys: key))?.contentModificationDate, d > (newest ?? .distantPast) {
                newest = d
            }
        }
        return newest
    }

    static func scan() -> [LeftoverGroup] {
        let installed = installedApps()
        let lib = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        var groups: [String: LeftoverGroup] = [:]

        for folder in libraryFolders {
            let dir = lib.appendingPathComponent(folder)
            let entries = (try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            for url in entries {
                let name = url.lastPathComponent
                let nsRange = NSRange(name.startIndex..., in: name)
                if uuidLike.firstMatch(in: name, range: nsRange) != nil { continue }

                let key: String
                let display: String
                let byID: Bool
                if let id = bundleIDCandidate(name) {
                    if isAppleID(id) || isInstalled(bundleID: id, in: installed) { continue }
                    let parts = id.split(separator: ".").map(String.init)
                    if libraryVendors.contains(parts[1]) { continue }
                    key = normalize(parts[2])
                    display = "\(parts[1]) \(parts[2])"
                    byID = true
                } else {
                    // Tên thường chỉ đáng tin ở các thư mục app tự đặt tên
                    guard ["Application Support", "Caches", "Logs", "Saved Application State"].contains(folder)
                    else { continue }
                    if name.lowercased().hasPrefix("com.apple") { continue }
                    let base = (name as NSString).deletingPathExtension
                    let n = normalize(base)
                    if systemNames.contains(n) || systemNames.contains(name.lowercased()) { continue }
                    if isInstalled(plainName: base, in: installed) { continue }
                    // Thư mục con trùng tên chương trình của một app đang cài (ví dụ Caches/Meishe/studio-main
                    // thuộc Insta360 Studio): thư mục này là của app đó
                    let children = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
                    if children.contains(where: { installed.executables.contains(normalize(($0 as NSString).deletingPathExtension)) }) {
                        continue
                    }
                    key = n
                    display = (name as NSString).deletingPathExtension
                    byID = false
                }
                guard !key.isEmpty else { continue }
                var g = groups[key] ?? LeftoverGroup(key: key, displayName: display, items: [], bytes: 0,
                                                     matchedByBundleID: false)
                g.items.append(url)
                g.matchedByBundleID = g.matchedByBundleID || byID
                if !byID { g.displayName = display }   // ưu tiên tên thư mục dễ đọc, ví dụ "Steam"
                groups[key] = g
            }
        }

        // Tính dung lượng song song
        var list = Array(groups.values)
        let sizes = Engine.parallelSizes(list.map { $0.items }.flatMap { $0 })
        var i = 0
        for gi in list.indices {
            let n = list[gi].items.count
            list[gi].bytes = sizes[i..<(i + n)].reduce(0, +)
            list[gi].lastModified = list[gi].items.compactMap(newestDate).max()
            list[gi].needsAdmin = list[gi].items.contains(where: Engine.needsAdmin)
            i += n
        }
        return list.sorted { $0.bytes > $1.bytes }
    }
}
