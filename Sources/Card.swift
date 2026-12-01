import Cocoa
import QuartzCore

// Claude TOPBAR — o balão que desce embaixo do mascote.
// Usado para "Claude terminou", "Claude precisa de você" e o convite do Instagram.

final class Card {
    struct Action { let title: String; let primary: Bool; let run: () -> Void }

    private var panel: NSPanel?
    private let mascot: CardMascot
    private let titleLabel = NSTextField(labelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let buttons = NSStackView()
    private var autoHide: DispatchWorkItem?
    private var onClick: (() -> Void)?
    private(set) var kind = ""

    static let width: CGFloat = 330

    init(scene: @escaping () -> Scene) { mascot = CardMascot(scene: scene) }

    var isVisible: Bool { panel?.isVisible ?? false }
    func tick() { if isVisible { mascot.needsDisplay = true } }

    /// Mostra o balão embaixo do botão da barra.
    func show(kind: String, under button: NSStatusBarButton?, title: String, body: String,
              titleColor: NSColor = .labelColor, actions: [Action] = [],
              hideAfter: Double? = nil, onClick: (() -> Void)? = nil) {
        guard let button, let bw = button.window, let screen = bw.screen ?? NSScreen.main else { return }
        self.kind = kind
        self.onClick = onClick
        let p = panel ?? build()

        titleLabel.stringValue = title
        titleLabel.textColor = titleColor
        bodyLabel.stringValue = body
        buttons.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for a in actions {
            let b = CardButton(label: a.title)
            b.bezelStyle = .rounded
            b.controlSize = .regular
            if a.primary { b.keyEquivalent = "\r"; b.bezelColor = .systemPink }
            b.handler = { [weak self] in a.run(); self?.hide() }
            buttons.addArrangedSubview(b)
        }
        buttons.isHidden = actions.isEmpty

        // Altura conforme o texto.
        let textW = Self.width - 96 - 14
        bodyLabel.preferredMaxLayoutWidth = textW
        let bodyH = ceil(bodyLabel.sizeThatFits(NSSize(width: textW, height: 200)).height)
        let h = max(78, 16 + 20 + 4 + bodyH + (actions.isEmpty ? 0 : 40) + 16)
        layout(height: h, bodyHeight: bodyH)

        let item = bw.convertToScreen(button.convert(button.bounds, to: nil))
        let vis = screen.visibleFrame
        let x = min(max(item.midX - Self.width / 2, vis.minX + 8), vis.maxX - Self.width - 8)
        let target = NSRect(x: x, y: vis.maxY - h - 8, width: Self.width, height: h)

        p.setFrame(target.offsetBy(dx: 0, dy: 14), display: true)
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.34
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 1.3, 0.4, 1)   // descida com quique
            p.animator().setFrame(target, display: true)
            p.animator().alphaValue = 1
        }

        autoHide?.cancel()
        if let secs = hideAfter {
            let w = DispatchWorkItem { [weak self] in self?.hide() }
            autoHide = w
            DispatchQueue.main.asyncAfter(deadline: .now() + secs, execute: w)
        }
    }

    func hide() {
        autoHide?.cancel()
        guard let p = panel, p.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            p.animator().setFrame(p.frame.offsetBy(dx: 0, dy: 10), display: true)
            p.animator().alphaValue = 0
        }, completionHandler: { p.orderOut(nil) })
    }

    // MARK: Montagem

    private var background: CardBackground!
    private var close: NSButton!

    private func build() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 80),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isFloatingPanel = true
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let bg = CardBackground()
        bg.material = .popover
        bg.blendingMode = .behindWindow
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 16
        bg.layer?.masksToBounds = true
        bg.onClick = { [weak self] in
            guard let self, let f = self.onClick else { return }
            f(); self.hide()
        }
        p.contentView = bg
        background = bg

        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        bodyLabel.font = .systemFont(ofSize: 12.5)
        bodyLabel.textColor = .secondaryLabelColor
        buttons.orientation = .horizontal
        buttons.spacing = 8

        close = NSButton(title: "✕", target: self, action: #selector(closeTapped))
        close.isBordered = false
        close.font = .systemFont(ofSize: 11, weight: .bold)
        close.contentTintColor = .tertiaryLabelColor

        [mascot, titleLabel, bodyLabel, buttons, close].forEach { bg.addSubview($0) }
        panel = p
        return p
    }

    private func layout(height h: CGFloat, bodyHeight: CGFloat) {
        background.frame = NSRect(x: 0, y: 0, width: Self.width, height: h)
        let top = h - 16
        mascot.frame = NSRect(x: 14, y: top - 46, width: 66, height: 48)
        titleLabel.frame = NSRect(x: 92, y: top - 20, width: Self.width - 92 - 34, height: 20)
        bodyLabel.frame = NSRect(x: 92, y: top - 24 - bodyHeight, width: Self.width - 92 - 14, height: bodyHeight)
        buttons.frame = NSRect(x: 92, y: 14, width: Self.width - 92 - 14, height: 28)
        close.frame = NSRect(x: Self.width - 28, y: h - 26, width: 20, height: 20)
    }

    @objc private func closeTapped() { hide() }
}

final class CardBackground: NSVisualEffectView {
    var onClick: (() -> Void)?
    override func mouseUp(with event: NSEvent) { onClick?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class CardButton: NSButton {
    var handler: (() -> Void)?
    override init(frame: NSRect) { super.init(frame: frame) }
    convenience init(label: String) {
        self.init(frame: .zero)
        self.title = label
        self.target = self
        self.action = #selector(fire)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func fire() { handler?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// O mascote animado dentro do balão.
final class CardMascot: NSView {
    let scene: () -> Scene
    init(scene: @escaping () -> Scene) { self.scene = scene; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func draw(_ r: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        Renderer.draw(c, bounds: bounds, scene: scene(), compact: true)
    }
}
