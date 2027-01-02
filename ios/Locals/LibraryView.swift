import SwiftUI

struct LibraryView: View {
    @Environment(Player.self) private var player
    @Environment(Spotify.self) private var spotify
    let address: String

    @State private var query = ""
    @State private var showPlayer = false

    private var albums: [Album] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return Album.group(player.songs) }
        return Album.group(player.songs.filter {
            "\($0.artist) \($0.album) \($0.title)".localizedStandardContains(text)
        })
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 20) {
                ForEach(albums) { album in
                    NavigationLink {
                        AlbumView(album: album)
                    } label: {
                        AlbumCard(album: album)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
    }

private var results: some View {
        List(albums.flatMap { $0.songs }) { song in
            SongRow(song: song)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if query.isEmpty { grid } else { results }
            }
            .listStyle(.plain)
            .navigationTitle("Locals")
            .toolbar {
                if let profile = spotify.profile {
                    ToolbarItem(placement: .topBarTrailing) {
                        CoverImage(url: profile.images.first?.url)
                            .frame(width: 32, height: 32)
                            .clipShape(Circle())
                    }
                }
            }
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Artist, album or song"
            )
            .refreshable { await player.connect(to: address) }
        }
        .safeAreaInset(edge: .bottom) {
            if player.current != nil {
                MiniPlayer { showPlayer = true }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.4), value: player.current != nil)
        .sheet(isPresented: $showPlayer) {
            PlayerView()
        }
    }
}

struct SongRow: View {
    @Environment(Player.self) private var player
    let song: Song

    private var isCurrent: Bool { player.current == song }

    var body: some View {
        Button {
            player.pick(song)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .foregroundStyle(isCurrent ? Color.orange : Color.primary)
                    Text(song.artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)

                Spacer()

                if isCurrent {
                    Image(systemName: "waveform")
                        .foregroundStyle(.orange)
                        .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct MiniPlayer: View {
    @Environment(Player.self) private var player
    let open: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    PlayerCover(image: player.cover)
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())
                    VStack(alignment: .leading) {
                        Text(player.current?.title ?? "")
                            .font(.headline)
                        Text(player.current?.artist ?? "")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .accessibilityHint("Opens the player")

            Button {
                player.toggle()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
        }
        .buttonStyle(.plain)
        .padding(8)
        .glassEffect(.regular.interactive(), in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }
}

struct CoverImage: View {
    let url: URL?

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            PlayerCover(image: nil)
        }
    }
}

struct PlayerCover: View {
    let image: UIImage?

    var body: some View {
        if let image {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            ZStack {
                Color.gray.opacity(0.3)
                Image(systemName: "music.note").foregroundStyle(.secondary)
            }
        }
    }
}

struct AlbumCard: View {
    @Environment(Player.self) private var player
    let album: Album


    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { CoverImage(url: player.coverURL(album.id)) }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(album.title).font(.headline)
            Text(album.artist).font(.subheadline).foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }
}