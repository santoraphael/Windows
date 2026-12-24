import SwiftUI

struct CommandChoice: View {
    @ObservedObject var model: LayoutCoordinator
    let assign: (String) -> Void
    static let presets: [WindowAction] =
        DirectionalGesture.presets + [.maximize, .center, .firstThird, .firstTwoThirds, .lastThird, .lastTwoThirds]
    var body: some View {
        ForEach(Self.presets, id: \.name) { a in Button(a.displayName ?? a.name) { assign(a.name) } }
        Divider()
        ForEach(model.desks) { desk in Button(desk.name) { assign(desk.id.uuidString) } }
    }
    static func title(_ name: String, _ model: LayoutCoordinator) -> String {
        model.desks.first { $0.id.uuidString == name }?.name ?? presets.first { $0.name == name }?.displayName ?? name
    }
}

struct ActionOptions: View {
    @Binding var desk: Desk
    @ObservedObject var model: LayoutCoordinator
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Toggle(
                    localizedUI("Favorita", "Favorite"),
                    isOn: Binding(get: { desk.favorite == true }, set: { desk.favorite = $0 }))
                Toggle(
                    localizedUI("Zona de arraste ⇧", "Drop zone ⇧"),
                    isOn: Binding(get: { desk.zone == true }, set: { desk.zone = $0 }))
                Menu(localizedUI("Ao repetir", "On repeat")) {
                    Button(localizedUI("Restaurar", "Restore")) { append("restore") }
                    CommandChoice(model: model, assign: append)
                }.fixedSize()
                if desk.sequence?.isEmpty == false {
                    Button(localizedUI("Limpar", "Clear")) { desk.sequence = nil }
                }
            }
            Text(([desk.name] + (desk.sequence ?? []).map { CommandChoice.title($0, model) }).joined(separator: " → "))
                .font(.caption)
        }
    }
    func append(_ key: String) { desk.sequence = (desk.sequence ?? []) + [key] }
}

struct WorkspaceTools: View {
    @ObservedObject var model: LayoutCoordinator
    @AppStorage("windows.gesture") var enabled = false
    @AppStorage("windows.middle") var middle = false
    @AppStorage("windows.gestureFlags") var flags = 0x140000
    @AppStorage("windows.distance") var threshold = 24.0
    @AppStorage("windows.long") var longer = 150.0
    @AppStorage("windows.quickGesture") var quick = false
    @AppStorage("windows.zones") var zones = false
    @AppStorage("windows.retile") var reflow = false
    @AppStorage("windows.step") var step = 20
    @State private var change = 0

    var body: some View {
        Form {
            Section(localizedUI("Zonas e grupos", "Zones and groups")) {
                Toggle(
                    localizedUI(
                        "Segure ⇧ ao arrastar uma janela. Esc cancela. A primeira zona da lista vence.",
                        "Hold ⇧ while dragging. Esc cancels. The first matching zone wins."), isOn: $zones)
                HStack {
                    Text(localizedUI("Adicionar zonas editáveis", "Add editable zones"))
                    Spacer()
                    ForEach([2, 3, 4, 5], id: \.self) { n in
                        let rows = n == 5 ? 1 : n
                        Button("\(n)×\(rows)") { create(WorkspaceActions.grid(n, rows)) }
                    }
                    Button("⅔ + ⅓") {
                        var pair = WorkspaceActions.grid(2, 1)
                        pair[0].name = "⅔"
                        pair[1].name = "⅓"
                        pair[0].slots[0].frame.w = 200 / 3
                        pair[1].slots[0].frame = FrameSpec(x: 200 / 3, w: 100 / 3)
                        create(pair)
                    }
                }
                Toggle(
                    localizedUI(
                        "Reorganizar o par ou trio ao fechar ou minimizar",
                        "Reflow pair or trio on closing or minimizing"), isOn: $reflow
                ).onChange(of: reflow) { model.refreshObservers() }
                Stepper(localizedUI("Passo", "Step") + " · \(step) pt", value: $step, in: 1...250)
            }
            Section(localizedUI("Gestos direcionais", "Directional gestures")) {
                Toggle(localizedUI("Ativar gestos do cursor", "Enable pointer gestures"), isOn: $enabled).onChange(
                    of: enabled
                ) { model.onChange() }
                if enabled {
                    Toggle(localizedUI("Usar botão central do mouse", "Use middle mouse button"), isOn: $middle)
                        .onChange(of: middle) { model.onChange() }
                    if !middle {
                        Picker(localizedUI("Manter", "Hold"), selection: $flags) {
                            Text("⌃⌘").tag(0x140000)
                            Text("⌘").tag(0x100000)
                            Text("⌃").tag(0x40000)
                        }.onChange(of: flags) { model.onChange() }
                    }
                    Text(
                        localizedUI(
                            "Acrescente ⌥ para mover ou ⇧ para redimensionar antes de iniciar o gesto. Solte para aplicar.",
                            "Hold ⌥ to move or ⇧ to resize before starting. Release to apply.")
                    ).font(.caption)
                    Toggle(localizedUI("Gesto rápido sem prévia", "Quick gesture without preview"), isOn: $quick)
                    Slider(value: $threshold, in: 8...80, step: 2) {
                        Text(localizedUI("Mínimo", "Minimum") + " · \(Int(threshold)) pt")
                    }
                    Slider(value: $longer, in: 90...450, step: 5) {
                        Text(localizedUI("Longo", "Long") + " · \(Int(longer)) pt")
                    }
                    ForEach(0..<8) { i in
                        HStack {
                            Text(DirectionalGesture.sectors[i]).font(.title3)
                            assignment(i, false)
                            assignment(i, true)
                        }
                    }.id(change)
                }
            }
            DrawerSettings()
            AdditionalSettings(model: model)
            AutomationSettings(model: model)
            Section("JSON") {
                Button(localizedUI("Exportar layouts e atalhos", "Export layouts and shortcuts")) {
                    model.exportLibrary()
                }
                Button(localizedUI("Importar com prévia", "Preview import")) { model.importLibrary() }
            }
        }.formStyle(.grouped)
    }
    func create(_ values: [Desk]) {
        zones = true
        model.commit(model.desks + values, choose: values.first?.id)
    }
    func assignment(_ i: Int, _ long: Bool) -> some View {
        let key = "windows.map.\(long).\(i)"
        let name =
            UserDefaults.standard.string(forKey: key)
            ?? (long ? DirectionalGesture.long : DirectionalGesture.presets)[i].name
        return Menu((long ? "2 · " : "1 · ") + CommandChoice.title(name, model)) {
            CommandChoice(model: model) { name in
                UserDefaults.standard.set(name, forKey: key)
                change += 1
            }
        }
    }
}

struct AdditionalSettings: View {
    @ObservedObject var model: LayoutCoordinator
    @AppStorage("windows.todoScreen") var target = ""
    var body: some View {
        Section(localizedUI("Painel lateral do Todo Mode", "Todo Mode sidebar")) {
            Picker(localizedUI("Tela reservada", "Reserved display"), selection: $target) {
                Text(localizedUI("Seguir janela", "Follow window")).tag("")
                ForEach(model.topology.screens) { s in Text(s.label).tag(s.id) }
            }.onChange(of: target) { TodoManager.moveAllIfNeeded(false) }
        }
    }
}
