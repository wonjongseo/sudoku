import WidgetKit
import SwiftUI
import AppIntents
import ActivityKit

struct PuzzleEntry: TimelineEntry {
    let date: Date
    let day: String
    let language: String
    let status: String
    let streak: Int
    let normalCorrect: Int
    let normalTotal: Int
    let week: [Bool]
    let grid: String
    let done: Bool

    static func current() -> PuzzleEntry {
        let snapshot = SurfaceStore.snapshot()
        let day = SurfaceStore.today
        let fresh = snapshot["day"] as? String == day
        return PuzzleEntry(date: Date(), day: day,
            language: snapshot["language"] as? String ?? "system",
            status: fresh ? (snapshot["dailyStatus"] as? String ?? "") : "",
            streak: fresh ? (snapshot["streak"] as? Int ?? 0) : 0,
            normalCorrect: fresh ? (snapshot["normalCorrect"] as? Int ?? 0) : 0,
            normalTotal: fresh ? (snapshot["normalTotal"] as? Int ?? 0) : 0,
            week: fresh ? (snapshot["weekCompleted"] as? [Bool] ?? []) : [],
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
    private func label(_ key: String) -> String { SurfaceStore.localized(key, language: entry.language) }
    private var status: String {
        switch entry.status {
        case "completed": return label("native_daily_complete")
        case "playing": return label("native_daily_playing")
        case "failed": return label("native_daily_retry")
        default: return label("native_today")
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
            VStack(alignment: .leading) { Text(status).font(.headline); Text(verbatim: "\(label("native_streak")) \(entry.streak)") }.widgetURL(daily)
        } else if family == .accessoryInline {
            Text(verbatim: "\(label("native_streak")) · \(entry.streak)").widgetURL(daily)
        } else {
            VStack(alignment: .leading, spacing: 7) {
                Text(label("native_app_name")).font(.headline)
                Text(status).font(.caption)
                Text(verbatim: "\(label("native_streak")): \(entry.streak)").font(.caption2)
                if entry.normalTotal > 0 && family == .systemLarge {
                    ProgressView(value: Double(max(0, min(entry.normalCorrect, entry.normalTotal))), total: Double(entry.normalTotal))
                    Text("\(entry.normalCorrect)/\(entry.normalTotal)").font(.caption2)
                }
                if family == .systemLarge && entry.week.count == 7 {
                    HStack(spacing: 5) {
                        ForEach(0..<7, id: \.self) { i in
                            Image(systemName: entry.week[i] ? "checkmark.circle.fill" : "circle")
                        }
                    }.font(.caption2)
                }
                if family == .systemMedium || family == .systemLarge {
                    HStack {
                        Link(label("native_daily"), destination: daily)
                        Link(label("native_resume"), destination: resume)
                        Spacer()
                        Link(label("native_mini"), destination: micro)
                    }.font(.caption).lineLimit(2).minimumScaleFactor(0.7)
                    if entry.done {
                        Text(label("native_mini_complete")).font(.caption)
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
                                        Text(label("native_retry")).font(.caption2)
                                    }
                                }
                            } else {
                                Link(label("native_solve"), destination: micro)
                            }
                        }
                    }
                }
            }.widgetURL(daily)
        }
    }
}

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

@available(iOSApplicationExtension 18.0, *)
struct DailyControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "DailySudokuControl") {
            ControlWidgetButton(action: DailyPuzzleIntent()) {
                Label("Daily puzzle", systemImage: "calendar")
            }
        }
        .displayName("Daily puzzle")
        .description("Daily challenge, streak and mini puzzle.")
    }
}

@main
struct SudokuWidgetBundle: WidgetBundle {
    var body: some Widget {
        SudokuWidget()
        if #available(iOSApplicationExtension 16.2, *) { SudokuLiveWidget() }
        if #available(iOSApplicationExtension 18.0, *) {
            DailyControl()
        }
    }
}

@available(iOSApplicationExtension 16.2, *)
struct SudokuLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SudokuActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Image(systemName: "square.grid.3x3.fill").font(.title2)
                VStack(alignment: .leading) {
                    Text("Daily Sudoku").font(.headline)
                    ProgressView(value: Double(context.state.correct), total: Double(max(1, context.state.total)))
                }
                Text("\(context.state.correct)/\(context.state.total)").monospacedDigit()
            }.padding().widgetURL(URL(string: "daily-sudoku://route/resumeNormal"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "square.grid.3x3.fill") }
                DynamicIslandExpandedRegion(.trailing) { Text("\(context.state.correct)/\(context.state.total)") }
                DynamicIslandExpandedRegion(.bottom) {
                    ProgressView(value: Double(context.state.correct), total: Double(max(1, context.state.total)))
                }
            } compactLeading: {
                Image(systemName: "square.grid.3x3")
            } compactTrailing: {
                Text("\(context.state.correct)/\(context.state.total)").font(.caption2)
            } minimal: {
                Image(systemName: "square.grid.3x3")
            }.widgetURL(URL(string: "daily-sudoku://route/resumeNormal"))
        }
    }
}
