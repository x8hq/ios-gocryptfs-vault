import SwiftUI

struct root_view: View {
    @StateObject private var model = vault_model()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            palette.bg.ignoresSafeArea()
            if model.session != nil {
                browser_view(model: model)
            } else {
                home_view(model: model)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: phase) { value in
            if value == .background { model._00221_lock() }
        }
    }
}
