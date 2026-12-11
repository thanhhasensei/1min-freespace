import Foundation

/// Mức độ an toàn khi dọn một mục.
enum Safety: Int, Comparable {
    case safe = 0      // 🟢 cache, app tự tạo lại
    case review = 1    // 🟡 nên xem trước khi xóa

    static func < (a: Safety, b: Safety) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .safe: return tr("An toàn", "Safe")
        case .review: return tr("Cân nhắc", "Review")
        }
    }
}

/// Cách dọn một thư mục.
enum CleanMode {
    /// Chuyển mọi thứ bên trong thư mục vào Thùng rác (giữ lại thư mục).
    case contents(excluding: Set<String> = [])
    /// Chỉ các file cũ hơn N ngày (theo ngày sửa đổi).
    /// Nếu có `pathContains`, chỉ tính file có đường dẫn chứa chuỗi đó.
    case olderThan(days: Int, pathContains: String? = nil)
    /// Tìm mọi file có đuôi trong danh sách, trong cả cây thư mục (bỏ qua ~/Library, file ẩn, bên trong app).
    case findFiles(extensions: Set<String>)
}

/// Một "công thức" dọn dẹp cho một vị trí cụ thể của một app.
struct CleanRule: Identifiable {
    let id: String
    let groupT: T              // tên app / nhóm hiển thị
    let titleT: T
    let detailT: T
    let safety: Safety
    let path: String           // có thể bắt đầu bằng ~
    let mode: CleanMode
    let bundleIDs: [String]    // app cần tắt trước khi dọn

    init(id: String, group: T, title: T, detail: T, safety: Safety,
         path: String, mode: CleanMode, bundleIDs: [String]) {
        self.id = id; groupT = group; titleT = title; detailT = detail
        self.safety = safety; self.path = path; self.mode = mode; self.bundleIDs = bundleIDs
    }

    var group: String { groupT.s }
    var title: String { titleT.s }
    var detail: String { detailT.s }

    var url: URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    }
}

private let zalo = ["com.vng.zalo"]
private let capcut = ["com.lemon.lvoverseas"]
private let coccoc = ["com.coccoc.Coccoc"]
private let zaloData = "~/Library/Application Support/ZaloData"
private let coccocProfile = "~/Library/Application Support/CocCoc/Browser/Default"

/// Thư mục con của ~/Library/Caches đã có công thức riêng (tránh đếm trùng).
private let cachesCoveredElsewhere: Set<String> = [
    "CocCoc", "pip", "Homebrew", "us.zoom.xos", "Steam", "Google", "Insta360",
]

