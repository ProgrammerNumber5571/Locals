import SwiftUI

enum AppTab: String {
    case home, library, search
}

struct MainView: View {
    @AppStorage("tab") private var tab = AppTab.home
    @AppStorage("hideStatusBar") private var hideStatusBar = false
    @State private var showPlayer = false

    var body: some View {
        TabView(selection: $tab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) { HomeView() }
            Tab("Library", systemImage: "square.stack.fill", value: AppTab.library) { LibraryView() }
            Tab(value: AppTab.search, role: .search) { SearchView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { MiniPlayer { showPlayer = true } }
        .sheet(isPresented: $showPlayer) { PlayerView() }
        .statusBarHidden(showPlayer && hideStatusBar)
    }
}

struct MiniPlayer: View {
    @Environment(Player.self) private var player
    let open: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 10) {
                    PlayerCover(image: player.cover)
                        .frame(width: 32, height: 32)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(player.current?.title ?? "Not playing")
                            .font(.subheadline.bold())
                        if let artist = player.current?.artist {
                            Text(artist).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("miniPlayer")
            .accessibilityHint("Opens the player")

            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

            Button { player.next() } label: {
                Image(systemName: "forward.fill")
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Next")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .disabled(player.current == nil)
    }
}

// Кнопка профиля в углу: открывает настройки
struct ProfileButton: ToolbarContent {
    @Environment(Spotify.self) private var spotify
    @Binding var isOpen: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button { isOpen = true } label: {
                if let profile = spotify.profile {
                    CoverImage(url: profile.images.first?.url)
                        .frame(width: 32, height: 32)
                        .clipShape(Circle())
                } else {
                    Image(systemName: "person.crop.circle")
                }
            }
            .accessibilityLabel("Settings")
        }
    }
}
