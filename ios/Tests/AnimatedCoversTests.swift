import AVFoundation
import XCTest
@testable import Locals

@MainActor
final class AnimatedCoversTests: XCTestCase {
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try FileManager.default.removeItem(at: folder)
    }

    // Секунда видео со звуком: проверяем, что звук пропадёт
    private func videoWithSound() async throws -> URL {
        let silent = folder.appending(path: "silent.mov")
        let writer = try AVAssetWriter(outputURL: silent, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 240,
        ])
        let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for i in 0..<30 {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 320, 240, kCVPixelFormatType_32BGRA, nil, &buffer)
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            frames.append(try XCTUnwrap(buffer), withPresentationTime: CMTime(value: Int64(i), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()

        let sound = folder.appending(path: "sound.caf")
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
        let pcm = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100))
        pcm.frameLength = 44100
        try AVAudioFile(forWriting: sound, settings: format.settings).write(from: pcm)

        let both = AVMutableComposition()
        for (url, type) in [(silent, AVMediaType.video), (sound, .audio)] {
            let asset = AVURLAsset(url: url)
            let loaded = try await asset.loadTracks(withMediaType: type)
            let source = try XCTUnwrap(loaded.first)
            let track = try XCTUnwrap(both.addMutableTrack(withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid))
            try track.insertTimeRange(try await source.load(.timeRange), of: source, at: .zero)
        }
        let result = folder.appending(path: "both.mov")
        let export = try XCTUnwrap(AVAssetExportSession(asset: both, presetName: AVAssetExportPresetHighestQuality))
        try await export.export(to: result, as: .mov)
        let tracks = try await AVURLAsset(url: result).loadTracks(withMediaType: .audio)
        XCTAssertEqual(tracks.count, 1)
        return result
    }

    func testSoundIsRemovedAndCoverIsKept() async throws {
        let place = folder.appending(path: "covers")
        let covers = AnimatedCovers(folder: place)
        await covers.add(try await videoWithSound(), to: "A\nFirst")
        XCTAssertNil(covers.problem)

        let url = try XCTUnwrap(AnimatedCovers(folder: place).url("A\nFirst"))
        let asset = AVURLAsset(url: url)
        let (sound, video) = (try await asset.loadTracks(withMediaType: .audio), try await asset.loadTracks(withMediaType: .video))
        XCTAssertEqual(sound.count, 0)
        XCTAssertEqual(video.count, 1)

        covers.move(from: "A\nFirst", to: "A\nSecond")
        XCTAssertNil(covers.url("A\nFirst"))
        XCTAssertEqual(AnimatedCovers(folder: place).url("A\nSecond"), url)

        covers.remove("A\nSecond")
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testBadVideoKeepsOldCover() async throws {
        let covers = AnimatedCovers(folder: folder.appending(path: "covers"))
        await covers.add(try await videoWithSound(), to: "A\nFirst")
        let old = covers.url("A\nFirst")

        let bad = folder.appending(path: "bad.mov")
        try Data("not a video".utf8).write(to: bad)
        await covers.add(bad, to: "A\nFirst")
        XCTAssertNotNil(covers.problem)
        XCTAssertEqual(covers.url("A\nFirst"), old)
    }
}
