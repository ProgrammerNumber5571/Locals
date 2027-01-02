import AVKit
import MediaPlayer
import SwiftUI

struct PlayerView: View {
    @Environment(Player.self) private var player
    @Environment(Favorites.self) private var favorites

    @AppStorage("coverStyle") private var coverStyle = CoverStyle.square
    @AppStorage("backdropStyle") private var backdropStyle = BackdropStyle.color
    @AppStorage("likeIcon") private var likeIcon = LikeIcon.heart
    @AppStorage("leftButton") private var left = PlayerButton.lyrics
    @AppStorage("middleButton") private var middle = PlayerButton.output
    @AppStorage("rightButton") private var right = PlayerButton.queue
    @AppStorage("hideVolume") private var hideVolume = false
    @AppStorage("hideQuality") private var hideQuality = false
    @AppStorage("hideHandle") private var hideHandle = false
    @AppStorage("showTotal") private var showTotal = false

    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var showCustomize = false
    @State private var justLiked: Song?
    @State private var adding: Song?

    var body: some View {
        VStack(spacing: 18) {
            cover
            titleRow
            progress
            controls
            if !hideVolume { volume }
            bottomButtons
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
        .padding(.top, 36)
        .padding(.bottom, 12)
        .animation(.spring(duration: 0.4), value: player.current)
        .background { backdrop }
        .presentationDragIndicator(hideHandle ? .hidden : .visible)
        .sheet(isPresented: $showLyrics) { LyricsView() }
        .sheet(isPresented: $showQueue) { QueueView() }
        .sheet(isPresented: $showCustomize) { CustomizeView() }
        .sheet(item: $adding) { AddToPlaylistView(song: $0) }
        .task(id: justLiked) {
            // Подсказка про плейлист исчезает сама
            guard justLiked != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { withAnimation { justLiked = nil } }
        }
    }

    // MARK: COVER

    private var cover: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if coverStyle == .square {
                    AlbumArt(album: player.current?.albumKey) { PlayerCover(image: player.cover) }
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                        .scaleEffect(player.isPlaying ? 1 : 0.86)
                        .animation(.spring(duration: 0.45, bounce: 0.3), value: player.isPlaying)
                }
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if let justLiked {
                    Button { adding = justLiked } label: {
                        Label("Liked. Add to a playlist?", systemImage: "text.badge.plus")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: Capsule())
                    .padding(.bottom, 12)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
    }

    private var backdrop: some View {
        ZStack(alignment: .top) {
            Color.black
            switch backdropStyle {
            case .color:
                LinearGradient(
                    colors: [player.accent.opacity(0.75), player.accent.opacity(0.35), .black],
                    startPoint: .top, endPoint: .bottom
                )
            case .blur:
                if let image = player.cover {
                    Color.clear
                        .overlay { Image(uiImage: image).resizable().scaledToFill().blur(radius: 60) }
                        .overlay(Color.black.opacity(0.45))
                }
            case .black:
                EmptyView()
            }
            if coverStyle == .large {
                // Обложка во всю ширину, снизу растворяется в фоне
                Color.clear
                    .aspectRatio(0.85, contentMode: .fit)
                    .overlay { AlbumArt(album: player.current?.albumKey) { PlayerCover(image: player.cover) } }
                    .clipped()
                    .mask {
                        LinearGradient(
                            stops: [.init(color: .black, location: 0.65), .init(color: .clear, location: 1)],
                            startPoint: .top, endPoint: .bottom
                        )
                    }
            }
        }
        .clipped()
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: player.accent)
    }

    // MARK: TITLE

    private var titleRow: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(player.current?.title ?? "").font(.title2.bold())
                Text(player.current?.artist ?? "").foregroundStyle(.white.opacity(0.75))
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(player.current?.id)
            .transition(.push(from: .trailing))

