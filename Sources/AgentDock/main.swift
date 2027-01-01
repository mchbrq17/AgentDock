import AgentCore
import AppKit
import SwiftUI

struct Failure: LocalizedError {
    let errorDescription: String?
}

func fetchAgents() throws -> [Agent] {
    let path = ProcessInfo.processInfo.environment["CLAUDE_BIN"]
        ?? NSHomeDirectory() + "/.local/bin/claude"
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = ["agents", "--json"]
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()
    let timeout = DispatchWorkItem { process.terminate() }
    DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: timeout)
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    timeout.cancel()
    guard process.terminationStatus == 0 else {
        throw Failure(errorDescription: "claude exited with status \(process.terminationStatus)")
    }
    return try Agent.parse(data)
}

@MainActor
final class Model: ObservableObject {
    @Published var agents: [Agent] = []
    @Published var error: String?
    @Published var loaded = false
    @Published var hidden = Set(UserDefaults.standard.stringArray(forKey: "hidden") ?? []) {
        didSet { UserDefaults.standard.set(Array(hidden), forKey: "hidden") }
    }

    @Published var bubbleHovered = false
    @Published var showHidden = false // peek at hidden agents without unhiding them

    var visible: [Agent] { agents.filter { !hidden.contains($0.key) } }

    func poll() async {
        while !Task.isCancelled {
            let result = await Task.detached { Result { try fetchAgents() } }.value
            switch result {
            case .success(let list):
                (agents, error) = (list, nil)
                hidden = Agent.stillHidden(hidden, in: list)
            case .failure(let failure): (agents, error) = ([], failure.localizedDescription)
            }
            loaded = true
            try? await Task.sleep(nanoseconds: 5_000_000_000)
        }
    }
}

/// Tells a click (toggle the window) apart from a drag (move the icon).
final class BubbleView: NSView {
    var onClick: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }
    private var start = NSPoint.zero
    private var origin = NSPoint.zero
    private var dragged = false

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // .activeAlways: the app is never the active one, so hover must be tracked regardless.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onHover(true) }
    override func mouseExited(with event: NSEvent) { onHover(false) }

    override func mouseDown(with event: NSEvent) {
        start = NSEvent.mouseLocation
        origin = window?.frame.origin ?? .zero
        dragged = false
    }

    var onMove: () -> Void = {}

    override func mouseDragged(with event: NSEvent) {
        let now = NSEvent.mouseLocation
        let (dx, dy) = (now.x - start.x, now.y - start.y)
        if abs(dx) > 3 || abs(dy) > 3 { dragged = true }
        if dragged {
            window?.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy))
            onMove()
        }
    }

    override func mouseUp(with event: NSEvent) {
        if !dragged { onClick() }
    }
}

func float(_ panel: NSPanel) {
    panel.level = .floating
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false // closing only hides it
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.appearance = NSAppearance(named: .darkAqua)
}

/// Opens the window below the icon, or above it when there is no room, kept on screen.
func place(_ window: NSWindow, nextTo icon: NSWindow) {
    guard let screen = (icon.screen ?? NSScreen.main)?.visibleFrame else { return }
    let size = window.frame.size
    let x = min(max(icon.frame.maxX - size.width, screen.minX), screen.maxX - size.width)
    var y = icon.frame.minY - size.height
    if y < screen.minY { y = min(icon.frame.maxY, screen.maxY - size.height) }
    window.setFrameOrigin(NSPoint(x: x, y: y))
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let model = MainActor.assumeIsolated { Model() }

let panel = DockPanel(
    contentRect: NSRect(x: 0, y: 0, width: 270, height: 260),
    styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
    backing: .buffered, defer: false)
float(panel)
panel.title = "AgentDock"
panel.titleVisibility = .hidden
panel.titlebarAppearsTransparent = true
panel.isMovable = false // DockPanel does the dragging
panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
panel.standardWindowButton(.zoomButton)?.isHidden = true
panel.contentView = NSHostingView(rootView: Widget(model: model))

let icon = NSPanel(
    contentRect: NSRect(x: 0, y: 0, width: 88, height: 88),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
float(icon)
icon.isOpaque = false
icon.backgroundColor = .clear
icon.hasShadow = false

let bubble = BubbleView(frame: NSRect(x: 0, y: 0, width: 88, height: 88))
let hosting = NSHostingView(rootView: Bubble(model: model))
hosting.frame = bubble.bounds
bubble.addSubview(hosting)
bubble.onClick = {
    if panel.isVisible {
        panel.orderOut(nil)
    } else {
        place(panel, nextTo: icon)
        panel.orderFrontRegardless()
    }
}
bubble.onHover = { hovering in MainActor.assumeIsolated { model.bubbleHovered = hovering } }
// The open window follows the icon, and the icon follows the window.
bubble.onMove = { MainActor.assumeIsolated { if panel.isVisible { place(panel, nextTo: icon) } } }
var iconStart = NSPoint.zero
panel.onDragStart = { iconStart = icon.frame.origin }
panel.onDrag = { dx, dy in
    icon.setFrameOrigin(NSPoint(x: iconStart.x + dx, y: iconStart.y + dy))
}
panel.alphaValue = 0.9 // slightly see-through
let menu = NSMenu()
menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
bubble.menu = menu
icon.contentView = bubble

if let screen = NSScreen.main?.visibleFrame {
    icon.setFrameOrigin(NSPoint(x: screen.maxX - 100, y: screen.maxY - 100))
}
icon.setFrameAutosaveName("AgentDockIcon")
icon.orderFrontRegardless()
// A global monitor only sees clicks in other apps and on the desktop, so clicks
// on the window or the icon never trigger it.
NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { _ in
    // Some clicks on our own windows are reported here too, such as on the title bar.
    let pointer = NSEvent.mouseLocation
    if !panel.frame.contains(pointer) && !icon.frame.contains(pointer) {
        panel.orderOut(nil)
    }
}
Task { await model.poll() }
app.run()
