import AVFoundation
import Cocoa
import FlutterMacOS
import Speech

class MainFlutterWindow: NSWindow {
  private static let preferredSize = NSSize(width: 1280, height: 800)

  private var recognizer: SFSpeechRecognizer?
  private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
  private var recognitionTask: SFSpeechRecognitionTask?
  private var audioEngine = AVAudioEngine()
  private var sttEventSink: FlutterEventSink?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    let available = (self.screen ?? NSScreen.main)?.visibleFrame.size
    let size = NSSize(
      width: min(Self.preferredSize.width, available?.width ?? Self.preferredSize.width),
      height: min(Self.preferredSize.height, available?.height ?? Self.preferredSize.height)
    )
    self.setContentSize(size)
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    let messenger = flutterViewController.engine.binaryMessenger

    // Permission channel
    let permChannel = FlutterMethodChannel(name: "dev.learner.permissions", binaryMessenger: messenger)
    permChannel.setMethodCallHandler { [weak self] call, result in
      if call.method == "requestAll" {
        AVCaptureDevice.requestAccess(for: .video) { _ in
          AVCaptureDevice.requestAccess(for: .audio) { _ in
            SFSpeechRecognizer.requestAuthorization { _ in
              DispatchQueue.main.async { result(nil) }
            }
          }
        }
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    // STT event channel — streams transcript events to Dart
    let sttEvents = FlutterEventChannel(name: "dev.learner.stt/events", binaryMessenger: messenger)
    sttEvents.setStreamHandler(SttStreamHandler { [weak self] sink in
      self?.sttEventSink = sink
    } onCancel: { [weak self] in
      self?.sttEventSink = nil
    })

    // STT command channel
    let sttChannel = FlutterMethodChannel(name: "dev.learner.stt", binaryMessenger: messenger)
    sttChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(FlutterError(code: "gone", message: nil, details: nil)) }
      switch call.method {
      case "initialize":
        self.sttInitialize(result: result)
      case "startListening":
        let locale = (call.arguments as? [String: Any])?["locale"] as? String ?? "en-US"
        self.sttStartListening(locale: locale, result: result)
      case "stopListening":
        self.sttStop(result: result)
      case "cancelListening":
        self.sttCancel(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }

  private func sttInitialize(result: @escaping FlutterResult) {
    let status = SFSpeechRecognizer.authorizationStatus()
    if status == .authorized {
      result(true)
    } else if status == .notDetermined {
      SFSpeechRecognizer.requestAuthorization { s in
        DispatchQueue.main.async { result(s == .authorized) }
      }
    } else {
      result(false)
    }
  }

  private func sttStartListening(locale: String, result: @escaping FlutterResult) {
    sttCancel(result: { _ in })

    let loc = Locale(identifier: locale)
    recognizer = SFSpeechRecognizer(locale: loc) ?? SFSpeechRecognizer()
    guard let recognizer = recognizer, recognizer.isAvailable else {
      result(FlutterError(code: "unavailable", message: "SFSpeechRecognizer not available", details: nil))
      return
    }

    recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
    guard let req = recognitionRequest else {
      result(FlutterError(code: "req_failed", message: "Could not create request", details: nil))
      return
    }
    req.shouldReportPartialResults = true

    let inputNode = audioEngine.inputNode
    let fmt = inputNode.outputFormat(forBus: 0)
    inputNode.installTap(onBus: 0, bufferSize: 1024, format: fmt) { [weak self] buf, _ in
      self?.recognitionRequest?.append(buf)
    }

    recognitionTask = recognizer.recognitionTask(with: req) { [weak self] res, err in
      guard let self = self else { return }
      if let res = res {
        let transcript = res.bestTranscription.formattedString
        let isFinal = res.isFinal
        DispatchQueue.main.async {
          self.sttEventSink?(["transcript": transcript, "isFinal": isFinal])
        }
        if isFinal { self.sttStop(result: { _ in }) }
      } else if let err = err {
        DispatchQueue.main.async {
          self.sttEventSink?(["error": err.localizedDescription])
        }
        self.sttStop(result: { _ in })
      }
    }

    audioEngine.prepare()
    do {
      try audioEngine.start()
      result(nil)
    } catch {
      sttCancel(result: { _ in })
      result(FlutterError(code: "audio_error", message: error.localizedDescription, details: nil))
    }
  }

  private func sttStop(result: @escaping FlutterResult) {
    recognitionRequest?.endAudio()
    audioEngine.stop()
    audioEngine.inputNode.removeTap(onBus: 0)
    recognitionTask?.finish()
    recognitionRequest = nil
    recognitionTask = nil
    result(nil)
  }

  private func sttCancel(result: @escaping FlutterResult) {
    recognitionRequest?.endAudio()
    audioEngine.stop()
    if audioEngine.inputNode.numberOfInputs > 0 {
      audioEngine.inputNode.removeTap(onBus: 0)
    }
    recognitionTask?.cancel()
    recognitionRequest = nil
    recognitionTask = nil
    result(nil)
  }
}

private class SttStreamHandler: NSObject, FlutterStreamHandler {
  let onListen: (FlutterEventSink?) -> Void
  let onCancel: () -> Void

  init(onListen: @escaping (FlutterEventSink?) -> Void, onCancel: @escaping () -> Void) {
    self.onListen = onListen
    self.onCancel = onCancel
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    onListen(events)
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    onCancel()
    return nil
  }
}
