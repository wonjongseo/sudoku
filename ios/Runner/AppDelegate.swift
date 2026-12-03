import Flutter
import UIKit
import WidgetKit
import AppIntents
import WatchConnectivity
import UserNotifications
import AVFoundation
import ActivityKit
import CryptoKit
import StoreKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let watchReceiver = WatchReceiver()
  private var surfaceChannel: FlutterMethodChannel?
  private var backupPicker: BackupPicker?
  private let gameAudio = GameAudio()
  private let nearby = NearbyRooms()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    UNUserNotificationCenter.current().delegate = self
    watchReceiver.onReceive = { [weak self] in
      self?.surfaceChannel?.invokeMethod("actionsReady", arguments: nil)
    }
    if WCSession.isSupported() {
      WCSession.default.delegate = watchReceiver
      WCSession.default.activate()
    }
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(name: "daily_sudoku/surface", binaryMessenger: controller.binaryMessenger)
      surfaceChannel = channel
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "publish":
          guard let snapshot = call.arguments as? [String: Any] else {
            result(FlutterError(code: "invalid", message: "Invalid snapshot", details: nil)); return
          }
          do {
            let previous = SurfaceStore.snapshot()
            try SurfaceStore.publish(snapshot)
            if previous["day"] as? String != snapshot["day"] as? String ||
                previous["dailyStatus"] as? String != snapshot["dailyStatus"] as? String ||
                previous["language"] as? String != snapshot["language"] as? String {
              DailyReminder.refresh()
            }
            if #available(iOS 14.0, *) { WidgetCenter.shared.reloadAllTimelines() }
            if #available(iOS 16.2, *) {
                Task { @MainActor in await SudokuLiveCoordinator.shared.publish(snapshot) }
            }
            result(nil)
          } catch {
            result(FlutterError(code: "surface", message: error.localizedDescription, details: nil))
          }
        case "raceAdvertise":
          guard let port = call.arguments as? Int, (1...65535).contains(port) else { result(false); return }
          self.nearby.advertise(port: port)
          result(true)
        case "raceStopAdvertise":
          self.nearby.stopAdvertising(); result(nil)
        case "raceDiscover":
          self.nearby.discover(result: result)
        case "raceCrypt":
          guard let args = call.arguments as? [String: Any],
                let key = (args["key"] as? FlutterStandardTypedData)?.data, key.count == 32,
                let nonce = (args["nonce"] as? FlutterStandardTypedData)?.data, nonce.count == 12,
                let data = (args["data"] as? FlutterStandardTypedData)?.data, data.count <= 2064,
                let seal = args["seal"] as? Bool else {
            result(FlutterError(code: "crypto", message: "Invalid frame", details: nil)); return
          }
          do {
            let symmetric = SymmetricKey(data: key)
            let iv = try AES.GCM.Nonce(data: nonce)
            if seal {
              let box = try AES.GCM.seal(data, using: symmetric, nonce: iv)
              result(FlutterStandardTypedData(bytes: box.ciphertext + box.tag))
            } else {
              guard data.count >= 16 else {
                result(FlutterError(code: "crypto", message: "Invalid frame", details: nil)); return
              }
              let box = try AES.GCM.SealedBox(nonce: iv, ciphertext: data.dropLast(16), tag: data.suffix(16))
              result(FlutterStandardTypedData(bytes: try AES.GCM.open(box, using: symmetric)))
            }
          } catch {
            result(FlutterError(code: "crypto", message: "Frame authentication failed", details: nil))
          }
        case "bannerEntitlement":
          if #available(iOS 15.0, *) {
            Task { @MainActor in
              let latest = await StoreKit.Transaction.latest(for: "com.dailygrid.sudoku.remove_ads")
              if case .verified(let transaction)? = latest {
                result(transaction.revocationDate == nil && !transaction.isUpgraded ? 1 : 0)
              } else { result(-1) }
            }
          } else { result(-2) }
        case "gameSound":
          guard let event = call.arguments as? String else { result(false); return }
          result(self.gameAudio.play(event))
        case "openSupportEmail":
          guard let raw = call.arguments as? String,
                let url = URL(string: raw), url.scheme == "mailto",
                let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
                parts.path == "visionwill3322@gmail.com" else {
            result(false); return
          }
          DispatchQueue.main.async {
            UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
          }
        case "icloudRead":
          DispatchQueue.global(qos: .utility).async {
            do {
              let items = try CloudBackup.read()
              DispatchQueue.main.async { result(items.map { FlutterStandardTypedData(bytes: $0) }) }
            } catch {
              DispatchQueue.main.async { result(FlutterError(code: "icloud", message: "iCloud backup unavailable", details: nil)) }
            }
          }
        case "icloudWrite":
          guard let bytes = (call.arguments as? FlutterStandardTypedData)?.data,
                bytes.count <= CloudBackup.limit else {
            result(FlutterError(code: "icloud", message: "Invalid backup", details: nil)); return
          }
          DispatchQueue.global(qos: .utility).async {
            do {
              try CloudBackup.write(bytes)
              DispatchQueue.main.async { result(true) }
            } catch {
              DispatchQueue.main.async { result(FlutterError(code: "icloud", message: "iCloud backup unavailable", details: nil)) }
            }
          }
        case "pickBackup":
          DispatchQueue.main.async { [weak self, weak controller] in
            guard let self = self, let controller = controller, self.backupPicker == nil else {
              result(FlutterError(code: "busy", message: "Picker unavailable", details: nil)); return
            }
            let delegate = BackupPicker { [weak self] value in
              self?.backupPicker = nil
              result(value)
            }
            self.backupPicker = delegate
            let picker = UIDocumentPickerViewController(documentTypes: ["public.json", "public.plain-text", "public.data"], in: .import)
            picker.delegate = delegate
            picker.allowsMultipleSelection = false
            var presenter: UIViewController = controller
            while let next = presenter.presentedViewController { presenter = next }
            presenter.present(picker, animated: true)
          }
        case "takeAction":
          result(SurfaceStore.take())
        case "setReminder":
          DailyReminder.configure(call.arguments as? Int) { enabled in
            DispatchQueue.main.async { result(enabled) }
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    if let url = launchOptions?[.url] as? URL { _ = accept(url) }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func accept(_ url: URL) -> Bool {
    guard url.scheme == "daily-sudoku", url.host == "route",
          let route = url.pathComponents.last, SurfaceStore.routes.contains(route) else { return false }
    do {
      try SurfaceStore.enqueue(["route": route])
      surfaceChannel?.invokeMethod("actionsReady", arguments: nil)
      return true
    } catch { return false }
  }

  override func application(_ app: UIApplication, open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    if accept(url) { return true }
    return super.application(app, open: url, options: options)
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    DailyReminder.refresh()
    surfaceChannel?.invokeMethod("actionsReady", arguments: nil)
  }
  override func userNotificationCenter(_ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
    if response.notification.request.identifier.hasPrefix("sudoku-reminder-") {
      try? SurfaceStore.enqueue(["route": "daily"])
      surfaceChannel?.invokeMethod("actionsReady", arguments: nil)
      completionHandler()
    } else {
      super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
    }
  }

}

