import SwiftUI

struct AlbumView: View {
    @Environment(Player.self) private var player
    @Environment(AnimatedCovers.self) private var covers
    let album: Album

    // После правки тегов показываем новые данные
    private var fresh: Album {
        Album.group(player.songs).first { $0.id == album.id } ?? album
    }

    var body: some View {
        let album = fresh

        List {
            VStack(spacing: 8) {
                AlbumArt(album: album.key) { CoverImage(url: player.coverURL(album.id)) }
                    .frame(width: 240, height: 240)
                    .overlay {
                        if covers.busy.contains(album.key) {
                            ProgressView("Preparing video…").padding().background(.thinMaterial, in: .rect(cornerRadius: 12))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(radius: 20)
                Text(album.title).font(.title.bold())
                Text(album.artist).font(.title3).foregroundStyle(.orange)
                Text(album.details).font(.subheadline).foregroundStyle(.secondary)
                if let problem = covers.problem {
                    Text(problem).font(.footnote).foregroundStyle(.red)
                }
                PlayButtons(songs: album.songs)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .listRowSeparator(.hidden)

            ForEach(album.songs) { song in
                HStack(spacing: 12) {
                    Text(song.track.map { "\($0)" } ?? "")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 28)
                    SongRow(song: song, list: album.songs)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(Song.summary(album.songs))
                if let label = album.label { Text(label) }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { AnimatedCoverMenu(album: album.key) }
            ToolbarItem(placement: .topBarTrailing) { DownloadButton(songs: album.songs) }
        }
    }
}
