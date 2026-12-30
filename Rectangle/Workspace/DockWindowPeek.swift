import SwiftUI
import Combine

// Render a still image behind the gallery. The target's AX state is unchanged
// until the user confirms a choice. The overlay never receives input.
final class DockWindowPeek {
    private let store = LayoutHelperPreviewStore(captureAllowed: { true })
    private var pending: DispatchWorkItem?
    private var overlay: NSPanel?
    private var thumbnail: AnyCancellable?
    private var generation = 0
    private(set) var visibleID: Int?

    static func imageFrame(size: CGSize, screen: CGRect, gallery: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let scale = min(screen.width * 0.76 / size.width, screen.height * 0.57 / size.height)
        let w = size.width * scale, h = size.height * scale
        let side = gallery.midY > screen.minY + screen.height * 0.44
        let centerX = side ? screen.midX + (gallery.midX < screen.midX ? 1 : -1) * screen.width * 0.085 : screen.midX
        let centerY = screen.midY + screen.height * (side ? 0.04 : 0.12)
        return CGRect(x: centerX-w/2, y: centerY-h/2, width: w, height: h).integral
    }

    func select(_ item: DockWindow?, gallery: NSPanel, screen: NSScreen, model: DockGalleryModel) {
        cancelRequest()
        let ticket = generation
        guard let item, let key = item.preview else {
            // Bridge the gap between neighboring cards without flashing the desktop.
            guard overlay != nil else { return }
            let hide = DispatchWorkItem { [weak self] in
                guard self?.generation == ticket else { return }
                self?.hideOverlay()
            }
            pending = hide
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.11, execute: hide)
            return
        }

        let work = DispatchWorkItem { [weak self, weak gallery, weak model] in
            guard let self, self.generation == ticket, let gallery, gallery.isVisible, let model,
                  model.highlighted == item.id else { return }
            var large = key
            large.captureWidth = min(2560, Int(screen.frame.width * 0.8 * screen.backingScaleFactor))
            large.captureHeight = min(1600, Int(screen.frame.height * 0.65 * screen.backingScaleFactor))
            large.captureScale = screen.backingScaleFactor
            let display: (NSImage) -> Void = { [weak self, weak gallery, weak model] image in
                guard let self, let gallery, gallery.isVisible, self.generation == ticket,
                      model?.highlighted == item.id else { return }
                self.show(image, id: item.id, gallery: gallery, screen: screen)
            }

            // A cached request may have no completion. Also handle thumbnails
            // arriving after the pointer has already settled on the card.
            if let cached = self.store.cached(large) {
                display(cached)
            } else {
                if model.images[key] == nil { self.hideOverlay() }
                self.thumbnail = model.$images.compactMap { $0[key] }.first().sink(receiveValue: display)
            }
            self.store.request([large], waitForFootprint: false, deliver: { [weak self] _, image in
                guard let self, self.generation == ticket else { return }
                self.thumbnail = nil
                display(image)
            })
        }
        pending = work
        if overlay != nil {
            work.perform()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
        }
    }

    private func show(_ image: NSImage, id: Int, gallery: NSPanel, screen: NSScreen) {
        let frame = screen.frame
        let window: NSPanel
        if let overlay {
            window = overlay
        } else {
            window = NSPanel(contentRect: frame, styleMask: [.nonactivatingPanel, .borderless],
                             backing: .buffered, defer: false)
            window.backgroundColor = NSColor.black.withAlphaComponent(0.36)
            window.isOpaque = false
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.transient, .fullScreenAuxiliary, .canJoinAllSpaces, .ignoresCycle]
            window.level = NSWindow.Level(rawValue: gallery.level.rawValue - 1)
            window.setFrame(frame, display: false)
        }
        let rect = Self.imageFrame(size: image.size, screen: screen.visibleFrame, gallery: gallery.frame)
        let imageView = NSHostingView(rootView:
            Image(nsImage: image).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .shadow(color: .black.opacity(0.55), radius: 22, y: 12)
                .padding(48)
        )
        imageView.sizingOptions = []
        imageView.frame = rect.offsetBy(dx: -frame.minX, dy: -frame.minY).insetBy(dx: -48, dy: -48)
        window.contentView?.subviews = [imageView]
        visibleID = id
        guard overlay == nil else { return }
        overlay = window
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.alphaValue = animate ? 0 : 1
        window.orderFrontRegardless()
        if animate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.09
                window.animator().alphaValue = 1
            }
        }
    }

    private func cancelRequest() {
        generation &+= 1
        pending?.cancel()
        pending = nil
        thumbnail = nil
        store.stop()
    }

    func clear() {
        cancelRequest()
        store.clear()
        hideOverlay()
    }

    private func hideOverlay() {
        overlay?.orderOut(nil)
        overlay = nil
        visibleID = nil
    }
}
