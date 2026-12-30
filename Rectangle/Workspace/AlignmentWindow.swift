import SwiftUI

final class AlignmentWindowController: NSObject, NSWindowDelegate {
    private let control: PassageController
    private let guides = AlignmentGuides()
    private let preview = ArrangementPreview()
    private var window: NSWindow?
    var isOpen: Bool { window?.isVisible == true }
    init(control: PassageController) {
        self.control = control
        super.init()
    }

    func present() {
        if window == nil {
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 910, height: 618),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = localizedUI("Alinhar monitores", "Align Displays")
            w.isReleasedWhenClosed = false
            w.contentMinSize = CGSize(width: 760, height: 520)
            w.delegate = self
            w.contentView = NSHostingView(rootView: AlignmentView(control: control, guides: guides, preview: preview) {
                [weak w] in w?.performClose(nil)
            })
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        preview.revert()
        guides.hide()
        window = nil
    }
    func windowDidMiniaturize(_ notification: Notification) { preview.revert(); guides.hide() }
}

struct AlignmentView: View {
    @ObservedObject var control: PassageController
    @ObservedObject var guides: AlignmentGuides
    var close: () -> Void
    @ObservedObject var preview = ArrangementPreview()
    @State private var arranging = true
    @State private var advanced = false
    @State private var chosen: String?
    @State private var flipped = false
    @State private var height: CGFloat = 0.5
    @State private var previous: (id: String, calibration: DisplayCalibration)?
    @State private var shift: CGFloat = 0
    @State private var movingID: String?

    private var pairs: [DisplayAlignment] { DisplayAlignment.pairs(control.displays) }
    private var current: DisplayAlignment? {
        pairs.first { $0.id == chosen } ?? pairs.first
    }
    private var active: DisplayAlignment? { flipped ? current?.reversed : current }
    private var signature: [String] {
        control.displays.map { $0.id + NSStringFromRect($0.screen.bounds) }
    }

    var body: some View {
        Group {
            if arranging {
                ArrangementMap(control: control, preview: preview, calibrate: { arranging = false }, close: close)
            } else if let desk = ThreeDisplayDesk(control.displays), !advanced {
                GuidedAlignment(control: control, guides: guides, desk: desk, close: close, arrange: showMap) {
                    guides.hide()
                    advanced = true
                }
            } else {
                manualView
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in guides.hide() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didHideNotification)) { _ in guides.hide() }
        .onDisappear { guides.hide() }
    }

    private func showMap() {
        guides.hide()
        arranging = true
        advanced = false
    }

