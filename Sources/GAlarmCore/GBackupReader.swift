import Foundation

/// Bounded streaming reader. A short read is not EOF; never decode a prefix as a complete file.
public enum GBackupReader {
    public static func read(from handle: FileHandle) throws -> Data {
        try read(maxBytes: GProtectedBackup.maxFileBytes) { try handle.read(upToCount: $0) }
    }

    static func read(maxBytes: Int, next: (Int) throws -> Data?) throws -> Data {
        guard maxBytes >= 0, maxBytes < Int.max else { throw GAlarmBackup.Failure.invalid }
        var result = Data()
        while true {
            let requested = min(64 * 1024, maxBytes - result.count + 1)
            guard let chunk = try next(requested), !chunk.isEmpty else { return result }
            guard chunk.count <= requested, chunk.count <= maxBytes - result.count else {
                throw GAlarmBackup.Failure.tooLarge
            }
            result.append(chunk)
        }
    }
}
