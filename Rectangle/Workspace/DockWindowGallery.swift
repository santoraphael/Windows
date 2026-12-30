import SwiftUI

struct DockWindow: Identifiable {
    let id: Int
    let title: String
    let minimized: Bool
    let preview: LayoutHelperPreviewKey?

    static func matching(_ windows: [Self], query: String) -> [Self] {
        let words = query.split(whereSeparator: \.isWhitespace)
        return windows.filter { item in
            words.allSatisfy { item.title.localizedStandardContains(String($0)) }
        }
    }
}

struct DockGalleryLayout {
    let frame: CGRect
    let columns: Int
    let bridge: CGRect
    let dockBand: CGRect

    // AppKit coordinates. Keep the panel on the screen containing the Dock,
    // including when that screen is left of or below the primary display.
    init(icon: CGRect, screen: CGRect, visible: CGRect, count: Int) {
        let bounds = visible.insetBy(dx: 10, dy: 10)
        let bottom = icon.midY - screen.minY
        let left = icon.midX - screen.minX
        let right = screen.maxX - icon.midX
        let horizontal = bottom <= min(left, right)
        dockBand = horizontal
            ? CGRect(x: screen.minX, y: icon.minY, width: screen.width, height: icon.height)
            : CGRect(x: icon.minX, y: screen.minY, width: icon.width, height: screen.height)
        let available = horizontal ? bounds.width :
            (left < right ? bounds.maxX - icon.maxX - 12 : icon.minX - bounds.minX - 12)
        columns = min(max(1, count), count <= 4 ? 2 : 3, max(1, Int(available / 246)))
        let rows = (max(1, count) + columns - 1) / columns
        let width = min(available, max(330, CGFloat(columns) * 258 + 24))
        let limit = horizontal ? bounds.maxY - icon.maxY - 12 : bounds.height
        let height = min(limit, CGFloat(min(3, rows)) * 192 + 68)
        let x = horizontal ? icon.midX - width / 2 : left < right ? icon.maxX + 12 : icon.minX - width - 12
        let y = horizontal ? icon.maxY + 12 : icon.midY - height / 2
        frame = CGRect(x: min(max(bounds.minX, x), bounds.maxX - width),
                       y: min(max(bounds.minY, y), bounds.maxY - height), width: width, height: height).integral
        let anchor = CGPoint(x: min(frame.maxX, max(frame.minX, icon.midX)),
                             y: min(frame.maxY, max(frame.minY, icon.midY)))
        bridge = icon.union(CGRect(origin: anchor, size: CGSize(width: 1, height: 1))).insetBy(dx: -6, dy: -6)
    }
}

final class DockGalleryModel: ObservableObject {
    let name: String
    let icon: NSImage
    let windows: [DockWindow]
    let columns: Int
    var captureAllowed = true
    var onHighlight: (DockWindow?) -> Void = { _ in }
    @Published private(set) var highlighted: Int?
    @Published var query = "" {
        didSet {
            selection = 0
            highlight(query.isEmpty ? nil : filtered.first?.id)
        }
    }
    @Published var selection = 0
    @Published var images: [LayoutHelperPreviewKey: NSImage] = [:]
    @Published var searching = false
    var filtered: [DockWindow] { DockWindow.matching(windows, query: query) }
    var current: DockWindow? { filtered.dropFirst(selection).first }

    init(name: String, icon: NSImage, windows: [DockWindow], columns: Int) {
        self.name = name
        self.icon = icon
        self.windows = windows
        self.columns = columns
    }

    func hover(_ id: Int, inside: Bool) {
        if inside, let index = filtered.firstIndex(where: { $0.id == id }) {
            selection = index
            highlight(id)
        } else if !inside && highlighted == id {
            highlight(nil)
        }
    }

    private func highlight(_ id: Int?) {
        guard highlighted != id else { return }
        highlighted = id
        onHighlight(filtered.first { $0.id == id })
    }

    func move(_ amount: Int) {
        selection = max(0, min(filtered.count - 1, selection + amount))
        highlight(current?.id)
    }
}

