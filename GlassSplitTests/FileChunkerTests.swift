import Foundation
import XCTest
@testable import GlassSplit

final class FileChunkerTests: XCTestCase {
    func testChunkerCreatesPlayableSegmentsWithExpectedNaming() async throws {
        let fileManager = FileManager.default
        let tempDirectory = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: tempDirectory, withIntermediateDirectories: true)

        defer {
            try? fileManager.removeItem(at: tempDirectory)
        }

        let sourceURL = tempDirectory.appendingPathComponent("sample.wav")
        try Self.writeWaveFile(to: sourceURL, durationSeconds: 3.0)

        let chunker = FileChunker()
        let result = try await chunker.split(
            fileURL: sourceURL,
            maxPartSizeInBytes: 100_000,
            destinationRoot: tempDirectory,
            requestedOutputFormat: .mp3
        )

        XCTAssertGreaterThan(result.parts.count, 1)
        XCTAssertEqual(result.outputFormat, .mp3)
        XCTAssertTrue(fileManager.fileExists(atPath: result.manifestURL.path(percentEncoded: false)))
        XCTAssertTrue(result.parts.allSatisfy { $0.url.lastPathComponent.hasPrefix("sample.part") })
        XCTAssertTrue(result.parts.allSatisfy { $0.url.pathExtension.lowercased() == "mp3" })
        XCTAssertTrue(result.parts.allSatisfy { $0.size > 0 })
    }

    func testChunkerRejectsNonMediaFiles() async throws {
        let fileManager = FileManager.default
        let tempDirectory = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: tempDirectory, withIntermediateDirectories: true)

        defer {
            try? fileManager.removeItem(at: tempDirectory)
        }

        let sourceURL = tempDirectory.appendingPathComponent("notes.txt")
        try Data("hello".utf8).write(to: sourceURL)

        let chunker = FileChunker()

        do {
            _ = try await chunker.split(
                fileURL: sourceURL,
                maxPartSizeInBytes: 1_000,
                destinationRoot: tempDirectory
            )
            XCTFail("Expected non-media files to be rejected.")
        } catch {
            XCTAssertEqual(error as? SplitterError, .invalidSourceFile)
        }
    }

    private static func writeWaveFile(to url: URL, durationSeconds: Double) throws {
        let sampleRate = 44_100
        let channelCount = 1
        let bitsPerSample = 16
        let bytesPerSample = bitsPerSample / 8
        let sampleCount = Int(durationSeconds * Double(sampleRate))

        var pcmData = Data(capacity: sampleCount * bytesPerSample)
        for sampleIndex in 0..<sampleCount {
            let theta = (Double(sampleIndex) / Double(sampleRate)) * Double.pi * 2 * 440
            let amplitude = Int16(sin(theta) * 12_000).littleEndian
            Swift.withUnsafeBytes(of: amplitude) { bytes in
                pcmData.append(contentsOf: bytes)
            }
        }

        var waveData = Data()
        waveData.append("RIFF".data(using: .ascii)!)
        waveData.appendLE32(UInt32(36 + pcmData.count))
        waveData.append("WAVE".data(using: .ascii)!)
        waveData.append("fmt ".data(using: .ascii)!)
        waveData.appendLE32(16)
        waveData.appendLE16(1)
        waveData.appendLE16(UInt16(channelCount))
        waveData.appendLE32(UInt32(sampleRate))
        waveData.appendLE32(UInt32(sampleRate * channelCount * bytesPerSample))
        waveData.appendLE16(UInt16(channelCount * bytesPerSample))
        waveData.appendLE16(UInt16(bitsPerSample))
        waveData.append("data".data(using: .ascii)!)
        waveData.appendLE32(UInt32(pcmData.count))
        waveData.append(pcmData)

        try waveData.write(to: url)
    }
}

private extension Data {
    mutating func appendLE16(_ value: UInt16) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { bytes in
            append(contentsOf: bytes)
        }
    }

    mutating func appendLE32(_ value: UInt32) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { bytes in
            append(contentsOf: bytes)
        }
    }
}
