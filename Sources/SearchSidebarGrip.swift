import AppKit
import SwiftUI

// EdgeGrip and ResizeEdgeCursor from Search v1.0.24, Sources/Search/Design.swift.
// The resize gesture follows Sources/Search/Side.swift using window coordinates
// because an AppKit view and its hosting view both move with the note sidebar.
// Copyright (c) 2026 Office Commun. MIT license, see Resources/Search-LICENSE.txt.

private enum Grip {
    static let width: CGFloat = 4
    static let rest: CGFloat = 28
    static let lit: CGFloat = 40
}

private struct EdgeGrip: View {
    let lit: Bool
    var resting = false

    var body: some View {
        Capsule(style: .continuous)
            .fill(lit ? SearchPalette.muted : SearchPalette.faint)
            .frame(width: Grip.width, height: lit ? Grip.lit : Grip.rest)
            .opacity(lit || resting ? 1 : 0)
            .animation(SearchMotion.quick, value: lit)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct ResizeEdgeCursor: NSViewRepresentable {
    let hover: (Bool) -> Void
    var release = 0

    func makeNSView(context: Context) -> EdgeCursorView {
        let view = EdgeCursorView()
        view.hover = hover
        view.released = release
        return view
    }

    func updateNSView(_ view: EdgeCursorView, context: Context) {
        view.hover = hover
        if view.released != release {
            view.released = release
            view.resync()
        }
    }

    final class EdgeCursorView: NSView {
        var hover: ((Bool) -> Void)?
        var released = 0
        private(set) var inside = false

        private var resizeRegion: NSRect { bounds.intersection(visibleRect) }

        func resync() {
            guard let window else { return set(false) }
            let spot = convert(window.mouseLocationOutsideOfEventStream, from: nil)
            set(resizeRegion.contains(spot))
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func resetCursorRects() {
            let region = resizeRegion
            if !region.isEmpty { addCursorRect(region, cursor: .resizeLeftRight) }
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            let region = resizeRegion
            if !region.isEmpty {
                addTrackingArea(NSTrackingArea(
                    rect: region,
                    options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeInActiveApp],
                    owner: self, userInfo: nil))
            }
            window?.invalidateCursorRects(for: self)
        }

        override func cursorUpdate(with event: NSEvent) { updateCursor(with: event) }
        override func mouseMoved(with event: NSEvent) { updateCursor(with: event) }
        override func mouseEntered(with event: NSEvent) { updateCursor(with: event) }
        override func mouseExited(with event: NSEvent) { set(false) }

        private func updateCursor(with event: NSEvent) {
            // An overlapping tracking event can arrive outside the cursor rect.
            let overGrip = resizeRegion.contains(convert(event.locationInWindow, from: nil))
            if overGrip { NSCursor.resizeLeftRight.set() }
            set(overGrip)
        }

        private func set(_ on: Bool) {
            guard on != inside else { return }
            inside = on
            hover?(on)
        }
    }
}

@MainActor
private final class GripState: ObservableObject {
    @Published var hovering = false
    @Published var dragging = false
    @Published var cardStyle = true
    @Published var animatesPeek = false
    @Published var release = 0
}

private struct GripContent: View {
    @ObservedObject var state: GripState

    var body: some View {
        EdgeGrip(lit: state.hovering || state.dragging)
            .offset(x: state.cardStyle ? 1.5 : -2.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if !state.animatesPeek {
                    ResizeEdgeCursor(hover: { state.hovering = $0 }, release: state.release)
                }
            }
            .accessibilityHidden(true)
    }
}

@objc(NPSearchSidebarGrip)
public final class SearchSidebarGrip: NSView {
    @objc public var sidebarWidth: CGFloat = 232 {
        didSet {
            guard oldValue != sidebarWidth else { return }
            setAccessibilityValue(NSNumber(value: Double(sidebarWidth)))
            NSAccessibility.post(element: self, notification: .valueChanged)
        }
    }

    @objc public var minimumSidebarWidth: CGFloat = 176 {
        didSet { setAccessibilityMinValue(NSNumber(value: Double(minimumSidebarWidth))) }
    }

    @objc public var maximumSidebarWidth: CGFloat = 440 {
        didSet { setAccessibilityMaxValue(NSNumber(value: Double(maximumSidebarWidth))) }
    }

    @objc public var cardStyle: Bool {
        get { state.cardStyle }
        set {
            guard state.cardStyle != newValue else { return }
            state.cardStyle = newValue
        }
    }

    @objc public var animatesPeek: Bool {
        get { state.animatesPeek }
        set {
            guard state.animatesPeek != newValue else { return }
            state.animatesPeek = newValue
            setAccessibilityElement(!newValue)
            if newValue { state.hovering = false }
        }
    }

    @objc public var onResize: ((CGFloat, Bool) -> Void)?
    @objc public var onReset: (() -> Void)?

    private let state = GripState()
    private var grab: (pointerX: CGFloat, width: CGFloat)?
    private var lastWidth: CGFloat?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let grip = NSHostingView(rootView: GripContent(state: state).ignoresSafeArea())
        grip.frame = bounds
        grip.autoresizingMask = [.width, .height]
        grip.sizingOptions = []
        if #available(macOS 13.3, *) { grip.safeAreaRegions = [] }
        addSubview(grip)

        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
        setAccessibilityLabel("Sidebar width")
        setAccessibilityIdentifier("NotepadSidebarResizeHandle")
        setAccessibilityValue(NSNumber(value: Double(sidebarWidth)))
        setAccessibilityMinValue(NSNumber(value: Double(minimumSidebarWidth)))
        setAccessibilityMaxValue(NSNumber(value: Double(maximumSidebarWidth)))
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        animatesPeek || super.hitTest(point) == nil ? nil : self
    }

    public override var mouseDownCanMoveWindow: Bool { false }

    public override func mouseDown(with event: NSEvent) {
        grab = (event.locationInWindow.x, sidebarWidth)
        lastWidth = nil
    }

    public override func mouseDragged(with event: NSEvent) {
        guard let grab else { return }
        let delta = event.locationInWindow.x - grab.pointerX
        guard state.dragging || abs(delta) >= 1 else { return }
        NSCursor.resizeLeftRight.set()
        state.dragging = true
        let width = grab.width + delta
        lastWidth = width
        onResize?(width, false)
    }

    public override func mouseUp(with event: NSEvent) {
        if let lastWidth {
            onResize?(lastWidth, true)
        } else if grab != nil, event.clickCount == 2 {
            onReset?()
        }
        cancelResize()
    }

    @objc public func cancelResize() {
        grab = nil
        lastWidth = nil
        state.dragging = false
        state.release += 1
    }

    public override func accessibilityPerformIncrement() -> Bool { nudgeWidth(by: 12) }
    public override func accessibilityPerformDecrement() -> Bool { nudgeWidth(by: -12) }

    private func nudgeWidth(by step: CGFloat) -> Bool {
        let width = min(maximumSidebarWidth, max(minimumSidebarWidth, sidebarWidth + step))
        guard !animatesPeek, width != sidebarWidth, let onResize else { return false }
        onResize(width, true)
        return true
    }
}
