import AVFoundation
import Foundation
import UniformTypeIdentifiers

struct FileChunker {
    private let fileManager: FileManager
    private let minimumClipDurationSeconds = 0.25
    private let timeScale: CMTimeScale = 600
    private let knownMediaExtensions: Set<String> = [
        "aac", "aif", "aiff", "avi", "bwf", "caf", "flac", "m4a", "m4v",
        "mkv", "mov", "mp3", "mp4", "mpeg", "mpg", "qt", "wav", "wave", "webm"
    ]

    init(fileManager: FileManager = .default, bufferSize _: Int = 1_000_000) {
        self.fileManager = fileManager
    }

    func split(
        fileURL: URL,
        maxPartSizeInBytes: Int64,
        destinationRoot: URL? = nil,
        requestedOutputFormat: SplitOutputFormat = .automatic
    ) async throws -> SplitResult {
        guard maxPartSizeInBytes > 0 else {
            throw SplitterError.invalidPartSize
        }

        try validateSourceFile(fileURL)

        let sourceSize = try fileURL.fileSize()
        guard sourceSize > 0 else {
            throw SplitterError.emptySourceFile
        }

        let asset = AVURLAsset(url: fileURL)
        let (duration, tracks, isReadable, isExportable) = try await asset.load(
            .duration,
            .tracks,
            .isReadable,
            .isExportable
        )

        guard isReadable, isExportable else {
            throw SplitterError.unexportableSourceFile
        }

        let hasVideo = tracks.contains { $0.mediaType == .video }
        let hasAudio = tracks.contains { $0.mediaType == .audio }
        guard hasVideo || hasAudio else {
            throw SplitterError.invalidSourceFile
        }

        guard duration.isNumeric, duration.seconds > 0 else {
            throw SplitterError.emptySourceFile
        }

        let mediaKind: SourceMediaKind = hasVideo ? .video : .audio
        guard requestedOutputFormat.isCompatible(with: mediaKind) else {
            throw SplitterError.incompatibleOutputFormat
        }

        let exportStrategy = try await determineExportStrategy(
            for: asset,
            sourceURL: fileURL,
            mediaKind: mediaKind,
            requestedOutputFormat: requestedOutputFormat
        )

        let outputDirectory = try makeOutputDirectory(for: fileURL, destinationRoot: destinationRoot)
        let totalDurationSeconds = duration.seconds
        let sourceAverageBytesPerSecond = Double(sourceSize) / max(totalDurationSeconds, 0.1)
        let audioBytesPerSecond = await loadAudioBytesPerSecond(from: tracks)

        let planningBytesPerSecond = preferredPlanningBytesPerSecond(
            sourceAverageBytesPerSecond: sourceAverageBytesPerSecond,
            audioBytesPerSecond: audioBytesPerSecond,
            exportStrategy: exportStrategy
        )

        var currentStartSeconds = 0.0
        var suggestedDurationSeconds = max(
            minimumClipDurationSeconds,
            min(totalDurationSeconds, (Double(maxPartSizeInBytes) / max(planningBytesPerSecond, 1)) * 0.96)
        )
        var partIndex = 1
        var parts: [SplitPart] = []

        while currentStartSeconds < totalDurationSeconds - 0.02 {
            let remainingSeconds = totalDurationSeconds - currentStartSeconds
            var clipDurationSeconds = try await chooseClipDuration(
                asset: asset,
                exportStrategy: exportStrategy,
                startSeconds: currentStartSeconds,
                remainingSeconds: remainingSeconds,
                targetBytes: maxPartSizeInBytes,
                proposedDurationSeconds: suggestedDurationSeconds
            )

            let partURL = outputDirectory.appendingPathComponent(
                partFilename(
                    for: fileURL,
                    index: partIndex,
                    extensionSuffix: exportStrategy.finalFilenameExtension
                )
            )

            var partSize = try await exportSegment(
                asset: asset,
                exportStrategy: exportStrategy,
                startSeconds: currentStartSeconds,
                durationSeconds: clipDurationSeconds,
                destinationURL: partURL,
                fileLengthLimit: maxPartSizeInBytes
            )

            var exportAttempts = 0
            while
                partSize > maxPartSizeInBytes,
                clipDurationSeconds > minimumClipDurationSeconds,
                exportAttempts < 4
            {
                try? fileManager.removeItem(at: partURL)

                let scale = max(
                    0.45,
                    min(0.95, (Double(maxPartSizeInBytes) / Double(max(partSize, 1))) * 0.98)
                )

                clipDurationSeconds = max(minimumClipDurationSeconds, clipDurationSeconds * scale)
                partSize = try await exportSegment(
                    asset: asset,
                    exportStrategy: exportStrategy,
                    startSeconds: currentStartSeconds,
                    durationSeconds: clipDurationSeconds,
                    destinationURL: partURL,
                    fileLengthLimit: maxPartSizeInBytes
                )

                exportAttempts += 1
            }

            parts.append(SplitPart(index: partIndex, url: partURL, size: partSize))

            currentStartSeconds += clipDurationSeconds
            suggestedDurationSeconds = nextDurationSuggestion(
                actualDurationSeconds: clipDurationSeconds,
                actualBytes: partSize,
                targetBytes: maxPartSizeInBytes,
                remainingSeconds: max(0, totalDurationSeconds - currentStartSeconds)
            )

            partIndex += 1
        }

        let manifestURL = try writeManifest(
            for: fileURL,
            parts: parts,
            outputDirectory: outputDirectory,
            exportStrategy: exportStrategy,
            requestedPartSizeInBytes: maxPartSizeInBytes
        )

        return SplitResult(
            sourceFile: fileURL,
            outputDirectory: outputDirectory,
            parts: parts,
            manifestURL: manifestURL,
            outputFormat: exportStrategy.finalOutputFormat,
            outputFormatDescription: exportStrategy.outputDescription
        )
    }

