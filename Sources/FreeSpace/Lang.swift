import Foundation

/// Ngôn ngữ giao diện, lưu trong UserDefaults (khóa "lang"): "vi" hoặc "en".
enum AppLang: String, CaseIterable {
    case vi, en
    static var current: AppLang {
        AppLang(rawValue: UserDefaults.standard.string(forKey: "lang") ?? "vi") ?? .vi
    }
}

/// Chọn chuỗi theo ngôn ngữ hiện tại.
func tr(_ vi: String, _ en: String) -> String {
    AppLang.current == .en ? en : vi
}

/// Chuỗi song ngữ, dùng cho dữ liệu tĩnh như công thức dọn dẹp.
struct T {
    let vi: String
    let en: String
    init(_ vi: String, _ en: String) { self.vi = vi; self.en = en }
    var s: String { tr(vi, en) }
}
