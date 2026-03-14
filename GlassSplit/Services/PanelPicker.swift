import AppKit
import UniformTypeIdentifiers

enum PanelPicker {
    @MainActor
    static func chooseMediaFile() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Choose Media File"
        panel.message = "Select the audio or video file that should be split into playable clips."
        panel.prompt = "Choose File"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.audio, .movie, .video]

        return panel.runModal() == .OK ? panel.url : nil
    }

    @MainActor
    static func chooseOutputDirectory(initialDirectory: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Choose Output Folder"
        panel.message = "GlassSplit will create a new parts folder inside the location you choose."
        panel.prompt = "Choose Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = initialDirectory

        return panel.runModal() == .OK ? panel.url : nil
    }
}
