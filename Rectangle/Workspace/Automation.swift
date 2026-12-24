import SwiftUI

extension Defaults {
    static func previewImport(_ url: URL) {
        do {
            let attributes = try url.resourceValues(forKeys: [.fileSizeKey])
            guard (attributes.fileSize ?? Int.max) <= 1_048_576,
                let config = convert(jsonString: try String(contentsOf: url, encoding: .utf8)),
                config.schemaVersion == nil || config.schemaVersion == 1,
                ["com.knollsoft.Rectangle", "com.knollsoft.Rectangle.debug", "local.janelinhas.windows"].contains(
                    config.bundleId),
                !config.defaults.isEmpty || !config.shortcuts.isEmpty,
                config.shortcuts.values.allSatisfy({
                    (-1...127).contains($0.keyCode) || MouseButtonShortcut.buttonNumber(forKeyCode: $0.keyCode) != nil
                }),
                let current = Defaults.encoded()
            else { throw CocoaError(.fileReadCorruptFile) }
            let alert = NSAlert()
            alert.messageText = localizedUI("Substituir as preferências do Windows?", "Replace Windows preferences?")
            alert.informativeText =
                "\(config.bundleId) · \(config.shortcuts.count) " + localizedUI("atalhos", "shortcuts")
                + " · \(config.defaults.count) "
                + localizedUI("preferências. Uma cópia local será criada.", "settings. A local backup will be created.")
            alert.addButton(withTitle: localizedUI("Cancelar", "Cancel"))
            alert.addButton(withTitle: localizedUI("Importar", "Import"))
            guard alert.runModal() == .alertSecondButtonReturn else { return }
            let repo = LayoutRepository()
            try FileManager.default.createDirectory(
                at: repo.directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try current.write(to: repo.url("settings-" + UUID().uuidString), atomically: true, encoding: .utf8)
            let validated = repo.url("import-" + UUID().uuidString)
            try JSONEncoder().encode(config).write(to: validated, options: .atomic)
            defer { try? FileManager.default.removeItem(at: validated) }
            load(fileUrl: validated)
        } catch {
            AlertUtil.oneButtonAlert(
                question: localizedUI("Importação cancelada", "Import cancelled"), text: error.localizedDescription)
        }
    }
}

extension LayoutCoordinator {
    func handleURL(_ c: URLComponents) {
        guard UserDefaults.standard.bool(forKey: "windows.scripts"), c.scheme == "janelinhas", c.host == "workspace",
            c.user == nil, c.password == nil, c.port == nil, c.path.isEmpty, c.fragment == nil,
            let q = c.queryItems, let action = q.first(where: { $0.name == "name" })?.value
        else { return }
        if transitioning {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, !self.transitioning else { return }
                self.handleURL(c)
            }
            return
        }
        switch action {
        case "apply" where q.count == 2:
            if let raw = q.first(where: { $0.name == "id" })?.value, let id = UUID(uuidString: raw),
                let d = desks.first(where: { $0.id == id })
            {
                performCommand(d.id.uuidString)
            }
        case "save", "undo":
            if q.count == 1 { performCommand(action) }
        case "list" where q.count == 1: onEdit()
        default: break
        }
    }
}

