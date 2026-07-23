import AppKit
import IMECursorCore

final class CursorTracker {
    private let panel: BadgePanelController
    private var timer: Timer?

    // Freeze-on-idle: a badge that never stops following the cursor is uncatchable
    // (the cursor can never co-locate with it, so the click always misses). When the
    // cursor is still, the badge freezes in place so it can be clicked. Small cursor
    // movement while frozen is allowed (so the user can move onto the badge to click
    // it); a large movement unfreezes it and it catches back up to the cursor.
    private var lastCursor: NSPoint?
    private var lastMoveTime: Date = .distantPast
    private var freezeAnchor: NSPoint?     // cursor position when we froze
    private var frozenOrigin: NSPoint?     // badge origin held while frozen

    private let idleThreshold: TimeInterval = 0.12   // freeze after cursor still this long
    private let moveEpsilon: CGFloat = 0.5           // below this per axis = "not moving"
    private let hysteresis: CGFloat = 90             // stay frozen within this radius of anchor

    init(panel: BadgePanelController) { self.panel = panel }

    func start() {
        let t = Timer(timeInterval: 1.0/30.0, repeats: true) { [weak self] _ in
            self?.reposition()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func reposition() {
        let cursor = NSEvent.mouseLocation
        let now = Date()

        // Track motion.
        let moved = lastCursor.map { abs(cursor.x - $0.x) > moveEpsilon || abs(cursor.y - $0.y) > moveEpsilon } ?? true
        if moved {
            lastMoveTime = now
            lastCursor = cursor
        }
        let idle = now.timeIntervalSince(lastMoveTime)

        // If currently frozen, hold the frozen position unless the cursor left the
        // hysteresis radius (large movement => unfreeze and follow again).
        if let anchor = freezeAnchor, let frozen = frozenOrigin {
            let dx = cursor.x - anchor.x
            let dy = cursor.y - anchor.y
            if dx*dx + dy*dy <= hysteresis*hysteresis {
                panel.setOrigin(frozen)
                return
            }
            freezeAnchor = nil
            frozenOrigin = nil
        }

        // Following mode: compute the offset/clamped origin for the current cursor.
        guard let containing = NSScreen.screens.first(where: { $0.frame.contains(cursor) }) ?? NSScreen.main else { return }
        let proposed = CGPoint(x: cursor.x + 18, y: cursor.y - 18 - BadgePanelController.size.height)
        let clamped = ScreenClamp.clamp(origin: proposed, into: containing.frame, badgeSize: BadgePanelController.size)

        // Freeze once the cursor has been still long enough; subsequent ticks hold it.
        if idle >= idleThreshold {
            freezeAnchor = cursor
            frozenOrigin = clamped
        }
        panel.setOrigin(clamped)
    }
}
