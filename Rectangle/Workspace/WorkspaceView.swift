import MASShortcut
import SwiftUI

struct WorkspaceView: View {
    @ObservedObject var model: LayoutCoordinator
    @State private var search = ""
    @State private var picking = false
    @State private var section = 0
    @State private var removal = false
    @State private var draft = Desk(name: "")
    @State private var slot: UUID?
    @State private var grid = 0
    @State private var showTitles = false

    var body: some View {
        VStack(spacing: 10) {
            Picker("", selection: $section) {
                Text("Layouts").tag(0)
                Text(localizedUI("Monitores e atalhos", "Displays & shortcuts")).tag(1)
                Text(localizedUI("Passagens", "Passages")).tag(4)
                Text(localizedUI("Ferramentas", "Tools")).tag(2)
                Text(localizedUI("Resultados", "Results")).tag(3)
            }.pickerStyle(.segmented).labelsHidden().padding(.horizontal)
            if section == 0 {
                HSplitView {
                    sidebar.frame(minWidth: 185, idealWidth: 205, maxWidth: 260)
                    if model.selectedDesk != nil {
                        editor.frame(minWidth: 520, maxWidth: .infinity)
                    } else {
                        ContentUnavailableView(
                            localizedUI("Comece com suas janelas", "Start with your windows"),
                            systemImage: "rectangle.3.group",
                            description: Text(
                                localizedUI(
                                    "Capture a disposição atual ou crie um layout vazio.",
                                    "Capture this workspace or create a blank layout.")))
                    }
                }
            } else if section == 1 {
                ProfileSettings(model: model)
            } else if section == 4 {
                PassageSettings(control: model.passages, topology: model.topology)
            } else if section == 2 {
                WorkspaceTools(model: model)
            } else {
                List {
                    Text(model.summary)
                    ForEach(Array(model.results.enumerated()), id: \.offset) { Text($0.element) }
                    Button(localizedUI("Exportar diagnóstico sem títulos", "Export title-free diagnostic")) {
                        let panel = NSSavePanel()
                        panel.nameFieldStringValue = "Windows.txt"
                        if panel.runModal() == .OK, let url = panel.url {
                            do {
                                try model.results.joined(separator: "\n").write(
                                    to: url, atomically: true, encoding: .utf8)
                            } catch { model.summary = error.localizedDescription }
                        }
                    }
                }
            }
            Divider()
            HStack {
                Text(model.summary).lineLimit(2).foregroundStyle(.secondary).font(.callout)
                Spacer()
                Button(model.paused ? localizedUI("Retomar", "Resume") : localizedUI("Pausar 15 min", "Pause 15 min")) {
                    model.pause()
                }
                Button(localizedUI("Desfazer layout", "Undo layout")) { model.undo() }.disabled(model.lastUndo == nil)
            }.padding(.horizontal)
        }
        .padding(.vertical, 12)
        .frame(minWidth: 760, minHeight: 490)
        .onAppear {
            loadDraft()
            model.refresh()
        }
        .onChange(of: model.selected) {
            loadDraft()
            section = 0
        }
        .onChange(of: model.desks.map(\.id)) { loadDraft() }
        .sheet(isPresented: $picking) { CaptureSheet(model: model) }
        .confirmationDialog(localizedUI("Remover layout?", "Remove layout?"), isPresented: $removal) {
            Button(localizedUI("Remover", "Remove"), role: .destructive) {
                let keep = model.desks.filter { $0.id != model.selected }
                model.commit(keep, choose: keep.first?.id, backup: true)
            }
        }
    }
    func loadDraft() {
        draft = model.selectedDesk ?? Desk(name: "")
        slot = draft.slots.first?.id
    }
    var sidebar: some View {
        VStack {
            TextField(localizedUI("Buscar", "Search"), text: $search).textFieldStyle(.roundedBorder).padding(
                .horizontal, 10)
            List(selection: $model.selected) {
                ForEach(model.desks.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }) {
                    d in
                    Label(d.name, systemImage: d.icon).lineLimit(1).tag(d.id)
                }
            }
            HStack {
                Menu {
                    Button(localizedUI("Capturar…", "Capture…")) { picking = true }
                    Button(localizedUI("Layout em branco", "Blank layout")) { model.capture([]) }
                    Button(localizedUI("Zona personalizada", "Custom zone")) {
                        model.put(
                            Desk(
                                name: localizedUI("Zona", "Zone"), icon: "square.dashed",
                                slots: [Slot(bundle: "*", app: "*", target: "current")], action: true, favorite: true))
                    }
                } label: {
                    Image(systemName: "plus")
                }.fixedSize()
                Button {
                    if let d = model.selectedDesk { model.put(d.copy()) }
                } label: {
                    Image(systemName: "doc.on.doc")
                }.help(localizedUI("Duplicar", "Duplicate"))
                ForEach([-1, 1], id: \.self) { n in
                    Button {
                        var list = model.desks
                        if let i = list.firstIndex(where: { $0.id == model.selected }), list.indices.contains(i + n) {
                            list.swapAt(i, i + n)
                            model.commit(list, choose: model.selected)
                        }
                    } label: {
                        Image(systemName: n == 1 ? "arrow.down" : "arrow.up")
                    }
                }
                Button {
                    removal = true
                } label: {
                    Image(systemName: "trash")
                }.disabled(model.selected == nil)
            }.controlSize(.small)
            HStack {
                Button(localizedUI("Importar", "Import")) {
                    model.importLibrary()
                    loadDraft()
                }
                Button(localizedUI("Exportar", "Export")) { model.exportLibrary() }
            }.padding(.bottom, 5)
        }
    }
    var editor: some View {
        VStack(spacing: 8) {
            HStack {
                Menu {
                    ForEach(
                        [
                            "rectangle.3.group", "macbook", "display.2", "briefcase", "house", "command", "star",
                            "square.dashed",
                        ], id: \.self
                    ) { n in
                        Button {
                            draft.icon = n
                        } label: {
                            Label(n, systemImage: n)
                        }
                    }
                } label: {
                    Image(systemName: draft.icon)
                }.fixedSize()
                TextField(localizedUI("Nome", "Name"), text: $draft.name).textFieldStyle(.roundedBorder)
                Hotkey(key: draft.id.uuidString)
                Button(localizedUI("Salvar", "Save")) { model.put(draft) }.disabled(!valid)
                Button(localizedUI("Aplicar", "Apply")) {
                    if draft.action == true {
                        if let target = underlying() { model.apply(draft, target: target) }
                    } else {
                        model.apply(draft)
                    }
                }.buttonStyle(.borderedProminent).disabled(!valid || draft.slots.isEmpty)
            }
            HStack {
                Text(
                    "\(model.topology.screens.count) " + localizedUI("telas", "screens") + " · \(draft.slots.count) "
                        + localizedUI("regras", "rules"))
                let absent = Set(draft.slots.map(\.bundle)).subtracting(model.windows.map(\.bundle)).subtracting(["*"])
                if !absent.isEmpty {
                    Text("\(absent.count) " + localizedUI("ausentes", "missing")).foregroundStyle(.orange).help(
                        absent.sorted().joined(separator: ", "))
                }
                Spacer()
                Toggle(localizedUI("Títulos", "Titles"), isOn: $showTitles)
                Picker(localizedUI("Grade", "Grid"), selection: $grid) {
                    Text("—").tag(0)
                    ForEach([2, 3, 4, 5, 6, 12], id: \.self) { Text("\($0)×\($0)").tag($0) }
                }.fixedSize()
            }.font(.caption)
            MonitorCanvas(desk: $draft, topology: model.topology, selected: $slot, grid: grid, titles: showTitles)
                .frame(minHeight: 125, idealHeight: 205, maxHeight: 280)
            HStack {
                Picker(localizedUI("Regra", "Rule"), selection: $slot) {
                    Text("—").tag(nil as UUID?)
                    ForEach(Array(draft.slots.enumerated()), id: \.element.id) { i, s in
                        Text("\(i+1) · \(s.app)").tag(Optional(s.id))
                    }
                }
                if draft.action != true {
                    Button {
                        let s = Slot(bundle: "", app: "App")
                        draft.slots.append(s)
                        slot = s.id
                    } label: {
                        Image(systemName: "plus")
                    }
                    Button {
                        draft.slots.removeAll { $0.id == slot }
                        slot = draft.slots.first?.id
                    } label: {
                        Image(systemName: "minus")
                    }
                }
                Button {
                    model.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let index = draft.slots.firstIndex(where: { $0.id == slot }) {
                        SlotEditor(slot: $draft.slots[index], model: model, action: draft.action == true).id(slot)
                    }
                    Divider()
                    if draft.action == true { ActionOptions(desk: $draft, model: model) } else { profile }
                    Toggle(
                        localizedUI("Ocultar no menu", "Hide from menu"),
                        isOn: Binding(get: { draft.hidden == true }, set: { draft.hidden = $0 }))
                    Text(
                        localizedUI(
                            "Salve antes de trocar de layout. Aplicar move as janelas sem salvar.",
                            "Save before switching layouts. Apply moves windows without saving.")
                    ).font(.caption).foregroundStyle(.secondary)
                }.padding(3)
            }.frame(minHeight: 155)
        }.padding(.horizontal, 12)
    }
    var valid: Bool { !draft.name.isEmpty && draft.slots.allSatisfy(\.valid) }
    func underlying() -> AccessibilityElement? {
        guard
            let first = WindowUtil.getWindowList(forceRefresh: true).first(where: {
                $0.pid != getpid() && $0.level == 0
            })
        else { return nil }
        return AccessibilityElement.getWindowElement(first.id)
    }
    var profile: some View {
        VStack(alignment: .leading) {
            HStack {
                Picker(localizedUI("Perfil", "Profile"), selection: $draft.mode) {
                    Text(localizedUI("Manual", "Manual")).tag(ProfileMode.manual)
                    Text(localizedUI("Telas e resolução exatas", "Exact configuration")).tag(ProfileMode.exact)
                    Text(localizedUI("Mesmo hardware", "Same hardware")).tag(ProfileMode.compatible)
                    Text(localizedUI("Alternativo", "Fallback")).tag(ProfileMode.fallback)
                }
                Button(localizedUI("Vincular às telas atuais", "Bind current screens")) {
                    draft.topology = model.topology
                    if draft.mode == .manual { draft.mode = .exact }
                }
            }
            if draft.mode != .manual {
                Text(
                    Trigger.allCases.filter { model.triggers.contains($0.rawValue) }.map {
                        ProfileSettings(model: model).label($0)
                    }.joined(separator: " · ")
                ).font(.caption)
            }
            if let t = draft.topology {
                Text(t.screens.map(\.label).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Toggle(localizedUI("Abrir apps ausentes", "Launch missing apps"), isOn: $draft.launch)
                Toggle(localizedUI("Elevar janelas", "Raise windows"), isOn: $draft.raise)
                Picker(localizedUI("Outras", "Others"), selection: $draft.others) {
                    Text(localizedUI("Manter", "Keep")).tag(Others.keep)
                    Text(localizedUI("Ocultar apps", "Hide apps")).tag(Others.hide)
                    Text(localizedUI("Minimizar", "Minimize")).tag(Others.minimize)
                }
            }
        }
    }
}

