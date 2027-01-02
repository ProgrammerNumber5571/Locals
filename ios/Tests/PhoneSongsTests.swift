import XCTest
@testable import Locals

@MainActor
final class PhoneSongsTests: XCTestCase {
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try FileManager.default.removeItem(at: folder)
    }

    // Настоящий mp3: теги ID3 и пять секунд тишины
    private func mp3(_ name: String, tags: [(String, Data)]) throws -> URL {
        func size(_ n: Int, bits: Int) -> Data {
            Data((0..<4).reversed().map { UInt8((n >> ($0 * bits)) & (1 << bits - 1)) })
        }
        var frames = Data()
        for (id, body) in tags {
            frames += Data(id.utf8) + size(body.count, bits: 8) + Data([0, 0]) + body
        }
        var file = Data()
        if !tags.isEmpty { file += Data("ID3".utf8) + Data([3, 0, 0]) + size(frames.count, bits: 7) + frames }
        for _ in 0..<192 { file += Data([0xFF, 0xFB, 0x90, 0x00]) + Data(count: 413) }

        let url = folder.appending(path: name)
        try file.write(to: url)
        return url
    }

    private func text(_ value: String) -> Data {
        Data([1, 0xFF, 0xFE]) + value.data(using: .utf16LittleEndian)!
    }

    private var picture: Data {
        UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).jpegData(withCompressionQuality: 0.8) {
            UIColor.red.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
    }

    private func tagged() throws -> URL {
        try mp3("one.mp3", tags: [
            ("TIT2", text("Привет")), ("TPE1", text("Singer")), ("TALB", text("First album")),
            ("TPE2", text("Band")), ("TRCK", text("3/12")), ("TYER", text("2025")), ("TCON", text("Rock")),
            ("APIC", Data([0]) + Data("image/jpeg".utf8) + Data([0, 3, 0]) + picture),
        ])
    }

    func testAddReadsTagsAndSurvivesRestart() async throws {
        let place = folder.appending(path: "library")
        let phone = PhoneSongs(folder: place)
        await phone.add([try tagged()])

        XCTAssertNil(phone.problem)
        for songs in [phone, PhoneSongs(folder: place)] {
            let song = try XCTUnwrap(songs.songs.first)
            XCTAssertEqual(song.title, "Привет")
            XCTAssertEqual(song.artist, "Singer")
            XCTAssertEqual(song.album, "First album")
            XCTAssertEqual(song.albumArtist, "Band")
            XCTAssertEqual(song.track, 3)
            XCTAssertEqual(song.date, "2025")
            XCTAssertEqual(song.genre, "Rock")
            XCTAssertEqual(song.sampleRate, 44100)
            XCTAssertEqual(Double(song.duration ?? 0), 5000, accuracy: 300)
            let cover = try XCTUnwrap(songs.coverURL(song.file))
            XCTAssertNotNil(UIImage(contentsOfFile: cover.path))
        }
    }

    func testNoTagsDoublesAndBadFiles() async throws {
        let phone = PhoneSongs(folder: folder.appending(path: "library"))
        let plain = try mp3("My demo.mp3", tags: [])
        let bad = folder.appending(path: "bad.mp3")
        try Data("not music".utf8).write(to: bad)

        await phone.add([plain, plain, bad])
        XCTAssertEqual(phone.songs.map { $0.title }, ["My demo"])
        XCTAssertEqual(phone.songs.first?.artist, "Unknown artist")
        XCTAssertEqual(phone.problem, "Not added: bad.mp3")
        // На диске остались только песня и список
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "library").path)
        XCTAssertEqual(files.count, 2, "\(files)")
    }

    func testEditAndDelete() async throws {
        let place = folder.appending(path: "library")
        let phone = PhoneSongs(folder: place)
        await phone.add([try tagged()])
        let song = try XCTUnwrap(phone.songs.first)
        let oldCover = phone.coverURL(song.file)

        try phone.edit(song, title: "New", artist: "Other", album: "Second", cover: picture)
        let edited = try XCTUnwrap(PhoneSongs(folder: place).songs.first)
        XCTAssertEqual([edited.title, edited.artist, edited.album], ["New", "Other", "Second"])
        XCTAssertNotEqual(phone.coverURL(song.file), oldCover)

        phone.delete(edited)
        XCTAssertTrue(PhoneSongs(folder: place).songs.isEmpty)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: place.path), ["list.json"])
    }

    func testAlbumsAndLyrics() {
        func song(_ file: String, _ album: String) -> Song {
            Song(title: file, artist: "A", album: album, file: file, albumArtist: "A", track: nil, genre: nil,
                 date: nil, label: nil, duration: 60_000, bitrate: nil, sampleRate: nil)
        }
        let albums = Album.group([song("1", "X"), song("2", "Y"), song("3", "X")])
        XCTAssertEqual(albums.map { $0.songs.map { $0.file } }, [["1", "3"], ["2"]])

        let lines = LyricLine.parse("[ar:A]\n[00:05.00][01:02.50]Chorus\n[00:01.00]<00:01.00>One <00:01.50>two")
        XCTAssertEqual(lines.map { $0.time }, [1, 5, 62.5])
        XCTAssertEqual(lines.map { $0.text }, ["One two", "Chorus", "Chorus"])
        XCTAssertEqual(lines[0].words.map { $0.time }, [1, 1.5])
    }
}
