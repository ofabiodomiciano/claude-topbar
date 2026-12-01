import Cocoa

// Gera as imagens do README com o mesmo código de desenho do app (Mascot.swift).
// Uso: tools/readme-art/render.sh

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs"
let S: CGFloat = 2   // retina

// MARK: Canvas

func render(_ w: CGFloat, _ h: CGFloat, to path: String, _ draw: (CGContext) -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * S), pixelsHigh: Int(h * S),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let base = NSGraphicsContext(bitmapImageRep: rep)!
    let c = base.cgContext
    c.translateBy(x: 0, y: h * S)
    c.scaleBy(x: S, y: -S)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    draw(c)
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

func wallpaper(_ c: CGContext, _ r: CGRect) {
    let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        CGColor(srgbRed: 0.20, green: 0.17, blue: 0.36, alpha: 1),
        CGColor(srgbRed: 0.42, green: 0.36, blue: 0.62, alpha: 1),
        CGColor(srgbRed: 0.86, green: 0.55, blue: 0.47, alpha: 1),
    ] as CFArray, locations: [0, 0.55, 1])!
    c.saveGState(); c.clip(to: r)
    c.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.maxX, y: r.maxY), options: [])
    c.restoreGState()
}

func text(_ s: String, _ font: NSFont, _ color: NSColor, at p: CGPoint) -> CGFloat {
    let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
    a.draw(at: p)
    return a.size().width
}

func symbol(_ name: String, _ r: CGRect) {
    guard let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 14, weight: .regular).applying(.init(paletteColors: [.white]))) else { return }
    let sz = img.size
    let dst = CGRect(x: r.midX - sz.width / 2, y: r.midY - sz.height / 2, width: sz.width, height: sz.height)
    img.draw(in: dst, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

// MARK: Barra de menus

let barH: CGFloat = 34

/// Desenha a barra de menus e devolve o retângulo do item da TOPBAR.
@discardableResult
func menuBar(_ c: CGContext, width w: CGFloat, y: CGFloat = 0, scene: Scene, text t: String, model: String, appMenus: Bool = true) -> CGRect {
    c.setFillColor(CGColor(gray: 0.08, alpha: 0.55))
    c.fill(CGRect(x: 0, y: y, width: w, height: barH))
    // Lado esquerdo: menus de um app qualquer.
    var x: CGFloat = 18
    symbol("apple.logo", CGRect(x: x, y: y, width: 16, height: barH)); x += 34
    let menus: [String] = appMenus ? ["Terminal", "Shell", "Editar", "Visualizar", "Janela", "Ajuda"] : ["Terminal"]
    for (i, m) in menus.enumerated() {
        x += text(m, .systemFont(ofSize: 13.5, weight: i == 0 ? .bold : .regular), .white, at: CGPoint(x: x, y: y + 8)) + 20
    }
    // Lado direito: relógio e ícones do sistema.
    let clock = "Ter. 1 14:32"
    let cw = NSAttributedString(string: clock, attributes: [.font: NSFont.systemFont(ofSize: 13.5)]).size().width
    var rx = w - 16 - cw
    _ = text(clock, .systemFont(ofSize: 13.5), .white, at: CGPoint(x: rx, y: y + 8))
    for s in ["switch.2", "magnifyingglass", "wifi", "battery.75percent"] {
        rx -= 32; symbol(s, CGRect(x: rx, y: y, width: 26, height: barH))
    }
    // Item da TOPBAR (mesmo layout do BarImage do app).
    let h = barH - 3
    let mascotW = round(h * 1.35)
    let tf = NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .medium)
    let bf = NSFont.systemFont(ofSize: 11, weight: .semibold)
    let tw = t.isEmpty ? 0 : ceil(NSAttributedString(string: t, attributes: [.font: tf]).size().width) + 8
    let bw = model.isEmpty ? 0 : ceil(NSAttributedString(string: model, attributes: [.font: bf]).size().width) + 12
    let gap: CGFloat = model.isEmpty ? 0 : 8
    let itemW = mascotW + gap + bw + tw
    let ix = rx - 22 - itemW
    let iy = y + 1.5
    Renderer.draw(c, bounds: CGRect(x: ix, y: iy, width: mascotW, height: h), scene: scene, compact: true)
    if bw > 0 {
        let r = CGRect(x: ix + mascotW + gap, y: iy + (h - 17) / 2, width: bw, height: 17)
        NSColor(white: 1, alpha: 0.16).setFill()
        NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5).fill()
        let s = NSAttributedString(string: model, attributes: [.font: bf, .foregroundColor: NSColor.white])
        s.draw(at: CGPoint(x: r.minX + 6, y: r.midY - s.size().height / 2))
    }
    if tw > 0 {
        let col: NSColor = scene.mood == .waiting ? .systemOrange : .white
        let s = NSAttributedString(string: t, attributes: [.font: tf, .foregroundColor: col])
        s.draw(at: CGPoint(x: ix + mascotW + gap + bw + 8, y: iy + (h - s.size().height) / 2))
    }
    return CGRect(x: ix - 8, y: y, width: itemW + 16, height: barH)
}

