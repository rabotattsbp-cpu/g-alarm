import Foundation

/// External launchers may open a screen, never mutate an alarm.
public enum GAlarmRoute: String, Equatable, Sendable {
    case home, new, command
    public var url: URL? { URL(string: "galarm://" + rawValue) }
    public static func acceptsCommand(_ text: String) -> Bool {
        // An empty string explicitly opens the voice-command sheet without a draft.
        if text.isEmpty { return true }
        return isValidRawCommand(text)
    }
    // This file is compiled independently into the Live Activity extension.
    // Keep this shared predicate Foundation-only, with no app/core parser dependency.
    static func isValidRawCommand(_ text: String, limit: Int = 512) -> Bool {
        text.utf8.count <= limit
            && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && text.rangeOfCharacter(from: .newlines) == nil
            && text.rangeOfCharacter(from: .controlCharacters) == nil
    }
    public init?(url: URL) {
        guard url.scheme == "galarm", let host = url.host,
              url.path.isEmpty, url.query == nil, url.fragment == nil,
              url.user == nil, url.password == nil, url.port == nil,
              url.absoluteString == "galarm://" + host,
              let value = Self(rawValue: host) else { return nil }
        self = value
    }
    public static func canPresent(editorOpen: Bool, commandOpen: Bool, ringing: Bool, canEdit: Bool) -> Bool {
        canEdit && !editorOpen && !commandOpen && !ringing
    }
}