    private func validateSourceFile(_ fileURL: URL) throws {
        let resourceType = try? fileURL.resourceValues(forKeys: [.contentTypeKey]).contentType
        let type = resourceType ?? UTType(filenameExtension: fileURL.pathExtension)
        let extensionIsRecognized = knownMediaExtensions.contains(fileURL.pathExtension.lowercased())
        let typeConformsToMedia = type?.conforms(to: .audio) == true
            || type?.conforms(to: .movie) == true
            || type?.conforms(to: .video) == true

        guard extensionIsRecognized || typeConformsToMedia else {
            throw SplitterError.invalidSourceFile
        }
    }

    private func determineExportStrategy(
        for asset: AVAsset,
        sourceURL: URL,
        mediaKind: SourceMediaKind,
        requestedOutputFormat: SplitOutputFormat
    ) async throws -> ExportStrategy {
        switch requestedOutputFormat {
        case .automatic:
            guard let nativeProfile = try await determineNativeProfile(
                for: asset,
                preferredFormats: automaticPreferredFormats(for: sourceURL, mediaKind: mediaKind),
                mediaKind: mediaKind
            ) else {
                throw SplitterError.unsupportedExportFormat
            }

            return ExportStrategy(
                nativeProfile: nativeProfile,
                finalOutputFormat: nativeProfile.outputFormat,
                mediaKind: mediaKind,
                requiresFFmpeg: false
            )
        default:
            if let nativeProfile = try await determineNativeProfile(
                for: asset,
                preferredFormats: [requestedOutputFormat],
                mediaKind: mediaKind
            ) {
                return ExportStrategy(
                    nativeProfile: nativeProfile,
                    finalOutputFormat: requestedOutputFormat,
                    mediaKind: mediaKind,
                    requiresFFmpeg: false
                )
            }

            guard FFmpegRunner.executableURL() != nil else {
                throw SplitterError.ffmpegUnavailable
            }

            guard let intermediateProfile = try await determineNativeProfile(
                for: asset,
                preferredFormats: automaticPreferredFormats(for: sourceURL, mediaKind: mediaKind),
                mediaKind: mediaKind
            ) else {
                throw SplitterError.requestedOutputFormatUnavailable
            }

            return ExportStrategy(
                nativeProfile: intermediateProfile,
                finalOutputFormat: requestedOutputFormat,
                mediaKind: mediaKind,
                requiresFFmpeg: true
            )
        }
    }

