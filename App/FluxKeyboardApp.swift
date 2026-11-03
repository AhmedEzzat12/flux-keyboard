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
    private var poll: Timer?

    init() {
        guard !SettingsSync.appGroupWorks else { return }
        // Take the keyboard's latest settings before any view reads or writes them.
        SettingsSync.pull()
        // @AppStorage writes go straight to UserDefaults, so watch for any change and publish shortly after.
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            self?.schedulePublish()
        }
        // The keyboard can change settings while the app stays open (typing in "Try it"). Pick those up
        // right away, so the screens show them and a later change here doesn't get overwritten by them.
        // Only the pasteboard's change counter is read unless something changed.
        poll = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in SettingsSync.pull() }
        poll?.tolerance = 0.5
        // scenePhase doesn't report the first activation, so publish once here too.
        schedulePublish()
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
