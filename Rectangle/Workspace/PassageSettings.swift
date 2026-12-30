import SwiftUI

private extension PassageSide {
    var label: String {
        switch self {
        case .left: return localizedUI("Esquerda", "Left")
        case .right: return localizedUI("Direita", "Right")
        case .top: return localizedUI("Acima", "Top")
        case .bottom: return localizedUI("Abaixo", "Bottom")
        }
    }
}

struct PassageSettings: View {
    @ObservedObject var control: PassageController
    let topology: Topology
    @State private var selected: String?
    @State private var physical = true
    private var active: EdgePassage? {
        control.routes.first { $0.id == selected } ?? control.routes.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Toggle(localizedUI("Passagens entre telas", "Screen passages"), isOn: $control.enabled)
                    .toggleStyle(.switch).font(.headline)
                Spacer()
                Text(localizedUI("Segure ⌥ para ignorar", "Hold ⌥ to bypass"))
                    .foregroundStyle(.secondary)
            }
            if !control.displays.isEmpty {
                HStack {
                    Toggle(localizedUI("Movimento contínuo", "Continuous movement"), isOn: $control.continuous)
                    Button(localizedUI("Alinhar monitores…", "Align Displays…")) {
                        AppDelegate.instance.alignDisplays()
                    }
                    Spacer()
                    if !control.routes.isEmpty {
                        Picker("", selection: $physical) {
                            Text(localizedUI("Posição física", "Physical layout")).tag(true)
                            Text(localizedUI("Bordas bloqueadas", "Blocked edges")).tag(false)
                        }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                }
            }
            if !control.displays.isEmpty && (physical || active == nil) {
                PhysicalMap(control: control)
            } else if let active {
                HStack(spacing: 14) {
                    PassageMap(control: control, screens: topology.screens, active: active, selected: $selected)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 10) {
                        Picker(localizedUI("Saída", "From"), selection: Binding(
                            get: { active.id }, set: { selected = $0 }
                        )) {
                            ForEach(Array(control.routes.enumerated()), id: \.element.id) { i, route in
                                Text("\(i + 1) · \(route.source.name) · \(route.side.label)").tag(route.id)
                            }
                        }
                        Picker(localizedUI("Entrada", "To"), selection: Binding(
                            get: { active.target.id }, set: { id in change(active) { $0.target = id } }
                        )) {
                            ForEach(active.destinations) { screen in Text(screen.name).tag(screen.id) }
                        }.disabled(active.destinations.count < 2)
                        Toggle(localizedUI("Usar esta passagem", "Use this passage"), isOn: Binding(
                            get: { active.rule.enabled }, set: { value in change(active) { $0.enabled = value } }
                        ))
                        Divider()
                        legend(.blue, localizedUI("Saída", "From"), active.sourceRange,
                               active.side.extent(active.source.bounds))
                        legend(.orange, localizedUI("Entrada", "To"), active.targetRange,
                               active.side.extent(active.target.bounds))
                        Text(localizedUI("Arraste as pontas coloridas no mapa para ajustar cada faixa.",
                                         "Drag the colored endpoints on the map to adjust each range."))
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button(localizedUI("Restaurar automático", "Restore automatic range")) {
                            control.save(nil, for: active.id)
                        }
                    }.frame(width: 270)
                }
                Text(localizedUI(
                    "Continue empurrando o ponteiro contra a borda azul para sair na laranja. Os ajustes ficam salvos para este conjunto de telas.",
                    "Keep pushing against the blue edge to appear at the orange one. Adjustments are saved for this set of displays."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                ContentUnavailableView(
                    localizedUI("Sem passagens disponíveis", "No passages available"), systemImage: "display.2",
                    description: Text(topology.safe
                        ? localizedUI("Conecte telas com bordas parcialmente alinhadas.", "Connect displays with partially aligned edges.")
                        : localizedUI("Identifique as telas repetidas em Monitores e atalhos.", "Identify duplicate displays in Displays & shortcuts.")))
            }
        }.padding(.horizontal, 20).padding(.vertical, 8)
    }

    private func change(_ route: EdgePassage, _ edit: (inout PassageRule) -> Void) {
        var rule = route.rule
        edit(&rule)
        control.save(rule, for: route.id)
    }

    private func legend(_ color: Color, _ label: String, _ segment: ClosedRange<CGFloat>,
                        _ extent: ClosedRange<CGFloat>) -> some View {
        func percent(_ x: CGFloat) -> Int {
            Int(((x - extent.lowerBound) * 100 / (extent.upperBound - extent.lowerBound)).rounded())
        }
        return HStack {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(label)
            Spacer()
            Text("\(percent(segment.lowerBound))% – \(percent(segment.upperBound))%").monospacedDigit()
        }
    }
}

