import SwiftUI

struct LibraryView: View {
    @Environment(Player.self) private var player
    @AppStorage("server") private var address = ""
    @State private var showSettings = false
    @State private var isCreating = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    OfflineNote().padding(.bottom, 8)
                    row("Playlists", "music.note.list") { PlaylistsView() }
                    row("Artists", "music.microphone") { ArtistsView() }
                    row("Liked songs", "heart") { LikedView() }
                    row("On this iPhone", "iphone") { PhoneSongsView() }
                    row("Downloads", "arrow.down.circle") { DownloadsView() }

                    Text("Albums")
                        .font(.title2.bold())
                        .padding(.horizontal, 16)
                        .padding(.top, 28)
                    AlbumGrid(albums: Album.group(player.songs))
                }
                .padding(.vertical, 8)
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New playlist", systemImage: "text.badge.plus") { isCreating = true }
                }
                ProfileButton(isOpen: $showSettings)
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $isCreating) { PlaylistEditor() }
            .refreshable { await player.connect(to: address) }
        }
    }

    private func row<Page: View>(
        _ title: String, _ icon: String, @ViewBuilder page: @escaping () -> Page
    ) -> some View {
        VStack(spacing: 0) {
            NavigationLink(destination: page) {
                HStack(spacing: 16) {
                    Image(systemName: icon).font(.title3).foregroundStyle(.orange).frame(width: 32)
                    Text(title).font(.title3)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Divider().padding(.leading, 48)
        }
        .padding(.horizontal, 16)
    }
}

struct AlbumGrid: View {
    let albums: [Album]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 20) {
            ForEach(albums) { album in
                NavigationLink { AlbumView(album: album) } label: { AlbumCard(album: album) }
                    .buttonStyle(.plain)
            }
        }
        .padding(16)
    }
}

struct ArtistsView: View {
    @Environment(Player.self) private var player

    var body: some View {
        List(Artist.group(player.songs)) { artist in
            NavigationLink { ArtistView(artist: artist) } label: {
                HStack(spacing: 14) {
                    CoverImage(url: artist.albums.first.flatMap { player.coverURL($0.id) })
                        .frame(width: 52, height: 52)
                        .clipShape(Circle())
                    Text(artist.name.isEmpty ? "Unknown artist" : artist.name)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Artists")
    }
}

struct ArtistView: View {
    let artist: Artist

    var body: some View {
        ScrollView {
            PlayButtons(songs: artist.songs).padding(.horizontal, 16)
            AlbumGrid(albums: artist.albums)
        }
        .navigationTitle(artist.name)
    }
}

struct LikedView: View {
    @Environment(Player.self) private var player
    @Environment(Favorites.self) private var favorites

    var body: some View {
        SongList(
            title: "Liked songs",
            songs: player.songs.filter(favorites.contains),
            empty: "Tap the heart in the player to keep a song here.",
            icon: "heart"
        )
    }
}

struct DownloadsView: View {
    @Environment(Player.self) private var player
    @Environment(Downloads.self) private var downloads

    var body: some View {
        SongList(
            title: "Downloads",
            songs: player.songs.filter(downloads.contains),
            empty: "Downloaded songs play without your computer.",
            icon: "arrow.down.circle"
        )
    }
}

struct SongList: View {
    let title: String
    let songs: [Song]
    let empty: String
    let icon: String

    var body: some View {
        List {
            if !songs.isEmpty {
                VStack(spacing: 8) {
                    Text(Song.summary(songs)).font(.subheadline).foregroundStyle(.secondary)
                    PlayButtons(songs: songs)
                }
                .frame(maxWidth: .infinity)
                .listRowSeparator(.hidden)
            }
            ForEach(songs) { song in
                SongRow(song: song, list: songs, showsCover: true)
            }
        }
        .listStyle(.plain)
        .overlay {
            if songs.isEmpty {
                ContentUnavailableView("Nothing here yet", systemImage: icon, description: Text(empty))
            }
        }
        .navigationTitle(title)
        .toolbar {
            if !songs.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { DownloadButton(songs: songs) }
            }
        }
    }
}
