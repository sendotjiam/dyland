import AppKit
import DylandCore
import SwiftUI

extension NSScreen {
    /// The notch of this screen, or nil if it has none.
    var notchRect: CGRect? {
        NotchGeometry.notchRect(screenFrame: frame, safeAreaTop: safeAreaInsets.top,
                                leftAreaWidth: auxiliaryTopLeftArea?.width ?? 0,
                                rightAreaWidth: auxiliaryTopRightArea?.width ?? 0)
    }
}

/// A borderless panel that floats over the menu bar and never takes focus from the front app.
final class IslandPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        // Above the menu bar, on every Space, and over fullscreen apps.
        level = .statusBar + 1
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    /// AppKit would otherwise push the window down out of the menu bar area.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

/// Owns the panel and keeps it on the notch as displays come and go.
@MainActor
final class IslandController {
    private let panel = IslandPanel()
    // Ear widths from the design spec. Phase 4 makes the right ear follow the session count.
    private let leftEar: CGFloat = 36
    private let rightEar: CGFloat = 44

    init() {
        let content = NSHostingView(rootView: PillShape())
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit Dyland", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        content.menu = menu
        panel.contentView = content

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        place()
    }

    /// Puts the panel on the notch of the built-in display, or hides it when there is none.
    private func place() {
        guard let notch = NSScreen.screens.lazy.compactMap(\.notchRect).first else {
            print("No notched display; island hidden")
            panel.orderOut(nil)
            return
        }
        let frame = NotchGeometry.pillFrame(notch: notch, leftEar: leftEar, rightEar: rightEar)
        print("Notch \(notch), island \(frame)")
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }
}

/// The island's surface: black, square at the screen edge, rounded below.
struct PillShape: View {
    var body: some View {
        UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10, style: .continuous)
            .fill(.black)
    }
}
