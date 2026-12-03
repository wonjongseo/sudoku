import Foundation
#if os(iOS)
import AppIntents
#endif

enum SurfaceStore {
    static let group = "group.com.dailygrid.dailySudoku"
    static let routes: Set<String> = ["home", "daily", "resumeNormal", "records", "academy", "micro", "import"]
    static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }
    static var today: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
    static func enqueue(_ action: [String: Any]) throws {
        guard let directory = directory else { throw CocoaError(.fileWriteNoPermission) }
        let queue = directory.appendingPathComponent("surface-actions", isDirectory: true)
        try FileManager.default.createDirectory(at: queue, withIntermediateDirectories: true)
        let filename = String(format: "%020.0f", Date().timeIntervalSince1970 * 1000000) + "-" + UUID().uuidString + ".json"
        let data = try JSONSerialization.data(withJSONObject: action)
        guard data.count < 20000 else { throw CocoaError(.fileWriteOutOfSpace) }
        try data.write(to: queue.appendingPathComponent(filename), options: .atomic)
    }
    static func take() -> [String: Any]? {
        guard let queue = directory?.appendingPathComponent("surface-actions", isDirectory: true),
              let files = try? FileManager.default.contentsOfDirectory(at: queue, includingPropertiesForKeys: nil)
            .filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
        else { return nil }
        for url in files {
            let value = (try? Data(contentsOf: url)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            do { try FileManager.default.removeItem(at: url) } catch { continue }
            if let action = value { return action }
        }
        return nil
    }
    static func snapshot() -> [String: Any] {
        guard let url = directory?.appendingPathComponent("surface-snapshot.json"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return json
    }
    /// Widget, share extension and reminders follow the saved app language.
    /// System mode and unsupported values use the extension's device locale.
    static func localized(_ key: String, language: String? = nil) -> String {
        let selected = language ?? (snapshot()["language"] as? String ?? "system")
        let region: String?
        switch selected {
        case "en", "ko", "ja", "es", "fr", "de": region = selected
        case "zh_CN": region = "zh-Hans"
        case "zh_TW": region = "zh-Hant"
        case "pt_BR": region = "pt-BR"
        default: region = nil
        }
        if let region = region,
           let path = Bundle.main.path(forResource: region, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle.localizedString(forKey: key, value: nil, table: nil)
        }
        return Bundle.main.localizedString(forKey: key, value: nil, table: nil)
    }

    static func publish(_ snapshot: [String: Any]) throws {
        guard let url = directory?.appendingPathComponent("surface-snapshot.json") else { throw CocoaError(.fileWriteNoPermission) }
        let data = try JSONSerialization.data(withJSONObject: snapshot)
        try data.write(to: url, options: .atomic)
    }
    static func isSolved(_ day: String) -> Bool {
        UserDefaults(suiteName: group)?.bool(forKey: "micro-" + day) == true
    }
    static func quiz() -> (grid: String, answer: Int) {
        let seed = Int(floor(Date().timeIntervalSince1970 / 86400))
        let offset = ((seed % 4) + 4) % 4
        var board = (0..<16).map { i in ((i / 4) * 2 + (i / 4) / 2 + i % 4 + offset) % 4 + 1 }
        let hole = ((seed % 16) + 16) % 16
        let answer = board[hole]
        board[hole] = 0
        return (board.map(String.init).joined(), answer)
    }
    static func answer(day: String, answer: Int) throws -> Bool {
        guard day == today, quiz().answer == answer else { return false }
        if !isSolved(day) {
            try enqueue(["route": "microAnswer", "day": day, "answer": answer])
            UserDefaults(suiteName: group)?.set(true, forKey: "micro-" + day)
        }
        return true
    }
}

#if os(iOS)
@available(iOS 16.0, *)
struct DailyPuzzleIntent: AppIntent {
    static var title: LocalizedStringResource = "Today's Sudoku"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult {
        try SurfaceStore.enqueue(["route": "daily"])
        return .result()
    }
}

#endif

#if os(iOS) && canImport(ActivityKit)
import ActivityKit
@available(iOS 16.2, *)
struct SudokuActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var correct: Int
        var total: Int
    }
    var sessionID: String
}
#endif
