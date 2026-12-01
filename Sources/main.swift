import Cocoa
import QuartzCore

// Claude TOPBAR — um mascote na barra de menus do Mac que mostra o que o Claude Code está fazendo.
// Clique: vai para a sessão. Clique direito (ou ⌥/⌃ + clique): menu com detalhes e opções.

final class TopBar: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let store = SessionStore()
    var item: NSStatusItem!
    let menu = NSMenu()
    lazy var card = Card { [weak self] in self.map { Words.scene($0.store) } ?? Scene(mood: .idle, t: 0, title: "", subtitle: "") }

    private var width: CGFloat = 0
    private var widthKey = ""
    private var lastInstagramCheck = Date.distantPast

    // MARK: Preferências

    enum TextMode: String { case always, active, never }
    private let prefs = UserDefaults.standard
    var textMode: TextMode {
        get { TextMode(rawValue: prefs.string(forKey: "textMode") ?? "") ?? .always }
        set { prefs.set(newValue.rawValue, forKey: "textMode"); widthKey = "" }
    }
    var showModel: Bool {
        get { prefs.object(forKey: "showModel") as? Bool ?? true }
        set { prefs.set(newValue, forKey: "showModel"); widthKey = "" }
    }
    var showCards: Bool {
        get { prefs.object(forKey: "showCards") as? Bool ?? true }
        set { prefs.set(newValue, forKey: "showCards") }
    }

    // MARK: Início

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "ClaudeTopBar"
        if let b = item.button {
            b.imagePosition = .imageOnly
            b.imageScaling = .scaleNone
            b.target = self
            b.action = #selector(clicked)
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        menu.delegate = self
        store.onMoodChange = { [weak self] m in self?.moodChanged(m) }
        store.refresh(force: true)
        let timer = Timer(timeInterval: 1.0 / 20, repeats: true) { [weak self] _ in self?.frame() }
        RunLoop.main.add(timer, forMode: .common)
        frame()
    }

    // MARK: Quadro a quadro

    private func frame() {
        store.refresh()
        card.tick()
        guard let b = item.button else { return }
        let scene = Words.scene(store)
        let showText = textMode == .always || (textMode == .active && scene.mood != .idle)
        let text = showText ? Words.bar(scene) : ""
        let model = showModel ? (store.details().0?.modelName ?? "") : ""
        let h = max(22, NSStatusBar.system.thickness - 3)
        let img = BarImage.make(scene: scene, text: text, model: model, height: h, appearance: b.effectiveAppearance)
        b.image = img

        // Dentro do mesmo estado a largura só cresce (o item não treme a cada verbo novo).
        let key = "\(scene.mood)|\(text.isEmpty)|\(model)"
        width = key == widthKey ? max(width, img.size.width) : img.size.width
        widthKey = key
        item.length = width + 16

        maybeAskInstagram()
    }

    private func moodChanged(_ m: Mood) {
        switch m {
        case .done where showCards:
            let s = Words.scene(store)
            card.show(kind: "status", under: item.button, title: "Claude terminou!", body: subtitle(s),
                      hideAfter: 7, onClick: { [weak self] in self?.store.bringFocusToFront() })
        case .waiting where showCards:
            let s = Words.scene(store)
            card.show(kind: "status", under: item.button, title: "Claude precisa de você", body: subtitle(s),
                      titleColor: .systemOrange, onClick: { [weak self] in self?.store.bringFocusToFront() })
        default:
            if card.kind == "status" { card.hide() }
        }
    }

    private func subtitle(_ s: Scene) -> String {
        var bits = [s.subtitle]
        if let i = store.details().0 {
            if !i.project.isEmpty { bits.append(i.project) }
            if !i.model.isEmpty { bits.append(i.modelName) }
        }
        return bits.joined(separator: " · ")
    }

    private func maybeAskInstagram() {
        guard Date().timeIntervalSince(lastInstagramCheck) > 30 else { return }
        lastInstagramCheck = Date()
        // Não atrapalha: só quando o Claude não está pedindo nada e nenhum balão está aberto.
        guard Instagram.isDue, store.mood != .waiting, !card.isVisible else { return }
        askInstagram()
    }

    private func askInstagram() {
        card.show(kind: "instagram", under: item.button,
                  title: "Curtindo o Claude TOPBAR?",
                  body: "Segue o @\(Instagram.handle) no Instagram para mais ferramentas assim.",
                  actions: [
                    .init(title: "Seguir", primary: true, run: { Instagram.open() }),
                    .init(title: "Agora não", primary: false, run: { Instagram.snooze() }),
                    .init(title: "Já sigo", primary: false, run: { Instagram.alreadyFollowing() }),
                  ])
        Instagram.snooze()   // fechou no ✕? pergunta de novo só daqui a 10 dias
    }

    // MARK: Clique

    @objc private func clicked() {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.option) == true || e?.modifierFlags.contains(.control) == true {
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        } else {
            store.bringFocusToFront()
        }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = Words.scene(store)
        label(menu, "\(s.title.trimmingCharacters(in: CharacterSet(charactersIn: "."))) — \(s.subtitle)", bold: true)

        let (info, usage) = store.details()
        if let i = info, !i.isEmpty {
            menu.addItem(.separator())
            if !i.project.isEmpty { label(menu, "Projeto: \(i.project)" + (i.branch.isEmpty ? "" : "  ⎇ \(i.branch)")) }
            if !i.model.isEmpty { label(menu, "Modelo: \(i.modelName)" + (i.effort.isEmpty ? "" : " · \(i.effort)")) }
            if i.context > 0 {
                if let lim = usage?.contextLimit {
                    let pct = Double(i.context) / Double(lim) * 100
                    label(menu, "Contexto: \(Fmt.tokens(i.context)) / \(Fmt.tokens(lim))  \(Fmt.meter(pct)) \(Int(pct.rounded()))%")
                } else {
                    label(menu, "Contexto: \(Fmt.tokens(i.context))")
                }
            }
            if let w = usage?.fiveHour { label(menu, "Uso 5h: \(Fmt.meter(w.used)) \(Int(w.used.rounded()))%  ↻ \(Fmt.until(w.reset))") }
            if let w = usage?.week { label(menu, "Uso semana: \(Fmt.meter(w.used)) \(Int(w.used.rounded()))%  ↻ \(Fmt.until(w.reset))") }
        }

        let sessions = store.all.sorted { $0.updated > $1.updated }
        if sessions.count > 1 {
            menu.addItem(.separator())
            label(menu, "Acompanhar sessão", bold: true)
            add(menu, "Automático (a que precisar de atenção)", #selector(pick(_:)), on: store.pinned == nil)
            for sess in sessions {
                let p = sess.place
                let state: String
                switch sess.state {
                case .working: state = "⚒︎ " + Words.tool(sess.tool)
                case .waiting: state = "⚠︎ Precisa de você"
                case .done: state = "✓ Terminou"
                case .idle: state = "Pronto"
                }
                add(menu, p.project + (p.branch.isEmpty ? "" : "  ⎇ \(p.branch)") + "  —  " + state,
                    #selector(pick(_:)), on: store.pinned == sess.id, value: sess.id)
            }
        }

        menu.addItem(.separator())
        add(menu, "Ir para a sessão", #selector(jump))

        let texts = NSMenu()
        for (t, m) in [("Sempre", TextMode.always), ("Só quando estiver ativo", .active), ("Nunca (só o mascote)", .never)] {
            add(texts, t, #selector(setText(_:)), on: textMode == m, value: m.rawValue)
        }
        menu.setSubmenu(texts, for: menu.addItem(withTitle: "Texto na barra", action: nil, keyEquivalent: ""))
        add(menu, "Mostrar modelo na barra", #selector(toggleModel), on: showModel)
        add(menu, "Balão ao terminar / pedir permissão", #selector(toggleCards), on: showCards)

        let previews = NSMenu()
        for (t, m) in [("Pronto", Mood.idle), ("Trabalhando", .working), ("Precisa de você", .waiting), ("Feito + bandeira", .done)] {
            add(previews, t, #selector(preview(_:)), value: m.rawValue)
        }
        menu.setSubmenu(previews, for: menu.addItem(withTitle: "Testar animação", action: nil, keyEquivalent: ""))

        menu.addItem(.separator())
        add(menu, "Seguir @\(Instagram.handle) no Instagram", #selector(openInstagram))
        menu.addItem(withTitle: "Sair do Claude TOPBAR", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func label(_ menu: NSMenu, _ text: String, bold: Bool = false) {
        let it = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        it.attributedTitle = NSAttributedString(string: text, attributes: [
            .font: bold ? NSFont.systemFont(ofSize: 13, weight: .semibold) : NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular),
            .foregroundColor: NSColor.labelColor,
        ])
        it.isEnabled = false
        menu.addItem(it)
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, on: Bool = false, value: Any? = nil) -> NSMenuItem {
        let it = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        it.target = self
        it.state = on ? .on : .off
        it.representedObject = value
        return it
    }

    @objc private func pick(_ s: NSMenuItem) { store.pinned = s.representedObject as? String; widthKey = "" }
    @objc private func jump() { store.bringFocusToFront() }
    @objc private func setText(_ s: NSMenuItem) { if let r = s.representedObject as? String, let m = TextMode(rawValue: r) { textMode = m } }
    @objc private func toggleModel() { showModel.toggle() }
    @objc private func toggleCards() { showCards.toggle() }
    @objc private func openInstagram() { Instagram.open() }
    @objc private func preview(_ s: NSMenuItem) {
        if let r = s.representedObject as? String, let m = Mood(rawValue: r) { store.runPreview(m) }
    }
}

// MARK: - Imagem da barra (mascote + selo do modelo + texto, numa linha só)

enum BarImage {
    static func make(scene: Scene, text: String, model: String, height h: CGFloat, appearance: NSAppearance) -> NSImage {
        let mascotW = round(h * 1.35)
        let textFont = NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        let badgeFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
        let textW = text.isEmpty ? 0 : ceil(NSAttributedString(string: text, attributes: [.font: textFont]).size().width) + 8
        let badgeW = model.isEmpty ? 0 : ceil(NSAttributedString(string: model, attributes: [.font: badgeFont]).size().width) + 12
        let gap: CGFloat = model.isEmpty ? 0 : 8

        return NSImage(size: NSSize(width: mascotW + gap + badgeW + textW, height: h), flipped: true) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            Renderer.draw(c, bounds: NSRect(x: 0, y: 0, width: mascotW, height: h), scene: scene, compact: true)
            appearance.performAsCurrentDrawingAppearance {
                if badgeW > 0 {
                    let r = NSRect(x: mascotW + gap, y: (h - 17) / 2, width: badgeW, height: 17)
                    NSColor.labelColor.withAlphaComponent(0.14).setFill()
                    NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5).fill()
                    let s = NSAttributedString(string: model, attributes: [.font: badgeFont, .foregroundColor: NSColor.labelColor])
                    s.draw(at: NSPoint(x: r.minX + 6, y: r.midY - s.size().height / 2))
                }
                if textW > 0 {
                    let color: NSColor = scene.mood == .waiting ? .systemOrange : .labelColor
                    let s = NSAttributedString(string: text, attributes: [.font: textFont, .foregroundColor: color])
                    s.draw(at: NSPoint(x: mascotW + gap + badgeW + 8, y: (h - s.size().height) / 2))
                }
            }
            return true
        }
    }
}

let app = NSApplication.shared
let topBar = TopBar()
app.delegate = topBar
app.setActivationPolicy(.accessory)
app.run()
