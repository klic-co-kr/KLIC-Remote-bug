import AppKit
import IMECursorCore

private final class BadgeView: NSView {
    var text: String = "" { didSet { needsDisplay = true } }
    var color: NSColor = NSColor(calibratedRed: 0.15, green: 0.39, blue: 0.92, alpha: 1.0)
    var onClick: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseUp(with event: NSEvent) { onClick?() }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        color.setFill()
        path.fill()
        let attr: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attr)
        let origin = NSPoint(x: (bounds.width - size.width) / 2,
                             y: (bounds.height - size.height) / 2)
        (text as NSString).draw(at: origin, withAttributes: attr)
    }
}

final class BadgePanelController {
    static let size = CGSize(width: 26, height: 22)
    private let panel: NSPanel
    private let view = BadgeView()

    var onClick: (() -> Void)? {
        get { view.onClick }
        set { view.onClick = newValue }
    }

    init() {
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: BadgePanelController.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary]
        panel.hidesOnDeactivate = false
        view.frame = NSRect(origin: .zero, size: BadgePanelController.size)
        panel.contentView = view
    }

    func setVisible(_ visible: Bool) {
        if visible { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }
    func show() { setVisible(true) }
    func hide() { setVisible(false) }

    func update(kind: ImeKind) {
        view.text = BadgeLabel.text(for: kind)
        switch kind {
        case .korean: view.color = NSColor(calibratedRed: 0.15, green: 0.39, blue: 0.92, alpha: 1.0)
        case .japanese: view.color = NSColor(calibratedRed: 0.49, green: 0.23, blue: 0.93, alpha: 1.0)
        case .english: view.color = NSColor(calibratedRed: 0.33, green: 0.33, blue: 0.33, alpha: 1.0)
        case .other: view.color = NSColor(calibratedRed: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
        }
    }

    func setOrigin(_ origin: NSPoint) {
        panel.setFrameOrigin(origin)
    }
}
