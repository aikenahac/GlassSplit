import Foundation

extension URL {
    func fileSize() throws -> Int64 {
        let values = try resourceValues(forKeys: [.fileSizeKey, .fileAllocatedSizeKey, .totalFileAllocatedSizeKey])

        if let fileSize = values.fileSize {
            return Int64(fileSize)
        }

        if let allocatedSize = values.fileAllocatedSize {
            return Int64(allocatedSize)
        }

        if let allocatedSize = values.totalFileAllocatedSize {
            return Int64(allocatedSize)
        }

        let attributes = try FileManager.default.attributesOfItem(atPath: path(percentEncoded: false))
        guard let size = attributes[.size] as? NSNumber else {
            throw CocoaError(.fileReadUnknown)
        }

        return size.int64Value
    }
}

extension Int64 {
    var fileSizeString: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}
