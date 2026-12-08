// TabPill, SideRow, Quiet, Mark, and the neutral palette adapted from Search
// v1.0.24 (2c081052bb2f397e6c2e40f3449e806fc6584ee4), by Office Commun.
// See Resources/Search-LICENSE.txt.

import AppKit
import SwiftUI

enum SearchPalette {
    static let ground = pair(1, 0.11)
    static let ink = pair(0.09, 0.93)
    static let muted = pair(0.55, 0.58)
    static let faint = pair(0.83, 0.32)
    static let frame = pair(0.955, 0.075)

    private static func pair(_ light: CGFloat, _ dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let dim = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(white: dim ? dark : light, alpha: 1)
        })
    }
}

enum SearchMotion {
    static var quick: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .easeOut(duration: 0.14)
    }
}

private struct Greys {
    let wash: Color
    let hover: Color
    let tile: Color
    let muted: Color
    let faint: Color

    static let white = Greys(wash: shade(0.063, 0.073), hover: shade(0.035, 0.045),
                             tile: shade(0.063, 0.073).opacity(0.55),
                             muted: shade(0.45, 0.5281), faint: shade(0.17, 0.236))
    static let frame = Greys(wash: shade(0.0628, 0.0865), hover: shade(0.0419, 0.0595),
                             tile: shade(0.0314, 0.0432),
                             muted: shade(0.4241, 0.5459), faint: shade(0.1309, 0.2649))

    private static func shade(_ light: CGFloat, _ dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(white: 1, alpha: dark) : NSColor(white: 0, alpha: light)
        })
    }
}

private struct TabFaceState: Equatable {
    var title = ""
    var symbol: String?
    var selected = false
    var hovering = false
    var inSidebar = false
    var onFrame = false
    var compact = false
    var carried = false
    var rowCarrying = false

    var pinned: Bool { symbol == "pin.fill" }
    var showsClose: Bool { hovering && !rowCarrying && (!compact || selected) }
}

private final class TabFaceModel: ObservableObject {
    @Published var state = TabFaceState()
}

/// The tab's native actions remain in AppKit. The label, icons, and continuous
/// pill are Search's SwiftUI presentation, with note data in place of pages.
private struct TabFace: View {
    @ObservedObject var model: TabFaceModel
    @Environment(\.colorSchemeContrast) private var contrast

    private var state: TabFaceState { model.state }
    private var greys: Greys { state.onFrame ? .frame : .white }
    private var pill: RoundedRectangle { RoundedRectangle(cornerRadius: 9, style: .continuous) }

    var body: some View {
        Group {
            if state.pinned {
                HStack(spacing: 4) {
                    if state.showsClose {
                        cross
                    } else {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(greys.muted)
                            .frame(width: 15, height: 15)
                    }
                    title.frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 5)
            } else if state.compact {
                HStack(spacing: 0) {
                    Group {
                        if let symbol = state.symbol {
                            utilityIcon(symbol)
                        } else {
                            title.padding(.leading, 7)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: state.symbol == nil ? .leading : .center)
                    if state.showsClose { cross.frame(width: 16) }
                }
            } else if state.inSidebar {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        if let symbol = state.symbol { utilityIcon(symbol) }
                        title
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 10)
                    .padding(.trailing, state.showsClose ? 0 : 10)
                    if state.showsClose { cross.padding(.trailing, 7) }
                }
            } else {
                HStack(spacing: 6) {
                    if let symbol = state.symbol { utilityIcon(symbol) }
                    title
                    Spacer(minLength: 2)
                    ZStack {
                        if state.showsClose { cross }
                    }
                    .frame(width: 15, height: 15)
                }
                .padding(.leading, 11)
                .padding(.trailing, 7)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if state.selected || state.carried {
                if state.carried { pill.fill(state.onFrame ? SearchPalette.frame : SearchPalette.ground) }
                pill.fill(greys.wash)
            } else if state.hovering && !state.rowCarrying {
                pill.fill(greys.hover)
            } else if state.pinned || state.compact || state.rowCarrying {
                pill.fill(greys.tile)
            }
        }
        .overlay {
            if state.selected && (contrast == .increased || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast) {
                pill.fill(SearchPalette.ink.opacity(0.08))
                pill.strokeBorder(SearchPalette.ink.opacity(0.85), lineWidth: 1.5)
            }
        }
        .animation(SearchMotion.quick, value: state.rowCarrying)
        .accessibilityHidden(true)
    }

