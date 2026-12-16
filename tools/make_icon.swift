// Desenha o ícone do RAMpage e gera Resources/AppIcon.icns.
// Uso: swift tools/make_icon.swift   (precisa só das Command Line Tools)
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let previewOnly = CommandLine.arguments.contains("--preview")

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
        blue: CGFloat(hex & 0xff) / 255, alpha: alpha
    )
}

/// Desenho em 1024×1024, na grade de ícones do macOS (corpo de 824 pt com 100 pt de margem):
/// um painel circular de vidro com anéis neon, chip de CPU no centro, leituras de CPU e RAM e a
/// lateral direita destruída, com o vidro rachado e estilhaços voando.
func drawIcon() {
    let cg = NSGraphicsContext.current!.cgContext
    let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)
    let center = NSPoint(x: 512, y: 512)
    let cyan = color(0x35E0FF), orange = color(0xFF7A1A), amber = color(0xFFC21A), red = color(0xFF3B30), magenta = color(0xE040FB)

    // Fundo: quase preto, com um brilho azulado no meio.
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.4)
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.shadowBlurRadius = 24
    shadow.set()
    color(0x07090D).setFill()
    squircle.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    squircle.addClip()
    NSGradient(colors: [color(0x3A4656), color(0x1B222C)])!.draw(in: squircle, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    func point(_ degrees: CGFloat, _ r: CGFloat) -> NSPoint {
        let radians = degrees * .pi / 180
        return NSPoint(x: center.x + cos(radians) * r, y: center.y + sin(radians) * r)
    }
    /// Arco com brilho neon. Ângulos em graus, sentido anti-horário a partir da direita.
    func neonArc(_ r: CGFloat, from start: CGFloat, to end: CGFloat, width: CGFloat, _ tint: NSColor, glow: CGFloat = 18) {
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: r, startAngle: start, endAngle: end)
        arc.lineWidth = width
        arc.lineCapStyle = .butt
        NSGraphicsContext.saveGraphicsState()
        let light = NSShadow()
        light.shadowColor = tint.withAlphaComponent(0.9)
        light.shadowBlurRadius = glow
        light.shadowOffset = .zero
        light.set()
        tint.setStroke()
        arc.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    // Tudo do painel numa camada, para a mordida recortar só ele.
    cg.beginTransparencyLayer(auxiliaryInfo: nil)

    // Aro de vidro escuro.
    let rim = NSBezierPath(ovalIn: NSRect(x: center.x - 400, y: center.y - 400, width: 800, height: 800))
    NSGradient(colors: [color(0x2B3340), color(0x05070A), color(0x1A2028)])!.draw(in: rim, angle: -60)
    let face = NSBezierPath(ovalIn: NSRect(x: center.x - 372, y: center.y - 372, width: 744, height: 744))
    NSGradient(colors: [color(0x0C1218), color(0x03050A)])!.draw(in: face, relativeCenterPosition: .zero)

    // Anel externo ciano, em trechos.
    for (start, end) in [(CGFloat(100), CGFloat(170)), (185, 250), (262, 330), (345, 385)] {
        neonArc(350, from: start, to: end, width: 8, cyan)
    }
    // Trechos laranja mais grossos, por dentro.
    for (start, end) in [(CGFloat(120), CGFloat(160)), (200, 236), (280, 300), (318, 352)] {
        neonArc(326, from: start, to: end, width: 16, orange)
    }

    // Anel segmentado: 72 marcas acesas até 88% (verde → amarelo → vermelho), apagadas depois.
    let segments = 72
    for i in 0..<segments {
        let fraction = CGFloat(i) / CGFloat(segments)
        let degrees = 225 - fraction * 360
        let lit = fraction < 0.88
        let tint: NSColor = fraction < 0.5 ? color(0x30D158) : fraction < 0.7 ? amber : fraction < 0.8 ? orange : red
        let mark = NSBezierPath()
        mark.move(to: point(degrees, 270))
        mark.line(to: point(degrees, i % 6 == 0 ? 304 : 296))
        mark.lineWidth = i % 6 == 0 ? 9 : 6
        NSGraphicsContext.saveGraphicsState()
        if lit {
            let light = NSShadow()
            light.shadowColor = tint.withAlphaComponent(0.8)
            light.shadowBlurRadius = 10
            light.set()
        }
        (lit ? tint : NSColor.white.withAlphaComponent(0.12)).setStroke()
        mark.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    // Anel fino interno e marcadores quadrados.
    neonArc(250, from: 0, to: 360, width: 4, cyan.withAlphaComponent(0.7), glow: 10)
    for (degrees, tint) in [(CGFloat(90), amber), (180, red), (270, amber), (0, amber)] {
        let p = point(degrees, 372)
        NSGraphicsContext.saveGraphicsState()
        let light = NSShadow()
        light.shadowColor = tint
        light.shadowBlurRadius = 14
        light.set()
        tint.setFill()
        NSBezierPath(roundedRect: NSRect(x: p.x - 18, y: p.y - 13, width: 36, height: 26), xRadius: 4, yRadius: 4).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    // Chip de CPU no centro, com trilhas saindo para os quatro lados.
    let chip = NSRect(x: center.x - 92, y: center.y - 92, width: 184, height: 184)
    for side in 0..<4 {
        for k in 0..<5 {
            let offset = -64 + CGFloat(k) * 32
            let (from, to): (NSPoint, NSPoint) = switch side {
            case 0: (NSPoint(x: chip.minX, y: center.y + offset), NSPoint(x: chip.minX - 34, y: center.y + offset))
            case 1: (NSPoint(x: chip.maxX, y: center.y + offset), NSPoint(x: chip.maxX + 34, y: center.y + offset))
            case 2: (NSPoint(x: center.x + offset, y: chip.minY), NSPoint(x: center.x + offset, y: chip.minY - 34))
            default: (NSPoint(x: center.x + offset, y: chip.maxY), NSPoint(x: center.x + offset, y: chip.maxY + 34))
            }
            let pin = NSBezierPath()
            pin.move(to: from)
            pin.line(to: to)
            pin.lineWidth = 9
            pin.lineCapStyle = .round
            color(0xC9D3DD, 0.75).setStroke()
            pin.stroke()
        }
    }
    let chipPath = NSBezierPath(roundedRect: chip, xRadius: 22, yRadius: 22)
    NSGradient(colors: [color(0x2C3440), color(0x11161D)])!.draw(in: chipPath, angle: -90)
    cyan.withAlphaComponent(0.8).setStroke()
    chipPath.lineWidth = 5
    chipPath.stroke()
    let core = NSBezierPath(roundedRect: chip.insetBy(dx: 42, dy: 42), xRadius: 12, yRadius: 12)
    NSGraphicsContext.saveGraphicsState()
    let coreGlow = NSShadow()
    coreGlow.shadowColor = magenta
    coreGlow.shadowBlurRadius = 24
    coreGlow.set()
    NSGradient(colors: [magenta, color(0x7C4DFF)])!.draw(in: core, angle: -45)
    NSGraphicsContext.restoreGraphicsState()

    // Leituras digitais: CPU em cima, RAM embaixo.
    func readout(_ text: String, y: CGFloat, _ tint: NSColor) {
        let font = NSFont.monospacedSystemFont(ofSize: 54, weight: .bold)
        let glow = NSShadow()
        glow.shadowColor = tint
        glow.shadowBlurRadius = 14
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: tint, .shadow: glow, .kern: 2]
        let size = (text as NSString).size(withAttributes: attributes)
        (text as NSString).draw(at: NSPoint(x: center.x - size.width / 2, y: y), withAttributes: attributes)
    }
    readout("CPU 87%", y: center.y + 150, amber)
    readout("RAM 92%", y: center.y - 206, cyan)

    // Lateral destruída: os anéis terminam numa borda irregular, como se tivessem se partido.
    let brokenEdge: [(CGFloat, CGFloat)] = [
        (66, 430), (60, 360), (53, 318), (47, 334), (40, 286), (33, 304), (26, 258), (19, 282),
        (11, 246), (4, 270), (-3, 252), (-10, 288), (-17, 266), (-24, 312), (-31, 300), (-38, 360), (-44, 430),
    ]
    let cut = NSBezierPath()
    cut.move(to: point(brokenEdge[0].0, brokenEdge[0].1))
    for (degrees, r) in brokenEdge.dropFirst() { cut.line(to: point(degrees, r)) }
    cut.line(to: point(-44, 700))
    cut.line(to: point(66, 700))
    cut.close()
    cg.setBlendMode(.clear)
    cg.addPath(cut.cgPath)
    cg.fillPath()
    cg.setBlendMode(.normal)
    cg.endTransparencyLayer()

    // Reflexo do vidro no alto, à esquerda.
    NSGraphicsContext.saveGraphicsState()
    let glare = NSBezierPath()
    glare.appendArc(withCenter: center, radius: 382, startAngle: 105, endAngle: 175)
    glare.appendArc(withCenter: NSPoint(x: center.x + 30, y: center.y - 30), radius: 330, startAngle: 175, endAngle: 105, clockwise: true)
    glare.close()
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.14), NSColor.white.withAlphaComponent(0)])!.draw(in: glare, angle: -45)
    NSGraphicsContext.restoreGraphicsState()

    // Rachaduras no vidro, partindo do ponto do impacto.
    let impact = point(11, 250)
    var seed: UInt64 = 7
    func random() -> CGFloat {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
    }
    for direction in [148, 176, 204, 128] as [CGFloat] {
        let crack = NSBezierPath()
        crack.move(to: impact)
        var here = impact
        var heading = direction
        let steps = 3
        for step in 1...steps {
            heading += (random() - 0.5) * 26
            let length = 30 - CGFloat(step) * 5 + random() * 10
            here = NSPoint(x: here.x + cos(heading * .pi / 180) * length, y: here.y + sin(heading * .pi / 180) * length)
            crack.line(to: here)
        }
        crack.lineWidth = 3.5
        crack.lineJoinStyle = .miter
        crack.lineCapStyle = .round
        NSColor.white.withAlphaComponent(0.45).setStroke()
        crack.stroke()
    }

    // Estilhaços voando para fora, com as cores dos anéis, cada vez menores e mais longe.
    let palette = [cyan, orange, amber, red, cyan, orange, color(0x30D158), amber]
    for i in 0..<22 {
        let degrees = -40 + random() * 100
        let distance = 300 + random() * 110
        let size = 24 - CGFloat(i) * 0.8 + random() * 6
        let piece = point(degrees, distance)
        // Só dentro do corpo do ícone.
        guard body.insetBy(dx: 26, dy: 26).contains(piece) else { continue }
        let turn = random() * 360
        let shard = NSBezierPath()
        let corners = 3 + Int(random() * 2)
        for k in 0..<corners {
            let a = (turn + CGFloat(k) * 360 / CGFloat(corners) + random() * 30) * .pi / 180
            let r = size * (0.6 + random() * 0.5)
            let p = NSPoint(x: piece.x + cos(a) * r, y: piece.y + sin(a) * r)
            if k == 0 { shard.move(to: p) } else { shard.line(to: p) }
        }
        shard.close()
        let tint = palette[i % palette.count]
        NSGraphicsContext.saveGraphicsState()
        let light = NSShadow()
        light.shadowColor = tint
        light.shadowBlurRadius = 12
        light.set()
        tint.withAlphaComponent(1 - CGFloat(i) * 0.03).setFill()
        shard.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}

func png(size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: 1024, height: 1024)
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    context.imageInterpolation = .high
    NSGraphicsContext.current = context
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
if previewOnly {
    let out = URL(fileURLWithPath: CommandLine.arguments.last!)
    try! png(size: 1024).write(to: out)
    print("Prévia: \(out.path)")
    exit(0)
}

let iconset = fm.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! png(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try! png(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let output = root.appendingPathComponent("Resources/AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try! iconutil.run()
iconutil.waitUntilExit()
try? fm.removeItem(at: iconset)
print(iconutil.terminationStatus == 0 ? "Ícone: \(output.path)" : "iconutil falhou")
