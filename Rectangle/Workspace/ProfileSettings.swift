import SwiftUI
import MASShortcut

struct SlotEditor: View {
    @Binding var slot: Slot
    @ObservedObject var model: LayoutCoordinator
    let action: Bool
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            if !action {
                HStack {
                    Menu(orla("Em execução","Running")) {
                        Button(orla("Qualquer app","Any app")) { slot.bundle = "*"; slot.app = "*" }
                        ForEach(model.windows) { w in
                            Button("\(w.app) · \(w.order+1)") {
                                slot.bundle = w.bundle; slot.app = w.app; slot.order = w.order
                                model.affinity[slot.id] = w.id
                            }
                        }
                    }.fixedSize()
                    TextField("Bundle ID",text:$slot.bundle)
                    TextField(orla("Rótulo","Label"),text:$slot.app)
                    Toggle(orla("Restantes","Remaining"),isOn:$slot.remaining)
                }
                HStack {
                    Picker(orla("Título","Title"),selection:$slot.rule) {
                        ForEach(TitleRule.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }.fixedSize().onChange(of:slot.rule) { if slot.rule == .none { slot.title = "" } }
                    if slot.rule != .none {
                        TextField(orla("Título ou expressão","Title or pattern"),text:$slot.title)
                    }
                    if !slot.valid { Text(orla("Confira a regra","Check this rule")).foregroundStyle(.red) }
                }
            }
            HStack {
                Picker(orla("Destino","Target"),selection:$slot.target) {
                    Text(orla("Principal","Primary")).tag("primary")
                    Text(orla("Integrada","Built-in")).tag("internal")
                    Text(orla("Atual","Current")).tag("current")
                    Text(orla("Próxima","Next")).tag("next")
                    Text(orla("Anterior","Previous")).tag("previous")
                    ForEach(Array(model.topology.ordered.enumerated()),id:\.offset) { i,s in
                        Text("\(i+1) · \(s.label)").tag(s.id)
                        Text(orla("Posição","Position")+" \(i+1)").tag("index:\(i)")
                    }
                    ForEach(0..<3) { i in Text(orla("Externa","External")+" \(i+1)").tag("external:\(i)") }
                    if model.topology.target(slot.target,from:.zero) == nil && !slot.target.hasPrefix("external:") {
                        Text(orla("Desconectada","Disconnected")).tag(slot.target)
                    }
                }
                Picker(orla("Âncora","Anchor"),selection:$slot.frame.anchor) {
                    ForEach(0..<9) { Text(["↖","↑","↗","←","•","→","↙","↓","↘"][$0]).tag($0) }
                }.fixedSize()
                Picker("",selection:Binding(get:{slot.frame.points},set:{ points in
                    if let screen = model.topology.target(slot.target,from:.zero) ?? model.topology.screens.first {
                        slot.frame = .capture(slot.frame.frame(in:screen.area),in:screen.area,points:points)
                    }
                })) { Text("%").tag(false); Text("pt").tag(true) }.labelsHidden().pickerStyle(.segmented).frame(width:80)
            }
            HStack {
                number("X",$slot.frame.x); number("Y",$slot.frame.y)
                number(orla("L","W"),$slot.frame.w); number(orla("A","H"),$slot.frame.h)
                Toggle(orla("Manter L","Keep W"),isOn:$slot.frame.keepWidth)
                Toggle(orla("Manter A","Keep H"),isOn:$slot.frame.keepHeight)
            }
            if let screen = model.topology.target(slot.target,from:.zero) ?? model.topology.screens.first {
                let r = slot.frame.frame(in:screen.area)
                if model.windows.contains(where:{ $0.bundle == slot.bundle && (!$0.resizable || $0.minimum.width > r.width || $0.minimum.height > r.height) }) {
                    Label(orla("O aplicativo pode limitar este tamanho.","The app may limit this size."),systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                }
                if action {
                    Menu(orla("Salvar medidas como variação","Save dimensions as override")) {
                        ForEach([screen.id,"\(Int(screen.bounds.width))x\(Int(screen.bounds.height))","landscape","portrait"],id:\.self) { key in
                            Button(key) { var map = slot.variant ?? [:]; map[key] = slot.frame; slot.variant = map }
                        }
                        Button(orla("Limpar variações","Clear overrides")) { slot.variant = nil }
                    }.fixedSize()
                }
            }
        }.textFieldStyle(.roundedBorder)
    }
    func number(_ label: String,_ value: Binding<CGFloat>) -> some View {
        HStack(spacing:3) {
            Text(label)
            TextField(label,value:Binding<Double>(get:{Double(value.wrappedValue)},set:{value.wrappedValue = $0}),format:.number.precision(.fractionLength(0...3)))
                .frame(minWidth:44)
        }
    }
}

