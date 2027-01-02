import Foundation

struct Song: Decodable, Identifiable, Equatable {
    let title: String
    let artist: String
    let album: String
    let file: String

    var id: String { file }
}

struct Album: Identifiable {
    let id: String   
    let title: String
    var songs: [Song]
    var artist: String { songs.first?.albumArtist ?? "" }
    let albumArtist: String
    let track: Int?

    static func group(_ songs: [Song]) -> [Album] {
        var albums: [Album] = []
        for song in songs {
            if albums.last?.title == song.album {
                albums[albums.count - 1].songs.append(song)
            } else {
                albums.append(Album(id: song.file, title: song.album, songs: [song]))
            }
        }
        return albums
    }
}
