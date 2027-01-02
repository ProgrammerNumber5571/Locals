import SwiftUI

// Строка из файла .lrc: "[00:12.50]Hello" или по словам "[00:12.50]<00:12.50>Hello <00:13.10>world"
struct LyricLine: Identifiable {
    struct Word {
        let time: Double?
        let text: String
    }

    let id: Int
    let time: Double?
    let words: [Word]
    var text: String { words.map { $0.text }.joined() }

    static func parse(_ file: String) -> [LyricLine] {
        let stamp = #/\[(\d+):(\d+(?:\.\d+)?)\]/#
        let info = #/^\[[a-zA-Z#]+:.*\]\s*$/#
        let wordStamp = #/<(\d+):(\d+(?:\.\d+)?)>([^<]*)/#

        func seconds(_ minutes: Substring, _ seconds: Substring) -> Double {
            (Double(minutes) ?? 0) * 60 + (Double(seconds) ?? 0)
        }

        var found: [(time: Double?, words: [Word])] = []
        for line in file.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }) {
            if line.firstMatch(of: info) != nil { continue }

            // У припева бывает несколько времён подряд
            var times: [Double] = []
            var rest = line
            while let match = rest.prefixMatch(of: stamp) {
                times.append(seconds(match.1, match.2))
                rest = rest[match.range.upperBound...]
            }

            var words = rest.matches(of: wordStamp).map {
                Word(time: seconds($0.1, $0.2), text: String($0.3))
            }
            if words.isEmpty { words = [Word(time: nil, text: String(rest))] }

            if times.isEmpty {
                found.append((nil, words))
            } else {
                for time in times { found.append((time, words)) }
            }
        }

        if found.contains(where: { $0.time != nil }) {
            found = found.filter { $0.time != nil }.sorted { ($0.time ?? 0) < ($1.time ?? 0) }
        }
        return found.enumerated().map { LyricLine(id: $0.offset, time: $0.element.time, words: $0.element.words) }
    }
}

struct LyricsView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    @State private var lines: [LyricLine] = []
    @State private var isLoading = true

    private var isSynced: Bool { lines.first?.time != nil }
    private var now: Int? { lines.last { ($0.time ?? .infinity) <= player.position }?.id }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: isSynced ? 22 : 8) {
                        ForEach(lines) { line in row(line) }
                    }
                    .padding(24)
                }
                .onChange(of: now) { _, line in
                    withAnimation(.easeInOut(duration: 0.4)) { scroll.scrollTo(line, anchor: .center) }
                }
            }
            .overlay {
                if isLoading {
                    ProgressView()
                } else if lines.isEmpty {
                    ContentUnavailableView(
                        "No lyrics", systemImage: "quote.bubble",
                        description: Text("Put a .lrc file with the same name next to the song on your computer.")
                    )
                }
            }
            .navigationTitle(player.current?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationBackground(.black.mix(with: player.accent, by: 0.3))
        .task(id: player.current?.id) { await load() }
    }

    @ViewBuilder
    private func row(_ line: LyricLine) -> some View {
        if let time = line.time {
            Button { player.seek(to: time) } label: {
                Text(colored(line))
                    .font(.title2.bold())
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .id(line.id)
        } else {
            Text(line.text).font(.body).id(line.id)
        }
    }

    // Играющая строка белая. Если в файле есть время слов, они загораются по одному
    private func colored(_ line: LyricLine) -> AttributedString {
        line.words.reduce(into: AttributedString()) { result, word in
            var part = AttributedString(word.text)
            let isSung = line.id == now && (word.time ?? 0) <= player.position
            part.foregroundColor = .white.opacity(isSung ? 1 : 0.35)
            result += part
        }
    }

    private func load() async {
        lines = []
        isLoading = true
        guard let song = player.current else { return isLoading = false }
        let text = await player.lyrics(for: song)
        guard !Task.isCancelled else { return }
        lines = text.map(LyricLine.parse) ?? []
        if !lines.contains(where: { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }) { lines = [] }
        isLoading = false
    }
}
