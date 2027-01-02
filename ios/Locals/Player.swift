import AVFoundation
import MediaPlayer
import SwiftUI

enum RepeatMode: String, CaseIterable {
    case off = "Off"
    case all = "All"
    case album = "Album"
    case one = "Song"
}

@MainActor
@Observable
final class Player {
    private var serverSongs: [Song] = []
    var songs: [Song] { serverSongs + phone.songs }
    private(set) var current: Song?
    private(set) var cover: UIImage?
    private(set) var isPlaying = false
    private(set) var duration: Double = 0
    private(set) var shuffle = false
    private(set) var repeatMode = RepeatMode.off
    private(set) var isLoading = false
    private(set) var problem: String?
    private(set) var isOnline = false
    private(set) var queue: [Song] = []
    private(set) var recent = UserDefaults.standard.stringArray(forKey: "recent") ?? []
    private(set) var accent = Color.gray

    var position: Double = 0
    @ObservationIgnored private var isSeeking = false

    private var coverVersion = 0

    @ObservationIgnored private var server: URL?
    @ObservationIgnored private var source: [String] = []
    @ObservationIgnored private let audio = AVPlayer()
    let favorites = Favorites()
    let downloads = Downloads()
    let phone = PhoneSongs()
    let covers = AnimatedCovers()

    // Последний список песен с сервера: с ним приложение открывается без компьютера
    private static let savedList = URL.applicationSupportDirectory.appending(path: "songs.json")

