import XCTest

// Проходит по приложению как пользователь и снимает экраны
final class Tour: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
    }

    private func launch(server: String) {
        app.launchArguments = ["-welcomed", "YES", "-server", server]
        app.launch()
    }

    private func shot(_ name: String) {
        sleep(1)
        let folder = URL(fileURLWithPath: "/tmp/locals-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appending(path: "\(name).png"))
    }

    private func tap(_ element: XCUIElement, _ line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(element)", line: line)
        if element.exists { element.tap() }
    }

    func testTour() {
        launch(server: "127.0.0.1:8080")

        // Альбом, загрузка, перемешивание
        tap(app.tabBars.buttons["Library"])
        shot("01-library")
        tap(app.staticTexts["Night Drive"].firstMatch)
        tap(app.navigationBars.buttons["Download"])
        XCTAssertTrue(app.navigationBars.buttons["Remove downloads"].waitForExistence(timeout: 20))
        tap(app.buttons["Shuffle"].firstMatch)
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 10))
        shot("02-album")

        // Перемешивание не должно выйти за пределы альбома
        tap(app.buttons["miniPlayer"].firstMatch)
        tap(app.buttons["Queue"])
        sleep(1)
        shot("03-queue")
        XCTAssertFalse(app.staticTexts["Blue Hour 1"].exists)
        tap(app.buttons["Shuffle: On"])
        tap(app.navigationBars["Queue"].buttons["Done"])

        // Любимое и плейлист
        shot("04-player")
        tap(app.buttons["Favorite"])
        shot("05-liked")
        tap(app.buttons["Liked. Add to a playlist?"])
        tap(app.buttons["New playlist"].firstMatch)
        let title = app.textFields["Title"]
        tap(title)
        title.typeText("Road trip")
        shot("06-new-playlist")
        tap(app.navigationBars["New Playlist"].buttons["Save"])
        XCTAssertTrue(app.staticTexts["Road trip"].firstMatch.waitForExistence(timeout: 5))
        shot("07-add-to-playlist")
        tap(app.navigationBars["Add to playlist"].buttons["Done"])

        // Настройка плеера
        tap(app.buttons["More"].firstMatch)
        shot("08-menu")
        tap(app.buttons["Customize player"])
        shot("09-customize")
        tap(app.buttons["star"])
        tap(app.navigationBars["Customize player"].buttons["Done"])
        shot("10-star")
        app.swipeDown(velocity: .fast)

        // Текст песни и Home
        tap(app.staticTexts["Night Drive 1"].firstMatch)
        tap(app.buttons["miniPlayer"].firstMatch)
        tap(app.buttons["Lyrics"])
        XCTAssertTrue(app.buttons["Line 2 of the song"].waitForExistence(timeout: 10))
        sleep(3)
        shot("11-lyrics")
        tap(app.navigationBars.buttons["Done"].firstMatch)
        app.swipeDown(velocity: .fast)
        tap(app.tabBars.buttons["Home"])
        shot("12-home")

        // Плейлист и настройки
        tap(app.staticTexts["Road trip"].firstMatch)
        XCTAssertTrue(app.staticTexts["1 song"].firstMatch.waitForExistence(timeout: 5))
        shot("13-playlist")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.navigationBars.buttons["Settings"])
        shot("14-settings")
    }

    // После testTour: сервера нет, играют только скачанные песни
    func testWithoutServer() {
        launch(server: "127.0.0.1:9")
        tap(app.tabBars.buttons["Library"])
        tap(app.staticTexts["Downloads"])
        XCTAssertTrue(app.staticTexts["Night Drive 2"].waitForExistence(timeout: 10))
        tap(app.staticTexts["Night Drive 2"])
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 10))
        shot("15-offline")
    }
}