private final class BackupPicker: NSObject, UIDocumentPickerDelegate {
    let completion: (Any?) -> Void
    init(completion: @escaping (Any?) -> Void) { self.completion = completion }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        completion(nil)
    }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { completion(nil); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                let handle = try FileHandle(forReadingFrom: url)
                defer { handle.closeFile() }
                let data = handle.readData(ofLength: 16 * 1024 * 1024 + 1)
                guard data.count <= 16 * 1024 * 1024 else {
                    throw NSError(domain: "SudokuBackup", code: 1)
                }
                DispatchQueue.main.async { self.completion(FlutterStandardTypedData(bytes: data)) }
            } catch {
                DispatchQueue.main.async {
                    self.completion(FlutterError(code: "backup", message: "Cannot read backup", details: nil))
                }
            }
        }
    }
}

@available(iOS 16.0, *)
struct ResumePuzzleIntent: AppIntent {
    static var title: LocalizedStringResource = "Resume Sudoku"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult {
        try SurfaceStore.enqueue(["route": "resumeNormal"])
        return .result()
    }
}

@available(iOS 16.0, *)
struct SudokuShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: DailyPuzzleIntent(), phrases: ["Today's puzzle in \(.applicationName)"], shortTitle: "Daily puzzle", systemImageName: "calendar")
        AppShortcut(intent: ResumePuzzleIntent(), phrases: ["Resume \(.applicationName)"], shortTitle: "Resume puzzle", systemImageName: "play.circle")
    }
}

final class WatchReceiver: NSObject, WCSessionDelegate {
    var onReceive: (() -> Void)?
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard userInfo["route"] as? String == "microAnswer",
              let day = userInfo["day"] as? String, day.count == 10,
              let answer = userInfo["answer"] as? Int, (1...4).contains(answer) else { return }
        do {
            try SurfaceStore.enqueue(["route": "microAnswer", "day": day, "answer": answer])
            DispatchQueue.main.async { self.onReceive?() }
        } catch { /* Preserve local watch result if phone storage is unavailable. */ }
    }
}

