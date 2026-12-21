import AVFoundation
import Foundation

enum VoiceRecorderError: LocalizedError {
    case cannotStart(String)

    var errorDescription: String? {
        switch self {
        case .cannotStart(let reason):
            return "Recording could not start. \(reason)"
        }
    }
}

/// Sets the app's sound behaviour: normal playback (heard even with the
/// silent switch on, as a video editor should be), or playback plus the
/// microphone while a voice-over is recorded.
enum AudioSessionMode {
    static func usePlayback() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
    }

    static func useRecording() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)
    }
}

/// Records the microphone to a temporary AAC file for a voice-over.
@MainActor
final class VoiceRecorder: NSObject, AVAudioRecorderDelegate {
    /// Called when a phone call or another app takes the microphone away, or
    /// the recording fails part-way. What was recorded until then is kept.
    var onStopped: (() -> Void)?

    private var recorder: AVAudioRecorder?
    private var fileURL: URL?
    private var interruptionObserver: NSObjectProtocol?

    /// Asks for the microphone the first time; afterwards returns the answer
    /// the user already gave.
    static func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func start() throws {
        do {
            try AudioSessionMode.useRecording()
        } catch {
            throw VoiceRecorderError.cannotStart(error.localizedDescription)
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("voice-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        let recorder: AVAudioRecorder
        do {
            recorder = try AVAudioRecorder(url: url, settings: settings)
        } catch {
            AudioSessionMode.usePlayback()
            throw VoiceRecorderError.cannotStart(error.localizedDescription)
        }
        recorder.delegate = self
        guard recorder.record() else {
            AudioSessionMode.usePlayback()
            throw VoiceRecorderError.cannotStart("The microphone is not available right now.")
        }
        self.recorder = recorder
        self.fileURL = url

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  raw == AVAudioSession.InterruptionType.began.rawValue else { return }
            MainActor.assumeIsolated {
                self?.onStopped?()
            }
        }
    }

    /// Stops recording and returns the file, or nil if nothing was recorded.
    func stop() -> URL? {
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        interruptionObserver = nil
        recorder?.delegate = nil
        recorder?.stop()
        recorder = nil
        AudioSessionMode.usePlayback()
        let url = fileURL
        fileURL = nil
        return url
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor in
            self.onStopped?()
        }
    }
}