            if let song = player.current {
                let isLiked = favorites.contains(song)
                Button { like(song) } label: {
                    Image(systemName: isLiked ? "\(likeIcon.rawValue).fill" : likeIcon.rawValue)
                        .font(.title2)
                        .foregroundStyle(isLiked ? likeIcon.color : Color.white)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: isLiked)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Favorite")
                .accessibilityAddTraits(isLiked ? .isSelected : [])

                SongMenu(song: song, customize: { showCustomize = true }) {
                    Image(systemName: "ellipsis")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func like(_ song: Song) {
        withAnimation(.spring(duration: 0.4, bounce: 0.4)) {
            player.like()
            justLiked = favorites.contains(song) ? song : nil
        }
    }

    // MARK: CONTROLS

    private var progress: some View {
        @Bindable var player = player

        return VStack(spacing: 4) {
            Slider(
                value: $player.position,
                in: 0...max(player.duration, 1),
                onEditingChanged: player.seeking
            )
            .tint(.white)
            .accessibilityLabel("Position")

            HStack {
                Text(time(player.position))
                Spacer()
                Text(showTotal ? time(player.duration) : "-" + time(player.duration - player.position))
            }
            .overlay {
                if !hideQuality { Text(player.current?.quality ?? "").font(.caption2) }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.white.opacity(0.7))
        }
    }

    private var controls: some View {
        HStack {
            Spacer()
            control("backward.fill", label: "Previous") { player.previous() }
            Spacer()
            control(player.isPlaying ? "pause.fill" : "play.fill",
                    label: player.isPlaying ? "Pause" : "Play", size: 48) { player.toggle() }
            Spacer()
            control("forward.fill", label: "Next") { player.next() }
            Spacer()
        }
    }

    private func control(
        _ icon: String, label: String, size: CGFloat = 32, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 76, height: 64)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var volume: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
            VolumeSlider().frame(height: 32)
            Image(systemName: "speaker.wave.3.fill")
        }
        .font(.caption)
        .foregroundStyle(.white.opacity(0.7))
    }

    private var bottomButtons: some View {
        HStack {
            Spacer()
            bottom(left)
            Spacer()
            bottom(middle)
            Spacer()
            bottom(right)
            Spacer()
        }
        .font(.title3)
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func bottom(_ button: PlayerButton) -> some View {
        switch button {
        case .lyrics:
            small(button.icon, label: button.title) { showLyrics = true }
        case .queue:
            small(button.icon, label: button.title) { showQueue = true }
        case .output:
            OutputButton().frame(width: 48, height: 44).accessibilityLabel(button.title)
        case .shuffle:
            small(button.icon, label: button.title, isOn: player.shuffle) { player.toggleShuffle() }
        case .repeat:
            small(player.repeatMode == .one ? "repeat.1" : button.icon, label: button.title,
                  isOn: player.repeatMode != .off) { player.changeRepeat() }
                .accessibilityValue(player.repeatMode.rawValue)
        }
    }

    private func small(
        _ icon: String, label: String, isOn: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .foregroundStyle(isOn ? Color.orange : Color.white.opacity(0.85))
                .frame(width: 48, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// Громкость телефона: менять её разрешено только системному ползунку
struct VolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView()
        view.tintColor = .white
        return view
    }

    func updateUIView(_ view: MPVolumeView, context: Context) {}
}

// Выбор колонки или наушников
struct OutputButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = .orange
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

struct QueueView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                HStack(spacing: 12) {
                    mode("shuffle", "Shuffle", value: player.shuffle ? "On" : "Off",
                         isOn: player.shuffle) { player.toggleShuffle() }
                    mode(player.repeatMode == .one ? "repeat.1" : "repeat", "Repeat",
                         value: player.repeatMode.rawValue,
                         isOn: player.repeatMode != .off) { player.changeRepeat() }
                }
                .listRowSeparator(.hidden)

                Section("Up next") {
                    ForEach(player.upNext) { song in
                        Button { player.jump(to: song) } label: {
                            HStack(spacing: 12) {
                                CoverImage(url: player.coverURL(song.file))
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading) {
                                    Text(song.title)
                                    Text(song.artist).font(.subheadline).foregroundStyle(.secondary)
                                }
                                .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { rows in
                        let next = player.upNext
                        rows.map { next[$0] }.forEach(player.removeFromQueue)
                    }
                    .onMove(perform: player.moveUpNext)
                }
            }
            .listStyle(.plain)
            .overlay {
                if player.upNext.isEmpty {
                    ContentUnavailableView("Last song", systemImage: "list.bullet")
                }
            }
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func mode(
        _ icon: String, _ title: String, value: String, isOn: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label("\(title): \(value)", systemImage: icon)
                .font(.subheadline.bold())
                .foregroundStyle(isOn ? Color.orange : Color.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(.quaternary, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