    private var manualView: some View {
        VStack(spacing: 16) {
            if let pair = active {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(localizedUI("Alinhar monitores", "Align Displays")).font(.title2.bold())
                        Text(localizedUI("Arraste uma tela até ela ficar na mesma posição que na sua mesa.",
                                         "Drag a display to match its position on your desk."))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(localizedUI("Disposição", "Arrange"), action: showMap)
                    if ThreeDisplayDesk(control.displays) != nil {
                        Button(localizedUI("Guia", "Guide")) {
                            guides.hide()
                            advanced = false
                        }
                    }
                    if pairs.count > 1 {
                        Picker(localizedUI("Monitores", "Displays"), selection: Binding(
                            get: { current?.id ?? "" }, set: { chosen = $0; flipped = false; height = 0.5 }
                        )) {
                            ForEach(pairs) { item in Text(item.name).tag(item.id) }
                        }.labelsHidden().frame(maxWidth: 267)
                    }
                }
                map(pair)
                settings(pair)
                Divider()
                HStack(spacing: 12) {
                    Button {
                        if guides.showing { guides.hide() }
                        else { guides.show(pair.strips(at: height)) }
                    } label: {
                        Label(guides.showing ? localizedUI("Ocultar linha", "Hide line")
                              : localizedUI("Testar com linha", "Test with line"), systemImage: "scope")
                    }.controlSize(.large).disabled(pair.guide(at: height) == nil)
                    if guides.showing {
                        Slider(value: $height, in: 0 ... 1) {
                            Text(localizedUI("Posição da linha", "Line position"))
                        }.labelsHidden().frame(width: 130)
                        Text(localizedUI("Esc para ocultar", "Esc to hide")).foregroundStyle(.secondary)
                    } else if pair.guide(at: height) == nil {
                        Text(localizedUI("Alinhe as telas para testar.", "Align the displays to test."))
                    } else {
                        Text(localizedUI("Ajustes salvos automaticamente", "Changes saved automatically"))
                            .foregroundStyle(.secondary).font(.callout)
                    }
                    Spacer()
                    if !control.enabled || !control.continuous {
                        Button(localizedUI("Ativar movimento contínuo", "Enable continuous movement")) {
                            control.continuous = true
                            control.enabled = true
                        }
                    }
                    if let previous {
                        Button {
                            control.calibrate(previous.calibration, for: previous.id)
                            self.previous = nil
                        } label: { Image(systemName: "arrow.uturn.backward") }
                            .help(localizedUI("Desfazer ajuste", "Undo adjustment"))
                            .accessibilityLabel(localizedUI("Desfazer ajuste", "Undo adjustment"))
                            .keyboardShortcut("z", modifiers: .command)
                    }
                    Button(localizedUI("Concluído", "Done"), action: close)
                        .buttonStyle(.borderedProminent).controlSize(.large)
                }
            } else {
                ContentUnavailableView(localizedUI("Conecte duas telas", "Connect two displays"),
                                       systemImage: "display.2",
                                       description: Text(localizedUI("Verifique se as telas estão identificadas e em modo estendido.",
                                                                     "Check that displays are identified and set to extend the desktop.")))
            }
        }
        .padding(22)
        .frame(minWidth: 760, minHeight: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: active?.strips(at: height)) { _, frames in
            if guides.showing { guides.show(frames ?? []) }
        }
        .onChange(of: signature) { _, _ in
            guides.hide()
            chosen = nil
            flipped = false
            previous = nil
        }
        .onExitCommand { if guides.showing { guides.hide() } else { close() } }
    }

    private func apply(_ c: DisplayCalibration, to display: PhysicalDisplay) {
        guard c.valid, c != display.calibration else { return }
        previous = (display.id, display.calibration)
        control.calibrate(c, for: display.id)
    }

    private func settings(_ pair: DisplayAlignment) -> some View {
        let horizontal = pair.side.horizontal
        let display = pair.moving
        let diagonal = Double(hypot(display.size.width, display.size.height)) / 25.4
        let titles = horizontal
            ? [localizedUI("Esquerda", "Left"), localizedUI("Centro", "Center"), localizedUI("Direita", "Right")]
            : [localizedUI("Topo", "Top"), localizedUI("Centro", "Center"), localizedUI("Base", "Bottom")]
        let distance = horizontal ? display.calibration.x : display.calibration.y
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(localizedUI("Tela a ajustar", "Adjust display")).font(.callout).foregroundStyle(.secondary)
                Picker("", selection: $flipped) {
                    Text(current?.moving.screen.name ?? "").tag(false)
                    Text(current?.reference.screen.name ?? "").tag(true)
                }.labelsHidden().frame(maxWidth: 178)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(localizedUI("Diagonal", "Diagonal")).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 3) {
                    TextField(localizedUI("Polegadas", "Inches"), value: Binding(
                        get: { diagonal * Double(display.calibration.scale) },
                        set: { value in
                            var c = display.calibration
                            c.scale = CGFloat(value / diagonal)
                            apply(c, to: display)
                        }), format: .number.precision(.fractionLength(1)))
                        .multilineTextAlignment(.trailing).frame(width: 58).id(display.id)
                    Text("″")
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 6) {
                Text(localizedUI("Alinhar por", "Align to")).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        let c = pair.alignment(CGFloat(i) / 2)
                        let aligned = abs(c.x - display.calibration.x) + abs(c.y - display.calibration.y) < 0.01
                        Button(titles[i]) { apply(c, to: display) }
                            .foregroundStyle(aligned ? Color.accentColor : .primary)
                    }
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 6) {
                Text(localizedUI("Ajuste fino", "Fine adjustment")).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    nudge(pair, -1)
                    Text("\(Int(distance.rounded())) mm").monospacedDigit().frame(minWidth: 55)
                    nudge(pair, 1)
                }
            }
        }
    }

    private func nudge(_ pair: DisplayAlignment, _ amount: CGFloat) -> some View {
        let symbol = pair.side.horizontal ? (amount < 0 ? "arrow.left" : "arrow.right") :
            (amount < 0 ? "arrow.up" : "arrow.down")
        return Button { apply(pair.translated(by: amount), to: pair.moving) } label: {
            Image(systemName: symbol)
        }.help(localizedUI("Mover 1 mm", "Move 1 mm"))
    }
}

