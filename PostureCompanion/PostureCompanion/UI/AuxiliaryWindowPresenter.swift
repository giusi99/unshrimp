import AppKit
import SwiftUI

@MainActor
final class AuxiliaryWindowPresenter {
    private let model: PostureAppModel
    private var settingsWindowController: NSWindowController?
    private var diagnosticsWindowController: NSWindowController?

    init(model: PostureAppModel) {
        self.model = model
    }

    func showSettings() {
        if settingsWindowController == nil {
            let hostingController = NSHostingController(rootView: PostureSettingsView(model: model))
            settingsWindowController = makeWindowController(
                title: "\(Brand.displayName) Settings",
                contentViewController: hostingController,
                contentSize: NSSize(width: 440, height: 520),
                autosaveName: "unshrimp-settings"
            )
        }
        present(settingsWindowController)
    }

    func showDiagnostics() {
        // The system authorization value can settle shortly after motion
        // monitoring begins, so synchronize it before presenting diagnostics.
        model.refreshStatus()
        if diagnosticsWindowController == nil {
            let hostingController = NSHostingController(rootView: DiagnosticsView(model: model))
            diagnosticsWindowController = makeWindowController(
                title: "\(Brand.displayName) Diagnostics",
                contentViewController: hostingController,
                contentSize: NSSize(width: 360, height: 300),
                autosaveName: "unshrimp-diagnostics"
            )
        }
        present(diagnosticsWindowController)
    }

    private func makeWindowController(
        title: String,
        contentViewController: NSViewController,
        contentSize: NSSize,
        autosaveName: String
    ) -> NSWindowController {
        let window = NSWindow(contentViewController: contentViewController)
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(contentSize)
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName(autosaveName)
        window.center()
        return NSWindowController(window: window)
    }

    private func present(_ controller: NSWindowController?) {
        guard let controller, let window = controller.window else { return }
        NSApp.activate(ignoringOtherApps: true)
        controller.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
    }
}
