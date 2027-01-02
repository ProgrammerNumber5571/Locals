import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// Видео вместо обложки альбома. Хранится в приложении и всегда без звука
@MainActor
@Observable
final class AnimatedCovers {
    private var files: [String: String] = [:]      // альбом -> имя файла
    private(set) var busy: Set<String> = []
    private(set) var problem: String?

    private let folder: URL
    private var list: URL { folder.appending(path: "list.json") }

    init(folder: URL = .applicationSupportDirectory.appending(path: "AnimatedCovers")) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: list),
           let saved = try? JSONDecoder().decode([String: String].self, from: data) {
            files = saved
        }
    }

    func url(_ album: String) -> URL? {
        files[album].map { folder.appending(path: $0) }
    }

    func add(_ video: URL, to album: String) async {
        guard !busy.contains(album) else { return }
        busy.insert(album)
        problem = nil
        defer { busy.remove(album) }

        let name = "\(UUID().uuidString).mp4"
        let place = folder.appending(path: name)
        do {
            try await Self.convert(video, to: place)
            remove(album)
            files[album] = name
            remember()
        } catch {
            try? FileManager.default.removeItem(at: place)
            problem = "Can't use this video: \(error.localizedDescription)"
        }
    }

    func remove(_ album: String) {
        guard let name = files.removeValue(forKey: album) else { return }
        try? FileManager.default.removeItem(at: folder.appending(path: name))
        remember()
    }

    // Альбом переименовали: видео остаётся с ним
    func move(from old: String, to new: String) {
        guard old != new, let name = files.removeValue(forKey: old) else { return }
        remove(new)
        files[new] = name
        remember()
    }

    func fail(_ text: String) { problem = text }

    private func remember() {
        try? JSONEncoder().encode(files).write(to: list, options: .atomic)
    }

    // Берём только картинку, без звуковой дорожки, и уменьшаем до 720p:
    // так видео занимает меньше места и не мешает музыке
    nonisolated private static func convert(_ video: URL, to place: URL) async throws {
        let copy = FileManager.default.temporaryDirectory
            .appending(path: "\(UUID().uuidString).\(video.pathExtension)")
        defer { try? FileManager.default.removeItem(at: copy) }
        try await PhoneSongs.copy(video, to: copy)

        let asset = AVURLAsset(url: copy)
        guard let source = try await asset.loadTracks(withMediaType: .video).first else {
            throw SaveError(text: "iPhone can't read this format.")
        }
        let (range, transform) = try await source.load(.timeRange, .preferredTransform)

        let silent = AVMutableComposition()
        guard let track = silent.addMutableTrack(
            withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw SaveError(text: "iPhone can't convert this video.") }
        try track.insertTimeRange(range, of: source, at: .zero)
        track.preferredTransform = transform

        guard let export = AVAssetExportSession(
            asset: silent, presetName: AVAssetExportPreset1280x720)
        else { throw SaveError(text: "iPhone can't convert this video.") }
        try await export.export(to: place, as: .mp4)
    }
}

// Видео из галереи приходит временным файлом, его нужно сразу скопировать
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let copy = FileManager.default.temporaryDirectory
                .appending(path: "\(UUID().uuidString)-\(received.file.lastPathComponent)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(url: copy)
        }
    }
}

// Обычная обложка, а поверх неё видео, если оно есть
struct AlbumArt<Still: View>: View {
    @Environment(AnimatedCovers.self) private var covers
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    let album: String?
    @ViewBuilder let still: Still

    var body: some View {
        still.overlay {
            if let album, let url = covers.url(album), !reduceMotion {
                LoopingVideo(url: url, isPlaying: phase == .active)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

struct LoopingVideo: UIViewRepresentable {
    let url: URL
    let isPlaying: Bool

    func makeUIView(context: Context) -> VideoView { VideoView() }

    func updateUIView(_ view: VideoView, context: Context) {
        view.show(url)
        if isPlaying { view.player.play() } else { view.player.pause() }
    }

    static func dismantleUIView(_ view: VideoView, coordinator: ()) {
        view.player.pause()
    }

    final class VideoView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }

        let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?
        private var url: URL?

        override init(frame: CGRect) {
            super.init(frame: frame)
            clipsToBounds = true
            player.isMuted = true
            player.allowsExternalPlayback = false      // иначе AirPlay заберёт видео вместо музыки
            player.preventsDisplaySleepDuringVideoPlayback = false
            player.audiovisualBackgroundPlaybackPolicy = .pauses
            if let layer = layer as? AVPlayerLayer {
                layer.player = player
                layer.videoGravity = .resizeAspectFill
            }
        }

        required init?(coder: NSCoder) { nil }

        func show(_ new: URL) {
            guard new != url else { return }
            url = new
            looper?.disableLooping()
            player.removeAllItems()
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: new))
        }
    }
}

// Меню на странице альбома
struct AnimatedCoverMenu: View {
    @Environment(AnimatedCovers.self) private var covers
    let album: String

    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var picked: PhotosPickerItem?

    var body: some View {
        Menu("Animated cover", systemImage: "sparkles.rectangle.stack") {
            Section("Animated cover") {
                Button("Choose from Photos", systemImage: "photo.on.rectangle") { showPhotos = true }
                Button("Choose from Files", systemImage: "folder") { showFiles = true }
                if covers.url(album) != nil {
                    Button("Remove", systemImage: "trash", role: .destructive) { covers.remove(album) }
                }
            }
        }
        .disabled(covers.busy.contains(album))
        .photosPicker(isPresented: $showPhotos, selection: $picked, matching: .videos)
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.movie, .video]) { result in
            if case .success(let url) = result { Task { await covers.add(url, to: album) } }
        }
        .onChange(of: picked) {
            guard let item = picked else { return }
            picked = nil
            Task {
                guard let movie = try? await item.loadTransferable(type: PickedMovie.self) else {
                    covers.fail("Can't open this video.")
                    return
                }
                await covers.add(movie.url, to: album)
                try? FileManager.default.removeItem(at: movie.url)
            }
        }
    }
}
