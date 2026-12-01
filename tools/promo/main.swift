import Cocoa

// Vídeo vertical (1080x1920) e post de feed (1080x1350) de divulgação do Claude TOPBAR,
// desenhados com o mesmo código do mascote do app. Uso: tools/promo/render.sh <pasta-de-saída>
//
// Roteiro (16 s, cortes na batida de 120 BPM):
//  0–2   gancho: "Seu Claude Code agora mora no topo da tela" + mascote
//  2–6   trabalhando: barra com o status + mascote martelando
//  6–10  precisa de você: barra laranja + balão
//  10–13 terminou: comemoração + balão "Claude terminou!"
//  13–16 chamada: grátis no GitHub, Mac e Windows, @ofabiodomiciano

let out = CommandLine.arguments[1]
let mode = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "video"
let S: CGFloat = 2

// MARK: Base

func render(_ w: CGFloat, _ h: CGFloat, to path: String, _ draw: (CGContext) -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * S), pixelsHigh: Int(h * S),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let c = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    c.translateBy(x: 0, y: h * S); c.scaleBy(x: S, y: -S)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    draw(c)
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
func ease(_ x: Double) -> CGFloat { let k = clamp(x); return CGFloat(1 - pow(1 - k, 3)) }
func back(_ x: Double) -> CGFloat { let k = clamp(x), c = 1.7; return CGFloat(1 + (c + 1) * pow(k - 1, 3) + c * pow(k - 1, 2)) }

func wallpaper(_ c: CGContext, _ r: CGRect, shift: CGFloat = 0) {
    let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        CGColor(srgbRed: 0.16, green: 0.13, blue: 0.30, alpha: 1),
        CGColor(srgbRed: 0.38, green: 0.31, blue: 0.58, alpha: 1),
        CGColor(srgbRed: 0.86, green: 0.55, blue: 0.47, alpha: 1),
    ] as CFArray, locations: [0, 0.55, 1])!
    c.drawLinearGradient(g, start: CGPoint(x: r.minX - shift, y: r.minY), end: CGPoint(x: r.maxX + shift, y: r.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

/// Texto centralizado (várias linhas) com opacidade e deslocamento vertical.
func headline(_ s: String, size: CGFloat, y: CGFloat, width: CGFloat, alpha: CGFloat = 1, dy: CGFloat = 0,
              color: NSColor = .white, weight: NSFont.Weight = .heavy) {
    let p = NSMutableParagraphStyle(); p.alignment = .center; p.lineHeightMultiple = 0.95
    let a = NSAttributedString(string: s, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color.withAlphaComponent(alpha), .paragraphStyle: p, .kern: -0.5])
    let h = a.boundingRect(with: NSSize(width: width - 60, height: 1000), options: [.usesLineFragmentOrigin]).height
    a.draw(with: NSRect(x: 30, y: y + dy, width: width - 60, height: h + 4), options: [.usesLineFragmentOrigin])
}

func mascot(_ c: CGContext, cx: CGFloat, bottom: CGFloat, height h: CGFloat, mood: Mood, t: Double, alpha: CGFloat = 1, scale: CGFloat = 1) {
    let hh = h * scale
    let w = hh * 2.2
    // O renderer põe o mascote à esquerda do retângulo: desloca para centralizar o corpo.
    let r = CGRect(x: cx - hh * 0.62, y: bottom - hh, width: w, height: hh)
    c.saveGState(); c.setAlpha(alpha)
    Renderer.draw(c, bounds: r, scene: Scene(mood: mood, t: t, title: "", subtitle: ""), compact: true)
    c.restoreGState()
}

/// A "barra" ampliada: pílula escura com mascote + selo do modelo + status.
func bar(_ c: CGContext, cx: CGFloat, y: CGFloat, mood: Mood, t: Double, text: String, model: String, alpha: CGFloat = 1, dy: CGFloat = 0) {
    let h: CGFloat = 50
    let tf = NSFont.monospacedDigitSystemFont(ofSize: 19, weight: .semibold)
    let bf = NSFont.systemFont(ofSize: 15, weight: .bold)
    let tw = ceil(NSAttributedString(string: text, attributes: [.font: tf]).size().width)
    let bw = ceil(NSAttributedString(string: model, attributes: [.font: bf]).size().width) + 16
    let mw: CGFloat = 58
    let total = 14 + mw + 10 + bw + 12 + tw + 18
    let r = CGRect(x: cx - total / 2, y: y + dy, width: total, height: h)
    c.saveGState(); c.setAlpha(alpha)
    c.setShadow(offset: CGSize(width: 0, height: 12), blur: 30, color: CGColor(gray: 0, alpha: 0.4))
    NSColor(srgbRed: 0.10, green: 0.09, blue: 0.13, alpha: 0.92).setFill()
    NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).fill()
    c.setShadow(offset: .zero, blur: 0, color: nil)
    Renderer.draw(c, bounds: CGRect(x: r.minX + 14, y: r.minY + 4, width: mw, height: h - 8),
                  scene: Scene(mood: mood, t: t, title: "", subtitle: ""), compact: true)
    let br = CGRect(x: r.minX + 14 + mw + 10, y: r.midY - 13, width: bw, height: 26)
    NSColor(white: 1, alpha: 0.16).setFill()
    NSBezierPath(roundedRect: br, xRadius: 7, yRadius: 7).fill()
    let bs = NSAttributedString(string: model, attributes: [.font: bf, .foregroundColor: NSColor.white])
    bs.draw(at: CGPoint(x: br.minX + 8, y: br.midY - bs.size().height / 2))
    let col: NSColor = mood == .waiting ? NSColor(srgbRed: 1, green: 0.6, blue: 0.2, alpha: 1) : .white
    let ts = NSAttributedString(string: text, attributes: [.font: tf, .foregroundColor: col])
    ts.draw(at: CGPoint(x: br.maxX + 12, y: r.midY - ts.size().height / 2))
    c.restoreGState()
}