struct Hotkey: View {
    let key: String
    @State private var observer = ShortcutRecordingObserver()
    var body: some View {
        MASShortcutViewRepresentable(
            defaultsKey: "windows." + key, validator: AppShortcutValidator(defaultsKey: "windows." + key),
            recordingObserver: observer
        )
        .frame(width: 138, height: 21).id(key)
    }
}

struct CaptureSheet: View {
    @ObservedObject var model: LayoutCoordinator
    @Environment(\.dismiss) var dismiss
    @State private var titles = false
    @State private var chosen = Set<UUID>()
    var body: some View {
        VStack(alignment: .leading) {
            Text(localizedUI("Capturar janelas visíveis", "Capture visible windows")).font(.title2.bold())
            Toggle(
                localizedUI(
                    "Guardar títulos exatos (podem conter dados pessoais)",
                    "Save exact titles (may contain personal information)"), isOn: $titles
            )
            .onChange(of: titles) { model.refresh(titles: titles) }
            HStack {
                Button(localizedUI("Todas", "All")) { chosen = Set(model.windows.map(\.id)) }
                Button(localizedUI("Tela ativa", "Active display")) {
                    let screen = model.topology.containing(NSScreen.main?.frame.screenFlipped ?? .zero)
                    chosen = Set(model.windows.filter { model.topology.containing($0.rect) == screen }.map(\.id))
                }
                Menu(localizedUI("Aplicativo", "Application")) {
                    ForEach(Set(model.windows.map(\.bundle)).sorted(), id: \.self) { bundle in
                        Button(bundle) { chosen = Set(model.windows.filter { $0.bundle == bundle }.map(\.id)) }
                    }
                }
            }
            List(model.windows, selection: $chosen) { w in
                HStack {
                    Text(w.app + " · \(w.order+1)")
                    if titles { Text(w.title).lineLimit(1) }
                    Spacer()
                    Text(model.topology.containing(w.rect)?.name ?? "—").foregroundStyle(.secondary)
                }.tag(w.id)
            }
            HStack {
                Button(localizedUI("Cancelar", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if chosen.count == 1 {
                    Button(localizedUI("Criar zona", "Create zone")) { save(true) }
                }
                Button(localizedUI("Capturar", "Capture") + " (\(chosen.count))") { save(false) }.disabled(
                    chosen.isEmpty
                ).keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 560, height: 400).onAppear { model.refresh() }.onDisappear { model.refresh() }
    }
    func save(_ action: Bool) {
        let items = model.windows.filter { chosen.contains($0.id) }
        dismiss()
        model.capture(items, titles: titles, action: action)
    }
}
