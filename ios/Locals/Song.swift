import Foundation

struct Song: Codable, Identifiable, Equatable {
    let title: String
    let artist: String
    let album: String
    let file: String
    let albumArtist: String
    let track: Int?
    let genre: String?
    let date: String?
    let label: String?
    let duration: Int?      // миллисекунды
    let bitrate: Int?       // кбит/с
    let sampleRate: Int?    // Гц

    var id: String { file }
    var albumKey: String { "\(albumArtist)\n\(album)" }

    func edited(title: String, artist: String, album: String) -> Song {
        Song(title: title, artist: artist, album: album, file: file, albumArtist: albumArtist,
             track: track, genre: genre, date: date, label: label,
             duration: duration, bitrate: bitrate, sampleRate: sampleRate)
    }

    // Например, "MP3 · 320 kbps · 44.1 kHz"
    var quality: String {
        var parts = [(file as NSString).pathExtension.uppercased()]
        if let bitrate { parts.append("\(bitrate) kbps") }
        if let sampleRate {
            parts.append("\((Double(sampleRate) / 1000).formatted(.number.grouping(.never))) kHz")
        }
        return parts.joined(separator: " · ")
    }

    // Например, "25 songs · 58 min"
    static func summary(_ songs: [Song]) -> String {
        let count = songs.count == 1 ? "1 song" : "\(songs.count) songs"
        let minutes = songs.compactMap { $0.duration }.reduce(0, +) / 60_000
        if minutes == 0 { return count }
        if minutes < 60 { return "\(count) · \(minutes) min" }
        return "\(count) · \(minutes / 60) hr \(minutes % 60) min"
    }
}

struct Album: Identifiable {
    let id: String
    let title: String
    var songs: [Song]
    var artist: String { songs.first?.albumArtist ?? "" }
    var label: String? { songs.first?.label }
    var key: String { songs.first?.albumKey ?? id }
    var date: String { songs.first?.date ?? "" }
    var details: String {
        [songs.first?.genre, songs.first?.date].compactMap { $0 }.joined(separator: " · ")
    }

    static func group(_ songs: [Song]) -> [Album] {
        var albums: [Album] = []
        var places: [[String]: Int] = [:]
        for song in songs {
            let key = [song.albumArtist, song.album]
            if let i = places[key] {
                albums[i].songs.append(song)
            } else {
                places[key] = albums.count
                albums.append(Album(id: song.file, title: song.album, songs: [song]))
            }
        }
        return albums
    }
}

struct Artist: Identifiable {
    let name: String
    var albums: [Album]
    var id: String { name }
    var songs: [Song] { albums.flatMap { $0.songs } }

    static func group(_ songs: [Song]) -> [Artist] {
        Dictionary(grouping: Album.group(songs), by: { $0.artist })
            .map { Artist(name: $0.key, albums: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
