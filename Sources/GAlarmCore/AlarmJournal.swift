import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum JournalError: LocalizedError, Equatable {
    case invalidArchive, invalidChange, cancellationUnconfirmed, systemStateChanged, archiveChanged, archiveBusy
    public var errorDescription: String? {
        switch self {
        case .invalidArchive: "Архив будильников повреждён или содержит некорректные записи."
        case .invalidChange: "Незавершённое или недопустимое изменение будильника."
        case .cancellationUnconfirmed: "Система ещё не подтвердила отмену старого сигнала."
        case .systemStateChanged: "Список системных сигналов изменился во время проверки. Требуется повторная сверка."
        case .archiveChanged: "Архив изменился или исчез. Изменения заблокированы; требуется проверка данных."
        case .archiveBusy: "Архив занят другой операцией. Изменения заблокированы; требуется повторная проверка."
        }
    }
}

/// Written before any system mutation. The old records remain intact until reconciliation.
public struct AlarmChange: Codable, Equatable, Sendable {
    public let oldID: UUID?
    public let replacement: AlarmRecord?
    public init(oldID: UUID?, replacement: AlarmRecord?) {
        self.oldID = oldID; self.replacement = replacement
    }
}

public struct AlarmSnapshot: Codable, Equatable, Sendable {
    public var records: [AlarmRecord]
    public var pending: AlarmChange?
    public init(records: [AlarmRecord] = [], pending: AlarmChange? = nil) {
        self.records = records; self.pending = pending
    }
    public func validate() throws {
        guard records.allSatisfy(\.valid), Set(records.map(\.id)).count == records.count, Set(records.map(\.creationKey)).count == records.count else { throw JournalError.invalidArchive }
        // A system UUID must never alias another record's logical identity.
        let owners = Dictionary(uniqueKeysWithValues: records.map { ($0.creationKey, $0.id) })
        guard records.allSatisfy({ record in owners[record.id].map { $0 == record.id } ?? true }) else { throw JournalError.invalidArchive }
        if let p = pending {
            guard p.oldID != nil || p.replacement != nil,
                  p.oldID.map({ id in records.contains { $0.id == id } }) ?? true,
                  p.replacement?.valid ?? true else { throw JournalError.invalidChange }
            if p.replacement == nil, let oldID = p.oldID, records.first(where: { $0.id == oldID })?.isProtectedFromDeletion == true { throw JournalError.invalidChange }
            if let r = p.replacement {
                guard !records.contains(where: { $0.id == r.id || $0.creationKey == r.id || ($0.id != p.oldID && ($0.creationKey == r.creationKey || $0.id == r.creationKey)) }) else { throw JournalError.invalidChange }
                if let oldID = p.oldID, let old = records.first(where: { $0.id == oldID }), r.creationID != nil {
                    guard old.creationKey == r.creationKey else { throw JournalError.invalidChange }
                }
            }
        }
    }
    public func beginning(_ change: AlarmChange) throws -> Self {
        guard pending == nil else { throw JournalError.invalidChange }
        let next = Self(records: records, pending: change); try next.validate(); return next
    }
    /// A replacement is committed only if it exists in the system. Otherwise preserve old data.
    /// An explicit disable/delete is completed on recovery. Unknown alarms are never cancelled.
    public func recovery(activeIDs: Set<UUID>) throws -> RecoveryPlan {
        try validate()
        guard let p = pending else {
            return RecoveryPlan(cancel: nil, result: reconciled(activeIDs: activeIDs), watchedIDs: [], observedIDs: [])
        }
        var next = records
        var cancel: UUID?
        var remaining = activeIDs
        if let r = p.replacement, r.enabled, !activeIDs.contains(r.id) {
            // Scheduling was not confirmed, or the new one-shot has already fired.
            // Preserve the previous record; for a new alarm retain the entered data disabled.
            if p.oldID == nil { var disabled = r; disabled.enabled = false; next.append(disabled) }
        } else {
            if let old = p.oldID {
                if activeIDs.contains(old) { cancel = old; remaining.remove(old) }
                next.removeAll { $0.id == old }
            }
            if let r = p.replacement { next.append(r) }
        }
        let watchedIDs = Set([p.oldID, p.replacement?.id].compactMap { $0 })
        return RecoveryPlan(cancel: cancel, result: Self(records: next).reconciled(activeIDs: remaining),
                            watchedIDs: watchedIDs, observedIDs: activeIDs.intersection(watchedIDs))
    }
    private func reconciled(activeIDs: Set<UUID>) -> Self {
        Self(records: records.map { item in var r = item; r.enabled = activeIDs.contains(r.id); return r })
    }
    /// A successfully scheduled pending replacement can ring before its journal is committed.
    /// Expose it for explicit stop/snooze only when the system reports that exact ID alerting.
    public func ringingRecord(alertingIDs: Set<UUID>) -> AlarmRecord? {
        var known = records
        if let replacement = pending?.replacement { known.append(replacement) }
        return known.filter { alertingIDs.contains($0.id) }.min { $0.id.uuidString < $1.id.uuidString }
    }
    public func unknownIDs(activeIDs: Set<UUID>) -> Set<UUID> {
        var known = Set(records.map(\.id)); if let r = pending?.replacement { known.insert(r.id) }
        return activeIDs.subtracting(known)
    }
}
public struct RecoveryPlan: Equatable, Sendable {
    public let cancel: UUID?
    public let result: AlarmSnapshot
    // Keep the relevant pre-mutation observation, even if a provisional result drops an ID.
    let watchedIDs: Set<UUID>
    let observedIDs: Set<UUID>