struct ProfileSettings: View {
    @ObservedObject var model: LayoutCoordinator
    @AppStorage("windows.repeat") var repeated = "cycle"
    @AppStorage("windows.noCorners") var noCorners = false
    @AppStorage("windows.reset") var reset = false
    @AppStorage("windows.center") var center = false
    @State var aliases = UserDefaults.standard.dictionary(forKey:"windows.alias") as? [String:String] ?? [:]
    @State var skip = UserDefaults.standard.stringArray(forKey:"windows.skip") ?? []
    var body: some View {
        Form {
            automation
            displays
            controls
            bindings
        }.formStyle(.grouped)
    }
    var automation: some View {
            Section(orla("Restauração automática","Automatic restoration")) {
                Toggle(orla("Memorizar a última disposição de cada conjunto de telas","Remember the last arrangement per display setup"),isOn:$model.memory)
                    .onChange(of:model.memory) {
                        model.settings()
                        if model.memory { model.scheduleMemory() }
                    }
                HStack {
                    ForEach(Trigger.allCases,id:\.self) { trigger in
                        Toggle(label(trigger),isOn:Binding(get:{model.triggers.contains(trigger.rawValue)},set:{ yes in
                            if yes { model.triggers.insert(trigger.rawValue) } else { model.triggers.remove(trigger.rawValue) }
                            model.settings()
                        }))
                    }
                }
                Text(orla("Prioridade por ordem da lista dentro de cada nível. Exato, mesmo hardware, memória e alternativo.","List order breaks ties. Exact configuration, same hardware, memory, then fallback.")).font(.caption)
            }
    }
    var displays: some View {
            Section(orla("Telas em ordem espacial · atribua nomes únicos a telas idênticas","Spatial order · assign unique names to identical displays")) {
                ForEach(Array(model.topology.ordered.enumerated()),id:\.offset) { i,s in
                    HStack {
                        Text("\(i+1) · "+s.label)
                        Text("\(Int(s.area.width)) × \(Int(s.area.height)) pt").foregroundStyle(.secondary)
                        if let screen = NSScreen.screens.first(where:{ $0.frame.screenFlipped == s.bounds }) {
                            let base = ScreenTopologyService.identity(screen)
                            let index = model.topology.ordered.prefix(i).filter { m in
                                NSScreen.screens.contains { $0.frame.screenFlipped == m.bounds && ScreenTopologyService.identity($0) == base }
                            }.count
                            TextField(orla("Apelido","Alias"),text:Binding(get:{aliases["\(base)#\(index)"] ?? ""},set:{aliases["\(base)#\(index)"] = $0})).textFieldStyle(.roundedBorder)
                        }
                        Toggle(orla("Pular","Skip"),isOn:Binding(get:{skip.contains(s.id)},set:{ yes in
                            skip.removeAll { $0 == s.id }; if yes { skip.append(s.id) }
                            UserDefaults.standard.set(skip,forKey:"windows.skip")
                        }))
                    }
                }
                Button(orla("Confirmar nomes e atualizar telas","Confirm names and refresh displays")) {
                    UserDefaults.standard.set(aliases,forKey:"windows.alias")
                    model.transition(nil)
                }
            }
    }
    var controls: some View {
            Section(orla("Setas sequenciais","Sequential arrows")) {
                Toggle(orla("Ativar combinação + setas","Enable modifier combination + arrows"),isOn:$model.arrows).onChange(of:model.arrows) { model.settings() }
                Picker(orla("Modificadores","Modifiers"),selection:$model.flags) {
                    Text("⌃⌥⌘").tag(0x1c0000); Text("⌃⌥").tag(0xc0000); Text("⌃⇧⌥").tag(0xe0000); Text("⇧⌥⌘").tag(0x1a0000)
                }.onChange(of:model.flags) { model.settings() }
                Picker(orla("Repetir","Repeat"),selection:$repeated) {
                    Text("½ → ⅔ → ⅓").tag("cycle"); Text(orla("Outra tela","Cross displays")).tag("cross"); Text(orla("Manter","Stay")).tag("stay")
                }
                Toggle(orla("Desativar cantos compostos","Disable composed corners"),isOn:$noCorners)
                Toggle(orla("Reiniciar ao soltar","Reset on release"),isOn:$reset).onChange(of:reset) { model.bind() }
                Toggle(orla("Centralizar ao trocar de tela","Center after display transfer"),isOn:$center)
                ForEach(model.conflicts,id:\.self) { Text($0).foregroundStyle(.orange) }
            }
    }
    var bindings: some View {
            Section(orla("Atalhos","Shortcuts")) {
                ForEach(model.commands+model.extraMenu,id:\.0) { pair in
                    HStack { Text(pair.1); Spacer(); Hotkey(key:pair.0) }
                }
            }
    }
    func label(_ t: Trigger) -> String {
        switch t {
        case .connect: return orla("Conectar","Connect")
        case .disconnect: return orla("Desconectar","Disconnect")
        case .wake: return orla("Despertar","Wake")
        case .created: return orla("Nova janela","New window")
        case .login: return orla("Iniciar","Launch")
        }
    }
}

