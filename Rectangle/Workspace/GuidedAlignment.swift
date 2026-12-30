import SwiftUI

/// One fixed reference and one movable line at a time. The map is a
/// diagram of the panels, so moving the slider moves the yellow line.
struct GuidedAlignment: View {
    @ObservedObject var control: PassageController
    @ObservedObject var guides: AlignmentGuides
    let desk: ThreeDisplayDesk
    let close: () -> Void
    let arrange: () -> Void
    let advanced: () -> Void
    @State private var laptop = false
    @State private var originals: [String: DisplayCalibration] = [:]
    @State private var undoAvailable = false

    private var moving: PhysicalDisplay { laptop ? desk.laptop : desk.left }
    private var position: CGFloat { laptop ? desk.split : desk.leftFraction }
    private var range: ClosedRange<CGFloat> { laptop ? desk.laptopRange : desk.heightRange }
    private var strips: [CGRect] { desk.lines(forLaptop: laptop) }
    private var enabled: Bool { control.enabled && control.continuous }

    var body: some View {
        VStack(spacing: 15) {
            HStack {
                Button { if laptop { switchStep() } } label: {
                    Label(localizedUI("1. Monitores", "1. Monitors"), systemImage: "display.2")
                }.foregroundStyle(laptop ? Color.secondary : Color.accentColor)
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                Button { if !laptop { switchStep() } } label: {
                    Label("2. MacBook", systemImage: "laptopcomputer")
                }.foregroundStyle(laptop ? Color.accentColor : Color.secondary)
                Spacer()
                Button(localizedUI("Disposição", "Arrange"), action: arrange)
                Button(localizedUI("Avançado", "Advanced"), action: advanced)
            }.font(.headline).buttonStyle(.plain)
            diagram
            VStack(spacing: 5) {
                Text(laptop
                     ? localizedUI("Aponte a linha amarela para a divisão entre os monitores", "Point the yellow line at the gap between the monitors")
                     : localizedUI("Alinhe a linha amarela com a azul", "Line up the yellow line with the blue one"))
                    .font(.title2.bold())
                Text(laptop
                     ? localizedUI("Olhe para a borda de cima do MacBook. Mova a linha até ela ficar logo abaixo da divisão.",
                                   "Look at the top of your MacBook. Move the line until it sits just under the gap.")
                     : localizedUI("Olhe para os dois monitores da mesa. Mova a linha da esquerda até as duas ficarem na mesma altura.",
                                   "Look at your two monitors. Move the left line until both are at the same height."))
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            HStack(spacing: 16) {
                arrow(-1)
                Slider(value: Binding(
                    get: { min(range.upperBound, max(range.lowerBound, position)) },
                    set: { move(to: $0) }
                ), in: range) { Text(localizedUI("Mover linha amarela", "Move yellow line")) }
                    .labelsHidden().frame(maxWidth: 360)
                arrow(1)
            }
            HStack(spacing: 18) {
                Button(guides.showing ? localizedUI("Ocultar linhas", "Hide lines") : localizedUI("Mostrar linhas", "Show lines")) {
                    if guides.showing { guides.hide() }
                    else { show() }
                }
                Button(laptop ? localizedUI("Centralizar", "Center") : localizedUI("Alinhar pela base", "Align bottoms")) {
                    let fraction = laptop ? 0.5 : 1 - desk.right.frame.height / (2 * desk.left.frame.height)
                    move(to: fraction)
                }
            }.buttonStyle(.link)
            Divider()
            HStack(spacing: 14) {
                if undoAvailable {
                    Button(localizedUI("Desfazer ajustes", "Undo changes")) {
                        for (id, c) in originals { control.calibrate(c, for: id) }
                        undoAvailable = false
                    }
                }
                if !enabled {
                    Button(localizedUI("Ativar movimento contínuo", "Enable continuous movement")) {
                        control.continuous = true
                        control.enabled = true
                    }
                } else {
                    Text(localizedUI("Salvo automaticamente", "Saved automatically")).foregroundStyle(.secondary)
                }
                Spacer()
                if laptop { Button(localizedUI("Voltar", "Back")) { switchStep() } }
                Button(laptop ? localizedUI("Concluído", "Done") : localizedUI("Próximo → MacBook", "Next → MacBook")) {
                    if laptop { guides.hide(); close() } else { switchStep() }
                }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(minWidth: 760, minHeight: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            originals = Dictionary(uniqueKeysWithValues: [desk.left, desk.laptop].map { ($0.id, $0.calibration) })
            if !strips.isEmpty { guides.show(strips, highlightLast: true) }
        }
        .onChange(of: strips) { _, frames in
            if guides.showing { guides.show(frames, highlightLast: true) }
        }
        .onExitCommand { if guides.showing { guides.hide() } else { close() } }
    }

    private func show() {
        if strips.isEmpty { move(to: 0.5) }
        else { guides.show(strips, highlightLast: true) }
    }

    private func switchStep() {
        laptop.toggle()
        show()
    }

    private func move(to fraction: CGFloat) {
        let next = min(range.upperBound, max(range.lowerBound, fraction))
        let value = desk.calibration(forLaptop: laptop, fraction: next)
        guard value.valid else { return }
        control.calibrate(value, for: moving.id)
        undoAvailable = true
        if let updated = ThreeDisplayDesk(control.displays) {
            guides.show(updated.lines(forLaptop: laptop), highlightLast: true)
        }
    }

    private func arrow(_ sign: CGFloat) -> some View {
        let icon = laptop ? (sign < 0 ? "arrow.left" : "arrow.right") : (sign < 0 ? "arrow.up" : "arrow.down")
        let name = laptop ? (sign < 0 ? localizedUI("Esquerda", "Left") : localizedUI("Direita", "Right"))
                          : (sign < 0 ? localizedUI("Subir", "Up") : localizedUI("Descer", "Down"))
        return Button {
            move(to: position + sign / (laptop ? moving.frame.width : moving.frame.height))
        } label: {
            Label(name, systemImage: icon).frame(minWidth: 72)
        }.controlSize(.large)
    }

    private var diagram: some View {
        GeometryReader { geo in
            let ratio = min(1.45, max(0.72, desk.left.frame.height / desk.right.frame.height))
            let half = min((geo.size.width - 80) / 2, (geo.size.height - 42) / (max(ratio, 1) * 0.42 + 0.27))
            let h = half * 0.42
            let w = half * 0.43
            let fraction = min(1, max(0, desk.split))
            VStack(spacing: 7) {
                HStack(alignment: .bottom, spacing: 7) {
                    panel(desk.left, selected: !laptop)
                        .overlay(alignment: .trailing) { marker(left: true) }
                        .frame(width: half, height: h * ratio)
                    panel(desk.right, selected: false)
                        .overlay(alignment: .leading) { marker(left: false) }
                        .frame(width: half, height: h)
                }
                panel(desk.laptop, selected: laptop)
                    .frame(width: w, height: w * 0.62)
                    .overlay(alignment: .topLeading) {
                        if laptop {
                            Rectangle().fill(.yellow).frame(width: 3, height: w * 0.23)
                                .offset(x: w * fraction - 1.5)
                        }
                    }

            }.position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .background(Color(red: 0.065, green: 0.095, blue: 0.15), in: RoundedRectangle(cornerRadius: 15))
    }

    private func marker(left: Bool) -> some View {
        GeometryReader { geo in
            if laptop {
                Rectangle().fill(.cyan).frame(width: 3, height: geo.size.height * 0.38)
                    .position(x: left ? geo.size.width - 1.5 : 1.5, y: geo.size.height * 0.81)
            } else {
                Rectangle().fill(left ? Color.yellow : .cyan)
                    .frame(width: geo.size.width * 0.29, height: 3)
                    .position(x: geo.size.width * (left ? 0.855 : 0.145),
                              y: geo.size.height * (left ? min(1, max(0, desk.leftFraction)) : 0.5))
            }
        }
    }

    private func panel(_ display: PhysicalDisplay, selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        let name = display.screen.builtIn ? "MacBook" : display.screen.name
        return shape
            .fill(LinearGradient(colors: selected ? [.blue, .indigo] : [Color(white: 0.33), Color(white: 0.19)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(shape.stroke(.white.opacity(0.4)))
            .overlay(Text(name).foregroundStyle(.white).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity).padding(.horizontal, 15))
    }
}
