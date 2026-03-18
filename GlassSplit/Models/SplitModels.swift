import Foundation
import UniformTypeIdentifiers

enum SourceMediaKind: String {
    case audio
    case video
    case unknown

    private static let audioExtensions: Set<String> = [
        "aac", "aif", "aiff", "bwf", "caf", "flac", "m4a", "mp3", "wav", "wave"
    ]

    private static let videoExtensions: Set<String> = [
        "avi", "m4v", "mkv", "mov", "mp4", "mpeg", "mpg", "qt", "webm"
    ]

    static func infer(from url: URL) -> SourceMediaKind {
        let pathExtension = url.pathExtension.lowercased()
        if audioExtensions.contains(pathExtension) {
            return .audio
        }

        if videoExtensions.contains(pathExtension) {
            return .video
        }

        let resourceType = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        let type = resourceType ?? UTType(filenameExtension: url.pathExtension)

        if type?.conforms(to: .audio) == true {
            return .audio
        }

        if type?.conforms(to: .movie) == true || type?.conforms(to: .video) == true {
            return .video
        }

        return .unknown
    }

    var availableOutputFormats: [SplitOutputFormat] {
        switch self {
        case .audio:
            return [.mp3, .m4a, .wav, .aiff, .caf]
        case .video:
            return [.mp4, .mov, .m4v]
        case .unknown:
            return []
        }
    }

    var defaultOutputFormat: SplitOutputFormat? {
        switch self {
        case .audio:
            return .mp3
        case .video:
            return .mp4
        case .unknown:
            return nil
        }
    }

    var summaryLabel: String {
        switch self {
        case .audio:
            return "Audio"
        case .video:
            return "Video"
        case .unknown:
            return "Media"
        }
    }
}

enum SplitOutputFormat: String, CaseIterable, Identifiable {
    case automatic
    case m4a
    case mp3
    case wav
    case aiff
    case caf
    case mp4
    case mov
    case m4v

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic:
            return "Automatic"
        case .m4a:
            return "M4A"
        case .mp3:
            return "MP3"
        case .wav:
            return "WAV"
        case .aiff:
            return "AIFF"
        case .caf:
            return "CAF"
        case .mp4:
            return "MP4"
        case .mov:
            return "MOV"
        case .m4v:
            return "M4V"
        }
    }

    var shortDescription: String {
        switch self {
        case .automatic:
            return "Best format for the source"
        case .m4a:
            return "AAC audio"
        case .mp3:
            return "MP3 audio"
        case .wav:
            return "WAV audio"
        case .aiff:
            return "AIFF audio"
        case .caf:
            return "CAF audio"
        case .mp4:
            return "MP4 video"
        case .mov:
            return "QuickTime video"
        case .m4v:
            return "M4V video"
        }
    }

    var filenameExtension: String? {
        switch self {
        case .automatic:
            return nil
        case .m4a:
            return "m4a"
        case .mp3:
            return "mp3"
        case .wav:
            return "wav"
        case .aiff:
            return "aiff"
        case .caf:
            return "caf"
        case .mp4:
            return "mp4"
        case .mov:
            return "mov"
        case .m4v:
            return "m4v"
        }
    }

    func isCompatible(with mediaKind: SourceMediaKind) -> Bool {
        switch (mediaKind, self) {
        case (_, .automatic):
            return true
        case (.audio, .m4a), (.audio, .mp3), (.audio, .wav), (.audio, .aiff), (.audio, .caf):
            return true
        case (.video, .mp4), (.video, .mov), (.video, .m4v):
            return true
        default:
            return false
        }
    }
}

struct SplitPart: Identifiable, Equatable {
    let index: Int
    let url: URL
    let size: Int64

    var id: Int { index }
}

struct SplitResult: Equatable {
    let sourceFile: URL
    let outputDirectory: URL
    let parts: [SplitPart]
    let manifestURL: URL
    let outputFormat: SplitOutputFormat
    let outputFormatDescription: String

    var totalBytes: Int64 {
        parts.reduce(into: 0) { partialResult, part in
            partialResult += part.size
        }
    }
}

enum SplitterError: LocalizedError {
    case invalidPartSize
    case emptySourceFile
    case invalidSourceFile
    case unexportableSourceFile
    case incompatibleOutputFormat
    case requestedOutputFormatUnavailable
    case unsupportedExportFormat
    case exportSessionUnavailable
    case ffmpegUnavailable
    case ffmpegConversionFailed

    var errorDescription: String? {
        switch self {
        case .invalidPartSize:
            return "Enter a part size larger than 0 MB."
        case .emptySourceFile:
            return "The selected file is empty."
        case .invalidSourceFile:
            return "Choose an audio or video file."
        case .unexportableSourceFile:
            return "This media file could not be exported into smaller playable clips."
        case .incompatibleOutputFormat:
            return "Choose an audio format for audio files or a video format for video files."
        case .requestedOutputFormatUnavailable:
            return "GlassSplit could not create the selected output format for this file."
        case .unsupportedExportFormat:
            return "GlassSplit could not find a playable export format for this file."
        case .exportSessionUnavailable:
            return "GlassSplit could not prepare an export session for this file."
        case .ffmpegUnavailable:
            return "The selected format needs ffmpeg, but ffmpeg was not found on this Mac."
        case .ffmpegConversionFailed:
            return "GlassSplit exported the clip, but ffmpeg could not convert it into the selected format."
        }
    }
}
