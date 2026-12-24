import SwiftUI

struct ActionOptions: View {
    @Binding var desk: Desk
    @ObservedObject var model: LayoutCoordinator
    var body: some View {
        HStack {
            Toggle(localizedUI("Favorita","Favorite"),isOn:Binding(get:{desk.favorite == true},set:{desk.favorite = $0}))
            Toggle(localizedUI("Zona de arraste","Drop zone"),isOn:Binding(get:{desk.zone == true},set:{desk.zone = $0}))
        }
    }
}
struct WorkspaceTools: View {
    @ObservedObject var model: LayoutCoordinator
    var body: some View {
        Form {
            Section("JSON") {
                Button(localizedUI("Exportar layouts e atalhos","Export layouts and shortcuts")) { model.exportLibrary() }
                Button(localizedUI("Importar com prévia","Preview import")) { model.importLibrary() }
            }
        }.formStyle(.grouped)
    }
}
