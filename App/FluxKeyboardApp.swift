import SwiftUI

@main
struct FluxKeyboardApp: App {
    init() { KeyboardSettings.registerDefaults() }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
