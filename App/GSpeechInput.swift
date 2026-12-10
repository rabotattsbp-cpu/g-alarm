import Foundation
import Combine
import Speech
import AVFoundation
import UIKit

/// Push-to-talk only; no cloud fallback, no audio storage and no automatic execution.
@MainActor final class GSpeechInput: ObservableObject {
    @Published private(set) var listening = false
    @Published private(set) var requesting = false
    @Published private(set) var transcript = ""
    @Published private(set) var error: String?
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    private var deadline: Task<Void, Never>?
    private var installedTap = false
    private var generation = UUID()
    private var ownsSession = false
    private var previousCategory: AVAudioSession.Category?
    private var previousMode: AVAudioSession.Mode?
    private var previousOptions: AVAudioSession.CategoryOptions = []
    func start() async {
        guard !listening, !requesting, UIApplication.shared.applicationState == .active else { return }
        error = nil; transcript = ""; requesting = true
        let token = UUID(); generation = token
        defer { if generation == token { requesting = false } }
        let authorization = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard generation == token else { return }
        guard authorization == .authorized else { error = "Разрешите распознавание речи в настройках iPhone."; return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU")), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            error = "Локальное распознавание русского языка недоступно. Используйте клавиатуру."; return
        }
        let microphone = await AVAudioApplication.requestRecordPermission()
        guard generation == token else { return }
        guard microphone else { error = "Микрофон не разрешён."; return }
        guard UIApplication.shared.applicationState == .active, !Task.isCancelled else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            previousCategory = session.category; previousMode = session.mode; previousOptions = session.categoryOptions
            try session.setCategory(.record, mode: .measurement, options: [])
            try session.setActive(true); ownsSession = true
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw SpeechFailure.invalidInput }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            self.request = request
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
            installedTap = true
            engine.prepare(); try engine.start(); listening = true
            self.recognizer = recognizer
            task = recognizer.recognitionTask(with: request) { [weak self] result, failure in
                let value = result?.bestTranscription.formattedString
                let final = result?.isFinal == true
                let failed = failure != nil
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    if let value {
                        guard value.utf8.count <= 512 else {
                            self.transcript = ""; self.error = "Команда слишком длинная. Повторите короче."; self.stop(); return
                        }
                        self.transcript = value
                    }
                    if failed {
                        // A failed recognizer may return a syntactically valid but truncated prefix.
                        self.error = "Команда не распознана полностью. Повторите или введите текст."
                        self.transcript = ""; self.stop()
                    } else if final { self.stop() }
                }
            }
            deadline = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                guard let self, self.generation == token else { return }
                self.stop()
            }
        } catch { stop(); self.error = "Не удалось включить микрофон. Используйте клавиатуру." }
    }
    func stop() {
        generation = UUID(); requesting = false; listening = false
        deadline?.cancel(); deadline = nil
        if engine.isRunning { engine.stop() }
        if installedTap { engine.inputNode.removeTap(onBus: 0); installedTap = false }
        request?.endAudio(); request = nil
        task?.cancel(); task = nil; recognizer = nil
        if ownsSession {
            let session = AVAudioSession.sharedInstance()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            ownsSession = false
        }
        if let category = previousCategory, let mode = previousMode {
            try? AVAudioSession.sharedInstance().setCategory(category, mode: mode, options: previousOptions)
        }
        previousCategory = nil; previousMode = nil; previousOptions = []
    }
    private enum SpeechFailure: Error { case invalidInput }
}
