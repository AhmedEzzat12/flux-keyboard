import SwiftUI

@main
struct FluxKeyboardApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let sync = SyncCoordinator()

    init() { KeyboardSettings.registerDefaults() }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { sync.appBecameActive() }
        }
    }
}

/// Without an App Group, mirrors settings to the keyboard through `SettingsSync`.
final class SyncCoordinator {
    private var observer: NSObjectProtocol?
    private var pending: DispatchWorkItem?

    init() {
        guard !SettingsSync.appGroupWorks else { return }
        // Take the keyboard's latest settings before any view reads or writes them.
        SettingsSync.pull()
        // @AppStorage writes go straight to UserDefaults, so watch for any change and publish shortly after.
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            self?.schedulePublish()
        }
    }

    func appBecameActive() {
        guard !SettingsSync.appGroupWorks else { return }
        // Take the keyboard's changes first, then make sure the keyboard has ours.
        SettingsSync.pull()
        schedulePublish()
    }

    private func schedulePublish() {
        pending?.cancel()
        let work = DispatchWorkItem { SettingsSync.publish() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }
}
