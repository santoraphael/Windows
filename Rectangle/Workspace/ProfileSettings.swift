import MASShortcut
import SwiftUI

struct SlotEditor: View {
    @Binding var slot: Slot
    @ObservedObject var model: LayoutCoordinator
    let action: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !action {
                HStack {
                    Menu(localizedUI("Em execução", "Running")) {
                        Button(localizedUI("Qualquer app", "Any app")) {
                            slot.bundle = "*"
                            slot.app = "*"
                        }
                        ForEach(model.windows) { w in
                            Button("\(w.app) · \(w.order+1)") {
                                slot.bundle = w.bundle
                                slot.app = w.app
                                slot.order = w.order
                                model.affinity[slot.id] = w.id
                            }
                        }
                    }.fixedSize()
                    TextField("Bundle ID", text: $slot.bundle)
                    TextField(localizedUI("Rótulo", "Label"), text: $slot.app)
                    Toggle(localizedUI("Restantes", "Remaining"), isOn: $slot.remaining)
                }
                HStack {
                    Picker(localizedUI("Título", "Title"), selection: $slot.rule) {
                        Text(localizedUI("Ignorar", "Ignore")).tag(TitleRule.none)
                        Text(localizedUI("Exato", "Exact")).tag(TitleRule.exact)
                        Text(localizedUI("Contém", "Contains")).tag(TitleRule.contains)
                        Text("Regex").tag(TitleRule.regex)
                        Text(localizedUI("Semelhante", "Similar")).tag(TitleRule.similar)
                    }.fixedSize().onChange(of: slot.rule) { if slot.rule == .none { slot.title = "" } }
                    if slot.rule != .none {
                        TextField(localizedUI("Título ou expressão", "Title or pattern"), text: $slot.title)
                    }
                    if !slot.valid { Text(localizedUI("Confira a regra", "Check this rule")).foregroundStyle(.red) }
                }
            }
            HStack {
                Picker(localizedUI("Destino", "Target"), selection: $slot.target) {
                    Text(localizedUI("Principal", "Primary")).tag("primary")
                    Text(localizedUI("Integrada", "Built-in")).tag("internal")
                    Text(localizedUI("Atual", "Current")).tag("current")
                    Text(localizedUI("Próxima", "Next")).tag("next")
                    Text(localizedUI("Anterior", "Previous")).tag("previous")
                    ForEach(Array(model.topology.ordered.enumerated()), id: \.offset) { i, s in
                        Text("\(i+1) · \(s.label)").tag(s.id)
                        Text(localizedUI("Posição", "Position") + " \(i+1)").tag("index:\(i)")
                    }
                    ForEach(0..<3) { i in Text(localizedUI("Externa", "External") + " \(i+1)").tag("external:\(i)") }
                    if model.topology.target(slot.target, from: .zero) == nil && !slot.target.hasPrefix("external:") {
                        Text(localizedUI("Desconectada", "Disconnected")).tag(slot.target)
                    }
                }
                Picker(localizedUI("Âncora", "Anchor"), selection: $slot.frame.anchor) {
                    ForEach(0..<9) { Text(["↖", "↑", "↗", "←", "•", "→", "↙", "↓", "↘"][$0]).tag($0) }
                }.fixedSize()
                Picker(
                    "",
                    selection: Binding(
                        get: { slot.frame.points },
                        set: { points in
                            if let screen = model.topology.target(slot.target, from: .zero)
                                ?? model.topology.screens.first
                            {
                                slot.frame = .capture(
                                    slot.frame.frame(in: screen.area), in: screen.area, points: points)
                            }
                        })
                ) {
                    Text("%").tag(false)
                    Text("pt").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 80)
            }
            HStack {
                number("X", $slot.frame.x)
                number("Y", $slot.frame.y)
                number(localizedUI("L", "W"), $slot.frame.w)
                number(localizedUI("A", "H"), $slot.frame.h)
                Toggle(localizedUI("Manter L", "Keep W"), isOn: $slot.frame.keepWidth)
                Toggle(localizedUI("Manter A", "Keep H"), isOn: $slot.frame.keepHeight)
            }
            if let screen = model.topology.target(slot.target, from: .zero) ?? model.topology.screens.first {
                let r = slot.frame.frame(in: screen.area)
                if model.windows.contains(where: {
                    $0.bundle == slot.bundle
                        && (!$0.resizable || $0.minimum.width > r.width || $0.minimum.height > r.height)
                }) {
                    Label(
                        localizedUI("O aplicativo pode limitar este tamanho.", "The app may limit this size."),
                        systemImage: "exclamationmark.triangle"
                    ).foregroundStyle(.orange)
                }
                if action {
                    Menu(localizedUI("Salvar medidas como variação", "Save dimensions as override")) {
                        ForEach(
                            [
                                screen.id, "\(Int(screen.bounds.width))x\(Int(screen.bounds.height))", "landscape",
                                "portrait",
                            ], id: \.self
                        ) { key in
                            Button(key) {
                                var map = slot.variant ?? [:]
                                map[key] = slot.frame
                                slot.variant = map
                            }
                        }
                        Button(localizedUI("Limpar variações", "Clear overrides")) { slot.variant = nil }
                    }.fixedSize()
                }
            }
        }.textFieldStyle(.roundedBorder)
    }
    func number(_ label: String, _ value: Binding<CGFloat>) -> some View {
        HStack(spacing: 3) {
            Text(label)
            TextField(
                label, value: Binding<Double>(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = $0 }),
                format: .number.precision(.fractionLength(0...3))
            )
            .frame(minWidth: 44)
        }
    }
}

