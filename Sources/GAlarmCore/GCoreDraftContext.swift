import Foundation

/// A short-lived context for refining an unsaved creation draft only.
/// No stored alarms, prior conversations or system operations are accessible.
public struct GCoreDraftContext: Equatable, Sendable {
    public let command: AlarmCommand
    public let preparedAt: Date
    public init(command: AlarmCommand, preparedAt: Date) {
        self.command = command; self.preparedAt = preparedAt
    }
    public func refine(_ raw: String, now: Date) throws -> AlarmCommand {
        guard now >= preparedAt, now.timeIntervalSince(preparedAt) <= 300 else { throw AlarmCommand.Failure.unsupported }
        do { try GCoreRequest.validateRawText(raw, limit: 256) }
        catch { throw AlarmCommand.Failure.unsupported }
        let text = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"^а "#, with: "", options: .regularExpression)
        let repeatMode: AlarmCommand.Repeat?
        switch text {
        case "по будням", "в будни": repeatMode = .weekdays
        case "по выходным", "в выходные": repeatMode = .weekend
        case "каждый день", "ежедневно": repeatMode = .daily
        case "один раз", "однократно": repeatMode = .next
        case "завтра": repeatMode = .tomorrow
        default: repeatMode = nil
        }
        if let repeatMode { return AlarmCommand(hour: command.hour, minute: command.minute, repeatMode: repeatMode) }
        guard text.hasPrefix("на ") || text.hasPrefix("в ") else { throw AlarmCommand.Failure.unsupported }
        let parsed = try AlarmCommand.parse("будильник " + text)
        // If a repeat is explicitly given, use it; otherwise preserve the previous choice.
        return AlarmCommand(hour: parsed.hour, minute: parsed.minute, repeatMode: parsed.repeatMode == .next && !text.hasSuffix(" один раз") && !text.hasSuffix(" однократно") ? command.repeatMode : parsed.repeatMode)
    }
    public static func canonical(_ command: AlarmCommand) -> String {
        let clock = String(format: "%02d:%02d", command.hour, command.minute)
        let suffix: String
        switch command.repeatMode {
        case .next: suffix = ""
        case .tomorrow: suffix = " завтра"
        case .weekdays: suffix = " по будням"
        case .weekend: suffix = " по выходным"
        case .daily: suffix = " каждый день"
        }
        return "будильник на " + clock + suffix
    }
}
