import AVFoundation
import Cocoa
import FlutterMacOS
import Speech

class MainFlutterWindow: NSWindow {
  private static let preferredSize = NSSize(width: 1280, height: 800)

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

    let channel = FlutterMethodChannel(
      name: "dev.learner.permissions",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    channel.setMethodCallHandler { call, result in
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

    super.awakeFromNib()
  }
}
