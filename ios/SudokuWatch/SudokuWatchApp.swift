import SwiftUI
import WatchConnectivity
import WidgetKit

final class WatchQuiz: NSObject, ObservableObject, WCSessionDelegate {
    @Published var day = ""
    @Published var board: [Int] = []
    @Published var solved = false
    @Published var wrong = false
    private var answer = 0
    private let defaults = UserDefaults.standard

    override init() {
        super.init()
        refresh()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func refresh() {
        let now = Date()
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd"
        let next = fmt.string(from: now)
        guard day != next else { return }
        day = next
        let seed = Int(floor(now.timeIntervalSince1970 / 86400))
        let offset = ((seed % 4) + 4) % 4
        board = (0..<16).map { i in ((i / 4) * 2 + (i / 4) / 2 + i % 4 + offset) % 4 + 1 }
        let hole = ((seed % 16) + 16) % 16
        answer = board[hole]
        board[hole] = 0
        solved = defaults.bool(forKey: "solved-" + day)
        UserDefaults(suiteName: "group.com.dailygrid.dailySudoku")?.set(solved, forKey: "watch-solved-" + day)
        wrong = false
    }

    func choose(_ n: Int) {
        refresh()
        guard !solved else { return }
        if n != answer { wrong = true; return }
        wrong = false
        solved = true
        defaults.set(true, forKey: "solved-" + day)
        UserDefaults(suiteName: "group.com.dailygrid.dailySudoku")?.set(true, forKey: "watch-solved-" + day)
        WidgetCenter.shared.reloadAllTimelines()
        var pending = defaults.dictionary(forKey: "unsent") as? [String: Int] ?? [:]
        pending[day] = answer
        defaults.set(pending, forKey: "unsent")
        flush()
    }

    func value(_ i: Int) -> String { board[i] == 0 ? (solved ? String(answer) : "?") : String(board[i]) }

    func flush() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isCompanionAppInstalled else { return }
        let pending = defaults.dictionary(forKey: "unsent") as? [String: Int] ?? [:]
        for (day, answer) in pending {
            WCSession.default.transferUserInfo(["route": "microAnswer", "day": day, "answer": answer])
        }
        defaults.removeObject(forKey: "unsent")
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async { self.flush() }
    }

    func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: Error?) {
        guard error != nil,
              let day = userInfoTransfer.userInfo["day"] as? String,
              let answer = userInfoTransfer.userInfo["answer"] as? Int else { return }
        DispatchQueue.main.async {
            var pending = self.defaults.dictionary(forKey: "unsent") as? [String: Int] ?? [:]
            pending[day] = answer
            self.defaults.set(pending, forKey: "unsent")
        }
    }
}

@main
struct SudokuWatchApp: App {
    @StateObject private var quiz = WatchQuiz()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            ScrollView {
                VStack(spacing: 3) {
                    Text("native_watch_title").font(.headline)
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(0..<4, id: \.self) { col in
                                Text(quiz.value(row * 4 + col))
                                    .frame(maxWidth: .infinity)
                                    .foregroundColor(quiz.board[row * 4 + col] == 0 ? .mint : .primary)
                            }
                        }
                    }
                    HStack(spacing: 2) {
                        ForEach(1...4, id: \.self) { n in
                            Button("\(n)") { quiz.choose(n) }
                                .disabled(quiz.solved)
                        }
                    }
                    Text(quiz.solved ? NSLocalizedString("native_watch_done", comment: "") : quiz.wrong ? NSLocalizedString("native_retry", comment: "") : quiz.day)
                        .font(.caption2)
                }
            }
            .onAppear { quiz.refresh(); quiz.flush() }
            .onChange(of: phase) { value in
                if value == .active { quiz.refresh(); quiz.flush() }
            }
        }
    }
}
