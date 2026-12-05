import SwiftUI

/// A self-contained offline trial. No account, ads, payment or server required.
@main
struct SudokuClipApp: App {
    var body: some Scene { WindowGroup { ClipPuzzleView() } }
}

struct ClipPuzzleView: View {
    @State private var day = ""
    @State private var board = [Int](repeating: 0, count: 16)
    @State private var answer = 1
    @State private var hole = 0
    @State private var solved = false
    @State private var wrong = false
    @Environment(\.scenePhase) private var phase

    private func refresh() {
        let seed = Int(floor(Date().timeIntervalSince1970 / 86400))
        let next = String(seed)
        guard day != next else { return }
        day = next
        let offset = (seed % 4 + 4) % 4
        board = (0..<16).map { (($0 / 4) * 2 + ($0 / 4) / 2 + $0 % 4 + offset) % 4 + 1 }
        hole = (seed % 16 + 16) % 16
        answer = board[hole]
        board[hole] = 0
        solved = UserDefaults.standard.string(forKey: "clip.solved.day") == next
        wrong = false
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("native_watch_title").font(.largeTitle)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                    ForEach(0..<16, id: \.self) { index in
                        Text(index == hole ? (solved ? String(answer) : "?") : String(board[index]))
                            .font(.largeTitle.monospacedDigit())
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(index == hole ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.1))
                            .cornerRadius(8)
                    }
                }
                HStack {
                    ForEach(1...4, id: \.self) { value in
                        Button(String(value)) {
                            refresh()
                            wrong = value != answer
                            if !wrong {
                                solved = true
                                UserDefaults.standard.set(day, forKey: "clip.solved.day")
                            }
                        }.buttonStyle(.borderedProminent).disabled(solved)
                    }
                }
                if solved { Text("native_watch_done").accessibilityAddTraits(.updatesFrequently) }
                if wrong { Text("native_retry").foregroundStyle(.red) }
            }.padding().frame(maxWidth: 480)
        }
        .onAppear(perform: refresh)
        .onChange(of: phase) { value in if value == .active { refresh() } }
    }
}
