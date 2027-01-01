import AppKit

/// A panel that can be dragged from anywhere inside it. A drag never counts as a click on a row.
final class DockPanel: NSPanel {
    var pointer: () -> NSPoint = { NSEvent.mouseLocation }
    var onDragStart: () -> Void = {}
    var onDrag: (_ dx: CGFloat, _ dy: CGFloat) -> Void = { _, _ in }
    private var grab: (pointer: NSPoint, origin: NSPoint)?
    private var dragging = false

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            // The outer few points are left alone for resizing, as is the close button.
            let inside = NSRect(origin: .zero, size: frame.size).insetBy(dx: 6, dy: 6)
            let onClose = standardWindowButton(.closeButton).map {
                $0.convert($0.bounds, to: nil).contains(event.locationInWindow)
            } ?? false
            grab = inside.contains(event.locationInWindow) && !onClose ? (pointer(), frame.origin) : nil
            dragging = false
        case .leftMouseDragged:
            guard let grab else { break }
            let now = pointer()
            let (dx, dy) = (now.x - grab.pointer.x, now.y - grab.pointer.y)
            if !dragging && (abs(dx) > 3 || abs(dy) > 3) {
                dragging = true
                onDragStart()
            }
            if dragging {
                setFrameOrigin(NSPoint(x: grab.origin.x + dx, y: grab.origin.y + dy))
                onDrag(dx, dy)
                return
            }
        case .leftMouseUp:
            grab = nil
            guard dragging else { break }
            dragging = false
            // Release far outside the content, so the row under the pointer does not treat this as a tap.
            if let away = NSEvent.mouseEvent(
                with: .leftMouseUp, location: NSPoint(x: -10_000, y: -10_000), modifierFlags: event.modifierFlags,
                timestamp: event.timestamp, windowNumber: windowNumber, context: nil,
                eventNumber: event.eventNumber, clickCount: event.clickCount, pressure: 0) {
                super.sendEvent(away)
            }
            return
        default:
            break
        }
        super.sendEvent(event)
    }
}
