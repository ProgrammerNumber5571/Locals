import SwiftUI

@MainActor
@Observable
final class Favorites {
    private(set) var files: Set<String>

    init() {
        let saved = UserDefaults.standard.stringArray(forKey: "favorites") ?? []
        files = Set(saved)
    }

    func contains(_ song: Song) -> Bool {
        files.contains(song.file)
    }

    func toggle(_ song: Song) {
        if contains(song) {
            files.remove(song.file)
        } else {
            files.insert(song.file)
        }
        UserDefaults.standard.set(Array(files), forKey: "favorites")
    }
}