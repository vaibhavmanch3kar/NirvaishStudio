import Foundation

/// Tidying done once when the app starts.
enum Housekeeping {
    /// The names the app gives its short-lived working files. Each is
    /// deleted by the code that made it; one is left behind only when the
    /// app is closed in the middle of that work.
    static let workingPrefixes = ["voice-", "picked-", "photo-", "reverse-", "speech-"]

    /// Removes working files left in `directory` by an earlier run. Nothing
    /// is in use when the app has only just started. Finished exports and
    /// everything else are left alone. Returns how many were removed.
    @discardableResult
    static func sweepWorkingFiles(in directory: URL = FileManager.default.temporaryDirectory) -> Int {
        let manager = FileManager.default
        let files = (try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        var removed = 0
        for url in files {
            let name = url.lastPathComponent
            guard workingPrefixes.contains(where: { name.hasPrefix($0) }) else { continue }
            let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard !isFolder, (try? manager.removeItem(at: url)) != nil else { continue }
            removed += 1
        }
        return removed
    }
}
