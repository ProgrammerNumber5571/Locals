import SwiftUI

struct HomeView: View {
    @Environment(Player.self) private var player
    @Environment(Playlists.self) private var playlists
    @AppStorage("server") private var address = ""
    @State private var showSettings = false

    private var recent: [Song] {
        player.recent.compactMap { file in player.songs.first { $0.file == file } }
    }

    private var releases: [Album] {
        Album.group(player.songs).sorted { $0.date > $1.date }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    OfflineNote()

                    if !recent.isEmpty {
                        section("Recently Played") { recentRows }
                    }

                    section("New releases") {
                        ForEach(releases) { album in
                            NavigationLink { AlbumView(album: album) } label: {
                                AlbumCard(album: album).frame(width: 176)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if !playlists.all.isEmpty {
                        section("Your playlists") {
                            ForEach(playlists.all) { playlist in
                                NavigationLink { PlaylistView(id: playlist.id) } label: {
                                    PlaylistCard(playlist: playlist).frame(width: 140)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .navigationTitle("Home")
            .toolbar { ProfileButton(isOpen: $showSettings) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .refreshable { await player.connect(to: address) }
        }
    }

    // Столбцы по четыре песни, листаются вбок
    private var recentRows: some View {
        let rows = Array(repeating: GridItem(.fixed(60), spacing: 4), count: min(recent.count, 4))
        return LazyHGrid(rows: rows, spacing: 20) {
            ForEach(recent) { song in
                SongRow(song: song, list: recent, showsCover: true)
                    .containerRelativeFrame(.horizontal) { width, _ in width * 0.86 }
            }
        }
    }

    private func section<Content: View>(
        _ title: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.bold()).padding(.horizontal, 16)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 16) { content() }
                    .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
    }
}

struct OfflineNote: View {
    @Environment(Player.self) private var player
    @AppStorage("server") private var address = ""

    var body: some View {
        if !address.isEmpty && !player.isOnline && !player.isLoading {
            Label("Computer not found. Songs on this iPhone still play.", systemImage: "wifi.slash")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
        }
    }
}