func card(_ c: CGContext, cx: CGFloat, y: CGFloat, mood: Mood, t: Double, title: String, body: String,
          titleColor: NSColor = .white, alpha: CGFloat = 1, dy: CGFloat = 0) {
    let w: CGFloat = 460, h: CGFloat = 104
    let r = CGRect(x: cx - w / 2, y: y + dy, width: w, height: h)
    c.saveGState(); c.setAlpha(alpha)
    c.setShadow(offset: CGSize(width: 0, height: 14), blur: 36, color: CGColor(gray: 0, alpha: 0.45))
    NSColor(srgbRed: 0.15, green: 0.14, blue: 0.19, alpha: 0.96).setFill()
    NSBezierPath(roundedRect: r, xRadius: 22, yRadius: 22).fill()
    c.setShadow(offset: .zero, blur: 0, color: nil)
    Renderer.draw(c, bounds: CGRect(x: r.minX + 18, y: r.minY + 20, width: 88, height: 64),
                  scene: Scene(mood: mood, t: t, title: "", subtitle: ""), compact: true)
    NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 22, weight: .bold), .foregroundColor: titleColor])
        .draw(at: CGPoint(x: r.minX + 120, y: r.minY + 24))
    NSAttributedString(string: body, attributes: [.font: NSFont.systemFont(ofSize: 15.5), .foregroundColor: NSColor(white: 1, alpha: 0.62)])
        .draw(at: CGPoint(x: r.minX + 120, y: r.minY + 58))
    c.restoreGState()
}

func pill(_ c: CGContext, cx: CGFloat, y: CGFloat, text: String, size: CGFloat, fill: NSColor, color: NSColor = .white, alpha: CGFloat = 1, dy: CGFloat = 0) {
    let f = NSFont.systemFont(ofSize: size, weight: .bold)
    let s = NSAttributedString(string: text, attributes: [.font: f, .foregroundColor: color])
    let sz = s.size()
    let r = CGRect(x: cx - sz.width / 2 - 22, y: y + dy, width: sz.width + 44, height: sz.height + 20)
    c.saveGState(); c.setAlpha(alpha)
    fill.setFill(); NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()
    s.draw(at: CGPoint(x: r.minX + 22, y: r.minY + 10))
    c.restoreGState()
}

// MARK: Vídeo

let W: CGFloat = 540, H: CGFloat = 960
let verbs = ["Forjando", "Matutando", "Garimpando", "Martelando"]