    private var colour: Color {
        if state.selected || state.carried { return SearchPalette.ink }
        return state.hovering ? SearchPalette.ink.opacity(0.7) : greys.muted
    }

    private var title: some View {
        Text(state.title)
            .font(.system(size: 12.5))
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundStyle(colour)
    }

    private func utilityIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .renderingMode(.template)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .foregroundStyle(SearchPalette.ink.opacity(0.75))
            .padding(0.9)
            .frame(width: 15, height: 15)
    }

    private var cross: some View {
        Image(systemName: "xmark")
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(SearchPalette.muted)
            .frame(width: 15, height: 15)
            .background(SearchPalette.ink.opacity(0.07), in: Circle())
    }
}

@objc(NPSearchTabFace)
public final class SearchTabFace: NSView {
    private let model = TabFaceModel()

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let host = NSHostingView(rootView: TabFace(model: model).ignoresSafeArea())
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        host.sizingOptions = []
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        addSubview(host)
        setAccessibilityElement(false)
    }

    public required init?(coder: NSCoder) { nil }

    public override func hitTest(_ point: NSPoint) -> NSView? { nil }

    @objc(updateWithTitle:symbol:selected:hovering:inSidebar:onFrame:compact:carried:rowCarrying:)
    public func update(title: String, symbol: String?, selected: Bool, hovering: Bool, inSidebar: Bool,
                onFrame: Bool, compact: Bool, carried: Bool, rowCarrying: Bool) {
        let state = TabFaceState(title: title, symbol: symbol, selected: selected,
                                 hovering: hovering, inSidebar: inSidebar, onFrame: onFrame,
                                 compact: compact, carried: carried, rowCarrying: rowCarrying)
        if model.state != state { model.state = state }
    }
}

private struct QuietState: Equatable {
    var hovering = false
    var onFrame = true
}

private final class QuietModel: ObservableObject {
    @Published var state = QuietState()
}

/// Search's Quiet row, with its button target supplied by the AppKit host.
private struct Quiet: View {
    @ObservedObject var model: QuietModel
    let icon = "plus"
    let title = "New tab"
    let height: CGFloat = 28
    let size: CGFloat = 12.5

    var body: some View {
        let hovering = model.state.hovering
        let greys: Greys = model.state.onFrame ? .frame : .white
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .medium))
                .frame(width: 15)
            Text(title)
                .font(.system(size: size))
            Spacer(minLength: 0)
        }
        .foregroundStyle(hovering ? SearchPalette.ink.opacity(0.7) : greys.faint)
        .padding(.leading, 10)
        .frame(height: height)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(hovering ? greys.hover : .clear)
        )
        .animation(SearchMotion.quick, value: hovering)
        .accessibilityHidden(true)
    }
}

@objc(NPSearchQuietFace)
public final class SearchQuietFace: NSView {
    private let model = QuietModel()

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let host = NSHostingView(rootView: Quiet(model: model).ignoresSafeArea())
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        host.sizingOptions = []
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        addSubview(host)
        setAccessibilityElement(false)
    }

    public required init?(coder: NSCoder) { nil }

    public override func hitTest(_ point: NSPoint) -> NSView? { nil }

    @objc(updateWithHovering:onFrame:)
    public func update(hovering: Bool, onFrame: Bool) {
        let state = QuietState(hovering: hovering, onFrame: onFrame)
        if model.state != state { model.state = state }
    }
}
