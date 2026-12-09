import Foundation

/// External launchers may open a screen, never mutate an alarm.
public enum GAlarmRoute: String, Equatable, Sendable {
    case home, new, command
    public var url: URL? { URL(string: "galarm://" + rawValue) }
    public static func acceptsCommand(_ text: String) -> Bool {
        text.utf8.count <= 512 && !text.contains("\n") && !text.contains("\r")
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
