import SwiftUI

@main
struct PostureCompanionApp: App {
    @StateObject private var model: PostureAppModel
    private let windowPresenter: AuxiliaryWindowPresenter

    init() {
        let model = PostureAppModel()
        _model = StateObject(wrappedValue: model)
        windowPresenter = AuxiliaryWindowPresenter(model: model)
    }

    var body: some Scene {
        MenuBarExtra {
            PostureMenuView(model: model, windowPresenter: windowPresenter)
        } label: {
            Image(nsImage: ShrimpMenuBarIconRenderer.image(for: model.indicator))
                .accessibilityLabel(ShrimpMenuBarIconRenderer.accessibilityDescription(for: model.indicator))
        }
        .menuBarExtraStyle(.window)
    }
}