    private func determineNativeProfile(
        for asset: AVAsset,
        preferredFormats: [SplitOutputFormat],
        mediaKind: SourceMediaKind
    ) async throws -> ExportProfile? {
        let presetCandidates: [String]
        switch mediaKind {
        case .audio:
            presetCandidates = [AVAssetExportPresetPassthrough, AVAssetExportPresetAppleM4A, AVAssetExportPresetHighestQuality]
        case .video:
            presetCandidates = [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality]
        case .unknown:
            presetCandidates = [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality]
        }

        for presetName in presetCandidates {
            guard let session = AVAssetExportSession(asset: asset, presetName: presetName) else {
                continue
            }

            let compatibleTypes = await compatibleFileTypes(for: session)
            let compatibleFormats = uniqueOutputFormats(compatibleTypes.compactMap(outputFormat(for:)))
            guard !compatibleFormats.isEmpty else {
                continue
            }

            if let selectedFormat = preferredFormats.first(where: compatibleFormats.contains),
               let selectedType = fileType(for: selectedFormat) {
                return ExportProfile(
                    presetName: presetName,
                    fileType: selectedType,
                    outputFormat: selectedFormat
                )
            }

            if preferredFormats.isEmpty,
               let selectedFormat = compatibleFormats.first,
               let selectedType = fileType(for: selectedFormat) {
                return ExportProfile(
                    presetName: presetName,
                    fileType: selectedType,
                    outputFormat: selectedFormat
                )
            }
        }

        return nil
    }

    private func automaticPreferredFormats(
        for sourceURL: URL,
        mediaKind: SourceMediaKind
    ) -> [SplitOutputFormat] {
        let originalFormat = outputFormat(forExtension: sourceURL.pathExtension)
        let fallbackFormats: [SplitOutputFormat]

        switch mediaKind {
        case .audio:
            fallbackFormats = [.m4a, .mp3, .wav, .aiff, .caf]
        case .video:
            fallbackFormats = [.mp4, .mov, .m4v]
        case .unknown:
            fallbackFormats = []
        }

        return uniqueOutputFormats([originalFormat].compactMap { $0 } + fallbackFormats)
    }

    private func preferredPlanningBytesPerSecond(
        sourceAverageBytesPerSecond: Double,
        audioBytesPerSecond: Double,
        exportStrategy: ExportStrategy
    ) -> Double {
        switch exportStrategy.finalOutputFormat {
        case .wav where exportStrategy.mediaKind == .audio,
             .aiff where exportStrategy.mediaKind == .audio,
             .caf where exportStrategy.mediaKind == .audio:
            return max(audioBytesPerSecond, 176_400)
        case .mp3 where exportStrategy.mediaKind == .audio:
            return max(min(sourceAverageBytesPerSecond, 32_000), 16_000)
        case .m4a where exportStrategy.mediaKind == .audio:
            return max(min(sourceAverageBytesPerSecond, 40_000), 20_000)
        default:
            return max(sourceAverageBytesPerSecond, 1)
        }
    }

    private func chooseClipDuration(
        asset: AVAsset,
        exportStrategy: ExportStrategy,
        startSeconds: Double,
        remainingSeconds: Double,
        targetBytes: Int64,
        proposedDurationSeconds: Double
    ) async throws -> Double {
        let minimumDuration = min(remainingSeconds, minimumClipDurationSeconds)
        guard remainingSeconds > minimumDuration else {
            return remainingSeconds
        }

        var candidateDuration = min(
            remainingSeconds,
            max(minimumDuration, proposedDurationSeconds)
        )

        guard exportStrategy.preciseSizeEstimation else {
            return candidateDuration
        }

        var bestDuration = candidateDuration
        var bestEstimate: Int64 = 0

        for _ in 0..<6 {
            let estimate: Int64
            do {
                estimate = try await estimatedOutputSize(
                    asset: asset,
                    exportProfile: exportStrategy.nativeProfile,
                    startSeconds: startSeconds,
                    durationSeconds: candidateDuration,
                    targetBytes: targetBytes
                )
            } catch {
                break
            }

            guard estimate > 0 else {
                break
            }

            if estimate <= targetBytes {
                bestDuration = candidateDuration
                bestEstimate = estimate

                if candidateDuration >= remainingSeconds - 0.02 || Double(estimate) / Double(targetBytes) >= 0.9 {
                    return candidateDuration
                }

                let scale = min(
                    1.35,
                    max(1.05, (Double(targetBytes) / Double(max(estimate, 1))) * 0.98)
                )
                candidateDuration = min(remainingSeconds, candidateDuration * scale)
            } else {
                let reducedDuration = max(
                    minimumDuration,
                    candidateDuration * max(
                        0.45,
                        min(0.95, (Double(targetBytes) / Double(estimate)) * 0.98)
                    )
                )

                if abs(reducedDuration - candidateDuration) < 0.03 {
                    return bestEstimate > 0 ? bestDuration : reducedDuration
                }

                candidateDuration = reducedDuration
            }
        }

        return bestEstimate > 0
            ? min(remainingSeconds, bestDuration)
            : min(remainingSeconds, max(minimumDuration, candidateDuration))
    }

