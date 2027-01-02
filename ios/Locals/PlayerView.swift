import SwiftUI

struct PlayerView: View {
    @Environment(Player.self) private var player
    @Environment(Favorites.self) private var favorites

    @State private var editing: Song?

    var body: some View {
        @Bindable var player = player

        VStack(spacing: 20) {
            HStack {
                if let song = player.current {
                    let isLiked = favorites.contains(song)
                    button(isLiked ? "heart.fill" : "heart", label: "Favorite", size: 44) {
                        withAnimation { favorites.toggle(song) }
                    }
                    .foregroundStyle(isLiked ? Color.red : Color.white)
                    .symbolEffect(.bounce, value: isLiked)
                }
                Text(player.current?.album ?? "")
                    .font(.subheadline.bold())
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                button("ellipsis", label: "Edit song", size: 44) {
                    editing = player.current
                }
            }
            .padding(.top, 28)

            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { PlayerCover(image: player.cover) }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                .scaleEffect(player.isPlaying ? 1 : 0.86)
                .animation(.spring(duration: 0.45, bounce: 0.3), value: player.isPlaying)
                .frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 4) {
                Text(player.current?.title ?? "")
                    .font(.title2.bold())
                Text(player.current?.artist ?? "")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.75))
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(player.current?.id)
            .transition(.push(from: .trailing))

            VStack(spacing: 4) {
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
                    Text("-" + time(player.duration - player.position))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white.opacity(0.75))
            }

            controls
                .padding(.bottom, 20)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .animation(.spring(duration: 0.4), value: player.current)
        .background { backdrop }
        .presentationDragIndicator(.visible)
        .sheet(item: $editing) { song in
            EditView(song: song)
        }
    }

    private var backdrop: some View {
        Color.black
            .overlay {
                if let cover = player.cover {
                    Image(uiImage: cover)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 60)
                        .overlay(Color.black.opacity(0.45))
                }
            }
            .clipped()
            .ignoresSafeArea()
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                mode("shuffle", name: player.shuffle ? "On" : "Off",
                     label: "Shuffle", isOn: player.shuffle) {
                    player.toggleShuffle()
                }
                Spacer(minLength: 0)
                button("backward.fill", label: "Previous", size: 56) { player.previous() }
                button(player.isPlaying ? "pause.fill" : "play.fill",
                       label: player.isPlaying ? "Pause" : "Play", size: 76) {
                    player.toggle()
                }
                button("forward.fill", label: "Next", size: 56) { player.next() }
                Spacer(minLength: 0)
                mode(player.repeatMode == .one ? "repeat.1" : "repeat",
                     name: player.repeatMode.rawValue,
                     label: "Repeat", isOn: player.repeatMode != .off) {
                    player.changeRepeat()
                }
            }
        }
    }

    private func button(
        _ icon: String, label: String, size: CGFloat, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(size > 60 ? .title : .title3)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(label)
    }

    private func mode(
        _ icon: String, name: String, label: String, isOn: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.body)
                Text(name).font(.caption2)
            }
            .foregroundStyle(isOn ? Color.orange : Color.white)
            .frame(width: 50, height: 50)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel(label)
        .accessibilityValue(name)
    }

    private func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