    /// Persist only after the system confirms that the intended cancellation completed.
    /// Reconcile again against actual IDs, not the optimistic pre-cancellation snapshot.
    public func confirmedResult(activeIDs: Set<UUID>) throws -> AlarmSnapshot {
        if let cancel {
            if activeIDs.contains(cancel) { throw JournalError.cancellationUnconfirmed }
        } else if activeIDs.intersection(watchedIDs) != observedIDs {
            // A late system update can change which alarm must be kept or cancelled.
            // Never commit a stale plan and lose the only journal reference to its ID.
            throw JournalError.systemStateChanged
        }
        return try result.recovery(activeIDs: activeIDs).result
    }
}

public enum JournalDisk {
    // Large enough for existing personal archives; reject oversized input without unbounded allocation.
    public static let maxBytes = 8 * 1024 * 1024
    // Inspect the directory entry without following the final symlink. POSIX
    // ENOENT is the only absence signal; ambiguous Foundation errors are not.
    private static func regularFileExists(at url: URL) throws -> Bool {
        guard url.isFileURL, !url.path.isEmpty, !url.path.utf8.contains(0) else {
            throw JournalError.invalidArchive
        }
        var info = stat()
        let (status, code) = url.withUnsafeFileSystemRepresentation { path -> (Int32, Int32) in
            guard let path else { return (-1, EINVAL) }
            let result = lstat(path, &info)
            return (result, result == 0 ? 0 : errno)
        }
        if status != 0 {
            if code == ENOENT { return false }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        }
        guard (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG) else {
            throw JournalError.invalidArchive
        }
        guard info.st_size >= 0, info.st_size <= maxBytes else {
            throw JournalError.invalidArchive
        }
        return true
    }

    public static func load(from url: URL) throws -> AlarmSnapshot {
        // Open without following a final symlink or blocking on a FIFO. Check
        // the actual opened descriptor, not just metadata from an earlier lookup.
        guard try regularFileExists(at: url) else {
            throw NSError(domain: NSCocoaErrorDomain,
                          code: CocoaError.Code.fileReadNoSuchFile.rawValue)
        }
        let (fd, openError) = url.withUnsafeFileSystemRepresentation { path -> (Int32, Int32) in
            guard let path else { return (-1, EINVAL) }
            let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            return (fd, fd < 0 ? errno : 0)
        }
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(openError))
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0,
              (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              info.st_size >= 0, info.st_size <= maxBytes else {
            throw JournalError.invalidArchive
        }
        var data = Data()
        // read(upToCount:) may return a short read before EOF. Bound total size.
        while let chunk = try handle.read(upToCount: min(64 * 1024, maxBytes + 1 - data.count)),
              !chunk.isEmpty {
            data.append(chunk)
            guard data.count <= maxBytes else { throw JournalError.invalidArchive }
        }
        let result = try JSONDecoder().decode(AlarmSnapshot.self, from: data)
        try result.validate(); return result
    }
    /// Only a genuine missing file permits initialization or legacy migration.
    /// Permission, decoding and I/O errors must not be interpreted as an empty archive.
    // FileHandle on Darwin may report Cocoa code 4, while Linux reports code 260.
    // Only missing-file codes, with ENOENT when a cause is supplied, permit initialization.
    // A conflicting underlying error (permission, not-a-directory, I/O) fails closed.
    static func isMissingFile(_ error: Error) -> Bool {
        let ns = error as NSError
        guard ns.domain == NSCocoaErrorDomain,
              ns.code == CocoaError.Code.fileReadNoSuchFile.rawValue ||
              ns.code == CocoaError.Code.fileNoSuchFile.rawValue else { return false }
        guard let cause = ns.userInfo[NSUnderlyingErrorKey] else { return true }
        guard let underlying = cause as? NSError else { return false }
        return underlying.domain == NSPOSIXErrorDomain &&
               underlying.code == Int(POSIXErrorCode.ENOENT.rawValue)
    }