    private func estimatedOutputSize(
        asset: AVAsset,
        exportProfile: ExportProfile,
        startSeconds: Double,
        durationSeconds: Double,
        targetBytes: Int64
    ) async throws -> Int64 {
        let session = try makeExportSession(asset: asset, presetName: exportProfile.presetName)
        session.shouldOptimizeForNetworkUse = true
        session.fileLengthLimit = targetBytes
        session.timeRange = timeRange(startSeconds: startSeconds, durationSeconds: durationSeconds)

        return try await withCheckedThrowingContinuation { continuation in
            session.estimateOutputFileLength { estimatedLength, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: estimatedLength)
                }
            }
        }
    }

    private func exportSegment(
        asset: AVAsset,
        exportStrategy: ExportStrategy,
        startSeconds: Double,
        durationSeconds: Double,
        destinationURL: URL,
        fileLengthLimit: Int64
    ) async throws -> Int64 {
        if exportStrategy.requiresFFmpeg {
            return try await exportSegmentWithFFmpeg(
                asset: asset,
                exportStrategy: exportStrategy,
                startSeconds: startSeconds,
                durationSeconds: durationSeconds,
                destinationURL: destinationURL
            )
        }

        return try await exportNativeSegment(
            asset: asset,
            exportProfile: exportStrategy.nativeProfile,
            startSeconds: startSeconds,
            durationSeconds: durationSeconds,
            destinationURL: destinationURL,
            fileLengthLimit: fileLengthLimit
        )
    }

    private func exportNativeSegment(
        asset: AVAsset,
        exportProfile: ExportProfile,
        startSeconds: Double,
        durationSeconds: Double,
        destinationURL: URL,
        fileLengthLimit: Int64?
    ) async throws -> Int64 {
        try? fileManager.removeItem(at: destinationURL)

        let session = try makeExportSession(asset: asset, presetName: exportProfile.presetName)
        session.shouldOptimizeForNetworkUse = true

        if let fileLengthLimit, fileLengthLimit > 0 {
            session.fileLengthLimit = fileLengthLimit
        }

        session.timeRange = timeRange(startSeconds: startSeconds, durationSeconds: durationSeconds)
        try await session.export(to: destinationURL, as: exportProfile.fileType)

        return try destinationURL.fileSize()
    }

    private func exportSegmentWithFFmpeg(
        asset: AVAsset,
        exportStrategy: ExportStrategy,
        startSeconds: Double,
        durationSeconds: Double,
        destinationURL: URL
    ) async throws -> Int64 {
        let intermediaryURL = temporaryIntermediaryURL(
            in: destinationURL.deletingLastPathComponent(),
            extensionSuffix: exportStrategy.nativeProfile.filenameExtension
        )

        defer {
            try? fileManager.removeItem(at: intermediaryURL)
        }

        _ = try await exportNativeSegment(
            asset: asset,
            exportProfile: exportStrategy.nativeProfile,
            startSeconds: startSeconds,
            durationSeconds: durationSeconds,
            destinationURL: intermediaryURL,
            fileLengthLimit: nil
        )

        try? fileManager.removeItem(at: destinationURL)

        do {
            try FFmpegRunner.convert(
                inputURL: intermediaryURL,
                outputURL: destinationURL,
                outputFormat: exportStrategy.finalOutputFormat
            )
        } catch {
            try? fileManager.removeItem(at: destinationURL)
            throw SplitterError.ffmpegConversionFailed
        }

        return try destinationURL.fileSize()
    }

    private func nextDurationSuggestion(
        actualDurationSeconds: Double,
        actualBytes: Int64,
        targetBytes: Int64,
        remainingSeconds: Double
    ) -> Double {
        guard actualBytes > 0, remainingSeconds > 0 else {
            return minimumClipDurationSeconds
        }

        let scale = min(
            1.5,
            max(0.5, (Double(targetBytes) / Double(actualBytes)) * 0.98)
        )

        return min(
            remainingSeconds,
            max(minimumClipDurationSeconds, actualDurationSeconds * scale)
        )
    }

    private func makeExportSession(asset: AVAsset, presetName: String) throws -> AVAssetExportSession {
        guard let session = AVAssetExportSession(asset: asset, presetName: presetName) else {
            throw SplitterError.exportSessionUnavailable
        }

        return session
    }

    private func compatibleFileTypes(for session: AVAssetExportSession) async -> [AVFileType] {
        await withCheckedContinuation { continuation in
            session.determineCompatibleFileTypes { compatibleTypes in
                continuation.resume(returning: compatibleTypes)
            }
        }
    }

    private func timeRange(startSeconds: Double, durationSeconds: Double) -> CMTimeRange {
        CMTimeRange(
            start: CMTime(seconds: startSeconds, preferredTimescale: timeScale),
            duration: CMTime(seconds: durationSeconds, preferredTimescale: timeScale)
        )
    }

    private func makeOutputDirectory(for fileURL: URL, destinationRoot: URL?) throws -> URL {
        let baseDirectory = destinationRoot ?? fileURL.deletingLastPathComponent()
        let folderName = "\(fileURL.deletingPathExtension().lastPathComponent) Parts"
        var candidate = baseDirectory.appendingPathComponent(folderName, isDirectory: true)
        var suffix = 2

        while fileManager.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = baseDirectory.appendingPathComponent("\(folderName) \(suffix)", isDirectory: true)
            suffix += 1
        }

        try fileManager.createDirectory(at: candidate, withIntermediateDirectories: true)
        return candidate
    }

    private func partFilename(for fileURL: URL, index: Int, extensionSuffix: String) -> String {
        let basename = fileURL.deletingPathExtension().lastPathComponent
        return "\(basename).part\(String(format: "%03d", index)).\(extensionSuffix)"
    }

    private func temporaryIntermediaryURL(in directory: URL, extensionSuffix: String) -> URL {
        directory.appendingPathComponent(
            ".glasssplit-\(UUID().uuidString).\(extensionSuffix)"
        )
    }

    private func writeManifest(
        for fileURL: URL,
        parts: [SplitPart],
        outputDirectory: URL,
        exportStrategy: ExportStrategy,
        requestedPartSizeInBytes: Int64
    ) throws -> URL {
        let manifestURL = outputDirectory.appendingPathComponent("GlassSplit Manifest.txt")
        let partLines = parts.map { part in
            "- \(part.url.lastPathComponent) (\(part.size.fileSizeString))"
        }.joined(separator: "\n")

        let manifest = """
        GlassSplit Export Summary

        Original file: \(fileURL.lastPathComponent)
        Requested target size: \(requestedPartSizeInBytes.fileSizeString)
        Export format: \(exportStrategy.outputDescription)
        Created: \(Date.now.formatted(date: .abbreviated, time: .shortened))

        Notes:
        - Each exported file is a standalone playable media clip.
        - Clip sizes are approximate because valid media files must be cut on codec and container boundaries.
        - The last clip can be smaller than the requested target size.

        Parts:
        \(partLines)
        """

        try manifest.write(to: manifestURL, atomically: true, encoding: .utf8)
        return manifestURL
    }

    private func fileType(for outputFormat: SplitOutputFormat) -> AVFileType? {
        switch outputFormat {
        case .automatic:
            return nil
        case .mov:
            return .mov
        case .mp4:
            return .mp4
        case .m4v:
            return .m4v
        case .m4a:
            return .m4a
        case .mp3:
            return .mp3
        case .wav:
            return .wav
        case .aiff:
            return .aiff
        case .caf:
            return .caf
        }
    }

    private func outputFormat(for fileType: AVFileType) -> SplitOutputFormat? {
        switch fileType {
        case .mov:
            return .mov
        case .mp4:
            return .mp4
        case .m4v:
            return .m4v
        case .m4a:
            return .m4a
        case .mp3:
            return .mp3
        case .wav:
            return .wav
        case .aiff:
            return .aiff
        case .caf:
            return .caf
        default:
            return nil
        }
    }

    private func loadAudioBytesPerSecond(from tracks: [AVAssetTrack]) async -> Double {
        var total = 0.0

        for track in tracks where track.mediaType == .audio {
            let estimatedDataRate = (try? await track.load(.estimatedDataRate)) ?? 0
            total += max(Double(estimatedDataRate) / 8.0, 0)
        }

        return total
    }

    private func outputFormat(forExtension pathExtension: String) -> SplitOutputFormat? {
        switch pathExtension.lowercased() {
        case "mov", "qt":
            return .mov
        case "mp4":
            return .mp4
        case "m4v":
            return .m4v
        case "m4a":
            return .m4a
        case "mp3":
            return .mp3
        case "wav", "wave", "bwf":
            return .wav
        case "aif", "aiff":
            return .aiff
        case "caf":
            return .caf
        default:
            return nil
        }
    }

    private func uniqueOutputFormats(_ outputFormats: [SplitOutputFormat]) -> [SplitOutputFormat] {
        var seen: Set<String> = []
        var unique: [SplitOutputFormat] = []

        for outputFormat in outputFormats where seen.insert(outputFormat.rawValue).inserted {
            unique.append(outputFormat)
        }

        return unique
    }
}

