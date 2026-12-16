import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory) // sem ícone no Dock, só na barra
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