enum DailyReminder {
    static let key = "sudoku-reminder-minutes"
    static let prefix = "sudoku-reminder-"
    static func configure(_ minutes: Int?, completion: @escaping (Bool) -> Void) {
        let center = UNUserNotificationCenter.current()
        guard let minutes = minutes else {
            UserDefaults.standard.removeObject(forKey: key)
            refresh()
            completion(true)
            return
        }
        guard (0..<1440).contains(minutes) else { completion(false); return }
        center.requestAuthorization(options: [.alert, .sound, .badge]) { allowed, _ in
            if allowed {
                UserDefaults.standard.set(minutes, forKey: key)
                refresh()
            }
            completion(allowed)
        }
    }
    static func refresh() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            guard let minutes = UserDefaults.standard.object(forKey: key) as? Int else { return }
            let calendar = Calendar.current
            let now = Date()
            let snapshot = SurfaceStore.snapshot()
            let utcFormatter = DateFormatter()
            utcFormatter.locale = Locale(identifier: "en_US_POSIX")
            utcFormatter.timeZone = TimeZone(secondsFromGMT: 0)
            utcFormatter.dateFormat = "yyyy-MM-dd"
            // Reserve a rolling two-week window, skipping a known completed UTC day.
            for offset in 0..<14 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                      let date = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day),
                      date > now else { continue }
                if snapshot["dailyStatus"] as? String == "completed",
                    snapshot["day"] as? String == utcFormatter.string(from: date) { continue }
                let content = UNMutableNotificationContent()
                content.title = SurfaceStore.localized("native_app_name")
                content.body = SurfaceStore.localized("native_reminder_body")
                content.sound = .default
                let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(identifier: prefix + String(offset), content: content, trigger: trigger)
                center.add(request)
            }
        }
    }
}

private final class GameAudio {
    private var player: AVAudioPlayer?
    private var cache: [String: Data] = [:]
    private let notes: [String: [(Double, Double)]] = [
        "note": [(440, 0.055)], "correct": [(660, 0.08), (880, 0.08)],
        "wrong": [(240, 0.12)], "win": [(523.25, 0.11), (659.25, 0.11), (783.99, 0.20)],
        "lose": [(392, 0.12), (294, 0.20)]
    ]

    func play(_ event: String) -> Bool {
        guard let sequence = notes[event] else { return false }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
            let data = cache[event] ?? wav(sequence)
            cache[event] = data
            player?.stop()
            player = try AVAudioPlayer(data: data)
            return player?.play() == true
        } catch { return false }
    }

    private func wav(_ sequence: [(Double, Double)]) -> Data {
        let rate = 22050
        var samples = Data()
        func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        for (frequency, seconds) in sequence {
            let count = Int(seconds * Double(rate))
            for i in 0..<count {
                let envelope = min(1.0, Double(i) / 100.0, Double(count - i - 1) / 250.0)
                let value = Int16(sin(2.0 * Double.pi * frequency * Double(i) / Double(rate)) * envelope * 3800)
                append(value, to: &samples)
            }
        }
        var data = Data("RIFF".utf8)
        append(UInt32(36 + samples.count), to: &data)
        data.append(Data("WAVEfmt ".utf8))
        append(UInt32(16), to: &data)
        append(UInt16(1), to: &data); append(UInt16(1), to: &data)
        append(UInt32(rate), to: &data); append(UInt32(rate * 2), to: &data)
        append(UInt16(2), to: &data); append(UInt16(16), to: &data)
        data.append(Data("data".utf8)); append(UInt32(samples.count), to: &data)
        data.append(samples)
        return data
    }
}

@available(iOS 16.2, *)
@MainActor
private final class SudokuLiveCoordinator {
    static let shared = SudokuLiveCoordinator()
    private var processing = false
    private var latest: [String: Any]?

    func publish(_ snapshot: [String: Any]) async {
        latest = snapshot
        if processing { return }
        processing = true
        defer { processing = false }
        while let current = latest {
            latest = nil
            await apply(current)
        }
    }