    init() {
        audio.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 4),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.ended() }
        }

        if let data = try? Data(contentsOf: Self.savedList) {
            serverSongs = (try? Self.decode(data)) ?? []
        }
        setUpLockScreen()
    }

    // MARK: SERVER

    func connect(to address: String) async {
        guard !address.isEmpty else { return }   // музыка может быть только на телефоне
        guard let url = Self.serverURL(address) else {
            problem = "This address doesn't look right."
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            var request = URLRequest(url: url.appending(path: "songs"))
            request.timeoutInterval = 10
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                problem = "The server is too old. Restart it with the new main.rs."
                return
            }
            serverSongs = try Self.decode(data)
            try? FileManager.default.createDirectory(
                at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try? data.write(to: Self.savedList)
            server = url
            isOnline = true
            problem = serverSongs.isEmpty ? "The server has no songs." : nil
            refreshQueue()
        } catch is CancellationError {
            return
        } catch let error as URLError where error.code == .cancelled {
            return
        } catch {
            problem = "Can't reach the server: \(error.localizedDescription)"
            if server == nil || server == url { isOnline = false }
        }
    }

    private static func decode(_ data: Data) throws -> [Song] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode([Song].self, from: data)
    }

    // После правки тегов в очереди лежат старые данные, меняем их на новые
    private func refreshQueue() {
        let fresh = Dictionary(songs.map { ($0.file, $0) }, uniquingKeysWith: { first, _ in first })
        queue = queue.compactMap { fresh[$0.file] }
        if let file = current?.file, let song = fresh[file] {
            current = song
            updateLockScreen()
        }
    }

    // "192.168.1.25" превращаем в "http://192.168.1.25:8080"
    private static func serverURL(_ address: String) -> URL? {
        var text = address.trimmingCharacters(in: .whitespaces)
        if !text.contains("://") { text = "http://" + text }
        guard var parts = URLComponents(string: text), let host = parts.host, !host.isEmpty else {
            return nil
        }
        if parts.port == nil { parts.port = 8080 }
        parts.path = ""
        return parts.url
    }

    func coverURL(_ file: String) -> URL? {
        if phone.songURL(file) != nil { return phone.coverURL(file) }
        guard isOnline, let server else { return downloads.coverURL(file) }
        return server
            .appending(path: "cover")
            .appending(path: file)
            .appending(queryItems: [URLQueryItem(name: "v", value: String(coverVersion))])
    }

    func lyrics(for song: Song) async -> String? {
        var url = downloads.lyricsURL(song.file)
        if phone.contains(song) {
            url = phone.lyricsURL(song.file)
        } else if isOnline, let server {
            url = server.appending(path: "lyrics").appending(path: song.file)
        }
        guard let url, let (data, response) = try? await URLSession.shared.data(from: url) else {
            return nil
        }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    func download(_ songs: [Song]) {
        guard isOnline, let server else { return }
        let new = songs.filter { !phone.contains($0) }
        Task { await downloads.save(new, from: server) }
    }

    // MARK: EDITS

    func save(_ song: Song, title: String, artist: String, album: String, cover: Data?) async throws {
        if phone.contains(song) {
            try phone.edit(song, title: title, artist: artist, album: album, cover: cover)
            moveCover(of: song, to: album)
            refreshQueue()
            if let current { await loadCover(for: current) }
            return
        }
        guard isOnline, let server else { throw SaveError(text: "Not connected to the server.") }

        let boundary = "localsify-" + UUID().uuidString
        var body = Data()
        func add(_ name: String, _ value: Data, extra: String = "") {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\(extra)\r\n\r\n".utf8))
            body.append(value)
            body.append(Data("\r\n".utf8))
        }
        add("file", Data(song.file.utf8))
        add("title", Data(title.utf8))
        add("artist", Data(artist.utf8))
        add("album", Data(album.utf8))
        if let cover { add("cover", cover, extra: "; filename=\"cover.jpg\"") }
        body.append(Data("--\(boundary)--\r\n".utf8))

        var request = URLRequest(url: server.appending(path: "edit"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "x-locals")

        let (answer, response) = try await URLSession.shared.upload(for: request, from: body)
        guard (response as? HTTPURLResponse)?.statusCode == 204 else {
            throw SaveError(text: String(decoding: answer, as: UTF8.self))
        }

        moveCover(of: song, to: album.trimmingCharacters(in: .whitespacesAndNewlines))
        coverVersion += 1
        await connect(to: server.absoluteString)
        reloadCurrent()
        // Обложка сменилась у всего альбома, в том числе у скачанных песен
        for saved in serverSongs where saved.album == album && downloads.contains(saved) {
            await downloads.saveExtras(saved.file, from: server)
        }
    }

    private func moveCover(of song: Song, to album: String) {
        covers.move(from: song.albumKey,
                    to: song.edited(title: song.title, artist: song.artist, album: album).albumKey)
    }

    private func reloadCurrent() {
        guard let current, let url = songURL(current) else { return }
        let place = position
        let wasPlaying = isPlaying
        audio.replaceCurrentItem(with: AVPlayerItem(url: url))
        seek(to: place)
        if wasPlaying { play() }
        Task { await loadCover(for: current) }
    }

    // MARK: QUEUE

    func canPlay(_ song: Song) -> Bool { isOnline || downloads.contains(song) || phone.contains(song) }
    func canEdit(_ song: Song) -> Bool { isOnline || phone.contains(song) }

    func deleteFromPhone(_ song: Song) {
        phone.delete(song)
        refreshQueue()
    }

    private func songURL(_ song: Song) -> URL? {
        if let saved = phone.songURL(song.file) ?? downloads.songURL(song.file) { return saved }
        guard isOnline, let server else { return nil }
        return server.appending(path: "music").appending(path: song.file)
    }

    // Играет список: альбом, плейлист или любимые. Без song начинает с первой песни
    func play(_ list: [Song], from song: Song? = nil, shuffled: Bool? = nil) {
        if let shuffled { shuffle = shuffled }
        let ready = list.filter(canPlay)
        guard let first = song ?? (shuffle ? ready.randomElement() : ready.first),
              canPlay(first)
        else { return }
        source = list.map { $0.file }
        current = first
        buildQueue()
        start(first)
    }

    private func buildQueue() {
        guard let current else { return }
        let known = Dictionary(songs.map { ($0.file, $0) }, uniquingKeysWith: { first, _ in first })
        var list = source.compactMap { known[$0] }.filter(canPlay)
        if repeatMode == .album { list = list.filter { $0.album == current.album } }
        if shuffle { list = [current] + list.filter { $0 != current }.shuffled() }
        queue = list
    }

    // Песни, которые будут играть после этой
    var upNext: [Song] {
        guard let current, let i = queue.firstIndex(of: current) else { return queue }
        return Array(queue[(i + 1)...])
    }

    func playNext(_ song: Song) {
        guard let current else { return play([song]) }
        guard song != current else { return }
        queue.removeAll { $0 == song }
        let i = queue.firstIndex(of: current) ?? -1
        queue.insert(song, at: i + 1)
    }

    func jump(to song: Song) {
        if queue.contains(song) { start(song) }
    }

    func removeFromQueue(_ song: Song) {
        if song != current { queue.removeAll { $0 == song } }
    }

    func moveUpNext(from: IndexSet, to: Int) {
        var next = upNext
        let played = queue.dropLast(next.count)
        next.move(fromOffsets: from, toOffset: to)
        queue = Array(played) + next
    }

    func next() {
        guard let current else { return }
        var i = (queue.firstIndex(of: current) ?? -1) + 1
        if i >= queue.count {
            guard repeatMode != .off else { return }
            i = 0
        }
        if queue.indices.contains(i) { start(queue[i]) }
    }

    func previous() {
        guard let current else { return }
        let i = queue.firstIndex(of: current) ?? 0
        if position > 3 || i == 0 {
            seek(to: 0)
        } else {
            start(queue[i - 1])
        }
    }

    private func ended() {
        if repeatMode == .one {
            seek(to: 0)
            play()
        } else {
            next()
        }
    }

    func toggleShuffle() {
        shuffle.toggle()
        buildQueue()
    }

    func changeRepeat() {
        let modes = RepeatMode.allCases
        let i = modes.firstIndex(of: repeatMode) ?? 0
        repeatMode = modes[(i + 1) % modes.count]
        buildQueue()
    }

    // MARK: PLAYER

    private func start(_ song: Song) {
        guard let url = songURL(song) else {
            problem = "This song isn't downloaded."
            return
        }
        current = song
        position = 0
        duration = 0
        cover = nil

        recent.removeAll { $0 == song.file }
        recent.insert(song.file, at: 0)
        recent = Array(recent.prefix(24))
        UserDefaults.standard.set(recent, forKey: "recent")

        audio.replaceCurrentItem(with: AVPlayerItem(url: url))
        play()
        Task { await loadCover(for: song) }
    }

    func play() {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        audio.play()
        isPlaying = true
        updateLockScreen()
    }

    func pause() {
        audio.pause()
        isPlaying = false
        updateLockScreen()
    }

    func toggle() {
        if isPlaying { pause() } else { play() }
    }

    func like() {
        guard let current else { return }
        favorites.toggle(current)
        updateLockScreen()
    }

    func seeking(_ active: Bool) {
        isSeeking = active
        if !active { seek(to: position) }
    }

    func seek(to seconds: Double) {
        position = seconds
        audio.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        updateLockScreen()
    }

    private func tick(_ seconds: Double) {
        guard current != nil else { return }
        isPlaying = audio.timeControlStatus != .paused
        if !isSeeking && seconds.isFinite { position = seconds }

        let length = audio.currentItem?.duration.seconds ?? 0
        if length.isFinite && length != duration {
            duration = length
            updateLockScreen()
        }
    }

    private func loadCover(for song: Song) async {
        guard let url = coverURL(song.file),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data),
              current?.id == song.id   // за это время могла включиться другая песня
        else { return }
        cover = image
        accent = image.averageColor
        updateLockScreen()
    }

    // MARK: SCREEN BLOCK

    private func setUpLockScreen() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.toggle() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.likeCommand.localizedTitle = "Like"
        center.likeCommand.addTarget { [weak self] _ in
             Task { @MainActor in self?.like() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let seconds = event.positionTime
            Task { @MainActor in self?.seek(to: seconds) }
            return .success
        }
    }

    private func updateLockScreen() {
        guard let current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: current.title,
            MPMediaItemPropertyArtist: current.artist,
            MPMediaItemPropertyAlbumTitle: current.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        MPRemoteCommandCenter.shared().likeCommand.isActive = favorites.contains(current)
        if let cover { info[MPMediaItemPropertyArtwork] = Self.artwork(cover) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    nonisolated private static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}

extension UIImage {
    // Сжимаем картинку до одного пикселя: его цвет и есть средний
    var averageColor: Color {
        guard let cgImage,
              let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return .gray }
        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let pixel = context.data?.assumingMemoryBound(to: UInt8.self) else { return .gray }
        return Color(red: Double(pixel[0]) / 255, green: Double(pixel[1]) / 255, blue: Double(pixel[2]) / 255)
    }

    // Квадрат из середины, не больше 1000x1000
    func square() -> UIImage {
        let side = min(size.width, size.height)
        let result = min(side, 1000)
        let scale = result / side
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let target = CGSize(width: result, height: result)
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(
                x: (result - size.width * scale) / 2,
                y: (result - size.height * scale) / 2,
                width: size.width * scale,
                height: size.height * scale
            ))
        }
    }
}

struct SaveError: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}
