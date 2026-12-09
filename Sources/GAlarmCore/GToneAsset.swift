import Foundation

/// Deterministic asset storage. Never delete or rewrite other signal files.
/// Read failure/corruption cannot silently select an unverified audio file.
public enum GToneAsset {
    @discardableResult public static func prepare(_ expected: Data, at url: URL) throws -> Bool {
        guard expected.count >= 44, expected.count <= 1_000_000 else { throw CocoaError(.fileWriteUnknown) }
        let current: Data?
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else { throw CocoaError(.fileReadUnsupportedScheme) }
            if (attributes[.size] as? NSNumber)?.intValue == expected.count { current = try Data(contentsOf: url) }
            else { current = nil }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            current = nil
        }
        if current == expected { return false }
        try expected.write(to: url, options: .atomic)
        guard try Data(contentsOf: url) == expected else { throw CocoaError(.fileWriteUnknown) }
        return true
    }
}