    public static func loadIfPresent(from url: URL, requiringExisting: Bool = false) throws -> AlarmSnapshot? {
        guard try regularFileExists(at: url) else {
            if requiringExisting { throw JournalError.archiveChanged }
            return nil
        }
        // Once an entry has been observed, any subsequent open/read error is
        // a failure, even ENOENT caused by a concurrent removal.
        return try load(from: url)
    }

    /// A read-only observation, not a reservation for later system side effects.
    public static func verify(expected: AlarmSnapshot?, at url: URL) throws {
        guard try loadIfPresent(from: url) == expected else { throw JournalError.archiveChanged }
    }

    /// Cooperative writer lock. All journal writers must use this same stable
    /// sidecar, which is deliberately never unlinked. Atomic replacement changes
    /// the archive inode, so locking the archive itself would be insufficient.
    /// No waiting on the main actor: contention fails closed. This does not
    /// serialize AlarmKit operations or arbitrary non-cooperating file writers.
    static func withExclusiveArchiveLock<T>(at url: URL, _ body: () throws -> T) throws -> T {
        guard url.isFileURL, !url.path.isEmpty, !url.path.utf8.contains(0),
              !url.lastPathComponent.isEmpty, url.path != "/" else {
            throw JournalError.invalidArchive
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let lockURL = url.appendingPathExtension("lock")
        let (fd, openError) = lockURL.withUnsafeFileSystemRepresentation { path -> (Int32, Int32) in
            guard let path else { return (-1, EINVAL) }
            let fd = open(path, O_CREAT | O_RDWR | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, mode_t(0o600))
            return (fd, fd < 0 ? errno : 0)
        }
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(openError)) }
        defer { _ = close(fd) }
        func checkLockIdentity() throws {
            var opened = stat()
            var current = stat()
            guard fstat(fd, &opened) == 0,
                  (opened.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
                  opened.st_nlink == 1, opened.st_size == 0, opened.st_uid == geteuid() else {
                throw JournalError.invalidArchive
            }
            let status = lockURL.withUnsafeFileSystemRepresentation { path -> Int32 in
                guard let path else { return -1 }
                return lstat(path, &current)
            }
            guard status == 0, current.st_dev == opened.st_dev, current.st_ino == opened.st_ino,
                  current.st_nlink == 1, current.st_size == 0 else { throw JournalError.archiveChanged }
        }
        try checkLockIdentity()
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let code = errno
            if code == EWOULDBLOCK || code == EAGAIN { throw JournalError.archiveBusy }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        }
        defer { _ = flock(fd, LOCK_UN) }
        try checkLockIdentity()
        let result = try body()
        try checkLockIdentity()
        return result
    }

    /// Compare, write and verify under one writer lock. A stale contender cannot
    /// overwrite the winner; an absent established archive cannot be recreated.
    public static func save(_ snapshot: AlarmSnapshot, replacing expected: AlarmSnapshot?, to url: URL) throws {
        try snapshot.validate()
        try withExclusiveArchiveLock(at: url) {
            try verify(expected: expected, at: url)
            try writeUnlocked(snapshot, to: url)
            try verify(expected: snapshot, at: url)
        }
    }

    /// Controlled write retained for existing callers and fixtures. An existing
    /// unreadable or corrupt archive must never be replaced through this overload.
    /// Production AlarmStore must use compare-and-replace to reject stale snapshots.
    public static func save(_ snapshot: AlarmSnapshot, to url: URL) throws {
        try snapshot.validate()
        try withExclusiveArchiveLock(at: url) {
            _ = try loadIfPresent(from: url)
            try writeUnlocked(snapshot, to: url)
            try verify(expected: snapshot, at: url)
        }
    }

    private static func writeUnlocked(_ snapshot: AlarmSnapshot, to url: URL) throws {
        let data = try JSONEncoder().encode(snapshot)
        guard data.count <= maxBytes else { throw JournalError.invalidArchive }
        // Never replace a directory, symlink, special file or oversized archive.
        _ = try regularFileExists(at: url)
        #if os(iOS)
        // Allow access after first device unlock, not before. The system owns alarm execution.
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }
}
