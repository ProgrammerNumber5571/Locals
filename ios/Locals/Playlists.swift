import SwiftUI

struct Playlist: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var style = 0            // номер готовой обложки
    var hasPhoto = false     // своя обложка вместо готовой
    var files: [String] = []
}

@MainActor
@Observable
final class Playlists {
    private(set) var all: [Playlist] = []
    private(set) var photoVersion = 0

    private static let key = "playlists"
    private let folder = URL.applicationSupportDirectory.appending(path: "Playlists")

    init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([Playlist].self, from: data) {
            all = saved
        }
    }

    // Создаёт плейлист или заменяет старый с тем же id
    func save(_ playlist: Playlist, photo: UIImage? = nil) {
        var playlist = playlist
        if let data = photo?.jpegData(compressionQuality: 0.9),
           (try? data.write(to: photoPlace(playlist))) != nil {
            playlist.hasPhoto = true
            photoVersion += 1
        }
        if let i = all.firstIndex(where: { $0.id == playlist.id }) {
            all[i] = playlist
        } else {
            all.insert(playlist, at: 0)
        }
        remember()
    }

    func delete(_ playlist: Playlist) {
        all.removeAll { $0.id == playlist.id }
        try? FileManager.default.removeItem(at: photoPlace(playlist))
        remember()
    }

    func toggle(_ song: Song, in playlist: Playlist) {
        guard let i = all.firstIndex(where: { $0.id == playlist.id }) else { return }
        if all[i].files.contains(song.file) {
            all[i].files.removeAll { $0 == song.file }
        } else {
            all[i].files.append(song.file)
        }
        remember()
    }

    func photo(_ playlist: Playlist) -> UIImage? {
        _ = photoVersion   // экран обновится, когда обложка сменится
        guard playlist.hasPhoto else { return nil }
        return UIImage(contentsOfFile: photoPlace(playlist).path)
    }

    private func photoPlace(_ playlist: Playlist) -> URL {
        folder.appending(path: "\(playlist.id.uuidString).jpg")
    }

    private func remember() {
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.key)
    }
}
