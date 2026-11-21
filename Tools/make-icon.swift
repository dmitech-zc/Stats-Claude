// Генерирует иконку приложения 1024×1024 (PNG).
// Использование: swift Tools/make-icon.swift <out.png>
import AppKit

let S: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func lerp(_ a: NSColor, _ b: NSColor, _ t: CGFloat) -> NSColor {
    let a = a.usingColorSpace(.sRGB)!, b = b.usingColorSpace(.sRGB)!
    return NSColor(srgbRed: a.redComponent + (b.redComponent - a.redComponent) * t,
                   green: a.greenComponent + (b.greenComponent - a.greenComponent) * t,
                   blue: a.blueComponent + (b.blueComponent - a.blueComponent) * t,
                   alpha: a.alphaComponent + (b.alphaComponent - a.alphaComponent) * t)
}

/// Цвет в точке t (0…1) многоцветного градиента.
func gradientColor(_ stops: [NSColor], _ t: CGFloat) -> NSColor {
    let t = min(max(t, 0), 1) * CGFloat(stops.count - 1)
    let i = min(Int(t), stops.count - 2)
    return lerp(stops[i], stops[i + 1], t - CGFloat(i))
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
let cs = CGColorSpace(name: CGColorSpace.sRGB)!

// MARK: Основа — «сквиркл» по сетке macOS (824 pt, радиус ~185)
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: rgb(0x000000, 0.45).cgColor)
ctx.addPath(bodyPath)
ctx.setFillColor(rgb(0x14172B).cgColor)
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()
// Вертикальный градиент: глубокий индиго → почти чёрный.
let bg = CGGradient(colorsSpace: cs, colors: [rgb(0x2E3166).cgColor, rgb(0x171A33).cgColor, rgb(0x0C0E1C).cgColor] as CFArray,
                    locations: [0, 0.55, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
// Тёплое свечение сверху слева и холодное снизу справа.
let warm = CGGradient(colorsSpace: cs, colors: [rgb(0xFF8A4C, 0.22).cgColor, rgb(0xFF8A4C, 0).cgColor] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(warm, startCenter: CGPoint(x: 250, y: 860), startRadius: 0,
                       endCenter: CGPoint(x: 250, y: 860), endRadius: 560, options: [])
let cool = CGGradient(colorsSpace: cs, colors: [rgb(0x4FC3F7, 0.22).cgColor, rgb(0x4FC3F7, 0).cgColor] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(cool, startCenter: CGPoint(x: 820, y: 170), startRadius: 0,
                       endCenter: CGPoint(x: 820, y: 170), endRadius: 520, options: [])
ctx.restoreGState()

// Тонкий блик по краю.
ctx.saveGState()
ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 2, dy: 2), cornerWidth: 183, cornerHeight: 183, transform: nil))
ctx.setStrokeColor(rgb(0xFFFFFF, 0.14).cgColor)
ctx.setLineWidth(3)
ctx.strokePath()
ctx.restoreGState()

// MARK: Кольца прогресса
let c = CGPoint(x: 512, y: 512)

func track(radius r: CGFloat, width w: CGFloat) {
    ctx.saveGState()
    ctx.addArc(center: c, radius: r, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.09).cgColor)
    ctx.setLineWidth(w)
    ctx.strokePath()
    ctx.restoreGState()
}

