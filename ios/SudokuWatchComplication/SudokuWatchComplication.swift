import WidgetKit
import SwiftUI

struct WatchEntry: TimelineEntry {
    let date: Date
    let solved: Bool
}

struct WatchProvider: TimelineProvider {
    private func entry() -> WatchEntry {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd"
        let now = Date()
        let solved = UserDefaults(suiteName: "group.com.dailygrid.dailySudoku")?
            .bool(forKey: "watch-solved-" + fmt.string(from: now)) == true
        return WatchEntry(date: now, solved: solved)
    }
    func placeholder(in context: Context) -> WatchEntry { WatchEntry(date: Date(), solved: false) }
    func getSnapshot(in context: Context, completion: @escaping (WatchEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchEntry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .after(Date().addingTimeInterval(900))))
    }
}

@main
struct SudokuWatchComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SudokuWatchComplication", provider: WatchProvider()) { entry in
            WatchComplicationView(entry: entry)
        }.configurationDisplayName("native_watch_title")
            .description("native_widget_description")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct WatchComplicationView: View {
    let entry: WatchEntry
    @Environment(\.widgetFamily) var family
    var body: some View {
        Group {
            if family == .accessoryCircular {
                ZStack { AccessoryWidgetBackground(); Image(systemName: entry.solved ? "checkmark" : "square.grid.3x3") }
            } else {
                Label { Text(LocalizedStringKey(entry.solved ? "native_watch_done" : "native_watch_title")) } icon: {
                    Image(systemName: entry.solved ? "checkmark.circle" : "square.grid.3x3")
                }
                    .font(.caption2)
            }
        }.widgetURL(URL(string: "daily-sudoku-watch://daily"))
    }
}
