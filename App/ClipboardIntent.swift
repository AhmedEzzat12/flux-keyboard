import AppIntents
import UIKit
import UniformTypeIdentifiers

/// Lets Shortcuts save to Flux's clipboard in the background. Pair it with
/// Shortcuts' "Get Clipboard" in an automation (e.g. "When any app is closed")
/// to save copies made while the keyboard isn't open.
struct SaveToFluxClipboardIntent: AppIntent {
    static let title: LocalizedStringResource = "Save to Flux Clipboard"
    static let description = IntentDescription("Saves text, a link or an image to Flux Keyboard's clipboard history.")
    static let openAppWhenRun = false

    @Parameter(title: "Content", supportedContentTypes: [.plainText, .text, .url, .image])
    var content: IntentFile?

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$content) to Flux clipboard")
    }

    func perform() async throws -> some IntentResult {
        if let content {
            let data = content.data
            if content.type?.conforms(to: .image) == true, let image = UIImage(data: data) {
                ClipboardStore.add(image: image)
            } else if let text = String(data: data, encoding: .utf8) {
                ClipboardStore.add(text)
            }
        } else {
            // No input: read the clipboard directly. iOS only allows this when Flux may paste from other apps.
            let saved = await MainActor.run { ClipboardStore.captureIfChanged() }
            if saved == nil {
                throw $content.needsValueError("Add “Get Clipboard” before this action and set Content to Clipboard.")
            }
        }
        return .result()
    }
}

struct FluxShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SaveToFluxClipboardIntent(),
                    phrases: ["Save clipboard to \(.applicationName)", "Save to \(.applicationName) clipboard"],
                    shortTitle: "Save Clipboard",
                    systemImageName: "list.clipboard")
    }
}
