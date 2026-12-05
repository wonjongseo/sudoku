import Cocoa
import FlutterMacOS
import UniformTypeIdentifiers

class MainFlutterWindow: NSWindow {
  private var surfaceChannel: FlutterMethodChannel?
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(name: "daily_sudoku/surface", binaryMessenger: flutterViewController.engine.binaryMessenger)
    surfaceChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(nil); return }
      switch call.method {
      case "publish", "takeAction": result(nil)
      case "openSupportEmail":
        guard let raw = call.arguments as? String, let url = URL(string: raw), url.scheme == "mailto",
              URLComponents(url: url, resolvingAgainstBaseURL: false)?.path == "visionwill3322@gmail.com" else { result(false); return }
        result(NSWorkspace.shared.open(url))
      case "gameSound": NSSound.beep(); result(true)
      case "setReminder": result(false)
      case "raceAdvertise", "raceStopAdvertise", "raceDiscover", "raceCrypt":
        result(FlutterMethodNotImplemented)
      case "pickBackup":
        let picker = NSOpenPanel()
        picker.allowsMultipleSelection = false
        picker.canChooseDirectories = false
        picker.allowedFileTypes = ["json", "txt"]
        picker.beginSheetModal(for: self) { response in
          guard response == .OK, let url = picker.url else { result(nil); return }
          let access = url.startAccessingSecurityScopedResource()
          defer { if access { url.stopAccessingSecurityScopedResource() } }
          do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = handle.readData(ofLength: 16 * 1024 * 1024 + 1)
            guard data.count <= 16 * 1024 * 1024 else { throw CocoaError(.fileReadTooLarge) }
            result(FlutterStandardTypedData(bytes: data))
          } catch { result(FlutterError(code: "backup", message: "Backup unavailable", details: nil)) }
        }
      default: result(FlutterMethodNotImplemented)
      }
    }
    super.awakeFromNib()
  }
}