struct DockWindowGallery: View {
    @ObservedObject var model: DockGalleryModel
    let choose: (Int) -> Void
    let dismiss: () -> Void
    var authorize: () -> Void = {}
    @FocusState private var focused: Bool
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if model.captureAllowed || !model.query.isEmpty {
                    Image(systemName: "magnifyingglass")
                } else {
                    Button(action: authorize) {
                        Label(localizedUI("Ativar prévias", "Enable previews"), systemImage: "rectangle.on.rectangle")
                    }
                    .buttonStyle(.plain).fixedSize()
                }
                TextField(localizedUI("Buscar janela", "Find a window"), text: $model.query)
                    .textFieldStyle(.plain).focused($focused)
                    .onChange(of: model.searching, initial: true) { _, active in focused = active }
                    .onSubmit { if let id = model.current?.id { choose(id) } }
                Button(action: dismiss) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).accessibilityLabel(localizedUI("Fechar", "Close"))
            }
            .padding(.horizontal, 14).frame(maxWidth: 338).frame(height: 36)
            .background(.thickMaterial, in: Capsule())
            .opacity(model.captureAllowed && model.query.isEmpty ? 0 : 1)
            .frame(height: 46)

            let matches = model.filtered
            if matches.isEmpty {
                Text(localizedUI("Nenhuma janela encontrada", "No matching windows"))
                    .padding().background(.regularMaterial, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(Self.rows(matches, columns: model.columns), id: \.first?.id) { row in
                                HStack(spacing: 12) {
                                    ForEach(row) { item in
                                        card(item, selected: model.highlighted == item.id)
                                            .id(item.id)
                                            .onHover { inside in model.hover(item.id, inside: inside) }
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 10)
                    }
                    .defaultScrollAnchor(.bottom)
                    .scrollIndicators(.hidden)
                    .onChange(of: model.current?.id) { _, id in if let id { scroll.scrollTo(id) } }
                }
            }
        }
        .scaleEffect(appeared || reduceMotion ? 1 : 0.32, anchor: .bottom)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.12)) { appeared = true }
        }
    }

    static func rows(_ windows: [DockWindow], columns: Int) -> [[DockWindow]] {
        // Keep the most recent windows nearest the Dock. Center a partial row.
        let strideSize = max(1, columns)
        return stride(from: 0, to: windows.count, by: strideSize).map { start in
            Array(windows[start..<min(start + strideSize, windows.count)])
        }.reversed()
    }

    private func card(_ window: DockWindow, selected: Bool) -> some View {
        Button { choose(window.id) } label: {
            VStack(spacing: 6) {
                Group {
                    if let key = window.preview, let image = model.images[key] {
                        Image(nsImage: image).resizable().scaledToFit()
                    } else {
                        ZStack {
                            Rectangle().fill(.regularMaterial)
                            Image(nsImage: model.icon).resizable().scaledToFit().frame(width: 68, height: 68)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? Color.accentColor : .white.opacity(0.48),
                                                                        lineWidth: selected ? 3 : 1.25))
                .shadow(color: .black.opacity(0.48), radius: 7, y: 3)
                .frame(maxWidth: 236, maxHeight: 146)

                HStack(spacing: 5) {
                    Image(nsImage: model.icon).resizable().frame(width: 16, height: 16)
                    Text(window.title).font(.system(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    if window.minimized {
                        Text(localizedUI("Minimizada", "Minimized")).font(.system(size: 11, weight: .medium))
                            .opacity(0.82).fixedSize()
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8).frame(height: 24)
                .background(selected ? Color.accentColor : Color.black.opacity(0.64), in: Capsule())
                .shadow(color: .black.opacity(0.24), radius: 3, y: 2)
            }
            .frame(maxWidth: 244).frame(height: 184)
            .scaleEffect(selected && !reduceMotion ? 1.04 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: selected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.name + ", " + window.title + (window.minimized ? localizedUI(", minimizada", ", minimized") : ""))
    }
}
