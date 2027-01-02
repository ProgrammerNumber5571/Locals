import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

// Песни, добавленные прямо на телефоне: компьютер для них не нужен
@MainActor
@Observable
final class PhoneSongs {
    private struct Item: Codable {
        var song: Song
        var cover: String?      // имя файла с обложкой
    }

    private var items: [Item] = []
    private(set) var isAdding = false
    private(set) var problem: String?

    private let folder: URL
    private var list: URL { folder.appending(path: "list.json") }

    var songs: [Song] { items.map { $0.song } }

    init(folder: URL = .applicationSupportDirectory.appending(path: "PhoneSongs")) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: list),
           let saved = try? JSONDecoder().decode([Item].self, from: data) {
            items = saved
        }
    }

    func contains(_ song: Song) -> Bool { songURL(song.file) != nil }

    func songURL(_ file: String) -> URL? {
        items.contains { $0.song.file == file } ? folder.appending(path: file) : nil
    }

    func coverURL(_ file: String) -> URL? {
        items.first { $0.song.file == file }?.cover.map { folder.appending(path: $0) }
    }

    func lyricsURL(_ file: String) -> URL? {
        let url = folder.appending(path: file + ".lrc")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // MARK: ADD

    func add(_ urls: [URL]) async {
        isAdding = true
        problem = nil
        var failed: [String] = []
        defer {
            isAdding = false
            if !failed.isEmpty { problem = "Not added: " + failed.joined(separator: ", ") }
        }

        for url in urls {
            let type = url.pathExtension.isEmpty ? "mp3" : url.pathExtension
            let file = "\(UUID().uuidString).\(type)"
            let place = folder.appending(path: file)
            do {
                try await Self.copy(url, to: place)
                let tags = try await Tags.read(place)
                let song = tags.song(file: file, name: url.deletingPathExtension().lastPathComponent)

                let isDouble = songs.contains {
                    $0.title == song.title && $0.artist == song.artist
                        && $0.album == song.album && $0.duration == song.duration
                }
                if isDouble {
                    try? FileManager.default.removeItem(at: place)
                    continue
                }
                if let lyrics = tags.lyrics {
                    try? Data(lyrics.utf8).write(to: folder.appending(path: file + ".lrc"))
                }
                items.append(Item(song: song, cover: saveCover(tags.cover)))
                try remember()
            } catch {
                items.removeAll { $0.song.file == file }
                try? FileManager.default.removeItem(at: place)
                failed.append(url.lastPathComponent)
            }
        }
    }

    // Файл может лежать в iCloud: координатор сначала скачает его.
    // Копируем не в главном потоке, чтобы экран не замирал
    nonisolated private static func copy(_ url: URL, to place: URL) async throws {
        try await Task.detached {
            let isOpen = url.startAccessingSecurityScopedResource()
            defer { if isOpen { url.stopAccessingSecurityScopedResource() } }

            var waiting: NSError?
            var copying: Error?
            NSFileCoordinator().coordinate(readingItemAt: url, error: &waiting) { ready in
                do { try FileManager.default.copyItem(at: ready, to: place) } catch { copying = error }
            }
            if let error = waiting ?? copying { throw error }
        }.value
    }

    // MARK: EDIT

    // Альбом и обложка меняются у всего альбома, как и на компьютере
    func edit(_ song: Song, title: String, artist: String, album: String, cover: Data?) throws {
        for i in items.indices {
            let old = items[i].song
            guard old.album == song.album, old.albumArtist == song.albumArtist else { continue }
            let isThis = old.file == song.file
            items[i].song = old.edited(
                title: isThis ? title : old.title, artist: isThis ? artist : old.artist, album: album)
            if let cover, let name = saveCover(cover) {
                removeFile(items[i].cover)
                items[i].cover = name
            }
        }
        try remember()
    }

    func delete(_ song: Song) {
        guard let i = items.firstIndex(where: { $0.song.file == song.file }) else { return }
        let item = items.remove(at: i)
        do { try remember() } catch { problem = error.localizedDescription }
        [item.song.file, item.song.file + ".lrc", item.cover].forEach(removeFile)
    }

    // Каждая обложка получает новое имя, иначе экран покажет старую картинку
    private func saveCover(_ data: Data?) -> String? {
        guard let data else { return nil }
        let name = "\(UUID().uuidString).cover"
        return (try? data.write(to: folder.appending(path: name))) == nil ? nil : name
    }

    private func removeFile(_ name: String?) {
        if let name { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
    }

    private func remember() throws {
        try JSONEncoder().encode(items).write(to: list, options: .atomic)
    }
}

// Теги из mp3 (ID3) и m4a (iTunes)
struct Tags {
    var title, artist, album, albumArtist, genre, date, label, lyrics: String?
    var track: Int?
    var duration = 0
    var bitrate: Int?
    var sampleRate: Int?
    var cover: Data?

    static func read(_ url: URL) async throws -> Tags {
        let asset = AVURLAsset(url: url)
        let (isPlayable, length, all, common) = try await asset.load(
            .isPlayable, .duration, .metadata, .commonMetadata)
        guard isPlayable else { throw SaveError(text: "This file can't be played.") }
        let items = common + all

        func text(_ names: AVMetadataIdentifier...) async -> String? {
            for name in names {
                for item in AVMetadataItem.metadataItems(from: items, filteredByIdentifier: name) {
                    let value = try? await item.load(.stringValue)
                    if let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                        return value
                    }
                }
            }
            return nil
        }

        var tags = Tags()
        tags.duration = length.seconds.isFinite ? Int(length.seconds * 1000) : 0
        tags.title = await text(.commonIdentifierTitle)
        tags.artist = await text(.commonIdentifierArtist)
        tags.album = await text(.commonIdentifierAlbumName)
        tags.albumArtist = await text(.id3MetadataBand, .iTunesMetadataAlbumArtist)
        tags.genre = await text(.id3MetadataContentType, .iTunesMetadataUserGenre)
        tags.label = await text(.id3MetadataPublisher)
        tags.lyrics = await text(.id3MetadataUnsynchronizedLyric, .iTunesMetadataLyrics)
        tags.date = await text(.id3MetadataRecordingTime, .id3MetadataYear, .iTunesMetadataReleaseDate)
            .map { String($0.prefix(4)) }

        // В mp3 номер записан текстом "3/12", в m4a четвёртым байтом
        if let number = await text(.id3MetadataTrackNumber) {
            tags.track = Int(number.prefix { $0.isNumber })
        } else if let item = AVMetadataItem.metadataItems(
            from: items, filteredByIdentifier: .iTunesMetadataTrackNumber).first,
            let data = try? await item.load(.dataValue), data.count >= 4 {
            tags.track = Int([UInt8](data)[3])
        }

        if let item = AVMetadataItem.metadataItems(
            from: items, filteredByIdentifier: .commonIdentifierArtwork).first {
            tags.cover = try? await item.load(.dataValue)
        }

        if let sound = try? await asset.loadTracks(withMediaType: .audio).first,
           let (rate, scale) = try? await sound.load(.estimatedDataRate, .naturalTimeScale) {
            if rate > 0 { tags.bitrate = Int((rate / 1000).rounded()) }
            tags.sampleRate = Int(scale)
        }
        return tags
    }

    func song(file: String, name: String) -> Song {
        let artist = self.artist ?? albumArtist ?? "Unknown artist"
        return Song(
            title: title ?? name, artist: artist, album: album ?? "Unknown album", file: file,
            albumArtist: albumArtist ?? artist, track: track, genre: genre, date: date, label: label,
            duration: duration, bitrate: bitrate, sampleRate: sampleRate)
    }
}

// Кнопка, которая открывает «Файлы»
struct AddSongsButton: View {
    @Environment(PhoneSongs.self) private var phone
    @State private var isPicking = false

    var body: some View {
        Button(phone.isAdding ? "Adding…" : "Add songs", systemImage: "plus") { isPicking = true }
            .disabled(phone.isAdding)
            .fileImporter(
                isPresented: $isPicking, allowedContentTypes: [.audio], allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result { Task { await phone.add(urls) } }
            }
    }
}

struct PhoneSongsView: View {
    @Environment(PhoneSongs.self) private var phone

    var body: some View {
        SongList(
            title: "On this iPhone",
            songs: phone.songs,
            empty: "Tap + and choose songs from the Files app.",
            icon: "iphone"
        )
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { AddSongsButton() }
        }
        .safeAreaInset(edge: .top) {
            if let problem = phone.problem {
                Text(problem).font(.footnote).foregroundStyle(.red).padding(.horizontal, 16)
            }
        }
    }
}