struct AutomationSettings: View {
    @ObservedObject var model: LayoutCoordinator
    @AppStorage("windows.scripts") var scripts = false
    @AppStorage("windows.syncPath") var path = ""
    @State private var selection = Set(UserDefaults.standard.stringArray(forKey: "windows.shared") ?? [])
    var body: some View {
        Section(localizedUI("Automação local", "Local automation")) {
            Toggle(
                localizedUI(
                    "Permitir comandos janelinhas:// de outras aplicações",
                    "Allow janelinhas:// commands from other apps"), isOn: $scripts)
            if let desk = model.selectedDesk {
                Text(desk.name + " · " + desk.id.uuidString).textSelection(.enabled).font(
                    .system(.caption, design: .monospaced))
            }
        }
        Section(localizedUI("Sincronização manual em pasta do iCloud Drive", "Manual sync in an iCloud Drive folder")) {
            Text(
                localizedUI(
                    "Escolha quais layouts compartilhar. Títulos e identificadores físicos serão removidos. Os perfis recebidos ficam manuais.",
                    "Choose layouts to share. Titles and hardware IDs are stripped. Incoming profiles stay manual.")
            ).font(.caption)
            if path.isEmpty {
                Button(localizedUI("Escolher pasta…", "Choose folder…")) {
                    let p = NSOpenPanel()
                    p.canChooseDirectories = true
                    p.canChooseFiles = false
                    p.canCreateDirectories = true
                    if p.runModal() == .OK, let u = p.url { path = u.path }
                }
            } else {
                ForEach(model.desks) { desk in
                    Toggle(
                        desk.name,
                        isOn: Binding(
                            get: { selection.contains(desk.id.uuidString) },
                            set: { yes in
                                if yes {
                                    selection.insert(desk.id.uuidString)
                                } else {
                                    selection.remove(desk.id.uuidString)
                                }
                                UserDefaults.standard.set(Array(selection), forKey: "windows.shared")
                            }))
                }
                HStack {
                    Button(localizedUI("Publicar seleção", "Publish selection")) { sync(true) }.disabled(
                        selection.isEmpty)
                    Button(localizedUI("Receber…", "Receive…")) { sync(false) }
                    Button(localizedUI("Desligar", "Turn off")) { path = "" }
                }
            }
        }
    }
    func sync(_ upload: Bool) {
        let url = URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("Windows-shared.json")
        do {
            let repo = model.repository
            if upload {
                let out = model.desks.filter { selection.contains($0.id.uuidString) }.map { $0.portable() }
                guard !out.isEmpty else { return }
                let exists = FileManager.default.fileExists(atPath: url.path)
                let previous = exists ? try repo.read(url) : LibraryFile()
                if exists {
                    guard confirm(previous.layouts, replace: true) else { return }
                    try repo.save(previous, as: "cloud-" + UUID().uuidString)
                }
                let data = try JSONEncoder().encode(LibraryFile(layouts: out).checked())
                try data.write(to: url, options: .atomic)
            } else {
                let incoming = try repo.read(url).layouts.map { $0.portable() }
                guard !incoming.isEmpty, confirm(incoming, replace: false) else { return }
                let ids = Set(incoming.map(\.id))
                let combined = model.desks.filter { !ids.contains($0.id) } + incoming
                guard model.commit(combined, choose: incoming.first?.id, backup: true) else { return }
            }
            model.summary = localizedUI("Transferência local concluída", "Local transfer complete")
        } catch { model.summary = error.localizedDescription }
    }
    func confirm(_ layouts: [Desk], replace: Bool) -> Bool {
        let a = NSAlert()
        a.messageText =
            replace
            ? localizedUI("Substituir o arquivo compartilhado?", "Replace shared file?")
            : localizedUI("Mesclar e substituir IDs iguais?", "Merge and replace matching IDs?")
        a.informativeText = layouts.prefix(10).map(\.name).joined(separator: "\n")
        a.addButton(withTitle: localizedUI("Cancelar", "Cancel"))
        a.addButton(withTitle: localizedUI("Continuar", "Continue"))
        return a.runModal() == .alertSecondButtonReturn
    }
}
extension Desk {
    func portable() -> Desk {
        var copy = self
        copy.topology = nil
        copy.mode = .manual
        copy.launch = false
        copy.others = .keep
        copy.raise = false
        for i in copy.slots.indices {
            var s = copy.slots[i]
            s.title = ""
            s.rule = .none
            s.variant = nil
            if let n = topology?.ordered.firstIndex(where: { $0.id == s.target }) {
                s.target = "index:\(n)"
            } else if !["current", "internal", "primary", "next", "previous"].contains(s.target)
                && !(s.target.range(of: "^(index|external):[0-9]+$", options: .regularExpression) != nil)
            {
                s.target = "primary"
            }
            copy.slots[i] = s
        }
        return copy
    }
}
