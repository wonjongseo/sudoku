import WidgetKit
import SwiftUI
import AppIntents

struct PuzzleEntry: TimelineEntry {
    let date: Date
    let day: String
    let status: String
    let streak: Int
    let grid: String
    let done: Bool

    static func current() -> PuzzleEntry {
        let snapshot = SurfaceStore.snapshot()
        let day = SurfaceStore.today
        let fresh = snapshot["day"] as? String == day
        return PuzzleEntry(date: Date(), day: day,
            status: fresh ? (snapshot["dailyStatus"] as? String ?? "") : "",
            streak: fresh ? (snapshot["streak"] as? Int ?? 0) : 0,
            grid: SurfaceStore.quiz().grid,
            done: (fresh && snapshot["quizDone"] as? Bool == true) || SurfaceStore.isSolved(day))
    }
}

struct PuzzleProvider: TimelineProvider {
    func placeholder(in context: Context) -> PuzzleEntry { .current() }
    func getSnapshot(in context: Context, completion: @escaping (PuzzleEntry) -> Void) { completion(.current()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PuzzleEntry>) -> Void) {
        completion(Timeline(entries: [.current()], policy: .after(Date().addingTimeInterval(900))))
    }
}

@available(iOSApplicationExtension 17.0, *)
struct AnswerMiniIntent: AppIntent {
    static var title: LocalizedStringResource = "Answer mini Sudoku"
    @Parameter(title: "Day") var day: String
    @Parameter(title: "Answer") var answer: Int
    init() {}
    init(day: String, answer: Int) { self.day = day; self.answer = answer }
    func perform() async throws -> some IntentResult {
        let correct = try SurfaceStore.answer(day: day, answer: answer)
        UserDefaults(suiteName: SurfaceStore.group)?.set(!correct, forKey: "wrong-" + day)
        return .result()
    }
}

struct PuzzleWidgetView: View {
    let entry: PuzzleEntry
    @Environment(\.widgetFamily) var family
    private let daily = URL(string: "daily-sudoku://route/daily")!
    private let resume = URL(string: "daily-sudoku://route/resumeNormal")!
    private let micro = URL(string: "daily-sudoku://route/micro")!
    private var status: String {
        switch entry.status {
        case "completed": return "Daily complete ✓"
        case "playing": return "Daily in progress"
        case "failed": return "Try again"
        default: return "Today's Sudoku"
        }
    }
    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(.fill.tertiary, for: .widget)
        } else {
            content.padding()
        }
    }
    @ViewBuilder private var content: some View {
        if family == .accessoryCircular {
            VStack { Image(systemName: "calendar"); Text("\(entry.streak)").font(.headline) }
                .widgetURL(daily)
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading) { Text(status).font(.headline); Text("Streak \(entry.streak)") }.widgetURL(daily)
        } else if family == .accessoryInline {
            Text("Sudoku · \(entry.streak) days").widgetURL(daily)
        } else {
            VStack(alignment: .leading, spacing: 7) {
                Text("Daily Sudoku").font(.headline)
                Text(status).font(.caption)
                Text("Streak: \(entry.streak)").font(.caption2)
                if family == .systemMedium || family == .systemLarge {
                    HStack {
                        Link("Daily", destination: daily)
                        Link("Resume", destination: resume)
                        Spacer()
                        Link("Mini", destination: micro)
                    }.font(.caption)
                    if entry.done {
                        Text("Mini puzzle complete ✓").font(.caption)
                    } else if entry.grid.count == 16 {
                        HStack {
                            let cells = Array(entry.grid)
                            VStack(spacing: 1) {
                                ForEach(0..<4, id: \.self) { r in
                                    HStack(spacing: 5) {
                                        ForEach(0..<4, id: \.self) { c in
                                            Text(cells[r*4+c] == "0" ? "?" : String(cells[r*4+c]))
                                                .font(.system(.caption2, design: .monospaced))
                                        }
                                    }
                                }
                            }
                            Spacer()
                            if #available(iOSApplicationExtension 17.0, *) {
                                VStack {
                                    HStack(spacing: 3) {
                                        ForEach(1...4, id: \.self) { n in
                                            Button(intent: AnswerMiniIntent(day: entry.day, answer: n)) { Text("\(n)") }
                                                .buttonStyle(.bordered)
                                        }
                                    }
                                    if UserDefaults(suiteName: SurfaceStore.group)?.bool(forKey: "wrong-" + entry.day) == true {
                                        Text("Try again").font(.caption2)
                                    }
                                }
                            } else {
                                Link("Solve", destination: micro)
                            }
                        }
                    }
                }
            }.widgetURL(daily)
        }
    }
}

@main
struct SudokuWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailySudokuWidget", provider: PuzzleProvider()) { entry in
            PuzzleWidgetView(entry: entry)
        }
        .configurationDisplayName("Daily Sudoku")
        .description("Daily challenge, streak and mini puzzle.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
