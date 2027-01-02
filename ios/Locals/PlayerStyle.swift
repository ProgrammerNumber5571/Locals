import SwiftUI

// Три кнопки внизу плеера: какая где стоит, решает пользователь
enum PlayerButton: String, CaseIterable, Identifiable {
    case lyrics, queue, output, shuffle, `repeat`

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lyrics: "Lyrics"
        case .queue: "Queue"
        case .output: "Audio output"
        case .shuffle: "Shuffle"
        case .repeat: "Repeat"
        }
    }

    var icon: String {
        switch self {
        case .lyrics: "quote.bubble"
        case .queue: "list.bullet"
        case .output: "airplay.audio"
        case .shuffle: "shuffle"
        case .repeat: "repeat"
        }
    }
}

enum CoverStyle: String, CaseIterable, Identifiable {
    case square = "Square"
    case large = "Large"
    var id: String { rawValue }
}

enum BackdropStyle: String, CaseIterable, Identifiable {
    case color = "Cover color"
    case blur = "Blurred cover"
    case black = "Black"
    var id: String { rawValue }
}

enum LikeIcon: String, CaseIterable, Identifiable {
    case heart, star
    var id: String { rawValue }
    var color: Color { self == .heart ? .red : .yellow }
}

struct CustomizeView: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage("coverStyle") private var coverStyle = CoverStyle.square
    @AppStorage("backdropStyle") private var backdropStyle = BackdropStyle.color
    @AppStorage("likeIcon") private var likeIcon = LikeIcon.heart
    @AppStorage("leftButton") private var left = PlayerButton.lyrics
    @AppStorage("middleButton") private var middle = PlayerButton.output
    @AppStorage("rightButton") private var right = PlayerButton.queue
    @AppStorage("hideVolume") private var hideVolume = false
    @AppStorage("hideQuality") private var hideQuality = false
    @AppStorage("hideHandle") private var hideHandle = false
    @AppStorage("hideStatusBar") private var hideStatusBar = false
    @AppStorage("showTotal") private var showTotal = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Look") {
                    Picker("Cover", selection: $coverStyle) {
                        ForEach(CoverStyle.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Background", selection: $backdropStyle) {
                        ForEach(BackdropStyle.allCases) { Text($0.rawValue).tag($0) }
                    }
                }

                Section("Icons") {
                    HStack {
                        Text("Favorite song")
                        Spacer()
                        ForEach(LikeIcon.allCases) { icon in
                            circle("\(icon.rawValue).fill", label: icon.rawValue, isOn: likeIcon == icon) {
                                likeIcon = icon
                            }
                        }
                    }
                    picker("Left button", $left)
                    picker("Middle button", $middle)
                    picker("Right button", $right)
                }

                Section("Extras") {
                    Toggle("Hide volume bar", isOn: $hideVolume)
                    Toggle("Hide sound quality", isOn: $hideQuality)
                    Toggle("Hide player handle", isOn: $hideHandle)
                    Toggle("Hide status bar in player", isOn: $hideStatusBar)
                    Toggle("Show total duration", isOn: $showTotal)
                }

                Button("Reset", role: .destructive, action: reset)
            }
            .navigationTitle("Customize player")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func picker(_ title: String, _ choice: Binding<PlayerButton>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                Spacer()
                Text(choice.wrappedValue.title).foregroundStyle(.secondary)
            }
            HStack {
                ForEach(PlayerButton.allCases) { item in
                    circle(item.icon, label: "\(title): \(item.title)", isOn: choice.wrappedValue == item) {
                        choice.wrappedValue = item
                    }
                    if item != PlayerButton.allCases.last { Spacer(minLength: 0) }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func circle(
        _ icon: String, label: String, isOn: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .foregroundStyle(isOn ? Color.black : Color.white)
                .frame(width: 46, height: 46)
                .background(isOn ? Color.white : Color.white.opacity(0.15), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func reset() {
        coverStyle = .square
        backdropStyle = .color
        likeIcon = .heart
        left = .lyrics
        middle = .output
        right = .queue
        hideVolume = false
        hideQuality = false
        hideHandle = false
        hideStatusBar = false
        showTotal = false
    }
}
