import Foundation
import Speech

enum CaptionError: LocalizedError {
    case notAllowed
    case languageUnavailable
    case nothingHeard
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notAllowed:
            return "Nirvaish Studio is not allowed to use speech recognition. Allow it in Settings, under Privacy & Security, Speech Recognition."
        case .languageUnavailable:
            return "This iPhone cannot recognise that language without sending the sound to a server, so captions are not offered for it."
        case .nothingHeard:
            return "No speech was recognised in that clip."
        case .failed(let reason):
            return "Captions could not be made. \(reason)"
        }
    }
}

/// A language this iPhone can turn into text by itself.
struct CaptionLanguage: Identifiable, Hashable, Sendable {
    let identifier: String
    let name: String

    var id: String { identifier }
}

/// Speech to text for captions, using Apple's recogniser on the phone only.
/// A language is offered only if the phone reports it can recognise it
/// without a server, and every request demands on-device recognition, so no
/// sound ever leaves the phone.
enum CaptionService {
    /// Languages recognised on this phone, Marathi and Hindi first.
    static func availableLanguages() -> [CaptionLanguage] {
        let current = Locale.current
        let preferred = ["mr-IN", "hi-IN", "en-IN"]
        return SFSpeechRecognizer.supportedLocales()
            .filter { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }
            .map { locale in
                let identifier = locale.identifier.replacingOccurrences(of: "_", with: "-")
                return CaptionLanguage(
                    identifier: identifier,
                    name: current.localizedString(forIdentifier: locale.identifier) ?? identifier
                )
            }
            .sorted { first, second in
                let a = preferred.firstIndex(of: first.identifier) ?? preferred.count
                let b = preferred.firstIndex(of: second.identifier) ?? preferred.count
                return a == b ? first.name < second.name : a < b
            }
    }

    static func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    /// The words spoken in a sound file, with their times from its start.
    static func transcribe(_ url: URL, language: CaptionLanguage) async throws -> [CaptionWord] {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language.identifier)),
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            throw CaptionError.languageUnavailable
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.addsPunctuation = true

        // Holds the recogniser and its task until the answer arrives, and
        // makes sure the answer is passed on only once.
        final class Session: @unchecked Sendable {
            let lock = NSLock()
            var finished = false
            var recognizer: SFSpeechRecognizer?
            var task: SFSpeechRecognitionTask?

            func finishOnce() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if finished { return false }
                finished = true
                return true
            }
        }
        let session = Session()
        session.recognizer = recognizer

        return try await withCheckedThrowingContinuation { continuation in
            session.task = recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    guard session.finishOnce() else { return }
                    let words = result.bestTranscription.segments.map {
                        CaptionWord(text: $0.substring, start: $0.timestamp, duration: $0.duration)
                    }
                    if words.isEmpty {
                        continuation.resume(throwing: CaptionError.nothingHeard)
                    } else {
                        continuation.resume(returning: words)
                    }
                    session.task = nil
                    session.recognizer = nil
                } else if let error {
                    guard session.finishOnce() else { return }
                    continuation.resume(throwing: CaptionError.failed(error.localizedDescription))
                    session.task = nil
                    session.recognizer = nil
                }
            }
        }
    }
}
