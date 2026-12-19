import Foundation

/// Free-space rules: refuse to start below 200 MB, stop on our own below 50 MB.
nonisolated enum DiskSpace {
    static let startMinimum: Int64 = 200_000_000
    static let stopBelow: Int64 = 50_000_000

    static func canStart(freeBytes: Int64) -> Bool { freeBytes >= startMinimum }
    static func mustStop(freeBytes: Int64) -> Bool { freeBytes < stopBelow }

    /// Free bytes the app may use. When the system cannot say, plenty is assumed: a read failure must not block a meeting.
    static func freeBytes(at url: URL = URL.documentsDirectory) -> Int64 {
        guard let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let free = values.volumeAvailableCapacityForImportantUsage else { return Int64.max }
        return free
    }
}