// MARK: Balão

func card(_ c: CGContext, centerX: CGFloat, top: CGFloat, scene: Scene, title: String, body: String, titleColor: NSColor = .white) {
    let w: CGFloat = 400, h: CGFloat = 80
    let r = CGRect(x: centerX - w / 2, y: top, width: w, height: h)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: 10), blur: 30, color: CGColor(gray: 0, alpha: 0.45))
    NSColor(srgbRed: 0.16, green: 0.15, blue: 0.20, alpha: 0.94).setFill()
    NSBezierPath(roundedRect: r, xRadius: 16, yRadius: 16).fill()
    c.restoreGState()
    NSColor(white: 1, alpha: 0.10).setStroke()
    NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 16, yRadius: 16).stroke()
    Renderer.draw(c, bounds: CGRect(x: r.minX + 14, y: r.minY + 16, width: 66, height: 48), scene: scene, compact: true)
    _ = text(title, .systemFont(ofSize: 15, weight: .semibold), titleColor, at: CGPoint(x: r.minX + 92, y: r.minY + 18))
    _ = text(body, .systemFont(ofSize: 12.5), NSColor(white: 1, alpha: 0.6), at: CGPoint(x: r.minX + 92, y: r.minY + 42))
    _ = text("✕", .systemFont(ofSize: 11, weight: .bold), NSColor(white: 1, alpha: 0.35), at: CGPoint(x: r.maxX - 24, y: r.minY + 8))
}

func scene(_ m: Mood, _ t: Double) -> Scene { Scene(mood: m, t: t, title: "", subtitle: "") }

// MARK: Imagens

// 1) Capa: barra trabalhando + balão de "terminou".
render(1100, 150, to: "\(out)/capa.png") { c in
    wallpaper(c, CGRect(x: 0, y: 0, width: 1100, height: 150))
    let item = menuBar(c, width: 1100, scene: scene(.done, 2.6), text: "Feito! Terminou em 3m 12s", model: "Opus 5.5")
    card(c, centerX: item.midX, top: barH + 10, scene: scene(.done, 4.2), title: "Claude terminou!",
         body: "Terminou em 3m 12s · meu-projeto · Opus 5.5")
}

// 2) Os quatro estados.
let states: [(Mood, Double, String)] = [
    (.idle, 0.4, "Pronto"),
    (.working, 1.1, "Forjando... Rodando comando · 1m 12s"),
    (.waiting, 0.6, "Precisa de você"),
    (.done, 4.2, "Feito! Terminou em 3m 12s"),
]
render(1100, CGFloat(states.count) * (barH + 14) + 14, to: "\(out)/estados.png") { c in
    wallpaper(c, CGRect(x: 0, y: 0, width: 1100, height: 400))
    for (i, s) in states.enumerated() {
        menuBar(c, width: 1100, y: 14 + CGFloat(i) * (barH + 14), scene: scene(s.0, s.1), text: s.2, model: "Opus 5.5")
    }
}

// 3) Balão de permissão.
render(1100, 140, to: "\(out)/permissao.png") { c in
    wallpaper(c, CGRect(x: 0, y: 0, width: 1100, height: 140))
    let item = menuBar(c, width: 1100, scene: scene(.waiting, 0.6), text: "Precisa de você", model: "Sonnet 5.5")
    card(c, centerX: item.midX, top: barH + 10, scene: scene(.waiting, 1.4), title: "Claude precisa de você",
         body: "Claude está pedindo permissão · api · Sonnet 5.5", titleColor: .systemOrange)
}

// 4) Quadros da animação trabalhando (viram GIF no render.sh).
let verbs = ["Forjando", "Matutando", "Garimpando"]
let fm = FileManager.default
try? fm.createDirectory(atPath: "\(out)/frames", withIntermediateDirectories: true)
for f in 0..<120 {
    let t = Double(f) / 20
    let dots = String(repeating: ".", count: Int(t * 2.5) % 4).padding(toLength: 3, withPad: " ", startingAt: 0)
    let verb = verbs[min(verbs.count - 1, Int(t / 2))]
    let secs = 72 + Int(t)
    render(760, barH, to: String(format: "\(out)/frames/f%03d.png", f)) { c in
        wallpaper(c, CGRect(x: -340, y: -60, width: 1100, height: 250))
        menuBar(c, width: 760, scene: scene(.working, t), text: "\(verb)\(dots) Rodando comando · \(secs / 60)m \(secs % 60)s", model: "Opus 5.5", appMenus: false)
    }
}
print("ok")