private struct ExportProfile {
    let presetName: String
    let fileType: AVFileType
    let outputFormat: SplitOutputFormat

    var filenameExtension: String {
        outputFormat.filenameExtension
            ?? UTType(fileType.rawValue)?.preferredFilenameExtension
            ?? "media"
    }
}

private struct ExportStrategy {
    let nativeProfile: ExportProfile
    let finalOutputFormat: SplitOutputFormat
    let mediaKind: SourceMediaKind
    let requiresFFmpeg: Bool

    var preciseSizeEstimation: Bool {
        !requiresFFmpeg
    }

    var finalFilenameExtension: String {
        finalOutputFormat.filenameExtension ?? nativeProfile.filenameExtension
    }

    var outputDescription: String {
        ".\(finalFilenameExtension.uppercased()) playable clips"
    }
}

private enum FFmpegRunner {
    static func executableURL() -> URL? {
        let fileManager = FileManager.default
        let searchPaths = [
            ProcessInfo.processInfo.environment["HOMEBREW_PREFIX"].map { "\($0)/bin/ffmpeg" },
            "/opt/homebrew/bin/ffmpeg",
            "/usr/local/bin/ffmpeg",
            "/usr/bin/ffmpeg"
        ]

        for path in searchPaths.compactMap({ $0 }) where fileManager.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }

