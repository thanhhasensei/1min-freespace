<p align="center"><img src="Icon/AppIcon.png" width="128" alt="1-Min FreeSpace icon"></p>

<h1 align="center">1-Min FreeSpace</h1>

<p align="center">
Xem dung lượng và dọn dẹp Mac trong 1 phút.<br>
Disk usage &amp; cleanup for macOS in one minute.
</p>

<p align="center"><a href="#tiếng-việt">Tiếng Việt</a> · <a href="#english">English</a></p>

---

## Tiếng Việt

App macOS nhỏ, mã nguồn mở, giúp bạn biết dung lượng đang nằm ở đâu và dọn nó đi an toàn. Giao diện tiếng Việt và tiếng Anh.

### Tính năng

| Tab | Làm gì |
|---|---|
| **Tổng quan** | Mở app là thấy ngay: số GB có thể dọn, dung lượng ổ, bản đồ dung lượng dạng ô vuông, rác cần dọn và mục cần xem lại. Cảnh báo khi ổ còn dưới 15% |
| **Dọn dẹp** | Cache và rác của CapCut, Zalo, Cốc Cốc, Safari, Chrome, Telegram, Messenger, Zoom, Mail, Xcode, pip, Homebrew, file cài đặt `.dmg`/`.pkg`, Downloads cũ… Mỗi mục có nhãn 🟢 An toàn / 🟡 Cân nhắc và xem được từng file |
| **Gỡ app** | Gỡ app cùng toàn bộ dữ liệu nó tạo ra trong `~/Library` |
| **App đã gỡ** | Tìm dữ liệu còn sót của các app đã xóa từ lâu |
| **File lớn** | File lớn hoặc lâu không mở, lọc theo dung lượng, loại file, ngày mở cuối |
| **File trùng lặp** | So nội dung từng byte (SHA-256), mỗi nhóm luôn giữ lại ít nhất một bản |
| **Khám phá dung lượng** | Duyệt thư mục theo dung lượng, vuốt 3 ngón để quay lại |

### An toàn là trên hết

- **Không xóa thẳng.** Mọi thứ đi vào Thùng rác, khôi phục được. Chỉ nút "Dọn sạch Thùng rác" mới xóa vĩnh viễn, và luôn hỏi lại.
- App đang mở thì phải thoát trước khi dọn dữ liệu của nó.
- Dữ liệu của app mới dùng trong 90 ngày qua được cảnh báo đỏ.
- Bỏ qua thư mục dự án CapCut khi tìm file trùng (xóa sẽ hỏng dự án).
- **Không gửi bất kỳ dữ liệu nào ra Internet.** App không có mạng, không theo dõi, không quảng cáo.

### Cài đặt

**Cách 1: tải bản dựng sẵn**

1. Tải file `1-Min-FreeSpace-x.y.z.zip` ở mục [Releases](https://github.com/thanhhasensei/1min-freespace/releases), giải nén, kéo `1-Min FreeSpace.app` vào thư mục **Applications**.
2. App chưa được Apple notarize (tác giả không trả phí 99 USD/năm), nên lần đầu macOS sẽ chặn. Mở app một lần, bấm **Xong**, rồi vào **Cài đặt hệ thống → Quyền riêng tư & Bảo mật**, kéo xuống và bấm **Vẫn mở** cạnh dòng nói về 1-Min FreeSpace. Từ lần sau mở bình thường.

**Cách 2: tự build từ mã nguồn** (không bị macOS chặn)

```bash
xcode-select --install          # nếu máy chưa có Command Line Tools
git clone https://github.com/thanhhasensei/1min-freespace.git
cd 1min-freespace
./build.sh
open "build/1-Min FreeSpace.app"
```

Lần build đầu, `build.sh` tạo một chứng chỉ tự ký **chỉ nằm trong thư mục `Signing/` của repo**. Nhờ vậy macOS nhận ra mọi bản build là cùng một app và không bắt cấp lại quyền. Muốn bỏ bước này: `SIGN=adhoc ./build.sh`.

### Cấp quyền Full Disk Access

Để quét được Thùng rác, Mail, Safari… vào **Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Truy cập toàn bộ ổ đĩa**, bật **1-Min FreeSpace**, rồi mở lại app. Không cấp thì app vẫn chạy, chỉ quét được ít hơn.

### Yêu cầu

macOS 14 Sonoma trở lên, Mac chip Apple hoặc Intel.

### Thêm app cần dọn

Mỗi "công thức" dọn là một mục trong [`Sources/FreeSpace/Rules.swift`](Sources/FreeSpace/Rules.swift): đường dẫn, mức an toàn, mô tả hai thứ tiếng, và app cần tắt trước khi dọn. Rất hoan nghênh pull request thêm app mới.

---

## English

A small, open-source macOS app that shows where your disk space went and cleans it up safely. Vietnamese and English interface.

### Features

| Tab | What it does |
|---|---|
| **Overview** | Everything at a glance on launch: how much you can clean, disk space, a treemap of your storage, junk to remove and items to review. Warns when less than 15% is free |
| **Clean up** | Caches and junk from CapCut, Zalo, Cốc Cốc, Safari, Chrome, Telegram, Messenger, Zoom, Mail, Xcode, pip, Homebrew, `.dmg`/`.pkg` installers, old Downloads… Each item is labeled 🟢 Safe / 🟡 Review, with a per-file view |
| **Uninstall apps** | Removes an app together with all the data it created in `~/Library` |
| **Uninstalled apps** | Finds leftovers of apps you deleted long ago |
| **Large files** | Big or long-unopened files, filtered by size, type and last-opened date |
| **Duplicates** | Byte-for-byte comparison (SHA-256); at least one copy in each group is always kept |
| **Explore storage** | Browse folders by size; three-finger swipe to go back |

### Safety first

- **Nothing is deleted directly.** Everything goes to the Trash and can be restored. Only "Empty Trash" deletes permanently, and it always asks first.
- An app must be quit before its data is cleaned.
- Data from apps used in the last 90 days is flagged in red.
- CapCut project folders are skipped when looking for duplicates (removing files would break the project).
- **No data ever leaves your Mac.** No networking, no tracking, no ads.

### Install

**Option 1: download the prebuilt app**

1. Download `1-Min-FreeSpace-x.y.z.zip` from [Releases](https://github.com/thanhhasensei/1min-freespace/releases), unzip it, and drag `1-Min FreeSpace.app` into **Applications**.
2. The app is not notarized by Apple, so macOS blocks it the first time. Open it once, click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the 1-Min FreeSpace message. After that it opens normally.

**Option 2: build from source** (macOS will not block it)

```bash
xcode-select --install          # if Command Line Tools are not installed
git clone https://github.com/thanhhasensei/1min-freespace.git
cd 1min-freespace
./build.sh
open "build/1-Min FreeSpace.app"
```

On the first build, `build.sh` creates a self-signed certificate that **lives only in the repo's `Signing/` folder**. This lets macOS recognize every build as the same app, so permissions are kept. To skip it: `SIGN=adhoc ./build.sh`.

### Full Disk Access

To scan the Trash, Mail, Safari and similar folders, open **System Settings → Privacy & Security → Full Disk Access**, turn on **1-Min FreeSpace**, then reopen the app. Without it the app still works but sees less.

### Requirements

macOS 14 Sonoma or later, Apple silicon or Intel.

### Adding an app to clean

Each cleaning "recipe" is one entry in [`Sources/FreeSpace/Rules.swift`](Sources/FreeSpace/Rules.swift): a path, a safety level, a description in both languages, and the app to quit first. Pull requests adding new apps are welcome.

### License

[MIT](LICENSE)
