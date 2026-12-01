import Flutter
import UIKit
import WidgetKit
import AppIntents
import WatchConnectivity

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let watchReceiver = WatchReceiver()
  private var surfaceChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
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
            try SurfaceStore.publish(snapshot)
            if #available(iOS 14.0, *) { WidgetCenter.shared.reloadAllTimelines() }
            result(nil)
          } catch {
            result(FlutterError(code: "surface", message: error.localizedDescription, details: nil))
          }
        case "takeAction":
          result(SurfaceStore.take())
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
    surfaceChannel?.invokeMethod("actionsReady", arguments: nil)
  }
}

@available(iOS 16.0, *)
struct DailyPuzzleIntent: AppIntent {
    static var title: LocalizedStringResource = "Today's Sudoku"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult {
        try SurfaceStore.enqueue(["route": "daily"])
        return .result()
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