private extension AlignmentView {
    func map(_ pair: DisplayAlignment) -> some View {
        GeometryReader { geometry in
            let frames = control.displays.reduce(CGRect.null) { $0.union($1.frame) }
            let size = geometry.size
            let scale = max(0.001, min((size.width - 80) / frames.width, (size.height - 58) / frames.height))
            let origin = CGPoint(x: size.width / 2 - frames.midX * scale, y: size.height / 2 - frames.midY * scale)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, area in
                    for x in stride(from: CGFloat(12), to: area.width, by: 20) {
                        for y in stride(from: CGFloat(12), to: area.height, by: 20) {
                            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.14)))
                        }
                    }
                }
                ForEach(control.displays) { display in
                    let member = pair.reference.id == display.id || pair.moving.id == display.id
                    let rect = display.frame
                    let delta = movingID == display.id ? shift : 0
                    let selected = (movingID ?? pair.moving.id) == display.id
                    monitor(display, selected: selected, member: member)
                        .frame(width: max(4, rect.width * scale - 7), height: max(4, rect.height * scale - 7))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if member { flipped = current?.reference.id == display.id }
                            else if let other = pairs.first(where: { $0.moving.id == display.id || $0.reference.id == display.id }) {
                                chosen = other.id
                                flipped = other.reference.id == display.id
                            }
                        }
                        .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("alignment"))
                            .onChanged { value in
                                guard member else { return }
                                let direction = pair.moving.id == display.id ? pair : pair.reversed
                                let raw = direction.side.horizontal ? value.translation.width : value.translation.height
                                let distance = (raw / scale).rounded()
                                guard direction.translated(by: distance).valid else { return }
                                movingID = display.id
                                shift = distance * scale
                                if guides.showing {
                                    var preview = direction
                                    if direction.side.horizontal { preview.moving.frame.origin.x += distance }
                                    else { preview.moving.frame.origin.y += distance }
                                    let strips = preview.strips(at: height)
                                    if !strips.isEmpty { guides.show(strips) }
                                }
                            }
                            .onEnded { _ in
                                defer { movingID = nil; shift = 0 }
                                guard movingID == display.id else { return }
                                let direction = pair.moving.id == display.id ? pair : pair.reversed
                                flipped = current?.reference.id == display.id
                                apply(direction.translated(by: shift / scale), to: display)
                            })
                        .position(x: origin.x + rect.midX * scale + (pair.side.horizontal ? delta : 0),
                                  y: origin.y + rect.midY * scale + (pair.side.horizontal ? 0 : delta))
                        .zIndex(selected ? 2 : member ? 1 : 0)
                }
                if guides.showing, let mm = pair.guide(at: height), movingID == nil {
                    let union = pair.reference.frame.union(pair.moving.frame)
                    let vertical = pair.side.horizontal
                    let seam = (pair.side.edge(pair.reference.frame) + pair.side.opposite.edge(pair.moving.frame)) / 2
                    Rectangle().fill(Color.cyan).shadow(color: .black, radius: 2)
                        .frame(width: vertical ? 2 : min(180, union.width * scale), height: vertical ? min(110, union.height * scale) : 2)
                        .position(x: origin.x + (vertical ? mm : seam) * scale,
                                  y: origin.y + (vertical ? seam : mm) * scale)
                        .allowsHitTesting(false).zIndex(3)
                }
            }.coordinateSpace(name: "alignment")
        }
        .background(Color(red: 0.065, green: 0.095, blue: 0.15))
        .clipShape(RoundedRectangle(cornerRadius: 15))
    }

    func monitor(_ display: PhysicalDisplay, selected: Bool, member: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        let colors: [Color] = selected
            ? [Color(red: 0.09, green: 0.56, blue: 0.91), Color(red: 0.13, green: 0.23, blue: 0.72)]
            : [Color(red: 0.27, green: 0.36, blue: 0.54), Color(red: 0.13, green: 0.18, blue: 0.31)]
        return shape.fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(alignment: .bottom) {
                Ellipse().fill(.white.opacity(0.07)).scaleEffect(x: 1.6, y: 1.3, anchor: .topTrailing)
                    .rotationEffect(.degrees(-18)).offset(y: 26)
            }.clipShape(shape)
            .overlay(shape.stroke(selected ? .cyan : .white.opacity(0.4), lineWidth: selected ? 2.5 : 1))
            .overlay {
                VStack(spacing: 4) {
                    Text(display.screen.name).font(.headline).lineLimit(1).minimumScaleFactor(0.65)
                    if member {
                        Text(verbatim: "\(Int(display.screen.bounds.width)) × \(Int(display.screen.bounds.height))")
                            .font(.callout).monospacedDigit().foregroundStyle(.white.opacity(0.78))
                    }
                }.foregroundStyle(.white).padding(8)
            }
            .opacity(member ? 1 : 0.58)
            .shadow(color: .black.opacity(0.26), radius: 6, y: 5)
    }
}
