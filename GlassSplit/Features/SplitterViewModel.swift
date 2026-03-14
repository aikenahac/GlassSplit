import AppKit
import Foundation

@MainActor
final class SplitterViewModel: ObservableObject {
    @Published private(set) var selectedFileURL: URL?
    @Published private(set) var selectedFileSize: Int64?
    @Published private(set) var sourceMediaKind: SourceMediaKind = .unknown
    @Published private(set) var outputRootDirectory: URL?
    @Published private(set) var lastResult: SplitResult?
    @Published private(set) var isWorking = false
    @Published private(set) var statusMessage = "Choose an audio or video file to start splitting."
    @Published private(set) var errorMessage: String?
    @Published var maxPartSizeMB = 10.0
    @Published var selectedOutputFormat: SplitOutputFormat = .automatic

    private let chunker = FileChunker()

    var canSplit: Bool {
        selectedFileURL != nil && partSizeInBytes > 0 && !isWorking
    }

    var selectedFileName: String {
        selectedFileURL?.lastPathComponent ?? "No file selected"
    }

    var selectedFileSizeText: String {
        selectedFileSize?.fileSizeString ?? "Unknown size"
    }

    var outputSummaryText: String {
        if let outputRootDirectory {
            return outputRootDirectory.path(percentEncoded: false)
        }

        guard let selectedFileURL else {
            return "A parts folder is created next to the source file."
        }

        return selectedFileURL.deletingLastPathComponent().path(percentEncoded: false)
    }

    var availableOutputFormats: [SplitOutputFormat] {
        sourceMediaKind.availableOutputFormats
    }

    var outputFormatSummaryText: String {
        guard selectedFileURL != nil else {
            return "Choose a file to unlock format choices."
        }

        switch selectedOutputFormat {
        case .automatic:
            switch sourceMediaKind {
            case .audio:
                return "Automatic picks the best playable audio format."
            case .video:
                return "Automatic picks the best playable video format."
            case .unknown:
                return "Automatic picks the best playable format."
            }
        default:
            return "\(selectedOutputFormat.label) will be used for every exported clip."
        }
    }

    var partSizeInBytes: Int64 {
        Int64(max(1, (maxPartSizeMB * 1_000_000).rounded()))
    }

    var partSizeText: String {
        partSizeInBytes.fileSizeString
    }

    var estimatedPartCount: Int? {
        guard let selectedFileSize, partSizeInBytes > 0 else {
            return nil
        }

        return Int(ceil(Double(selectedFileSize) / Double(partSizeInBytes)))
    }

    var splitPlanText: String {
        guard let estimatedPartCount else {
            return "Pick a source file and GlassSplit will calculate the export plan."
        }

        if selectedOutputFormat == .automatic {
            return "About \(estimatedPartCount) clip\(estimatedPartCount == 1 ? "" : "s") near \(partSizeText) each."
        }

        return "About \(estimatedPartCount) \(selectedOutputFormat.label) clip\(estimatedPartCount == 1 ? "" : "s") near \(partSizeText) each."
    }

    func chooseFile() {
        guard let url = PanelPicker.chooseMediaFile() else {
            return
        }

        applySelectedFile(url)
    }

    func chooseOutputDirectory() {
        let initialDirectory = outputRootDirectory ?? selectedFileURL?.deletingLastPathComponent()

        guard let url = PanelPicker.chooseOutputDirectory(initialDirectory: initialDirectory) else {
            return
        }

        outputRootDirectory = url
    }

    func resetOutputDirectory() {
        outputRootDirectory = nil
    }

    func split() {
        guard let selectedFileURL else {
            return
        }

        errorMessage = nil
        lastResult = nil
        isWorking = true
        statusMessage = "Splitting \(selectedFileURL.lastPathComponent)..."

        let chunker = self.chunker
        let partSizeInBytes = self.partSizeInBytes
        let outputRootDirectory = self.outputRootDirectory
        let selectedOutputFormat = self.selectedOutputFormat

        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    let fileAccessGranted = selectedFileURL.startAccessingSecurityScopedResource()
                    let outputAccessGranted = outputRootDirectory?.startAccessingSecurityScopedResource() ?? false

                    defer {
                        if fileAccessGranted {
                            selectedFileURL.stopAccessingSecurityScopedResource()
                        }

                        if let outputRootDirectory, outputAccessGranted {
                            outputRootDirectory.stopAccessingSecurityScopedResource()
                        }
                    }

                    return try await chunker.split(
                        fileURL: selectedFileURL,
                        maxPartSizeInBytes: partSizeInBytes,
                        destinationRoot: outputRootDirectory,
                        requestedOutputFormat: selectedOutputFormat
                    )
                }.value

                finishSplit(with: result)
            } catch {
                finishSplit(with: error)
            }
        }
    }

    func revealOutput() {
        guard let lastResult else {
            return
        }

        NSWorkspace.shared.activateFileViewerSelecting([lastResult.outputDirectory])
    }

    func revealManifest() {
        guard let lastResult else {
            return
        }

        NSWorkspace.shared.activateFileViewerSelecting([lastResult.manifestURL])
    }

    func clampPartSize() {
        maxPartSizeMB = min(max(maxPartSizeMB, 1), 50_000)
    }

    private func applySelectedFile(_ url: URL) {
        selectedFileURL = url
        selectedFileSize = try? url.fileSize()
        sourceMediaKind = SourceMediaKind.infer(from: url)

        if !selectedOutputFormat.isCompatible(with: sourceMediaKind) {
            selectedOutputFormat = .automatic
        }

        statusMessage = "Ready to split \(url.lastPathComponent)."
        errorMessage = nil
        lastResult = nil
    }

    private func finishSplit(with result: SplitResult) {
        lastResult = result
        isWorking = false
        statusMessage = "Created \(result.parts.count) \(result.outputFormat.label) clip\(result.parts.count == 1 ? "" : "s") and a manifest note."
    }

    private func finishSplit(with error: Error) {
        isWorking = false
        errorMessage = error.localizedDescription
        statusMessage = "The split could not be completed."
    }
}