    private func apply(_ snapshot: [String: Any]) async {
        let activities = Activity<SudokuActivityAttributes>.activities
        let session = snapshot["normalSession"] as? String ?? ""
        let total = snapshot["normalTotal"] as? Int ?? 0
        let enabled = snapshot["liveEnabled"] as? Bool == true &&
            snapshot["normal"] as? Bool == true && !session.isEmpty && total > 0 &&
            ActivityAuthorizationInfo().areActivitiesEnabled
        guard enabled else {
            for activity in activities { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let correct = max(0, min(total, snapshot["normalCorrect"] as? Int ?? 0))
        let state = SudokuActivityAttributes.ContentState(correct: correct, total: total)
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(1800))
        for activity in activities where activity.attributes.sessionID != session {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        if let current = activities.first(where: { $0.attributes.sessionID == session }) {
            if current.content.state != state { await current.update(content) }
        } else if UIApplication.shared.applicationState == .active {
            _ = try? Activity.request(attributes: SudokuActivityAttributes(sessionID: session),
                content: content, pushType: nil)
        }
    }
}

private enum CloudBackup {
    static let limit = 16 * 1024 * 1024
    static let folderName = "SudokuSync"
    static func folder() throws -> URL {
        guard let root = FileManager.default.url(forUbiquityContainerIdentifier: "iCloud.com.dailygrid.dailySudoku") else {
            throw NSError(domain: "SudokuCloud", code: 1)
        }
        let folder = root.appendingPathComponent("Documents", isDirectory: true).appendingPathComponent(folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
    // Per-install snapshots, not a last-writer-wins database. Only this
    // install's file is replaced; other devices' backups remain untouched.
    static func filename() -> String {
        let key = "sudoku.cloud.install"
        if let existing = UserDefaults.standard.string(forKey: key), UUID(uuidString: existing) != nil {
            return existing + ".json"
        }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id + ".json"
    }
    static func read() throws -> [Data] {
        let dir = try folder()
        let keys: Set<URLResourceKey> = [.fileSizeKey, .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey, .isRegularFileKey]
        let own = filename()
        let urls = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
        let snapshots = urls.filter { $0.lastPathComponent != own && $0.pathExtension == "json" && UUID(uuidString: $0.deletingPathExtension().lastPathComponent) != nil }
        guard snapshots.count <= 20 else { throw NSError(domain: "SudokuCloud", code: 2) }
        var result: [Data] = [], total = 0
        for url in snapshots {
            let values = try url.resourceValues(forKeys: keys)
            if values.isUbiquitousItem == true && values.ubiquitousItemDownloadingStatus != .current && values.ubiquitousItemDownloadingStatus != .downloaded {
                try FileManager.default.startDownloadingUbiquitousItem(at: url)
                throw NSError(domain: "SudokuCloud", code: 3)
            }
            guard values.isRegularFile == true, (values.fileSize ?? limit + 1) <= limit else {
                throw NSError(domain: "SudokuCloud", code: 4)
            }
            var error: NSError?, inner: Error?, bytes: Data?
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { coordinated in
                do {
                    let handle = try FileHandle(forReadingFrom: coordinated)
                    defer { handle.closeFile() }
                    let data = handle.readData(ofLength: limit + 1)
                    guard data.count <= limit else { throw NSError(domain: "SudokuCloud", code: 4) }
                    bytes = data
                } catch { inner = error }
            }
            if let error = error { throw error }
            if let inner = inner { throw inner }
            guard let data = bytes else { throw NSError(domain: "SudokuCloud", code: 4) }
            total += data.count
            guard total <= 32 * 1024 * 1024 else { throw NSError(domain: "SudokuCloud", code: 5) }
            result.append(data)
        }
        return result
    }
    static func write(_ data: Data) throws {
        guard data.count <= limit else { throw NSError(domain: "SudokuCloud", code: 4) }
        let url = try folder().appendingPathComponent(filename())
        var error: NSError?, inner: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &error) { target in
            do { try data.write(to: target, options: .atomic) } catch { inner = error }
        }
        if let error = error { throw error }
        if let inner = inner { throw inner }
    }
}

private final class NearbyRooms: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    private let type = "_daily-sudoku._tcp."
    private var publisher: NetService?
    private var browser: NetServiceBrowser?
    private var pending: [NetService] = []
    private var found: [[String: Any]] = []
    private var callback: FlutterResult?
    private var token = UUID()

    func advertise(port: Int) {
        stopAdvertising()
        let name = "Sudoku-" + UUID().uuidString.prefix(8)
        let service = NetService(domain: "local.", type: type, name: String(name), port: Int32(port))
        service.publish()
        publisher = service
    }
    func stopAdvertising() { publisher?.stop(); publisher = nil }

    func discover(result: @escaping FlutterResult) {
        guard callback == nil else { result([]); return }
        found = []; pending = []; callback = result
        let browser = NetServiceBrowser()
        browser.delegate = self
        self.browser = browser
        let current = UUID(); token = current
        browser.searchForServices(ofType: type, inDomain: "local.")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self = self, self.token == current else { return }
            self.finish()
        }
    }
    private func finish() {
        let result = callback
        callback = nil
        browser?.stop(); browser = nil
        pending.forEach { $0.stop() }; pending = []
        result?(found)
    }
    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        guard callback != nil, pending.count < 12 else { return }
        pending.append(service); service.delegate = self; service.resolve(withTimeout: 3)
    }
    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String : NSNumber]) { finish() }
    func netServiceDidResolveAddress(_ sender: NetService) {
        guard callback != nil, let host = sender.hostName, (1...65535).contains(sender.port) else { return }
        if !found.contains(where: { $0["host"] as? String == host && $0["port"] as? Int == sender.port }) {
            found.append(["name": sender.name, "host": host, "port": sender.port])
        }
    }
}