struct ProfileSettings: View {
    @ObservedObject var model: LayoutCoordinator
    @AppStorage("windows.repeat") var repeated = "cycle"
    @AppStorage("windows.noCorners") var noCorners = false
    @AppStorage("windows.reset") var reset = false
    @AppStorage("windows.center") var center = false
    @State var aliases = UserDefaults.standard.dictionary(forKey: "windows.alias") as? [String: String] ?? [:]
    @State var skip = UserDefaults.standard.stringArray(forKey: "windows.skip") ?? []
    var body: some View {
        Form {
            automation
            displays
            controls
            bindings
        }.formStyle(.grouped)
    }
    var automation: some View {
        Section(localizedUI("Restauração automática", "Automatic restoration")) {
            Toggle(
                localizedUI(
                    "Memorizar a última disposição de cada conjunto de telas",
                    "Remember the last arrangement per display setup"), isOn: $model.memory
            )
            .onChange(of: model.memory) {
                model.settings()
                if model.memory { model.scheduleMemory() }
            }
            HStack {
                ForEach(Trigger.allCases, id: \.self) { trigger in
                    Toggle(
                        label(trigger),
                        isOn: Binding(
                            get: { model.triggers.contains(trigger.rawValue) },
                            set: { yes in
                                if yes {
                                    model.triggers.insert(trigger.rawValue)
                                } else {
                                    model.triggers.remove(trigger.rawValue)
                                }
                                model.settings()
                            }))
                }
            }
            Text(
                localizedUI(
                    "Prioridade por ordem da lista dentro de cada nível. Exato, mesmo hardware, memória e alternativo.",
                    "List order breaks ties. Exact configuration, same hardware, memory, then fallback.")
            ).font(.caption)
        }
    }
    var displays: some View {
        Section(
            localizedUI(
                "Telas em ordem espacial · atribua nomes únicos a telas idênticas",
                "Spatial order · assign unique names to identical displays")
        ) {
            ForEach(Array(model.topology.ordered.enumerated()), id: \.offset) { i, s in
                HStack {
                    Text("\(i+1) · " + s.label)
                    Text("\(Int(s.area.width)) × \(Int(s.area.height)) pt").foregroundStyle(.secondary)
                    if let screen = NSScreen.screens.first(where: { $0.frame.screenFlipped == s.bounds }) {
                        let base = ScreenTopologyService.identity(screen)
                        let index = model.topology.ordered.prefix(i).filter { m in
                            NSScreen.screens.contains {
                                $0.frame.screenFlipped == m.bounds && ScreenTopologyService.identity($0) == base
                            }
                        }.count
                        TextField(
                            localizedUI("Apelido", "Alias"),
                            text: Binding(
                                get: { aliases["\(base)#\(index)"] ?? "" }, set: { aliases["\(base)#\(index)"] = $0 })
                        ).textFieldStyle(.roundedBorder)
                    }
                    Toggle(
                        localizedUI("Pular", "Skip"),
                        isOn: Binding(
                            get: { skip.contains(s.id) },
                            set: { yes in
                                skip.removeAll { $0 == s.id }
                                if yes { skip.append(s.id) }
                                UserDefaults.standard.set(skip, forKey: "windows.skip")
                            }))
                }
            }
            Button(localizedUI("Confirmar nomes e atualizar telas", "Confirm names and refresh displays")) {
                UserDefaults.standard.set(aliases, forKey: "windows.alias")
                model.transition(nil)
            }
        }
    }
    var controls: some View {
        Section(localizedUI("Setas sequenciais", "Sequential arrows")) {
            Toggle(
                localizedUI("Ativar combinação + setas", "Enable modifier combination + arrows"), isOn: $model.arrows
            ).onChange(of: model.arrows) { model.settings() }
            Picker(localizedUI("Modificadores", "Modifiers"), selection: $model.flags) {
                Text("⌃⌥⌘").tag(0x1c0000)
                Text("⌃⌥").tag(0xc0000)
                Text("⌃⇧⌥").tag(0xe0000)
                Text("⇧⌥⌘").tag(0x1a0000)
            }.onChange(of: model.flags) { model.settings() }
            Picker(localizedUI("Repetir", "Repeat"), selection: $repeated) {
                Text("½ → ⅔ → ⅓").tag("cycle")
                Text(localizedUI("Outra tela", "Cross displays")).tag("cross")
                Text(localizedUI("Manter", "Stay")).tag("stay")
            }
            Toggle(localizedUI("Desativar cantos compostos", "Disable composed corners"), isOn: $noCorners)
            Toggle(localizedUI("Reiniciar ao soltar", "Reset on release"), isOn: $reset).onChange(of: reset) {
                model.bind()
            }
            Toggle(localizedUI("Centralizar ao trocar de tela", "Center after display transfer"), isOn: $center)
            ForEach(model.conflicts, id: \.self) { Text($0).foregroundStyle(.orange) }
        }
    }
    var bindings: some View {
        Section(localizedUI("Atalhos", "Shortcuts")) {
            ForEach(model.commands + model.extraMenu, id: \.0) { pair in
                HStack {
                    Text(pair.1)
                    Spacer()
                    Hotkey(key: pair.0)
                }
            }
        }
    }
    func label(_ t: Trigger) -> String {
        switch t {
        case .connect: return localizedUI("Conectar", "Connect")
        case .disconnect: return localizedUI("Desconectar", "Disconnect")
        case .wake: return localizedUI("Despertar", "Wake")
        case .created: return localizedUI("Nova janela", "New window")
        case .login: return localizedUI("Iniciar", "Launch")
        }
    }
}

