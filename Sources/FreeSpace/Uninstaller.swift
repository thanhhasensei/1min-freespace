import Foundation

/// Một app đang cài, có thể gỡ.
struct InstalledApp: Identifiable, Hashable {
    let url: URL
    let name: String
    let bundleID: String?
    let version: String?
    var bytes: Int64 = 0
    let lastUsed: Date?
    var id: URL { url }
}

/// Một vị trí dữ liệu của app (ngoài chính file .app).
struct AppDataItem: Identifiable, Hashable {
    let url: URL
    let bytes: Int64
    /// Chỉ khớp theo chữ đầu của tên app (ví dụ "Insta360" của "Insta360 Studio"): nên xem lại trước khi gỡ.
    var guessed = false
    var id: URL { url }
}

enum Uninstaller {
    /// App người dùng tự cài (bỏ qua app của Apple đi kèm macOS và chính 1-Min FreeSpace).
    static func listApps() -> [InstalledApp] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var urls: [URL] = []
        for dir in ["/Applications", "/Applications/Utilities", "\(home)/Applications"] {
            for name in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where name.hasSuffix(".app") {
                urls.append(URL(fileURLWithPath: dir).appendingPathComponent(name))
            }
        }
        var apps: [InstalledApp] = []
        for u in urls {
            let b = Bundle(url: u)
            let id = b?.bundleIdentifier
            if let id, id.hasPrefix("com.apple.") || id == Bundle.main.bundleIdentifier { continue }
            let name = (b?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? u.deletingPathExtension().lastPathComponent
            apps.append(InstalledApp(url: u, name: name, bundleID: id,
                                     version: b?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                                     lastUsed: BigFiles.lastUsedDate(u)))
        }
        let sizes = Engine.parallelSizes(apps.map(\.url))
        for i in apps.indices { apps[i].bytes = sizes[i] }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Dữ liệu của app trong ~/Library: khớp theo mã app (bundle id), hoặc theo tên app ở các thư mục hay dùng tên.
    static func relatedData(for app: InstalledApp) -> [AppDataItem] {
        let fm = FileManager.default
        let library = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        let id = app.bundleID?.lowercased()
        let names: Set<String> = Set([app.name, app.url.deletingPathExtension().lastPathComponent]
            .map(Leftovers.normalize).filter { $0.count >= 3 })
        let nameFolders: Set<String> = ["Application Support", "Caches", "Logs", "Saved Application State"]
        // Chữ đầu của tên app, ví dụ "insta360" của "Insta360 Studio"
        let firstWords: Set<String> = Set([app.name, app.url.deletingPathExtension().lastPathComponent].compactMap {
            $0.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "_" }).first.map { Leftovers.normalize(String($0)) }
        }.filter { $0.count >= 4 }).subtracting(names)

        var found: [URL] = []
        var guessed: Set<URL> = []
        for folder in Leftovers.libraryFolders {
            let dir = library.appendingPathComponent(folder)
            for entry in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] {
                let lower = entry.lowercased()
                var stem = lower
                for ext in [".plist", ".savedstate", ".binarycookies"] where stem.hasSuffix(ext) {
                    stem = String(stem.dropLast(ext.count))
                }
                var match = false
                if let id {
                    // com.vendor.app, com.vendor.app.helper, TEAMID.com.vendor.app
                    match = stem == id || stem.hasPrefix(id + ".") || stem.hasSuffix("." + id)
                }
                if !match, nameFolders.contains(folder) {
                    let n = Leftovers.normalize((entry as NSString).deletingPathExtension)
                    match = names.contains(n)
                    if !match, firstWords.contains(n) {
                        match = true
                        guessed.insert(dir.appendingPathComponent(entry))
                    }
                }
                if match { found.append(dir.appendingPathComponent(entry)) }
            }
        }
        let sizes = Engine.parallelSizes(found)
        return zip(found, sizes).map { AppDataItem(url: $0, bytes: $1, guessed: guessed.contains($0)) }
            .sorted { $0.bytes > $1.bytes }
    }
}
