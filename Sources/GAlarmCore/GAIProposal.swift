import Foundation

/// Untrusted model output is a suggestion, not an instruction to the alarm service.
public enum GAIProposal {
    public static func validate(_ raw: String) throws -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= 512,
              !text.contains("\n"), !text.contains("\r") else { throw AlarmCommand.Failure.unsupported }
        _ = try GCoreRequest(text: text).interpret()
        return text
    }
}