extension LayoutCoordinator {
    func exportLibrary() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Windows-layouts.json"
        guard panel.runModal() == .OK, let path = panel.url else { return }
        do {
            let shortcuts = allKeys.reduce(into: [String: Shortcut]()) { result, key in
                if let k = ShortcutCycle.shortcut(forDefaultsKey: "windows." + key) {
                    result[key] = Shortcut(masShortcut: k)
                }
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(LibraryFile(layouts: desks, shortcuts: shortcuts)).write(to: path, options: .atomic)
        } catch { summary = error.localizedDescription }
    }
    func importLibrary() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let path = panel.url else { return }
        do {
            let file = try repository.read(path)
            let alert = NSAlert()
            alert.messageText = localizedUI("Importar layouts?", "Import layouts?")
            alert.informativeText =
                file.layouts.prefix(8).map { "\($0.name) · \($0.slots.count) · \($0.mode.rawValue)" }.joined(
                    separator: "\n") + "\n\(file.layouts.count) layouts · \(file.shortcuts?.count ?? 0) "
                + localizedUI(
                    "atalhos. Revise abertura de apps e perfis.", "shortcuts. Review app launches and profiles.")
            alert.addButton(withTitle: localizedUI("Adicionar", "Merge"))
            alert.addButton(withTitle: localizedUI("Cancelar", "Cancel"))
            alert.addButton(withTitle: localizedUI("Substituir", "Replace"))
            let answer = alert.runModal()
            guard answer != .alertSecondButtonReturn else { return }
            var list = answer == .alertFirstButtonReturn ? desks : []
            let previousKeys = Set(allKeys)
            let old = allKeys.reduce(into: [String: Shortcut]()) { result, key in
                if let k = ShortcutCycle.shortcut(forDefaultsKey: "windows." + key) {
                    result[key] = Shortcut(masShortcut: k)
                }
            }
            try repository.save(LibraryFile(layouts: desks, shortcuts: old), as: "backup-" + UUID().uuidString)
            for item in file.layouts {
                if list.contains(where: { $0.id == item.id }) { list.append(item.copy()) } else { list.append(item) }
            }
            guard store(list, as: "layouts", backup: true) else { return }
            desks = list
            if answer == .alertThirdButtonReturn {
                for key in previousKeys { UserDefaults.standard.removeObject(forKey: "windows." + key) }
            }
            for (key, value) in file.shortcuts ?? [:]
            where allKeys.contains(key) && (answer == .alertThirdButtonReturn || !previousKeys.contains(key)) {
                let transform = ValueTransformer(forName: .init(rawValue: MASDictionaryTransformerName))
                UserDefaults.standard.set(
                    transform?.reverseTransformedValue(value.toMASSHortcut()), forKey: "windows." + key)
            }
            selected = list.first?.id
            settings()
        } catch { summary = localizedUI("JSON inválido. Nenhuma alteração.", "Invalid JSON. No changes made.") }
    }
}
