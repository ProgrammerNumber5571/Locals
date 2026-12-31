import Foundation

// Песня в том виде, в котором её присылает сервер на Rust (/songs)
struct Song: Decodable, Identifiable, Equatable {
    let title: String
    let artist: String
    let album: String
    let file: String

    var id: String { file }
}

struct Album: Identifiable {
    let id: String   // файл первой песни
    let title: String
    var songs: [Song]

    // Сервер уже прислал песни по порядку, остаётся разделить их на альбомы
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