private struct PassageMap: View {
    @ObservedObject var control: PassageController
    let screens: [Monitor]
    let active: EdgePassage
    @Binding var selected: String?

    var body: some View {
        GeometryReader { view in
            let bounds = screens.reduce(CGRect.null) { $0.union($1.bounds) }
            let scale = max(0.001, min((view.size.width - 30) / bounds.width, (view.size.height - 30) / bounds.height))
            let origin = CGPoint(x: view.size.width / 2 - bounds.midX * scale,
                                 y: view.size.height / 2 - bounds.midY * scale)
            ZStack(alignment: .topLeading) {
                ForEach(screens) { display in
                    let r = display.bounds
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(.secondary.opacity(0.5)))
                        .overlay(Text(display.name).font(.caption.bold()).multilineTextAlignment(.center)
                            .lineLimit(2).minimumScaleFactor(0.7).padding(10))
                        .frame(width: max(1, r.width * scale - 3), height: max(1, r.height * scale - 3))
                        .position(x: origin.x + r.midX * scale, y: origin.y + r.midY * scale)
                }
                ForEach(control.routes) { route in
                    if route.id != active.id {
                        segment(route, source: true, scale: scale, origin: origin, editable: false)
                    }
                }
                segment(active, source: true, scale: scale, origin: origin, editable: true)
                segment(active, source: false, scale: scale, origin: origin, editable: true)
            }.frame(width: view.size.width, height: view.size.height, alignment: .topLeading)
                .coordinateSpace(name: "passageMap")
        }
    }

    private func segment(_ route: EdgePassage, source: Bool, scale: CGFloat,
                         origin: CGPoint, editable: Bool) -> some View {
        let side = source ? route.side : route.side.opposite
        let rect = source ? route.source.bounds : route.target.bounds
        let range = source ? route.sourceRange : route.targetRange
        let extent = source ? route.blocked : side.extent(rect)
        let color: Color = !editable ? .secondary : source ? .blue : .orange
        func point(_ t: CGFloat) -> CGPoint {
            let p = side.point(rect, at: t, inset: 9 / scale)
            return CGPoint(x: origin.x + p.x * scale, y: origin.y + p.y * scale)
        }
        let a = point(range.lowerBound), b = point(range.upperBound)
        let length = max(4, (range.upperBound - range.lowerBound) * scale)
        func edit(_ upper: Bool, _ value: CGFloat) {
            var rule = route.rule
            let x = max(0, min(1, value))
            let span = min(0.2, 17 / ((extent.upperBound - extent.lowerBound) * scale))
            if source {
                if upper { rule.end = min(1, max(rule.start + span, x)) }
                else { rule.start = max(0, min(rule.end - span, x)) }
            } else {
                if upper { rule.exit = min(1, max(rule.entry + span, x)) }
                else { rule.entry = max(0, min(rule.exit - span, x)) }
            }
            control.save(rule, for: route.id)
        }
        return ZStack(alignment: .topLeading) {
            Capsule().fill(color.opacity(route.rule.enabled ? 1 : 0.35))
                .frame(width: side.horizontal ? length : 5, height: side.horizontal ? 5 : length)
                .padding(5).contentShape(Rectangle()).onTapGesture { selected = route.id }
                .position(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            if editable {
                ForEach([false, true], id: \.self) { upper in
                    Circle().fill(color).overlay(Circle().stroke(.white, lineWidth: 2))
                        .frame(width: 13, height: 13).shadow(radius: 1)
                        .padding(3).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("passageMap"))
                            .onChanged { drag in
                                let x = (side.along(drag.location) - side.along(origin)) / scale
                                edit(upper, (x - extent.lowerBound) / (extent.upperBound - extent.lowerBound))
                            })
                        .accessibilityLabel((source ? localizedUI("Saída", "From") : localizedUI("Entrada", "To"))
                            + (upper ? localizedUI(", fim", ", end") : localizedUI(", início", ", start")))
                        .accessibilityAdjustableAction { direction in
                            let x = upper ? range.upperBound : range.lowerBound
                            let fraction = (x - extent.lowerBound) / (extent.upperBound - extent.lowerBound)
                            edit(upper, fraction + (direction == .increment ? 0.02 : -0.02))
                        }
                        .position(upper ? b : a)
                }
            }
        }
    }
}

private struct PhysicalMap: View {
    @ObservedObject var control: PassageController
    @State private var selected: String?
    @GestureState private var moving: (id: String, shift: CGSize)?

