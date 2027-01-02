import SwiftUI

struct AlbumView: View {
    @Environment(Player.self) private var player
    let album: Album

    var body: some View {
        List {
            header
                .frame(maxWidth: .infinity)
                .listRowSeparator(.hidden)

            ForEach(album.songs) { song in
                HStack(spacing: 12) {
                    Text(song.track.map { "\($0)" } ?? "")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 28)
                    SongRow(song: song)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("\(album.songs.count) songs")
                if let label = album.label { Text(label) }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        VStack(spacing: 8) {
            CoverImage(url: player.coverURL(album.id))
                .frame(width: 240, height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(radius: 20)
            Text(album.title).font(.title.bold())
            Text(album.artist).font(.title3).foregroundStyle(.orange)
            Text(album.details).font(.subheadline).foregroundStyle(.secondary)

            Button {
                if let first = album.songs.first { player.pick(first) }
            } label: {
                Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .padding(.top, 8)
        }
    }
}