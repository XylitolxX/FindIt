import AVFoundation
import Combine
import Foundation
import Speech

/// 可选识别语言/方言（系统 Speech 支持的才列，运行时检测可用性）
enum SpeechLanguage: String, CaseIterable, Identifiable {
    case mandarin = "zh-CN"
    case cantonese = "yue-Hant-HK"
    case taiwan = "zh-TW"
    case english = "en-US"
    case japanese = "ja-JP"
    case korean = "ko-KR"
    case french = "fr-FR"
    case german = "de-DE"
    case spanish = "es-ES"
    case italian = "it-IT"
    case portuguese = "pt-BR"
    case russian = "ru-RU"

    var id: String { rawValue }
    /// 各语言本名显示
    var label: String {
        switch self {
        case .mandarin: return "普通话"
        case .cantonese: return "粤语"
        case .taiwan: return "台湾国语"
        case .english: return "English"
        case .japanese: return "日本語"
        case .korean: return "한국어"
        case .french: return "Français"
        case .german: return "Deutsch"
        case .spanish: return "Español"
        case .italian: return "Italiano"
        case .portuguese: return "Português"
        case .russian: return "Русский"
        }
    }
    var locale: Locale { Locale(identifier: rawValue) }

    /// 系统是否支持该语言的语音识别
    var isSupported: Bool {
        SFSpeechRecognizer.supportedLocales().contains {
            $0.identifier.replacingOccurrences(of: "_", with: "-")
                .caseInsensitiveCompare(rawValue) == .orderedSame
        } && (SFSpeechRecognizer(locale: locale)?.isAvailable ?? false)
    }

    static let defaultsKey = "speech_locale"
    static var current: SpeechLanguage {
        SpeechLanguage(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "")
            ?? .mandarin
    }
}

/// 系统 Speech 本地语音转文字，用于语音记录和语音搜索。
@MainActor
final class SpeechRecognizer: ObservableObject {
    @Published var transcript = ""
    @Published var isRecording = false
    @Published var errorMessage: String?

    private var recognizer: SFSpeechRecognizer? {
        SFSpeechRecognizer(locale: SpeechLanguage.current.locale)
    }
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    func start() async {
        errorMessage = nil
        transcript = ""

        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else {
            errorMessage = "没有语音识别权限，请到系统设置里允许「FindIt」使用语音识别。"
            return
        }
        let micGranted = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard micGranted else {
            errorMessage = "没有麦克风权限，请到系统设置里允许「FindIt」使用麦克风。"
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "当前语音识别不可用，稍后再试。"
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }
            self.request = request

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true

            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                    }
                    if error != nil {
                        self.stopEngine()
                    }
                }
            }
        } catch {
            errorMessage = "启动录音失败：\(error.localizedDescription)"
            stopEngine()
        }
    }

    func stop() {
        stopEngine()
    }

    private func stopEngine() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        task?.finish()
        request = nil
        task = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
