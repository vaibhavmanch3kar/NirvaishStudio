import Foundation

/// Measures how loud a file is from start to end, once, for the bars drawn
/// on the timeline. The work happens off the main thread and the result is
/// kept, so trimming and zooming only pick a different slice of it.
actor WaveformProvider {
    static let shared = WaveformProvider()

    private var cache: [String: [Float]] = [:]
    private var order: [String] = []
    private var running: [String: Task<[Float], Never>] = [:]

    /// Loudness of the whole file, one value for every
    /// `Waveform.windowSeconds`, scaled so the loudest moment is 1. Empty
    /// when the file has no sound or cannot be read.
    func peaks(for url: URL, duration: MediaTime) async -> [Float] {
        let key = url.path
        if let hit = cache[key] {
            return hit
        }
        if let task = running[key] {
            return await task.value
        }
        let task = Task.detached(priority: .utility) { () -> [Float] in
            let raw = (try? await AudioAnalyzer.envelope(
                of: url, from: .zero, duration: duration, windowSeconds: Waveform.windowSeconds
            )) ?? []
            return Waveform.normalized(raw)
        }
        running[key] = task
        let result = await task.value
        running[key] = nil
        if cache[key] == nil {
            cache[key] = result
            order.append(key)
            // A long file is a few tens of thousands of numbers; the oldest
            // go first.
            if order.count > 24 {
                cache[order.removeFirst()] = nil
            }
        }
        return result
    }
}