let allRules: [CleanRule] = [
    // MARK: CapCut
    CleanRule(id: "capcut.cache", group: T("CapCut", "CapCut"), title: T("Cache dựng video", "Video render cache"),
              detail: T("Ảnh tạm, hiệu ứng, sóng âm, nhận diện, thumbnail. CapCut tự tạo lại khi mở dự án.", "Temporary images, effects, audio waveforms, recognition data, thumbnails. CapCut rebuilds them when you open a project."),
              safety: .safe, path: "~/Movies/CapCut/User Data/Cache",
              mode: .contents(excluding: ["SmartCrop"]), bundleIDs: capcut),
    CleanRule(id: "capcut.smartcrop", group: T("CapCut", "CapCut"), title: T("Video Smart Crop", "Video Smart Crop"),
              detail: T("Bản video đã xuất mà CapCut giữ lại để tự cắt khung khi đăng (mỗi file vài trăm MB tới vài GB). Không dự án nào dùng tới, nhưng hãy chắc bạn đã lưu bản xuất ở nơi khác trước khi xóa. Bấm \"Xem từng mục\" để chọn từng video.", "Copies of exported videos that CapCut keeps for auto-reframing when posting (hundreds of MB to several GB each). No project uses them, but make sure you saved your exports elsewhere first. Click \"Show items\" to pick individual videos."),
              safety: .review, path: "~/Movies/CapCut/User Data/Cache/SmartCrop", mode: .contents(), bundleIDs: capcut),
    CleanRule(id: "capcut.log", group: T("CapCut", "CapCut"), title: T("Log", "Log"),
              detail: T("File nhật ký hoạt động.", "Activity log files."),
              safety: .safe, path: "~/Movies/CapCut/User Data/Log", mode: .contents(), bundleIDs: capcut),

    // MARK: Zalo
    CleanRule(id: "zalo.cache", group: T("Zalo", "Zalo"), title: T("Cache giao diện", "UI cache"),
              detail: T("Cache, Code Cache, GPU cache của Zalo.", "Zalo's Cache, Code Cache and GPU cache."),
              safety: .safe, path: "\(zaloData)/Cache", mode: .contents(), bundleIDs: zalo),
    CleanRule(id: "zalo.codecache", group: T("Zalo", "Zalo"), title: T("Code cache", "Code cache"),
              detail: T("Mã JavaScript đã biên dịch sẵn.", "Precompiled JavaScript code."),
              safety: .safe, path: "\(zaloData)/Code Cache", mode: .contents(), bundleIDs: zalo),
    CleanRule(id: "zalo.partcache", group: T("Zalo", "Zalo"), title: T("Cache phiên web", "Web session cache"),
              detail: T("Cache trong Partitions/zalo (không đụng tới cookie, đăng nhập).", "Cache inside Partitions/zalo (cookies and sign-in are not touched)."),
              safety: .safe, path: "\(zaloData)/Partitions/zalo/Cache", mode: .contents(), bundleIDs: zalo),
    CleanRule(id: "zalo.update", group: T("Zalo", "Zalo"), title: T("File cập nhật cũ", "Old update files"),
              detail: T("Bộ cài cập nhật Zalo đã tải về.", "Downloaded Zalo update installers."),
              safety: .safe, path: "\(zaloData)/media/update", mode: .contents(), bundleIDs: zalo),
    CleanRule(id: "zalo.downloads.old", group: T("Zalo", "Zalo"), title: T("File nhận trên 6 tháng", "Received files older than 6 months"),
              detail: T("Ảnh, video, tài liệu nhận qua Zalo cũ hơn 180 ngày. Tin nhắn vẫn còn, nhưng file sẽ phải tải lại (nếu server còn giữ).", "Photos, videos and documents received in Zalo more than 180 days ago. Messages stay, but files must be downloaded again (if the server still has them)."),
              safety: .review, path: "\(zaloData)/media", mode: .olderThan(days: 180, pathContains: "/ZaloDownloads/"), bundleIDs: zalo),

    // MARK: Cốc Cốc
    CleanRule(id: "coccoc.cache", group: T("Cốc Cốc", "Coc Coc"), title: T("Cache trình duyệt", "Browser cache"),
              detail: T("Cache trang web. Không ảnh hưởng mật khẩu, lịch sử, tab.", "Web page cache. Passwords, history and tabs are not affected."),
              safety: .safe, path: "~/Library/Caches/CocCoc", mode: .contents(), bundleIDs: coccoc),
    CleanRule(id: "coccoc.swcache", group: T("Cốc Cốc", "Coc Coc"), title: T("Cache Service Worker", "Service Worker cache"),
              detail: T("Bản lưu offline của các web app.", "Offline copies of web apps."),
              safety: .safe, path: "\(coccocProfile)/Service Worker/CacheStorage", mode: .contents(), bundleIDs: coccoc),
    CleanRule(id: "coccoc.indexeddb", group: T("Cốc Cốc", "Coc Coc"), title: T("Dữ liệu web lưu cục bộ (IndexedDB)", "Website data stored locally (IndexedDB)"),
              detail: T("Dữ liệu các trang web lưu trong máy, ví dụ Google Flow, YouTube Studio, Facebook. Có thể mất bản nháp/dự án chưa đồng bộ. Xem chi tiết từng trang trong tab Khám phá.", "Data websites store on this Mac, such as Google Flow, YouTube Studio, Facebook. Unsynced drafts or projects may be lost. See each site in the Explore tab."),
              safety: .review, path: "\(coccocProfile)/IndexedDB", mode: .contents(), bundleIDs: coccoc),

    // MARK: Safari
    CleanRule(id: "safari.cache", group: T("Safari", "Safari"), title: T("Cache trình duyệt", "Browser cache"),
              detail: T("Cache trang web của Safari. Không ảnh hưởng mật khẩu, lịch sử, tab.", "Safari's web page cache. Passwords, history and tabs are not affected."),
              safety: .safe, path: "~/Library/Containers/com.apple.Safari/Data/Library/Caches/com.apple.Safari",
              mode: .contents(), bundleIDs: ["com.apple.Safari"]),
    CleanRule(id: "safari.websitedata", group: T("Safari", "Safari"), title: T("Dữ liệu web lưu cục bộ", "Website data stored locally"),
              detail: T("Dữ liệu các trang web lưu trong máy (IndexedDB, Local Storage, Service Worker). Một số trang sẽ bị đăng xuất hoặc mất bản nháp chưa đồng bộ.", "Data websites store on this Mac (IndexedDB, Local Storage, Service Workers). Some sites will sign you out or lose unsynced drafts."),
              safety: .review, path: "~/Library/Containers/com.apple.Safari/Data/Library/WebKit/WebsiteData",
              mode: .contents(), bundleIDs: ["com.apple.Safari"]),

    // MARK: Chrome, Telegram, Messenger
    CleanRule(id: "chrome.cache", group: T("Chrome", "Chrome"), title: T("Cache trình duyệt", "Browser cache"),
              detail: T("Cache trang web của Google Chrome. Không ảnh hưởng mật khẩu, lịch sử, tab.", "Google Chrome's web page cache. Passwords, history and tabs are not affected."),
              safety: .safe, path: "~/Library/Caches/Google/Chrome", mode: .contents(), bundleIDs: ["com.google.Chrome"]),
    CleanRule(id: "telegram.cache", group: T("Telegram", "Telegram"), title: T("Ảnh, video đã tải (cache)", "Downloaded photos and videos (cache)"),
              detail: T("Media Telegram Desktop đã tải về để xem. Tin nhắn vẫn còn, media sẽ tải lại từ server khi mở.", "Media Telegram Desktop downloaded for viewing. Messages stay; media downloads again from the server when opened."),
              safety: .safe, path: "~/Library/Application Support/Telegram Desktop/tdata/user_data",
              mode: .contents(), bundleIDs: ["com.tdesktop.Telegram", "org.telegram.desktop"]),
    CleanRule(id: "messenger.cache", group: T("Messenger", "Messenger"), title: T("Cache", "Cache"),
              detail: T("Cache của app Messenger.", "The Messenger app's cache."),
              safety: .safe, path: "~/Library/Containers/com.facebook.archon/Data/Library/Caches",
              mode: .contents(), bundleIDs: ["com.facebook.archon", "com.facebook.archon.developerID"]),

    // MARK: iPhone, Mail, Insta360
    CleanRule(id: "iphone.updates", group: T("iPhone / iPad", "iPhone / iPad"), title: T("Bộ cập nhật iOS đã tải", "Downloaded iOS updates"),
              detail: T("File cập nhật iOS/iPadOS mà Finder đã tải để cập nhật máy. Tải lại được khi cần.", "iOS/iPadOS update files Finder downloaded. They can be downloaded again."),
              safety: .safe, path: "~/Library/iTunes/iPhone Software Updates", mode: .contents(), bundleIDs: []),
    CleanRule(id: "iphone.backups", group: T("iPhone / iPad", "iPhone / iPad"), title: T("Bản sao lưu iPhone / iPad", "iPhone / iPad backups"),
              detail: T("Bản sao lưu thiết bị trên máy Mac. Mỗi bản thường vài chục GB. Chỉ xóa bản cũ của máy không còn dùng, hoặc khi đã có bản sao lưu iCloud. Bấm \"Xem từng mục\" để chọn từng bản.", "Device backups on this Mac, often tens of GB each. Only remove old backups of devices you no longer use, or when you have an iCloud backup. Click \"Show items\" to pick individual backups."),
              safety: .review, path: "~/Library/Application Support/MobileSync/Backup", mode: .contents(), bundleIDs: []),
    CleanRule(id: "mail.downloads", group: T("Mail", "Mail"), title: T("File đính kèm đã mở", "Opened attachments"),
              detail: T("Bản sao file đính kèm Mail tạo ra khi bạn mở xem. Thư và file đính kèm gốc vẫn còn.", "Copies Mail makes when you open attachments. Your mail and the original attachments stay."),
              safety: .safe, path: "~/Library/Containers/com.apple.mail/Data/Library/Mail Downloads",
              mode: .contents(), bundleIDs: ["com.apple.mail"]),
    CleanRule(id: "insta360.cache", group: T("Insta360 Studio", "Insta360 Studio"), title: T("Cache", "Cache"),
              detail: T("Cache của Insta360 Studio.", "Insta360 Studio's cache."),
              safety: .safe, path: "~/Library/Caches/Insta360", mode: .contents(), bundleIDs: ["com.insta360.studio"]),

    // MARK: Khác
    CleanRule(id: "zoom.cache", group: T("Zoom", "Zoom"), title: T("Cache", "Cache"),
              detail: T("Cache của Zoom.", "Zoom's cache."),
              safety: .safe, path: "~/Library/Caches/us.zoom.xos", mode: .contents(), bundleIDs: ["us.zoom.xos"]),
    CleanRule(id: "steam.cache", group: T("Steam", "Steam"), title: T("Cache", "Cache"),
              detail: T("Cache của Steam.", "Steam's cache."),
              safety: .safe, path: "~/Library/Caches/Steam", mode: .contents(), bundleIDs: ["com.valvesoftware.steam"]),
    CleanRule(id: "dev.pip", group: T("Lập trình", "Development"), title: T("Cache pip (Python)", "pip cache (Python)"),
              detail: T("Gói Python đã tải, pip tự tải lại khi cần.", "Downloaded Python packages; pip downloads them again when needed."),
              safety: .safe, path: "~/Library/Caches/pip", mode: .contents(), bundleIDs: []),
    CleanRule(id: "dev.brew", group: T("Lập trình", "Development"), title: T("Cache Homebrew", "Homebrew cache"),
              detail: T("Gói cài đặt Homebrew đã tải.", "Downloaded Homebrew packages."),
              safety: .safe, path: "~/Library/Caches/Homebrew", mode: .contents(), bundleIDs: []),
    CleanRule(id: "dev.xcode", group: T("Lập trình", "Development"), title: T("Xcode DerivedData", "Xcode DerivedData"),
              detail: T("Kết quả build tạm của Xcode.", "Xcode's temporary build output."),
              safety: .safe, path: "~/Library/Developer/Xcode/DerivedData", mode: .contents(), bundleIDs: ["com.apple.dt.Xcode"]),

    // MARK: Hệ thống
    CleanRule(id: "sys.caches", group: T("Hệ thống", "System"), title: T("Cache các app khác", "Other apps' caches"),
              detail: T("Phần còn lại của ~/Library/Caches. App sẽ tự tạo lại; nên tắt bớt app trước khi dọn.", "The rest of ~/Library/Caches. Apps rebuild them; quit apps before cleaning."),
              safety: .safe, path: "~/Library/Caches", mode: .contents(excluding: cachesCoveredElsewhere), bundleIDs: []),
    CleanRule(id: "sys.logs", group: T("Hệ thống", "System"), title: T("Log của app", "App logs"),
              detail: T("File nhật ký trong ~/Library/Logs.", "Log files in ~/Library/Logs."),
              safety: .safe, path: "~/Library/Logs", mode: .contents(), bundleIDs: []),
    CleanRule(id: "sys.installers", group: T("Hệ thống", "System"), title: T("File cài đặt (.dmg, .pkg…)", "Installer files (.dmg, .pkg…)"),
              detail: T("Bộ cài app đã tải về, nằm rải rác trong thư mục nhà (Downloads, Desktop, Documents…). Cài xong thì thường không cần giữ. Bấm \"Xem từng mục\" để chọn từng file.", "Downloaded app installers anywhere in your home folder (Downloads, Desktop, Documents…). Usually not needed after installing. Click \"Show items\" to pick individual files."),
              safety: .review, path: "~",
              mode: .findFiles(extensions: ["dmg", "pkg", "mpkg", "xip", "iso"]), bundleIDs: []),
    CleanRule(id: "sys.downloads.old", group: T("Hệ thống", "System"), title: T("Downloads trên 6 tháng", "Downloads older than 6 months"),
              detail: T("File trong thư mục Downloads cũ hơn 180 ngày.", "Files in Downloads older than 180 days."),
              safety: .review, path: "~/Downloads", mode: .olderThan(days: 180), bundleIDs: []),
]