        guard let discoveredPath = resolveViaWhich(), fileManager.isExecutableFile(atPath: discoveredPath) else {
            return nil
        }

        return URL(fileURLWithPath: discoveredPath)
    }

    static func convert(
        inputURL: URL,
        outputURL: URL,
        outputFormat: SplitOutputFormat
    ) throws {
        guard let executableURL = executableURL() else {
            throw SplitterError.ffmpegUnavailable
        }

        let process = Process()
        let outputPipe = Pipe()
        let errorPipe = Pipe()

        process.executableURL = executableURL
        process.arguments = arguments(
            inputPath: inputURL.path(percentEncoded: false),
            outputPath: outputURL.path(percentEncoded: false),
            outputFormat: outputFormat
        )
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw SplitterError.ffmpegConversionFailed
        }
    }

    private static func resolveViaWhich() -> String? {
        let process = Process()
        let pipe = Pipe()

        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = ["ffmpeg"]
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        guard process.terminationStatus == 0 else {
            return nil
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let path = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }

    private static func arguments(
        inputPath: String,
        outputPath: String,
        outputFormat: SplitOutputFormat
    ) -> [String] {
        switch outputFormat {
        case .automatic:
            return ["-y", "-i", inputPath, outputPath]
        case .m4a:
            return ["-y", "-i", inputPath, "-vn", "-c:a", "aac", "-b:a", "192k", outputPath]
        case .mp3:
            return ["-y", "-i", inputPath, "-vn", "-c:a", "libmp3lame", "-q:a", "2", outputPath]
        case .wav:
            return ["-y", "-i", inputPath, "-vn", "-c:a", "pcm_s16le", outputPath]
        case .aiff:
            return ["-y", "-i", inputPath, "-vn", "-c:a", "pcm_s16be", outputPath]
        case .caf:
            return ["-y", "-i", inputPath, "-vn", "-c:a", "pcm_s16le", outputPath]
        case .mp4:
            return [
                "-y", "-i", inputPath,
                "-c:v", "libx264",
                "-preset", "medium",
                "-crf", "20",
                "-c:a", "aac",
                "-b:a", "192k",
                "-movflags", "+faststart",
                outputPath
            ]
        case .mov:
            return [
                "-y", "-i", inputPath,
                "-c:v", "libx264",
                "-preset", "medium",
                "-crf", "20",
                "-c:a", "aac",
                "-b:a", "192k",
                outputPath
            ]
        case .m4v:
            return [
                "-y", "-i", inputPath,
                "-c:v", "libx264",
                "-preset", "medium",
                "-crf", "20",
                "-c:a", "aac",
                "-b:a", "192k",
                "-movflags", "+faststart",
                outputPath
            ]
        }
    }
}
