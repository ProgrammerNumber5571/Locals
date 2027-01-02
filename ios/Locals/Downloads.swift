import CryptoKit
import Foundation

// Песни, сохранённые на телефоне: играют без компьютера
@MainActor
@Observable
final class Downloads {
    private(set) var files: Set<String> = []
    private(set) var active: Set<String> = []
    private(set) var problem: String?

    private static let key = "downloads"
    private let folder = URL.applicationSupportDirectory.appending(path: "Music")

    init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Песни можно скачать снова, поэтому в копию iCloud их не кладём
        var place = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? place.setResourceValues(values)

        let saved = UserDefaults.standard.stringArray(forKey: Self.key) ?? []
        files = Set(saved.filter { FileManager.default.fileExists(atPath: songPlace($0).path) })
    }

    func contains(_ song: Song) -> Bool { files.contains(song.file) }

    func songURL(_ file: String) -> URL? {
        files.contains(file) ? songPlace(file) : nil
    }

    func coverURL(_ file: String) -> URL? { existing(place(file, "cover")) }
    func lyricsURL(_ file: String) -> URL? { existing(place(file, "lrc")) }

    func save(_ songs: [Song], from server: URL) async {
        let new = songs.filter { !files.contains($0.file) && !active.contains($0.file) }
        active.formUnion(new.map { $0.file })
        problem = nil

        for song in new {
            do {
                try await fetch(server.appending(path: "music").appending(path: song.file),
                                to: songPlace(song.file))
                await saveExtras(song.file, from: server)
                files.insert(song.file)
                remember()
            } catch {
                problem = "\(song.title): \(error.localizedDescription)"
            }
            active.remove(song.file)
        }
    }

    // Обложка и текст есть не у всех песен, поэтому ошибки здесь не важны
    func saveExtras(_ file: String, from server: URL) async {
        try? await fetch(server.appending(path: "cover").appending(path: file), to: place(file, "cover"))
        try? await fetch(server.appending(path: "lyrics").appending(path: file), to: place(file, "lrc"))
    }

    func remove(_ songs: [Song]) {
        for song in songs where files.contains(song.file) {
            files.remove(song.file)
            for url in [songPlace(song.file), place(song.file, "cover"), place(song.file, "lrc")] {
                try? FileManager.default.removeItem(at: url)
            }
        }
        remember()
    }

    private func fetch(_ url: URL, to target: URL) async throws {
        let (draft, response) = try await URLSession.shared.download(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw SaveError(text: "The server didn't send the file.")
        }
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: draft, to: target)
    }

    private func remember() {
        UserDefaults.standard.set(Array(files), forKey: Self.key)
    }

    // В названии песни может быть что угодно, поэтому имя файла делаем из хеша
    private func place(_ file: String, _ type: String) -> URL {
        let name = SHA256.hash(data: Data(file.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appending(path: "\(name).\(type)")
    }

    private func songPlace(_ file: String) -> URL {
        place(file, (file as NSString).pathExtension)
    }

    private func existing(_ url: URL) -> URL? {
        FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