/// Дуга от 12 часов по часовой стрелке с градиентом вдоль дуги и свечением.
func progress(radius r: CGFloat, width w: CGFloat, fraction: CGFloat, colors: [NSColor]) {
    let start = CGFloat.pi / 2
    let total = fraction * .pi * 2
    let steps = 360
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 34, color: gradientColor(colors, 0.6).withAlphaComponent(0.55).cgColor)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setLineWidth(w)
    ctx.setLineCap(.butt)
    for i in 0..<steps {
        let t0 = CGFloat(i) / CGFloat(steps), t1 = CGFloat(i + 1) / CGFloat(steps)
        ctx.addArc(center: c, radius: r, startAngle: start - total * t0, endAngle: start - total * t1 - 0.004, clockwise: true)
        ctx.setStrokeColor(gradientColor(colors, t0).cgColor)
        ctx.strokePath()
    }
    // Скруглённые концы.
    for (t, angle) in [(CGFloat(0), start), (CGFloat(1), start - total)] {
        let p = CGPoint(x: c.x + r * cos(angle), y: c.y + r * sin(angle))
        ctx.setFillColor(gradientColor(colors, t).cgColor)
        ctx.fillEllipse(in: CGRect(x: p.x - w / 2, y: p.y - w / 2, width: w, height: w))
    }
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

// Внешнее кольцо — неделя (фиолетовый → голубой), внутреннее — 5 часов (зелёный → янтарный → коралловый).
track(radius: 300, width: 62)
progress(radius: 300, width: 62, fraction: 0.70, colors: [rgb(0x8B5CF6), rgb(0x6366F1), rgb(0x38BDF8)])
track(radius: 212, width: 62)
progress(radius: 212, width: 62, fraction: 0.58, colors: [rgb(0x34D399), rgb(0xFBBF24), rgb(0xFB7A45)])

// MARK: Циферблат в центре
let face: CGFloat = 150
ctx.saveGState()
let faceGrad = CGGradient(colorsSpace: cs, colors: [rgb(0xFFFFFF, 0.10).cgColor, rgb(0xFFFFFF, 0.02).cgColor] as CFArray, locations: [0, 1])!
ctx.addEllipse(in: CGRect(x: c.x - face, y: c.y - face, width: face * 2, height: face * 2))
ctx.clip()
ctx.drawLinearGradient(faceGrad, start: CGPoint(x: c.x, y: c.y + face), end: CGPoint(x: c.x, y: c.y - face), options: [])
ctx.restoreGState()

// Деления: 12 штук, крупные на 12/3/6/9.
for i in 0..<12 {
    let a = CGFloat.pi / 2 - CGFloat(i) * .pi / 6
    let major = i % 3 == 0
    let r1: CGFloat = major ? 112 : 122, r2: CGFloat = 134
    ctx.move(to: CGPoint(x: c.x + r1 * cos(a), y: c.y + r1 * sin(a)))
    ctx.addLine(to: CGPoint(x: c.x + r2 * cos(a), y: c.y + r2 * sin(a)))
    ctx.setStrokeColor(rgb(0xFFFFFF, major ? 0.75 : 0.35).cgColor)
    ctx.setLineWidth(major ? 10 : 6)
    ctx.setLineCap(.round)
    ctx.strokePath()
}

// Стрелки: часовая на ~10, минутная на ~2.
func hand(angleDeg: CGFloat, length: CGFloat, width: CGFloat, color: NSColor) {
    let a = angleDeg * .pi / 180
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: rgb(0x000000, 0.5).cgColor)
    ctx.move(to: c)
    ctx.addLine(to: CGPoint(x: c.x + length * cos(a), y: c.y + length * sin(a)))
    ctx.setStrokeColor(color.cgColor)
    ctx.setLineWidth(width)
    ctx.setLineCap(.round)
    ctx.strokePath()
    ctx.restoreGState()
}
hand(angleDeg: 150, length: 70, width: 18, color: rgb(0xFFFFFF))
hand(angleDeg: 30, length: 100, width: 12, color: rgb(0xFFFFFF, 0.92))

// Центр.
ctx.setFillColor(rgb(0xFB7A45).cgColor)
ctx.fillEllipse(in: CGRect(x: c.x - 17, y: c.y - 17, width: 34, height: 34))
ctx.setFillColor(rgb(0xFFFFFF).cgColor)
ctx.fillEllipse(in: CGRect(x: c.x - 7, y: c.y - 7, width: 14, height: 14))

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