extension LayoutCoordinator {
    func exportLibrary() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Windows-layouts.json"
        guard panel.runModal() == .OK,let path = panel.url else { return }
        do {
            let shortcuts = allKeys.reduce(into:[String:Shortcut]()) { result,key in
                if let k = ShortcutCycle.shortcut(forDefaultsKey:"windows."+key) { result[key] = Shortcut(masShortcut:k) }
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
            try encoder.encode(LibraryFile(layouts:desks,shortcuts:shortcuts)).write(to:path,options:.atomic)
        } catch { summary = error.localizedDescription }
    }
    func importLibrary() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK,let path = panel.url else { return }
        do {
            let file = try repository.read(path)
            let alert = NSAlert()
            alert.messageText = orla("Importar layouts?","Import layouts?")
            alert.informativeText = file.layouts.prefix(8).map { "\($0.name) · \($0.slots.count) · \($0.mode.rawValue)" }.joined(separator:"\n") + "\n\(file.layouts.count) layouts · \(file.shortcuts?.count ?? 0) "+orla("atalhos. Revise abertura de apps e perfis.","shortcuts. Review app launches and profiles.")
            alert.addButton(withTitle:orla("Adicionar","Merge"))
            alert.addButton(withTitle:orla("Cancelar","Cancel"))
            alert.addButton(withTitle:orla("Substituir","Replace"))
            let answer = alert.runModal()
            guard answer != .alertSecondButtonReturn else { return }
            var list = answer == .alertFirstButtonReturn ? desks : []
            for item in file.layouts {
                if list.contains(where:{ $0.id == item.id }) { list.append(item.copy()) }
                else { list.append(item) }
            }
            guard store(list,as:"layouts",backup:true) else { return }
            desks = list
            for (key,value) in file.shortcuts ?? [:] where allKeys.contains(key) {
                let transform = ValueTransformer(forName:.init(rawValue:MASDictionaryTransformerName))
                UserDefaults.standard.set(transform?.reverseTransformedValue(value.toMASSHortcut()),forKey:"windows."+key)
            }
            selected = list.first?.id
            settings()
        } catch { summary = orla("JSON inválido. Nenhuma alteração.","Invalid JSON. No changes made.") }
    }
}
