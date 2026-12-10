import Foundation

/// Untrusted model output is a suggestion, not an instruction to the alarm service.
public enum GAIProposal {
    public static func validateInput(_ raw: String) throws {
        guard raw.utf8.count <= 512,
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              raw.rangeOfCharacter(from: .newlines) == nil,
              raw.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw AlarmCommand.Failure.unsupported
        }
    }
    public static func validate(_ raw: String) throws -> String {
        try validateInput(raw)
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try GCoreRequest(text: text).interpret()
        return text
    }
    /// For an already understood source, never let a model change its intent.
    /// An unsupported source remains an untrusted proposal requiring explicit user review.
    public static func validate(_ raw: String, source: String) throws -> String {
        try validateInput(source)
        let text = try validate(raw)
        if let expected = try? GCoreRequest(text: source).interpret() {
            guard try GCoreRequest(text: text).interpret() == expected else {
                throw AlarmCommand.Failure.unsupported
            }
        }
        return text
    }
}