func frame(_ c: CGContext, _ t: Double) {
    wallpaper(c, CGRect(x: 0, y: 0, width: W, height: H), shift: CGFloat(t * 6))
    let cx = W / 2

    if t < 2 {                                  // gancho
        let k = t
        headline("Seu Claude Code\nagora mora no\ntopo da tela", size: 50, y: 210, width: W, alpha: ease(k / 0.35), dy: 30 * (1 - ease(k / 0.35)))
        mascot(c, cx: cx, bottom: 690, height: 170, mood: .idle, t: k + 0.4, scale: back((k - 0.25) / 0.45))
    } else if t < 6 {                           // trabalhando
        let k = t - 2
        headline("Mostra o que ele\nestá fazendo", size: 44, y: 150, width: W, alpha: ease(k / 0.3), dy: 24 * (1 - ease(k / 0.3)))
        let secs = 72 + Int(k)
        let dots = String(repeating: ".", count: Int(k * 2.5) % 4).padding(toLength: 3, withPad: " ", startingAt: 0)
        bar(c, cx: cx, y: 330, mood: .working, t: k, text: "\(verbs[min(3, Int(k / 1.0))])\(dots) · \(secs / 60)m \(secs % 60)s",
            model: "Opus 5.5", alpha: ease((k - 0.15) / 0.3), dy: -16 * (1 - ease((k - 0.15) / 0.3)))
        mascot(c, cx: cx, bottom: 740, height: 190, mood: .working, t: k, alpha: ease((k - 0.3) / 0.3))
    } else if t < 10 {                          // precisa de você
        let k = t - 6
        headline("Avisa quando\nprecisa de você", size: 44, y: 150, width: W, alpha: ease(k / 0.3), dy: 24 * (1 - ease(k / 0.3)))
        bar(c, cx: cx, y: 330, mood: .waiting, t: k, text: "Precisa de você", model: "Opus 5.5", alpha: ease((k - 0.1) / 0.3))
        let a = ease((k - 0.7) / 0.35)
        card(c, cx: cx, y: 400, mood: .waiting, t: k, title: "Claude precisa de você",
             body: "Claude está pedindo permissão · api", titleColor: NSColor(srgbRed: 1, green: 0.6, blue: 0.2, alpha: 1),
             alpha: a, dy: -22 * (1 - back((k - 0.7) / 0.4)))
        mascot(c, cx: cx, bottom: 760, height: 160, mood: .waiting, t: k, alpha: ease((k - 0.2) / 0.3))
    } else if t < 13 {                          // terminou
        let k = t - 10
        headline("E comemora\nquando termina", size: 44, y: 150, width: W, alpha: ease(k / 0.3), dy: 24 * (1 - ease(k / 0.3)))
        bar(c, cx: cx, y: 330, mood: .done, t: k + 3.4, text: "Feito! Terminou em 3m 12s", model: "Opus 5.5", alpha: ease((k - 0.1) / 0.3))
        card(c, cx: cx, y: 400, mood: .done, t: k + 3.4, title: "Claude terminou!", body: "Terminou em 3m 12s · meu-projeto",
             alpha: ease((k - 0.4) / 0.35), dy: -22 * (1 - back((k - 0.4) / 0.4)))
        mascot(c, cx: cx, bottom: 790, height: 180, mood: .done, t: k, alpha: ease(k / 0.2))
    } else {                                    // chamada
        let k = t - 13
        headline("Grátis no GitHub", size: 48, y: 170, width: W, alpha: ease(k / 0.3), dy: 24 * (1 - ease(k / 0.3)))
        pill(c, cx: cx, y: 250, text: "Mac  e  Windows", size: 22, fill: NSColor(white: 1, alpha: 0.16), alpha: ease((k - 0.2) / 0.3))
        mascot(c, cx: cx, bottom: 520, height: 150, mood: .done, t: 3.4 + k, alpha: ease((k - 0.3) / 0.3), scale: back((k - 0.3) / 0.45))
        headline("github.com/ofabiodomiciano\n/claude-topbar", size: 22, y: 560, width: W, alpha: ease((k - 0.6) / 0.3), weight: .semibold)
        pill(c, cx: cx, y: 650, text: "Siga @ofabiodomiciano", size: 26, fill: NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1),
             alpha: ease((k - 0.9) / 0.3), dy: 16 * (1 - back((k - 0.9) / 0.4)))
    }
}

if mode == "video" {
    let fm = FileManager.default
    try? fm.createDirectory(atPath: out, withIntermediateDirectories: true)
    let fps = 30.0
    for f in 0..<Int(16 * fps) {
        render(W, H, to: String(format: "\(out)/f%04d.png", f)) { c in frame(c, Double(f) / fps) }
    }
} else {
    // Post de feed 1080x1350
    render(540, 675, to: out) { c in
        wallpaper(c, CGRect(x: 0, y: 0, width: 540, height: 675))
        headline("Seu Claude Code\nno topo da tela", size: 44, y: 60, width: 540)
        bar(c, cx: 270, y: 200, mood: .working, t: 1.1, text: "Forjando... · 1m 12s", model: "Opus 5.5")
        card(c, cx: 270, y: 280, mood: .done, t: 4.2, title: "Claude terminou!", body: "Terminou em 3m 12s · meu-projeto")
        mascot(c, cx: 270, bottom: 540, height: 110, mood: .done, t: 4.6)
        pill(c, cx: 270, y: 570, text: "Grátis · Mac e Windows · @ofabiodomiciano", size: 17, fill: NSColor(white: 0, alpha: 0.35))
    }
}
print("ok")