    var body: some View {
        if let active = control.displays.first(where: { $0.id == selected }) ?? control.displays.first {
            HStack(spacing: 16) {
                map(active)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 12) {
                    Picker(localizedUI("Tela", "Display"), selection: Binding(
                        get: { active.id }, set: { selected = $0 }
                    )) {
                        ForEach(control.displays) { display in Text(display.screen.name).tag(display.id) }
                    }
                    Divider()
                    adjustment(localizedUI("Horizontal", "Horizontal"), active, \.x)
                    adjustment(localizedUI("Vertical", "Vertical"), active, \.y)
                    let diagonal = Double(hypot(active.size.width, active.size.height)) / 25.4
                    HStack {
                        Text(localizedUI("Diagonal", "Diagonal"))
                        Spacer()
                        let measurement = diagonal * Double(active.calibration.scale)
                        let inches = Binding(get: { measurement }, set: { number in
                            var c = active.calibration
                            c.scale = CGFloat(number / diagonal)
                            control.calibrate(c, for: active.id)
                        })
                        TextField(localizedUI("Polegadas", "Inches"), value: inches,
                                  format: .number.precision(.fractionLength(1)))
                            .multilineTextAlignment(.trailing).frame(width: 55)
                        Text("″")
                        Stepper(localizedUI("Diagonal", "Diagonal"), value: inches,
                                in: diagonal * 0.3 ... diagonal * 3, step: 0.1).labelsHidden()
                    }
                    Button(localizedUI("Redefinir esta tela", "Reset this display")) {
                        control.calibrate(DisplayCalibration(), for: active.id)
                    }
                }.frame(width: 226)
            }
            Text(localizedUI(
                "Arraste as telas para reproduzir sua mesa. Confira a diagonal de cada tela. O ponteiro mantém a mesma altura ou coluna onde as telas se encontram. Fora dessa área, valem as passagens das bordas bloqueadas.",
                "Drag the displays to match your desk. Check each diagonal. The pointer stays at the same height or column where displays meet. Elsewhere the blocked edge rules apply."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func adjustment(_ title: String, _ display: PhysicalDisplay,
                            _ key: WritableKeyPath<DisplayCalibration, CGFloat>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(Int(display.calibration[keyPath: key].rounded())) mm").monospacedDigit()
            Stepper(title, value: Binding(get: { display.calibration[keyPath: key] }, set: { n in
                var c = display.calibration
                c[keyPath: key] = n
                control.calibrate(c, for: display.id)
            }), in: -3000 ... 3000).labelsHidden()
        }
    }

    private func map(_ active: PhysicalDisplay) -> some View {
        GeometryReader { geo in
            let bounds = control.displays.reduce(CGRect.null) { $0.union($1.frame) }
            let scale = max(0.001, min((geo.size.width - 32) / bounds.width, (geo.size.height - 32) / bounds.height))
            ForEach(control.displays) { display in
                let rect = display.frame
                let chosen = active.id == display.id
                let shift = moving?.id == display.id ? moving?.shift ?? .zero : .zero
                RoundedRectangle(cornerRadius: 7)
                    .fill(chosen ? Color.accentColor.opacity(0.15) : Color(nsColor: .controlBackgroundColor))
                    .overlay(RoundedRectangle(cornerRadius: 7)
                        .stroke(chosen ? Color.accentColor : Color.secondary, lineWidth: chosen ? 2 : 1))
                    .overlay(Text(display.screen.name).font(.caption.bold()).lineLimit(2)
                        .minimumScaleFactor(0.65).multilineTextAlignment(.center).padding(5))
                    .frame(width: max(1, rect.width * scale - 4), height: max(1, rect.height * scale - 4))
                    .contentShape(Rectangle())
                    .onTapGesture { selected = display.id }
                    .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("physicalMap"))
                        .updating($moving) { value, state, _ in state = (display.id, value.translation) }
                        .onEnded { value in
                            selected = display.id
                            var c = display.calibration
                            c.x += (value.translation.width / scale).rounded()
                            c.y += (value.translation.height / scale).rounded()
                            control.calibrate(c, for: display.id)
                        })
                    .position(x: geo.size.width / 2 + (rect.midX - bounds.midX) * scale + shift.width,
                              y: geo.size.height / 2 + (rect.midY - bounds.midY) * scale + shift.height)
                    .zIndex(moving?.id == display.id ? 2 : chosen ? 1 : 0)
            }
        }.coordinateSpace(name: "physicalMap").clipped()
    }
}
