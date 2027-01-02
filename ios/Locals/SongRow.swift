import SwiftUI

struct SongRow: View {
    @Environment(Player.self) private var player
    @Environment(Downloads.self) private var downloads
    let song: Song
    let list: [Song]           // откуда играем: альбом, плейлист, поиск
    var showsCover = false
    var remove: (() -> Void)?

    private var isCurrent: Bool { player.current?.id == song.id }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                player.play(list, from: song)
            } label: {
                HStack(spacing: 12) {
                    if showsCover {
                        CoverImage(url: player.coverURL(song.file))
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title)
                            .foregroundStyle(isCurrent ? Color.orange : Color.primary)
                        Text(song.artist)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)

                    Spacer(minLength: 0)
                    status
                }
                .contentShape(Rectangle())
            }
            .disabled(!player.canPlay(song))
            .opacity(player.canPlay(song) ? 1 : 0.4)

            SongMenu(song: song, remove: remove) {
                Image(systemName: "ellipsis")
                    .frame(width: 32, height: 40)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var status: some View {
        if downloads.active.contains(song.file) {
            ProgressView().controlSize(.small)
        } else if downloads.contains(song) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Downloaded")
        }
        if isCurrent {
            Image(systemName: "waveform")
                .foregroundStyle(.orange)
                .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
        }
    }
}

// Меню «…» одно и то же в списках и в плеере
struct SongMenu<Icon: View>: View {
    @Environment(Player.self) private var player
    @Environment(Favorites.self) private var favorites
    @Environment(Downloads.self) private var downloads
    @Environment(PhoneSongs.self) private var phone

    let song: Song
    var customize: (() -> Void)?
    var remove: (() -> Void)?
    @ViewBuilder let icon: Icon

    @State private var isAdding = false
    @State private var isEditing = false
    @State private var isDeleting = false

    var body: some View {
        Menu {
            if player.current?.id != song.id {
                Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                    player.playNext(song)
                }
            }
            Button(favorites.contains(song) ? "Remove from Liked" : "Like",
                   systemImage: favorites.contains(song) ? "heart.slash" : "heart") {
                if player.current?.id == song.id { player.like() } else { favorites.toggle(song) }
            }
            Button("Add to playlist", systemImage: "text.badge.plus") { isAdding = true }

            if phone.contains(song) {
                Button("Delete from iPhone", systemImage: "trash", role: .destructive) { isDeleting = true }
            } else if downloads.contains(song) {
                Button("Remove download", systemImage: "trash") { downloads.remove([song]) }
            } else {
                Button("Download", systemImage: "arrow.down.circle") { player.download([song]) }
                    .disabled(!player.isOnline)
            }
            Button("Edit song", systemImage: "pencil") { isEditing = true }
                .disabled(!player.canEdit(song))

            if let customize {
                Divider()
                Button("Customize player", systemImage: "slider.horizontal.3", action: customize)
            }
            if let remove {
                Divider()
                Button("Remove from playlist", systemImage: "minus.circle", role: .destructive, action: remove)
            }
        } label: {
            icon
        }
        .accessibilityLabel("More")
        .sheet(isPresented: $isAdding) { AddToPlaylistView(song: song) }
        .sheet(isPresented: $isEditing) { EditView(song: song) }
        .confirmationDialog("Delete this song?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { player.deleteFromPhone(song) }
        } message: {
            Text("The copy in Locals will be deleted. The original in Files stays.")
        }
    }
}

// AsyncImage в прокручиваемых списках иногда отменяет загрузку и больше не пробует,
// поэтому загружаем сами: задача запускается каждый раз, когда обложка появляется на экране
struct CoverImage: View {
    let url: URL?
    @State private var image: UIImage?

    private static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 200
        return cache
    }()

    var body: some View {
        PlayerCover(image: image)
            .task(id: url) { await load() }
    }

    private func load() async {
        guard let url else { return image = nil }
        if let ready = Self.cache.object(forKey: url as NSURL) { return image = ready }
        image = nil

        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let full = UIImage(data: data)
        else { return }
        // Большую картинку уменьшаем, чтобы список не тормозил
        let scale = min(1, 800 / max(full.size.width, full.size.height))
        let size = CGSize(width: full.size.width * scale, height: full.size.height * scale)
        let small = await full.byPreparingThumbnail(ofSize: size) ?? full

        Self.cache.setObject(small, forKey: url as NSURL)
        if !Task.isCancelled { image = small }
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

// Кнопки над списком песен
struct PlayButtons: View {
    @Environment(Player.self) private var player
    let songs: [Song]

    var body: some View {
        HStack(spacing: 12) {
            Button { player.play(songs, shuffled: false) } label: {
                Label("Play", systemImage: "play.fill")
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)

            Button { player.play(songs, shuffled: true) } label: {
                Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
        .disabled(!songs.contains(where: player.canPlay))
        .padding(.top, 8)
    }
}

struct DownloadButton: View {
    @Environment(Player.self) private var player
    @Environment(Downloads.self) private var downloads
    @Environment(PhoneSongs.self) private var phone
    let all: [Song]

    init(songs: [Song]) { all = songs }

    // Песни, добавленные на телефоне, скачивать не нужно
    private var songs: [Song] { all.filter { !phone.contains($0) } }

    var body: some View {
        if songs.isEmpty {
            EmptyView()
        } else if songs.contains(where: { downloads.active.contains($0.file) }) {
            ProgressView()
        } else if songs.allSatisfy(downloads.contains) {
            Button("Remove downloads", systemImage: "checkmark.circle.fill") { downloads.remove(songs) }
        } else {
            Button("Download", systemImage: "arrow.down.circle") { player.download(songs) }
                .disabled(!player.isOnline)
        }
    }
}
