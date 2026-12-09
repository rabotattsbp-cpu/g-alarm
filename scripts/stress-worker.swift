import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// Test-only executable compiled against the unchanged production journal sources.
// Never included in the iOS app; all paths are temporary CI fixtures.
@main struct GStressWorker {
    enum Failure: Error { case invalidArguments, unexpectedState }
    static let oldID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    static let newID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    static let unknownID = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    static let base = AlarmSnapshot(records: [AlarmRecord(id: oldID, hour: 6, label: "base", enabled: true)])
    static let replacement = AlarmRecord(id: newID, hour: 8, label: "replacement", enabled: true, creationID: oldID)
    static var large: AlarmSnapshot {
        AlarmSnapshot(records: [AlarmRecord(id: oldID, hour: 9, label: String(repeating: "я", count: 1_000_000), enabled: true)])
    }
    static func mark(_ url: URL) throws { try Data([1]).write(to: url, options: .atomic) }
    static func wait(_ url: URL) throws {
        let start = ProcessInfo.processInfo.systemUptime
        while !FileManager.default.fileExists(atPath: url.path) {
            guard ProcessInfo.processInfo.systemUptime - start < 15 else { throw Failure.unexpectedState }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }
    static func pauseForKill() -> Never {
        // The parent must kill this process, never let a timed-out fixture pass.
        while true { Thread.sleep(forTimeInterval: 1) }
    }
    static func main() {
        do {
            let args = CommandLine.arguments
            guard args.count >= 3 else { throw Failure.invalidArguments }
            let mode = args[1], url = URL(fileURLWithPath: args[2])
            func extra(_ index: Int) throws -> URL {
                guard args.indices.contains(index) else { throw Failure.invalidArguments }
                return URL(fileURLWithPath: args[index])
            }
            switch mode {
            case "seed":
                try JournalDisk.save(base, replacing: nil, to: url)
            case "contend":
                guard args.count == 6 else { throw Failure.invalidArguments }
                let candidate = AlarmSnapshot(records: [AlarmRecord(id: oldID, hour: 7, label: args[3], enabled: true)])
                try mark(extra(4)); try wait(extra(5))
                do { try JournalDisk.save(candidate, replacing: base, to: url) }
                catch JournalError.archiveBusy { exit(20) }
                catch JournalError.archiveChanged { exit(21) }
            case "check-winner":
                guard args.count == 4 else { throw Failure.invalidArguments }
                let expected = AlarmSnapshot(records: [AlarmRecord(id: oldID, hour: 7, label: args[3], enabled: true)])
                guard try JournalDisk.load(from: url) == expected else { throw Failure.unexpectedState }
            case "hold-lock":
                try JournalDisk.withExclusiveArchiveLock(at: url) {
                    try mark(extra(3))
                    pauseForKill()
                }
            case "race-write":
                let candidate = large
                try mark(extra(3))
                try JournalDisk.save(candidate, replacing: base, to: url)
            case "check-race":
                let saved = try JournalDisk.load(from: url)
                if saved == base { print("OLD") }
                else if saved == large { print("NEW") }
                else { throw Failure.unexpectedState }
            case "seed-pending":
                try JournalDisk.save(base, replacing: nil, to: url)
                let pending = try base.beginning(AlarmChange(oldID: oldID, replacement: replacement))
                try JournalDisk.save(pending, replacing: base, to: url)
                // Durable mock system state, not AlarmKit.
                try JSONEncoder().encode(Set([oldID, newID, unknownID])).write(to: extra(3), options: .atomic)
            case "recover-kill", "recover":
                let state = try extra(3)
                let snapshot = try JournalDisk.load(from: url)
                var cancelled = 0
                let result = try JournalRecovery.run(snapshot: snapshot, requireAuthorization: {}, readActiveIDs: {
                    try JSONDecoder().decode(Set<UUID>.self, from: Data(contentsOf: state))
                }, cancel: { id in
                    guard id == oldID else { throw Failure.unexpectedState }
                    var ids = try JSONDecoder().decode(Set<UUID>.self, from: Data(contentsOf: state))
                    guard ids.remove(id) != nil else { throw Failure.unexpectedState }
                    try JSONEncoder().encode(ids).write(to: state, options: .atomic)
                    cancelled += 1
                    if mode == "recover-kill" {
                        try mark(extra(4))
                        pauseForKill()
                    }
                })
                guard cancelled == 0, result.snapshot == AlarmSnapshot(records: [replacement]),
                      result.unknownIDs == Set([unknownID]) else { throw Failure.unexpectedState }
                try JournalDisk.save(result.snapshot, replacing: snapshot, to: url)
                guard try JournalDisk.load(from: url) == result.snapshot,
                      try JSONDecoder().decode(Set<UUID>.self, from: Data(contentsOf: state)) == Set([newID, unknownID]) else { throw Failure.unexpectedState }
            case "check-pending":
                let pending = try base.beginning(AlarmChange(oldID: oldID, replacement: replacement))
                guard try JournalDisk.load(from: url) == pending,
                      try JSONDecoder().decode(Set<UUID>.self, from: Data(contentsOf: extra(3))) == Set([newID, unknownID]) else { throw Failure.unexpectedState }
            default: throw Failure.invalidArguments
            }
        } catch {
            FileHandle.standardError.write(Data("G Stress worker failure: \(error)\n".utf8))
            exit(1)
        }
    }
}
