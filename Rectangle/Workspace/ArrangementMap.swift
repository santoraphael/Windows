import SwiftUI

// A draft owns no display transaction. Every drag starts at the last
// dropped position, including when moving the primary rebases the desktop.
struct ArrangementDraft {
    let original: DisplayArrangement
    private(set) var layout: DisplayArrangement
    private(set) var moved: [String] = []
    var changed: Bool { layout != original }

    init(_ original: DisplayArrangement) {
        self.original = original
        layout = original
    }

    mutating func drop(_ id: String, by delta: CGSize) -> Bool {
        guard let next = layout.dropping(id, translation: delta) else { return false }
        guard layout != next else { return true }
        layout = next
        moved.removeAll { $0 == id }
        moved.append(id)
        return true
    }

    mutating func match(_ layout: DisplayArrangement) {
        self.layout = layout
        moved.removeAll()
    }
}

struct ArrangementMap: View {
    @ObservedObject var control: PassageController
    @ObservedObject var preview: ArrangementPreview
    let calibrate: () -> Void
    let close: () -> Void
    @GestureState private var drag: (id: String, delta: CGSize)?
    @State private var focus: String?

    @State private var draft: ArrangementDraft?
    private var current: DisplayArrangement? { DisplayArrangement(control.topology) }

    private func discard() {
        draft = nil
        preview.error = nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            if let current {
                let edit = draft?.original == current ? draft : nil
                let layout = preview.pending?.proposed ?? edit?.layout ?? current
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(localizedUI("Disposição das telas", "Display arrangement")).font(.title2.bold())
                        Text(localizedUI("Arraste as telas à vontade. Clique em Salvar para testar no macOS por 15 segundos.",
                                         "Move displays freely. Click Save to try the layout in macOS for 15 seconds."))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if preview.pending == nil && edit == nil && !control.displays.isEmpty {
                        Button(localizedUI("Ajustar o mouse…", "Align pointer…"), action: calibrate)
                    }
                }
                canvas(layout, edit: edit).disabled(preview.pending != nil)
                if let error = preview.error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                if preview.pending != nil {
                    HStack {
                        Text(localizedUI("Manter esta disposição?", "Keep this arrangement?")).bold()
                        Text(localizedUI("Restaurar em ", "Reverting in ") + String(preview.seconds) + " s")
                            .foregroundStyle(.secondary).monospacedDigit()
                        Spacer()
                        Button(localizedUI("Restaurar agora", "Revert now")) { preview.revert() }
                            .keyboardShortcut(.cancelAction)
                        Button(localizedUI("Manter", "Keep")) { preview.keep() }
                            .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    }.controlSize(.large)
                } else {
                    HStack {
                        if let desk = ThreeDisplayDesk(control.displays), let match = layout.matching(desk) {
                            Button {
                                var next = ArrangementDraft(current)
                                next.match(match)
                                draft = next.changed ? next : nil
                                preview.error = nil
                            } label: {
                                Label(localizedUI("MacBook sob a divisão", "MacBook below the seam"), systemImage: "laptopcomputer")
                            }.disabled(layout == match)
                                .help(localizedUI("Usar a divisão da linha amarela nas duas telas de cima.",
                                                  "Place both monitors above the MacBook at the yellow line."))
                        }
                        Spacer()
                        Label(localizedUI("Tela principal", "Main display"), systemImage: "menubar.rectangle")
                            .font(.callout).foregroundStyle(.secondary)
                        if let edit {
                            Button(localizedUI("Descartar", "Discard"), action: discard)
                            Button(localizedUI("Salvar", "Save")) {
                                preview.preview(edit.layout, control: control, moved: edit.moved)
                                if preview.pending != nil { draft = nil }
                            }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                        } else {
                            Button(localizedUI("Concluído", "Done"), action: close)
                                .buttonStyle(.borderedProminent).controlSize(.large)
                        }
                    }
                }
            } else {
                ContentUnavailableView(localizedUI("Conecte duas telas", "Connect two displays"), systemImage: "display.2",
                                       description: Text(localizedUI("Use telas identificadas e em modo estendido.",
                                                                     "Use identified displays in extended mode.")))
            }
        }
        .padding(22).frame(minWidth: 760, minHeight: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: current) { _, updated in
            if let draft, draft.original != updated { self.draft = nil }
        }
        .onExitCommand {
            if preview.pending != nil { preview.revert() }
            else if draft != nil { discard() }
            else { close() }
        }
    }

    private func canvas(_ layout: DisplayArrangement, edit: ArrangementDraft?) -> some View {
        GeometryReader { geo in
            let union = layout.frames.values.reduce(CGRect.null) { $0.union($1) }
            let scale = max(0.001, min((geo.size.width - 100) / union.width, (geo.size.height - 76) / union.height))
            let origin = CGPoint(x: geo.size.width / 2 - union.midX * scale, y: geo.size.height / 2 - union.midY * scale)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, area in
                    for x in stride(from: CGFloat(12), to: area.width, by: 22) {
                        for y in stride(from: CGFloat(12), to: area.height, by: 22) {
                            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.5, height: 1.5)), with: .color(.white.opacity(0.17)))
                        }
                    }
                }
                ForEach(control.topology.screens) { screen in
                    let rect = layout.frames[screen.id] ?? screen.bounds
                    let offset = drag?.id == screen.id ? (drag?.delta ?? .zero) : .zero
                    let selected = (drag?.id ?? focus ?? layout.primary) == screen.id
                    tile(screen, main: layout.primary == screen.id, selected: selected)
                        .frame(width: max(8, rect.width * scale - 5), height: max(8, rect.height * scale - 5))
                        .contentShape(Rectangle())
                        .onTapGesture { focus = screen.id }
                        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("desktop"))
                            .updating($drag) { value, state, _ in state = (screen.id, value.translation) }
                            .onEnded { value in
                                focus = screen.id
                                let delta = CGSize(width: value.translation.width / scale, height: value.translation.height / scale)
                                var next = edit ?? ArrangementDraft(layout)
                                guard next.drop(screen.id, by: delta) else {
                                    preview.error = localizedUI("Aproxime a tela da borda de outra.", "Move the display closer to another edge.")
                                    return
                                }
                                draft = next.changed ? next : nil
                                preview.error = nil
                            })
                        .position(x: origin.x + rect.midX * scale + offset.width, y: origin.y + rect.midY * scale + offset.height)
                        .zIndex(selected ? 1 : 0)
                }
            }.coordinateSpace(name: "desktop")
        }
        .background(Color(red: 0.06, green: 0.09, blue: 0.15))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func tile(_ screen: Monitor, main: Bool, selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        let shades = selected ? [Color.blue, .indigo] : [Color(red: 0.22, green: 0.39, blue: 0.65), Color(red: 0.11, green: 0.18, blue: 0.38)]
        return shape.fill(LinearGradient(colors: shades, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(alignment: .top) {
                if main { Capsule().fill(.white).frame(height: 5).padding(.horizontal, 8).padding(.top, 6) }
            }
            .overlay(shape.stroke(selected ? .cyan : Color.white.opacity(0.42), lineWidth: selected ? 2 : 1))
            .overlay {
                VStack(spacing: 4) {
                    Text(screen.builtIn ? "MacBook" : screen.name).font(.headline).lineLimit(1)
                    Text(verbatim: "\(Int(screen.bounds.width)) × \(Int(screen.bounds.height))")
                        .monospacedDigit().font(.callout).opacity(0.8)
                }.foregroundStyle(.white).minimumScaleFactor(0.6).padding(10)
            }
            .shadow(color: .black.opacity(0.28), radius: 6, y: 5)
    }
}
