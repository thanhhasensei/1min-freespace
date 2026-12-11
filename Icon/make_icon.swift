// Vẽ icon app 1-Min FreeSpace theo khung icon chuẩn của macOS (1024×1024).
// Dùng: swift make_icon.swift <variant: aurora|mint|night> <output.png>
import AppKit

let args = CommandLine.arguments
let variant = args.count > 1 ? args[1] : "aurora"
let output = args.count > 2 ? args[2] : "icon.png"

struct Palette {
    let top: NSColor, bottom: NSColor      // gradient nền
    let ring: [NSColor]                    // màu các phần của vòng dung lượng
    let glow: NSColor                      // quầng sáng sau tia lấp lánh
}

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let palettes: [String: Palette] = [
    // Xanh dương → tím: hiện đại, "xịn"
    "aurora": Palette(top: rgb(0x4F8BFF), bottom: rgb(0x6A2FE0),
                      ring: [rgb(0xFFFFFF), rgb(0xFFFFFF, 0.72), rgb(0xFFFFFF, 0.45)], glow: rgb(0xBFD4FF)),
    // Xanh ngọc: cảm giác "sạch sẽ"
    "mint": Palette(top: rgb(0x2FD6B5), bottom: rgb(0x0E7C9B),
                    ring: [rgb(0xFFFFFF), rgb(0xFFFFFF, 0.72), rgb(0xFFFFFF, 0.45)], glow: rgb(0xD9FFF6)),
    // Nền tối, vòng màu: kiểu app chuyên nghiệp
    "night": Palette(top: rgb(0x2A2F45), bottom: rgb(0x0F1220),
                     ring: [rgb(0x5AC8FA), rgb(0xAF52DE), rgb(0xFF9F0A)], glow: rgb(0x5AC8FA)),
]
let p = palettes[variant] ?? palettes["aurora"]!

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// Khung icon chuẩn macOS: 824×824 ở giữa, bo góc kiểu squircle (~185 px)
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let radius: CGFloat = 185
let squircle = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)

// Bóng đổ dưới icon
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
p.bottom.setFill()
squircle.fill()
ctx.restoreGState()

// Nền gradient chéo
ctx.saveGState()
squircle.addClip()
NSGradient(starting: p.top, ending: p.bottom)!.draw(in: body, angle: -60)

// Ánh sáng mềm từ trên xuống, không có cạnh cứng
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let soft = CGGradient(colorsSpace: space, colors: [NSColor.white.withAlphaComponent(0.22).cgColor,
                                                   NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
                      locations: [0, 1])!
ctx.drawRadialGradient(soft, startCenter: CGPoint(x: 380, y: 980), startRadius: 0,
                       endCenter: CGPoint(x: 380, y: 980), endRadius: 720, options: [])
// Viền sáng mảnh bên trong mép icon
NSColor.white.withAlphaComponent(0.18).setStroke()
let rim = NSBezierPath(roundedRect: body.insetBy(dx: 2, dy: 2), xRadius: radius - 2, yRadius: radius - 2)
rim.lineWidth = 4
rim.stroke()
ctx.restoreGState()

// Vòng biểu đồ dung lượng (donut), chừa một khoảng trống = "dung lượng được giải phóng"
let center = CGPoint(x: 512, y: 500)
let ringRadius: CGFloat = 245
let ringWidth: CGFloat = 84
let segments: [(start: CGFloat, end: CGFloat, color: NSColor)] = [
    (112, 222, p.ring[0]),
    (230, 300, p.ring[1]),
    (308, 362, p.ring[2]),
]
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: NSColor.black.withAlphaComponent(0.25).cgColor)
for seg in segments {
    let path = NSBezierPath()
    path.appendArc(withCenter: center, radius: ringRadius, startAngle: seg.start, endAngle: seg.end, clockwise: false)
    path.lineWidth = ringWidth
    path.lineCapStyle = .butt
    seg.color.setStroke()
    path.stroke()
}
ctx.restoreGState()

// Tia lấp lánh ở chỗ trống của vòng (góc trên bên phải): "đã dọn sạch"
func sparkle(at c: CGPoint, r: CGFloat, color: NSColor) {
    let path = NSBezierPath()
    let k: CGFloat = 0.18  // độ thon của cánh
    path.move(to: CGPoint(x: c.x, y: c.y + r))
    path.curve(to: CGPoint(x: c.x + r, y: c.y), controlPoint1: CGPoint(x: c.x + r * k, y: c.y + r * k),
               controlPoint2: CGPoint(x: c.x + r * k, y: c.y + r * k))
    path.curve(to: CGPoint(x: c.x, y: c.y - r), controlPoint1: CGPoint(x: c.x + r * k, y: c.y - r * k),
               controlPoint2: CGPoint(x: c.x + r * k, y: c.y - r * k))
    path.curve(to: CGPoint(x: c.x - r, y: c.y), controlPoint1: CGPoint(x: c.x - r * k, y: c.y - r * k),
               controlPoint2: CGPoint(x: c.x - r * k, y: c.y - r * k))
    path.curve(to: CGPoint(x: c.x, y: c.y + r), controlPoint1: CGPoint(x: c.x - r * k, y: c.y + r * k),
               controlPoint2: CGPoint(x: c.x - r * k, y: c.y + r * k))
    path.close()
    color.setFill()
    path.fill()
}

let mainSparkle = CGPoint(x: 512 + ringRadius * cos(57 * .pi / 180), y: 500 + ringRadius * sin(57 * .pi / 180))
// Quầng sáng
ctx.saveGState()
let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                      colors: [p.glow.withAlphaComponent(0.75).cgColor, p.glow.withAlphaComponent(0.25).cgColor,
                               p.glow.withAlphaComponent(0).cgColor] as CFArray,
                      locations: [0, 0.45, 1])!
ctx.drawRadialGradient(glow, startCenter: mainSparkle, startRadius: 0, endCenter: mainSparkle, endRadius: 190, options: [])
ctx.restoreGState()

ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 24, color: NSColor.white.withAlphaComponent(0.9).cgColor)
sparkle(at: mainSparkle, r: 118, color: .white)
sparkle(at: CGPoint(x: mainSparkle.x + 112, y: mainSparkle.y - 96), r: 44, color: NSColor.white.withAlphaComponent(0.95))
sparkle(at: CGPoint(x: mainSparkle.x - 108, y: mainSparkle.y + 92), r: 28, color: NSColor.white.withAlphaComponent(0.85))
ctx.restoreGState()

// Lõi giữa vòng: hình ổ đĩa tối giản
let diskRect = CGRect(x: 512 - 104, y: 500 - 70, width: 208, height: 140)
let disk = NSBezierPath(roundedRect: diskRect, xRadius: 30, yRadius: 30)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 12, color: NSColor.black.withAlphaComponent(0.25).cgColor)
NSColor.white.withAlphaComponent(variant == "night" ? 0.92 : 0.95).setFill()
disk.fill()
ctx.restoreGState()
// Đèn và khe của ổ đĩa
(variant == "night" ? p.ring[0] : p.bottom).setFill()
NSBezierPath(ovalIn: CGRect(x: diskRect.maxX - 62, y: diskRect.minY + 31, width: 30, height: 30)).fill()
let slot = NSBezierPath(roundedRect: CGRect(x: diskRect.minX + 34, y: diskRect.minY + 38, width: 96, height: 16),
                        xRadius: 7, yRadius: 7)
(variant == "night" ? p.top : p.top.withAlphaComponent(0.55)).setFill()
slot.fill()

image.unlockFocus()

let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
